// InfinitePay removed from new customer checkouts at the owner's request.
export const DEFAULT_WORKER_URL = '';

export function webBuildArgs(env = process.env) {
  const value = (env.INFINITEPAY_WORKER_URL ?? DEFAULT_WORKER_URL).trim();
  let origin = '';
  if (value) {
    const uri = new URL(value);
    if (uri.protocol !== 'https:' || uri.username || uri.password ||
        uri.search || uri.hash || uri.pathname !== '/') {
      throw new Error('INFINITEPAY_WORKER_URL must be an HTTPS origin, without path or query');
    }
    origin = uri.origin;
  }
  // Explicit empty define also disables the Dart default URL.
  const args = ['build', 'web', `--dart-define=INFINITEPAY_WORKER_URL=${origin}`];
  const test = env.MERCADOPAGO_TEST_CHECKOUT === 'true';
  const live = env.MERCADOPAGO_CHECKOUT === 'true';
  if (test && live) throw new Error('Choose one Mercado Pago environment per build');
  if (test) args.push('--dart-define=MERCADOPAGO_TEST_CHECKOUT=true');
  if (live) args.push('--dart-define=MERCADOPAGO_CHECKOUT=true');
  if ((test || live) && env.MERCADOPAGO_WORKER_URL) {
    const worker = new URL(env.MERCADOPAGO_WORKER_URL);
    if (worker.protocol !== 'https:' || worker.username || worker.password ||
        worker.search || worker.hash || worker.pathname !== '/') {
      throw new Error('MERCADOPAGO_WORKER_URL must be an HTTPS origin');
    }
    args.push(`--dart-define=MERCADOPAGO_WORKER_URL=${worker.origin}`);
  }
  return args;
}
