import {accessToken, readDoc, decode} from './checkout.mjs';

const idOK = value => typeof value === 'string' && /^[A-Za-z0-9_-]{1,128}$/.test(value);
const text = (value, limit = 100) => typeof value === 'string' ? value.replace(/[\r\n\t]+/g, ' ').trim().slice(0, limit) : '';
const stamp = value => Number.isFinite(Date.parse(value)) ? Date.parse(value) : NaN;
const string = value => ({stringValue: String(value)});
const timestamp = value => ({timestampValue: new Date(value).toISOString()});
const root = env => `https://firestore.googleapis.com/v1/projects/${encodeURIComponent(env.FIREBASE_PROJECT_ID)}/databases/(default)/documents`;
const documentName = (env, path) => `projects/${env.FIREBASE_PROJECT_ID}/databases/(default)/documents/${path}`;
const json = (body, status = 200) => new Response(JSON.stringify(body), {status, headers: {'content-type': 'application/json', 'cache-control': 'no-store'}});
const DEAD = new Set(['accepted', 'sent', 'delivered', 'read', 'failed', 'uncertain', 'skipped']);

export function whatsappConfiguration(env) {
  if (env.WHATSAPP_NOTIFICATIONS_ENABLED !== 'true') return null;
  if (!/^v\d{1,2}\.\d{1,2}$/.test(env.WHATSAPP_GRAPH_VERSION ?? '') ||
      !/^\d{5,30}$/.test(env.WHATSAPP_PHONE_NUMBER_ID ?? '') || !env.WHATSAPP_ACCESS_TOKEN ||
      !/^[a-z0-9_]{1,100}$/.test(env.WHATSAPP_TEMPLATE_NAME ?? '') ||
      !env.WHATSAPP_APP_SECRET || !env.WHATSAPP_WEBHOOK_VERIFY_TOKEN || !Number.isFinite(stamp(env.WHATSAPP_START_AT))) {
    throw Error('whatsapp_configuration_missing');
  }
  let recipients;
  try { recipients = JSON.parse(env.WHATSAPP_RESTAURANTS_JSON ?? '{}'); } catch { throw Error('whatsapp_recipients_invalid'); }
  if (!recipients || typeof recipients !== 'object' || Array.isArray(recipients) || !Object.keys(recipients).length || Object.keys(recipients).length > 10) throw Error('whatsapp_recipients_invalid');
  for (const [id, recipient] of Object.entries(recipients)) {
    if (!idOK(id) || recipient?.consented !== true || !/^55[1-9]\d{9,10}$/.test(recipient.to ?? '') || !Number.isFinite(stamp(recipient.enabledFrom))) throw Error('whatsapp_recipients_invalid');
  }
  return {recipients, start: stamp(env.WHATSAPP_START_AT), version: env.WHATSAPP_GRAPH_VERSION,
    sender: env.WHATSAPP_PHONE_NUMBER_ID, token: env.WHATSAPP_ACCESS_TOKEN,
    template: env.WHATSAPP_TEMPLATE_NAME, language: 'pt_BR'};
}

// No client-provided payment hint can release an online order.
export function eligibleWhatsappOrder(order, recipient, start) {
  if (!recipient || order?.source !== 'customer_app' || order.testMode === true || !idOK(order.restaurantId) ||
      !Number.isFinite(order.total) || order.total <= 0 || !Array.isArray(order.items) || !order.items.length ||
      !Number.isFinite(stamp(order.createdAt)) || stamp(order.createdAt) < Math.max(start, stamp(recipient.enabledFrom)) ||
      !['Aguardando confirmação', 'Confirmado', 'Preparando'].includes(order.status)) return false;
  if (order.paymentMethod === 'Mercado Pago') return order.paymentStatus === 'Pago' &&
    order.paymentProvider === 'mercadopago' && order.mercadoPagoReconciliationStatus !== 'review_required' &&
    Boolean(order.mercadoPagoPaymentId);
  return ['Dinheiro', 'Cartão de crédito', 'Cartão de débito', 'Cartão'].includes(order.paymentMethod) &&
    ['Pagamento na entrega', 'Pago'].includes(order.paymentStatus);
}

