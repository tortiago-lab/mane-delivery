import {accessToken,readDoc,identity,decode} from './checkout.mjs';

const API='https://api.mercadopago.com';
const validId=x=>typeof x==='string'&&/^[A-Za-z0-9_-]{1,128}$/.test(x);
const encoder=new TextEncoder();
const json=(value,status=200)=>new Response(JSON.stringify(value),{status,headers:{'content-type':'application/json','cache-control':'no-store','referrer-policy':'no-referrer'}});
export class AccountError extends Error {constructor(code,status=409){super(code);this.status=status;}}
const fail=(code,status=409)=>{throw new AccountError(code,status);};
const base64=bytes=>btoa(String.fromCharCode(...bytes)).replaceAll('+','-').replaceAll('/','_').replaceAll('=','');
const bytes=value=>Uint8Array.from(atob(value.replaceAll('-','+').replaceAll('_','/')),c=>c.charCodeAt(0));
const random=()=>base64(crypto.getRandomValues(new Uint8Array(32)));
export const accountHash=async value=>Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',encoder.encode(value))),b=>b.toString(16).padStart(2,'0')).join('');
const field=x=>x instanceof Date?{timestampValue:x.toISOString()}:typeof x==='boolean'?{booleanValue:x}:typeof x==='number'?{integerValue:String(Math.trunc(x))}:{stringValue:String(x)};
const fields=data=>Object.fromEntries(Object.entries(data).map(([k,v])=>[k,field(v)]));
const name=(env,path)=>`projects/${env.FIREBASE_PROJECT_ID}/databases/(default)/documents/${path}`;
function write(env,path,data,doc){
 return {update:{name:name(env,path),fields:fields(data)},...(doc?{updateMask:{fieldPaths:Object.keys(data)},currentDocument:{updateTime:doc.updateTime}}:{currentDocument:{exists:false}})};
}
async function commit(env,token,writes){
 const response=await fetch(`https://firestore.googleapis.com/v1/projects/${env.FIREBASE_PROJECT_ID}/databases/(default)/documents:commit`,{method:'POST',headers:{authorization:'Bearer '+token,'content-type':'application/json'},body:JSON.stringify({writes})});
 if(!response.ok)fail('account_state_changed',409);
}
function configuration(env){
 if(!/^\d{1,30}$/.test(env.MERCADOPAGO_CLIENT_ID??'')||!env.MERCADOPAGO_CLIENT_SECRET||!env.MERCADOPAGO_OAUTH_WEBHOOK_SECRET)fail('account_configuration_missing',503);
 let callback,panel,key;
 try{callback=new URL(env.MERCADOPAGO_REDIRECT_URI);panel=new URL(env.MERCADOPAGO_PANEL_RETURN_URL);key=bytes(env.MERCADOPAGO_TOKEN_ENCRYPTION_KEY??'');}catch{fail('account_configuration_missing',503);}
 if(key.length!==32||[callback,panel].some(u=>u.protocol!=='https:'||u.username||u.password||u.search||u.hash)||callback.pathname!=='/mercadopago/oauth/callback')fail('account_configuration_missing',503);
 return {callback,panel,key};
}
async function encrypt(env,value,context){
 const key=await crypto.subtle.importKey('raw',configuration(env).key,'AES-GCM',false,['encrypt']);
 const iv=crypto.getRandomValues(new Uint8Array(12));
 const encrypted=await crypto.subtle.encrypt({name:'AES-GCM',iv,additionalData:encoder.encode(context)},key,encoder.encode(JSON.stringify(value)));
 return base64(iv)+'.'+base64(new Uint8Array(encrypted));
}
async function decrypt(env,value,context){
 try{
  const [iv,sealed]=value.split('.');
  const key=await crypto.subtle.importKey('raw',configuration(env).key,'AES-GCM',false,['decrypt']);
  return JSON.parse(new TextDecoder().decode(await crypto.subtle.decrypt({name:'AES-GCM',iv:bytes(iv),additionalData:encoder.encode(context)},key,bytes(sealed))));
 }catch{fail('account_credentials_unavailable',503);}
}
async function manager(env,token,uid,restaurantId){
 if(!validId(restaurantId)||!validId(uid))fail('invalid_restaurant',400);
 let user=decode(await readDoc(env,token,`restaurant_users/${uid}`));
 if(!user){const legacy=decode(await readDoc(env,token,`restaurant_users/${restaurantId}`));if(legacy?.termsAcceptedUid===uid)user=legacy;}
 const restaurant=await readDoc(env,token,`restaurantes/${restaurantId}`);
 if(!user||user.role!=='restaurant'||user.restaurantId!==restaurantId||user.active!==true||user.approved!==true||!restaurant||decode(restaurant).active===false)fail('merchant_not_authorized',403);
 return restaurant;
}
async function actor(request,env,restaurantId){
 let user;try{user=await identity(request,env);}catch{fail('unauthenticated',401);}
 if(!user?.uid)fail('unauthenticated',401);
 const token=await accessToken(env),restaurant=await manager(env,token,user.uid,restaurantId);
 return {uid:user.uid,token,restaurant};
}
async function body(request){
 const raw=await request.text();if(raw.length>3000)fail('invalid_request',400);
 try{return JSON.parse(raw);}catch{fail('invalid_request',400);}
}
async function provider(path,input,access){
 let response;
 try{response=await fetch(API+path,{method:input?'POST':'GET',headers:{'content-type':'application/json',...(access?{authorization:'Bearer '+access}:{})},...(input?{body:JSON.stringify(input)}:{}),signal:AbortSignal.timeout(12000)});}catch{fail('account_provider_unavailable',503);}
 if(!response.ok)fail(response.status===400||response.status===401?'account_authorization_expired':'account_provider_unavailable',503);
 return response.json();
}
function validateGrant(grant){
 if(grant.live_mode!==true||!/^\d{1,30}$/.test(String(grant.user_id??''))||!grant.access_token||grant.access_token.startsWith('TEST-')||!grant.refresh_token||!grant.public_key||!Number.isFinite(grant.expires_in)||grant.expires_in<60)fail('production_account_required',403);
 if(grant.scope&&(!grant.scope.split(' ').includes('read')||!grant.scope.split(' ').includes('write')))fail('account_permissions_missing',403);
 return grant;
}
async function verifyAccount(grant){
 const account=await provider('/users/me',null,grant.access_token);
 if(String(account.id)!==String(grant.user_id)||account.country_id!=='BR'||account.tags?.includes('test_user'))fail('production_account_required',403);
 return {id:String(account.id),label:String(account.nickname??'Conta Mercado Pago').slice(0,100)};
}
const enabled=env=>env.MERCADOPAGO_CONNECT_ENABLED==='true';
async function start(request,env){
 if(!enabled(env))fail('account_connection_disabled',503);
 const config=configuration(env),input=await body(request),who=await actor(request,env,input.restaurantId);
 const state=random(),stateId=await accountHash(state),verifier=random();
 await commit(env,who.token,[write(env,`mercadopago_oauth_states/${stateId}`,{uid:who.uid,restaurantId:input.restaurantId,expiresAt:Date.now()+600000,deleteAfter:new Date(Date.now()+3600000),used:false,verifier:await encrypt(env,{verifier},'state:'+stateId)},null)]);
 const url=new URL('https://auth.mercadopago.com/authorization');
 url.search=new URLSearchParams({client_id:env.MERCADOPAGO_CLIENT_ID,response_type:'code',platform_id:'mp',redirect_uri:config.callback.href,state,code_challenge:base64(new Uint8Array(await crypto.subtle.digest('SHA-256',encoder.encode(verifier)))),code_challenge_method:'S256'}).toString();
 return json({authorizationUrl:url.href});
}
function redirect(env,values){
 const panel=configuration(env).panel;panel.search=new URLSearchParams(values).toString();
 return new Response(null,{status:303,headers:{location:panel.href,'cache-control':'no-store','referrer-policy':'no-referrer'}});
}
async function callback(request,env){
 if(!enabled(env))fail('account_connection_disabled',503);
 const config=configuration(env),url=new URL(request.url),state=url.searchParams.get('state')??'';
 if(url.origin!==config.callback.origin||!/^[A-Za-z0-9_-]{43}$/.test(state))fail('invalid_oauth_state',400);
 const token=await accessToken(env),stateId=await accountHash(state),path=`mercadopago_oauth_states/${stateId}`,doc=await readDoc(env,token,path),saved=decode(doc);
 if(!saved||saved.used||saved.expiresAt<Date.now())fail('invalid_oauth_state',400);
 await manager(env,token,saved.uid,saved.restaurantId);
 // Claim before exchanging the one-use code: parallel callbacks cannot both
 // redeem it. No connection is enabled by this public browser callback.
 await commit(env,token,[write(env,path,{used:true},doc)]);
 if(url.searchParams.has('error'))return redirect(env,{mp_connect_error:'authorization_cancelled'});
 const code=url.searchParams.get('code')??'';if(!code||code.length>2048)fail('invalid_oauth_code',400);
 const {verifier}=await decrypt(env,saved.verifier,'state:'+stateId);
 const grant=validateGrant(await provider('/oauth/token',{client_id:env.MERCADOPAGO_CLIENT_ID,client_secret:env.MERCADOPAGO_CLIENT_SECRET,grant_type:'authorization_code',code,redirect_uri:config.callback.href,code_verifier:verifier}));
 const account=await verifyAccount(grant),ticket=random(),ticketId=await accountHash(ticket);
 await commit(env,token,[write(env,`mercadopago_oauth_confirmations/${ticketId}`,{uid:saved.uid,restaurantId:saved.restaurantId,expiresAt:Date.now()+300000,receivedAt:Date.now(),deleteAfter:new Date(Date.now()+3600000),used:false,collectorId:account.id,label:account.label,grant:await encrypt(env,grant,'confirmation:'+ticketId)},null)]);
 // The confirmation ticket is sent only to this browser. It is not disclosed
 // by account status or polling. Firebase identity must match the initiator.
 return redirect(env,{mp_connect:ticket});
}
async function confirmation(request,env,confirm){
 if(!enabled(env))fail('account_connection_disabled',503);
 const input=await body(request);if(!/^[A-Za-z0-9_-]{43}$/.test(input.ticket??''))fail('invalid_confirmation',400);
 const who=await actor(request,env,input.restaurantId),ticketId=await accountHash(input.ticket),path=`mercadopago_oauth_confirmations/${ticketId}`;
 const doc=await readDoc(env,who.token,path),saved=decode(doc);
 if(!saved||saved.used||saved.expiresAt<Date.now()||saved.uid!==who.uid||saved.restaurantId!==input.restaurantId)fail('invalid_confirmation',403);
 if(!confirm)return json({collectorId:saved.collectorId,label:saved.label,restaurantId:saved.restaurantId});
 const grant=validateGrant(await decrypt(env,saved.grant,'confirmation:'+ticketId));
 const account=await verifyAccount(grant),bindingId=await accountHash(input.restaurantId+':'+account.id);
 const connectionPath=`mercadopago_connections/${input.restaurantId}`,bindingPath=`mercadopago_bindings/${bindingId}`,vaultPath=`mercadopago_tokens/${account.id}`;
 const connection=await readDoc(env,who.token,connectionPath),binding=await readDoc(env,who.token,bindingPath),vault=await readDoc(env,who.token,vaultPath);
 // A refresh currently in flight must not be overwritten by reconnection.
 if(decode(vault)?.refreshLeaseUntil>Date.now())fail('account_refresh_in_progress',503);
 const currentBinding=decode(binding);
 if(currentBinding&&(currentBinding.restaurantId!==input.restaurantId||currentBinding.collectorId!==account.id))fail('account_binding_mismatch',403);
 const writes=[write(env,path,{used:true},doc),write(env,connectionPath,{bindingId,collectorId:account.id,label:account.label,status:'connected',updatedAt:Date.now()},connection),write(env,vaultPath,{collectorId:account.id,sealed:await encrypt(env,grant,'collector:'+account.id),expiresAt:saved.receivedAt+grant.expires_in*1000,status:'active',refreshLeaseUntil:0},vault),write(env,`restaurantes/${input.restaurantId}`,{mercadoPagoEnabled:true,mercadoPagoCollectorId:account.id},who.restaurant)];
 if(!binding)writes.push(write(env,bindingPath,{restaurantId:input.restaurantId,collectorId:account.id,createdAt:Date.now()},null));
 await commit(env,who.token,writes);
 return json({status:'connected',collectorId:account.id,label:account.label});
}
async function status(request,env){
 const restaurantId=new URL(request.url).searchParams.get('restaurantId'),who=await actor(request,env,restaurantId);
 let configured=false;try{configuration(env);configured=true;}catch{}
 const connection=decode(await readDoc(env,who.token,`mercadopago_connections/${restaurantId}`));
 const legacy=!connection&&restaurantId===env.MERCADOPAGO_RESTAURANT_ID&&env.MERCADOPAGO_ENABLED==='true'&&decode(who.restaurant).mercadoPagoEnabled===true;
 return json({enabled:enabled(env)&&configured,status:connection?.status??(legacy?'configured':'disconnected'),...(connection?{collectorId:connection.collectorId,label:connection.label}:{}),...(legacy?{collectorId:env.MERCADOPAGO_COLLECTOR_ID}:{} )});
}
async function disconnect(request,env){
 const input=await body(request),who=await actor(request,env,input.restaurantId),path=`mercadopago_connections/${input.restaurantId}`,doc=await readDoc(env,who.token,path);
 if(!doc)fail('account_not_connected',409);
 await commit(env,who.token,[write(env,path,{status:'disconnected',updatedAt:Date.now()},doc),write(env,`restaurantes/${input.restaurantId}`,{mercadoPagoEnabled:false},who.restaurant)]);
 return json({status:'disconnected'});
}
export async function accountRoute(request,env){
 try{
  const path=new URL(request.url).pathname;
  if(path==='/mercadopago/oauth/callback'&&request.method==='GET')return await callback(request,env);
  if(path==='/mercadopago/accounts/status'&&request.method==='GET')return await status(request,env);
  if(request.method==='POST'){
   if(path==='/mercadopago/accounts/start')return await start(request,env);
   if(path==='/mercadopago/accounts/preview')return await confirmation(request,env,false);
   if(path==='/mercadopago/accounts/confirm')return await confirmation(request,env,true);
   if(path==='/mercadopago/accounts/disconnect')return await disconnect(request,env);
  }
  return json({error:'not_found'},404);
 }catch(error){return json({error:error instanceof AccountError?error.message:'account_service_unavailable'},error instanceof AccountError?error.status:503);}
}

