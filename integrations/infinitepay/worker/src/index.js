import { dispatchWhatsappOrders, whatsappRoute } from './whatsapp-notifications.mjs';
import { mercadoPagoRoute } from './mercadopago.mjs';
import { startCheckout } from './checkout.mjs';
import { classifyInfinitePayNotification } from './webhook-event.mjs';
import { importPKCS8, SignJWT } from 'jose';

const INFINITEPAY_API = 'https://api.checkout.infinitepay.io';

function json(body, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store' },
  });
}

function field(data, key) {
  const value = data?.fields?.[key];
  if (!value) return undefined;
  if ('stringValue' in value) return value.stringValue;
  if ('integerValue' in value) return Number(value.integerValue);
  if ('booleanValue' in value) return value.booleanValue;
  if ('doubleValue' in value) return value.doubleValue;
  return undefined;
}

function stringField(value) { return { stringValue: value }; }
function timestampField(value) { return { timestampValue: value }; }

async function firestoreAccessToken(env) {
  if (!env.FIREBASE_SERVICE_ACCOUNT_JSON) {
    throw new Error('Firebase service account secret is not configured');
  }
  let account;
  try { account = JSON.parse(env.FIREBASE_SERVICE_ACCOUNT_JSON); }
  catch { throw new Error('firebase_service_account_invalid_json'); }
  if (!account.client_email || !account.private_key || account.project_id !== env.FIREBASE_PROJECT_ID) {
    throw new Error('Firebase service account project mismatch');
  }
  const key = await importPKCS8(account.private_key, 'RS256');
  const now = Math.floor(Date.now() / 1000);
  const assertion = await new SignJWT({
    scope: 'https://www.googleapis.com/auth/datastore',
  })
    .setProtectedHeader({ alg: 'RS256', typ: 'JWT' })
    .setIssuer(account.client_email)
    .setSubject(account.client_email)
    .setAudience('https://oauth2.googleapis.com/token')
    .setIssuedAt(now)
    .setExpirationTime(now + 3000)
    .sign(key);
  const response = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'content-type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion,
    }),
  });
  if (!response.ok) throw new Error('Failed to authenticate Firebase service account');
  const body = await response.json();
  return body.access_token;
}

async function getDocument(path, env, accessToken) {
  const url = `https://firestore.googleapis.com/v1/projects/${encodeURIComponent(env.FIREBASE_PROJECT_ID)}/databases/(default)/documents/${path}`;
  const response = await fetch(url, {
    headers: { authorization: `Bearer ${accessToken}` },
  });
  if (response.status === 404) return null;
  if (!response.ok) throw new Error(`Firestore read failed (${response.status})`);
  return response.json();
}

async function updateOrderAfterPayment(order, attempt, verified, env, accessToken) {
  const name = order.name;
  const now = new Date().toISOString();
  const base = `https://firestore.googleapis.com/v1/projects/${encodeURIComponent(env.FIREBASE_PROJECT_ID)}/databases/(default)`;
  const orderFields = {
    paymentStatus: stringField('Pago'),
    status: stringField('Confirmado'),
    infinitePayTransactionNsu: stringField(verified.transactionNsu),
    infinitePayCaptureMethod: stringField(verified.captureMethod),
    infinitePayOrderNsu: stringField(verified.orderNsu),
    infinitePayConfirmedAt: timestampField(now),
    updatedAt: timestampField(now),
  };
  const attemptFields = {
    status: stringField('paid'),
    transactionNsu: stringField(verified.transactionNsu),
    confirmedAt: timestampField(now),
  };
  const response = await fetch(`${base}/documents:commit`, {
    method: 'POST',
    headers: { authorization: `Bearer ${accessToken}`, 'content-type': 'application/json' },
    body: JSON.stringify({
      writes: [
        {
          update: { name, fields: orderFields },
          updateMask: { fieldPaths: Object.keys(orderFields) },
          currentDocument: { updateTime: order.updateTime },
        },
        {
          update: { name: attempt.name, fields: attemptFields },
          updateMask: { fieldPaths: Object.keys(attemptFields) },
          currentDocument: { updateTime: attempt.updateTime },
        },
      ],
    }),
  });
  if (response.status === 409 || response.status === 412) {
    throw new Error('Order changed during payment confirmation; retry verification');
  }
  if (!response.ok) throw new Error(`Firestore payment update failed (${response.status})`);
  return response.json();
}

