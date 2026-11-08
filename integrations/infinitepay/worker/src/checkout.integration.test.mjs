import test from 'node:test';
import assert from 'node:assert/strict';
import { generateKeyPairSync } from 'node:crypto';
import { exportJWK, importSPKI, importPKCS8, SignJWT } from 'jose';
import worker from './index.js';
import { hashId } from './legacy-cart.mjs';

// All identities, documents and responses below are synthetic. No network or charge.
const project = 'demo-mane-checkout';
const uid = 'buyer-test';
const orderId = 'order-test';
const merchantId = 'store-test';
const { privateKey, publicKey } = generateKeyPairSync('rsa', {
  modulusLength: 2048,
  privateKeyEncoding: { type: 'pkcs8', format: 'pem' },
  publicKeyEncoding: { type: 'spki', format: 'pem' },
});
const signingKey = await importPKCS8(privateKey, 'RS256');
const jwk = { ...await exportJWK(await importSPKI(publicKey, 'RS256')), kid: 'test-key', use: 'sig', alg: 'RS256' };
const env = {
  FIREBASE_PROJECT_ID: project,
  FIREBASE_SERVICE_ACCOUNT_JSON: JSON.stringify({ project_id: project,
    client_email: 'fake@demo-mane-checkout.iam.gserviceaccount.com', private_key: privateKey }),
  INFINITEPAY_ENABLE_CHECKOUT: 'true',
  INFINITEPAY_ENABLED_RESTAURANTS: merchantId,
  INFINITEPAY_ALLOW_HANDLE_ONLY: 'true',
  ALLOWED_ORIGINS: 'https://manedeliveryapp.com.br',
};
const token = await new SignJWT({ user_id: uid })
  .setProtectedHeader({ alg: 'RS256', kid: 'test-key' })
  .setIssuer(`https://securetoken.google.com/${project}`)
  .setAudience(project).setSubject(uid).setIssuedAt().setExpirationTime('1h').sign(signingKey);
const encode = value => {
  if (typeof value === 'string') return { stringValue: value };
  if (typeof value === 'number') return { doubleValue: value };
  if (typeof value === 'boolean') return { booleanValue: value };
  if (Array.isArray(value)) return { arrayValue: { values: value.map(encode) } };
  return { mapValue: { fields: Object.fromEntries(Object.entries(value).map(([k,v]) => [k, encode(v)])) } };
};
const doc = (path, values) => ({
  name: `projects/${project}/databases/(default)/documents/${path}`,
  updateTime: '2026-11-07T15:00:00.000000Z',
  fields: Object.fromEntries(Object.entries(values).map(([k,v]) => [k, encode(v)])),
});
const order = overrides => doc(`pedidos/${orderId}`, {
  customerId: uid, restaurantId: merchantId, status: 'Aguardando pagamento',
  paymentStatus: 'Aguardando pagamento', paymentMethod: 'InfinitePay',
  total: 25, subtotal: 20, deliveryFee: 5, discount: 0, itemCount: 2,
  items: [{ productId: hashId('prod1'), name: 'Produto teste', quantity: 2,
    basePrice: 10, unitPrice: 10, totalPrice: 20, extrasPrice: 0, extras: [] }],
  ...overrides,
});
const json = (data, status = 200) => new Response(JSON.stringify(data), {
  status, headers: { 'content-type': 'application/json' },
});
const request = (auth = token) => new Request('https://worker.example/checkout', {
  method: 'POST', headers: { origin: 'https://manedeliveryapp.com.br',
    authorization: `Bearer ${auth}`, 'content-type': 'application/json' },
  body: JSON.stringify({ orderId }),
});

async function mocked(config, run) {
  const originalFetch = globalThis.fetch;
  const seen = { links: [], creates: [], updates: [] };
  let attempt = config.attempt ?? null;
  globalThis.fetch = async (input, options = {}) => {
    const url = input instanceof Request ? input.url : String(input);
    if (url.startsWith('https://www.googleapis.com/service_accounts/v1/jwk/')) return json({ keys: [jwk] });
    if (url === 'https://oauth2.googleapis.com/token') return json({ access_token: 'synthetic-token' });
    if (url.endsWith(`/documents/pedidos/${orderId}`)) return json(order(config.order));
    if (url.endsWith(`/documents/restaurantes/${merchantId}`)) return json(doc(`restaurantes/${merchantId}`, {
      infinitePayEnabled: true, infinitePayHandle: 'store-handle', infinitePayVerifiedHandle: 'store-handle',
      active: true, deliveryFees: { Centro: 5 }, ...config.merchant,
    }));
    if (url.endsWith(`/documents/customer_profiles/${uid}`)) return json(doc(`customer_profiles/${uid}`, { address: { neighborhood: 'Centro' }, ...config.profile }));
    if (url.endsWith('/documents:runQuery')) return json([{ document: doc('produtos/prod1', { restaurantId: merchantId, name: 'Produto teste', price: 10 }) }]);
    if (url.endsWith(`/documents/infinitepay_payments/mane_${orderId}`)) return attempt ? json(attempt) : json({}, 404);
    if (url.includes('/documents/infinitepay_payments?documentId=')) {
      const body = JSON.parse(options.body);
      seen.creates.push(body);
      if (config.createConflict) return json({}, 409);
      attempt = { ...doc(`infinitepay_payments/mane_${orderId}`, {}), fields: body.fields };
      return json(attempt);
    }
    if (options.method === 'PATCH' && url.startsWith('https://firestore.googleapis.com/')) {
      const body = JSON.parse(options.body);
      seen.updates.push({ url, ...body });
      if (url.includes('/infinitepay_payments/')) attempt.fields = { ...attempt.fields, ...body.fields };
      return json(attempt);
    }
    if (url === 'https://api.checkout.infinitepay.io/links') {
      seen.links.push(JSON.parse(options.body));
      return json({ url: 'https://checkout.infinitepay.io/synthetic-link' }, config.linkStatus ?? 200);
    }
    throw new Error(`Network not allowed in test: ${url}`);
  };
  try { await run(seen); } finally { globalThis.fetch = originalFetch; }
}