// Secrets stay server-side, encrypted at rest; public responses contain only
// account metadata. Vault records are shared per collector so refreshed tokens
// remain valid across multiple stores owned by the same Mercado Pago account.
export async function collectorCredentials(env,collectorId){
 configuration(env);if(!/^\d{1,30}$/.test(collectorId??''))fail('invalid_collector',400);
 const token=await accessToken(env),path=`mercadopago_tokens/${collectorId}`,doc=await readDoc(env,token,path),vault=decode(doc);
 if(!vault||vault.collectorId!==collectorId||vault.status!=='active')fail('account_reconnection_required',503);
 const grant=validateGrant(await decrypt(env,vault.sealed,'collector:'+collectorId));
 if(vault.expiresAt>Date.now()+120000)return {token:grant.access_token,publicKey:grant.public_key,collectorId};
 if(vault.refreshLeaseUntil>Date.now())fail('account_refresh_in_progress',503);
 await commit(env,token,[write(env,path,{refreshLeaseUntil:Date.now()+60000},doc)]);
 const leased=await readDoc(env,token,path);
 let renewed;
 try{
  renewed=validateGrant(await provider('/oauth/token',{grant_type:'refresh_token',client_id:env.MERCADOPAGO_CLIENT_ID,client_secret:env.MERCADOPAGO_CLIENT_SECRET,refresh_token:grant.refresh_token}));
  if(String(renewed.user_id)!==collectorId)fail('account_binding_mismatch',403);
  await verifyAccount(renewed);
 }catch(error){
  await commit(env,token,[write(env,path,{status:'reconnection_required',refreshLeaseUntil:0},leased)]);
  throw error;
 }
 await commit(env,token,[write(env,path,{sealed:await encrypt(env,renewed,'collector:'+collectorId),expiresAt:Date.now()+renewed.expires_in*1000,refreshLeaseUntil:0},leased)]);
 return {token:renewed.access_token,publicKey:renewed.public_key,collectorId};
}
export async function boundAccount(env,restaurantId,{bindingId,existing=false}={}){
 if(!validId(restaurantId))fail('invalid_restaurant',400);
 if(!existing&&!enabled(env))return null;
 const token=await accessToken(env);
 let connection;
 if(!bindingId){
  connection=decode(await readDoc(env,token,`mercadopago_connections/${restaurantId}`));
  if(!connection||connection.status!=='connected')return null;
  bindingId=connection.bindingId;
 }
 if(!/^[a-f0-9]{64}$/.test(bindingId??''))fail('invalid_account_binding',403);
 const binding=decode(await readDoc(env,token,`mercadopago_bindings/${bindingId}`));
 if(!binding||binding.restaurantId!==restaurantId||!/^\d{1,30}$/.test(binding.collectorId??'')||(connection&&connection.collectorId!==binding.collectorId))fail('account_binding_mismatch',403);
 const credentials=await collectorCredentials(env,binding.collectorId);
 return {...credentials,bindingId,webhookSecret:env.MERCADOPAGO_OAUTH_WEBHOOK_SECRET};
}
export async function bindingRestaurant(env,bindingId){
 if(!/^[a-f0-9]{64}$/.test(bindingId??''))fail('invalid_account_binding',400);
 const token=await accessToken(env),binding=decode(await readDoc(env,token,`mercadopago_bindings/${bindingId}`));
 if(!binding||!validId(binding.restaurantId))fail('invalid_account_binding',400);
 return binding.restaurantId;
}
