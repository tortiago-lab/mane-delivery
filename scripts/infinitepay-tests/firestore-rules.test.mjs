import { after, before, test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { initializeTestEnvironment, assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { doc, setDoc, updateDoc, getDoc, serverTimestamp } from 'firebase/firestore';

const projectId = 'demo-mane-infinitepay-security';
const emulatorHost = process.env.FIRESTORE_EMULATOR_HOST;
if (!emulatorHost || !/^(127\.0\.0\.1|localhost):\d+$/.test(emulatorHost)) {
  throw new Error('Firestore Emulator local obrigatório. Nunca executar testes no Firebase real.');
}
const [host, port] = emulatorHost.split(':');
let env;
const client = () => env.authenticatedContext('cliente-teste').firestore();
const merchant = () => env.authenticatedContext('loja-uid').firestore();
const other = () => env.authenticatedContext('outra-loja-uid').firestore();
const admin = () => env.authenticatedContext('admin-uid').firestore();
const guest = () => env.unauthenticatedContext().firestore();

function order(overrides = {}) {
  return {
    source: 'customer_app',
    orderId: '#teste-1',
    customerId: 'cliente-teste',
    restaurantId: 'loja-1',
    restaurantName: 'Restaurante de teste',
    items: [{ name: 'Produto de teste', quantity: 1, unitPrice: 20, totalPrice: 20 }],
    itemCount: 1,
    subtotal: 20,
    deliveryFee: 5,
    discount: 0,
    total: 25,
    paymentMethod: 'InfinitePay',
    paymentStatus: 'Aguardando pagamento',
    status: 'Aguardando pagamento',
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
    ...overrides,
  };
}
const orderRef = (db, id) => doc(db, 'pedidos', id);

before(async () => {
  env = await initializeTestEnvironment({
    projectId,
    firestore: {
      host, port: Number(port),
      rules: readFileSync(new URL('../../firestore.rules', import.meta.url), 'utf8'),
    },
  });
  await env.withSecurityRulesDisabled(async ctx => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'admin_users', 'admin-uid'), { role: 'admin', active: true });
    await setDoc(doc(db, 'restaurant_users', 'loja-uid'), { role: 'restaurant', restaurantId: 'loja-1' });
    await setDoc(doc(db, 'restaurant_users', 'outra-loja-uid'), { role: 'restaurant', restaurantId: 'loja-2' });
    await setDoc(doc(db, 'restaurantes', 'loja-1'), {
      name: 'Restaurante de teste', infinitePayEnabled: false, infinitePayHandle: 'minha-loja',
    });
  });
});
after(async () => { if (env) await env.cleanup(); });

test('cliente cria pedido InfinitePay exclusivamente pendente', async () => {
  await assertSucceeds(setDoc(orderRef(client(), 'online-pendente'), order()));
  const saved = await assertSucceeds(getDoc(orderRef(client(), 'online-pendente')));
  assert.equal(saved.data().paymentStatus, 'Aguardando pagamento');
  assert.equal(saved.data().status, 'Aguardando pagamento');
});

test('cliente não cria pedido InfinitePay já pago ou confirmado', async () => {
  await assertFails(setDoc(orderRef(client(), 'online-falso'), order({
    status: 'Confirmado', paymentStatus: 'Pago',
  })));
});

test('cliente não injeta campos que só o servidor pode registrar', async () => {
  await assertFails(setDoc(orderRef(client(), 'online-forjado'), order({
    paymentProvider: 'infinitepay',
    infinitePayConfirmedAt: serverTimestamp(),
  })));
});

test('cliente não altera o pedido pendente para pago', async () => {
  await assertFails(updateDoc(orderRef(client(), 'online-pendente'), {
    paymentStatus: 'Pago',
    status: 'Confirmado',
  }));
});

test('loja pode visualizar seu pedido; outra loja não', async () => {
  await assertSucceeds(getDoc(orderRef(merchant(), 'online-pendente')));
  await assertFails(getDoc(orderRef(other(), 'online-pendente')));
  await assertFails(getDoc(orderRef(guest(), 'online-pendente')));
});

test('loja não antecipa confirmação ou pagamento InfinitePay', async () => {
  await assertFails(updateDoc(orderRef(merchant(), 'online-pendente'), {
    paymentStatus: 'Pago',
    status: 'Confirmado',
  }));
  await assertFails(updateDoc(orderRef(merchant(), 'online-pendente'), {
    status: 'Cancelado',
  }));
});

