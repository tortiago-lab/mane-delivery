// Apply only reviewed Mercado Pago test files. No backup, commit or deployment.
import {execFileSync} from 'node:child_process';
import {createHash} from 'node:crypto';
import {existsSync,readFileSync,writeFileSync,unlinkSync,mkdirSync} from 'node:fs';
import {resolve,dirname} from 'node:path';
const git=(...args)=>execFileSync('git',args,{encoding:'utf8'});
const root=git('rev-parse','--show-toplevel').trim();process.chdir(root);
const source=git('rev-parse','--verify','FETCH_HEAD^{commit}').trim();
const normalize=s=>s.replace(/^\uFEFF/,'').replaceAll('\r\n','\n');
const hash=s=>createHash('sha256').update(normalize(s)).digest('hex');
const files=[
  [
    "firestore.rules",
    "6d584be99722ad980af04751ab83fe5f8f20c832c71f0cd5e044025e14ce7562"
  ],
  [
    "lib/screens/checkout/checkout_screen.dart",
    "5136efc48bed1f85f3c318d89a5ce5b468177564ab9c1f33098d2540425c7a78"
  ],
  [
    "lib/services/firebase_order_service.dart",
    "fbc06fd60de54dc263c0a1a2e51be85810a03424198f733dba93a16b86bcbfca"
  ],
  [
    "lib/services/pending_infinitepay_order_store.dart",
    "6e27ff3550c4967c18f02e1ef216a09888103168716a5e742a65b0d7d3e0e517"
  ],
  [
    "lib/widgets/checkout/payment_method_sheet.dart",
    "0ec01a694d2e660844f7f285b6e0c977b2fcf583ab6c80e4de4548b9c973b9e6"
  ],
  [
    "scripts/infinitepay-build-config.mjs",
    "1bffebf515f6f56be4116efe0d1b6cf94de3c998cf01fbc225e94ad541b14bb1"
  ],
  [
    "pubspec.yaml",
    "eb864f345eb28c42b56bc3304fd2c1ee2cbdfce690cc790f272f29d72d2bb781"
  ],
  [
    "pubspec.lock",
    "93f35a733a107414d797ae1762f41ae078785bfda90db280fb1c4c1d45fbfeab"
  ],
  [
    "lib/screens/checkout/mercadopago_test_screen.dart",
    null
  ],
  [
    "lib/services/mercadopago_checkout_service.dart",
    null
  ],
  [
    "lib/widgets/checkout/mercadopago_form.dart",
    null
  ],
  [
    "lib/widgets/checkout/mercadopago_form_stub.dart",
    null
  ],
  [
    "lib/widgets/checkout/mercadopago_form_web.dart",
    null
  ],
  [
    "web/mercadopago-checkout.html",
    null
  ],
  [
    "web/mercadopago-checkout.js",
    null
  ]
];
const plans=[];
for(const [path,expected] of files){
 const file=resolve(root,path),target=git('show',source+':'+path);
 const previous=existsSync(file)?readFileSync(file):null;
 if(previous&&hash(previous.toString('utf8'))===hash(target))continue;
 if(previous&&(expected===null||hash(previous.toString('utf8'))!==expected))throw Error('Arquivo local precisa ser preservado: '+path+'. Nada foi aplicado.');
 if(!previous&&expected!==null)throw Error('Arquivo ausente: '+path+'. Nada foi aplicado.');
 const crlf=previous?.includes(Buffer.from('\r\n'));
 plans.push({file,previous,data:Buffer.from(crlf?normalize(target).replaceAll('\n','\r\n'):normalize(target))});
}
try{for(const p of plans){mkdirSync(dirname(p.file),{recursive:true});writeFileSync(p.file,p.data);}}
catch(error){for(const p of plans){if(p.previous)writeFileSync(p.file,p.previous);else if(existsSync(p.file))unlinkSync(p.file);}throw error;}
process.stdout.write('Mercado Pago preparado apenas para testes: '+plans.length+' arquivo(s). Sem cobrancas reais, build ou deploy.\n');
