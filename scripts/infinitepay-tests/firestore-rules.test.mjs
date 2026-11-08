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

function mpTestOrder(id,overrides={}) {
  return {orderId:id,customerId:'cliente-teste',restaurantId:'loja-1',testMode:true,
    paymentMethod:'Mercado Pago (teste)',status:'Aguardando pagamento',paymentStatus:'Aguardando pagamento',
    items:[{productId:1,quantity:1,basePrice:20,unitPrice:20,totalPrice:20}],itemCount:1,
    subtotal:20,deliveryFee:5,total:25,discount:0,createdAt:serverTimestamp(),...overrides};
}
test('Mercado Pago test order can be created and read only by its buyer',async()=>{
 const id='mp-owner';
 await assertSucceeds(getDoc(doc(client(),'mercadopago_test_orders',id)));
 await assertSucceeds(setDoc(doc(client(),'mercadopago_test_orders',id),mpTestOrder(id)));
 await assertSucceeds(getDoc(doc(client(),'mercadopago_test_orders',id)));
 await assertFails(getDoc(doc(other(),'mercadopago_test_orders',id)));
 await assertFails(getDoc(doc(guest(),'mercadopago_test_orders',id)));
});
test('Mercado Pago simulations cannot impersonate a buyer, claim payment or use live mode',async()=>{
 for(const [suffix,patch] of Object.entries({paid:{paymentStatus:'Pago (teste)'},owner:{customerId:'other'},live:{testMode:false},provider:{mercadoPagoPaymentId:'100'}})){
  const id='mp-'+suffix;await assertFails(setDoc(doc(client(),'mercadopago_test_orders',id),mpTestOrder(id,patch)));
 }
});
test('customer and restaurant cannot approve or modify a Mercado Pago simulation',async()=>{
 const id='mp-no-edit';await assertSucceeds(setDoc(doc(client(),'mercadopago_test_orders',id),mpTestOrder(id)));
 for(const db of [client(),merchant(),admin()])await assertFails(updateDoc(doc(db,'mercadopago_test_orders',id),{paymentStatus:'Pago (teste)'}));
});
test('Mercado Pago attempt records are exclusively accessible to backend',async()=>{
 for(const db of [client(),merchant(),admin(),guest()]){
  await assertFails(setDoc(doc(db,'mercadopago_test_payments','attempt'),{paymentStatus:'Pago (teste)'}));
  await assertFails(getDoc(doc(db,'mercadopago_test_payments','attempt')));
 }
});
test('Mercado Pago simulation cannot be submitted as a real restaurant order',async()=>{
 await assertFails(setDoc(orderRef(client(),'mp-live-forgery'),order({paymentMethod:'Mercado Pago (teste)',status:'Aguardando pagamento',paymentStatus:'Aguardando pagamento'})));
});

test('production Mercado Pago order starts unpaid and cannot include provider proof',async()=>{
 await assertSucceeds(setDoc(orderRef(client(),'mp-production'),order({paymentMethod:'Mercado Pago'})));
 await assertFails(setDoc(orderRef(client(),'mp-production-paid'),order({paymentMethod:'Mercado Pago',paymentStatus:'Pago'})));
 await assertFails(setDoc(orderRef(client(),'mp-production-proof'),order({paymentMethod:'Mercado Pago',mercadoPagoPaymentId:'100'})));
 await assertFails(setDoc(orderRef(client(),'mp-production-delivery'),order({paymentMethod:'Mercado Pago',paymentStatus:'Pagamento na entrega',status:'Aguardando confirmação'})));
 await assertFails(updateDoc(orderRef(merchant(),'mp-production'),{status:'Confirmado',paymentStatus:'Pago'}));
});
test('only backend can confirm or refund MP; verified paid orders can advance in restaurant',async()=>{
 await env.withSecurityRulesDisabled(async ctx=>{
  await setDoc(orderRef(ctx.firestore(),'mp-paid-order'),order({paymentMethod:'Mercado Pago',paymentStatus:'Pago',status:'Aguardando confirmação',paymentProvider:'mercadopago',mercadoPagoPaymentId:'100'}));
 });
 await assertSucceeds(updateDoc(orderRef(merchant(),'mp-paid-order'),{status:'Confirmado'}));
 await assertFails(updateDoc(orderRef(merchant(),'mp-paid-order'),{status:'Cancelado'}));
 await assertFails(updateDoc(orderRef(merchant(),'mp-paid-order'),{paymentStatus:'Estornado'}));
 await assertFails(updateDoc(orderRef(client(),'mp-paid-order'),{paymentStatus:'Pago'}));
});
test('MP financial anomaly blocks fulfillment and account identity is admin controlled',async()=>{
 await env.withSecurityRulesDisabled(async ctx=>{
  await setDoc(orderRef(ctx.firestore(),'mp-review-order'),order({paymentMethod:'Mercado Pago',paymentStatus:'Pago',status:'Aguardando confirmação',paymentProvider:'mercadopago',mercadoPagoReconciliationStatus:'review_required'}));
  await setDoc(doc(ctx.firestore(),'restaurantes','loja-1'),{name:'Loja',mercadoPagoEnabled:false});
 });
 await assertFails(updateDoc(orderRef(merchant(),'mp-review-order'),{status:'Confirmado'}));
 await assertFails(updateDoc(doc(merchant(),'restaurantes','loja-1'),{mercadoPagoEnabled:true,mercadoPagoCollectorId:'42'}));
 await assertSucceeds(updateDoc(doc(admin(),'restaurantes','loja-1'),{mercadoPagoEnabled:true,mercadoPagoCollectorId:'42'}));
 await assertFails(updateDoc(doc(merchant(),'restaurantes','loja-1'),{mercadoPagoCollectorId:'99'}));
});
test('production MP attempt documents cannot be read or changed in customer/admin clients',async()=>{
 for(const db of [client(),merchant(),admin(),guest()]){
  await assertFails(getDoc(doc(db,'mercadopago_payments','mp-attempt')));
  await assertFails(setDoc(doc(db,'mercadopago_payments','mp-attempt'),{paymentId:'100'}));
 }
});
