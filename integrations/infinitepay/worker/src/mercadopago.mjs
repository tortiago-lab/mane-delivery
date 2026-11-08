import {accessToken,readDoc,getCatalog,identity,decode} from './checkout.mjs';
import {verifyLegacyOrderCart} from './legacy-cart.mjs';
const API='https://api.mercadopago.com';
const orders='mercadopago_test_orders';
const attempts='mercadopago_test_payments';
const idOK=x=>typeof x==='string'&&/^[A-Za-z0-9_-]{1,128}$/.test(x);
const str=x=>({stringValue:String(x)});
const integer=x=>({integerValue:String(x)});
const json=(value,status=200)=>new Response(JSON.stringify(value),{status,headers:{'content-type':'application/json','cache-control':'no-store'}});
class PaymentError extends Error {constructor(code,status=409){super(code);this.status=status;}}
function settings(env){
 if(env.MERCADOPAGO_TEST_ENABLED!=='true')throw new PaymentError('test_checkout_disabled',503);
 if(!idOK(env.MERCADOPAGO_RESTAURANT_ID)||!env.MERCADOPAGO_PUBLIC_KEY_TEST||!env.MERCADOPAGO_ACCESS_TOKEN_TEST||!env.MERCADOPAGO_TESTER_UIDS)throw new PaymentError('test_configuration_missing',503);
 return {restaurantId:env.MERCADOPAGO_RESTAURANT_ID,publicKey:env.MERCADOPAGO_PUBLIC_KEY_TEST};
}
async function buyer(request,env){
 let user;try{user=await identity(request,env);}catch{throw new PaymentError('unauthenticated',401);}
 if(!user?.uid)throw new PaymentError('unauthenticated',401);
 const allowed=(env.MERCADOPAGO_TESTER_UIDS??'').split(',').map(x=>x.trim());
 if(!allowed.includes(user.uid))throw new PaymentError('tester_not_authorized',403);
 return user;
}
async function provider(env,path,options={}){
 const response=await fetch(API+path,{...options,headers:{authorization:'Bearer '+env.MERCADOPAGO_ACCESS_TOKEN_TEST,'content-type':'application/json',...options.headers}});
 if(!response.ok)throw new PaymentError('provider_unavailable',503);
 return response.json();
}
async function receiver(env){
 const account=await provider(env,'/users/me');
 // No real-account payment creation, even if production credentials are pasted.
 if(!account.id||(!env.MERCADOPAGO_ACCESS_TOKEN_TEST.startsWith('TEST-')&&(!Array.isArray(account.tags)||!account.tags.includes('test_user'))))throw new PaymentError('test_seller_required',403);
 return String(account.id);
}
function documentName(env,collection,id){return `projects/${env.FIREBASE_PROJECT_ID}/databases/(default)/documents/${collection}/${id}`;}
async function commit(env,token,writes){
 const r=await fetch(`https://firestore.googleapis.com/v1/projects/${env.FIREBASE_PROJECT_ID}/databases/(default)/documents:commit`,{method:'POST',headers:{authorization:'Bearer '+token,'content-type':'application/json'},body:JSON.stringify({writes})});
 if(!r.ok)throw new PaymentError('state_changed_retry',409);
}
async function load(request,env,orderId){
 const config=settings(env);const user=await buyer(request,env);
 if(!idOK(orderId))throw new PaymentError('invalid_order',400);
 const token=await accessToken(env);
 const doc=await readDoc(env,token,`${orders}/${orderId}`);const order=decode(doc);
 if(!order||order.customerId!==user.uid)throw new PaymentError('order_not_owned',403);
 if(order.restaurantId!==config.restaurantId||order.paymentMethod!=='Mercado Pago (teste)'||order.testMode!==true)throw new PaymentError('invalid_test_order');
 const restaurant=decode(await readDoc(env,token,`restaurantes/${order.restaurantId}`));
 if(!restaurant||restaurant.active===false)throw new PaymentError('restaurant_unavailable');
 const profile=decode(await readDoc(env,token,`customer_profiles/${user.uid}`));
 if(!profile?.address?.neighborhood)throw new PaymentError('missing_address');
 const catalog=await getCatalog(env,token,order.restaurantId);
 let priced;try{priced=verifyLegacyOrderCart({...order,trustedNeighborhood:profile.address.neighborhood},restaurant,catalog);}catch{throw new PaymentError('price_verification_failed');}
 return {config,user,token,doc,order,priced,profile};
}
function publicPayment(payment){
 const tx=payment.point_of_interaction?.transaction_data??{};
 return {mode:'test',paymentId:String(payment.id),status:payment.status,
  ...(typeof tx.qr_code==='string'?{pixCode:tx.qr_code}:{}),
  ...(typeof tx.qr_code_base64==='string'?{pixImage:tx.qr_code_base64}:{}),
 };
}
async function reconcile(env,token,orderDoc,attemptDoc,payment,collector){
 const order=decode(orderDoc),attempt=decode(attemptDoc);
 const amount=Math.round(Number(payment.transaction_amount)*100);
 if(!Number.isFinite(payment.transaction_amount)||!Number.isSafeInteger(amount)||Math.abs(amount-payment.transaction_amount*100)>0.00001||!payment.id||payment.live_mode!==false||String(payment.collector_id)!==collector||
    payment.external_reference!==attempt.orderId||amount!==attempt.amountCents||payment.currency_id!=='BRL'||
    attempt.restaurantId!==env.MERCADOPAGO_RESTAURANT_ID||attempt.customerId!==order.customerId||attempt.collectorId!==collector||order.testMode!==true||
    (attempt.paymentId&&String(payment.id)!==attempt.paymentId))throw new PaymentError('payment_verification_failed');
 // A canceled test order never returns to awaiting/paid due to a late event.
 if(order.status==='Cancelado')throw new PaymentError('order_canceled');
 const paymentId=String(payment.id),now={timestampValue:new Date().toISOString()};
 const attemptFields={paymentId:str(paymentId),providerStatus:str(payment.status),updatedAt:now};
 const orderFields={mercadoPagoPaymentId:str(paymentId),updatedAt:now};
 if(payment.status==='approved'){
  orderFields.paymentStatus=str('Pago (teste)');orderFields.status=str('Simulação aprovada');
 }else if(order.paymentStatus!=='Pago (teste)'){
  orderFields.paymentStatus=str(payment.status==='rejected'?'Recusado (teste)':'Aguardando pagamento');
 }
 await commit(env,token,[
  {update:{name:attemptDoc.name,fields:attemptFields},updateMask:{fieldPaths:Object.keys(attemptFields)},currentDocument:{updateTime:attemptDoc.updateTime}},
  {update:{name:orderDoc.name,fields:orderFields},updateMask:{fieldPaths:Object.keys(orderFields)},currentDocument:{updateTime:orderDoc.updateTime}},
 ]);
 return publicPayment(payment);
}
export function paymentBody(form,context){
 if(!form||typeof form!=='object'||!form.payer||typeof form.payer.email!=='string'||!/^\S+@\S+\.\S+$/.test(form.payer.email)||form.payer.email.length>254)throw new PaymentError('payer_email_required',400);
 const method=form.payment_method_id;
 if(typeof method!=='string'||!/^[a-z0-9_]{1,40}$/.test(method))throw new PaymentError('invalid_payment_method',400);
 const body={transaction_amount:context.priced.amountCents/100,description:'Simulação Mané Delivery',external_reference:context.orderId,payment_method_id:method,payer:{email:form.payer.email}};
 if(method!=='pix'){
  if(typeof form.token!=='string'||!/^[A-Za-z0-9_-]{1,200}$/.test(form.token)||!Number.isInteger(form.installments)||form.installments<1||form.installments>12)throw new PaymentError('invalid_card_token',400);
  body.token=form.token;body.installments=form.installments;
  if(form.issuer_id!==undefined&&/^\d{1,20}$/.test(String(form.issuer_id)))body.issuer_id=String(form.issuer_id);
 }
 const identification=form.payer.identification;
 if(identification){
  if(!['CPF','CNPJ'].includes(identification.type)||!/^\d{11}(\d{3})?$/.test(identification.number??''))throw new PaymentError('invalid_payer_document',400);
  body.payer.identification={type:identification.type,number:identification.number};
 }
 return body;
}
async function poll(context,env,orderId,collector){
 const attemptDoc=await readDoc(env,context.token,`${attempts}/${orderId}`);const attempt=decode(attemptDoc);
 if(!attempt)return {mode:'test',status:'not_started'};
 let payment;
 if(!attempt.paymentId){
  const search=await provider(env,'/v1/payments/search?external_reference='+encodeURIComponent(orderId));
  const matches=(search.results??[]).filter(p=>p.external_reference===orderId);
  if(matches.length!==1)return {mode:'test',status:'processing'};
  payment=matches[0];
 }else payment=await provider(env,`/v1/payments/${encodeURIComponent(attempt.paymentId)}`);
 return reconcile(env,context.token,context.doc,attemptDoc,payment,collector);
}
export async function mercadoPagoRoute(request,env){
 const url=new URL(request.url);
 try{
  if(url.pathname==='/mercadopago/availability'&&request.method==='GET'){
   try{const config=settings(env);await buyer(request,env);return json({available:url.searchParams.get('restaurantId')===config.restaurantId,mode:'test'});}catch{return json({available:false,mode:'test'});}
  }
  if(request.method==='POST'&&url.pathname==='/mercadopago/webhook')return await webhook(request,env);
  const orderId=request.method==='GET'?url.searchParams.get('orderId'):null;
  if(request.method==='GET'&&['/mercadopago/config','/mercadopago/status'].includes(url.pathname)){
   const ctx=await load(request,env,orderId);const collector=await receiver(env);
   if(url.pathname.endsWith('/status'))return json(await poll(ctx,env,orderId,collector));
   return json({publicKey:ctx.config.publicKey,amount:ctx.priced.amountCents/100,mode:'test'});
  }
  if(request.method==='POST'&&url.pathname==='/mercadopago/payments'){
   const raw=await request.text();if(raw.length>12000)throw new PaymentError('invalid_request',400);
   let input;try{input=JSON.parse(raw);}catch{throw new PaymentError('invalid_request',400);}
   const ctx=await load(request,env,input.orderId);const collector=await receiver(env);
   if(ctx.order.status!=='Aguardando pagamento'||ctx.order.paymentStatus!=='Aguardando pagamento')return json(await poll(ctx,env,input.orderId,collector));
   const body=paymentBody(input.formData,{priced:ctx.priced,orderId:input.orderId});
   const name=documentName(env,attempts,input.orderId);
   let attemptDoc=await readDoc(env,ctx.token,`${attempts}/${input.orderId}`);
   if(attemptDoc){
    const attempt=decode(attemptDoc);
    if(attempt.customerId!==ctx.user.uid||attempt.restaurantId!==ctx.order.restaurantId||attempt.amountCents!==ctx.priced.amountCents||attempt.collectorId!==collector)throw new PaymentError('attempt_mismatch');
    if(attempt.paymentId)return json(await poll(ctx,env,input.orderId,collector));
    // Recover the exact request with the original idempotency key. Changing card
    // or method after a timeout is refused instead of risking a second charge.
    const digest=Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',new TextEncoder().encode(JSON.stringify(body))))).map(x=>x.toString(16).padStart(2,'0')).join('');
    if(attempt.bodyHash!==digest)throw new PaymentError('attempt_in_progress');
   }else{
    const digest=Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',new TextEncoder().encode(JSON.stringify(body))))).map(x=>x.toString(16).padStart(2,'0')).join('');
    await commit(env,ctx.token,[{update:{name,fields:{orderId:str(input.orderId),customerId:str(ctx.user.uid),restaurantId:str(ctx.order.restaurantId),collectorId:str(collector),amountCents:integer(ctx.priced.amountCents),bodyHash:str(digest),status:str('creating')}},currentDocument:{exists:false}}]);
    attemptDoc=await readDoc(env,ctx.token,`${attempts}/${input.orderId}`);
   }
   const payment=await provider(env,'/v1/payments',{method:'POST',headers:{'X-Idempotency-Key':'mane-mp-test-'+input.orderId},body:JSON.stringify(body)});
   return json(await reconcile(env,ctx.token,ctx.doc,attemptDoc,payment,collector));
  }
  return json({error:'not_found'},404);
 }catch(error){
  const code=error instanceof PaymentError?error.message:'payment_service_unavailable';
  console.warn('Mercado Pago test:',code);return json({error:code,mode:'test'},error instanceof PaymentError?error.status:503);
 }
}

