// Applies only the restaurant menu identity feature to an existing local copy.
// No pull, branch switch, staging, persistent backups, build or deploy.
import { spawnSync } from 'node:child_process';
import { existsSync, lstatSync, mkdirSync, mkdtempSync, readFileSync, renameSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { basename, dirname, join, resolve } from 'node:path';
import { randomUUID } from 'node:crypto';
import { pathToFileURL } from 'node:url';

export const CONFIGS = Object.freeze({
  cliente: Object.freeze({
    baseRef: '77874ffd482f416147e7d2e45c0fcfd8007505d8',
    targetRef: 'fd83b5ea4e1d0a6fc7db6dcf0856f922c529ddd3',
    previousRefs: Object.freeze(['15d8249108700a39ea6373f62f2502717d01b576', 'd2ccda96a431cdd68af63c64bd7a775de9de8dd3', '13bc83c6202431a888c6607f09ad4f4cd1b9f848']),
    paths: Object.freeze([
      'lib/screens/restaurant/restaurant_details_screen.dart',
      'lib/screens/product/product_details_screen.dart',
      'lib/widgets/restaurant/restaurant_header.dart',
      'lib/widgets/restaurant/restaurant_summary.dart',
      'lib/theme/restaurant_menu_branding.dart',
      'test/restaurant_header_branding_test.dart',
      'test/restaurant_menu_branding_test.dart',
      'test/restaurant_product_branding_test.dart',
      'test/product_image_url_test.dart',
      'docs/restaurant-branding.md',
    ]),
  }),
  painel: Object.freeze({
    baseRef: 'da50810c7c3fde78988c1503f2b48cf3374f8c1e',
    targetRef: 'fc8195d5213632c7117a8b74321f039f34c6a598',
    paths: Object.freeze([
      'lib/screens/restaurant_settings_screen.dart',
      'lib/utils/menu_brand_color.dart',
      'test/menu_brand_color_test.dart',
    ]),
  }),
});

function git(root, args) {
  return spawnSync('git', ['-C', root, ...args], { maxBuffer: 16 * 1024 * 1024 });
}
function gitValue(root, args) {
  const result = git(root, args);
  if (result.error || result.status !== 0) {
    throw new Error(`Git failed: ${args[0]}. ${result.error?.message ?? result.stderr?.toString('utf8').trim() ?? ''}`);
  }
  return result.stdout;
}
function normalize(data) {
  const text = new TextDecoder('utf-8', { fatal: true, ignoreBOM: true }).decode(data);
  if (text.includes('\0')) throw new Error('Arquivo de codigo com bytes binarios/UTF-16. Nenhuma conversao automatica foi feita.');
  return text.replace(/^\uFEFF/, '').replaceAll('\r\n', '\n');
}
function same(first, second) {
  return first === null || second === null ? first === second : normalize(first) === normalize(second);
}
function exact(first, second) {
  return first === null || second === null ? first === second : first.equals(second);
}
function encode(text, previous) {
  const source = previous?.toString('utf8') ?? '';
  const bom = source.startsWith('\uFEFF') ? '\uFEFF' : '';
  const content = source.includes('\r\n') ? text.replaceAll('\n', '\r\n') : text;
  return Buffer.from(bom + content, 'utf8');
}
function sourceAt(root, ref, path) {
  const entries = gitValue(root, ['ls-tree', '-z', ref, '--', path]).toString('utf8').split('\0').filter(Boolean);
  if (entries.length === 0) return null;
  if (entries.length !== 1 || !/^100(?:644|755) blob [a-f0-9]+\t/.test(entries[0])) {
    throw new Error(`Expected a regular source file in Git: ${path}`);
  }
  return gitValue(root, ['show', `${ref}:${path}`]);
}
function assertPlainPath(root, path) {
  let candidate = root;
  for (const part of path.split('/')) {
    candidate = join(candidate, part);
    const entry = lstatSync(candidate, { throwIfNoEntry: false });
    if (entry?.isSymbolicLink()) {
      throw new Error(`Symbolic links are not updated: ${path}`);
    }
  }
  if (existsSync(candidate) && !statSync(candidate).isFile()) {
    throw new Error(`Expected a regular file: ${path}`);
  }
  return candidate;
}
function currentAt(file) {
  try { return readFileSync(file); }
  catch (error) { if (error.code === 'ENOENT') return null; throw error; }
}

// This obsolete local test was supplied by the user. Change its single stale
// assertion only; never replace other tests or the runtime image optimizer.
function updateKnownImageTest(root, path, current) {
  if (path !== 'test/product_image_url_test.dart' || current === null) return null;
  const helper = join(root, 'lib/services/product_image_url.dart');
  if (!existsSync(helper) || !/maximumWidth\.clamp\(\s*1,\s*1600\s*\)/.test(readFileSync(helper, 'utf8'))) return null;
  const text = normalize(current);
  const originalDeclaration = /const\s+original\s*=\s*['"]https:\/\/res\.cloudinary\.com\/demo\/image\/upload\/v123\/folder\/pizza\.jpg['"]\s*;/g;
  if ([...text.matchAll(originalDeclaration)].length !== 1) return null;
  const pattern = /expect\(\s*productImageUrl\(original,\s*maximumWidth:\s*2000\),\s*productImageUrl\(original\)\s*\);/g;
  const matches = [...text.matchAll(pattern)].length;
  if (matches !== 1) {
    // An earlier selective update may preserve formatting/custom tests that
    // differ from the committed file. Recognize its exact two assertions.
    const corrected = /expect\(\s*productImageUrl\(original,\s*maximumWidth:\s*2000\),\s*['"]https:\/\/res\.cloudinary\.com\/demo\/image\/upload\/f_auto,q_auto:good,c_limit,w_1600\/v123\/folder\/pizza\.jpg['"]\s*,?\s*\);/;
    const legacyDefault = /expect\(\s*productImageUrl\(original\),\s*['"]https:\/\/res\.cloudinary\.com\/demo\/image\/upload\/f_auto,q_auto:good,c_limit,w_1000\/v123\/folder\/pizza\.jpg['"]\s*,?\s*\);/;
    return matches === 0 && corrected.test(text) && legacyDefault.test(text) ? text : null;
  }
  const prefix = 'https://res.cloudinary.com/demo/image/upload/f_auto,q_auto:good,c_limit,w_';
  return text.replace(pattern, `expect(\n      productImageUrl(original, maximumWidth: 2000),\n      '${prefix}1600/v123/folder/pizza.jpg',\n    );\n    expect(\n      productImageUrl(original),\n      '${prefix}1000/v123/folder/pizza.jpg',\n    );`)
    .replace('caps delivery dimensions at 1000', 'caps delivery dimensions at 1600');
}

// Prefer an exact scoped patch when it fits. Ignoring indentation changes in
// the reviewed feature avoids treating a formatter-only reindent as a change
// to a restaurant's independent local business logic. Apply in a temp tree.
function scopedPatch(root, baseRef, targetRef, path, current, appliedOnly = false) {
  const directory = mkdtempSync(join(tmpdir(), 'mane-menu-patch-'));
  try {
    const file = join(directory, path);
    mkdirSync(dirname(file), { recursive: true });
    writeFileSync(file, normalize(current), 'utf8');
    const patch = join(directory, 'identity.patch');
    gitValue(root, ['diff', '--no-ext-diff', '--no-textconv', '--no-color', '--no-renames', '--ignore-space-change', `--output=${patch}`, baseRef, targetRef, '--', path]);
    const options = ['apply', '--ignore-space-change', '--whitespace=nowarn'];
    if (git(directory, [...options, '--reverse', '--check', '--', patch]).status === 0) return normalize(current);
    if (appliedOnly) return null;
    if (git(directory, [...options, '--check', '--', patch]).status !== 0) return null;
    if (git(directory, [...options, '--', patch]).status !== 0) return null;
    return normalize(readFileSync(file));
  } finally {
    rmSync(directory, { recursive: true, force: true });
  }
}

function threeWay(root, base, current, target, label) {
  const directory = mkdtempSync(join(tmpdir(), 'mane-menu-merge-'));
  try {
    const files = ['local', 'base', 'feature'].map(name => join(directory, name));
    [current, base, target].forEach((data, index) => writeFileSync(files[index], normalize(data), 'utf8'));
    const result = git(root, ['merge-file', '-p', '-L', label, '-L', 'existing-menu-base', '-L', 'restaurant-identity', ...files]);
    if (result.error) throw result.error;
    if (result.status !== 0) return null;
    return normalize(result.stdout);
  } finally {
    rmSync(directory, { recursive: true, force: true });
  }
}

// Older photo-optimization copies add their helper import at the same anchor
// as the branding import. Merge those two independent directives without
// discarding the local productImageUrl(...) call or any product/cart logic.
function mergeProductImageImport(root, baseRef, targetRef, path, base, current, target) {
  if (path !== 'lib/screens/product/product_details_screen.dart') return null;
  const text = normalize(current), baseText = normalize(base), targetText = normalize(target);
  const helperPattern = /^import ['"]\.\.\/\.\.\/services\/product_image_url\.dart['"];[ \t]*\n/gm;
  const modelPattern = /^import ['"]\.\.\/\.\.\/models\/product\.dart['"];[ \t]*\n/gm;
  const helper = [...text.matchAll(helperPattern)];
  const classStart = text.search(/^class[ \t]/m);
  if (helper.length !== 1 || classStart < 0 || helper[0].index >= classStart) return null;
  const prefix = text.slice(0, classStart);
  if (!prefix.split('\n').every(line => !line.trim() || /^import ['"][^'"]+['"];[ \t]*$/.test(line))) return null;
  if ([...prefix.matchAll(modelPattern)].length !== 1 || [...baseText.matchAll(helperPattern)].length || [...targetText.matchAll(helperPattern)].length) return null;
  const line = helper[0][0];
  const without = text.slice(0, helper[0].index) + text.slice(helper[0].index + line.length);
  const relocated = Buffer.from(line + without, 'utf8');
  const merged = scopedPatch(root, baseRef, targetRef, path, relocated)
    ?? threeWay(root, base, relocated, target, path);
  if (merged === null) return null;
  const helperAfter = [...merged.matchAll(helperPattern)];
  if (helperAfter.length !== 1) return null;
  const clean = merged.slice(0, helperAfter[0].index) + merged.slice(helperAfter[0].index + helperAfter[0][0].length);
  const modelAfter = [...clean.slice(0, clean.search(/^class[ \t]/m)).matchAll(modelPattern)];
  if (modelAfter.length !== 1) return null;
  const position = modelAfter[0].index + modelAfter[0][0].length;
  return clean.slice(0, position) + line + clean.slice(position);
}

export class IdentityConflictError extends Error {
  constructor(paths) {
    super(`Atualizacao interrompida antes de escrever. Arquivos com alteracoes que precisam ser conciliadas:\n${paths.map(path => `- ${path}`).join('\n')}\nNenhum arquivo do projeto foi alterado.`);
    this.name = 'IdentityConflictError';
    this.paths = paths;
  }
}

export function prepareIdentityUpdate({ root = process.cwd(), kind, baseRef, targetRef, previousRefs } = {}) {
  root = gitValue(resolve(root), ['rev-parse', '--show-toplevel']).toString('utf8').trim();
  if (!kind) {
    const remote = gitValue(root, ['remote', 'get-url', 'origin']).toString('utf8').trim().replace(/\.git$/, '');
    if (remote.endsWith('/mane-delivery-painel-restaurante')) kind = 'painel';
    else if (remote.endsWith('/mane-delivery')) kind = 'cliente';
    else throw new Error('Execute na pasta Git do cliente ou do painel do Mane Delivery.');
  }
  const config = CONFIGS[kind];
  if (!config) throw new Error('Projeto desconhecido.');
  const customRefs = baseRef !== undefined || targetRef !== undefined;
  baseRef ??= config.baseRef;
  targetRef ??= config.targetRef;
  previousRefs ??= customRefs ? [] : (config.previousRefs ?? []);
  if (!Array.isArray(previousRefs)) throw new Error('Invalid previous feature references.');
  for (const ref of [baseRef, targetRef, ...previousRefs]) {
    if (!/^[a-fA-F0-9]{7,40}$/.test(ref)) throw new Error('Invalid feature reference.');
    gitValue(root, ['cat-file', '-e', `${ref}^{commit}`]);
  }
  const changes = [], unchanged = [], conflicts = [];
  for (const path of config.paths) {
    const file = assertPlainPath(root, path);
    const base = sourceAt(root, baseRef, path);
    const target = sourceAt(root, targetRef, path);
    const previous = currentAt(file);
    if (target === null) throw new Error(`Feature file missing in Git: ${path}`);
    if (same(previous, target)) { unchanged.push(path); continue; }
    let merged;
    if (base === null) {
      if (previous === null) merged = normalize(target);
      else {
        merged = updateKnownImageTest(root, path, previous);
        if (merged === null) {
          for (const earlierRef of previousRefs) {
            const earlier = sourceAt(root, earlierRef, path);
            // A file introduced by a prior version may be upgraded only when
            // its current contents exactly match that reviewed version.
            if (earlier !== null && same(previous, earlier)) {
              merged = normalize(target);
              break;
            }
          }
        }
      }
    } else if (previous === null) {
      merged = null;
    } else if (same(previous, base)) {
      merged = normalize(target);
    } else {
      merged = scopedPatch(root, baseRef, targetRef, path, previous)
        ?? threeWay(root, base, previous, target, path)
        ?? mergeProductImageImport(root, baseRef, targetRef, path, base, previous, target);
      // Support a previously installed branding version only after proving its
      // complete per-file delta is present. Partial/custom overlaps still stop.
      if (merged === null) {
        for (const earlierRef of previousRefs) {
          const earlier = sourceAt(root, earlierRef, path);
          if (earlier === null || same(earlier, base)) continue;
          const exactEarlier = same(previous, earlier);
          if (!exactEarlier && scopedPatch(root, baseRef, earlierRef, path, previous, true) === null) continue;
          merged = exactEarlier ? normalize(target)
            : scopedPatch(root, earlierRef, targetRef, path, previous)
              ?? threeWay(root, earlier, previous, target, path);
          if (merged !== null) break;
        }
      }
    }
    if (merged === null || merged === undefined) { conflicts.push(path); continue; }
    const data = encode(merged, previous);
    if (exact(previous, data)) unchanged.push(path);
    else changes.push({ path, file, previous, data });
  }
  if (conflicts.length) throw new IdentityConflictError(conflicts);
  return { root, kind, changes, unchanged };
}

function atomicWrite(file, data, mode) {
  mkdirSync(dirname(file), { recursive: true });
  const staging = join(dirname(file), `.${basename(file)}.mane-stage-${randomUUID()}`);
  try {
    writeFileSync(staging, data, { flag: 'wx', mode: mode ?? 0o644 });
    renameSync(staging, file);
  } finally {
    if (existsSync(staging)) rmSync(staging);
  }
}

export function commitIdentityUpdate(update) {
  const config = CONFIGS[update.kind];
  if (!config) throw new Error('Projeto desconhecido.');
  // Recheck every file after preparing all merges, before the first write.
  for (const change of update.changes) {
    if (!config.paths.includes(change.path) || assertPlainPath(update.root, change.path) !== change.file) throw new Error('Unexpected update path.');
    if (!exact(currentAt(change.file), change.previous)) throw new IdentityConflictError([change.path]);
  }
  const written = [];
  try {
    for (const change of update.changes) {
      assertPlainPath(update.root, change.path);
      if (!exact(currentAt(change.file), change.previous)) throw new Error(`Arquivo alterado durante a aplicacao: ${change.path}`);
      atomicWrite(change.file, change.data, change.previous ? statSync(change.file).mode : undefined);
      written.push(change);
    }
  } catch (error) {
    const pending = [];
    for (const change of [...written].reverse()) {
      try {
        assertPlainPath(update.root, change.path);
        // Never restore over changes made by an editor after our own write.
        if (!exact(currentAt(change.file), change.data)) { pending.push(change.path); continue; }
        if (change.previous === null) rmSync(change.file);
        else atomicWrite(change.file, change.previous, statSync(change.file).mode);
      } catch { pending.push(change.path); }
    }
    throw new Error(`Falha ao aplicar a melhoria: ${error.message}${pending.length ? `\nRevise os arquivos ja escritos: ${pending.join(', ')}` : '\nOs arquivos escritos por esta execucao foram restaurados a partir da memoria.'}`);
  }
  return written.map(change => change.path);
}

export function applyIdentityUpdate(options) {
  const update = prepareIdentityUpdate(options);
  return commitIdentityUpdate(update);
}

if (process.argv[1] && pathToFileURL(resolve(process.argv[1])).href === import.meta.url) {
  try {
    const args = process.argv.slice(2);
    if (args.some(arg => arg !== '--dry-run')) throw new Error('Use sem argumentos ou com --dry-run.');
    const update = prepareIdentityUpdate();
    if (args.includes('--dry-run')) {
      console.log(`Compatibilidade conferida: ${update.changes.length} arquivo(s) de ${update.kind} podem receber a identidade.`);
    } else {
      const applied = commitIdentityUpdate(update);
      console.log(`Identidade do cardapio aplicada: ${applied.length} arquivo(s) do ${update.kind}.`);
      console.log('Suas alteracoes locais independentes foram preservadas. Branch e indice Git permanecem iguais.');
      console.log('Nenhum build ou deploy foi executado.');
    }
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
}