test('authenticated order creates one server-priced link, then reuses it on retry', async () => {
  await mocked({}, async seen => {
    const first = await worker.fetch(request(), env);
    assert.equal(first.status, 200);
    assert.equal((await first.json()).checkoutUrl, 'https://checkout.infinitepay.io/synthetic-link');
    const retry = await worker.fetch(request(), env);
    assert.equal(retry.status, 200);
    assert.equal(seen.links.length, 1);
    assert.equal(seen.creates.length, 1);
    assert.equal(seen.creates[0].fields.expiresAt, undefined);
    assert.equal(seen.links[0].handle, 'store-handle');
    assert.equal(seen.links[0].order_nsu, `mane_${orderId}`);
    assert.equal(seen.links[0].items.reduce((sum, item) => sum + item.quantity * item.price, 0), 2500);
    assert.equal(seen.links[0].webhook.url, 'https://worker.example/webhook/infinitepay');
    assert.equal(seen.updates[0].fields.paymentProvider.stringValue, 'infinitepay');
    assert.ok(seen.updates.every(update => update.url.includes('currentDocument.updateTime=')));
  });
});

test('invalid token and another customer order cannot reach provider', async () => {
  await mocked({}, async seen => {
    assert.equal((await worker.fetch(request('not-a-jwt'), env)).status, 401);
    assert.equal(seen.links.length, 0);
  });
  await mocked({ order: { customerId: 'other-buyer' } }, async seen => {
    assert.equal((await worker.fetch(request(), env)).status, 403);
    assert.equal(seen.links.length, 0);
  });
});

test('global flag does not authorize unlisted restaurant or unapproved handle-only mode', async () => {
  await mocked({}, async seen => {
    const denied = await worker.fetch(request(), { ...env, INFINITEPAY_ENABLED_RESTAURANTS: '' });
    assert.equal((await denied.json()).error, 'restaurant_not_enabled');
    const noHandleOnly = await worker.fetch(request(), { ...env, INFINITEPAY_ALLOW_HANDLE_ONLY: 'false' });
    assert.equal((await noHandleOnly.json()).error, 'handle_only_payments_not_authorized');
    assert.equal(seen.links.length, 0);
  });
});

test('unapproved merchant and tampered total are refused before link creation', async () => {
  for (const config of [{ merchant: { infinitePayVerifiedHandle: 'different-handle' } }, { order: { total: 1 } }]) {
    await mocked(config, async seen => {
      assert.equal((await worker.fetch(request(), env)).status, config.order ? 409 : 403);
      assert.equal(seen.links.length, 0);
    });
  }
});

test('concurrent attempt create conflict never creates a second provider link', async () => {
  await mocked({ createConflict: true }, async seen => {
    const response = await worker.fetch(request(), env);
    assert.equal(response.status, 409);
    assert.equal((await response.json()).error, 'attempt_in_progress');
    assert.equal(seen.links.length, 0);
  });
});

test('provider failure retains locked attempt and retry does not duplicate a possible charge', async () => {
  await mocked({ linkStatus: 503 }, async seen => {
    assert.equal((await worker.fetch(request(), env)).status, 503);
    const retry = await worker.fetch(request(), env);
    assert.equal(retry.status, 409);
    assert.equal((await retry.json()).error, 'attempt_in_progress');
    assert.equal(seen.links.length, 1);
    assert.equal(seen.creates.length, 1);
  });
});

