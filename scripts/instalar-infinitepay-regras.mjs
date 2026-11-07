// Instala somente as regras de seguranca InfinitePay no firestore.rules local.
// Nao publica regras, nao ativa o Worker e nao toca nos arquivos Flutter.
// Uso: node scripts/instalar-infinitepay-regras.mjs --dry-run (na raiz Flutter)
//      node scripts/instalar-infinitepay-regras.mjs
import fs from 'node:fs';
import cp from 'node:child_process';
const file='firestore.rules';
const oldRef='origin/codex/taxas-por-bairro';
const newRef='origin/feature/infinitepay-checkout-instalacao-segura-20261107';
const gitFile = (ref)=>cp.execFileSync('git',['show',ref+':'+file],{encoding:'utf8',maxBuffer:1024*1024});
const nl=s=>s.replace(/\r\n/g,'\n').replace(/^\uFEFF/,'');
if(!fs.existsSync(file))throw Error('Execute na raiz do projeto: firestore.rules nao encontrado.');
const current=fs.readFileSync(file,'utf8'),base=gitFile(oldRef),source=gitFile(newRef);
if(nl(current)!==nl(base))throw Error('Suas regras locais diferem da versao conhecida. Nenhum arquivo alterado. Envie o git diff -- firestore.rules para revisao.');
if(!source.includes("match /infinitepay_payments/{paymentId}"))throw Error('Branch de origem nao possui protecao InfinitePay.');
const unique=(text,s,label)=>{
 const i=text.indexOf(s);
 if(i<0||text.indexOf(s,i+s.length)!==-1)throw Error('Marcador ausente/duplicado: '+label);
 return i;
};
const extract=(text,start,end,label)=>{
 const a=unique(text,start,label+' inicio');
 const b=text.indexOf(end,a+start.length);
 if(b<0)throw Error('Fim nao encontrado: '+label);
 return text.slice(a,b);
};
const blocks=[
 ['    function validNewOrder() {','    // =========================================================\n    // CLIENTE INFORMA PAGAMENTO PIX','criar pedido'],
 ['    function validCustomerPixReport() {','    // =========================================================\n    // TRANSIÇÕES DE STATUS DOS PEDIDOS','Pix reportado'],
 ['    match /pedidos/{pedidoId} {','    // =========================================================\n    // PRODUTOS — COLEÇÃO EM PORTUGUÊS','protecao pedidos e tentativas'],
 ['    match /restaurantes/{restaurantId} {','    // =========================================================\n    // BANNERS DO PAINEL ADMINISTRATIVO','vinculo do recebedor'],
];
let updated=nl(current);
for(const [start,end,label] of blocks) {
 const before=extract(nl(base),start,end,label);
 const after=extract(nl(source),start,end,label);
 if(before===after)throw Error('Sem alteracoes em '+label);
 const n=unique(updated,before,label+' original');
 updated=updated.slice(0,n)+after+updated.slice(n+before.length);
}
const requirements=[
 "request.resource.data.paymentMethod == 'InfinitePay'",
 "request.resource.data.paymentStatus == 'Aguardando pagamento'",
 "match /infinitepay_payments/{paymentId}",
 "allow read, write: if false;",
 "data.get('infinitePayVerifiedHandle', '')",
 "resource.data.paymentStatus == 'Pago'",
];
for(const s of requirements)if(!updated.includes(s))throw Error('Protecao ausente: '+s);
if(process.argv.includes('--dry-run')) {
 console.log('PREVIA OK: regras InfinitePay compativeis; nenhum arquivo modificado.');
 process.exit(0);
}
const stamp=new Date().toISOString().replace(/[^0-9]/g,'').slice(0,14);
const backup=file+'.backup-infinitepay-'+stamp;
fs.copyFileSync(file,backup);
try{
 fs.writeFileSync(file,updated.replace(/\n/g,current.includes('\r\n')?'\r\n':'\n'),'utf8');
 console.log('REGRAS INFINITEPAY ADICIONADAS LOCALMENTE. NENHUM DEPLOY.');
 console.log('Backup: '+backup);
 console.log('NAO FAZER firebase deploy de regras ate validar o projeto e a seguranca.');
}catch(error){
 fs.copyFileSync(backup,file);
 throw error;
}
