import { before, after, beforeEach, test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { initializeTestEnvironment, assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
// O RulesTestContext retorna o SDK Firestore compat do ambiente de testes.
const doc = (firestore, ...segments) => firestore.doc(segments.join('/'));
const setDoc = (reference, data) => reference.set(data);
const getDoc = reference => reference.get();
const updateDoc = (reference, data) => reference.update(data);
const deleteDoc = reference => reference.delete();

const firestoreRules = readFileSync(new URL('../../firestore.rules', import.meta.url), 'utf8');
const projectId = 'demo-mane-infinitepay';
const restaurantId = 'restaurante-teste';
const uidCustomer = 'cliente-teste';
const uidOther = 'cliente-outro';
const uidMerchant = 'lojista-teste';
const uidAdmin = 'admin-teste';
let env;

const userDb = uid => env.authenticatedContext(uid).firestore();
const unauthDb = () => env.unauthenticatedContext().firestore();
const orderPath = id => doc(userDb(uidCustomer), 'pedidos', id);
const orderPayload = (id, paymentMethod = 'InfinitePay') => {
  const online = paymentMethod === 'InfinitePay' || paymentMethod === 'Pix';
  return {
    source: 'customer_app',
    orderId: '#' + id,
    customerId: uidCustomer,
    restaurantId,
    restaurantName: 'Restaurante Teste',
    items: [{ name: 'Item de teste', quantity: 1, price: 2500 }],
    itemCount: 1,
    subtotal: 25,
    deliveryFee: 5,
    discount: 0,
    total: 30,
    paymentMethod,
    status: online ? 'Aguardando pagamento' : 'Aguardando confirmação',
    paymentStatus: online ? 'Aguardando pagamento' : 'Pagamento na entrega',
    createdAtClient: new Date('2026-01-01T00:00:00Z'),
  };
};
const seed = async (id, data) => {
  await env.withSecurityRulesDisabled(async (context) => {
    const firestore = context.firestore();
    await setDoc(doc(firestore, 'pedidos', id), data);
  });
};

before(async () => {
  env = await initializeTestEnvironment({
    projectId,
    firestore: { host: '127.0.0.1', port: 8086, rules: firestoreRules },
  });

});
after(async () => {
  if (env) await env.cleanup();
});
beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (context) => {
    const firestore = context.firestore();
    await setDoc(doc(firestore, 'restaurant_users', uidMerchant),
      { role: 'restaurant', restaurantId });
    await setDoc(doc(firestore, 'admin_users', uidAdmin),
      { role: 'admin', active: true });
    await setDoc(doc(firestore, 'restaurantes', restaurantId),
      { name: 'Restaurante Teste', infinitePayEnabled: false });
  });
});

test('cliente autenticado cria pedido InfinitePay somente aguardando pagamento', async () => {
  await assertSucceeds(setDoc(orderPath('ip-pendente'), orderPayload('ip-pendente')));
  const data = (await assertSucceeds(getDoc(orderPath('ip-pendente')))).data();
  assert.equal(data.paymentStatus, 'Aguardando pagamento');
});

test('cliente nao cria InfinitePay ja pago ou confirmado', async () => {
  await assertFails(setDoc(orderPath('ip-pago-falso'), {
    ...orderPayload('ip-pago-falso'), status: 'Confirmado', paymentStatus: 'Pago',
  }));
});

test('cliente nao insere campos financeiros de backend na criacao', async () => {
  for (const field of ['paymentProvider','infinitePayOrderNsu','infinitePayTransactionNsu','infinitePayCaptureMethod','infinitePayConfirmedAt']) {
    const id = 'forjado-' + field;
    await assertFails(setDoc(orderPath(id), {
      ...orderPayload(id), [field]: 'falso',
    }));
  }
});

test('cliente nao altera seu proprio pedido para Pago', async () => {
  const id = 'ip-atualizacao-falsa';
  await seed(id, orderPayload(id));
  await assertFails(updateDoc(orderPath(id), {
    paymentStatus: 'Pago', status: 'Confirmado',
  }));
});

test('outro cliente e usuario sem login nao criam pedidos em nome do cliente', async () => {
  const id = 'ip-sem-permissao';
  await assertFails(setDoc(doc(userDb(uidOther), 'pedidos', id), orderPayload(id)));
  await assertFails(setDoc(doc(unauthDb(), 'pedidos', id), orderPayload(id)));
});

