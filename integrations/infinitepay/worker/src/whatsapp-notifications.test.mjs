import test from 'node:test';
import assert from 'node:assert/strict';
import {generateKeyPairSync,createHmac} from 'node:crypto';
import {dispatchWhatsappOrders, whatsappConfiguration, whatsappTemplate, whatsappRoute} from './whatsapp-notifications.mjs';
import worker from './index.js';

const project='demo-mane-whatsapp', now=Date.parse('2026-11-09T12:00:00Z'), start='2026-11-09T11:00:00Z';
const recipient={to:'5548999991234',consented:true,enabledFrom:start};
const {privateKey}=generateKeyPairSync('rsa',{modulusLength:2048,privateKeyEncoding:{type:'pkcs8',format:'pem'},publicKeyEncoding:{type:'spki',format:'pem'}});
const env={FIREBASE_PROJECT_ID:project,FIREBASE_SERVICE_ACCOUNT_JSON:JSON.stringify({project_id:project,client_email:'fixture@example.test',private_key:privateKey}),
 WHATSAPP_NOTIFICATIONS_ENABLED:'true',WHATSAPP_PHONE_NUMBER_ID:'123456789',WHATSAPP_GRAPH_VERSION:'v24.0',WHATSAPP_ACCESS_TOKEN:'fixture-not-a-real-token',
 WHATSAPP_TEMPLATE_NAME:'mane_novo_pedido_restaurante',WHATSAPP_APP_SECRET:'fixture-app-secret',WHATSAPP_WEBHOOK_VERIFY_TOKEN:'fixture-verify',
 WHATSAPP_START_AT:start,WHATSAPP_RESTAURANTS_JSON:JSON.stringify({'pizza-floripa':recipient})};
const baseOrder={source:'customer_app',restaurantId:'pizza-floripa',restaurantName:'Pizza Floripa',customerId:'buyer',createdAt:'2026-11-09T11:10:00Z',updatedAt:'2026-11-09T11:10:00Z',
 total:67,items:[{quantity:1,productName:'Quatro Queijos'}],status:'Aguardando confirmação',paymentMethod:'Dinheiro',paymentStatus:'Pagamento na entrega'};