export function whatsappTemplate(order, orderId, recipient, config) {
  const items = order.items.map(item => `${Number.isInteger(item.quantity) ? item.quantity : 1}x ${text(item.productName ?? item.name, 80)}`).join('; ').slice(0, 440);
  const payment = order.paymentMethod === 'Mercado Pago' ? 'Pagamento online confirmado' : `${order.paymentMethod} na entrega`;
  const parameters = [text(orderId, 128), text(order.restaurantName, 80) || 'Restaurante',
    new Intl.NumberFormat('pt-BR', {style: 'currency', currency: 'BRL'}).format(order.total), payment, items || 'Confira os itens no painel'];
  return {messaging_product: 'whatsapp', recipient_type: 'individual', to: recipient.to,
    type: 'template', biz_opaque_callback_data: `mane-order:${orderId}`,
    template: {name: config.template, language: {code: config.language},
      components: [{type: 'body', parameters: parameters.map(value => ({type: 'text', text: value}))}]}};
}

async function query(env, token, structuredQuery) {
  const response = await fetch(`${root(env)}:runQuery`, {method: 'POST', headers: {authorization: `Bearer ${token}`, 'content-type': 'application/json'}, body: JSON.stringify({structuredQuery})});
  if (!response.ok) throw Error('whatsapp_query_failed');
  return (await response.json()).flatMap(row => row.document ? [row.document] : []);
}
async function commit(env, token, writes) {
  const response = await fetch(`${root(env)}:commit`, {method: 'POST', headers: {authorization: `Bearer ${token}`, 'content-type': 'application/json'}, body: JSON.stringify({writes})});
  if ([409, 412].includes(response.status)) return false;
  if (!response.ok) throw Error('whatsapp_state_write_failed');
  return true;
}
async function update(env, token, doc, fields) {
  return commit(env, token, [{update: {name: doc.name, fields}, updateMask: {fieldPaths: Object.keys(fields)}, currentDocument: {updateTime: doc.updateTime}}]);
}
async function finalise(env, token, id, fields) {
  const doc = await readDoc(env, token, `whatsapp_order_notifications/${id}`);
  if (!doc) return;
  const previous = decode(doc);
  // A signed delivered/read receipt may beat the HTTP response. Never regress it.
  if (['sent', 'delivered', 'read'].includes(previous.status) || (previous.status === 'failed' && previous.messageId)) return;
  if (!await update(env, token, doc, fields)) throw Error('whatsapp_state_conflict');
}
async function approvedPayment(env, token, id, order) {
  if (order.paymentMethod !== 'Mercado Pago') return true;
  const attempt = decode(await readDoc(env, token, `mercadopago_payments/${id}`));
  return attempt?.mode === 'production' && attempt.providerStatus === 'approved' &&
    String(attempt.paymentId) === String(order.mercadoPagoPaymentId) && attempt.orderId === id &&
    attempt.restaurantId === order.restaurantId && attempt.customerId === order.customerId &&
    attempt.amountCents === Math.round(order.total * 100) && attempt.reconciliationStatus !== 'review_required';
}

async function notify(env, token, doc, recipient, config, now) {
  const id = doc.name.split('/').at(-1), order = decode(doc);
  const path = `whatsapp_order_notifications/${id}`;
  let previous = await readDoc(env, token, path);
  if (previous) {
    const state = decode(previous);
    if (DEAD.has(state.status)) return {done: true};
    if (state.status === 'sending') {
      if (now - stamp(state.startedAt) < 120000) return {blocked: true};
      await finalise(env, token, id, {status: string('uncertain'), updatedAt: timestamp(now)});
      return {done: true};
    }
    if (state.status !== 'retryable' || stamp(state.nextAttemptAt) > now) return {blocked: true};
  }
  const fields = {status: string('sending'), restaurantId: string(order.restaurantId),
    recipient: string(recipient.to), senderId: string(config.sender), startedAt: timestamp(now), updatedAt: timestamp(now)};
  const write = {update: {name: documentName(env, path), fields}, ...(previous ?
    {updateMask: {fieldPaths: Object.keys(fields)}, currentDocument: {updateTime: previous.updateTime}} : {currentDocument: {exists: false}})};
  if (!await commit(env, token, [write])) return {blocked: true};
  // Recheck immediately before the external send, including cancellation/refund.
  const fresh = decode(await readDoc(env, token, `pedidos/${id}`));
  if (!eligibleWhatsappOrder(fresh, recipient, config.start) || !await approvedPayment(env, token, id, fresh)) {
    await finalise(env, token, id, {status: string('skipped'), updatedAt: timestamp(now)});
    return {done: true};
  }
  let response, body;
  try {
    response = await fetch(`https://graph.facebook.com/${config.version}/${config.sender}/messages`, {
      method: 'POST', headers: {authorization: `Bearer ${config.token}`, 'content-type': 'application/json'},
      body: JSON.stringify(whatsappTemplate(fresh, id, recipient, config)), signal: AbortSignal.timeout(15000),
    });
    body = await response.json();
  } catch {
    // Meta has no general exactly-once key: do not blindly repeat an ambiguous send.
    await finalise(env, token, id, {status: string('uncertain'), updatedAt: timestamp(now)});
    return {done: true, attempted: true};
  }
  if (response.status === 429) {
    await finalise(env, token, id, {status: string('retryable'), nextAttemptAt: timestamp(now + 60000), updatedAt: timestamp(now)});
    return {blocked: true, attempted: true};
  }
  const messageId = body.messages?.[0]?.id;
  const status = response.ok && typeof messageId === 'string' ? 'accepted' : response.status >= 500 || response.ok ? 'uncertain' : 'failed';
  await finalise(env, token, id, {status: string(status), ...(typeof messageId === 'string' ? {messageId: string(messageId)} : {}),
    ...(Number.isInteger(body.error?.code) ? {providerErrorCode: {integerValue: String(body.error.code)}} : {}), updatedAt: timestamp(now)});
  return {done: true, attempted: true};
}