test('API-key checkout stores the exact provider validity before creating the external link', async () => {
  const keyedEnv = { ...env, INFINITEPAY_ALLOW_HANDLE_ONLY: 'false', INFINITEPAY_MERCHANTS_JSON: JSON.stringify({
    [merchantId]: { enabled: true, handle: 'store-handle', apiKey: 'inchk_synthetic' },
  }) };
  await mocked({}, async seen => {
    const response = await worker.fetch(request(), keyedEnv);
    assert.equal(response.status, 200);
    assert.equal(seen.creates[0].fields.expiresAt.timestampValue, seen.links[0].options.valid_until);
    assert.equal(seen.links[0].options.single_payment, true);
    assert.equal((await worker.fetch(request(), keyedEnv)).status, 200);
    assert.equal(seen.links.length, 1);
  });
});

test('expired provider link is refused without creating a replacement or clearing an uncertain attempt', async () => {
  for (const pending of [true, false]) {
    const prior = doc(`infinitepay_payments/mane_${orderId}`, {
      orderId, orderNsu: `mane_${orderId}`, customerId: uid, restaurantId: merchantId,
      handle: 'store-handle', amountCents: 2500, status: pending ? 'pending' : 'creating',
      expiresAt: new Date(Date.now() - 1000).toISOString(),
      ...(pending ? { checkoutUrl: 'https://checkout.infinitepay.io/expired' } : {}),
    });
    await mocked({ attempt: prior }, async seen => {
      const response = await worker.fetch(request(), env);
      assert.equal(response.status, 409);
      assert.equal((await response.json()).error, 'checkout_expired');
      assert.equal(seen.links.length, 0);
      assert.equal(seen.creates.length, 0);
      assert.equal(seen.updates.length, 0);
    });
  }
});

test('older API-key attempt without stored provider validity requires reconciliation', async () => {
  const prior = doc(`infinitepay_payments/mane_${orderId}`, {
    orderId, orderNsu: `mane_${orderId}`, customerId: uid, restaurantId: merchantId,
    handle: 'store-handle', amountCents: 2500, status: 'pending',
    checkoutUrl: 'https://checkout.infinitepay.io/legacy-link',
  });
  const keyedEnv = { ...env, INFINITEPAY_ALLOW_HANDLE_ONLY: 'false', INFINITEPAY_MERCHANTS_JSON: JSON.stringify({
    [merchantId]: { enabled: true, handle: 'store-handle', apiKey: 'inchk_synthetic' },
  }) };
  await mocked({ attempt: prior }, async seen => {
    const response = await worker.fetch(request(), keyedEnv);
    assert.equal(response.status, 409);
    assert.equal((await response.json()).error, 'attempt_in_progress');
    assert.equal(seen.links.length, 0);
    assert.equal(seen.creates.length, 0);
    assert.equal(seen.updates.length, 0);
  });
});

test('plain merchant key uses explicit receiver binding and server-priced checkout', async () => {
  const keyedEnv = {...env,
    INFINITEPAY_MERCHANTS_JSON:'inchk_synthetic_test',
    INFINITEPAY_API_KEY_RESTAURANT_ID:merchantId,
    INFINITEPAY_API_KEY_HANDLE:'store-handle',
    INFINITEPAY_ALLOW_HANDLE_ONLY:'false',
  };
  await mocked({}, async seen => {
    const response = await worker.fetch(request(), keyedEnv);
    assert.equal(response.status,200);
    assert.equal(seen.links.length,1);
    assert.equal(seen.links[0].handle,'store-handle');
    assert.equal(seen.links[0].options.single_payment,true);
    assert.equal(seen.links[0].items.reduce((n,item)=>n+item.price*item.quantity,0),2500);
  });
});

test('rejected cart logs safe reason without customer, token or order data', async () => {
  const logs=[];
  const oldWarn=console.warn;
  console.warn=(...args)=>logs.push(args);
  try {
    await mocked({order:{total:1}}, async seen => {
      const response=await worker.fetch(request(),env);
      assert.equal(response.status,409);
      assert.equal(seen.links.length,0);
      const diagnostic=JSON.parse(logs[0][1]);
      assert.deepEqual(diagnostic,{status:409,code:'price_verification_failed',reason:'order_total_mismatch'});
      assert.equal(logs[0][0],'InfinitePay checkout rejected:');
    });
  } finally {console.warn=oldWarn;}
});

test('checkout prefills server profile and ignores customer supplied in request body', async()=>{
 const profile={name:'Cliente cadastrado',email:'cliente@example.com',phone:'48999991234',address:{street:'Rua Cadastrada',number:'10',neighborhood:'Centro'}};
 await mocked({profile},async seen=>{
  const incoming=new Request('https://worker.example/checkout',{method:'POST',headers:{origin:'https://manedeliveryapp.com.br',authorization:`Bearer ${token}`,'content-type':'application/json'},body:JSON.stringify({orderId,customer:{name:'Nome falso'},address:{street:'Endereco falso'}})});
  const response=await worker.fetch(incoming,env);
  assert.equal(response.status,200);
  assert.equal(seen.links[0].customer.name,'Cliente cadastrado');
  assert.equal(seen.links[0].customer.phone_number,'+5548999991234');
  assert.equal(seen.links[0].address.street,'Rua Cadastrada');
 });
});
