import test from 'node:test';
import assert from 'node:assert/strict';
import { verifyInfinitePayPayment } from './verify-payment.mjs';

const expected = Object.freeze({
  orderNsu: 'mane-pedido-123-tentativa-1',
  handle: 'conveniencia-exemplo',
  transactionNsu: 'transaction-uuid',
  slug: 'invoice-slug',
  amountCents: 4500,
});
const response = Object.freeze({
  success: true,
  paid: true,
  amount: 4500,
  paid_amount: 4510,
  capture_method: 'pix',
});

test('aceita pagamento confirmado com valor original correspondente', () => {
  assert.equal(verifyInfinitePayPayment(response, expected).ok, true);
});
test('rejeita transacao nao paga', () => {
  assert.equal(verifyInfinitePayPayment({ ...response, paid: false }, expected).ok, false);
});
test('rejeita resposta sem success', () => {
  assert.equal(verifyInfinitePayPayment({ ...response, success: false }, expected).ok, false);
});
test('rejeita valor divergente', () => {
  assert.equal(verifyInfinitePayPayment({ ...response, amount: 4400 }, expected).ok, false);
});
test('exige vinculo identificavel da tentativa', () => {
  assert.equal(verifyInfinitePayPayment(response, { ...expected, transactionNsu: '' }).ok, false);
});
test('rejeita metodo desconhecido', () => {
  assert.equal(verifyInfinitePayPayment({ ...response, capture_method: 'unknown' }, expected).ok, false);
});
test('nao usa paid_amount para validar total', () => {
  assert.equal(verifyInfinitePayPayment({ ...response, paid_amount: 5000 }, expected).ok, true);
});
