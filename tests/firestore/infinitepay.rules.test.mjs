// Testes locais contra o Firestore Emulator. Nunca acessam producao.
// Executar somente sob firebase emulators:exec (FIRESTORE_EMULATOR_HOST definido).
import test, { before, after } from 'node:test';
import { readFileSync } from 'node:fs';
import { initializeTestEnvironment, assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { doc, getDoc, setDoc, updateDoc, serverTimestamp } from 'firebase/firestore';

if (!process.env.FIRESTORE_EMULATOR_HOST) {
  throw new Error('BLOQUEADO: FIRESTORE_EMULATOR_HOST ausente; execute pelo emulador.');
}
if (!String(process.env.GCLOUD_PROJECT || 'demo-mane-infinitepay').startsWith('demo-')) {
  throw new Error('BLOQUEADO: use exclusivamente project ID demo-* no emulador.');
}

let env;
const db = uid => env.authenticatedContext(uid).firestore();
const seed = async (name, data) => env.withSecurityRulesDisabled(async ctx => {
  await setDoc(doc(ctx.firestore(), name), data);
});
let seq = 0;
const unique = prefix => prefix + '-security-' + (++seq);
const order = (paymentMethod = 'InfinitePay') => ({
  orderId: '#test-0001',
  source: 'customer_app',
  customerId: 'customer',
  restaurantId: 'rest-a',
  restaurantName: 'Restaurante A',
  items: [{ productId: 1234, name: 'Produto', quantity: 1 }],
  itemCount: 1,
  total: 25.00,
  subtotal: 20.00,
  deliveryFee: 5.00,
  discount: 0,
  deliveryAddress: 'Rua Teste, 10',
  paymentMethod,
  paymentStatus: paymentMethod === 'InfinitePay' || paymentMethod === 'Pix'
    ? 'Aguardando pagamento' : 'Pagamento na entrega',
  status: paymentMethod === 'InfinitePay' || paymentMethod === 'Pix'
    ? 'Aguardando pagamento' : 'Aguardando confirmação',
});
const createOrder = (key, data) => setDoc(doc(db('customer'), 'pedidos', key), data);

before(async () => {
  const rules = readFileSync('firestore.rules', 'utf8');
  env = await initializeTestEnvironment({
    projectId: 'demo-mane-infinitepay',
    firestore: { rules },
  });
  await seed('restaurant_users/owner', { role: 'restaurant', restaurantId: 'rest-a' });
  await seed('restaurant_users/other-owner', { role: 'restaurant', restaurantId: 'rest-b' });
  await seed('admin_users/admin', { role: 'admin', active: true });
  await seed('restaurantes/rest-a', {
    name: 'Restaurante A',
    infinitePayEnabled: false,
    infinitePayHandle: 'tag-original',
    infinitePayVerifiedHandle: '',
  });
});
after(async () => { await env?.cleanup(); });

test('Cliente pode criar pedido InfinitePay somente como aguardando pagamento', async () => {
  await assertSucceeds(createOrder(unique('online-pending'), order()));
});

test('Cliente nao pode criar pedido InfinitePay Pago ou Confirmado', async () => {
  await assertFails(createOrder(unique('forged-paid'), {
    ...order(), paymentStatus: 'Pago', status: 'Confirmado',
  }));
  await assertFails(createOrder(unique('forged-confirmed'), {
    ...order(), status: 'Confirmado',
  }));
});

test('Cliente nao pode incluir campos reservados ao Worker no novo pedido', async () => {
  for (const field of ['paymentProvider', 'infinitePayOrderNsu', 'infinitePayTransactionNsu', 'infinitePayCaptureMethod', 'infinitePayConfirmedAt']) {
    await assertFails(createOrder(unique('forged-field'), {
      ...order(), [field]: 'injected',
    }));
  }
});

test('Cliente nao pode alterar pagamento ou status depois de criar pedido InfinitePay', async () => {
  const key = unique('client-update');
  await assertSucceeds(createOrder(key, order()));
  await assertFails(updateDoc(doc(db('customer'), 'pedidos', key), {
    paymentStatus: 'Pago',
    status: 'Confirmado',
  }));
  await assertFails(updateDoc(doc(db('customer'), 'pedidos', key), {
    paymentProvider: 'infinitepay',
  }));
});

test('Cliente consegue ler o proprio pedido mas outro cliente nao', async () => {
  const key = unique('customer-read');
  await assertSucceeds(createOrder(key, order()));
  await assertSucceeds(getDoc(doc(db('customer'), 'pedidos', key)));
  await assertFails(getDoc(doc(db('intruder'), 'pedidos', key)));
});

test('Restaurante autorizado le pedido; outro restaurante nao', async () => {
  const key = unique('merchant-read');
  await assertSucceeds(createOrder(key, order()));
  await assertSucceeds(getDoc(doc(db('owner'), 'pedidos', key)));
  await assertFails(getDoc(doc(db('other-owner'), 'pedidos', key)));
});

test('Restaurante nao pode aprovar pedido nem declarar pago antes de verificacao online', async () => {
  const key = unique('merchant-forge');
  await assertSucceeds(createOrder(key, order()));
  await assertFails(updateDoc(doc(db('owner'), 'pedidos', key), { paymentStatus: 'Pago' }));
  await assertFails(updateDoc(doc(db('owner'), 'pedidos', key), { status: 'Confirmado' }));
  await assertFails(updateDoc(doc(db('owner'), 'pedidos', key), { pixPaymentConfirmedAt: serverTimestamp() }));
});

test('Apos verificacao do servidor, restaurante pode seguir o preparo sem alterar o financeiro', async () => {
  const key = unique('verified-progress');
  // Simula escrita exclusiva do backend com bypass das regras.
  await seed('pedidos/' + key, {
    ...order(),
    status: 'Confirmado',
    paymentStatus: 'Pago',
    paymentProvider: 'infinitepay',
    infinitePayOrderNsu: 'checkout-001',
  });
  await assertSucceeds(updateDoc(doc(db('owner'), 'pedidos', key), { status: 'Preparando' }));
  await assertFails(updateDoc(doc(db('owner'), 'pedidos', key), { paymentStatus: 'Aguardando pagamento' }));
});

test('Colecao financeira e inacessivel a clientes, restaurantes e administradores no SDK', async () => {
  await seed('infinitepay_payments/attempt-1', { status: 'paid' });
  for (const user of ['customer', 'owner', 'admin']) {
    await assertFails(getDoc(doc(db(user), 'infinitepay_payments', 'attempt-1')));
    await assertFails(setDoc(doc(db(user), 'infinitepay_payments', unique('attempt')), { status: 'paid' }));
    await assertFails(updateDoc(doc(db(user), 'infinitepay_payments', 'attempt-1'), { status: 'paid' }));
  }
});

test('O Pix antigo continua podendo ser criado e informado pelo cliente', async () => {
  const key = unique('legacy-pix');
  await assertSucceeds(createOrder(key, order('Pix')));
  await assertSucceeds(updateDoc(doc(db('customer'), 'pedidos', key), {
    status: 'Aguardando confirmação do Pix',
    paymentStatus: 'Pagamento informado pelo cliente',
    pixPaymentReportedAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  }));
  await assertSucceeds(updateDoc(doc(db('owner'), 'pedidos', key), { status: 'Confirmado' }));
});

test('Pagamento na entrega continua permitido; valor Pago nao pode ser enviado pelo cliente', async () => {
  await assertSucceeds(createOrder(unique('cash'), order('Dinheiro')));
  await assertFails(createOrder(unique('cash-forged'), {
    ...order('Dinheiro'), paymentStatus: 'Pago',
  }));
});

test('Restaurante pode editar a tag, mas nao pode habilitar ou verificar sua propria InfinitePay', async () => {
  const p = doc(db('owner'), 'restaurantes', 'rest-a');
  await assertSucceeds(updateDoc(p, { infinitePayHandle: 'tag-nova' }));
  await assertFails(updateDoc(p, { infinitePayEnabled: true }));
  await assertFails(updateDoc(p, { infinitePayVerifiedHandle: 'tag-nova' }));
  await assertSucceeds(updateDoc(doc(db('admin'), 'restaurantes', 'rest-a'), {
    infinitePayVerifiedHandle: 'tag-nova',
  }));
});

test('Restaurante nao pode editar pedidos de outro estabelecimento', async () => {
  const key = unique('cross-merchant');
  await assertSucceeds(createOrder(key, order()));
  await assertFails(updateDoc(doc(db('other-owner'), 'pedidos', key), { status: 'Cancelado' }));
});
