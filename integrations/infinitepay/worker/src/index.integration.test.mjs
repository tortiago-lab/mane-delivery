import test from 'node:test';
import assert from 'node:assert/strict';
import { generateKeyPairSync } from 'node:crypto';
import worker from './src/index.js';

const PROJECT = 'demo-mane-infinitepay-worker';
const orderNsu = 'mane_order123';
const transactionNsu = 'txn-test-001';
const field = value => typeof value === 'number'
  ? { integerValue: String(value) } : { stringValue: value };
const document = (name, values) => ({
  name: 'projects/' + PROJECT + '/databases/(default)/documents/' + name,
  updateTime: '2026-11-07T10:00:00.000000Z',
  fields: Object.fromEntries(Object.entries(values).map(([key, value]) => [key, field(value)])),
});
const attempt = (overrides = {}) => document('infinitepay_payments/' + orderNsu, {
  orderId: 'order123',
  orderNsu,
  customerId: 'customer123',
  restaurantId: 'restaurant123',
  handle: 'restaurant-handle',
  amountCents: 2500,
  checkoutUrl: 'https://checkout.infinitepay.io/test',
  status: 'pending',
  ...overrides,
});
const order = (overrides = {}) => document('pedidos/order123', {
  restaurantId: 'restaurant123',
  customerId: 'customer123',
  total: 25,
  paymentMethod: 'InfinitePay',
  paymentStatus: 'Aguardando pagamento',
  status: 'Aguardando pagamento',
  paymentProvider: 'infinitepay',
  infinitePayOrderNsu: orderNsu,
  ...overrides,
});
const paidEvent = {
  event: 'paid',
  order_nsu: orderNsu,
  transaction_nsu: transactionNsu,
  invoice_slug: 'invoice-123',
};
const json = (value, status = 200) => new Response(JSON.stringify(value), {
  status,
  headers: { 'Content-Type': 'application/json' },
});
const { privateKey } = generateKeyPairSync('rsa', {
  modulusLength: 2048,
  privateKeyEncoding: { type: 'pkcs8', format: 'pem' },
  publicKeyEncoding: { type: 'spki', format: 'pem' },
});
const env = {
  FIREBASE_PROJECT_ID: PROJECT,
  FIREBASE_SERVICE_ACCOUNT_JSON: JSON.stringify({
    project_id: PROJECT,
    client_email: 'fake-worker@demo-mane-infinitepay-worker.iam.gserviceaccount.com',
    private_key: privateKey,
  }),
  INFINITEPAY_ENABLE_CHECKOUT: 'false',
  INFINITEPAY_ALLOW_HANDLE_ONLY: 'false',
  ALLOWED_ORIGINS: 'https://manedeliveryapp.com.br',
};
const sendWebhook = (event = paidEvent) => worker.fetch(new Request(
  'https://worker.example/webhook/infinitepay',
  { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(event) },
), env);
const sendCheckout = () => worker.fetch(new Request(
  'https://worker.example/checkout',
  { method: 'POST', headers: { origin: 'https://manedeliveryapp.com.br' } },
), env);

// Never call external networks in these tests.
async function withMockedNetwork(config, run) {
  const oldFetch = globalThis.fetch;
  const seen = { paymentChecks: [], commits: [], firestoreReads: [], networkCalls: [] };
  globalThis.fetch = async (url, options = {}) => {
    const u = String(url);
    seen.networkCalls.push(u);
    if (u === 'https://oauth2.googleapis.com/token') return json({ access_token: 'fake-test-token' });
    if (u.includes('/documents/infinitepay_payments/')) {
      seen.firestoreReads.push('attempt');
      return config.attempt === null ? json({ error: 'not found' }, 404) : json(config.attempt ?? attempt());
    }
    if (u.includes('/documents/pedidos/')) {
      seen.firestoreReads.push('order');
      return config.order === null ? json({ error: 'not found' }, 404) : json(config.order ?? order());
    }
    if (u === 'https://api.checkout.infinitepay.io/payment_check') {
      seen.paymentChecks.push(JSON.parse(options.body));
      return json(config.verification ?? {
        success: true, paid: true, amount: 2500, paid_amount: 2510, capture_method: 'pix',
      }, config.verificationStatus ?? 200);
    }
    if (u.endsWith('/documents:commit')) {
      seen.commits.push(JSON.parse(options.body));
      return json({ writeResults: [{}, {}] }, config.commitStatus ?? 200);
    }
    throw new Error('External request blocked by test: ' + u);
  };
  try { await run(seen); } finally { globalThis.fetch = oldFetch; }
}

