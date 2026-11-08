import test from 'node:test';
import assert from 'node:assert/strict';
import {checkoutCustomerData} from './checkout-customer-data.mjs';
import {linkRequest} from './merchant-config.mjs';
test('server profile pre-fills only documented customer and address fields',()=>{
 const result=checkoutCustomerData({name:' Cliente Teste ',phone:'(48) 99999-1234',secret:'excluded',address:{street:'Rua Teste',number:'10',neighborhood:'Monte Verde',complement:'Casa',cep:'88000-000',city:'Florianópolis',state:'sc',fullAddress:'excluded'}},'cliente@example.com');
 assert.deepEqual(result,{customer:{name:'Cliente Teste',email:'cliente@example.com',phone_number:'+5548999991234'},address:{street:'Rua Teste',number:'10',neighborhood:'Monte Verde',complement:'Casa',city:'Florianópolis',cep:'88000000',state:'SC'}});
});
test('missing customer information is omitted without inventing email or postal data',()=>{
 assert.deepEqual(checkoutCustomerData(),{});
 assert.deepEqual(checkoutCustomerData({name:'Cliente',phone:'123',email:'bad',address:{state:'Santa Catarina',cep:'123'}}),{customer:{name:'Cliente'}});
});
test('existing international and Brazilian country codes are not duplicated',()=>{
 for(const number of ['+55 48 99999-1234','5548999991234','48999991234']) assert.equal(checkoutCustomerData({phone:number}).customer.phone_number,'+5548999991234');
 assert.equal(checkoutCustomerData({phone:'+351912345678'}).customer.phone_number,'+351912345678');
});
test('key-backed link no longer requires a second delivery address',()=>{
 const {payload}=linkRequest({merchant:{handle:'loja-teste',apiKey:'inchk_synthetic'},orderNsu:'mane_test',items:[{price:100,quantity:1,description:'Teste'}],origin:'https://worker.example',customerProfile:{name:'Cliente',phone:'48999991234'}});
 assert.equal(payload.options.require_delivery_address,false);
 assert.equal(payload.options.single_payment,true);
 assert.equal(payload.customer.name,'Cliente');
});
test('handle-only link prefills contact but never sends key-dependent options',()=>{
 const {payload}=linkRequest({merchant:{handle:'loja-teste'},orderNsu:'mane_test',items:[{price:100,quantity:1,description:'Teste'}],origin:'https://worker.example',customerProfile:{name:'Cliente',phone:'48999991234',address:{street:'Rua Teste',number:'10'}}});
 assert.equal(payload.customer.phone_number,'+5548999991234');
 assert.equal(payload.address.street,'Rua Teste');
 assert.equal(payload.options,undefined);
});
