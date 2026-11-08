import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {restaurantDeliveryFees} from './neighborhood-delivery-fees.mjs';
import {hashId,verifyLegacyOrderCart} from './legacy-cart.mjs';
test('server default rates match the existing client table',()=>{
  const dart=readFileSync(new URL('../../../../lib/services/neighborhood_delivery_fees.dart',import.meta.url),'utf8');
  const table=dart.split('const defaultNeighborhoodDeliveryFees = <String, double>{')[1].split('};')[0];
  const rates=Object.fromEntries([...table.matchAll(/'([^']+)':\s*(\d+)/g)].map(([,key,value])=>[key,Number(value)]));
  assert.deepEqual(restaurantDeliveryFees({}),rates);
});
test('registered rates override accent variants and preserve defaults for other neighborhoods',()=>{
 const rates=restaurantDeliveryFees({deliveryFees:{'Joao Paulo':'11,50','Centro':6,'Monte Verde':-1,'Itacorubi':true}});
 assert.equal(rates['Joao Paulo'],11.5);
 assert.equal(rates['João Paulo'],undefined);
 assert.equal(rates['Centro'],6);
 assert.equal(rates['Monte Verde'],7);
 assert.equal(rates['Itacorubi'],10);
});
test('legacy global fee cannot replace the neighborhood rate already displayed by the app',()=>{
 const catalog=[{id:'pizza',restaurantId:'pizza-floripa',price:60,name:'Pizza'}];
 const order={restaurantId:'pizza-floripa',items:[{productId:hashId('pizza'),quantity:1,basePrice:60,unitPrice:60,totalPrice:60,extras:[]}],itemCount:1,subtotal:60,deliveryFee:7,total:67,trustedNeighborhood:'Monte Verde'};
 const restaurant={deliveryFee:3,minimumOrder:1};
 const verified=verifyLegacyOrderCart(order,restaurant,catalog);
 assert.equal(verified.amountCents,6700);
 assert.equal(verified.deliveryCents,700);
 assert.throws(()=>verifyLegacyOrderCart({...order,deliveryFee:3,total:63},restaurant,catalog),/delivery_fee_mismatch/);
 assert.throws(()=>verifyLegacyOrderCart({...order,trustedNeighborhood:'Unknown'},restaurant,catalog),/unsupported_delivery_area/);
});
