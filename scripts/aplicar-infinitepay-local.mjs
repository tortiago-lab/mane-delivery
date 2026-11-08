// Applies the reviewed local merge. Default is check-only; never deploys.
import { execFileSync, spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { existsSync, readFileSync, writeFileSync, mkdirSync, realpathSync, rmSync } from 'node:fs';
import { dirname, resolve, sep, join } from 'node:path';
import { mkdtempSync } from 'node:fs';
import { tmpdir } from 'node:os';

const args = new Set(process.argv.slice(2));
for (const arg of args) if (!['--apply', '--commit', '--integrate-only'].includes(arg)) throw Error(`Unknown option: ${arg}`);
if (args.has('--integrate-only') && args.has('--commit')) throw Error('--integrate-only nao faz commit.');
if (args.has('--commit') && !args.has('--apply')) throw Error('--commit requires --apply');
const git = (...a) => execFileSync('git', a, { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] });
const root = realpathSync(git('rev-parse', '--show-toplevel').trim());
process.chdir(root);
const source = git('rev-parse', '--verify', 'FETCH_HEAD^{commit}').trim();
const fromGit = p => git('show', `${source}:${p}`);
const manifest = JSON.parse(fromGit('integrations/infinitepay/local-install-manifest.json'));
if (manifest.format !== 'mane-infinitepay-local-install-v1') throw Error('Invalid release manifest');
const normalize = s => s.replace(/^\uFEFF/, '').replaceAll('\r\n', '\n');
const hash = s => createHash('sha256').update(normalize(s)).digest('hex');
function location(p) {
  if (!p || p.includes('\\') || p.startsWith('/') || p.split('/').includes('..') ||
      !/^(lib\/|scripts\/|integrations\/infinitepay\/|test\/|firestore\.rules$|firebase\.json$)/.test(p)) throw Error('Invalid release path');
  const file = resolve(root, p);
  let parent = dirname(file);
  while (!existsSync(parent)) parent = dirname(parent);
  const real = realpathSync(parent);
  const compare = x => process.platform === 'win32' ? x.toLowerCase() : x;
  if (compare(real) !== compare(root) && !compare(real).startsWith(compare(root + sep))) throw Error(`Path escapes project: ${p}`);
  if (existsSync(file) && compare(realpathSync(file)) !== compare(file)) throw Error(`Symlink refused: ${p}`);
  return file;
}
function once(text, needle, replacement, label) {
  const i = text.indexOf(needle);
  if (i < 0 || text.indexOf(needle, i + needle.length) >= 0) throw Error(`Trecho local diferente: ${label}. Nenhum arquivo alterado.`);
  return text.slice(0, i) + replacement + text.slice(i + needle.length);
}
function routes(text) {
  let s = normalize(text);
  const hasReturn = s.includes("uri.path == '/pagamento-retorno'");
  if (hasReturn) {
    if (!s.includes('InfinitePayReturnScreen') || !s.includes("uri?.path == '/pagamento-retorno'")) throw Error('Rotas InfinitePay locais parcialmente alteradas. Nenhum arquivo alterado.');
    return s;
  }
  for (const imp of ["import 'screens/checkout/infinitepay_return_screen.dart';", "import 'screens/orders/orders_screen.dart';"]) {
    if (!s.includes(imp)) s = once(s, "import 'firebase_options.dart';", `import 'firebase_options.dart';\n${imp}`, 'importacao de rotas');
  }
  const mainRoute = "  if (uri.path == '/mane') {\n    return _buildMainRoute();\n  }";
  s = once(s, mainRoute, mainRoute + `\n\n  if (uri.path == '/pagamento-retorno') {
    return MaterialPageRoute<void>(settings: settings,
      builder: (_) => InfinitePayReturnScreen(orderId: infinitePayReturnOrderId(routeName)));
  }
  if (uri.path == '/meus-pedidos') {
    return MaterialPageRoute<void>(settings: settings, builder: (_) => const OrdersScreen());
  }`, 'navegacao do app');
  const start = 'List<Route<dynamic>> _generateInitialRoutes(String initialRouteName) {';
  s = once(s, start, start + `\n  final uri = Uri.tryParse(initialRouteName);
  if (uri?.path == '/pagamento-retorno' || uri?.path == '/meus-pedidos') {
    return [_buildMainRoute(), _generateAppRoute(RouteSettings(name: initialRouteName))!];
  }\n`, 'rota inicial');
  return s;
}
function repairText(text) {
  let result = normalize(text);
  const letters = 'áàâãäéèêëíìîïóòôõöúùûüçÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇ–—·';
  for (let pass = 0; pass < 2; pass++) for (const letter of letters) {
    const bytes = Buffer.from(letter, 'utf8');
    for (const bad of [bytes.toString('latin1'), new TextDecoder('windows-1252').decode(bytes)]) {
      result = result.replaceAll(bad, letter);
    }
  }
  return result;
}
function mergeTracking(local, remote) {
  const work = mkdtempSync(join(tmpdir(), 'mane-tracking-merge-'));
  try {
    const base = git('show', `${manifest.trackingBase}:lib/screens/orders/order_tracking_screen.dart`);
    const names = ['local', 'base', 'new'].map(n => join(work, n));
    [local, base, remote].forEach((s, i) => writeFileSync(names[i], repairText(s)));
    const result = spawnSync('git', ['merge-file', '-p', ...names], { encoding: 'utf8' });
    if (result.error || result.status !== 0) throw Error('O acompanhamento local tem alteracoes conflitantes. Nenhum arquivo alterado.');
    return result.stdout;
  } finally { rmSync(work, { recursive: true, force: true }); }
}
const plans = [];
const retained = new Set();
function retainUntracked(p, previous, target, entry) {
  const tracked = spawnSync('git', ['ls-files', '--error-unmatch', '--', p], { cwd: root, stdio: 'ignore' }).status === 0;
  if (tracked) return;
  if (hash(previous) === hash(target) || (entry.accepted ?? []).includes(hash(previous))) retained.add(p);
  else if (args.has('--commit') && (p.endsWith('.toml') || p.startsWith('lib/'))) {
    throw Error(`Configuracao/helper local precisa de revisao antes do commit: ${p}. Nada foi aplicado.`);
  }
}
function plan(p, target) {
  const file = location(p);
  const old = existsSync(file) ? readFileSync(file) : null;
  if (old && normalize(old.toString('utf8')) === normalize(target)) return;
  const crlf = old?.includes(Buffer.from('\r\n'));
  const data = Buffer.from(crlf ? normalize(target).replaceAll('\n', '\r\n') : normalize(target));
  plans.push({ p, file, old, data });
}
for (const entry of manifest.files) {
  if (args.has('--integrate-only')) {
    const frontend = entry.mode === 'reviewed' || entry.path.startsWith('lib/') ||
      ['scripts/build-infinitepay-web.mjs', 'scripts/infinitepay-build-config.mjs'].includes(entry.path);
    if (!frontend) continue;
  }
  const file = location(entry.path);
  const previous = existsSync(file) ? readFileSync(file, 'utf8') : null;
  const target = fromGit(entry.path);
  if (previous !== null && hash(previous) === hash(target)) { retainUntracked(entry.path, previous, target, entry); continue; }
  if (previous !== null && entry.mode === 'preserve') { retainUntracked(entry.path, previous, target, entry); continue; }
  if (entry.mode === 'reviewed') {
    if (previous === null || ![entry.expected, ...(entry.transportVariants ?? [])].includes(hash(previous))) {
      throw Error(`Arquivo diferente da revisao: ${entry.path}. Assinatura atual: ${previous === null ? 'ausente' : hash(previous)}. Nada foi aplicado.`);
    }
  } else if (entry.mode === 'tracking' && previous !== null) {
    plan(entry.path, mergeTracking(previous, target)); continue;
  } else if (previous !== null && entry.mode !== 'generated' && !(entry.accepted ?? []).includes(hash(previous))) {
    throw Error(`Arquivo local precisa ser preservado/revisado: ${entry.path}. Nada foi aplicado.`);
  }
  plan(entry.path, target);
}
plan('lib/main.dart', routes(readFileSync(location('lib/main.dart'), 'utf8')));
const configPath = location('firebase.json');
const config = JSON.parse(normalize(readFileSync(configPath, 'utf8')));
const hook = config.hosting?.predeploy;
if (!Array.isArray(hook)) throw Error('firebase.json local nao tem predeploy esperado. Nenhum arquivo alterado.');
const buildHook = args.has('--integrate-only')
  ? 'node scripts/build-infinitepay-web.mjs' : 'node scripts/build-web.mjs';
