/**
 * Validação pura da resposta da InfinitePay /payment_check.
 * Esta função NÃO consulta a API, NÃO autentica webhook e NÃO atualiza o Firestore.
 * O chamador deve buscar a cobrança no banco pelo order_nsu e obter
 * expectedAmountCents de uma fonte de servidor confiável.
 *
 * Docs: https://www.infinitepay.io/checkout-documentacao
 */
export function verifyInfinitePayPayment(response, expected) {
  if (!response || typeof response !== 'object' || Array.isArray(response)) {
    return { ok: false, reason: 'invalid_response' };
  }
  if (!expected || typeof expected !== 'object') {
    return { ok: false, reason: 'missing_expected_payment' };
  }
  if (response.success !== true || response.paid !== true) {
    return { ok: false, reason: 'not_paid' };
  }
  if (
    !Number.isSafeInteger(expected.amountCents) ||
    expected.amountCents < 100 ||
    !Number.isSafeInteger(response.amount) ||
    response.amount !== expected.amountCents
  ) {
    return { ok: false, reason: 'amount_mismatch' };
  }
  if (
    typeof expected.orderNsu !== 'string' ||
    !expected.orderNsu.trim() ||
    typeof expected.handle !== 'string' ||
    !expected.handle.trim() ||
    typeof expected.transactionNsu !== 'string' ||
    !expected.transactionNsu.trim() ||
    typeof expected.slug !== 'string' ||
    !expected.slug.trim()
  ) {
    return { ok: false, reason: 'missing_transaction_identity' };
  }
  if (!['pix', 'credit_card'].includes(response.capture_method)) {
    return { ok: false, reason: 'unsupported_capture_method' };
  }
  // paid_amount pode incluir taxas: validar "amount", não "paid_amount".
  return {
    ok: true,
    transactionNsu: expected.transactionNsu,
    orderNsu: expected.orderNsu,
    slug: expected.slug,
    captureMethod: response.capture_method,
    amountCents: response.amount,
  };
}