async function recordReconciliation(attempt, notification, env, accessToken) {
  // Unsigned lifecycle notices are durable investigation signals only. Store a
  // fixed field list, never arbitrary webhook content or an asserted refund state.
  const { eventType, transactionNsu, orderNsu, slug } = notification;
  const digest = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(eventType + '\0' + transactionNsu));
  const eventId = Array.from(new Uint8Array(digest), value => value.toString(16).padStart(2, '0')).join('');
  const fields = {
    eventType: stringField(eventType),
    orderNsu: stringField(orderNsu),
    transactionNsu: stringField(transactionNsu),
    orderId: stringField(field(attempt, 'orderId')),
    restaurantId: stringField(field(attempt, 'restaurantId')),
    verificationStatus: stringField('unverified'),
    requiresReconciliation: { booleanValue: true },
    receivedAt: timestampField(new Date().toISOString()),
  };
  if (slug !== undefined) fields.invoiceSlug = stringField(slug);
  const url = `https://firestore.googleapis.com/v1/${attempt.name}/reconciliation_events?documentId=${eventId}`;
  const response = await fetch(url, {
    method: 'POST',
    headers: { authorization: `Bearer ${accessToken}`, 'content-type': 'application/json' },
    body: JSON.stringify({ fields }),
  });
  if (response.status !== 409 && !response.ok) throw new Error('Reconciliation record could not be persisted');
  return json({ acknowledged: true, requiresReconciliation: true, ...(response.status === 409 ? { alreadyRecorded: true } : {}) });
}

async function confirmWebhook(request, env) {
  const bytes = await request.text();
  if (bytes.length > 10000) return json({ error: 'payload_too_large' }, 413);
  let event;
  try { event = JSON.parse(bytes); } catch { return json({ error: 'bad_json' }, 400); }
  const notification = classifyInfinitePayNotification(event);
  if (notification.kind === 'invalid') {
    return json({ error: notification.reason }, 400);
  }
  if (notification.kind === 'ignored') {
    return json({ acknowledged: true, ignored: true });
  }
  const { orderNsu, transactionNsu, slug } = notification;
  const accessToken = await firestoreAccessToken(env);
  // Only pre-created, server-authorized payment attempts may be confirmed.
  const attempt = await getDocument(`infinitepay_payments/${encodeURIComponent(orderNsu)}`, env, accessToken);
  if (!attempt) return json({ error: 'payment_attempt_unknown' }, 404);
  const restaurantId = field(attempt, 'restaurantId');
  const orderId = field(attempt, 'orderId');
  const handle = field(attempt, 'handle');
  const amountCents = field(attempt, 'amountCents');
  if (![restaurantId, orderId, handle].every(v => typeof v === 'string' && v.length > 0) ||
      !Number.isSafeInteger(amountCents) || amountCents < 100 ||
      !/^[a-zA-Z0-9_-]+$/.test(orderId) || field(attempt, 'orderNsu') !== orderNsu) {
    return json({ error: 'invalid_authorized_attempt' }, 409);
  }
  if (notification.kind === 'reconcile') {
    return recordReconciliation(attempt, notification, env, accessToken);
  }
  const order = await getDocument(`pedidos/${encodeURIComponent(orderId)}`, env, accessToken);
  if (!order || field(order, 'restaurantId') !== restaurantId ||
      Math.round(Number(field(order, 'total')) * 100) !== amountCents) {
    return json({ error: 'order_mismatch' }, 409);
  }
  if (field(order, 'paymentMethod') !== 'InfinitePay' || field(order, 'customerId') !== field(attempt, 'customerId')) {
    return json({ error: 'order_owner_or_method_mismatch' }, 409);
  }
  if (field(order, 'paymentProvider') !== 'infinitepay' ||
      field(order, 'infinitePayOrderNsu') !== orderNsu ||
      field(attempt, 'orderNsu') !== orderNsu ||
      !field(attempt, 'checkoutUrl') ||
      !['pending','paid'].includes(field(attempt, 'status'))) {
    return json({ error: 'payment_not_authorized' }, 409);
  }
  if (field(order, 'paymentStatus') === 'Pago') {
    return field(order, 'infinitePayTransactionNsu') === transactionNsu
      ? json({ acknowledged: true, alreadyConfirmed: true })
      : json({ error: 'different_transaction_already_confirmed' }, 409);
  }
  if (field(order, 'status') !== 'Aguardando pagamento') {
    return json({ error: 'order_requires_manual_reconciliation' }, 409);
  }
  if (field(order, 'paymentStatus') !== 'Aguardando pagamento') {
    return json({ error: 'order_not_pending' }, 409);
  }
  // The webhook is unsigned and must NEVER itself authorize payment.
  const verifyResponse = await fetch(`${INFINITEPAY_API}/payment_check`, {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ handle, order_nsu: orderNsu, transaction_nsu: transactionNsu, slug }),
  });
  if (!verifyResponse.ok) throw new Error('InfinitePay verification unavailable');
  const verified = await verifyResponse.json();
  if (verified.success !== true || verified.paid !== true || verified.amount !== amountCents ||
      !['pix', 'credit_card'].includes(verified.capture_method)) {
    return json({ error: 'payment_unverified' }, 409);
  }
  await updateOrderAfterPayment(order, attempt, { orderNsu, transactionNsu, captureMethod: verified.capture_method }, env, accessToken);
  return json({ acknowledged: true });
}

