import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { DEFAULT_WORKER_URL, webBuildArgs } from './infinitepay-build-config.mjs';

test('build padrão remove InfinitePay das opções de pagamento', () => {
  assert.equal(DEFAULT_WORKER_URL, '');
  assert.deepEqual(webBuildArgs({}), ['build', 'web', `--dart-define=INFINITEPAY_WORKER_URL=${DEFAULT_WORKER_URL}`]);
});
test('URL alternativa HTTPS válida é preservada', () => {
  assert.equal(webBuildArgs({ INFINITEPAY_WORKER_URL: 'https://pagamentos.example.com/' }).at(-1),
    '--dart-define=INFINITEPAY_WORKER_URL=https://pagamentos.example.com');
});
test('valor vazio desativa também o default do Flutter', () => {
  assert.equal(webBuildArgs({ INFINITEPAY_WORKER_URL: ' ' }).at(-1), '--dart-define=INFINITEPAY_WORKER_URL=');
});
test('Mercado Pago teste precisa ser habilitado explicitamente no build', () => {
  assert.equal(webBuildArgs({}).some(x => x.includes('MERCADOPAGO')), false);
  assert.ok(webBuildArgs({MERCADOPAGO_TEST_CHECKOUT:'true'}).includes('--dart-define=MERCADOPAGO_TEST_CHECKOUT=true'));
  assert.throws(() => webBuildArgs({MERCADOPAGO_TEST_CHECKOUT:'true',MERCADOPAGO_WORKER_URL:'http://unsafe.example'}));
});
test('não aceita origem insegura, credenciais, caminho ou query', () => {
  for (const url of ['http://example.com', 'https://user:pass@example.com', 'https://example.com/checkout', 'https://example.com?x=1']) {
    assert.throws(() => webBuildArgs({ INFINITEPAY_WORKER_URL: url }));
  }
});
test('build direto do Flutter e hook do Firebase usam o mesmo destino', () => {
  const service = readFileSync(new URL('../lib/services/infinitepay_checkout_service.dart', import.meta.url), 'utf8');
  assert.ok(service.includes(`'${DEFAULT_WORKER_URL}'`));
  const checkout = readFileSync(new URL('../lib/screens/checkout/checkout_screen.dart', import.meta.url), 'utf8');
  assert.ok(checkout.includes('InfinitePayCheckoutService.configuredWorkerUrl'));
  const config = JSON.parse(readFileSync(new URL('../firebase.json', import.meta.url), 'utf8').replace(/^\uFEFF/, ''));
  assert.ok(config.hosting.predeploy.includes('node scripts/build-web.mjs'));
});

test('production build requires explicit flag and cannot mix sandbox and live', () => {
  assert.ok(webBuildArgs({MERCADOPAGO_CHECKOUT:'true'}).includes('--dart-define=MERCADOPAGO_CHECKOUT=true'));
  assert.throws(() => webBuildArgs({MERCADOPAGO_TEST_CHECKOUT:'true',MERCADOPAGO_CHECKOUT:'true'}));
  assert.throws(() => webBuildArgs({MERCADOPAGO_CHECKOUT:'true',MERCADOPAGO_WORKER_URL:'https://user:secret@invalid.example'}));
});
