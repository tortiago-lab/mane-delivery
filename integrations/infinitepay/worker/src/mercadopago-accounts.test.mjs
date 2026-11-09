import test from 'node:test';
import assert from 'node:assert/strict';
import {generateKeyPairSync} from 'node:crypto';
import {exportJWK,importSPKI,importPKCS8,SignJWT} from 'jose';
import {accountRoute,accountHash,boundAccount,collectorCredentials} from './mercadopago-accounts.mjs';
import {decode} from './checkout.mjs';

const project='demo-accounts';
const {privateKey,publicKey}=generateKeyPairSync('rsa',{modulusLength:2048,privateKeyEncoding:{type:'pkcs8',format:'pem'},publicKeyEncoding:{type:'spki',format:'pem'}});
const jwk={...await exportJWK(await importSPKI(publicKey,'RS256')),kid:'accounts-test-key',use:'sig',alg:'RS256'};
const sign=uid=>new SignJWT({user_id:uid}).setProtectedHeader({alg:'RS256',kid:jwk.kid}).setIssuer(`https://securetoken.google.com/${project}`).setAudience(project).setSubject(uid).setIssuedAt().setExpirationTime('1h').sign(importedKey);
const importedKey=await importPKCS8(privateKey,'RS256');
const ownerToken=await sign('owner'),otherToken=await sign('other');
const env={FIREBASE_PROJECT_ID:project,FIREBASE_SERVICE_ACCOUNT_JSON:JSON.stringify({project_id:project,client_email:'fixture@example.com',private_key:privateKey}),MERCADOPAGO_CONNECT_ENABLED:'true',MERCADOPAGO_CLIENT_ID:'123456',MERCADOPAGO_CLIENT_SECRET:'fixture-client-secret',MERCADOPAGO_OAUTH_WEBHOOK_SECRET:'fixture-hook-secret',MERCADOPAGO_TOKEN_ENCRYPTION_KEY:Buffer.alloc(32,7).toString('base64url'),MERCADOPAGO_REDIRECT_URI:'https://worker.example/mercadopago/oauth/callback',MERCADOPAGO_PANEL_RETURN_URL:'https://panel.example/'};
const primitive=v=>typeof v==='boolean'?{booleanValue:v}:typeof v==='number'?{integerValue:String(v)}:{stringValue:String(v)};
const doc=(path,value,version=0)=>({name:`projects/${project}/databases/(default)/documents/${path}`,updateTime:'version-'+version,fields:Object.fromEntries(Object.entries(value).map(([k,v])=>[k,primitive(v)]))});
const response=(v,status=200)=>new Response(JSON.stringify(v),{status,headers:{'content-type':'application/json'}});
const grant={access_token:'APP_USR-fixture-access',refresh_token:'fixture-refresh',public_key:'APP_USR-fixture-public',expires_in:3600,user_id:42,live_mode:true,scope:'offline_access read write'};
const request=(path,input,{token=ownerToken,method=input?'POST':'GET'}={})=>new Request('https://worker.example/mercadopago/'+path,{method,headers:{authorization:'Bearer '+token,'content-type':'application/json'},...(input?{body:JSON.stringify(input)}:{})});
async function mocked(run,options={}){
 const original=globalThis.fetch;
 const documents=new Map([
  ['restaurant_users/owner',doc('restaurant_users/owner',{restaurantId:'shop-a',role:'restaurant',active:true,approved:true})],
  ['restaurant_users/other',doc('restaurant_users/other',{restaurantId:'shop-b',role:'restaurant',active:true,approved:true})],
  ['restaurantes/shop-a',doc('restaurantes/shop-a',{active:true})],
  ['restaurantes/shop-b',doc('restaurantes/shop-b',{active:true})],
 ]);
 let version=0;
 const seen={documents,requests:[],exchanges:[],commits:[],set(path,patch){const old=decode(documents.get(path))??{};documents.set(path,doc(path,{...old,...patch},++version));}};
 globalThis.fetch=async(input,opts={})=>{
  const url=String(input);seen.requests.push(url);
  if(url.includes('www.googleapis.com/service_accounts/v1/jwk/'))return response({keys:[jwk]});
  if(url==='https://oauth2.googleapis.com/token')return response({access_token:'fixture-firebase'});
  if(url==='https://api.mercadopago.com/oauth/token'){
   seen.exchanges.push(JSON.parse(opts.body));
   if(options.rejectRefresh&&seen.exchanges.at(-1).grant_type==='refresh_token')return response({},400);
   return response({...grant,...options.grant,...(seen.exchanges.at(-1).grant_type==='refresh_token'?{access_token:'APP_USR-refreshed',refresh_token:'refreshed-token'}:{})});
  }
  if(url==='https://api.mercadopago.com/users/me')return response({id:42,country_id:'BR',tags:[],nickname:'Loja 42',...options.account});
  if(url.endsWith('/documents:commit')){
   const {writes}=JSON.parse(opts.body);seen.commits.push(writes);
   for(const w of writes){
    const path=w.update.name.split('/documents/')[1],existing=documents.get(path);
    if(w.currentDocument.exists===false&&existing)return response({},409);
    if(w.currentDocument.updateTime&&w.currentDocument.updateTime!==existing?.updateTime)return response({},409);
   }
   for(const w of writes){const path=w.update.name.split('/documents/')[1];documents.set(path,{name:w.update.name,fields:{...documents.get(path)?.fields,...w.update.fields},updateTime:'version-'+(++version)});}
   return response({});
  }
  if(url.includes('/documents/')){
   const path=url.split('/documents/')[1];return documents.has(path)?response(documents.get(path)):response({},404);
  }
  throw Error('Unexpected network call: '+url);
 };
 try{await run(seen);assert.equal(seen.requests.some(u=>u.includes('/v1/payments')),false,'connection tests never create charges');}
 finally{globalThis.fetch=original;}
}
async function begin(){
 const res=await accountRoute(request('accounts/start',{restaurantId:'shop-a'}),env);assert.equal(res.status,200);return new URL((await res.json()).authorizationUrl);
}
async function authorize(url=undefined){
 const start=url??await begin();
 const callback=new URL(env.MERCADOPAGO_REDIRECT_URI);callback.search=new URLSearchParams({state:start.searchParams.get('state'),code:'fixture-code'});
 const res=await accountRoute(new Request(callback),env);assert.equal(res.status,303,await res.clone().text());
 return {ticket:new URL(res.headers.get('location')).searchParams.get('mp_connect'),callback,start};
}
async function connect(){
 const result=await authorize();
 const res=await accountRoute(request('accounts/confirm',{restaurantId:'shop-a',ticket:result.ticket}),env);assert.equal(res.status,200,await res.clone().text());return result;
}