const field=x=>typeof x==='string'?{stringValue:x}:typeof x==='number'?{doubleValue:x}:typeof x==='boolean'?{booleanValue:x}:Array.isArray(x)?{arrayValue:{values:x.map(field)}}:{mapValue:{fields:Object.fromEntries(Object.entries(x).map(([k,v])=>[k,field(v)]))}};
const value=v=>v?.stringValue??v?.timestampValue??v?.doubleValue??v?.integerValue;
const doc=(path,data)=>({name:`projects/${project}/databases/(default)/documents/${path}`,updateTime:'2026-11-09T10:00:00Z',fields:Object.fromEntries(Object.entries(data).map(([k,v])=>[k,field(v)]))});
const response=(body,status=200)=>new Response(JSON.stringify(body),{status,headers:{'content-type':'application/json'}});
async function mocked(options,run){
 const previous=globalThis.fetch, db=new Map(), seen={messages:[],requests:[]};let version=1;
 db.set('restaurantes/pizza-floripa',doc('restaurantes/pizza-floripa',{active:true}));
 for(const [id,patch] of Object.entries(options.orders??{'order-one':{}}))db.set('pedidos/'+id,doc('pedidos/'+id,{...baseOrder,...patch}));
 if(options.proof)db.set('mercadopago_payments/order-one',doc('mercadopago_payments/order-one',options.proof));
 globalThis.fetch=async(input,opts={})=>{
  const url=String(input);seen.requests.push(url);
  if(url==='https://oauth2.googleapis.com/token')return response({access_token:'fixture-access'});
  if(url.startsWith('https://graph.facebook.com/')){
   seen.messages.push(JSON.parse(opts.body));
   if(options.graphThrows)throw Error('synthetic network timeout');
   if(options.graphStatus&&options.graphStatus!==200)return response({error:{code:options.graphStatus}},options.graphStatus);
   return response({messages:[{id:'wamid.fixture'}]});
  }
  const marker='/documents', i=url.indexOf(marker);
  if(i<0)throw Error('Unexpected fixture URL');
  const suffix=url.slice(i+marker.length);
  if(suffix===':runQuery'){
   const q=JSON.parse(opts.body).structuredQuery, collection=q.from[0].collectionId;
   let docs=[...db.entries()].filter(([p])=>p.startsWith(collection+'/')).map(([,d])=>d);
   if(collection==='pedidos'){
    const bounds=q.where.compositeFilter.filters.map(x=>x.fieldFilter);
    docs=docs.filter(d=>Date.parse(value(d.fields.updatedAt))>=Date.parse(bounds[0].value.timestampValue)&&Date.parse(value(d.fields.updatedAt))<=Date.parse(bounds[1].value.timestampValue));
    docs.sort((a,b)=>Date.parse(value(a.fields.updatedAt))-Date.parse(value(b.fields.updatedAt))||a.name.localeCompare(b.name));
    if(q.startAt){const [t,n]=q.startAt.values;docs=docs.filter(d=>Date.parse(value(d.fields.updatedAt))>Date.parse(t.timestampValue)||(Date.parse(value(d.fields.updatedAt))===Date.parse(t.timestampValue)&&d.name>n.referenceValue));}
   }else if(q.where?.fieldFilter)docs=docs.filter(d=>value(d.fields.messageId)===q.where.fieldFilter.value.stringValue);
   return response(docs.slice(0,q.limit).map(document=>({document})));
  }
  if(suffix===':commit'){
   const writes=JSON.parse(opts.body).writes;
   for(const w of writes){const p=w.update.name.split('/documents/')[1],old=db.get(p);
    if(w.currentDocument?.exists===false&&old)return response({},409);
    if(w.currentDocument?.updateTime&&old?.updateTime!==w.currentDocument.updateTime)return response({},409);
    if(options.claimConflict&&p.startsWith('whatsapp_order_notifications/'))return response({},409);
   }
   for(const w of writes){const p=w.update.name.split('/documents/')[1],old=db.get(p);
    db.set(p,{name:w.update.name,fields:w.updateMask?{...old.fields,...w.update.fields}:w.update.fields,updateTime:new Date(now+version++).toISOString()});
   }
   return response({});
  }
  const found=db.get(decodeURIComponent(suffix.slice(1)));return found?response(found):response({},404);
 };
 try{await run({db,seen,options});}finally{globalThis.fetch=previous;}
}

