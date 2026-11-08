/**
 * Recalculate the current Mané legacy cart using authoritative Firestore products.
 * If the item cannot be proven correct, refuse a charge rather than undercharge.
 */
import { restaurantDeliveryFees } from './neighborhood-delivery-fees.mjs';

export class CartVerificationError extends Error {
 constructor(code) { super(code); this.name='CartVerificationError'; }
}
const fail = code => { throw new CartVerificationError(code); };
const toCents = value => {
 if (typeof value !== 'number' || !Number.isFinite(value) || value < 0) fail('invalid_price');
 const n=Math.round(value*100);
 if (!Number.isSafeInteger(n) || Math.abs(n-value*100)>0.00001) fail('invalid_precision');
 return n;
};
export const hashId = value => {
 let h=0;
 const str=String(value);
 for(let i=0;i<str.length;i++) h=0x1fffffff & (h*31+str.charCodeAt(i));
 return h;
};
const norm = v=>String(v??'').trim().toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g,'').replace(/[^a-z0-9]+/g,'-').replace(/^-+|-+$/g,'');
export function verifyLegacyOrderCart(order, restaurant, catalog) {
 if (!order || !restaurant || !Array.isArray(catalog) || !Array.isArray(order.items) ||
     order.items.length<1 || order.items.length>50) fail('invalid_order');
 const amountDiscount = toCents(order.discount??0);
 if(amountDiscount) fail('discount_not_supported');
 const byHash=new Map();
 for(const p of catalog) {
  if(p.restaurantId!==order.restaurantId) continue;
  const identity=String(p.productId??p.id);
  const key=hashId(identity);
  if(byHash.has(key)) fail('catalog_id_collision');
  byHash.set(key,{...p,identity});
 }
 let subtotal=0, count=0;
 const items=[];
 for(const item of order.items) {
  if(!item || !Number.isInteger(item.quantity) || item.quantity<1 || item.quantity>100 || !Number.isSafeInteger(Number(item.productId))) fail('bad_item');
  const product=byHash.get(Number(item.productId));
  if(!product || product.available===false || product.isAvailable===false) fail('missing_or_unavailable_product');
  const unit=toCents(product.price);
  if(unit<1) fail('invalid_product_price');
  const extraCatalog=new Map();
  for(const [i,e] of (Array.isArray(product.extras)?product.extras:[]).entries()) {
    if(typeof e?.price!=='number') continue;
    const eid=String(e.id??product.identity+'-'+i);
    extraCatalog.set(hashId(product.identity+'-'+eid),{price:toCents(e.price),name:String(e.name??'')});
  }
  const groups=[];
  for(const [gi,g] of (Array.isArray(product.optionGroups)?product.optionGroups:[]).entries()) {
    const id=String(g.id??'grupo-'+gi);
    const options=new Map();
    for(const [oi,o] of (Array.isArray(g.options)?g.options:[]).entries()) {
      if(typeof o?.price!=='number') continue;
      options.set(hashId(product.identity+'-'+id+'-'+String(o.id??id+'-'+oi)), {price:toCents(o.price),name:String(o.name??'')});
    }
    if(options.size) groups.push({options,min:Math.max(g.required===true?1:0,Number.isInteger(g.minSelections)?g.minSelections:0),max:Number.isInteger(g.maxSelections)?Math.max(1,g.maxSelections):1});
  }
  let extraCents=0;
  const selected=Array.isArray(item.extras)?item.extras:[];
  if(selected.length>50) fail('too_many_extras');
  const ids=new Set();
  const selectedGroups=new Map();
  for(const ext of selected) {
    const eid=Number(ext?.id);
    if(!Number.isSafeInteger(eid)||ids.has(eid)) fail('invalid_extra_id');
    ids.add(eid);
    if(extraCatalog.has(eid)) {
      const e=extraCatalog.get(eid);
      if(e.name!==String(ext.name??'')||e.price!==toCents(ext.price)) fail('extra_changed');
      extraCents+=e.price;
    } else {
      const groupIdx=groups.findIndex(g=>g.options.has(eid));
      if(groupIdx<0) fail('unknown_extra');
      const option=groups[groupIdx].options.get(eid);
      if(!String(ext.name??'').endsWith(option.name) || option.price!==toCents(ext.price)) fail('option_changed');
      selectedGroups.set(groupIdx,(selectedGroups.get(groupIdx)??0)+1);
      extraCents+=option.price;
    }
  }
  for(let i=0;i<groups.length;i++){
    const qty=selectedGroups.get(i)??0;
    if(qty<groups[i].min || qty>Math.max(groups[i].min,groups[i].max)) fail('invalid_option_selection');
  }
  if(toCents(item.basePrice)!==unit || toCents(item.extrasPrice??0)!==extraCents ||
      toCents(item.unitPrice)!==unit+extraCents ||
      toCents(item.totalPrice)!==(unit+extraCents)*item.quantity) fail('cart_price_mismatch');
  subtotal+=(unit+extraCents)*item.quantity;
  count+=item.quantity;
  items.push({quantity:item.quantity,price:unit+extraCents,description:String(product.name||'Produto').slice(0,120)});
 }
 if(count!==order.itemCount || subtotal!==toCents(order.subtotal)) fail('subtotal_mismatch');
 if(subtotal<toCents(restaurant.minimumOrder??0)) fail('below_restaurant_minimum');
 const fees=restaurantDeliveryFees(restaurant);
 let fee;
 if(fees && typeof fees==='object' && Object.keys(fees).length) {
  // Neighborhood is independently obtained from customer profile, never from order input.
  const target=norm(order.trustedNeighborhood);
  const key=Object.keys(fees).find(k=>norm(k)===target);
  if(!target||!key) fail('unsupported_delivery_area');
  fee=toCents(fees[key]);
 } else {
  fee=toCents(restaurant.deliveryFee??0);
 }
 if(fee!==toCents(order.deliveryFee)) fail('delivery_fee_mismatch');
 if(subtotal+fee!==toCents(order.total)) fail('order_total_mismatch');
 if(subtotal+fee<100) fail('below_minimum');
 return {amountCents:subtotal+fee,items,subtotalCents:subtotal,deliveryCents:fee};
}
