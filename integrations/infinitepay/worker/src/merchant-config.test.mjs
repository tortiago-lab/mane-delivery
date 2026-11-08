import test from 'node:test';
import assert from 'node:assert/strict';
import { authorizedMerchant, linkRequest, validHandle, merchantChargeAllowed, restaurantCheckoutAllowed } from './merchant-config.mjs';
const base = {
  active: true,
  infinitePayHandle: 'loja-teste',
  infinitePayVerifiedHandle: 'loja-teste',
  infinitePayEnabled: true,
};
test('a new restaurant is not approved just by saving its InfiniteTag', () => {
  assert.equal(authorizedMerchant('r1', { infinitePayHandle:'loja-teste' }), null);
  assert.equal(authorizedMerchant('r1', { ...base, infinitePayEnabled:false }), null);
});
test('changing the InfiniteTag immediately blocks charging a different account', () =>
  assert.equal(authorizedMerchant('r1', { ...base, infinitePayHandle:'outra-conta' }), null));
test('missing, empty and unnormalized handles are rejected', () => {
  assert.equal(validHandle('$loja'), false);
  assert.equal(validHandle(' tag '), false);
  assert.equal(validHandle(''), false);
});
test('an admin-approved new merchant needs no secret or new deployment', () => {
  assert.deepEqual(authorizedMerchant('r2', base), { handle:'loja-teste',apiKey:null });
});
test('optional merchant API key must belong to the same approved handle', () => {
  const secret = JSON.stringify({r1:{enabled:true,handle:'loja-teste',apiKey:'inchk_abc123'}});
  assert.equal(authorizedMerchant('r1',base,secret).apiKey,'inchk_abc123');
  assert.equal(authorizedMerchant('r1',base,JSON.stringify({r1:{enabled:true,handle:'outra'}})),null);
});
test('plain secret key requires exact restaurant and approved receiver binding', () => {
  const key = 'inchk_synthetic_test';
  const binding = {restaurantId:'r1', handle:'loja-teste'};
  assert.deepEqual(authorizedMerchant('r1',base,key,binding), {handle:'loja-teste',apiKey:key});
  assert.equal(authorizedMerchant('r1',base,key), null);
  assert.equal(authorizedMerchant('r2',base,key,binding), null);
  assert.equal(authorizedMerchant('r1',base,key,{...binding,handle:'outra-loja'}), null);
  assert.equal(authorizedMerchant('r1',{...base,infinitePayEnabled:false},key,binding), null);
  assert.equal(authorizedMerchant('r1',{...base,infinitePayHandle:'nova',infinitePayVerifiedHandle:'nova'},key,binding), null);
});
test('invalid secret format never includes secret contents in the error', () => {
  assert.throws(() => authorizedMerchant('r1',base,'sensitive_invalid_value'),
    {message:'merchant_secret_invalid_json'});
});
test('handle-only link omits all key-dependent checkout options', () => {
  const {payload,headers}=linkRequest({
    merchant:{handle:'loja-teste',apiKey:null},
    orderNsu:'mane_123',
    items:[{price:1000,quantity:1,description:'Lanche'}],
    origin:'https://worker.example',
  });
  assert.equal(payload.handle,'loja-teste');
  assert.equal(payload.options,undefined);
  assert.equal(headers['X-Api-Key'],undefined);
  assert.equal(payload.webhook.url,'https://worker.example/webhook/infinitepay');
});
test('key-backed link limits single use and has short validity', () => {
  const {payload,headers}=linkRequest({
    merchant:{handle:'loja-teste',apiKey:'inchk_abc'},
    orderNsu:'mane_123',
    items:[{price:1000,quantity:1,description:'Lanche'}],
    origin:'https://worker.example',now:0,
  });
  assert.equal(payload.options.single_payment,true);
  assert.equal(payload.options.valid_until,new Date(20*60*1000).toISOString());
  assert.equal(headers['X-Api-Key'],'inchk_abc');
});

test('handle-only real checkout requires separate explicit approval', () => {
  assert.equal(merchantChargeAllowed({handle:'loja-teste',apiKey:null},'false'),false);
  assert.equal(merchantChargeAllowed({handle:'loja-teste',apiKey:null},'true'),true);
  assert.equal(merchantChargeAllowed({handle:'loja-teste',apiKey:'inchk_example'},'false'),true);
});

test('global activation never includes unknown restaurants', () => {
  assert.equal(restaurantCheckoutAllowed('pizza-floripa'), false);
  assert.equal(restaurantCheckoutAllowed('pizza-floripa', ''), false);
  assert.equal(restaurantCheckoutAllowed('pizza-floripa', 'pizza-floripa'), true);
  assert.equal(restaurantCheckoutAllowed('pizza-floripa', ' outro , pizza-floripa '), true);
  assert.equal(restaurantCheckoutAllowed('outra-loja', 'pizza-floripa'), false);
  assert.equal(restaurantCheckoutAllowed('pizza-floripa-extra', 'pizza-floripa'), false);
});
