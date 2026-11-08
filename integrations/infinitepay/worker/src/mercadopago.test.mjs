import test from 'node:test';
import assert from 'node:assert/strict';
import {generateKeyPairSync,createHmac} from 'node:crypto';
import {exportJWK,importSPKI,importPKCS8,SignJWT} from 'jose';
import worker from './index.js';
import {hashId} from './legacy-cart.mjs';
const project='demo-mane-mp';
const {privateKey,publicKey}=generateKeyPairSync('rsa',{modulusLength:2048,privateKeyEncoding:{type:'pkcs8',format:'pem'},publicKeyEncoding:{type:'spki',format:'pem'}});
const jwk={...await exportJWK(await importSPKI(publicKey,'RS256')),kid:'mp-key',use:'sig',alg:'RS256'};
const token=await new SignJWT({user_id:'buyer'}).setProtectedHeader({alg:'RS256',kid:'mp-key'}).setIssuer(`https://securetoken.google.com/${project}`).setAudience(project).setSubject('buyer').setIssuedAt().setExpirationTime('1h').sign(await importPKCS8(privateKey,'RS256'));
const env={FIREBASE_PROJECT_ID:project,FIREBASE_SERVICE_ACCOUNT_JSON:JSON.stringify({project_id:project,client_email:'fixture@example.com',private_key:privateKey}),MERCADOPAGO_TEST_ENABLED:'true',MERCADOPAGO_RESTAURANT_ID:'pizza-floripa',MERCADOPAGO_PUBLIC_KEY_TEST:'TEST-public',MERCADOPAGO_ACCESS_TOKEN_TEST:'TEST-secret',MERCADOPAGO_TESTER_UIDS:'buyer',MERCADOPAGO_WEBHOOK_SECRET_TEST:'fixture-secret',ALLOWED_ORIGINS:'https://mane.example'};
const field=x=>typeof x==='string'?{stringValue:x}:typeof x==='number'?{doubleValue:x}:typeof x==='boolean'?{booleanValue:x}:Array.isArray(x)?{arrayValue:{values:x.map(field)}}:{mapValue:{fields:Object.fromEntries(Object.entries(x).map(([k,v])=>[k,field(v)]))}};
const doc=(collection,id,data)=>({name:`projects/${project}/databases/(default)/documents/${collection}/${id}`,updateTime:'2026-11-08T00:00:00.000Z',fields:Object.fromEntries(Object.entries(data).map(([k,v])=>[k,field(v)]))});
const order={orderId:'order-mp',customerId:'buyer',restaurantId:'pizza-floripa',testMode:true,paymentMethod:'Mercado Pago (teste)',status:'Aguardando pagamento',paymentStatus:'Aguardando pagamento',items:[{productId:hashId('sku'),quantity:1,basePrice:20,unitPrice:20,totalPrice:20,extras:[]}],itemCount:1,subtotal:20,deliveryFee:5,total:25,discount:0};
const payment={id:100,collector_id:42,live_mode:false,status:'approved',external_reference:'order-mp',transaction_amount:25,currency_id:'BRL'};
const json=(x,status=200)=>new Response(JSON.stringify(x),{status,headers:{'content-type':'application/json'}});
const form={payment_method_id:'pix',payer:{email:'test_buyer@example.com'}};
const req=(path,body)=>new Request('https://worker.example/mercadopago/'+path,{method:body?'POST':'GET',headers:{origin:'https://mane.example',authorization:'Bearer '+token,'content-type':'application/json'},...(body?{body:JSON.stringify(body)}:{})});
async function mocked(options,run){
 const previous=globalThis.fetch;
 const seen={charges:[],commits:[],requests:[],providerPayment:{...payment,...options.payment},order:doc('mercadopago_test_orders','order-mp',{...order,...options.order}),attempt:null};
 globalThis.fetch=async(input,opts={})=>{
  const url=String(input);seen.requests.push(url);
  if(url.includes('www.googleapis.com/service_accounts/v1/jwk/'))return json({keys:[jwk]});
  if(url==='https://oauth2.googleapis.com/token')return json({access_token:'fixture-firebase'});
  if(url==='https://api.mercadopago.com/users/me')return json(options.seller??{id:42,tags:['test_user']});
  if(url.endsWith('/documents/mercadopago_test_orders/order-mp'))return json(seen.order);
  if(url.endsWith('/documents/restaurantes/pizza-floripa'))return json(doc('restaurantes','pizza-floripa',{active:true,deliveryFees:{Centro:5}}));
  if(url.endsWith('/documents/customer_profiles/buyer'))return json(doc('customer_profiles','buyer',{address:{neighborhood:'Centro'}}));
  if(url.endsWith('/documents:runQuery'))return json([{document:doc('produtos','sku',{restaurantId:'pizza-floripa',name:'Produto',price:20})}]);
  if(url.endsWith('/documents/mercadopago_test_payments/order-mp'))return seen.attempt?json(seen.attempt):json({},404);
  if(url.endsWith('/documents:commit')){
   const {writes}=JSON.parse(opts.body);seen.commits.push(writes);
   if(options.conflict)return json({},409);
   for(const w of writes){
    if(w.update.name.includes('/mercadopago_test_payments/')){
     if(!seen.attempt)seen.attempt={name:w.update.name,fields:{},updateTime:'2026-11-08T00:00:00.001Z'};
     Object.assign(seen.attempt.fields,w.update.fields);
    }else if(w.update.name.includes('/mercadopago_test_orders/'))Object.assign(seen.order.fields,w.update.fields);
    else throw Error('Writes outside test collections');
   }return json({});
  }
  if(url==='https://api.mercadopago.com/v1/payments'){
   assert.equal(opts.headers['X-Idempotency-Key'],'mane-mp-test-order-mp');seen.charges.push(JSON.parse(opts.body));
   if(options.timeout)throw Error('fixture timeout');return json(seen.providerPayment);
  }
  if(url.startsWith('https://api.mercadopago.com/v1/payments/search?'))return json({results:options.recovery?[{...payment,...options.payment}]:[]});
  if(url==='https://api.mercadopago.com/v1/payments/100')return json(seen.providerPayment);
  throw Error('Unexpected synthetic request: '+url);
 };
 try{await run(seen);}finally{globalThis.fetch=previous;}
}
test('disabled MP does not contact any external service',async()=>mocked({},async seen=>{
 const r=await worker.fetch(req('payments',{orderId:'order-mp',formData:form}),{...env,MERCADOPAGO_TEST_ENABLED:'false'});
 assert.equal(r.status,503);assert.equal(seen.requests.length,0);
}));
test('MP availability is restricted to tester and restaurant',async()=>mocked({},async()=>{
 const denied=await worker.fetch(req('availability?restaurantId=pizza-floripa'),{...env,MERCADOPAGO_TESTER_UIDS:'other'});assert.equal((await denied.json()).available,false);
 const allowed=await worker.fetch(req('availability?restaurantId=pizza-floripa'),env);assert.equal((await allowed.json()).available,true);
}));
test('MP config exposes public key and trusted amount only',async()=>mocked({},async()=>{
 const r=await worker.fetch(req('config?orderId=order-mp'),env);assert.equal(r.status,200);assert.deepEqual(await r.json(),{publicKey:'TEST-public',amount:25,mode:'test'});
}));
test('MP uses server amount, verifies payment, writes only tests and reuses payment on retry',async()=>mocked({},async seen=>{
 const body={orderId:'order-mp',formData:{...form,transaction_amount:1,external_reference:'wrong',collector_id:999}};
 const r=await worker.fetch(req('payments',body),env);assert.equal(r.status,200);assert.equal((await r.json()).status,'approved');
 assert.equal(seen.charges[0].transaction_amount,25);assert.equal(seen.charges[0].external_reference,'order-mp');assert.equal(seen.charges[0].collector_id,undefined);assert.equal(seen.order.fields.paymentStatus.stringValue,'Pago (teste)');
 assert.equal((await worker.fetch(req('payments',body),env)).status,200);assert.equal(seen.charges.length,1);
}));
test('real seller accounts are refused before payment creation',async()=>mocked({seller:{id:42,tags:[]}},async seen=>{
 const r=await worker.fetch(req('payments',{orderId:'order-mp',formData:form}),{...env,MERCADOPAGO_ACCESS_TOKEN_TEST:'APP_USR-real-fixture'});assert.equal(r.status,403);assert.equal((await r.json()).error,'test_seller_required');assert.equal(seen.charges.length,0);
}));
for(const wrong of [{live_mode:true},{collector_id:99},{transaction_amount:1},{external_reference:'other'},{currency_id:'USD'}])test('mismatched payment cannot approve '+JSON.stringify(wrong),async()=>mocked({payment:wrong},async seen=>{
 assert.equal((await worker.fetch(req('payments',{orderId:'order-mp',formData:form}),env)).status,409);assert.equal(seen.order.fields.paymentStatus.stringValue,'Aguardando pagamento');
}));
test('another owner and tampered cart are refused before payment creation',async()=>{
 for(const patch of [{customerId:'other'},{total:1}])await mocked({order:patch},async seen=>{
  assert.ok([403,409].includes((await worker.fetch(req('payments',{orderId:'order-mp',formData:form}),env)).status));assert.equal(seen.charges.length,0);
 });
});
test('timeout recovers by provider lookup without making a second payment',async()=>mocked({timeout:true,recovery:true},async seen=>{
 assert.equal((await worker.fetch(req('payments',{orderId:'order-mp',formData:form}),env)).status,503);
 const wrong=await worker.fetch(req('payments',{orderId:'order-mp',formData:{...form,payer:{email:'changed@example.com'}}}),env);assert.equal((await wrong.json()).error,'attempt_in_progress');
 const recovered=await worker.fetch(req('status?orderId=order-mp'),env);assert.equal(recovered.status,200);assert.equal((await recovered.json()).status,'approved');assert.equal(seen.charges.length,1);
}));
test('unsigned webhook cannot confirm any payment',async()=>mocked({},async seen=>{
 const r=await worker.fetch(new Request('https://worker.example/mercadopago/webhook',{method:'POST',body:JSON.stringify({type:'payment',data:{id:100}})}),env);assert.equal(r.status,401);assert.equal(seen.commits.length,0);
}));
test('signed webhook still verifies the provider before confirming',async()=>mocked({payment:{status:'pending'}},async seen=>{
 await worker.fetch(req('payments',{orderId:'order-mp',formData:form}),env);
 seen.providerPayment.status='approved';
 const ts=String(Math.floor(Date.now()/1000)),rid='test-request';
 const v1=createHmac('sha256',env.MERCADOPAGO_WEBHOOK_SECRET_TEST).update(`id:100;request-id:${rid};ts:${ts};`).digest('hex');
 const r=await worker.fetch(new Request('https://worker.example/mercadopago/webhook?data.id=100',{method:'POST',headers:{'x-request-id':rid,'x-signature':`ts=${ts},v1=${v1}`},body:JSON.stringify({type:'payment',data:{id:100}})}),env);
 assert.equal(r.status,200);assert.equal((await r.json()).acknowledged,true);assert.equal(seen.charges.length,1);assert.equal(seen.order.fields.paymentStatus.stringValue,'Pago (teste)');
}));
test('card payment forwards SDK token instead of card number or security code',async()=>mocked({},async seen=>{
 const r=await worker.fetch(req('payments',{orderId:'order-mp',formData:{payment_method_id:'visa',token:'fixture-card-token',installments:1,card_number:'DO_NOT_FORWARD',security_code:'DO_NOT_FORWARD',payer:{email:'fixture@example.com',identification:{type:'CPF',number:'12345678909'}}}}),env);
 assert.equal(r.status,200);assert.equal(seen.charges[0].token,'fixture-card-token');assert.equal(seen.charges[0].card_number,undefined);assert.equal(seen.charges[0].security_code,undefined);
}));