export async function dispatchWhatsappOrders(env, {now = Date.now()} = {}) {
  const config = whatsappConfiguration(env);
  if (!config) return {enabled: false};
  if (!Object.keys(config.recipients).length || config.start > now) return {enabled: true, processed: 0};
  const token = await accessToken(env);
  const state = await readDoc(env, token, 'whatsapp_dispatch_state/main'), cursor = decode(state);
  const queryData = {from: [{collectionId: 'pedidos'}],
    where: {compositeFilter: {op: 'AND', filters: [
      {fieldFilter: {field: {fieldPath: 'updatedAt'}, op: 'GREATER_THAN_OR_EQUAL', value: timestamp(config.start)}},
      {fieldFilter: {field: {fieldPath: 'updatedAt'}, op: 'LESS_THAN_OR_EQUAL', value: timestamp(now)}},
    ]}},
    orderBy: [{field: {fieldPath: 'updatedAt'}, direction: 'ASCENDING'}, {field: {fieldPath: '__name__'}, direction: 'ASCENDING'}], limit: 10};
  if (cursor?.documentName?.startsWith(documentName(env, 'pedidos/')) && stamp(cursor.lastUpdatedAt) >= config.start) {
    queryData.startAt = {values: [timestamp(cursor.lastUpdatedAt), {referenceValue: cursor.documentName}], before: false};
  }
  const orders = await query(env, token, queryData), restaurants = new Map();
  let last, attempted = 0, processed = 0, evaluated = 0;
  for (const doc of orders) {
    if (evaluated >= 5) break;
    const id = doc.name?.split('/').at(-1), order = decode(doc);
    if (!idOK(id) || !Number.isFinite(stamp(order.updatedAt))) throw Error('whatsapp_order_cursor_invalid');
    const recipient = config.recipients[order.restaurantId];
    if (eligibleWhatsappOrder(order, recipient, config.start)) {
      if (!restaurants.has(order.restaurantId)) restaurants.set(order.restaurantId, decode(await readDoc(env, token, `restaurantes/${order.restaurantId}`)));
      const restaurant = restaurants.get(order.restaurantId);
      if (restaurant?.active === true) {
        evaluated++;
        const result = await notify(env, token, doc, recipient, config, now);
        if (result.attempted) attempted++;
        if (result.blocked) break;
      }
    }
    last = {documentName: string(doc.name), lastUpdatedAt: timestamp(order.updatedAt)};
    processed++;
  }
  if (last) {
    const saved = await commit(env, token, [{update: {name: documentName(env, 'whatsapp_dispatch_state/main'), fields: last},
      ...(state ? {currentDocument: {updateTime: state.updateTime}} : {currentDocument: {exists: false}})}]);
    if (!saved) return {enabled: true, processed, cursorConflict: true};
  }
  return {enabled: true, processed, attempted};
}