async function webhook(request,env){
 settings(env);
 if(!env.MERCADOPAGO_WEBHOOK_SECRET_TEST)throw new PaymentError('webhook_not_configured',503);
 const raw=await request.text();if(raw.length>20000)throw new PaymentError('invalid_webhook',400);
 let body;try{body=JSON.parse(raw);}catch{throw new PaymentError('invalid_webhook',400);}
 const url=new URL(request.url);
 const paymentId=url.searchParams.get('data.id')??String(body.data?.id??'');
 if(!/^\d{1,30}$/.test(paymentId))throw new PaymentError('invalid_webhook',400);
 if(body.data?.id!==undefined&&String(body.data.id)!==paymentId)throw new PaymentError('invalid_webhook',400);
 const requestId=request.headers.get('x-request-id')??'';
 const signature=Object.fromEntries((request.headers.get('x-signature')??'').split(',').map(s=>s.trim().split('=')));
 if(!/^[A-Za-z0-9_-]{1,150}$/.test(requestId)||!/^\d{10,13}$/.test(signature.ts??'')||!(/^[a-f0-9]{64}$/i.test(signature.v1??'')))throw new PaymentError('invalid_webhook_signature',401);
 const timestamp=Number(signature.ts)*(signature.ts.length===10?1000:1);
 if(Math.abs(Date.now()-timestamp)>600000)throw new PaymentError('invalid_webhook_signature',401);
 const key=await crypto.subtle.importKey('raw',new TextEncoder().encode(env.MERCADOPAGO_WEBHOOK_SECRET_TEST),{name:'HMAC',hash:'SHA-256'},false,['verify']);
 const manifest=`id:${paymentId};request-id:${requestId};ts:${signature.ts};`;
 const bytes=Uint8Array.from(signature.v1.match(/../g),x=>parseInt(x,16));
 if(!await crypto.subtle.verify('HMAC',key,bytes,new TextEncoder().encode(manifest)))throw new PaymentError('invalid_webhook_signature',401);
 if(body.type&&body.type!=='payment')return json({acknowledged:true});
 const collector=await receiver(env);
 const payment=await provider(env,'/v1/payments/'+paymentId);
 if(!idOK(payment.external_reference))throw new PaymentError('unknown_payment',404);
 const token=await accessToken(env);
 const orderDoc=await readDoc(env,token,`${orders}/${payment.external_reference}`);
 const attemptDoc=await readDoc(env,token,`${attempts}/${payment.external_reference}`);
 if(!orderDoc||!attemptDoc)throw new PaymentError('unknown_payment',404);
 await reconcile(env,token,orderDoc,attemptDoc,payment,collector);
 return json({acknowledged:true,mode:'test'});
}