test('loja não altera campos financeiros verificados', async () => {
  await assertFails(updateDoc(doc(merchant(), 'restaurantes', 'loja-1'), {
    infinitePayEnabled: true,
    infinitePayVerifiedHandle: 'minha-loja',
  }));
  await assertSucceeds(updateDoc(doc(merchant(), 'restaurantes', 'loja-1'), {
    infinitePayHandle: 'handle-solicitado',
  }));
  await assertFails(updateDoc(doc(other(), 'restaurantes', 'loja-1'), {
    infinitePayHandle: 'outro',
  }));
});

test('admin consegue aprovar o recebedor InfinitePay; loja não pode trocar a verificação', async () => {
  await assertSucceeds(updateDoc(doc(admin(), 'restaurantes', 'loja-1'), {
    infinitePayEnabled: true,
    infinitePayHandle: 'handle-aprovado',
    infinitePayVerifiedHandle: 'handle-aprovado',
  }));
  await assertFails(updateDoc(doc(merchant(), 'restaurantes', 'loja-1'), {
    infinitePayVerifiedHandle: 'outra-conta',
  }));
  await assertFails(updateDoc(doc(merchant(), 'restaurantes', 'loja-1'), {
    infinitePayEnabled: false,
  }));
});

test('cliente e administrador não acessam registro interno de pagamentos do Worker', async () => {
  for (const db of [client(), merchant(), admin()]) {
    await assertFails(getDoc(doc(db, 'infinitepay_payments', 'charge-1')));
    await assertFails(setDoc(doc(db, 'infinitepay_payments', 'charge-1'), {
      paymentStatus: 'Pago',
    }));
  }
});

test('Pix tradicional continua permitindo pedido pendente', async () => {
  await assertSucceeds(setDoc(orderRef(client(), 'pix-normal'), order({
    paymentMethod: 'Pix',
  })));
  await assertSucceeds(updateDoc(orderRef(client(), 'pix-normal'), {
    status: 'Aguardando confirmação do Pix',
    paymentStatus: 'Pagamento informado pelo cliente',
    pixPaymentReportedAt: serverTimestamp(),
  }));
  await assertSucceeds(updateDoc(orderRef(merchant(), 'pix-normal'), {
    status: 'Confirmado',
  }));
});

test('dinheiro na entrega e cartão na entrega permanecem disponíveis', async () => {
  await assertSucceeds(setDoc(orderRef(client(), 'dinheiro-entrega'), order({
    paymentMethod: 'Dinheiro',
    status: 'Aguardando confirmação',
    paymentStatus: 'Pagamento na entrega',
  })));
  await assertSucceeds(setDoc(orderRef(client(), 'cartao-entrega'), order({
    paymentMethod: 'Cartão de crédito',
    status: 'Aguardando confirmação',
    paymentStatus: 'Pagamento na entrega',
  })));
});

test('loja recebe pedidos InfinitePay após confirmação feita pelo backend', async () => {
  await env.withSecurityRulesDisabled(async ctx => {
    const db = ctx.firestore();
    await setDoc(orderRef(db, 'online-verificado'), order({
      paymentProvider: 'infinitepay',
      paymentStatus: 'Pago',
      status: 'Aguardando confirmação',
    }));
  });
  await assertSucceeds(updateDoc(orderRef(merchant(), 'online-verificado'), {
    status: 'Confirmado',
  }));
  await assertFails(updateDoc(orderRef(merchant(), 'online-verificado'), {
    paymentStatus: 'Reembolsado',
  }));
});

test('usuário não autenticado não cria pedidos', async () => {
  await assertFails(setDoc(orderRef(guest(), 'anon-pedido'), order()));
});

test('sinais internos de estorno não podem ser lidos ou forjados pelo app ou painel', async () => {
  const path = ['infinitepay_payments', 'mane_online-pendente', 'reconciliation_events', 'evento-servidor'];
  await env.withSecurityRulesDisabled(async ctx => {
    await setDoc(doc(ctx.firestore(), ...path), {
      eventType: 'refunded', verificationStatus: 'unverified', requiresReconciliation: true,
    });
  });
  for (const db of [client(), merchant(), other(), admin(), guest()]) {
    await assertFails(getDoc(doc(db, ...path)));
    await assertFails(setDoc(doc(db, ...path), { verificationStatus: 'verified' }));
  }
});