export default {
  scheduled(_event, env, ctx) {
    ctx.waitUntil(dispatchWhatsappOrders(env).catch(() => {
      console.error('WhatsApp: dispatch_unavailable');
    }));
  },
  async fetch(request, env) {
    const url = new URL(request.url);
    const origin = request.headers.get('origin') || '';
    const allowedOrigins = (env.ALLOWED_ORIGINS || 'https://manedeliveryapp.com.br')
      .split(',').map(value => value.trim()).filter(Boolean);
    const permitted = allowedOrigins.includes(origin);
    if (request.method === 'OPTIONS') {
      if (!permitted) return new Response(null, { status: 403 });
      return new Response(null, {
        status: 204,
        headers: {
          'Access-Control-Allow-Origin': origin,
          'Access-Control-Allow-Methods': 'POST, GET, OPTIONS',
          'Access-Control-Allow-Headers': 'authorization, content-type, x-meli-session-id',
          'Access-Control-Max-Age': '600',
          'Vary': 'Origin',
        },
      });
    }
    if ((url.pathname === '/checkout' || url.pathname.startsWith('/mercadopago/')) && origin && !permitted) {
      return json({ error: 'origin_not_allowed' }, 403);
    }
    const withCors = response => {
      if (!permitted) return response;
      const headers = new Headers(response.headers);
      headers.set('Access-Control-Allow-Origin', origin);
      headers.set('Vary', 'Origin');
      return new Response(response.body, {
        status: response.status,
        headers,
      });
    };
    if (url.pathname.startsWith('/whatsapp/')) {
      try { return await whatsappRoute(request, env); }
      catch (_) { return json({error: 'whatsapp_unavailable'}, 503); }
    }
    if (url.pathname.startsWith('/mercadopago/')) {
      return withCors(await mercadoPagoRoute(request, env));
    }
    if (request.method === 'GET' && url.pathname === '/retorno') {
      // Redirect parameters are untrusted hints, just like unsigned webhooks.
      // Confirmation still requires an authoritative /payment_check result.
      const order_nsu = url.searchParams.get('order_nsu');
      const transaction_nsu = url.searchParams.get('transaction_nsu');
      const invoice_slug = url.searchParams.get('slug');
      if (order_nsu && transaction_nsu && invoice_slug) {
        try {
          await confirmWebhook(new Request(url.origin + '/webhook/infinitepay', {
            method: 'POST',
            headers: { 'content-type': 'application/json' },
            body: JSON.stringify({ order_nsu, transaction_nsu, invoice_slug }),
          }), env);
        } catch (error) {
          console.error('InfinitePay return verification failed:', error.message);
        }
      }
      // Only preserve the order lookup hint. The app checks its signed-in owner
      // and the server snapshot; no payment state comes from redirect parameters.
      const returnUrl = new URL('https://manedeliveryapp.com.br/meus-pedidos');
      if (/^mane_[a-zA-Z0-9_-]+$/.test(order_nsu ?? '')) {
        returnUrl.pathname = '/pagamento-retorno';
        returnUrl.searchParams.set('orderId', order_nsu.slice(5));
      }
      return Response.redirect(returnUrl.toString(), 303);
    }
    if (request.method === 'GET' && url.pathname === '/health') {
      return withCors(json({ service: 'mane-delivery-pagamentos', status: 'online', livePaymentsEnabled: env.INFINITEPAY_ENABLE_CHECKOUT === 'true' }));
    }
    if (request.method === 'POST' && url.pathname === '/webhook/infinitepay') {
      try { return await confirmWebhook(request, env); }
      catch (error) { console.error('InfinitePay webhook processing failed:', error.message); return json({ error: 'verification_unavailable' }, 503); }
    }
    if (request.method === 'POST' && url.pathname === '/checkout') {
      // Deliberately disabled until backend validates product prices, extras,
      // discounts, delivery fees and the merchant's account ownership.
      return withCors(await startCheckout(request, env));
    }
    return json({ error: 'not_found' }, 404);
  },
};
