/**
 * Regras de precificação do Checkout InfinitePay.
 * Nunca aceitar números financeiros vindos do navegador como autoridade.
 * Na fase inicial, extras, grupos e descontos são recusados até serem
 * validados contra seu catálogo e regras de descontos.
 */
export class PricingError extends Error {
  constructor(code) { super(code); this.name = 'PricingError'; this.code = code; }
}
const money = value => {
  if (typeof value !== 'number' || !Number.isFinite(value) || value < 0) {
    throw new PricingError('invalid_money');
  }
  const cents = Math.round(value * 100);
  if (!Number.isSafeInteger(cents) || Math.abs(value * 100 - cents) > 0.00001) {
    throw new PricingError('invalid_money_precision');
  }
  return cents;
};
const normalize = value => String(value ?? '').trim().toLowerCase()
  .normalize('NFD').replace(/[\u0300-\u036f]/g, '').replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '');

export function calculateTrustedTotal({ restaurant, order, products }) {
  if (!restaurant || !order || !Array.isArray(order.items) || order.items.length < 1 ||
      order.items.length > 50 || !Array.isArray(products)) {
    throw new PricingError('invalid_order');
  }
  if (order.discount !== 0 && order.discount !== undefined) {
    throw new PricingError('discount_requires_server_validation');
  }
  const productById = new Map(products.map(p => [String(p.id), p]));
  const items = [];
  let subtotal = 0;
  for (const item of order.items) {
    if (!item || typeof item.productDocumentId !== 'string' ||
        !Number.isSafeInteger(item.quantity) || item.quantity < 1 || item.quantity > 100) {
      throw new PricingError('invalid_item');
    }
    // Explicitly reject any add-ons until option group constraints are supported.
    if ((Array.isArray(item.extras) && item.extras.length > 0) ||
        (Array.isArray(item.options) && item.options.length > 0)) {
      throw new PricingError('extras_require_server_validation');
    }
    const product = productById.get(item.productDocumentId);
    if (!product || product.restaurantId !== restaurant.id || product.available !== true) {
      throw new PricingError('product_unavailable');
    }
    const unitCents = money(product.price);
    if (unitCents < 1) throw new PricingError('invalid_product_price');
    const lineCents = unitCents * item.quantity;
    subtotal += lineCents;
    if (!Number.isSafeInteger(subtotal)) throw new PricingError('total_overflow');
    items.push({ description: String(product.name || 'Produto').slice(0,120),
      quantity: item.quantity, price: unitCents });
  }
  let deliveryCents;
  const fees = restaurant.deliveryFees;
  if (fees && Object.keys(fees).length > 0) {
    const key = Object.keys(fees).find(key => normalize(key) === normalize(order.neighborhood));
    if (!key) throw new PricingError('unsupported_neighborhood');
    deliveryCents = money(fees[key]);
  } else {
    deliveryCents = money(restaurant.deliveryFee);
  }
  const totalCents = subtotal + deliveryCents;
  if (!Number.isSafeInteger(totalCents) || totalCents < 100) {
    throw new PricingError('invalid_total');
  }
  // Reject mismatches instead of silently charging a different amount.
  if (money(order.total) !== totalCents) throw new PricingError('client_total_mismatch');
  return { totalCents, subtotalCents: subtotal, deliveryCents, items };
}
