import test from 'node:test';
import assert from 'node:assert/strict';
import { classifyInfinitePayNotification } from './webhook-event.mjs';

const paid = {
  event: 'paid',
  order_nsu: 'mane_order_001',
  transaction_nsu: 'txn-abc-123',
  invoice_slug: 'invoice_001',
  amount: 1000,
};
test('paid notification is only a verification request, never proof of payment', () => {
  assert.deepEqual(classifyInfinitePayNotification(paid), {
    kind: 'verify',
    orderNsu: 'mane_order_001',
    transactionNsu: 'txn-abc-123',
    slug: 'invoice_001',
  });
});
test('simple webhook without event name is supported', () => {
  const { event, ...simple } = paid;
  assert.equal(classifyInfinitePayNotification(simple).kind, 'verify');
});
test('return URL slug is supported without trusted payment status', () => {
  const { invoice_slug, ...rest } = paid;
  assert.equal(classifyInfinitePayNotification({ ...rest, slug: invoice_slug }).kind, 'verify');
});
test('refund and cancellation require separate reconciliation', () => {
  for (const event of ['refunded', 'canceled']) {
    assert.deepEqual(classifyInfinitePayNotification({ ...paid, event }), {
      kind: 'reconcile', eventType: event, orderNsu: paid.order_nsu,
      transactionNsu: paid.transaction_nsu, slug: paid.invoice_slug,
    });
    const { invoice_slug, ...withoutSlug } = paid;
    assert.equal(classifyInfinitePayNotification({ ...withoutSlug, event }).kind, 'reconcile');
    assert.equal(classifyInfinitePayNotification({ event }).kind, 'invalid');
  }
});
test('created, settled and failed events do not confirm a payment', () => {
  for (const event of ['created', 'settled', 'payment_failed']) {
    assert.equal(classifyInfinitePayNotification({ ...paid, event }).kind, 'ignored');
  }
});
test('missing and malicious identifiers are rejected', () => {
  assert.equal(classifyInfinitePayNotification({ ...paid, order_nsu: '../../pedidos' }).kind, 'invalid');
  assert.equal(classifyInfinitePayNotification({ ...paid, transaction_nsu: '' }).kind, 'invalid');
  assert.equal(classifyInfinitePayNotification(null).kind, 'invalid');
});