test('disabled notification dispatcher performs no reads or external sends',async()=>mocked({},async({seen})=>{
 assert.deepEqual(await dispatchWhatsappOrders({...env,WHATSAPP_NOTIFICATIONS_ENABLED:'false'},{now}),{enabled:false});assert.equal(seen.requests.length,0);
}));
test('missing credentials or unconsented recipients fail before any external request',async()=>mocked({},async({seen})=>{
 assert.throws(()=>whatsappConfiguration({...env,WHATSAPP_ACCESS_TOKEN:''}),/configuration_missing/);
 assert.throws(()=>whatsappConfiguration({...env,WHATSAPP_RESTAURANTS_JSON:JSON.stringify({'pizza-floripa':{...recipient,consented:false}})}),/recipients_invalid/);
 assert.equal(seen.requests.length,0);
}));
test('cash order sends official template to the server-configured recipient once',async()=>mocked({},async({db,seen})=>{
 await dispatchWhatsappOrders(env,{now});assert.equal(seen.messages.length,1);
 const m=seen.messages[0];assert.equal(m.to,recipient.to);assert.equal(m.type,'template');assert.equal(m.template.language.code,'pt_BR');
 assert.equal(value(db.get('whatsapp_order_notifications/order-one').fields.status),'accepted');
 db.get('pedidos/order-one').fields.updatedAt=field('2026-11-09T11:30:00Z');
 await dispatchWhatsappOrders(env,{now});assert.equal(seen.messages.length,1);
}));
test('orders prior to activation, canceled, sandbox, pending and manual Pix do not send',async()=>{
 for(const patch of [{createdAt:'2026-11-08T11:00:00Z'},{status:'Cancelado'},{testMode:true},{paymentMethod:'Mercado Pago',paymentStatus:'Aguardando pagamento'},{paymentMethod:'Pix',paymentStatus:'Pagamento informado pelo cliente'},{restaurantId:'not-enabled'}])await mocked({orders:{'order-one':patch}},async({seen})=>{
  await dispatchWhatsappOrders(env,{now});assert.equal(seen.messages.length,0);
 });
});
const paidOrder={paymentMethod:'Mercado Pago',paymentStatus:'Pago',paymentProvider:'mercadopago',mercadoPagoPaymentId:'100'};
const proof={mode:'production',providerStatus:'approved',paymentId:'100',orderId:'order-one',restaurantId:'pizza-floripa',customerId:'buyer',amountCents:6700};
test('online paid status requires a matching private production payment proof',async()=>{
 for(const badProof of [undefined,{...proof,mode:'test'},{...proof,amountCents:1},{...proof,providerStatus:'pending'},{...proof,customerId:'other'}])await mocked({orders:{'order-one':paidOrder},proof:badProof},async({seen})=>{
  await dispatchWhatsappOrders(env,{now});assert.equal(seen.messages.length,0);
 });
});
test('late payment confirmation is picked up after the pending order cursor advanced',async()=>mocked({orders:{'order-one':{paymentMethod:'Mercado Pago',paymentStatus:'Aguardando pagamento'}},proof},async({db,seen})=>{
 await dispatchWhatsappOrders(env,{now});assert.equal(seen.messages.length,0);
 db.set('pedidos/order-one',doc('pedidos/order-one',{...baseOrder,...paidOrder,updatedAt:'2026-11-09T11:45:00Z'}));
 await dispatchWhatsappOrders(env,{now});assert.equal(seen.messages.length,1);
 assert.equal(seen.messages[0].template.components[0].parameters[3].text,'Pagamento online confirmado');
}));
test('concurrent claim conflicts cannot submit a message',async()=>mocked({claimConflict:true},async({seen})=>{
 await dispatchWhatsappOrders(env,{now});assert.equal(seen.messages.length,0);
}));
test('ambiguous timeout is retained for reconciliation, never blindly resent',async()=>mocked({graphThrows:true},async({db,seen})=>{
 await dispatchWhatsappOrders(env,{now});assert.equal(value(db.get('whatsapp_order_notifications/order-one').fields.status),'uncertain');
 db.get('pedidos/order-one').fields.updatedAt=field('2026-11-09T11:50:00Z');
 await dispatchWhatsappOrders(env,{now});assert.equal(seen.messages.length,1);
}));
test('explicit rate limit may retry after cooldown without advancing past the order',async()=>mocked({graphStatus:429},async({db,seen,options})=>{
 await dispatchWhatsappOrders(env,{now});assert.equal(seen.messages.length,1);
 await dispatchWhatsappOrders(env,{now:now+30000});assert.equal(seen.messages.length,1);
 options.graphStatus=200;await dispatchWhatsappOrders(env,{now:now+61000});assert.equal(seen.messages.length,2);
 assert.equal(value(db.get('whatsapp_order_notifications/order-one').fields.status),'accepted');
}));
test('future updatedAt cannot poison the notification cursor',async()=>mocked({orders:{'order-one':{updatedAt:'2099-01-01T00:00:00Z'}}},async({db,seen})=>{
 await dispatchWhatsappOrders(env,{now});assert.equal(seen.messages.length,0);assert.equal(db.has('whatsapp_dispatch_state/main'),false);
}));
function signedReceipt(status='delivered',recipientId=recipient.to){
 const body=JSON.stringify({entry:[{changes:[{value:{metadata:{phone_number_id:env.WHATSAPP_PHONE_NUMBER_ID},statuses:[{id:'wamid.fixture',status,recipient_id:recipientId,biz_opaque_callback_data:'mane-order:order-one'}]}}]}]});
 return new Request('https://worker.test/whatsapp/webhook',{method:'POST',headers:{'x-hub-signature-256':'sha256='+createHmac('sha256',env.WHATSAPP_APP_SECRET).update(body).digest('hex')},body});
}
test('signed delivery receipts advance state and old sent events cannot regress it',async()=>mocked({},async({db})=>{
 await dispatchWhatsappOrders(env,{now});assert.equal((await whatsappRoute(signedReceipt(),env)).status,200);
 assert.equal(value(db.get('whatsapp_order_notifications/order-one').fields.status),'delivered');
 await whatsappRoute(signedReceipt('sent'),env);assert.equal(value(db.get('whatsapp_order_notifications/order-one').fields.status),'delivered');
 await whatsappRoute(signedReceipt('read','5511999990000'),env);assert.equal(value(db.get('whatsapp_order_notifications/order-one').fields.status),'delivered');
}));
test('unsigned status webhooks and wrong verification token are rejected before reads',async()=>mocked({},async({seen})=>{
 const r=await whatsappRoute(new Request('https://worker.test/whatsapp/webhook',{method:'POST',body:'{}'}),env);
 assert.equal(r.status,401);assert.equal(seen.requests.length,0);
 assert.equal((await whatsappRoute(new Request('https://worker.test/whatsapp/webhook?hub.mode=subscribe&hub.verify_token=wrong&hub.challenge=123'),env)).status,403);
 const ok=await whatsappRoute(new Request('https://worker.test/whatsapp/webhook?hub.mode=subscribe&hub.verify_token=fixture-verify&hub.challenge=123'),env);assert.equal(await ok.text(),'123');
}));
test('health exposes only configuration booleans, never recipient or credentials',async()=>{
 const r=await worker.fetch(new Request('https://worker.test/whatsapp/health'),env);
 assert.deepEqual(await r.json(),{enabled:true,configured:true});
});
test('template excludes customer phone, address and private data from the WhatsApp alert',()=>{
 const payload=JSON.stringify(whatsappTemplate({...baseOrder,customerPhone:'DO_NOT_FORWARD',deliveryAddress:'PRIVATE_ADDRESS'},'order-one',recipient,whatsappConfiguration(env)));
 assert.equal(payload.includes('DO_NOT_FORWARD'),false);assert.equal(payload.includes('PRIVATE_ADDRESS'),false);
});

