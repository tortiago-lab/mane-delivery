import test from 'node:test';
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {chmodSync, mkdirSync, mkdtempSync, readFileSync, readlinkSync, rmSync, symlinkSync, unlinkSync, writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {dirname, join} from 'node:path';
import {
  CONFIGS,
  applyIdentityUpdate,
  commitIdentityUpdate,
  prepareIdentityUpdate,
} from './aplicar-identidade-cardapio-local.mjs';

const git = (root, ...args) => execFileSync('git', args, {cwd: root, encoding: 'utf8'}).trim();
const read = (root, path) => readFileSync(join(root, path));
function write(root, path, content) {
  const file = join(root, path);
  mkdirSync(dirname(file), {recursive: true});
  writeFileSync(file, content);
}
function sample(path, revision) {
  return Array.from({length: 32}, (_, index) =>
    index === 5 ? `feature=${revision};` : `line_${index}=${path};`,
  ).join('\n') + '\n';
}
function fixture(t, kind, {baseMissing = []} = {}) {
  const root = mkdtempSync(join(tmpdir(), 'mane-menu-identity-'));
  t.after(() => rmSync(root, {recursive: true, force: true}));
  git(root, 'init', '--quiet');
  git(root, 'config', 'user.name', 'Menu Identity Test');
  git(root, 'config', 'user.email', 'menu-test@example.invalid');
  const paths = [...CONFIGS[kind].paths];
  assert.ok(paths.length > 1, 'The fixture must exercise the real allowlist.');
  for (const path of paths) {
    if (!baseMissing.includes(path)) write(root, path, sample(path, 'base'));
  }
  write(root, 'outside-menu.txt', 'Unrelated local data.\n');
  git(root, 'add', '.');
  git(root, 'commit', '--quiet', '-m', 'Fixture base');
  const baseRef = git(root, 'rev-parse', 'HEAD');
  for (const path of paths) write(root, path, sample(path, 'target'));
  git(root, 'add', '.');
  git(root, 'commit', '--quiet', '-m', 'Fixture menu feature');
  const targetRef = git(root, 'rev-parse', 'HEAD');
  git(root, 'checkout', '--quiet', '--detach', baseRef);
  return {root, kind, paths, baseRef, targetRef};
}
function snapshot(update) {
  return new Map(update.paths.map(path => {
    try { return [path, read(update.root, path)]; }
    catch (error) {
      if (error.code === 'ENOENT') return [path, null];
      throw error;
    }
  }));
}
function unchanged(update, before) {
  assert.deepEqual(snapshot(update), before, 'A rejected update must not write any menu file.');
}

for (const kind of ['cliente', 'painel']) {
  test(`${kind}: applies only menu files and is idempotent`, async t => {
    const update = fixture(t, kind);
    write(update.root, 'outside-menu.txt', 'Unrelated customized data.\n');
    git(update.root, 'add', 'outside-menu.txt');
    const stagedBefore = git(update.root, 'diff', '--cached', '--binary');
    const first = await applyIdentityUpdate(update);
    assert.deepEqual([...first].sort(), [...update.paths].sort());
    for (const path of update.paths) {
      assert.equal(read(update.root, path).toString(), sample(path, 'target'));
    }
    assert.equal(read(update.root, 'outside-menu.txt').toString(), 'Unrelated customized data.\n');
    const before = snapshot(update);
    const second = await applyIdentityUpdate(update);
    assert.deepEqual(second, []);
    unchanged(update, before);
    assert.equal(git(update.root, 'diff', '--cached', '--binary'), stagedBefore,
      'Installing menu changes must not stage files or alter existing staged changes.');
    assert.equal(git(update.root, 'rev-parse', 'HEAD'), update.baseRef,
      'Installing menu changes must not move the user branch.');
  });

  test(`${kind}: independent local customization survives the three-way merge`, async t => {
    const update = fixture(t, kind);
    const path = update.paths[0];
    write(update.root, path, sample(path, 'base').replace('line_25=', 'custom_local_25='));
    await applyIdentityUpdate(update);
    const merged = read(update.root, path).toString();
    assert.ok(merged.includes('feature=target;'));
    assert.ok(merged.includes('custom_local_25='));
    const before = snapshot(update);
    assert.deepEqual(await applyIdentityUpdate(update), []);
    unchanged(update, before);
  });

  test(`${kind}: a conflict in the last file prevents every write`, async t => {
    const update = fixture(t, kind);
    const path = update.paths.at(-1);
    write(update.root, path, sample(path, 'local-conflict'));
    const before = snapshot(update);
    await assert.rejects(async () => applyIdentityUpdate(update));
    unchanged(update, before);
    for (const [name, bytes] of before) {
      assert.equal(read(update.root, name).equals(bytes), true);
    }
  });

  test(`${kind}: existing local deletion is a conflict, not permission to recreate`, async t => {
    const update = fixture(t, kind);
    unlinkSync(join(update.root, update.paths.at(-1)));
    const before = snapshot(update);
    await assert.rejects(async () => prepareIdentityUpdate(update));
    unchanged(update, before);
  });

  test(`${kind}: a new target file cannot overwrite an unrelated local file`, async t => {
    const newPath = CONFIGS[kind].paths.at(-1);
    const update = fixture(t, kind, {baseMissing: [newPath]});
    write(update.root, newPath, 'Untracked custom implementation.\n');
    const before = snapshot(update);
    await assert.rejects(async () => applyIdentityUpdate(update));
    unchanged(update, before);
  });

  test(`${kind}: new target files are created without touching other changes`, async t => {
    const newPath = CONFIGS[kind].paths.at(-1);
    const update = fixture(t, kind, {baseMissing: [newPath]});
    await applyIdentityUpdate(update);
    assert.equal(read(update.root, newPath).toString(), sample(newPath, 'target'));
    assert.deepEqual(await applyIdentityUpdate(update), []);
  });

  test(`${kind}: a concurrent edit after preparation cancels the entire commit`, async t => {
    const update = fixture(t, kind);
    const prepared = await prepareIdentityUpdate(update);
    assert.ok(prepared.changes.length > 1);
    const path = update.paths.at(-1);
    write(update.root, path, sample(path, 'base') + '// Concurrent editor change.\n');
    const before = snapshot(update);
    await assert.rejects(async () => commitIdentityUpdate(prepared));
    unchanged(update, before);
  });

  test(`${kind}: preserves Windows BOM/CRLF and independent local edits`, async t => {
    const update = fixture(t, kind);
    const path = update.paths[0];
    const local = sample(path, 'base').replace('line_25=', 'custom_local_25=');
    write(update.root, path, '\ufeff' + local.replaceAll('\n', '\r\n'));
    await applyIdentityUpdate(update);
    const merged = read(update.root, path).toString();
    assert.equal(merged.charCodeAt(0), 0xfeff);
    assert.equal(merged.replaceAll('\r\n', '').includes('\n'), false);
    assert.ok(merged.includes('feature=target;'));
    assert.ok(merged.includes('custom_local_25='));
    const before = snapshot(update);
    assert.deepEqual(await applyIdentityUpdate(update), []);
    unchanged(update, before);
  });
}

const legacyImageTest = `import 'package:flutter_test/flutter_test.dart';
import 'package:mane_delivery/services/product_image_url.dart';

void main() {
  const original =
      'https://res.cloudinary.com/demo/image/upload/v123/folder/pizza.jpg';

  test('caps delivery dimensions at 1000 and preserves unsupported sources', () {
    expect(productImageUrl(original, maximumWidth: 2000), productImageUrl(original));
    for (final value in [
      'https://example.com/image/upload/v123/photo.jpg',
      '$original?token=secret',
    ]) {
      expect(productImageUrl(value), value);
    }
  });

  test('keep the local restaurant image customization test', () {
    expect('local customization', contains('customization'));
  });
}
`;
const imageTestPath = 'test/product_image_url_test.dart';
function legacyFixture(t, text = legacyImageTest, cap = 1600) {
  const update = fixture(t, 'cliente', {baseMissing: [imageTestPath]});
  write(update.root, 'lib/services/product_image_url.dart',
    `String productImageUrl(String source, {int maximumWidth = 1000}) {\n` +
    `  final width = maximumWidth.clamp(1, ${cap});\n` +
    `  return '$source?width=$width';\n}\n`);
  write(update.root, imageTestPath, text);
  return update;
}

for (const windows of [false, true]) {
  test(`migrates only the reviewed legacy image assertions (${windows ? 'Windows BOM/CRLF' : 'LF'})`, async t => {
    const text = windows ? '\ufeff' + legacyImageTest.replaceAll('\n', '\r\n') : legacyImageTest;
    const update = legacyFixture(t, text);
    const helper = read(update.root, 'lib/services/product_image_url.dart');
    await applyIdentityUpdate(update);
    const actual = read(update.root, imageTestPath).toString();
    const normalized = actual.replace(/^\ufeff/, '').replaceAll('\r\n', '\n');
    assert.ok(normalized.includes('caps delivery dimensions at 1600'));
    assert.ok(normalized.includes('c_limit,w_1600/v123/folder/pizza.jpg'));
    assert.ok(normalized.includes('c_limit,w_1000/v123/folder/pizza.jpg'));
    const localTest = legacyImageTest.slice(legacyImageTest.indexOf("  test('keep the local"));
    assert.ok(normalized.endsWith(localTest), 'Other locally added tests must be kept byte-for-byte.');
    assert.ok(normalized.includes("'$original?token=secret'"));
    assert.equal(normalized.includes('productImageUrl(original, maximumWidth: 2000), productImageUrl(original)'), false);
    assert.equal(read(update.root, 'lib/services/product_image_url.dart').equals(helper), true,
      'Migrating the test must not rewrite the runtime image helper.');
    if (windows) {
      assert.equal(actual.charCodeAt(0), 0xfeff);
      assert.equal(actual.replaceAll('\r\n', '').includes('\n'), false);
    }
    const before = snapshot(update);
    assert.deepEqual(await applyIdentityUpdate(update), []);
    unchanged(update, before);
  });
}

for (const [label, text, cap] of [
  ['unsupported assertion', legacyImageTest.replace('maximumWidth: 2000', 'maximumWidth: 2400'), 1600],
  ['two stale assertions', legacyImageTest.replace('    for (final value',
    '    expect(productImageUrl(original, maximumWidth: 2000), productImageUrl(original));\n    for (final value'), 1600],
  ['different source image', legacyImageTest.replace('v123/folder/pizza.jpg', 'v999/custom/sushi.jpg'), 1600],
  ['different runtime image cap', legacyImageTest, 1000],
]) {
  test(`does not overwrite an unreviewed legacy image test: ${label}`, async t => {
    const update = legacyFixture(t, text, cap);
    const before = snapshot(update);
    await assert.rejects(async () => applyIdentityUpdate(update));
    unchanged(update, before);
  });
}


test('a read permission failure is not mistaken for an absent new file', {
  skip: process.platform === 'win32' || process.getuid?.() === 0,
}, async t => {
  const newPath = 'lib/utils/menu_brand_color.dart';
  const update = fixture(t, 'painel', {baseMissing: [newPath]});
  const protectedDirectory = dirname(join(update.root, newPath));
  mkdirSync(protectedDirectory, {recursive: true});
  const before = snapshot(update);
  chmodSync(protectedDirectory, 0o000);
  try {
    await assert.rejects(async () => prepareIdentityUpdate(update),
      'An unreadable directory must stop preparation before any writes.');
  } finally {
    chmodSync(protectedDirectory, 0o700);
  }
  unchanged(update, before);
});


for (const parentLink of [false, true]) {
  test(`rejects a dangling symlink in the ${parentLink ? 'parent directory' : 'menu file'}`, {
    skip: process.platform === 'win32',
  }, async t => {
    const path = parentLink ? 'lib/utils/menu_brand_color.dart' : CONFIGS.painel.paths.at(-1);
    const update = fixture(t, 'painel', {baseMissing: parentLink ? [path] : []});
    const link = parentLink ? dirname(join(update.root, path)) : join(update.root, path);
    if (!parentLink) unlinkSync(link);
    const destination = join(update.root, parentLink ? 'missing-directory' : 'missing-file');
    symlinkSync(destination, link, parentLink ? 'dir' : 'file');
    const before = snapshot(update);
    await assert.rejects(async () => prepareIdentityUpdate(update));
    unchanged(update, before);
    assert.equal(readlinkSync(link), destination, 'The existing link must not be removed or replaced.');
  });
}

for (const source of ['local', 'target']) {
  test(`rejects invalid UTF-8 in a ${source} menu file without writing`, async t => {
    const update = fixture(t, 'cliente');
    const path = update.paths.at(-1);
    const invalid = Buffer.from([0xff, 0xfe, 0x00, 0x61, 0x0a]);
    if (source === 'target') {
      git(update.root, 'checkout', '--quiet', '--detach', update.targetRef);
      write(update.root, path, invalid);
      git(update.root, 'add', path);
      git(update.root, 'commit', '--quiet', '-m', 'Invalid UTF-8 feature file');
      update.targetRef = git(update.root, 'rev-parse', 'HEAD');
      git(update.root, 'checkout', '--quiet', '--detach', update.baseRef);
    } else {
      write(update.root, path, invalid);
    }
    const before = snapshot(update);
    await assert.rejects(async () => applyIdentityUpdate(update));
    unchanged(update, before);
  });
}

test('preserves a distant business edit when the target reindents the entire function', async t => {
  const update = fixture(t, 'cliente');
  const path = update.paths[0];
  const lines = [
    'void buildMenu() {',
    ...Array.from({length: 40}, (_, index) =>
      index === 3 ? '  final menuColor = legacyColor;' :
      index === 32 ? '  final checkoutFee = existingCalculation;' :
      `  print("menu line ${index}");`),
    '}',
    '',
  ];
  const base = lines.join('\n');
  write(update.root, path, base);
  git(update.root, 'add', path);
  git(update.root, 'commit', '--quiet', '-m', 'Menu function fixture base');
  update.baseRef = git(update.root, 'rev-parse', 'HEAD');
  const target = base.replace('legacyColor', 'restaurantColor')
    .split('\n').map(line => line ? `    ${line}` : line).join('\n');
  write(update.root, path, target);
  git(update.root, 'add', path);
  git(update.root, 'commit', '--quiet', '-m', 'Branded menu with formatter indentation');
  update.targetRef = git(update.root, 'rev-parse', 'HEAD');
  git(update.root, 'checkout', '--quiet', '--detach', update.baseRef);
  write(update.root, path, base.replace('existingCalculation', 'restaurantLocalFeeRule'));
  await applyIdentityUpdate(update);
  const result = read(update.root, path).toString();
  assert.ok(result.includes('final menuColor = restaurantColor;'));
  assert.ok(result.includes('final checkoutFee = restaurantLocalFeeRule;'));
  const before = snapshot(update);
  assert.deepEqual(await applyIdentityUpdate(update), []);
  unchanged(update, before);
});

function previousIdentityFixture(t, {withMarker = false} = {}) {
  const update = fixture(t, 'cliente');
  const path = update.paths[0];
  git(update.root, 'checkout', '--quiet', '--detach', update.targetRef);
  const addMarker = text => withMarker
    ? text.replace('line_20=', 'brand_identity_marker_v1=')
    : text;
  write(update.root, path, addMarker(sample(path, 'brand-v1')));
  git(update.root, 'add', path);
  git(update.root, 'commit', '--quiet', '-m', 'Previous restaurant identity feature');
  const previousRef = git(update.root, 'rev-parse', 'HEAD');
  write(update.root, path, addMarker(sample(path, 'brand-v2')));
  git(update.root, 'add', path);
  git(update.root, 'commit', '--quiet', '-m', 'Refined restaurant identity feature');
  update.targetRef = git(update.root, 'rev-parse', 'HEAD');
  git(update.root, 'checkout', '--quiet', '--detach', update.baseRef);
  return {...update, path, previousRef};
}

test('a proven previous identity upgrades while preserving local business edits', async t => {
  const update = previousIdentityFixture(t);
  write(update.root, update.path,
    sample(update.path, 'brand-v1').replace('line_25=', 'restaurant_local_fee_25='));
  const before = snapshot(update);
  // Explicit fixture refs must not pull arbitrary production previous refs in.
  await assert.rejects(async () => prepareIdentityUpdate(update));
  unchanged(update, before);

  const options = {...update, previousRefs: [update.previousRef]};
  await applyIdentityUpdate(options);
  const merged = read(update.root, update.path).toString();
  assert.ok(merged.includes('feature=brand-v2;'));
  assert.ok(merged.includes('restaurant_local_fee_25='));
  assert.equal(read(update.root, 'outside-menu.txt').toString(), 'Unrelated local data.\n');
  const applied = snapshot(update);
  assert.deepEqual(await applyIdentityUpdate(options), []);
  unchanged(update, applied);
});

test('an exact previous identity can receive the latest visual refinement', async t => {
  const update = previousIdentityFixture(t, {withMarker: true});
  const previousSource = execFileSync('git', ['show', `${update.previousRef}:${update.path}`], {
    cwd: update.root,
  });
  write(update.root, update.path, previousSource);
  await applyIdentityUpdate({...update, previousRefs: [update.previousRef]});
  const merged = read(update.root, update.path).toString();
  assert.ok(merged.includes('feature=brand-v2;'));
  assert.ok(merged.includes('brand_identity_marker_v1='));
});

test('an unrelated conflicting local identity is not assigned a guessed previous base', async t => {
  const update = previousIdentityFixture(t);
  write(update.root, update.path,
    sample(update.path, 'my-unreviewed-brand').replace('line_25=', 'restaurant_local_fee_25='));
  const before = snapshot(update);
  await assert.rejects(async () => applyIdentityUpdate({
    ...update,
    previousRefs: [update.previousRef],
  }));
  unchanged(update, before);
  assert.equal(read(update.root, 'outside-menu.txt').toString(), 'Unrelated local data.\n');
});

test('a partial previous identity must not be mistaken for the entire proven feature', async t => {
  const update = previousIdentityFixture(t, {withMarker: true});
  // The color line matches v1 but the second, distant v1 change is absent.
  write(update.root, update.path,
    sample(update.path, 'brand-v1').replace('line_25=', 'restaurant_local_fee_25='));
  const before = snapshot(update);
  await assert.rejects(async () => applyIdentityUpdate({
    ...update,
    previousRefs: [update.previousRef],
  }));
  unchanged(update, before);
});

function introducedIdentityFileFixture(t) {
  const path = CONFIGS.cliente.paths.at(-1);
  const update = fixture(t, 'cliente', {baseMissing: [path]});
  git(update.root, 'checkout', '--quiet', '--detach', update.targetRef);
  write(update.root, path, sample(path, 'brand-v1'));
  git(update.root, 'add', path);
  git(update.root, 'commit', '--quiet', '-m', 'First identity version introduces file');
  const previousRef = git(update.root, 'rev-parse', 'HEAD');
  write(update.root, path, sample(path, 'brand-v2'));
  git(update.root, 'add', path);
  git(update.root, 'commit', '--quiet', '-m', 'Next identity version refines introduced file');
  update.targetRef = git(update.root, 'rev-parse', 'HEAD');
  git(update.root, 'checkout', '--quiet', '--detach', update.baseRef);
  return {...update, path, previousRefs: [previousRef]};
}

test('an exact known previous copy of an introduced feature file upgrades idempotently', async t => {
  const update = introducedIdentityFileFixture(t);
  write(update.root, update.path, sample(update.path, 'brand-v1'));
  await applyIdentityUpdate(update);
  assert.equal(read(update.root, update.path).toString(), sample(update.path, 'brand-v2'));
  const before = snapshot(update);
  assert.deepEqual(await applyIdentityUpdate(update), []);
  unchanged(update, before);
});

test('a locally edited introduced feature file blocks the whole update', async t => {
  const update = introducedIdentityFileFixture(t);
  write(update.root, update.path,
    sample(update.path, 'brand-v1').replace('line_25=', 'local_customization_25='));
  const before = snapshot(update);
  await assert.rejects(async () => applyIdentityUpdate(update));
  unchanged(update, before);
  assert.equal(read(update.root, 'outside-menu.txt').toString(), 'Unrelated local data.\n');
});

const productImageImport = "import '../../services/product_image_url.dart';";
const productBrandImport = "import '../../theme/restaurant_menu_branding.dart';";
function productImportFixture(t, {bodyConflict = false} = {}) {
  const update = fixture(t, 'cliente');
  const path = 'lib/screens/product/product_details_screen.dart';
  const base = [
    "import 'package:flutter/material.dart';",
    '',
    "import '../../models/product.dart';",
    '',
    'class ProductDetails {',
    '  Color get accentColor => legacyAccent;',
    ...Array.from({length: 15}, (_, index) => `  // Existing product layout ${index}.`),
    '  Widget buildProductImage(String imageUrl) {',
    '    return Image.network(imageUrl);',
    '  }',
    ...Array.from({length: 15}, (_, index) => `  // Existing order handling ${index}.`),
    '  double get deliveryFee => existingFee;',
    '}',
    '',
  ].join('\n');
  write(update.root, path, base);
  git(update.root, 'add', path);
  git(update.root, 'commit', '--quiet', '-m', 'Product image fixture base');
  update.baseRef = git(update.root, 'rev-parse', 'HEAD');
  const target = base.replace("import '../../models/product.dart';",
    `import '../../models/product.dart';\n${productBrandImport}`)
    .replace('legacyAccent', 'widget.branding.color');
  write(update.root, path, target);
  git(update.root, 'add', path);
  git(update.root, 'commit', '--quiet', '-m', 'Product brand import and visual accent');
  update.targetRef = git(update.root, 'rev-parse', 'HEAD');
  git(update.root, 'checkout', '--quiet', '--detach', update.baseRef);
  const local = base.replace("import '../../models/product.dart';",
    `import '../../models/product.dart';\n${productImageImport}`)
    .replace('Image.network(imageUrl)', 'Image.network(productImageUrl(imageUrl))')
    .replace('existingFee', 'restaurantLocalFee');
  write(update.root, path, bodyConflict ? local.replace('legacyAccent', 'localCustomAccent') : local);
  return {...update, path};
}

test('adjacent product image and brand imports merge without losing image optimization or business edits', async t => {
  const update = productImportFixture(t);
  await applyIdentityUpdate(update);
  const merged = read(update.root, update.path).toString();
  assert.equal(merged.split(productImageImport).length - 1, 1);
  assert.equal(merged.split(productBrandImport).length - 1, 1);
  assert.ok(merged.includes('Image.network(productImageUrl(imageUrl))'));
  assert.ok(merged.includes('Color get accentColor => widget.branding.color;'));
  assert.ok(merged.includes('double get deliveryFee => restaurantLocalFee;'));
  assert.ok(merged.indexOf(productImageImport) > merged.indexOf("import '../../models/product.dart';"));
  const before = snapshot(update);
  assert.deepEqual(await applyIdentityUpdate(update), []);
  unchanged(update, before);
});

test('resolving an adjacent import collision must not hide a real product body conflict', async t => {
  const update = productImportFixture(t, {bodyConflict: true});
  const before = snapshot(update);
  await assert.rejects(async () => applyIdentityUpdate(update));
  unchanged(update, before);
  assert.ok(read(update.root, update.path).toString().includes('localCustomAccent'));
  assert.ok(read(update.root, update.path).toString().includes('Image.network(productImageUrl(imageUrl))'));
});
