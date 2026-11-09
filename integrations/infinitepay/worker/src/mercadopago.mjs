import {accessToken,readDoc,getCatalog,identity,decode} from './checkout.mjs';
import {verifyLegacyOrderCart} from './legacy-cart.mjs';
import {checkoutCustomerData} from './checkout-customer-data.mjs';
const API='https://api.mercadopago.com';
const idOK=x=>typeof x==='string'&&/^[A-Za-z0-9_-]{1,128}$/.test(x);
const str=x=>({stringValue:String(x)});
const integer=x=>({integerValue:String(x)});
const json=(value,status=200)=>new Response(JSON.stringify(value),{status,headers:{'content-type':'application/json','cache-control':'no-store'}});
class PaymentError extends Error {constructor(code,status=409){super(code);this.status=status;}}
function settings(env,{allowDisabled=false}={}){
 const mode=env.MERCADOPAGO_MODE??'test';
 if(!['test','production'].includes(mode))throw new PaymentError('invalid_payment_mode',503);
 const live=mode==='production',enabled=env[live?'MERCADOPAGO_ENABLED':'MERCADOPAGO_TEST_ENABLED']==='true';
 if(!enabled&&!allowDisabled)throw new PaymentError(live?'checkout_disabled':'test_checkout_disabled',503);
 const token=env[live?'MERCADOPAGO_ACCESS_TOKEN':'MERCADOPAGO_ACCESS_TOKEN_TEST'];
 const publicKey=env[live?'MERCADOPAGO_PUBLIC_KEY':'MERCADOPAGO_PUBLIC_KEY_TEST']??'';
 const webhookSecret=env[live?'MERCADOPAGO_WEBHOOK_SECRET':'MERCADOPAGO_WEBHOOK_SECRET_TEST'];
 const restaurantId=env.MERCADOPAGO_RESTAURANT_ID;
 if(!idOK(restaurantId)||typeof token!=='string'||!token.trim()||
    (live&&(!/^\d{1,30}$/.test(env.MERCADOPAGO_COLLECTOR_ID??'')||!webhookSecret))||
    (!live&&!env.MERCADOPAGO_TESTER_UIDS))throw new PaymentError(live?'production_configuration_missing':'test_configuration_missing',503);
 return {mode,live,enabled,token,publicKey,webhookSecret,restaurantId,
  collectorId:live?env.MERCADOPAGO_COLLECTOR_ID:null,
  orders:live?'pedidos':'mercadopago_test_orders',attempts:live?'mercadopago_payments':'mercadopago_test_payments',
  method:live?'Mercado Pago':'Mercado Pago (teste)'};
}
async function buyer(request,env,config){
 let user;try{user=await identity(request,env);}catch{throw new PaymentError('unauthenticated',401);}
 if(!user?.uid)throw new PaymentError('unauthenticated',401);
 if(!config.live&&!(env.MERCADOPAGO_TESTER_UIDS??'').split(',').map(x=>x.trim()).includes(user.uid))throw new PaymentError('tester_not_authorized',403);
 return user;
}
async function provider(config,path,options={}){
 const response=await fetch(API+path,{...options,headers:{authorization:'Bearer '+config.token,'content-type':'application/json',...options.headers}});
 if(!response.ok){
  if(path==='/v1/payments'&&options.method==='POST'&&[400,401,403,422].includes(response.status)){
   const error=new PaymentError('payment_data_rejected',400);error.definitive=true;throw error;
  }
  throw new PaymentError('provider_unavailable',503);
 }
 return response.json();
}
async function receiver(config){
 const account=await provider(config,'/users/me');
 const testAccount=Array.isArray(account.tags)&&account.tags.includes('test_user');
 if(!account.id)throw new PaymentError('receiver_not_verified',403);
 if(config.live){
  if(account.country_id!=='BR'||config.token.startsWith('TEST-')||testAccount||String(account.id)!==config.collectorId)throw new PaymentError('receiver_not_verified',403);
 }else if(!config.token.startsWith('TEST-')&&!testAccount)throw new PaymentError('test_seller_required',403);
 return String(account.id);
}
function approvedRestaurant(restaurant,config){
 return restaurant&&restaurant.active!==false&&(!config.live||
  (restaurant.mercadoPagoEnabled===true&&restaurant.mercadoPagoCollectorId===config.collectorId));
}
function documentName(env,collection,id){return `projects/${env.FIREBASE_PROJECT_ID}/databases/(default)/documents/${collection}/${id}`;}
async function commit(env,token,writes){
 const r=await fetch(`https://firestore.googleapis.com/v1/projects/${env.FIREBASE_PROJECT_ID}/databases/(default)/documents:commit`,{method:'POST',headers:{authorization:'Bearer '+token,'content-type':'application/json'},body:JSON.stringify({writes})});
 if(!r.ok)throw new PaymentError('state_changed_retry',409);
}
function cents(value){
 const amount=Math.round(value*100);
 if(typeof value!=='number'||!Number.isFinite(value)||!Number.isSafeInteger(amount)||amount<0||Math.abs(amount-value*100)>0.00001)throw new PaymentError('invalid_amount');
 return amount;
}
async function load(request,env,orderId,{allowUnavailable=false}={}){
 const config=settings(env,{allowDisabled:true});const user=await buyer(request,env,config);
 if(!idOK(orderId))throw new PaymentError('invalid_order',400);
 const token=await accessToken(env),doc=await readDoc(env,token,`${config.orders}/${orderId}`),order=decode(doc);
 if(!order||order.customerId!==user.uid)throw new PaymentError('order_not_owned',403);
 if(order.restaurantId!==config.restaurantId||order.paymentMethod!==config.method||
   (config.live?order.testMode===true:order.testMode!==true))throw new PaymentError('invalid_payment_order');
 const restaurant=decode(await readDoc(env,token,`restaurantes/${order.restaurantId}`));
 const attemptDoc=await readDoc(env,token,`${config.attempts}/${orderId}`),attempt=decode(attemptDoc);
 // Existing charges remain reconcilable after a store is disabled or its menu changes.
 if(!attempt&&!allowUnavailable&&!approvedRestaurant(restaurant,config))throw new PaymentError('restaurant_not_approved',403);
 if(attempt&&(attempt.orderId!==orderId||attempt.customerId!==user.uid||attempt.restaurantId!==order.restaurantId||attempt.amountCents!==cents(order.total)||
   (config.live&&(attempt.mode!=='production'||attempt.collectorId!==config.collectorId))))throw new PaymentError('attempt_mismatch');
 return {config,user,token,doc,order,orderId,restaurant,attemptDoc,attempt};
}
async function price(context,env){
 if(context.attempt)return {amountCents:context.attempt.amountCents};
 const profile=decode(await readDoc(env,context.token,`customer_profiles/${context.user.uid}`));
 if(!profile?.address?.neighborhood)throw new PaymentError('missing_address');
 context.profile=profile;
 const catalog=await getCatalog(env,context.token,context.order.restaurantId);
 try{return verifyLegacyOrderCart({...context.order,trustedNeighborhood:profile.address.neighborhood},context.restaurant,catalog);}
 catch{throw new PaymentError('price_verification_failed');}
}
function publicPayment(payment,config,extra={}){
 const tx=payment.point_of_interaction?.transaction_data??{};
 return {mode:config.mode,paymentId:String(payment.id),status:payment.status,...extra,
  ...(typeof tx.qr_code==='string'?{pixCode:tx.qr_code}:{}),
  ...(typeof tx.qr_code_base64==='string'?{pixImage:tx.qr_code_base64}:{}),
 };
}
function verifyPayment(config,order,attempt,payment,collector){
 if(!payment.id||payment.live_mode!==config.live||String(payment.collector_id)!==collector||
  payment.external_reference!==attempt.orderId||cents(payment.transaction_amount)!==attempt.amountCents||payment.currency_id!=='BRL'||
  attempt.restaurantId!==config.restaurantId||attempt.restaurantId!==order.restaurantId||attempt.customerId!==order.customerId||
  attempt.collectorId!==collector||cents(order.total)!==attempt.amountCents||order.paymentMethod!==config.method||
  (config.live?(order.testMode===true||attempt.mode!=='production'||order.paymentProvider!=='mercadopago'||order.mercadoPagoAttemptId!==attempt.orderId):order.testMode!==true)||
  (attempt.paymentId&&String(payment.id)!==attempt.paymentId))throw new PaymentError('payment_verification_failed');
}
async function reconcile(env,token,orderDoc,attemptDoc,payment,collector,config){
 const order=decode(orderDoc),attempt=decode(attemptDoc);
 verifyPayment(config,order,attempt,payment,collector);
 const paymentId=String(payment.id),now={timestampValue:new Date().toISOString()};
 const attemptFields={paymentId:str(paymentId),providerStatus:str(payment.status),updatedAt:now};
 const orderFields={mercadoPagoPaymentId:str(paymentId),updatedAt:now};
 const paid=order.paymentStatus===(config.live?'Pago':'Pago (teste)');
 const canceled=order.status==='Cancelado';
 const refund=Number(payment.transaction_amount_refunded??0)>0||['refunded','charged_back','in_mediation'].includes(payment.status);
 const resolvedRefund=canceled&&order.paymentStatus==='Estornado'&&cents(Number(payment.transaction_amount_refunded??0))===attempt.amountCents;
 const review=!resolvedRefund&&(order.mercadoPagoReconciliationStatus==='review_required'||refund||(canceled&&payment.status==='approved'));
 if(review){
  attemptFields.reconciliationStatus=str('review_required');
  orderFields.mercadoPagoReconciliationStatus=str('review_required');
  orderFields.mercadoPagoRefundedCents=integer(cents(Number(payment.transaction_amount_refunded??0)));
  if(canceled&&payment.status==='approved')orderFields.paymentStatus=str('Pago - revisão necessária');
 }else if(payment.status==='approved'){
  orderFields.paymentStatus=str(config.live?'Pago':'Pago (teste)');
  if(!paid&&order.status==='Aguardando pagamento')orderFields.status=str(config.live?'Aguardando confirmação':'Simulação aprovada');
  if(!paid)orderFields.mercadoPagoConfirmedAt=now;
 }else if(!paid&&!canceled){
  orderFields.paymentStatus=str(payment.status==='rejected'?(config.live?'Pagamento recusado':'Recusado (teste)'):'Aguardando pagamento');
 }
 await commit(env,token,[
  {update:{name:attemptDoc.name,fields:attemptFields},updateMask:{fieldPaths:Object.keys(attemptFields)},currentDocument:{updateTime:attemptDoc.updateTime}},
  {update:{name:orderDoc.name,fields:orderFields},updateMask:{fieldPaths:Object.keys(orderFields)},currentDocument:{updateTime:orderDoc.updateTime}},
 ]);
 return publicPayment(payment,config,review?{requiresReview:true}:{});
}
export function paymentBody(form,context){
 if(!form||typeof form!=='object'||!form.payer||typeof form.payer.email!=='string'||!/^\S+@\S+\.\S+$/.test(form.payer.email)||form.payer.email.length>254)throw new PaymentError('payer_email_required',400);
 const method=form.payment_method_id;
 if(typeof method!=='string'||!/^[a-z0-9_]{1,40}$/.test(method))throw new PaymentError('invalid_payment_method',400);
 const body={transaction_amount:context.priced.amountCents/100,description:context.live?'Pedido Mané Delivery':'Simulação Mané Delivery',external_reference:context.orderId,payment_method_id:method,payer:{email:form.payer.email}};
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
async function lookup(context){
 if(!context.attempt)return null;
 if(context.attempt.paymentId)return provider(context.config,`/v1/payments/${encodeURIComponent(context.attempt.paymentId)}`);
 const search=await provider(context.config,'/v1/payments/search?external_reference='+encodeURIComponent(context.orderId));
 const matches=(search.results??[]).filter(p=>p.external_reference===context.orderId&&p.live_mode===context.config.live);
 return matches.length===1?matches[0]:null;
}
async function poll(context,env,collector){
 if(!context.attempt)return {mode:context.config.mode,status:'not_started'};
 if(context.attempt.status==='request_rejected'&&!context.attempt.paymentId)return {mode:context.config.mode,status:'rejected'};
 const payment=await lookup(context);
 if(!payment)return {mode:context.config.mode,status:'processing'};
 return reconcile(env,context.token,context.doc,context.attemptDoc,payment,collector,context.config);
}
async function digest(body){return Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',new TextEncoder().encode(JSON.stringify(body))))).map(x=>x.toString(16).padStart(2,'0')).join('');}
async function cancel(context,env,collector){
 const {config,order,doc,token,attempt,attemptDoc}=context;
 if(order.status==='Cancelado')return {mode:config.mode,status:'cancelled'};
 if(order.paymentStatus==='Pago'||order.paymentStatus==='Pago (teste)')throw new PaymentError('paid_order_requires_refund');
 if(attempt&&!(attempt.status==='request_rejected'&&!attempt.paymentId)){
  const payment=await lookup(context);
  if(!payment)throw new PaymentError('attempt_in_progress');
  verifyPayment(config,order,attempt,payment,collector);
  if(payment.status==='approved'||['in_process','authorized','in_mediation'].includes(payment.status))throw new PaymentError('payment_not_cancelable');
  if(!['rejected','cancelled'].includes(payment.status)){
   const changed=await provider(config,`/v1/payments/${payment.id}`,{method:'PUT',body:JSON.stringify({status:'cancelled'})});
   verifyPayment(config,order,attempt,changed,collector);
   if(changed.status!=='cancelled')throw new PaymentError('payment_not_cancelable');
  }
 }
 const fields={status:str('Cancelado'),paymentStatus:str('Cancelado'),updatedAt:{timestampValue:new Date().toISOString()}};
 const writes=[{update:{name:doc.name,fields},updateMask:{fieldPaths:Object.keys(fields)},currentDocument:{updateTime:doc.updateTime}}];
 if(attemptDoc)writes.push({update:{name:attemptDoc.name,fields:{providerStatus:str('cancelled')}},updateMask:{fieldPaths:['providerStatus']},currentDocument:{updateTime:attemptDoc.updateTime}});
 await commit(env,token,writes);return {mode:config.mode,status:'cancelled'};
}
// Public diagnostics contain only configuration booleans and the public
// merchant identifier. No tokens, names, email or account/bank details leave
// the Worker. Coalesce reads to protect the provider from repeated requests.
let connectionCache;
async function connection(env){
 const token=env.MERCADOPAGO_ACCESS_TOKEN??'';
 const key=env.MERCADOPAGO_PUBLIC_KEY??'';
 const signature=env.MERCADOPAGO_WEBHOOK_SECRET??'';
 const missing=[];
 if(!/^APP_USR-[A-Za-z0-9_-]+$/.test(token))missing.push('MERCADOPAGO_ACCESS_TOKEN');
 if(!/^APP_USR-[A-Za-z0-9_-]+$/.test(key))missing.push('MERCADOPAGO_PUBLIC_KEY');
 if(signature.length<16||/\s/.test(signature))missing.push('MERCADOPAGO_WEBHOOK_SECRET');
 if(missing.length)return json({status:'configuration_incomplete',missing});
 const fingerprint=await digest({token,key,signature,mode:env.MERCADOPAGO_MODE,enabled:env.MERCADOPAGO_ENABLED});
 if(connectionCache?.fingerprint===fingerprint&&Date.now()<connectionCache.until)return json(await connectionCache.result);
 const result=(async()=>{
  try{
   const account=await provider({token},'/users/me');
   if(!account.id||account.country_id!=='BR'||account.tags?.includes('test_user'))return {status:'production_account_not_verified'};
   return {status:'production_credentials_verified',collectorId:String(account.id),
    publicKeyConfigured:true,webhookSecretConfigured:true,
    selectedMode:env.MERCADOPAGO_MODE??'test',newChargesEnabled:env.MERCADOPAGO_ENABLED==='true'};
  }catch{return {status:'account_not_verified'};}
 })();
 connectionCache={fingerprint,until:Date.now()+60000,result};
 return json(await result);
}
export async function mercadoPagoRoute(request,env){
 const url=new URL(request.url);
 const parts=url.pathname.split('/');
 if(['test','production'].includes(parts[2])){
  env={...env,MERCADOPAGO_MODE:parts[2]};
  url.pathname='/mercadopago/'+parts.slice(3).join('/');
 }
 try{
  if(request.method==='GET'&&url.pathname==='/mercadopago/connection')return await connection(env);
  if(url.pathname==='/mercadopago/availability'&&request.method==='GET'){
   try{
    const config=settings(env);
    // Production availability is public menu information, just like payment
    // at delivery. Authentication remains mandatory for every financial route.
    if(!config.live)await buyer(request,env,config);
    if(!config.publicKey)return json({available:false,mode:config.mode,reason:'public_key_missing'});
    const restaurantId=url.searchParams.get('restaurantId');
    if(restaurantId!==config.restaurantId)return json({available:false,mode:config.mode,reason:'restaurant_not_enabled'});
    if(config.live){
     const url=`https://firestore.googleapis.com/v1/projects/${encodeURIComponent(env.FIREBASE_PROJECT_ID)}/databases/(default)/documents/restaurantes/${encodeURIComponent(restaurantId)}?mask.fieldPaths=active&mask.fieldPaths=mercadoPagoEnabled&mask.fieldPaths=mercadoPagoCollectorId`;
     const response=await fetch(url);
     if(!response.ok)return json({available:false,mode:config.mode,reason:'restaurant_configuration_unavailable'});
     if(!approvedRestaurant(decode(await response.json()),config))return json({available:false,mode:config.mode,reason:'restaurant_not_approved'});
    }
    return json({available:true,mode:config.mode});
   }catch(error){return json({available:false,mode:env.MERCADOPAGO_MODE??'test',reason:error instanceof PaymentError?error.message:'availability_unavailable'});}
  }
  if(request.method==='POST'&&url.pathname.startsWith('/mercadopago/webhook')){
   const explicit=url.pathname.split('/')[3];
   if(explicit&&!['test','production'].includes(explicit))return json({error:'not_found'},404);
   return await webhook(request,{...env,...(explicit?{MERCADOPAGO_MODE:explicit}:{})});
  }
  if(request.method==='GET'&&['/mercadopago/config','/mercadopago/status'].includes(url.pathname)){
   const ctx=await load(request,env,url.searchParams.get('orderId'),{allowUnavailable:url.pathname.endsWith('/status')}),collector=await receiver(ctx.config);
   if(url.pathname.endsWith('/status'))return json(await poll(ctx,env,collector));
   if(!ctx.attempt&&(!ctx.config.enabled||!ctx.config.publicKey))throw new PaymentError('checkout_disabled',503);
   const priced=await price(ctx,env),response={publicKey:ctx.config.publicKey,amount:priced.amountCents/100,mode:ctx.config.mode};
   if(ctx.config.live){
    const profile=ctx.profile??decode(await readDoc(env,ctx.token,`customer_profiles/${ctx.user.uid}`));
    response.payer=checkoutCustomerData(profile??{},ctx.user.email).customer??{};
   }
   return json(response);
  }
  if(request.method==='POST'&&url.pathname==='/mercadopago/refund')return await refund(request,env);
  if(request.method==='POST'&&['/mercadopago/payments','/mercadopago/cancel'].includes(url.pathname)){
   if(url.pathname.endsWith('/payments'))settings(env);
   const raw=await request.text();if(raw.length>12000)throw new PaymentError('invalid_request',400);
   let input;try{input=JSON.parse(raw);}catch{throw new PaymentError('invalid_request',400);}
   const ctx=await load(request,env,input.orderId,{allowUnavailable:url.pathname.endsWith('/cancel')}),collector=await receiver(ctx.config),{config}=ctx;
   if(url.pathname.endsWith('/cancel'))return json(await cancel(ctx,env,collector));
   if(ctx.attempt?.paymentId||ctx.order.status!=='Aguardando pagamento'||ctx.order.paymentStatus!=='Aguardando pagamento')return json(await poll(ctx,env,collector));
   if(!config.enabled)throw new PaymentError('checkout_disabled',503);
   const priced=await price(ctx,env),body=paymentBody(input.formData,{priced,orderId:input.orderId,live:config.live});
   if(config.live)body.notification_url=new URL(request.url).origin+'/mercadopago/webhook/production';
   const device=request.headers.get('x-meli-session-id');
   if(device&&!/^[A-Za-z0-9_-]{1,200}$/.test(device))throw new PaymentError('invalid_device_id',400);
   const bodyHash=await digest(body);
   if(ctx.attempt){
    if(ctx.attempt.collectorId!==collector||ctx.attempt.bodyHash!==bodyHash)throw new PaymentError('attempt_in_progress');
    // Only the winner of the create precondition submits a payment. All
    // subsequent requests reconcile; they never submit another card token.
    return json(await poll(ctx,env,collector));
   }else{
    const name=documentName(env,config.attempts,input.orderId);
    const writes=[{update:{name,fields:{orderId:str(input.orderId),customerId:str(ctx.user.uid),restaurantId:str(ctx.order.restaurantId),collectorId:str(collector),amountCents:integer(priced.amountCents),bodyHash:str(bodyHash),status:str('creating'),mode:str(config.mode)}},currentDocument:{exists:false}}];
    if(config.live){
     const fields={paymentProvider:str('mercadopago'),mercadoPagoAttemptId:str(input.orderId)};
     writes.push({update:{name:ctx.doc.name,fields},updateMask:{fieldPaths:Object.keys(fields)},currentDocument:{updateTime:ctx.doc.updateTime}});
    }
    await commit(env,ctx.token,writes);
    ctx.attemptDoc=await readDoc(env,ctx.token,`${config.attempts}/${input.orderId}`);
    ctx.doc=await readDoc(env,ctx.token,`${config.orders}/${input.orderId}`);
   }
   let payment;
   try{
    payment=await provider(config,'/v1/payments',{method:'POST',headers:{'X-Idempotency-Key':`mane-mp-${config.live?'live':'test'}-${input.orderId}`,...(device?{'X-meli-session-id':device}:{})},body:JSON.stringify(body)});
   }catch(error){
    if(error.definitive){
     const fields={status:str('request_rejected')};
     await commit(env,ctx.token,[{update:{name:ctx.attemptDoc.name,fields},updateMask:{fieldPaths:['status']},currentDocument:{updateTime:ctx.attemptDoc.updateTime}}]);
    }
    throw error;
   }
   return json(await reconcile(env,ctx.token,ctx.doc,ctx.attemptDoc,payment,collector,config));
  }
  return json({error:'not_found'},404);
 }catch(error){
  const code=error instanceof PaymentError?error.message:'payment_service_unavailable';
  console.warn('Mercado Pago:',code);return json({error:code,mode:env.MERCADOPAGO_MODE??'test'},error instanceof PaymentError?error.status:503);
 }
}
async function webhook(request,env){
 const config=settings(env,{allowDisabled:true});
 if(!config.webhookSecret)throw new PaymentError('webhook_not_configured',503);
 const raw=await request.text();if(raw.length>20000)throw new PaymentError('invalid_webhook',400);
 let body;try{body=JSON.parse(raw);}catch{throw new PaymentError('invalid_webhook',400);}
 const url=new URL(request.url),paymentId=url.searchParams.get('data.id')??String(body.data?.id??'');
 if(!/^\d{1,30}$/.test(paymentId)||(body.data?.id!==undefined&&String(body.data.id)!==paymentId))throw new PaymentError('invalid_webhook',400);
 const requestId=request.headers.get('x-request-id')??'';
 const signature=Object.fromEntries((request.headers.get('x-signature')??'').split(',').map(s=>s.trim().split('=')));
 if(!/^[A-Za-z0-9_-]{1,150}$/.test(requestId)||!/^\d{10,13}$/.test(signature.ts??'')||!(/^[a-f0-9]{64}$/i.test(signature.v1??'')))throw new PaymentError('invalid_webhook_signature',401);
 const timestamp=Number(signature.ts)*(signature.ts.length===10?1000:1);
 // Older signed notifications may be legitimate provider retries. Replays are
 // harmless because we read current provider state and commit with preconditions.
 if(timestamp>Date.now()+600000)throw new PaymentError('invalid_webhook_signature',401);
 const key=await crypto.subtle.importKey('raw',new TextEncoder().encode(config.webhookSecret),{name:'HMAC',hash:'SHA-256'},false,['verify']);
 const bytes=Uint8Array.from(signature.v1.match(/../g),x=>parseInt(x,16));
 if(!await crypto.subtle.verify('HMAC',key,bytes,new TextEncoder().encode(`id:${paymentId};request-id:${requestId};ts:${signature.ts};`)))throw new PaymentError('invalid_webhook_signature',401);
 if(body.type&&body.type!=='payment')return json({acknowledged:true});
 const collector=await receiver(config),payment=await provider(config,'/v1/payments/'+paymentId);
 if(!idOK(payment.external_reference))throw new PaymentError('unknown_payment',404);
 const token=await accessToken(env),orderDoc=await readDoc(env,token,`${config.orders}/${payment.external_reference}`),attemptDoc=await readDoc(env,token,`${config.attempts}/${payment.external_reference}`);
 if(!orderDoc||!attemptDoc)throw new PaymentError('unknown_payment',404);
 await reconcile(env,token,orderDoc,attemptDoc,payment,collector,config);
 return json({acknowledged:true,mode:config.mode});
}

async function refund(request,env){
 const config=settings(env,{allowDisabled:true});
 if(!config.live)throw new PaymentError('production_only',403);
 const raw=await request.text();if(raw.length>1000)throw new PaymentError('invalid_request',400);
 let input;try{input=JSON.parse(raw);}catch{throw new PaymentError('invalid_request',400);}
 if(!idOK(input.orderId))throw new PaymentError('invalid_order',400);
 let user;try{user=await identity(request,env);}catch{throw new PaymentError('unauthenticated',401);}
 if(!user?.uid)throw new PaymentError('unauthenticated',401);
 const token=await accessToken(env);
 const orderDoc=await readDoc(env,token,`pedidos/${input.orderId}`),order=decode(orderDoc);
 if(!order||order.restaurantId!==config.restaurantId||order.paymentMethod!=='Mercado Pago')throw new PaymentError('invalid_payment_order');
 const admin=decode(await readDoc(env,token,`admin_users/${user.uid}`));
 let manager=decode(await readDoc(env,token,`restaurant_users/${user.uid}`));
 if(!manager){const legacy=decode(await readDoc(env,token,`restaurant_users/${order.restaurantId}`));if(legacy?.termsAcceptedUid===user.uid)manager=legacy;}
 if(!(admin?.active===true&&admin.role==='admin')&&!(manager?.active!==false&&manager?.approved!==false&&manager?.role==='restaurant'&&manager?.restaurantId===order.restaurantId))throw new PaymentError('merchant_not_authorized',403);
 const collector=await receiver(config);
 const attemptDoc=await readDoc(env,token,`${config.attempts}/${input.orderId}`),attempt=decode(attemptDoc);
 const context={config,order,doc:orderDoc,token,attempt,attemptDoc,orderId:input.orderId};
 if(!attempt||(attempt.status==='request_rejected'&&!attempt.paymentId))return json(await cancel(context,env,collector));
 let payment=await lookup(context);if(!payment)throw new PaymentError('attempt_in_progress');
 verifyPayment(config,order,attempt,payment,collector);
 if(['pending','rejected','cancelled'].includes(payment.status))return json(await cancel(context,env,collector));
 let refundId=order.mercadoPagoRefundId??'';
 if(cents(Number(payment.transaction_amount_refunded??0))!==attempt.amountCents){
  if(payment.status!=='approved'||Number(payment.transaction_amount_refunded??0)!==0)throw new PaymentError('refund_requires_review');
  const response=await provider(config,`/v1/payments/${payment.id}/refunds`,{method:'POST',headers:{'X-Idempotency-Key':'mane-mp-refund-'+input.orderId},body:'{}'});
  refundId=String(response.id??'');
  payment=await provider(config,`/v1/payments/${payment.id}`);
  verifyPayment(config,order,attempt,payment,collector);
 }
 if(cents(Number(payment.transaction_amount_refunded??0))!==attempt.amountCents)throw new PaymentError('refund_pending');
 const fields={status:str('Cancelado'),paymentStatus:str('Estornado'),mercadoPagoRefundId:str(refundId),mercadoPagoRefundedCents:integer(attempt.amountCents),mercadoPagoReconciliationStatus:str('resolved'),updatedAt:{timestampValue:new Date().toISOString()}};
 await commit(env,token,[{update:{name:orderDoc.name,fields},updateMask:{fieldPaths:Object.keys(fields)},currentDocument:{updateTime:orderDoc.updateTime}}]);
 return json({mode:'production',status:'refunded',paymentId:String(payment.id)});
}
