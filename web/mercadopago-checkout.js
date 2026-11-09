/* The official SDK tokenizes the card. Mané never stores card number or CVV. */
(()=>{
'use strict';
let session,started=false,checking=false,timer;
const byId=id=>document.getElementById(id);
const isLive=()=>session?.mode==='production';
const messages={installments_not_allowed:'O cartão aceita somente pagamento à vista (1x). Reabra o pagamento para continuar.',payment_data_rejected:'O Mercado Pago não aceitou os dados desta tentativa. Cancele o pedido para conferir os dados e tentar outra forma de pagamento.',receiver_not_verified:'A conta recebedora ainda precisa ser validada.',restaurant_not_approved:'Pagamento online indisponível neste restaurante.',checkout_disabled:'Novos pagamentos estão temporariamente desativados. Você pode consultar a tentativa anterior.',production_configuration_missing:'Pagamento online indisponível. Escolha outra forma de pagamento.',test_seller_required:'Use as credenciais de uma conta vendedora de teste.',test_checkout_disabled:'O teste ainda não foi habilitado.',test_configuration_missing:'Falta configurar as credenciais de teste.',tester_not_authorized:'Esta conta do Mané não está autorizada para testar.',attempt_in_progress:'Há um pagamento em verificação. Consulte o resultado antes de tentar novamente.',price_verification_failed:'O valor do pedido mudou. Cancele esta tentativa para conferir o carrinho.',payer_email_required:'Informe o e-mail do comprador.',unauthenticated:'Sua sessão expirou. Reabra o pagamento para consultar o mesmo pedido.',paid_order_requires_refund:'Este pedido já foi pago. Fale com o restaurante para solicitar o estorno.',payment_not_cancelable:'O pagamento está em análise ou já foi aprovado. Confira o resultado antes de cancelar.'};
function showError(error){byId('message').hidden=false;byId('message').textContent=messages[error.code]??'Não foi possível consultar o pagamento. Consulte o resultado antes de tentar novamente.';}
async function api(path,body){
 const headers={Authorization:'Bearer '+session.token,...(body?{'Content-Type':'application/json'}:{})};
 const device=window.MP_DEVICE_SESSION_ID;
 if(typeof device==='string'&&/^[A-Za-z0-9_-]{1,200}$/.test(device))headers['X-meli-session-id']=device;
 const response=await fetch(session.workerUrl+'/mercadopago/'+session.mode+'/'+path,{method:body?'POST':'GET',headers,...(body?{body:JSON.stringify(body)}:{})});
 const data=await response.json();
 if(!response.ok){const e=new Error('Payment service');e.code=data.error;throw e;}
 if(data.mode!==session.mode)throw new Error('Unexpected payment mode');
 return data;
}
function armPolling(data){
 if(['approved','cancelled','refunded','charged_back'].includes(data.status)){clearInterval(timer);timer=null;}
 else if(!timer)timer=setInterval(poll,5000);
}
function render(data){
 if(data.status==='not_started')return;
 byId('message').hidden=true;
 byId('pixEmailForm').hidden=true;
 byId('pix').hidden=true;
 byId('paymentTitle').textContent='Pagamento do pedido';
 document.querySelector('.intro').textContent='Confira o resultado do pagamento abaixo.';
 byId('result').hidden=false;byId('paymentBrick_container').hidden=true;
 const titles={approved:'Pagamento aprovado',rejected:'Pagamento recusado',pending:'Aguardando pagamento',in_process:'Pagamento em análise',processing:'Conferindo a tentativa anterior',cancelled:'Pagamento cancelado',refunded:'Estorno registrado',charged_back:'Pagamento em contestação',in_mediation:'Pagamento em análise'};
 byId('status').textContent=(titles[data.status]??'Pagamento em verificação')+(!isLive()?' · teste':'');
 if(data.requiresReview){
  byId('status').textContent='Pagamento em conferência';
  byId('detail').textContent='O pagamento precisa ser conferido pelo restaurante. Acompanhe o pedido e entre em contato pelo chat.';
  byId('pix').hidden=true;byId('cancel').hidden=true;return;
 }
 byId('cancel').hidden=['approved','refunded','charged_back','cancelled'].includes(data.status);
 if(data.status==='approved'){
  byId('pix').hidden=true;
  byId('detail').textContent=isLive()?'Pagamento confirmado. Toque em Acompanhar pedido para ver o andamento.':'Simulação aprovada. Nenhum pedido real foi enviado.';
  clearInterval(timer);
 }
 if(data.status==='cancelled'){byId('pix').hidden=true;byId('detail').textContent='O pedido foi cancelado. Você pode voltar ao carrinho.';clearInterval(timer);}
 if(data.pixCode&&data.status==='pending'){
  byId('pix').hidden=false;byId('pixCode').value=data.pixCode;
  if(typeof data.pixImage==='string'&&/^[A-Za-z0-9+/=\r\n]+$/.test(data.pixImage))byId('qr').src='data:image/png;base64,'+data.pixImage;
 }
}
async function poll(){if(!session||checking)return;checking=true;try{render(await api('status?orderId='+encodeURIComponent(session.orderId)));}catch(e){showError(e);}finally{checking=false;}}
async function loadScript(src){await new Promise((resolve,reject)=>{const script=document.createElement('script');script.src=src;script.onload=resolve;script.onerror=reject;document.head.append(script);});}
async function generatePix(email){
 if(checking)return;
 checking=true;byId('generatePix').disabled=true;
 byId('message').hidden=false;byId('message').textContent='Gerando seu Pix…';
 try{
  const result=await api('payments',{orderId:session.orderId,formData:{payment_method_id:'pix',payer:{email}}});
  render(result);armPolling(result);
 }catch(e){
  showError(e);
  // Reconcile this same order after an uncertain response. Never generate
  // a second charge automatically or fall back to a manual restaurant key.
  byId('result').hidden=false;
  armPolling({status:'processing'});
 }finally{checking=false;byId('generatePix').disabled=false;}
}
async function initialize(){
 try{
  const config=await api('config?orderId='+encodeURIComponent(session.orderId));
  if(Number.isFinite(config.amount)&&config.amount>0){
   byId('orderAmount').textContent=new Intl.NumberFormat('pt-BR',{style:'currency',currency:'BRL'}).format(config.amount);
   byId('orderSummary').hidden=false;
  }
  byId('notice').textContent=isLive()?'Pague com Pix ou cartão. A confirmação aparece automaticamente.':'Ambiente de teste: use somente dados e cartões de teste do Mercado Pago. Nenhum pedido real será enviado.';
  byId('notice').hidden=isLive();
  byId('cancel').hidden=false;
  const previous=await api('status?orderId='+encodeURIComponent(session.orderId));
  if(previous.status!=='not_started'){render(previous);armPolling(previous);return;}
  if(isLive()){
   const security=document.createElement('script');security.src='https://www.mercadopago.com/v2/security.js';security.setAttribute('view','checkout');document.head.append(security);
  }
  if(session.initialPaymentMethod==='pix'){
   byId('paymentTitle').textContent='Pague com Pix';
   document.querySelector('.intro').textContent='Copie o código ou escaneie o QR Code no app do seu banco.';
   byId('paymentBrick_container').hidden=true;
   const email=typeof config.payer?.email==='string'?config.payer.email.trim():'';
   if(email){await generatePix(email);return;}
   byId('message').hidden=true;byId('pixEmailForm').hidden=false;return;
  }
  await loadScript('https://sdk.mercadopago.com/js/v2');
  const mp=new window.MercadoPago(config.publicKey,{locale:'pt-BR'});
  const name=typeof config.payer?.name==='string'?config.payer.name.trim().split(/\s+/):[];
  const payer={...(config.payer?.email?{email:config.payer.email}:{}),...(name.length?{firstName:name[0],lastName:name.slice(1).join(' ')}:{})};
  // Pix has its own direct flow above. Customer card checkout uses the
  // official card-only Brick, avoiding the generic payment-method list and
  // its promotional installment badge.
  const cardOnly=isLive()||session.initialPaymentMethod==='card';
  if(cardOnly){
   byId('paymentTitle').textContent='Cartão de crédito à vista';
   document.querySelector('.intro').textContent='Pagamento em uma única parcela.';
  }
  const initialPayer=cardOnly?(payer.email?{email:payer.email}:{}):payer;
  await mp.bricks().create(cardOnly?'cardPayment':'payment','paymentBrick_container',{
   initialization:{amount:config.amount,...(Object.keys(initialPayer).length?{payer:initialPayer}:{})},
   customization:{visual:{hideFormTitle:cardOnly,style:{customVariables:{baseColor:'#202124'}},...(cardOnly?{texts:{formTitle:'Cartão de crédito à vista',installmentsSectionTitle:'Pagamento à vista',selectInstallments:'1x'}}:{})},paymentMethods:cardOnly?{minInstallments:1,maxInstallments:1,types:{included:['credit_card']}}:{creditCard:'all',bankTransfer:'all',minInstallments:1,maxInstallments:1}},
   callbacks:{onReady:()=>{byId('message').hidden=true;},
    onError:()=>{byId('message').hidden=false;byId('message').textContent='Confira os dados ou reabra este pagamento.';},
    onSubmit:async(submission)=>{
     const formData=cardOnly?submission:submission.formData;
     byId('message').hidden=false;
     byId('message').textContent='Consultando o Mercado Pago…';
     try{const result=await api('payments',{orderId:session.orderId,formData});render(result);armPolling(result);}
     catch(e){showError(e);byId('result').hidden=false;armPolling({status:'processing'});throw e;}
    }}
  });
 }catch(e){showError(e);byId('result').hidden=false;byId('cancel').hidden=false;}
}
window.addEventListener('message',event=>{
 if(event.source!==window.parent||event.origin!==window.location.origin||started)return;
 let data;try{data=typeof event.data==='string'?JSON.parse(event.data):null;}catch{return;}
 if(data?.type!=='mane:mercadopago:init'||typeof data.token!=='string'||!data.token||!(/^[A-Za-z0-9_-]{1,128}$/.test(data.orderId??'')))return;
 data.mode??='test';if(!['test','production'].includes(data.mode))return;
 data.initialPaymentMethod??='all';if(!['all','pix','card'].includes(data.initialPaymentMethod))return;
 try{const url=new URL(data.workerUrl);if(url.origin!==data.workerUrl||url.protocol!=='https:')return;}catch{return;}
 session=data;started=true;initialize();
});
byId('refresh').addEventListener('click',poll);
byId('pixEmailForm').addEventListener('submit',event=>{
 event.preventDefault();
 const field=byId('pixEmail');if(!session||!field.reportValidity())return;
 generatePix(field.value.trim());
});
byId('cancel').addEventListener('click',async()=>{
 if(!session||checking||!window.confirm('Cancelar este pagamento e o pedido?'))return;
 checking=true;
 try{render(await api('cancel',{orderId:session.orderId}));}catch(e){showError(e);}finally{checking=false;}
});
byId('copy').addEventListener('click',async()=>{try{await navigator.clipboard.writeText(byId('pixCode').value);byId('copy').textContent='Copiado';}catch{byId('pixCode').select();}});
window.addEventListener('pagehide',()=>{clearInterval(timer);session=null;});
if(window.parent!==window)window.parent.postMessage(JSON.stringify({type:'mane:mercadopago:ready'}),window.location.origin);
})();