async function webhookBody(request) {
  const reader = request.body?.getReader();
  if (!reader) return new Uint8Array();
  const chunks = []; let size = 0;
  while (true) {
    const {value, done} = await reader.read();
    if (done) break;
    size += value.byteLength;
    if (size > 65536) { await reader.cancel(); return null; }
    chunks.push(value);
  }
  const body = new Uint8Array(size); let offset = 0;
  for (const chunk of chunks) { body.set(chunk, offset); offset += chunk.byteLength; }
  return body;
}

async function verifiedMetaSignature(request, raw, secret) {
  const signature = request.headers.get('x-hub-signature-256') ?? '';
  if (!secret || !/^sha256=[a-f0-9]{64}$/.test(signature)) return false;
  const bytes = Uint8Array.from(signature.slice(7).match(/../g), hex => parseInt(hex, 16));
  const key = await crypto.subtle.importKey('raw', new TextEncoder().encode(secret), {name: 'HMAC', hash: 'SHA-256'}, false, ['verify']);
  return crypto.subtle.verify('HMAC', key, bytes, raw);
}

export async function whatsappRoute(request, env) {
  const url = new URL(request.url);
  if (request.method === 'GET' && url.pathname === '/whatsapp/health') {
    let configured = false;
    try { configured = Boolean(whatsappConfiguration(env)); } catch { /* Boolean metadata only. */ }
    return json({enabled: env.WHATSAPP_NOTIFICATIONS_ENABLED === 'true', configured});
  }
  if (url.pathname !== '/whatsapp/webhook') return json({error: 'not_found'}, 404);
  if (request.method === 'GET') {
    if (env.WHATSAPP_WEBHOOK_VERIFY_TOKEN && url.searchParams.get('hub.mode') === 'subscribe' && url.searchParams.get('hub.verify_token') === env.WHATSAPP_WEBHOOK_VERIFY_TOKEN) {
      return new Response(url.searchParams.get('hub.challenge') ?? '');
    }
    return json({error: 'verification_denied'}, 403);
  }
  if (request.method !== 'POST') return json({error: 'method_not_allowed'}, 405);
  const raw = await webhookBody(request);
  if (raw === null) return json({error: 'request_too_large'}, 413);
  if (!await verifiedMetaSignature(request, raw, env.WHATSAPP_APP_SECRET)) return json({error: 'invalid_signature'}, 401);
  let body;
  try { body = JSON.parse(new TextDecoder().decode(raw)); } catch { return json({error: 'invalid_json'}, 400); }
  const statuses = [];
  for (const entry of body.entry ?? []) for (const change of entry.changes ?? []) {
    if (change.value?.metadata?.phone_number_id !== env.WHATSAPP_PHONE_NUMBER_ID) continue;
    for (const status of change.value.statuses ?? []) statuses.push(status);
  }
  if (!statuses.length) return json({acknowledged: true});
  const token = await accessToken(env);
  for (const receipt of statuses.slice(0, 10)) {
    if (!['sent', 'delivered', 'read', 'failed'].includes(receipt.status) || typeof receipt.id !== 'string') continue;
    const correlation = receipt.biz_opaque_callback_data;
    let doc;
    if (typeof correlation === 'string' && correlation.startsWith('mane-order:') && idOK(correlation.slice(11))) {
      doc = await readDoc(env, token, `whatsapp_order_notifications/${correlation.slice(11)}`);
    } else {
      [doc] = await query(env, token, {from: [{collectionId: 'whatsapp_order_notifications'}],
        where: {fieldFilter: {field: {fieldPath: 'messageId'}, op: 'EQUAL', value: string(receipt.id)}}, limit: 1});
    }
    if (!doc) continue;
    const record = decode(doc), rank = {sending: 0, uncertain: 0, accepted: 0, sent: 1, delivered: 2, read: 3, failed: 0};
    if (record.senderId !== env.WHATSAPP_PHONE_NUMBER_ID || receipt.recipient_id !== record.recipient ||
        (record.messageId && record.messageId !== receipt.id) ||
        (record.status === 'failed' && ['sent', 'failed'].includes(receipt.status)) ||
        (receipt.status === 'failed' ? ['delivered', 'read'].includes(record.status) : (rank[receipt.status] ?? 0) <= (rank[record.status] ?? 0))) continue;
    await update(env, token, doc, {status: string(receipt.status), messageId: string(receipt.id), updatedAt: timestamp(Date.now())});
  }
  return json({acknowledged: true});
}