if (!hook.includes(buildHook)) {
  const index = hook.findIndex(command => command === 'flutter build web' || command === 'node scripts/build-web.mjs');
  if (index < 0) throw Error('Comando de build local diferente. Nenhum arquivo alterado.');
  hook[index] = buildHook;
  plan('firebase.json', JSON.stringify(config, null, 2) + '\n');
}
if (args.has('--commit')) {
  const staged = spawnSync('git', ['diff', '--cached', '--quiet'], { cwd: root });
  if (staged.status !== 0) throw Error('Ja existem arquivos staged. Preserve-os antes de usar --commit. Nenhum arquivo alterado.');
}
console.log(`Release: ${source}\nArquivos a atualizar: ${plans.length}\nArquivos conhecidos a registrar: ${retained.size}`);
for (const item of plans) console.log(`  ${item.p}`);
if (!args.has('--apply') && !args.has('--integrate-only')) {
  console.log('CONFERENCIA OK. Nenhum arquivo alterado. Use --apply para integrar e validar; --commit salva o resultado validado.');
  process.exit(0);
}
if (!plans.length && (args.has('--integrate-only') || !retained.size)) { console.log('Os arquivos desta release ja estao integrados.'); process.exit(0); }
if (args.has('--integrate-only')) {
  const touched = [];
  try {
    for (const item of plans) {
      touched.push(item);
      mkdirSync(dirname(item.file), { recursive: true });
      writeFileSync(item.file, item.data);
    }
  } catch (error) {
    // Restore only writes from this invocation using already-read memory.
    // No backup directory/files are created in this mode.
    for (const item of touched.reverse()) {
      if (item.old) writeFileSync(item.file, item.old);
      else if (existsSync(item.file)) rmSync(item.file);
    }
    throw error;
  }
  console.log('CHECKOUT INTEGRADO. Worker local preservado. Sem backup, testes, build, commit ou deploy.');
  process.exit(0);
}
const backup = mkdtempSync(join(dirname(root), 'backup-mane-infinitepay-'));
for (const item of plans) if (item.old) {
  const dest = join(backup, item.p); mkdirSync(dirname(dest), { recursive: true }); writeFileSync(dest, item.old);
}
writeFileSync(join(backup, 'plan.json'), JSON.stringify({ source, files: plans.map(x => ({ path: x.p, existed: x.old !== null })) }, null, 2));
console.log(`BACKUP: ${backup}`);
function run(executable, a) {
  const result = spawnSync(executable, a, { cwd: root, stdio: 'inherit', shell: process.platform === 'win32' });
  if (result.error || result.status !== 0) throw Error(`Falha em ${executable}. Seus arquivos serao restaurados.`);
}
let validationComplete = false;
try {
  for (const item of plans) { mkdirSync(dirname(item.file), { recursive: true }); writeFileSync(item.file, item.data); }
  run('flutter', ['pub', 'get', '--enforce-lockfile']);
  run('flutter', ['analyze', '--no-pub', 'lib/main.dart', 'lib/screens/checkout', 'lib/screens/restaurant/restaurant_details_screen.dart', 'lib/screens/orders/order_tracking_screen.dart', 'lib/services/firebase_order_service.dart', 'lib/services/infinitepay_checkout_service.dart', 'lib/services/pending_infinitepay_order_store.dart']);
  run('flutter', ['test', '--no-pub', 'test/payment_method_sheet_test.dart', 'test/infinitepay_checkout_service_test.dart', 'test/infinitepay_resume_payment_card_test.dart', 'test/infinitepay_return_screen_test.dart', 'test/pending_infinitepay_order_store_test.dart', 'test/checkout_footer_layout_test.dart']);
  run('flutter', ['build', 'web', '--no-pub']);
  validationComplete = true;
} catch (error) {
  for (const item of plans) { if (item.old) writeFileSync(item.file, item.old); else if (existsSync(item.file)) rmSync(item.file); }
  console.error(`VALIDACAO FALHOU. Codigo original restaurado. Backup: ${backup}`);
  throw error;
}
if (validationComplete && args.has('--commit')) {
  const add = spawnSync('git', ['add', '--', ...new Set([...plans.map(x => x.p), ...retained])], { cwd: root, stdio: 'inherit' });
  if (add.status !== 0) throw Error('Integrado e validado, mas git add falhou. Backup preservado.');
  const commit = spawnSync('git', ['commit', '-m', 'Integrar InfinitePay preservando ajustes locais'], { cwd: root, stdio: 'inherit' });
  if (commit.status !== 0) throw Error('Integrado e validado, mas commit nao concluido. Arquivos mantidos; backup preservado.');
}
console.log('INTEGRACAO LOCAL VALIDADA. Nenhum deploy, push ou pagamento foi executado.');
