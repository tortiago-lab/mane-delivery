import { checkoutCustomerData } from './checkout-customer-data.mjs';

// Additional allowlist stops global checkout enablement from activating every restaurant.
// Fail closed when the environment variable is missing or empty.
// Changes to this list require a Worker deploy, not a Firestore document update.
export function restaurantCheckoutAllowed(restaurantId, list = '') {
  if (typeof restaurantId !== 'string' || typeof list !== 'string') return false;
  const allowed = list.split(',').map(id => id.trim()).filter(Boolean);
  return allowed.includes(restaurantId);
}

// InfinitePay account selection must be approved on the server side.
// Firestore's infinitePayHandle is only the merchant's REQUEST, not payment authorization.
export const validHandle = value =>
  typeof value === 'string' &&
  /^[a-zA-Z0-9._-]{3,80}$/.test(value) &&
  value === value.trim();

export function authorizedMerchant(restaurantId, restaurant, secrets = '{}', keyBinding = {}) {
  if (!restaurant || restaurant.infinitePayEnabled !== true || restaurant.active === false) return null;
  const handle = restaurant.infinitePayHandle;
  if (!validHandle(handle) || restaurant.infinitePayVerifiedHandle !== handle) return null;

  // Optional admin-managed API key overrides, never provided by the browser or restaurant panel.
  const secret = (secrets || '{}').trim();
  // A plain API key may be used only with an explicit deployment binding.
  // Never share it implicitly with other restaurants or changed receiver tags.
  if (/^inchk_[a-zA-Z0-9_-]+$/.test(secret)) {
    if (keyBinding.restaurantId !== restaurantId || keyBinding.handle !== handle) return null;
    return { handle, apiKey: secret };
  }
  let merchants;
  try { merchants = JSON.parse(secret); }
  catch { throw new Error('merchant_secret_invalid_json'); }
  if (!merchants || Array.isArray(merchants) || typeof merchants !== 'object') {
    throw new Error('Invalid merchant secret configuration');
  }
  const merchant = Object.prototype.hasOwnProperty.call(merchants, restaurantId)
    ? merchants[restaurantId] : null;
  if (merchant !== null) {
    if (!merchant || merchant.enabled !== true || merchant.handle !== handle) return null;
    if (merchant.apiKey !== undefined &&
        (typeof merchant.apiKey !== 'string' || !/^inchk_[a-zA-Z0-9_-]+$/.test(merchant.apiKey))) {
      return null;
    }
  }
  return { handle, apiKey: merchant?.apiKey ?? null };
}

export function linkRequest({ merchant, orderNsu, items, origin, now = Date.now(), customerProfile, customerEmail }) {
  if (!validHandle(merchant?.handle) || !Array.isArray(items) || items.length < 1) {
    throw new Error('Invalid authorized checkout');
  }
  const payload = {
    handle: merchant.handle,
    order_nsu: orderNsu,
    items,
    redirect_url: origin + '/retorno',
    webhook: { url: origin + '/webhook/infinitepay', events: ['paid', 'refunded', 'canceled'] },
    ...checkoutCustomerData(customerProfile, customerEmail),
  };
  const headers = { 'content-type': 'application/json' };
  if (merchant.apiKey) {
    headers['X-Api-Key'] = merchant.apiKey;
    payload.options = {
      single_payment: true,
      require_delivery_address: false,
      valid_until: new Date(now + 20 * 60 * 1000).toISOString(),
      payment_methods_enabled: ['pix', 'credit_card'],
    };
  }
  // Without API key: no "options". InfinitePay will otherwise reject the request.
  // Such links have no provider-side expiry/single-payment guarantee. Keep checkout OFF
  // until the merchant accepts this risk and operational reconciliation is ready.
  return { payload, headers };
}

// Handle-only links may accept multiple payments and never expire on the provider.
// A separate global switch is required before using them with real money.
export const merchantChargeAllowed = (merchant, allowHandleOnly) =>
  !!merchant && (!!merchant.apiKey || allowHandleOnly === 'true');