test('Pix convencional ainda permite pedido pendente e comunicacao manual', async () => {
  const id = 'pix-original';
  await assertSucceeds(setDoc(orderPath(id), orderPayload(id, 'Pix')));
  await assertSucceeds(updateDoc(orderPath(id), {
    status: 'Aguardando confirmação do Pix',
    paymentStatus: 'Pagamento informado pelo cliente',
  }));
});

test('pedidos de pagamento na entrega continuam validos', async () => {
  const id = 'entrega-normal';
  await assertSucceeds(setDoc(orderPath(id),
    orderPayload(id, 'Dinheiro')));
});

test('lojista pode ler pedidos do proprio restaurante mas nao de outros', async () => {
  const id = 'pedido-da-loja';
  await seed(id, orderPayload(id));
  await assertSucceeds(getDoc(doc(userDb(uidMerchant), 'pedidos', id)));
  await seed('pedido-de-outra-loja', {
    ...orderPayload('pedido-de-outra-loja'), restaurantId: 'outra-loja',
  });
  await assertFails(getDoc(doc(userDb(uidMerchant), 'pedidos', 'pedido-de-outra-loja')));
});

test('lojista nao muda status nem marca InfinitePay nao pago como pago', async () => {
  const id = 'ip-sem-verificacao';
  await seed(id, orderPayload(id));
  const merchantOrder = doc(userDb(uidMerchant), 'pedidos', id);
  await assertFails(updateDoc(merchantOrder, { paymentStatus: 'Pago' }));
  await assertFails(updateDoc(merchantOrder, { status: 'Confirmado' }));
});

test('lojista nao altera status financeiro de pedido InfinitePay ja pago', async () => {
  const id = 'ip-pago-servidor';
  await seed(id, {
    ...orderPayload(id),
    status: 'Aguardando confirmação',
    paymentStatus: 'Pago',
    paymentProvider: 'infinitepay',
  });
  const merchantOrder = doc(userDb(uidMerchant), 'pedidos', id);
  await assertSucceeds(updateDoc(merchantOrder, { status: 'Confirmado' }));
  await assertFails(updateDoc(merchantOrder, { paymentStatus: 'Aguardando pagamento' }));
  await assertFails(updateDoc(merchantOrder, { pixPaymentConfirmedAt: new Date() }));
});

test('lojista ainda confirma pedido comum e altera dados do restaurante', async () => {
  const id = 'entrega-confirmacao';
  await seed(id, orderPayload(id, 'Dinheiro'));
  await assertSucceeds(updateDoc(doc(userDb(uidMerchant), 'pedidos', id), {
    status: 'Confirmado',
  }));
  await assertSucceeds(updateDoc(doc(userDb(uidMerchant), 'restaurantes', restaurantId), {
    name: 'Restaurante Atualizado',
    infinitePayHandle: 'tag-solicitada',
  }));
});

test('lojista nao ativa InfinitePay nem altera identidade verificada', async () => {
  const merchantRestaurant = doc(userDb(uidMerchant), 'restaurantes', restaurantId);
  await assertFails(updateDoc(merchantRestaurant, { infinitePayEnabled: true }));
  await assertFails(updateDoc(merchantRestaurant, { infinitePayVerifiedHandle: 'tag-falsa' }));
});

test('admin controla ativacao financeira da InfinitePay', async () => {
  const adminRestaurant = doc(userDb(uidAdmin), 'restaurantes', restaurantId);
  await assertSucceeds(updateDoc(adminRestaurant, {
    infinitePayEnabled: true,
    infinitePayVerifiedHandle: 'tag-aprovada',
    infinitePayHandle: 'tag-aprovada',
  }));
});

test('registros de cobranca privada negam acesso a cliente, lojista e admin SDK cliente', async () => {
  await env.withSecurityRulesDisabled(async (context) => {
    const firestore = context.firestore();
    await setDoc(doc(firestore, 'infinitepay_payments', 'cobranca-teste'),
      { amountCents: 3000, status: 'pending' });
  });
  for (const db of [userDb(uidCustomer), userDb(uidMerchant), userDb(uidAdmin)]) {
    const reference = doc(db, 'infinitepay_payments', 'cobranca-teste');
    await assertFails(getDoc(reference));
    await assertFails(updateDoc(reference, { status: 'paid' }));
    await assertFails(deleteDoc(reference));
  }
  await assertFails(setDoc(doc(userDb(uidCustomer), 'infinitepay_payments', 'nova'),
    { status: 'paid' }));
});
