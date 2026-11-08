// Updates only the two client files needed by the Mané Inteligente fix.
// No backup, commit, build or deploy. Refuses unknown local edits.
import {execFileSync} from 'node:child_process';
import {createHash} from 'node:crypto';
import {existsSync,readFileSync,writeFileSync,unlinkSync} from 'node:fs';
import {resolve} from 'node:path';
const git=(...args)=>execFileSync('git',args,{encoding:'utf8'});
const root=git('rev-parse','--show-toplevel').trim();
process.chdir(root);
const source=git('rev-parse','--verify','FETCH_HEAD^{commit}').trim();
const normalize=s=>s.replace(/^\uFEFF/,'').replaceAll('\r\n','\n');
const hash=s=>createHash('sha256').update(normalize(s)).digest('hex');
const files=[
 ['lib/screens/restaurant/restaurant_details_screen.dart','1e04887e0a4eaa10c2d4827508e9c6471e70bb30b03b0660d9ed2820d73cbb26'],
 ['lib/services/mane_smart_recommendation_service.dart',null],
];
const plans=[];
for(const [path,expected] of files){
 const file=resolve(root,path);
 const target=git('show',source+':'+path);
 const previous=existsSync(file)?readFileSync(file):null;
 if(previous&&hash(previous.toString('utf8'))===hash(target))continue;
 if(previous&&(expected===null||hash(previous.toString('utf8'))!==expected)){
   throw Error('Alteracoes locais precisam ser preservadas em '+path+'. Nada foi aplicado.');
 }
 if(!previous&&expected!==null)throw Error('Arquivo do restaurante ausente. Nada foi aplicado.');
 const crlf=previous?.includes(Buffer.from('\r\n'));
 plans.push({file,previous,data:Buffer.from(crlf?normalize(target).replaceAll('\n','\r\n'):normalize(target))});
}
try{for(const plan of plans)writeFileSync(plan.file,plan.data);}
catch(error){
 for(const plan of plans){if(plan.previous)writeFileSync(plan.file,plan.previous);else if(existsSync(plan.file))unlinkSync(plan.file);}
 throw error;
}
process.stdout.write('Mane Inteligente atualizado: '+plans.length+' arquivo(s). Publique o cliente no Firebase.\n');
