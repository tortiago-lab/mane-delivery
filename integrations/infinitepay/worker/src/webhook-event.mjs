// Notifications are untrusted. They can only trigger payment_check on the server.
// Never update orders directly from the webhook body.
export function classifyInfinitePayNotification(event) {
  if (!event || typeof event !== 'object' || Array.isArray(event)) {
    return { kind: 'invalid', reason: 'bad_event' };
  }
  const type = event.event ?? event.type ?? event.status;
  const requiresReconciliation = type === 'refunded' || type === 'canceled';
  // Other lifecycle events never initiate payment confirmation.
  // Legacy/simple webhook_url callbacks may omit the event name.
  if (type !== undefined && type !== null && type !== 'paid' && !requiresReconciliation) {
    return { kind: 'ignored' };
  }
  const orderNsu = event.order_nsu;
  const transactionNsu = event.transaction_nsu;
  const slug = event.invoice_slug ?? event.slug;
  if (![orderNsu, transactionNsu, ...(requiresReconciliation && slug === undefined ? [] : [slug])].every(
    value => typeof value === 'string' && value.length > 0 && value.length < 256,
  )) {
    return { kind: 'invalid', reason: 'missing_identifiers' };
  }
  if (!/^[a-zA-Z0-9_-]{1,200}$/.test(orderNsu)) {
    return { kind: 'invalid', reason: 'invalid_order_id' };
  }
  return requiresReconciliation
    ? { kind: 'reconcile', eventType: type, orderNsu, transactionNsu, ...(slug === undefined ? {} : { slug }) }
    : { kind: 'verify', orderNsu, transactionNsu, slug };
}
