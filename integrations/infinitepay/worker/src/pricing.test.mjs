import test from 'node:test';
import assert from 'node:assert/strict';
import { calculateTrustedTotal, PricingError } from './pricing.mjs';

const restaurant = { id: 'loja-1', deliveryFees: {'Monte Verde': 7, 'Saco Grande': 5 } };
const products = [{ id: 'prod-1', restaurantId: 'loja-1', name: 'Bebida', price: 12, available: true }];
const order = { items: [{ productDocumentId: 'prod-1', quantity: 2 }], neighborhood: 'Monte Verde', total: 31 };
const calculate = (change = {}) => calculateTrustedTotal({restaurant, order, products, ...change});
test('calculates trusted subtotal and delivery fees', () => {
 const result = calculate();
 assert.equal(result.totalCents, 3100);
 assert.equal(result.deliveryCents, 700);
 assert.deepEqual(result.items, [{description:'Bebida', quantity:2, price:1200}]);
});
test('rejects edited client total',()=> {
 assert.throws(()=>calculate({order:{...order,total:1}}), /client_total_mismatch/);
});
test('rejects missing delivery neighborhoods',()=> {
 assert.throws(()=>calculate({order:{...order,neighborhood:'Centro'}}), /unsupported_neighborhood/);
});
test('rejects unverified add-ons',()=> {
 assert.throws(()=>calculate({order:{...order,items:[{...order.items[0],extras:[{id:'1'}]}]}}),/extras_require_server_validation/);
});
test('rejects cross-restaurant products',()=> {
 assert.throws(()=>calculate({products:[{...products[0],restaurantId:'different'}]}),/product_unavailable/);
});
test('rejects discounts until verified',()=> {
 assert.throws(()=>calculate({order:{...order,discount:5}}),/discount_requires_server_validation/);
});
test('rejects invalid money precision',()=> {
 assert.throws(()=>calculate({products:[{...products[0],price:12.555}]}),/invalid_money_precision/);
});
test('rejects edited quantities',()=> {
 assert.throws(()=>calculate({order:{...order,items:[{...order.items[0],quantity:0}]}}),/invalid_item/);
});
