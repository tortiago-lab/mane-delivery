import { createRemoteJWKSet, jwtVerify, importPKCS8, SignJWT } from 'jose';
import { verifyLegacyOrderCart } from './legacy-cart.mjs';
import { authorizedMerchant, linkRequest, merchantChargeAllowed, restaurantCheckoutAllowed } from './merchant-config.mjs';

const jwks = createRemoteJWKSet(new URL('https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com'));
const API = 'https://api.checkout.infinitepay.io/links';
const requiredID = x => typeof x==='string' && /^[a-zA-Z0-9_-]{1,150}$/.test(x);
const result=(value,status=200)=>{
 if(status>=400){
  const safeCode=x=>typeof x==='string'&&/^[a-z_]{1,80}$/.test(x)?x:undefined;
  console.warn('InfinitePay checkout rejected:',JSON.stringify({
   status,code:safeCode(value.error),reason:safeCode(value.reason),
  }));
 }
 return new Response(JSON.stringify(value),{status,headers:{'content-type':'application/json','cache-control':'no-store'}});
};
const project = env => encodeURIComponent(env.FIREBASE_PROJECT_ID);
const root = env => `https://firestore.googleapis.com/v1/projects/${project(env)}/databases/(default)/documents`;
function parseValue(v){
 if(!v) return undefined;
 if('stringValue' in v) return v.stringValue;
 if('integerValue' in v) return Number(v.integerValue);
 if('doubleValue' in v) return v.doubleValue;
 if('booleanValue' in v) return v.booleanValue;
 if('nullValue' in v) return null;
 if('mapValue' in v) return Object.fromEntries(Object.entries(v.mapValue.fields??{}).map(([k,x])=>[k,parseValue(x)]));
 if('arrayValue' in v) return (v.arrayValue.values??[]).map(parseValue);
 if('timestampValue' in v) return v.timestampValue;
 return undefined;
}
export const decode = data => data ? Object.fromEntries(Object.entries(data.fields??{}).map(([k,v])=>[k,parseValue(v)])) : null;
const s=value=>({stringValue:String(value)});
const n=value=>({integerValue:String(value)});
export async function accessToken(env){
 let a;
 try { a=JSON.parse(env.FIREBASE_SERVICE_ACCOUNT_JSON??'null'); }
 catch { throw Error('firebase_service_account_invalid_json'); }
 if(!a||a.project_id!==env.FIREBASE_PROJECT_ID||!a.client_email||!a.private_key)throw Error('service account configuration missing');
 const key=await importPKCS8(a.private_key,'RS256');
 const now=Math.floor(Date.now()/1000);
 const jwt=await new SignJWT({scope:'https://www.googleapis.com/auth/datastore'}).setProtectedHeader({alg:'RS256'}).setIssuer(a.client_email).setSubject(a.client_email).setAudience('https://oauth2.googleapis.com/token').setIssuedAt(now).setExpirationTime(now+3000).sign(key);
 const r=await fetch('https://oauth2.googleapis.com/token',{method:'POST',headers:{'content-type':'application/x-www-form-urlencoded'},body:new URLSearchParams({grant_type:'urn:ietf:params:oauth:grant-type:jwt-bearer',assertion:jwt})});
 if(!r.ok)throw Error('service account access denied');
 return (await r.json()).access_token;
}
export async function readDoc(env,token,path){
 const r=await fetch(`${root(env)}/${path}`,{headers:{authorization:`Bearer ${token}`}});
 if(r.status===404)return null;
 if(!r.ok)throw Error('firestore_read_failed');
 return r.json();
}
async function updateFields(env,token,docName,fields,updateTime){
 const mask=Object.keys(fields).map(k=>'updateMask.fieldPaths='+encodeURIComponent(k)).join('&');
 const url=`https://firestore.googleapis.com/v1/${docName}?${mask}&currentDocument.updateTime=${encodeURIComponent(updateTime)}`;
 return fetch(url,{method:'PATCH',headers:{authorization:`Bearer ${token}`,'content-type':'application/json'},body:JSON.stringify({fields})});
}
async function createAttempt(env,token,id,fields){
 const url=`${root(env)}/infinitepay_payments?documentId=${encodeURIComponent(id)}`;
 return fetch(url,{method:'POST',headers:{authorization:`Bearer ${token}`,'content-type':'application/json'},body:JSON.stringify({fields})});
}
export async function getCatalog(env,token,restaurantId){
 const query={structuredQuery:{from:[{collectionId:'produtos'}],where:{fieldFilter:{field:{fieldPath:'restaurantId'},op:'EQUAL',value:{stringValue:restaurantId}}},limit:501}};
 const r=await fetch(`${root(env)}:runQuery`,{method:'POST',headers:{authorization:`Bearer ${token}`,'content-type':'application/json'},body:JSON.stringify(query)});
 if(!r.ok)throw Error('firestore_catalog_query_failed');
 const rows=await r.json();
 if(!Array.isArray(rows)||rows.length>500)throw Error('catalog_too_large');
 return rows.filter(x=>x.document).map(x=>({...decode(x.document),id:x.document.name.split('/').pop()}));
}
export async function identity(request,env){
 const h=request.headers.get('authorization')??'';
 if(!h.startsWith('Bearer '))return null;
 const {payload}=await jwtVerify(h.slice(7),jwks,{issuer:`https://securetoken.google.com/${env.FIREBASE_PROJECT_ID}`,audience:env.FIREBASE_PROJECT_ID,algorithms:['RS256']});
 return {uid:typeof payload.user_id==='string'?payload.user_id:payload.sub,
  email:typeof payload.email==='string'?payload.email:''};
}
async function readRequest(request) {
 const str=await request.text();
 if(str.length>2000)throw Error('payload_too_large');
 return JSON.parse(str);
}
export async function startCheckout(request,env){
 if(env.INFINITEPAY_ENABLE_CHECKOUT!=='true')return result({error:'checkout_not_activated'},503);
 let buyer;
 try{buyer=await identity(request,env);}catch{return result({error:'unauthenticated'},401);}
 const user=buyer?.uid;
 if(!user)return result({error:'unauthenticated'},401);
 let body;
 try{body=await readRequest(request);}catch{return result({error:'invalid_request'},400);}
 const orderId=body?.orderId;
 if(!requiredID(orderId))return result({error:'invalid_order_id'},400);
 try{
  const token=await accessToken(env);
  const doc=await readDoc(env,token,`pedidos/${orderId}`);
  const order=decode(doc);
  if(!order||order.customerId!==user)return result({error:'order_not_owned'},403);
  if(order.paymentMethod!=='InfinitePay'||order.paymentStatus!=='Aguardando pagamento'||order.status!=='Aguardando pagamento')return result({error:'order_not_pending'},409);
  if(!requiredID(order.restaurantId))return result({error:'invalid_restaurant'},409);
  if(!restaurantCheckoutAllowed(order.restaurantId,env.INFINITEPAY_ENABLED_RESTAURANTS))return result({error:'restaurant_not_enabled'},403);
  const restaurantDoc=await readDoc(env,token,`restaurantes/${order.restaurantId}`);
  const restaurant=decode(restaurantDoc);
  const merchant=authorizedMerchant(order.restaurantId,restaurant,env.INFINITEPAY_MERCHANTS_JSON,{
   restaurantId:env.INFINITEPAY_API_KEY_RESTAURANT_ID,
   handle:env.INFINITEPAY_API_KEY_HANDLE,
  });
  if(!restaurant||!merchant)return result({error:'merchant_not_approved'},403);
  if(!merchantChargeAllowed(merchant,env.INFINITEPAY_ALLOW_HANDLE_ONLY))return result({error:'handle_only_payments_not_authorized'},403);
  const profile=decode(await readDoc(env,token,`customer_profiles/${user}`));
  if(!profile||!profile.address||!profile.address.neighborhood)return result({error:'missing_trusted_address'},409);
  const catalog=await getCatalog(env,token,order.restaurantId);
  let trusted;
  try{trusted=verifyLegacyOrderCart({...order,trustedNeighborhood:profile.address.neighborhood},{...restaurant,id:order.restaurantId},catalog);}
  catch(e){return result({error:'price_verification_failed',reason:e.message},409);}
  const attemptId='mane_'+orderId;
  const existing=await readDoc(env,token,`infinitepay_payments/${attemptId}`);
  let attemptDoc=existing;
  if(existing){
    const previous=decode(existing);
    if(previous.orderId!==orderId || previous.customerId!==user || previous.restaurantId!==order.restaurantId ||
       previous.handle!==merchant.handle || previous.amountCents!==trusted.amountCents){
      return result({error:'attempt_mismatch'},409);
    }
    if(merchant.apiKey && previous.expiresAt===undefined){
      return result({error:'attempt_in_progress',message:'Provider validity is unknown; reconcile the existing attempt'},409);
    }
    if(previous.expiresAt!==undefined){
      const expiresAt=Date.parse(previous.expiresAt);
      if(!Number.isFinite(expiresAt))return result({error:'attempt_mismatch'},409);
      if(expiresAt<=Date.now())return result({error:'checkout_expired'},409);
    }
    if(typeof previous.checkoutUrl==='string' && previous.checkoutUrl.startsWith('https://'))return result({checkoutUrl:previous.checkoutUrl,orderNsu:attemptId});
    return result({error:'attempt_in_progress',message:'Retry after existing attempt is reconciled'},409);
  }
  const origin=new URL(request.url).origin;
  const {payload,headers}=linkRequest({merchant,orderNsu:attemptId,customerProfile:profile,customerEmail:buyer.email,
    items:[...trusted.items,...(trusted.deliveryCents?[{quantity:1,price:trusted.deliveryCents,description:'Taxa de entrega'}]:[])],origin});
  const fields={orderId:s(orderId),orderNsu:s(attemptId),customerId:s(user),restaurantId:s(order.restaurantId),handle:s(merchant.handle),amountCents:n(trusted.amountCents),status:s('creating'),createdAt:{timestampValue:new Date().toISOString()}};
  if(payload.options?.valid_until)fields.expiresAt={timestampValue:payload.options.valid_until};
  const create=await createAttempt(env,token,attemptId,fields);
  if(create.status===409)return result({error:'attempt_in_progress'},409);
  if(!create.ok)throw Error('attempt_create_failed');
  attemptDoc=await create.json();
  // Mark provider before requesting an external charge. Never allow the client to mark it paid.
  const lock=await updateFields(env,token,doc.name,{paymentProvider:s('infinitepay'),infinitePayOrderNsu:s(attemptId)},doc.updateTime);
  if(!lock.ok)throw Error('could_not_lock_order');
  const response=await fetch(API,{method:'POST',headers,body:JSON.stringify(payload)});
  if(!response.ok)throw Error('infinitepay_link_failed');
  const link=await response.json();
  const checkoutUrl=link.url??link.checkout_url??link.link;
  if(typeof checkoutUrl!=='string'||!checkoutUrl.startsWith('https://'))throw Error('invalid_infinitepay_link_response');
  const save=await updateFields(env,token,attemptDoc.name,{checkoutUrl:s(checkoutUrl),status:s('pending')},attemptDoc.updateTime);
  if(!save.ok)throw Error('attempt_link_save_failed');
  return result({checkoutUrl,orderNsu:attemptId});
 }catch(e){console.error('InfinitePay checkout:',e.message);return result({error:'checkout_unavailable'},503);}
}
