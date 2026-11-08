// Read-only collector: exactly four application files and their Git HEAD bases.
// Does not merge, stash, restore, deploy, or inspect credentials/environment.
import { execFileSync } from 'node:child_process';
import { readFileSync, writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { tmpdir } from 'node:os';
import { createHash } from 'node:crypto';

const gitRaw = (...args) => execFileSync('git', args, { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] });
const git = (...args) => gitRaw(...args).trimEnd();
const root = git('rev-parse', '--show-toplevel');
const files = [
  'firestore.rules',
  'lib/screens/checkout/checkout_screen.dart',
  'lib/screens/restaurant/restaurant_details_screen.dart',
  'lib/services/firebase_order_service.dart',
];
const privateContent = /-----BEGIN (?:[A-Z]+ )?PRIVATE KEY-----|["']private_key["']\s*:\s*["']|inchk_(?!EXEMPLO|EXAMPLE)[A-Za-z0-9_-]{16,}/i;
const entries = files.map(path => {
  const current = readFileSync(resolve(root, path), 'utf8');
  const base = gitRaw('-C', root, 'show', `HEAD:${path}`);
  if (privateContent.test(current) || privateContent.test(base)) {
    throw new Error(`Possible private credential in ${path}; no report exported. Review locally without sharing the credential.`);
  }
  const normalizedSha256 = createHash('sha256').update(current.replace(/^\uFEFF/, '').replaceAll('\r\n', '\n')).digest('hex');
  return { path, base, current, normalizedSha256 };
});
const report = {
  format: 'mane-infinitepay-local-review-v1',
  head: git('-C', root, 'rev-parse', 'HEAD'),
  branch: git('-C', root, 'branch', '--show-current'),
  files: entries,
};
const output = join(tmpdir(), `mane-infinitepay-revisao-${Date.now()}.json`);
writeFileSync(output, JSON.stringify(report, null, 2), { encoding: 'utf8', flag: 'wx', mode: 0o600 });
process.stdout.write(`REPORT: ${output}\n`);
process.stdout.write('Read-only report: 4 source files + their HEAD versions. No project files changed.\n');
