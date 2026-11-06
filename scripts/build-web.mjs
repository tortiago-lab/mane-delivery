import { spawnSync } from 'node:child_process';

const workerUrl = (process.env.INFINITEPAY_WORKER_URL || '').trim();
const args = ['build', 'web'];
if (workerUrl) {
  const uri = new URL(workerUrl);
  if (uri.protocol !== 'https:' || uri.username || uri.password ||
      uri.search || uri.hash || uri.pathname !== '/') {
    throw new Error('INFINITEPAY_WORKER_URL must be an HTTPS origin, without path or query');
  }
  args.push(`--dart-define=INFINITEPAY_WORKER_URL=${uri.origin}`);
  process.stdout.write(`Building Mané Flutter web with InfinitePay server ${uri.origin}\n`);
} else {
  process.stdout.write('Building Mané Flutter web with InfinitePay disabled (default).\n');
}
const executable = process.platform === 'win32' ? 'flutter.bat' : 'flutter';
const result = spawnSync(executable, args, {stdio: 'inherit', shell: process.platform === 'win32'});
if (result.error) throw result.error;
process.exit(result.status ?? 1);