test('checkout stays OFF without payment flag, no external request', async () => {
  await withMockedNetwork({}, async seen => {
    const r = await sendCheckout();
    assert.equal(r.status, 503);
    assert.equal((await r.json()).error, 'checkout_not_activated');
    assert.deepEqual(seen.networkCalls, []);
  });
});

test('health states payments OFF', async () => {
  const r = await worker.fetch(new Request('https://worker.example/health'), env);
  assert.equal(r.status, 200);
  assert.equal((await r.json()).livePaymentsEnabled, false);
});

test('unsigned paid webhook cannot mark order paid without official payment_check', async () => {
  await withMockedNetwork({ verification: {
    success: true, paid: false, amount: 2500, capture_method: 'pix',
  } }, async seen => {
    const r = await sendWebhook();
    assert.equal(r.status, 409);
    assert.equal((await r.json()).error, 'payment_unverified');
    assert.equal(seen.paymentChecks.length, 1);
    assert.equal(seen.commits.length, 0);
  });
});

test('verified transaction with wrong amount is rejected', async () => {
  await withMockedNetwork({ verification: {
    success: true, paid: true, amount: 2400, capture_method: 'pix',
  } }, async seen => {
    const r = await sendWebhook();
    assert.equal(r.status, 409);
    assert.equal(seen.commits.length, 0);
  });
});

test('officially verified payment writes order and attempt in one Firestore commit', async () => {
  await withMockedNetwork({}, async seen => {
    const r = await sendWebhook();
    assert.equal(r.status, 200);
    assert.equal((await r.json()).acknowledged, true);
    assert.deepEqual(seen.paymentChecks, [{
      handle: 'restaurant-handle', order_nsu: orderNsu,
      transaction_nsu: transactionNsu, slug: 'invoice-123',
    }]);
    assert.equal(seen.commits.length, 1);
    const writes = seen.commits[0].writes;
    assert.equal(writes.length, 2);
    assert.equal(writes[0].update.fields.paymentStatus.stringValue, 'Pago');
    assert.equal(writes[0].update.fields.status.stringValue, 'Confirmado');
    assert.equal(writes[0].update.fields.infinitePayTransactionNsu.stringValue, transactionNsu);
    assert.equal(writes[1].update.fields.status.stringValue, 'paid');
    assert.ok(writes[0].currentDocument.updateTime);
    assert.ok(writes[1].currentDocument.updateTime);
  });
});

test('failed official verification cannot confirm payment', async () => {
  await withMockedNetwork({ verificationStatus: 503 }, async seen => {
    const r = await sendWebhook();
    assert.equal(r.status, 503);
    assert.equal((await r.json()).error, 'verification_unavailable');
    assert.equal(seen.commits.length, 0);
  });
});

test('unknown payment attempt is refused before any verification', async () => {
  await withMockedNetwork({ attempt: null }, async seen => {
    const r = await sendWebhook();
    assert.equal(r.status, 404);
    assert.equal(seen.paymentChecks.length, 0);
    assert.equal(seen.commits.length, 0);
  });
});

test('restaurant or total mismatches block confirmation', async () => {
  for (const altered of [order({ total: 26 }), order({ restaurantId: 'other' })]) {
    await withMockedNetwork({ order: altered }, async seen => {
      const r = await sendWebhook();
      assert.equal(r.status, 409);
      assert.equal(seen.commits.length, 0);
    });
  }
});

test('replayed notification for same recorded transaction is idempotent', async () => {
  await withMockedNetwork({ order: order({
    paymentStatus: 'Pago', status: 'Confirmado',
    infinitePayTransactionNsu: transactionNsu,
  }) }, async seen => {
    const r = await sendWebhook();
    assert.equal(r.status, 200);
    assert.equal((await r.json()).alreadyConfirmed, true);
    assert.equal(seen.commits.length, 0);
  });
});

test('refund is flagged for manual reconciliation, not silently marked paid', async () => {
  await withMockedNetwork({}, async seen => {
    const r = await sendWebhook({ event: 'refunded' });
    assert.equal(r.status, 200);
    assert.equal((await r.json()).requiresReconciliation, true);
    assert.equal(seen.commits.length, 0);
  });
});

test('client redirect parameters cannot force Paid without official verification', async () => {
  await withMockedNetwork({ verification: {
    success: true, paid: false, amount: 2500, capture_method: 'pix',
  } }, async seen => {
    const url = 'https://worker.example/retorno?order_nsu=' + orderNsu +
      '&transaction_nsu=' + transactionNsu + '&slug=invoice-123';
    const r = await worker.fetch(new Request(url), env);
    assert.equal(r.status, 303);
    assert.equal(seen.commits.length, 0);
  });
});
