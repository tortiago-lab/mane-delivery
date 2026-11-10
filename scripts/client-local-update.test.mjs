import test from 'node:test';
import assert from 'node:assert/strict';
import {execFileSync, spawnSync} from 'node:child_process';
import {createHash} from 'node:crypto';
import {mkdtempSync, readFileSync, writeFileSync, rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {dirname, join, resolve} from 'node:path';
import {fileURLToPath} from 'node:url';

const repo = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const updater = join(repo, 'scripts/aplicar-mercadopago-producao-local.mjs');
const git = (cwd, ...args) => execFileSync('git', args, {cwd, encoding: 'utf8'});
const base = git(repo, 'rev-parse', 'c5cffb2').trim();
const target = git(repo, 'rev-parse', 'HEAD').trim();
const promo = 'lib/screens/home/promo_banner.dart';
const header = 'lib/widgets/restaurant/restaurant_header.dart';
const home = 'lib/screens/home/home_screen.dart';
const image = 'lib/services/product_image_url.dart';

function fixture(t, revision = base) {
  const cwd = mkdtempSync(join(tmpdir(), 'mane-updater-test-'));
  t.after(() => rmSync(cwd, {recursive: true, force: true}));
  git(repo, 'clone', '--quiet', '--shared', '--no-checkout', repo, cwd);
  git(cwd, 'checkout', '--quiet', revision);
  writeFileSync(join(cwd, '.git/FETCH_HEAD'), `${target}\t\tbranch 'main' of local\n`);
  return cwd;
}
const read = (cwd, path) => readFileSync(join(cwd, path), 'utf8');
const edit = (cwd, path, fn) => writeFileSync(join(cwd, path), fn(read(cwd, path)));
const apply = cwd => spawnSync(process.execPath, [updater], {cwd, encoding: 'utf8'});
function succeeded(result) {
  assert.equal(result.status, 0, result.stderr);
}

test('preserves custom banner layout and CRLF while applying image optimization', t => {
  const cwd = fixture(t);
  edit(cwd, promo, text => '\ufeff' + text.replaceAll('0xFF101113', '0xFF223344')
    .replaceAll('\n', '\r\n') + '\r\n// Marketing banner customization.\r\n');
  succeeded(apply(cwd));
  const updated = read(cwd, promo);
  assert.ok(updated.includes('0xFF223344'));
  assert.ok(updated.includes('// Marketing banner customization.'));
  assert.ok(updated.includes('stream: _bannersStream,'));
  assert.ok(updated.includes('cacheWidth: pixels,'));
  assert.ok(updated.includes('fit: BoxFit.contain,'));
  assert.equal(updated.replaceAll('\r\n', '').includes('\n'), false);
  const second = apply(cwd);
  succeeded(second);
  assert.match(second.stdout, /0 arquivo\(s\)/);
  assert.equal(read(cwd, promo), updated);
});

test('preserves custom home, header and image helper changes together', t => {
  const cwd = fixture(t);
  for (const path of [home, header, image]) {
    edit(cwd, path, text => text + `\n// Local customization in ${path}\n`);
  }
  succeeded(apply(cwd));
  for (const path of [home, header, image]) {
    assert.ok(read(cwd, path).includes(`// Local customization in ${path}`));
  }
  assert.ok(read(cwd, home).includes('stream: _restaurantsStream,'));
  assert.ok(read(cwd, image).includes('int imageDecodeWidth('));
  assert.equal(read(cwd, header).includes('BackdropFilter('), false);
});

test('conflicting banner change stops all writes, including earlier planned files', t => {
  const cwd = fixture(t);
  edit(cwd, promo, text => text.replace('FilterQuality.high', 'FilterQuality.low'));
  const before = new Map([promo, header, home, image].map(path => [path, read(cwd, path)]));
  const result = apply(cwd);
  assert.notEqual(result.status, 0);
  assert.match(result.stderr, /Alteracoes locais em conflito: lib\/screens\/home\/promo_banner.dart/);
  assert.match(result.stderr, /nada foi aplicado/);
  for (const [path, content] of before) assert.equal(read(cwd, path), content);
});

test('already optimized banners keep custom layout without duplicate fields', t => {
  const cwd = fixture(t, target);
  edit(cwd, promo, text => text + '\n// Custom after optimization.\n');
  const before = read(cwd, promo);
  const result = apply(cwd);
  succeeded(result);
  assert.match(result.stdout, /0 arquivo\(s\)/);
  assert.equal(read(cwd, promo), before);
});

const restaurantStream = `  late final Stream<QuerySnapshot<Map<String, dynamic>>> _restaurantsStream =
      FirebaseFirestore.instance.collection('restaurantes').snapshots();\n`;

test('reuses a stream already declared at a different location in local home', t => {
  const cwd = fixture(t);
  edit(cwd, home, text => text.replace(
    '  final TextEditingController _searchController = TextEditingController();',
    '  final TextEditingController _searchController = TextEditingController();\n' + restaurantStream,
  ) + '\n// Preserve home customization.\n');
  succeeded(apply(cwd));
  assert.equal(read(cwd, home).split(' _restaurantsStream =').length - 1, 1);
  assert.ok(read(cwd, home).includes('stream: _restaurantsStream,'));
  assert.ok(read(cwd, home).includes('// Preserve home customization.'));
  const second = apply(cwd);
  succeeded(second);
  assert.match(second.stdout, /0 arquivo\(s\)/);
});

test('repairs the duplicate stream left by the previous updater', t => {
  const cwd = fixture(t, target);
  edit(cwd, home, text => text.replace(restaurantStream, restaurantStream + '\n' + restaurantStream)
    + '\n// Preserve existing layout.\n');
  succeeded(apply(cwd));
  assert.equal(read(cwd, home).split(' _restaurantsStream =').length - 1, 1);
  assert.ok(read(cwd, home).includes('// Preserve existing layout.'));
  const second = apply(cwd);
  succeeded(second);
  assert.match(second.stdout, /0 arquivo\(s\)/);
});

test('different queries with the same field name require review and stop all writes', t => {
  const cwd = fixture(t, target);
  edit(cwd, home, text => text.replace(restaurantStream,
    restaurantStream + restaurantStream.replace("collection('restaurantes')", "collection('custom_restaurants')")));
  const before = read(cwd, home);
  const result = apply(cwd);
  assert.notEqual(result.status, 0);
  assert.match(result.stderr, /Declaracoes diferentes de _restaurantsStream/);
  assert.equal(read(cwd, home), before);
});

test('preexisting banner streams are not duplicated by the optimization', t => {
  const cwd = fixture(t);
  edit(cwd, promo, text => text.replace('  Timer? _timer;', `  Timer? _timer;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _bannersStream =
      FirebaseFirestore.instance.collection('admin_banners').snapshots();`));
  succeeded(apply(cwd));
  assert.equal(read(cwd, promo).split(' _bannersStream =').length - 1, 1);
});

test('custom restaurant upgrades to direct suggestion addition while preserving local logic', t => {
  const cwd = fixture(t);
  const restaurant = 'lib/screens/restaurant/restaurant_details_screen.dart';
  edit(cwd, restaurant, text => text + '\n// Preserve local restaurant checkout logic.\n');
  succeeded(apply(cwd));
  const updated = read(cwd, restaurant);
  assert.ok(updated.includes('// Preserve local restaurant checkout logic.'));
  assert.ok(updated.includes("import '../../services/cart_suggestion_action.dart';"));
  assert.ok(updated.includes('added = addSuggestedProductToCart('));
  assert.ok(updated.includes('.where((product) => !_suggestionNeedsOptions(product.id))'));
  const action = updated.split('                              onAdd: () {')[1].split('\n                              },')[0];
  assert.equal(action.includes('Navigator.'), false);
  assert.equal(action.includes('ProductDetailsScreen'), false);
  assert.ok(read(cwd, 'lib/services/cart_suggestion_action.dart').includes('quantidade: 1'));
  const second = apply(cwd);
  succeeded(second);
  assert.match(second.stdout, /0 arquivo\(s\)/);
});

for (const windowsFormat of [false, true]) {
  test('reviewed uploaded home upgrades without conflict: '+(windowsFormat?'Windows CRLF/BOM':'LF'), t => {
    const cwd = fixture(t, 'e473c49');
    const original = git(repo, 'show', 'e473c49:'+home);
    const anchor = '  final TextEditingController _searchController = TextEditingController();\n\n';
    const uploaded = original.replace(anchor, anchor.slice(0, -1));
    // Exactly the reviewed uploaded source, reconstructed without committing
    // another full copy or weakening protection of other local edits.
    assert.equal(createHash('sha256').update(uploaded).digest('hex'),
      '9ee01089ff4616bf601c4c5bcfaef8c81b919968f2d7da2aaabc1f2044c6d8d9');
    edit(cwd, home, () => windowsFormat?'\ufeff'+uploaded.replaceAll('\n','\r\n'):uploaded);
    succeeded(apply(cwd));
    const updated = read(cwd, home);
    assert.equal(updated.replace(/^\uFEFF/,'').replaceAll('\r\n','\n'), git(repo, 'show', target+':'+home));
    assert.ok(updated.includes('HomeHeaderInvitation(onPressed: _openWhatsApp)'));
    assert.equal(updated.split(' _restaurantsStream =').length - 1, 1);
    if (windowsFormat) assert.equal(updated.replaceAll('\r\n','').includes('\n'), false);
    const second = apply(cwd);
    succeeded(second);
    assert.match(second.stdout, /0 arquivo\(s\)/);
    assert.equal(read(cwd, home), updated);
  });
}
