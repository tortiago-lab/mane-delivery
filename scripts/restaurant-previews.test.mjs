import { test } from 'node:test';
import assert from 'node:assert/strict';
import { mkdtemp, writeFile, readFile, readdir, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { renderPreview, fetchRestaurants, generate } from './restaurant-previews.mjs';

const origin = 'https://mane-delivery-cliente.web.app';
const template = (await readFile(new URL('../web/index.html', import.meta.url),'utf8')).replace('$FLUTTER_BASE_HREF','/');
const doc = (id, fields) => ({name:`projects/p/databases/(default)/documents/restaurantes/${id}`,fields:Object.fromEntries(Object.entries(fields).map(([k,v])=>[k,{stringValue:v}]))});
const response = body => ({ok:true,json:async()=>body});

test('restaurant metadata replaces default metadata and preserves Flutter and URL', () => {
  const html = renderPreview(template,'caseirinhos-da-tai',{restaurantName:'Caseirinhos da Tai',description:'Comida da Tai',logoUrl:'https://example.com/tai.png'},origin);
  assert.match(html, /<title>Caseirinhos da Tai \| Mané Delivery<\/title>/);
  assert.match(html, /property="og:url" content="https:\/\/mane-delivery-cliente.web.app\/restaurante\/caseirinhos-da-tai"/);
  assert.match(html, /property="og:image" content="https:\/\/example.com\/tai.png"/);
  assert.match(html, /name="twitter:description" content="Comida da Tai"/);
  assert.equal((html.match(/property="og:title"/g)||[]).length,1);
  assert.match(html, /flutter_bootstrap.js/);
  assert.match(html, /<base href="\/">/);
  assert.doesNotMatch(html, /http-equiv="refresh"/);
});
test('escapes Firestore text, rejects unsafe images, provides fallbacks', () => {
  const html=renderPreview(template,'tai',{name:'<script>" &',description:'$& <img src=x>',logoUrl:'javascript:alert(1)',imageUrl:'https://example.com/logo.jpg'},origin);
  assert.match(html,/&lt;script&gt;&quot; &amp;/);
  assert.match(html,/\$&amp; &lt;img src=x&gt;/);
  assert.doesNotMatch(html,/javascript:alert/);
  assert.match(html,/https:\/\/example.com\/logo.jpg/);
  assert.match(renderPreview(template,'tai',{},origin), /Confira o cardápio/);
  assert.throws(()=>renderPreview(template,'..',{},origin));
});
test('reads all Firestore pages with a public-fields mask', async () => {
  const urls=[];
  const result=await fetchRestaurants('p',async url=>{ urls.push(url); return response(urls.length===1?{documents:[doc('one',{name:'One'})],nextPageToken:'next'}:{documents:[doc('two',{name:'Two'})]}); });
  assert.equal(result.length,2);
  assert.equal(urls[1].searchParams.get('pageToken'),'next');
  assert.ok(urls[0].searchParams.getAll('mask.fieldPaths').includes('logoUrl'));
  await assert.rejects(fetchRestaurants('p',async()=>({ok:false,status:403})),/HTTP 403/);
});
test('repeat generation removes stale pages, preserves homepage, and failed fetch preserves output',async()=>{
  const output=await mkdtemp(join(tmpdir(),'mane-preview-'));
  try {
    await writeFile(join(output,'index.html'),template);
    await generate({output,fetcher:async()=>response({documents:[doc('old',{name:'Old'})]})});
    await generate({output,fetcher:async()=>response({documents:[doc('caseirinhos-da-tai',{restaurantName:'Caseirinhos da Tai'})]})});
    assert.deepEqual(await readdir(join(output,'restaurante')),['caseirinhos-da-tai']);
    assert.equal(await readFile(join(output,'index.html'),'utf8'),template);
    await assert.rejects(generate({output,fetcher:async()=>({ok:false,status:403})}));
    assert.deepEqual(await readdir(join(output,'restaurante')),['caseirinhos-da-tai']);
  } finally {await rm(output,{recursive:true,force:true});}
});
