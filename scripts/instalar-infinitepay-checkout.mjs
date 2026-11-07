// Executar na pasta Flutter depois de git fetch origin.
// Instala as partes InfinitePay a partir do proprio GitHub sem substituir checkout local.
// Cria backups, analisa, compila. Nao faz deploy ou ativa cobrancas.
import fs from 'node:fs';
import cp from 'node:child_process';
const ref='origin/feature/infinitepay-checkout-instalacao-segura-20261107';
const checkout='lib/screens/checkout/checkout_screen.dart';
const service='lib/services/firebase_order_service.dart';
const load=p=>fs.readFileSync(p,'utf8');
const donor=p=>cp.execFileSync('git',['show',ref+':'+p],{encoding:'utf8',maxBuffer:5*1024*1024});
const original=load(checkout),originalService=load(service);
if(original.includes('_startInfinitePayFlow')||original.includes('INFINITEPAY_WORKER_URL')) throw Error('InfinitePay ja aparece no checkout local.');
const canonical=donor(checkout),canonicalService=donor(service);
const nl=original.includes('\r\n')?'\r\n':'\n';
const normal=s=>s.replace(/\r?\n/g,nl);
const one=(text,find,repl,label)=>{
 const i=text.indexOf(find);
 if(i<0||text.indexOf(find,i+find.length)>=0)throw Error('Trecho diferente ou ambiguo: '+label);
 return text.slice(0,i)+repl+text.slice(i+find.length);
};
const between=(text,start,end,label)=>{
 const i=text.indexOf(start),j=text.indexOf(end,i+start.length);
 if(i<0||j<0)throw Error('Trecho ausente: '+label);
 return text.slice(i,j);
};
const inSection=(text,start,end,find,repl,label)=>{
 const section=between(text,start,end,label);
 return text.replace(section,one(section,find,repl,label));
};
let a=original,b=originalService;
for(const imp of ["import 'dart:convert';","import 'package:http/http.dart' as http;","import 'package:url_launcher/url_launcher.dart';"]){
 if(!a.includes(imp)) a=one(a,"import 'dart:async';","import 'dart:async';"+nl+imp,'importacao '+imp);
}
a=one(a,'enum CheckoutResult',normal(between(canonical,'// Feature OFF by default','enum CheckoutResult','flag'))+'enum CheckoutResult','flag InfinitePay');
a=one(a,'  bool _confirmingOrder = false;','  bool _infinitePayEnabled = false;'+nl+'  bool _confirmingOrder = false;','estado');
a=one(a,'    _loadRestaurantWhatsapp();','    _loadRestaurantWhatsapp();'+nl+'    _loadInfinitePayAvailability();','inicio');
const loadFeature=between(canonical,'  Future<void> _loadInfinitePayAvailability() async {','  bool get _usesNeighborhoodDeliveryFees','disponibilidade');
a=inSection(a,'class _CheckoutScreenState extends State<CheckoutScreen> {','  bool get _usesNeighborhoodDeliveryFees',
 '  @override'+nl+'  void dispose() {',normal(loadFeature)+'  @override'+nl+'  void dispose() {','leitura restaurante');
a=one(a,'_PaymentMethodSheet(selectedMethod: _paymentMethod)','_PaymentMethodSheet(selectedMethod: _paymentMethod, infinitePayEnabled: _infinitePayEnabled)','modal');
const selectFeature=between(canonical,"    if (selectedMethod == 'InfinitePay' && mounted) {","    if (selectedMethod == 'Pix' && mounted) {",'selecao');
a=inSection(a,'  Future<void> _openPaymentMethods() async {','  void _applyCoupon() {',
 "    if (selectedMethod == 'Pix' && mounted) {",
 normal(selectFeature)+"    if (selectedMethod == 'Pix' && mounted) {",'selecao metodo');
a=one(a,'  OrderRecord _createPendingPixOrder() {',
 "  OrderRecord _createPendingPixOrder({String paymentMethod = 'Pix'}) {",'pedido');
a=inSection(a,'  OrderRecord _createPendingPixOrder({','  Future<OrderRecord> _registerOrder()',
 '    if (existingOrder != null) {',
 '    if (existingOrder != null && existingOrder.paymentMethod == paymentMethod) {','reutilizar pedido');
a=inSection(a,'  OrderRecord _createPendingPixOrder({','  Future<OrderRecord> _registerOrder()',
 "      paymentMethod: 'Pix',",'      paymentMethod: paymentMethod,','pedido metodo');
const flow=between(canonical,'  Future<void> _startInfinitePayFlow() async {','  Future<void> _startPixFlow() async {','checkout InfinitePay');
a=one(a,'  Future<void> _startPixFlow() async {',normal(flow)+'  Future<void> _startPixFlow() async {','fluxo');
const branch=normal("      if (_paymentMethod == 'InfinitePay') {\n        await _startInfinitePayFlow();\n        return;\n      }\n");
a=inSection(a,'  Future<void> _confirmOrder() async {','    setState(() {'+nl+'      _confirmingOrder = true;',
 "    if (_paymentMethod == 'Pix') {",branch+nl+"    if (_paymentMethod == 'Pix') {",'confirmacao');