test('same-timestamp batches resume by ID without losing or repeating orders',async()=>mocked({orders:Object.fromEntries(Array.from({length:12},(_,i)=>['order-'+String(i).padStart(2,'0'),{}]))},async({seen})=>{
 for(let i=0;i<3;i++){
  const before=seen.requests.length;
  await dispatchWhatsappOrders(env,{now});
  assert.ok(seen.requests.length-before<=50,'bounded Cloudflare subrequests');
 }
 assert.equal(seen.messages.length,12);
 assert.equal(new Set(seen.messages.map(m=>m.biz_opaque_callback_data)).size,12);
}));
test('interrupted sends become uncertain without a second API submission',async()=>mocked({},async({db,seen})=>{
 db.set('whatsapp_order_notifications/order-one',doc('whatsapp_order_notifications/order-one',{status:'sending',recipient:recipient.to,senderId:env.WHATSAPP_PHONE_NUMBER_ID,startedAt:new Date(now-1000).toISOString()}));
 await dispatchWhatsappOrders(env,{now});assert.equal(seen.messages.length,0);
 await dispatchWhatsappOrders(env,{now:now+120000});assert.equal(seen.messages.length,0);
 assert.equal(value(db.get('whatsapp_order_notifications/order-one').fields.status),'uncertain');
}));
test('oversized unsigned callback is bounded before any backend access',async()=>mocked({},async({seen})=>{
 const request=new Request('https://worker.test/whatsapp/webhook',{method:'POST',body:'x'.repeat(65537)});
 assert.equal((await whatsappRoute(request,env)).status,413);
 assert.equal(seen.requests.length,0);
}));
test('scheduled entry point stays inert until enabled',async()=>mocked({},async({seen})=>{
 let running;
 worker.scheduled({}, {...env,WHATSAPP_NOTIFICATIONS_ENABLED:'false'}, {waitUntil:value=>{running=value;}});
 await running;assert.equal(seen.requests.length,0);
}));
