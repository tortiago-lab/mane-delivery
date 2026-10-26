import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createHmac } from 'node:crypto';
import { createApp } from '../src/app.js';

// Fixtures exclusively for tests; never used as runtime configuration.
const verifyToken = 'test-only-verify-token';
const appSecret = 'test-only-app-secret';
const sign = body => 'sha256=' + createHmac('sha256', appSecret).update(body).digest('hex');
const silent = { info() {}, error() {} };

async function fixture(t, options = {}) {
  const app = createApp({ verifyToken, appSecret, logger: silent, ...options });
  const server = app.listen(0, '127.0.0.1');
  await new Promise(resolve => server.once('listening', resolve));
  t.after(() => new Promise(resolve => server.close(resolve)));
  const base = `http://127.0.0.1:${server.address().port}`;
  return {
    get: query => fetch(`${base}/webhooks/whatsapp?${query}`),
    post: (body, signature = sign(body), headers = {}) => fetch(`${base}/webhooks/whatsapp`, {
      method: 'POST', body, headers: {
        'Content-Type': 'application/json',
        ...(signature === null ? {} : { 'X-Hub-Signature-256': signature }), ...headers,
      },
    }),
  };
}

test('GET verifies subscription and returns exact plain-text challenge', async t => {
  const { get } = await fixture(t);
  const res = await get(new URLSearchParams({ 'hub.mode': 'subscribe',
    'hub.verify_token': verifyToken, 'hub.challenge': '001234' }));
  assert.equal(res.status, 200);
  assert.match(res.headers.get('content-type'), /^text\/plain/);
  assert.equal(await res.text(), '001234');
});

test('GET rejects incorrect, missing and repeated parameters', async t => {
  const { get } = await fixture(t);
  for (const query of [
    '', `hub.mode=subscribe&hub.verify_token=wrong&hub.challenge=1`,
    `hub.mode=other&hub.verify_token=${verifyToken}&hub.challenge=1`,
    `hub.mode=subscribe&hub.verify_token=${verifyToken}`,
    `hub.mode=subscribe&hub.verify_token=${verifyToken}&hub.verify_token=x&hub.challenge=1`,
  ]) assert.equal((await get(query)).status, 403);
});

const payload = JSON.stringify({ object: 'whatsapp_business_account', entry: [
  { changes: [{ field: 'messages', value: {
    metadata: { phone_number_id: 'fixture' },
    messages: [{ id: 'm1', type: 'text', text: { body: 'fixture' } }],
    statuses: [{ id: 'm2', status: 'delivered' }],
  } }] },
] });

test('POST routes all signed messages/statuses and logs counts only', async t => {
  const received = [];
  const logs = [];
  const { post } = await fixture(t, {
    onMessage: async (m, metadata) => received.push(['message', m.id, metadata.phone_number_id]),
    onStatus: async s => received.push(['status', s.id, s.status]),
    logger: { info: (...args) => logs.push(args), error() {} },
  });
  assert.equal((await post(payload)).status, 200);
  assert.deepEqual(received, [['message', 'm1', 'fixture'], ['status', 'm2', 'delivered']]);
  assert.deepEqual(logs, [['whatsapp_webhook_received', { messages: 1, statuses: 1 }]]);
});

test('POST rejects absent, malformed, incorrect and tampered signatures before handlers', async t => {
  let calls = 0;
  const { post } = await fixture(t, { onMessage: async () => { calls++; } });
  for (const signature of [null, '', 'sha256=ab', 'sha1=' + 'a'.repeat(64),
    'sha256=' + 'z'.repeat(64), 'sha256=' + '0'.repeat(64)]) {
    assert.equal((await post(payload, signature)).status, 403);
  }
  assert.equal((await post(payload + ' ', sign(payload))).status, 403);
  assert.equal(calls, 0);
});

test('POST signs original bytes including JSON whitespace', async t => {
  const { post } = await fixture(t);
  const body = ' { "object" : "whatsapp_business_account", "entry": [] }\n';
  assert.equal((await post(body)).status, 200);
  assert.equal((await post(body, sign(JSON.stringify(JSON.parse(body))))).status, 403);
});

test('POST validates signature before parsing JSON', async t => {
  const { post } = await fixture(t);
  assert.equal((await post('invalid-json', null)).status, 403);
  assert.equal((await post('invalid-json')).status, 400);
});

test('POST acknowledges unknown events without dispatch', async t => {
  const { post } = await fixture(t, { onMessage: () => assert.fail('unexpected message') });
  for (const body of ['null', '{}', '{"object":"other"}',
    '{"object":"whatsapp_business_account","entry":[null]}']) {
    assert.equal((await post(body)).status, 200);
  }
});

test('POST returns 500 for handler failures so Meta can retry', async t => {
  const { post } = await fixture(t, { onMessage: async () => { throw new Error('private'); } });
  const response = await post(payload);
  assert.equal(response.status, 500);
  assert.equal(await response.text(), 'Internal Server Error');
});

test('POST limits body size and rejects compressed bodies', async t => {
  const { post } = await fixture(t);
  assert.equal((await post('a'.repeat(1024 * 1024 + 1))).status, 413);
  assert.equal((await post(payload, sign(payload), { 'Content-Encoding': 'gzip' })).status, 415);
});

test('startup fails closed without either secret', () => {
  assert.throws(() => createApp({ verifyToken }), /obrigatorios/);
  assert.throws(() => createApp({ appSecret }), /obrigatorios/);
  assert.throws(() => createApp({ verifyToken: ' ', appSecret }), /obrigatorios/);
});
