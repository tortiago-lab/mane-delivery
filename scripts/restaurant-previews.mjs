import { readFile, writeFile, mkdir, rm, rename } from 'node:fs/promises';
import { resolve, dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const fields = ['name', 'restaurantName', 'description', 'logoUrl', 'profileImageUrl', 'image', 'imageUrl'];
const fallbackDescription = 'Confira o cardápio e faça seu pedido online pelo Mané Delivery.';
const escape = value => String(value).replace(/[&<>"']/g, c => ({'&':'&amp;', '<':'&lt;', '>':'&gt;', '"':'&quot;', "'":'&#39;'}[c]));
const text = value => typeof value === 'string' ? value.trim() : '';

export function imageUrl(data, origin) {
  for (const field of ['logoUrl', 'profileImageUrl', 'image', 'imageUrl']) {
    try {
      const url = new URL(text(data[field]));
      if (url.protocol === 'https:' && !url.username && !url.password) return url.href;
    } catch { /* Try the next existing image field. */ }
  }
  return `${origin}/favicon.png`;
}

export function renderPreview(template, id, data, origin) {
  if (!id || id === '.' || id === '..' || /[/\\\x00-\x1f]/.test(id)) throw new Error('Invalid restaurant document ID');
  const url = `${origin}/restaurante/${encodeURIComponent(id)}`;
  const name = text(data.name) || text(data.restaurantName) || 'Restaurante';
  const title = `${name} | Mané Delivery`;
  const description = text(data.description) || fallbackDescription;
  const image = imageUrl(data, origin);
  // Keep the built Flutter bootstrap, base href, icons and app unchanged.
  const html = template
    .replace(/<title\b[^>]*>[\s\S]*?<\/title>/gi, '')
    .replace(/<meta\b(?=[^>]*(?:name\s*=\s*["'](?:description|twitter:[^"']*)["']|property\s*=\s*["']og:[^"']*["']))[^>]*>/gi, '')
    .replace(/<link\b(?=[^>]*rel\s*=\s*["']canonical["'])[^>]*>/gi, '')
    .replace(/<script\b[^>]*type=["']application\/ld\+json["'][^>]*>[\s\S]*?<\/script>/gi, '');
  const meta = [
    `<title>${escape(title)}</title>`,
    `<meta name="description" content="${escape(description)}">`,
    `<link rel="canonical" href="${escape(url)}">`,
    ...Object.entries({ 'og:type':'website', 'og:site_name':'Mané Delivery', 'og:locale':'pt_BR', 'og:title':title, 'og:description':description, 'og:image':image, 'og:image:alt':name, 'og:url':url }).map(([key,value]) => `<meta property="${key}" content="${escape(value)}">`),
    ...Object.entries({ 'twitter:card':'summary_large_image', 'twitter:title':title, 'twitter:description':description, 'twitter:image':image }).map(([key,value]) => `<meta name="${key}" content="${escape(value)}">`),
  ].join('\n  ');
  if (!/<\/head>/i.test(html) || !/flutter_bootstrap\.js/.test(html) || !/<base\s+href=["']\//i.test(html)) throw new Error('Run flutter build web --base-href / first');
  return html.replace(/<\/head>/i, () => `${meta}\n</head>`);
}

export async function fetchRestaurants(project, fetcher = fetch) {
  const documents = [];
  const tokens = new Set();
  let token = '';
  do {
    const url = new URL(`https://firestore.googleapis.com/v1/projects/${encodeURIComponent(project)}/databases/(default)/documents/restaurantes`);
    url.searchParams.set('pageSize', '300');
    for (const field of fields) url.searchParams.append('mask.fieldPaths', field);
    if (token) url.searchParams.set('pageToken', token);
    const response = await fetcher(url, { signal: AbortSignal.timeout(30000) });
    if (!response.ok) throw new Error(`Firestore read failed: HTTP ${response.status}. Deploy cancelled; do not change Firestore rules to bypass this error.`);
    const page = await response.json();
    if (page.documents !== undefined && !Array.isArray(page.documents)) throw new Error('Invalid Firestore response');
    documents.push(...(page.documents || []));
    token = page.nextPageToken || '';
    if (token && tokens.has(token)) throw new Error('Repeated Firestore page token');
    tokens.add(token);
  } while (token);
  return documents.map(doc => ({
    // Flutter resolves this URL with restaurantes.doc(id), not a generated slug.
    id: doc.name.split('/').at(-1),
    data: Object.fromEntries(fields.map(field => [field, doc.fields?.[field]?.stringValue || ''])),
  }));
}

export async function generate({ project = 'pede-ai-floripa', origin = 'https://manedeliveryapp.com.br', output = join(root, 'build/web'), fetcher = fetch } = {}) {
  const parsed = new URL(origin);
  if (parsed.protocol !== 'https:' || parsed.origin !== origin) throw new Error('Origin must be an HTTPS origin without a trailing slash or path');
  const template = await readFile(join(output, 'index.html'), 'utf8');
  const restaurants = await fetchRestaurants(project, fetcher);
  // Fail before changing existing output if reading/rendering any restaurant fails.
  const pages = restaurants.map(({id,data}) => ({ file:id, html:renderPreview(template,id,data,origin) }));
  const staging = join(output, '.restaurant-previews');
  await rm(staging, { recursive:true, force:true });
  await mkdir(staging, { recursive:true });
  for (const page of pages) await writeFile(join(staging,page.file),page.html);
  await rm(join(output,'restaurante'), { recursive:true, force:true });
  await rename(staging,join(output,'restaurante'));
  console.log(`Generated ${pages.length} restaurant previews from Firestore. Homepage unchanged.`);
  return pages.length;
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  generate({project:process.env.PREVIEW_FIREBASE_PROJECT || 'pede-ai-floripa',origin:process.env.PREVIEW_SITE_ORIGIN || 'https://manedeliveryapp.com.br'}).catch(error => { console.error(error.message); process.exitCode=1; });
}