test('disabled feature cannot initiate authorization or exchange tokens',()=>mocked(async seen=>{
 const res=await accountRoute(request('accounts/start',{restaurantId:'shop-a'}),{...env,MERCADOPAGO_CONNECT_ENABLED:'false'});
 assert.equal(res.status,503);assert.equal(seen.requests.length,0);
}));
test('authentication and approved store ownership are required',()=>mocked(async seen=>{
 assert.equal((await accountRoute(request('accounts/start',{restaurantId:'shop-a'},{token:''}),env)).status,401);
 assert.equal((await accountRoute(request('accounts/start',{restaurantId:'shop-b'}),env)).status,403);
 seen.set('restaurant_users/owner',{approved:false});
 assert.equal((await accountRoute(request('accounts/start',{restaurantId:'shop-a'}),env)).status,403);
 assert.equal(seen.exchanges.length,0);
}));
test('start uses opaque hashed state and S256 PKCE with fixed return destination',()=>mocked(async seen=>{
 const url=await begin(),state=url.searchParams.get('state');
 assert.equal(url.origin,'https://auth.mercadopago.com');assert.equal(url.searchParams.get('code_challenge_method'),'S256');
 assert.equal(state.length,43);assert.equal(url.searchParams.get('redirect_uri'),env.MERCADOPAGO_REDIRECT_URI);
 assert.ok(seen.documents.has('mercadopago_oauth_states/'+await accountHash(state)));
 assert.equal(JSON.stringify([...seen.documents.values()]).includes('fixture-client-secret'),false);
}));
test('callback alone never activates payment reception and never exposes credentials',()=>mocked(async seen=>{
 const {ticket}=await authorize();assert.equal(ticket.length,43);
 assert.equal(decode(seen.documents.get('restaurantes/shop-a')).mercadoPagoEnabled,undefined);
 assert.equal([...seen.documents.keys()].some(x=>x.startsWith('mercadopago_tokens/')),false);
 const status=await accountRoute(request('accounts/status?restaurantId=shop-a'),env),text=await status.text();
 assert.equal(text.includes(ticket),false);assert.equal(text.includes(grant.access_token),false);
 const exchange=seen.exchanges[0];assert.equal(exchange.client_secret,env.MERCADOPAGO_CLIENT_SECRET);assert.equal(exchange.code_verifier.length,43);
}));
test('callback state expires and can only be used once',()=>mocked(async seen=>{
 const {callback}=await authorize();assert.equal((await accountRoute(new Request(callback),env)).status,400);
 assert.equal(seen.exchanges.length,1);
 const url=await begin();seen.set('mercadopago_oauth_states/'+await accountHash(url.searchParams.get('state')),{expiresAt:0});
 const cb=new URL(env.MERCADOPAGO_REDIRECT_URI);cb.search=new URLSearchParams({code:'x',state:url.searchParams.get('state')});
 assert.equal((await accountRoute(new Request(cb),env)).status,400);
}));
test('callback rechecks access revoked since authorization started',()=>mocked(async seen=>{
 const url=await begin();seen.set('restaurant_users/owner',{active:false});
 const cb=new URL(env.MERCADOPAGO_REDIRECT_URI);cb.search=new URLSearchParams({code:'x',state:url.searchParams.get('state')});
 assert.equal((await accountRoute(new Request(cb),env)).status,403);assert.equal(seen.exchanges.length,0);
}));
for(const options of [{grant:{live_mode:false}},{account:{id:99}},{account:{country_id:'AR'}},{account:{tags:['test_user']}}])test('rejects invalid receiver '+JSON.stringify(options),()=>mocked(async()=>{
 const start=await begin(),cb=new URL(env.MERCADOPAGO_REDIRECT_URI);cb.search=new URLSearchParams({code:'x',state:start.searchParams.get('state')});
 assert.equal((await accountRoute(new Request(cb),env)).status,403);
},options));
test('confirmation requires both the returned browser ticket and original Firebase owner',()=>mocked(async()=>{
 const {ticket}=await authorize();
 assert.equal((await accountRoute(request('accounts/confirm',{restaurantId:'shop-b',ticket},{token:otherToken}),env)).status,403);
 const preview=await accountRoute(request('accounts/preview',{restaurantId:'shop-a',ticket}),env);assert.equal(preview.status,200);
 assert.deepEqual(await preview.json(),{collectorId:'42',label:'Loja 42',restaurantId:'shop-a'});
 const res=await accountRoute(request('accounts/confirm',{restaurantId:'shop-a',ticket}),env);assert.equal(res.status,200);
 assert.equal((await accountRoute(request('accounts/confirm',{restaurantId:'shop-a',ticket}),env)).status,403);
}));
test('confirmed connection stores encrypted tokens and immutable restaurant binding',()=>mocked(async seen=>{
 await connect();const connection=decode(seen.documents.get('mercadopago_connections/shop-a'));
 assert.equal(connection.status,'connected');assert.equal(connection.collectorId,'42');
 assert.equal(decode(seen.documents.get('mercadopago_bindings/'+connection.bindingId)).restaurantId,'shop-a');
 const stored=JSON.stringify([...seen.documents.values()]);assert.equal(stored.includes(grant.access_token),false);assert.equal(stored.includes(grant.refresh_token),false);
 const credentials=await boundAccount(env,'shop-a');assert.equal(credentials.token,grant.access_token);
 await assert.rejects(boundAccount(env,'shop-b',{bindingId:connection.bindingId,existing:true}),/account_binding_mismatch/);
}));
test('disconnection blocks new reception but retains historical binding credentials',()=>mocked(async seen=>{
 await connect();const bindingId=decode(seen.documents.get('mercadopago_connections/shop-a')).bindingId;
 const res=await accountRoute(request('accounts/disconnect',{restaurantId:'shop-a'}),env);assert.equal(res.status,200);
 assert.equal(await boundAccount(env,'shop-a'),null);
 assert.equal((await boundAccount({...env,MERCADOPAGO_CONNECT_ENABLED:'false'},'shop-a',{bindingId,existing:true})).collectorId,'42');
}));
test('expiring credentials refresh and rotate tokens with a shared collector lease',()=>mocked(async seen=>{
 await connect();seen.set('mercadopago_tokens/42',{expiresAt:0});
 const got=await collectorCredentials(env,'42');assert.equal(got.token,'APP_USR-refreshed');
 assert.equal(seen.exchanges.filter(x=>x.grant_type==='refresh_token').length,1);
 assert.equal((await collectorCredentials(env,'42')).token,'APP_USR-refreshed');
 assert.equal(seen.exchanges.filter(x=>x.grant_type==='refresh_token').length,1);
 seen.set('mercadopago_tokens/42',{expiresAt:0,refreshLeaseUntil:Date.now()+60000});
 await assert.rejects(collectorCredentials(env,'42'),/account_refresh_in_progress/);
}));
test('failed refresh requires reconnection instead of repeated token redemption',()=>mocked(async seen=>{
 await connect();seen.set('mercadopago_tokens/42',{expiresAt:0});
 await assert.rejects(collectorCredentials(env,'42'),/account_authorization_expired/);
 await assert.rejects(collectorCredentials(env,'42'),/account_reconnection_required/);
 assert.equal(seen.exchanges.filter(x=>x.grant_type==='refresh_token').length,1);
},{rejectRefresh:true}));
test('encryption key or collector substitution cannot expose another token',()=>mocked(async seen=>{
 await connect();await assert.rejects(collectorCredentials({...env,MERCADOPAGO_TOKEN_ENCRYPTION_KEY:Buffer.alloc(32,8).toString('base64url')},'42'),/account_credentials_unavailable/);
 seen.documents.set('mercadopago_tokens/99',doc('mercadopago_tokens/99',{...decode(seen.documents.get('mercadopago_tokens/42')),collectorId:'99'}));
 await assert.rejects(collectorCredentials(env,'99'),/account_credentials_unavailable/);
}));