a=inSection(a,'  String get _primaryCheckoutActionLabel {','  IconData get _primaryCheckoutActionIcon {',
 "    if (_paymentMethod == 'Pix') {",
 normal("    if (_paymentMethod == 'InfinitePay') {\n      return 'Pagar pela InfinitePay';\n    }\n")+
 nl+"    if (_paymentMethod == 'Pix') {",'rotulo');
a=inSection(a,'  IconData get _primaryCheckoutActionIcon {','  Future<void> _handlePrimaryCheckoutAction() async {',
 "    if (_paymentMethod == 'Pix') {",
 normal("    if (_paymentMethod == 'InfinitePay') {\n      return Icons.credit_card_rounded;\n    }\n")+
 nl+"    if (_paymentMethod == 'Pix') {",'icone');
a=one(a,'class _PaymentMethodSheet extends StatelessWidget {',
 'class _PaymentMethodSheet extends StatelessWidget {'+nl+'  final bool infinitePayEnabled;','sheet atributo');
a=one(a,'const _PaymentMethodSheet({required this.selectedMethod});',
 'const _PaymentMethodSheet({required this.selectedMethod, required this.infinitePayEnabled});','sheet construtor');
const opt=between(canonical,'                  if (infinitePayEnabled) ...[','                  _buildOption('+ '\n'+'                    context: context,'+ '\n'+'                    icon: Icons.pix_rounded,','menu InfinitePay');
const sheetStart=a.indexOf('class _PaymentMethodSheet extends StatelessWidget {');
if(sheetStart<0)throw Error('Classe de pagamento ausente.');
const prefix=a.slice(0,sheetStart);
const rest=a.slice(sheetStart);
const pix=normal("                  _buildOption(\n                    context: context,\n                    icon: Icons.pix_rounded,");
a=prefix+one(rest,pix,normal(opt)+pix,'opcao InfinitePay');
if(b.includes('static bool _requiresOnlinePayment(String paymentMethod)')){
 const m=b.match(/static bool _requiresOnlinePayment\(String paymentMethod\)\s*\{[^}]*\}/);
 if(!m)throw Error('Metodo de pagamento online nao reconhecido');
 if(!m[0].includes('InfinitePay')){
   const correct=between(canonicalService,'  static bool _requiresOnlinePayment(String paymentMethod) {','  static Future<String> _resolveRestaurantId','metodo online');
   b=one(b,m[0],normal(correct).trimEnd(),'marcar online');
 }
}else{
 const method=between(canonicalService,'  static bool _requiresOnlinePayment(String paymentMethod) {','  static Future<String> _resolveRestaurantId','metodo online');
 b=one(b,'  static Future<String> _resolveRestaurantId',normal(method)+'  static Future<String> _resolveRestaurantId','metodo online');
}
if(b.includes('final paymentWithPix = _isPix(paymentMethod);')){
 b=one(b,'final paymentWithPix = _isPix(paymentMethod);','final paymentPendingOnline = _requiresOnlinePayment(paymentMethod);','pendente');
 b=one(b,'final initialStatus = paymentWithPix','final initialStatus = paymentPendingOnline','status');
 b=one(b,"'paymentStatus': paymentWithPix","'paymentStatus': paymentPendingOnline",'financeiro');
}else if(!b.includes('final paymentPendingOnline = _requiresOnlinePayment(paymentMethod);')){
 throw Error('Criacao de pedido diferente do esperado.');
}
if(process.argv.includes('--dry-run')){
 console.log('Previa OK: todos os pontos de integracao foram encontrados; nenhum arquivo alterado.');
 process.exit(0);
}
const stamp=new Date().toISOString().replace(/[^0-9]/g,'').slice(0,14);
const copies=[[checkout,original,a],[service,originalService,b]].map(([file,old,next])=>({file,old,next,backup:file+'.backup-infinitepay-'+stamp}));
for(const x of copies)fs.copyFileSync(x.file,x.backup);
try{
 for(const x of copies)fs.writeFileSync(x.file,x.next,'utf8');
 for(const [cmd,args] of [['dart',['format',checkout,service]],['flutter',['analyze']],['flutter',['build','web']]]){
   const r=cp.spawnSync(cmd,args,{stdio:'inherit',shell:process.platform==='win32'});
   if(r.error||r.status!==0)throw Error(cmd+' '+args.join(' ')+' falhou ('+(r.error?.message||r.status)+')');
 }
 console.log('INFINITEPAY: CODIGO LOCAL ATUALIZADO, ANALISE E BUILD OK. NENHUM DEPLOY.');
 console.log('Checkout fica oculto sem INFINITEPAY_WORKER_URL e Worker segue com cobrancas OFF.');
 for(const x of copies)console.log('Backup: '+x.backup);
}catch(e){
 for(const x of copies)fs.copyFileSync(x.backup,x.file);
 console.error('Arquivos originais restaurados.');
 throw e;
}
