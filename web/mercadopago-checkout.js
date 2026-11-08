/* Tokenized payment form. Secrets, card numbers and CVV never go to Mané. */
(()=>{
'use strict';
let session,started=false,checking=false,timer;
const byId=id=>document.getElementById(id);
const messages={test_seller_required:'As credenciais precisam ser de uma conta vendedora de teste do Mercado Pago.',test_checkout_disabled:'O teste ainda não foi habilitado.',test_configuration_missing:'Falta configurar as credenciais de teste no servidor.',tester_not_authorized:'Esta conta do Mané ainda não foi autorizada para testar.',attempt_in_progress:'Há uma tentativa em verificação. Consulte o resultado sem criar outro pagamento.',price_verification_failed:'O valor do carrinho mudou. Volte ao Mané para conferir.',payer_email_required:'Informe o e-mail da conta compradora de teste.',unauthenticated:'Sua sessão expirou. Volte e abra novamente o pagamento.'};
function showError(error){byId('message').textContent=messages[error.code]??'Não foi possível consultar o pagamento. Consulte o resultado antes de tentar novamente.';}
async function api(path,body){
 const response=await fetch(session.workerUrl+'/mercadopago/'+path,{method:body?'POST':'GET',headers:{Authorization:'Bearer '+session.token,...(body?{'Content-Type':'application/json'}:{})},...(body?{body:JSON.stringify(body)}:{})});
 const data=await response.json();
 if(!response.ok){const e=new Error('Payment service');e.code=data.error;throw e;}
 return data;
}
function render(data){
 if(data.status==='not_started')return;
 byId('result').hidden=false;
 const titles={approved:'Pagamento de teste aprovado',rejected:'Pagamento de teste recusado',pending:'Aguardando pagamento de teste',in_process:'Pagamento de teste em análise',processing:'Conferindo a tentativa anterior',cancelled:'Pagamento de teste cancelado',refunded:'Pagamento de teste estornado'};
 byId('status').textContent=titles[data.status]??'Pagamento de teste em verificação';
 if(data.status==='approved'){byId('paymentBrick_container').hidden=true;byId('pix').hidden=true;byId('detail').textContent='Confirmação verificada pelo servidor. Nenhum pedido real foi enviado.';clearInterval(timer);}
 if(data.pixCode&&data.status!=='approved'){
  byId('pix').hidden=false;byId('pixCode').value=data.pixCode;
  if(typeof data.pixImage==='string'&&/^[A-Za-z0-9+/=\r\n]+$/.test(data.pixImage))byId('qr').src='data:image/png;base64,'+data.pixImage;
 }
}
async function poll(){if(!session||checking)return;checking=true;try{render(await api('status?orderId='+encodeURIComponent(session.orderId)));}catch(e){showError(e);}finally{checking=false;}}
async function initialize(){
 try{
  const config=await api('config?orderId='+encodeURIComponent(session.orderId));
  if(config.mode!=='test')throw new Error('Unexpected mode');
  await new Promise((resolve,reject)=>{const script=document.createElement('script');script.src='https://sdk.mercadopago.com/js/v2';script.onload=resolve;script.onerror=reject;document.head.append(script);});
  const mp=new window.MercadoPago(config.publicKey,{locale:'pt-BR'});
  await mp.bricks().create('payment','paymentBrick_container',{
   initialization:{amount:config.amount},
   customization:{paymentMethods:{creditCard:'all',debitCard:'all',bankTransfer:'all',maxInstallments:12}},
   callbacks:{onReady:()=>{byId('message').textContent='Escolha Pix ou cartão para simular o pagamento.';},
    onError:()=>{byId('message').textContent='Confira os dados de teste ou reabra o pagamento.';},
    onSubmit:async({formData})=>{
     // No automatic POST retries: the server retains the idempotent attempt.
     byId('message').textContent='Consultando o Mercado Pago…';
     try{const payment=await api('payments',{orderId:session.orderId,formData});render(payment);byId('paymentBrick_container').hidden=true;timer??=setInterval(poll,5000);}
     catch(e){showError(e);byId('result').hidden=false;throw e;}
    }}
  });
  await poll();timer??=setInterval(poll,5000);
 }catch(e){showError(e);}
}
window.addEventListener('message',event=>{
 if(event.source!==window.parent||event.origin!==window.location.origin||started)return;
 let data;try{data=typeof event.data==='string'?JSON.parse(event.data):null;}catch{return;}
 if(data?.type!=='mane:mercadopago:init'||typeof data.token!=='string'||!data.token||!(/^[A-Za-z0-9_-]{1,128}$/.test(data.orderId??'')))return;
 try{const url=new URL(data.workerUrl);if(url.origin!==data.workerUrl||url.protocol!=='https:')return;}catch{return;}
 session=data;started=true;initialize();
});
byId('refresh').addEventListener('click',poll);
byId('copy').addEventListener('click',async()=>{try{await navigator.clipboard.writeText(byId('pixCode').value);byId('copy').textContent='Copiado';}catch{byId('pixCode').select();}});
window.addEventListener('pagehide',()=>{clearInterval(timer);session=null;});
if(window.parent!==window)window.parent.postMessage(JSON.stringify({type:'mane:mercadopago:ready'}),window.location.origin);
})();
