// Applies reviewed client files only; no backup, commit, build or deployment.
import {execFileSync,spawnSync} from 'node:child_process';
import {createHash} from 'node:crypto';
import {existsSync,readFileSync,writeFileSync,unlinkSync,mkdirSync,realpathSync,mkdtempSync,rmSync} from 'node:fs';
import {resolve,dirname,join} from 'node:path';
import {tmpdir} from 'node:os';
const git=(...args)=>execFileSync('git',args,{encoding:'utf8'});
const root=git('rev-parse','--show-toplevel').trim();process.chdir(root);
const source=git('rev-parse','--verify','FETCH_HEAD^{commit}').trim();
const normalize=s=>s.replace(/^\uFEFF/,'').replaceAll('\r\n','\n');
const hash=s=>createHash('sha256').update(normalize(s)).digest('hex');
const files=[
  ["lib/widgets/home/home_header_invitation.dart", []],
  ["lib/services/cart_suggestion_action.dart", []],
  ["lib/widgets/restaurant/restaurant_header.dart", ["0dbb07c43709d287d4ebc1d4c1664bc0d69a93a30630be78f1c6e601c2d62690"]],
  ["lib/screens/home/promo_banner.dart", ["e64ebf0e979cd37973fa1646fa441da8bc136d87295818ea5c6df58dc7d9584b"]],
  ["lib/screens/home/home_screen.dart", ["9ee01089ff4616bf601c4c5bcfaef8c81b919968f2d7da2aaabc1f2044c6d8d9", "d06d52657b5c9830365fffa993b0e7cf2581295209b6a181718f325449077edf", "0eddd64ad02edbb5c11e18f1822de0c7987b1554a5ed724aebf813703aa0d92c"]],
  ["lib/services/product_image_url.dart", ["8da2ecba9d811511d725ae16974b7afc8c189a1de761872610eec27ca632a0bc"]],
  ["lib/widgets/restaurant/continuous_banner_pager.dart", ["b074b79ee964b1dfd765f6b29fa3e6382e21bb22c75e6ee2f548ffbf805acce2", ]],
  ["lib/widgets/restaurant/restaurant_summary.dart", []],
  ["lib/widgets/cart/cart_suggestion_card.dart", ["b248ffd655b2800322d941e55ff1521aacfcfdd7257d7cd19f98ec4faf7a1f77", "ec31bcd709fdf841722161c0af40016b31b7a794a45272e4d10ca3c3491025a7"]],
  ["lib/widgets/checkout/checkout_footer_layout.dart", ["bfc728d29fac8667846f7928fc5cb9b6e5115ba25634c41219d44492efe7b6e8"]],
  ["lib/services/checkout_google_sign_in.dart", ["4d4128eaf5b6fe13de5deb46e71f134dc188dda1b63801748878d5b1e59cb33d", ]],
  ["lib/screens/auth/checkout_identity_screen.dart", ["9f6d884753f6c7e186b5e9c4345225fa9345d43013fb088ecd50dea977202ca2", "92ce05d0ef354684a32ce2741c1da022d21c8c80246352d1016f8a25d4f62ce0"]],
  ["lib/screens/restaurant/restaurant_details_screen.dart", ["dd3379777f427475f86a600a26885b37d96e3c8ae33cf3b053c165a7ac1089a3", "25457f7ee314e27dfafc25aa14a69a0ca48ef99173e45c6035e51c0b799fc1d5", "aaa527c8c0688e3b4cb749e6dc3b9b42115bcace60856ebfc16691b1022e21fb", "693c78402e6ff491e8d92d38b2a968af6c34d866fc6ab2ae9985fd8df9d48cc5", "7b8b39c747c2c8117323dfc0bf1662ff2484fe51e481e368cc15c3691b737a5b", "83f849e4441407003d30733a832c377b65345194f4fa5278cb7acbfe84335400"]],
  ["lib/services/customer_profile_validation.dart", []],
  ["lib/screens/profile/profile_screen.dart", ["0eb0ee1eb307609bdebfc9b5b9d3667647fb9e8cffedc0a98ac720b38b024366", "33564e7ae40df712f64289601c08f179dd41015a47da2b2231455ce4d8ffdaa2", "db09ba446e7ab6c06bfb1e8ff8f05ee0b03e0778ef87172a8488d5e9aa8d975f"]],
  [
    "firestore.rules",
    [
      "80ca8babb65c5f5bb6675b5459fb346d0263eab2b32ff2eb7e4ed2f3542bdc7c",
      "6d584be99722ad980af04751ab83fe5f8f20c832c71f0cd5e044025e14ce7562"
    ]
  ],
  [
    "lib/screens/checkout/checkout_screen.dart",
    [
      "062e44ef3e60d4d215aac5a4335877e5797aefc50680c94e9d9e584c0d4dfb98",
      "626959c62297a38b61b04d6bb74e14b38406ea1fee813330fd77f8173a79bcfd",
      "fd45eebab4e9708458767f201587ebf4417e961f6578715c3525b4b2f149cdf6",
      "2d9dbfbeff395a4be295f9a2477bac27f59564e340714354c5ccef37dc8070dd",
      "acef72a8d29c33e891fcb33310f3c97221f47f70a0a892bd63c1f5d235a162d1",
      "71f08cc9a03f9b5f1c0e0767192987dab41832fec042f74f0f72ab10c433e3ca",
      "5136efc48bed1f85f3c318d89a5ce5b468177564ab9c1f33098d2540425c7a78"
    ]
  ],
  [
    "lib/screens/checkout/mercadopago_test_screen.dart",
    [
      "c5a38ecab928b0ae38511b2908bc7444b515a5c06d2abb9d95d630cc3130e442",
      "56da5a9740b0ce94e6922e6b452d4e7ef925700f570d7605f7d6b42b8b3c07b4",
      "9f5d86ea70fc99e3edcdcd9843b7ac94a7814ac1382b648fdec659bdd4e5311f"
    ]
  ],
  [
    "lib/screens/orders/order_tracking_screen.dart",
    [
      "d57008c19c5396b61db1367bf65afdc91f140b9504f6443a1729090cf42c4c6b",
      "44502876a5be63539028bfcbada229184055faddf1ecd5bc004d1f3ed8b13656"
    ]
  ],
  [
    "lib/services/firebase_order_service.dart",
    [
      "38cb5316162df6297de8a4d97c833b331741850fc908f0e5e5c12db9ad4ca24d",
      "fbc06fd60de54dc263c0a1a2e51be85810a03424198f733dba93a16b86bcbfca"
    ]
  ],
  [
    "lib/services/pending_infinitepay_order_store.dart",
    [
      "7c2c896ebb15c1c422952ecc60b89693663c42e6decabcd1a7ce37c49631a593",
      "6e27ff3550c4967c18f02e1ef216a09888103168716a5e742a65b0d7d3e0e517"
    ]
  ],
  [
    "lib/services/mercadopago_checkout_service.dart",
    [
      "c8f7bd75560efd475b33de7f0c6ab146971f5494ebb53bd82bb80d840af3e98e",
      "610d103cf312bf235693de38e0128aa7e61f13a1a168e190c613a553bd01c10c"
    ]
  ],
  [
    "lib/services/infinitepay_checkout_service.dart",
    [
      "e4989fa3af3d7f500aec946a5d464643873cc620b2e4d3c8814fec79bd628f7e"
    ]
  ],
  [
    "lib/widgets/checkout/payment_method_sheet.dart",
    [
      "870ffc207e84b4482ee9e6b8e45a45b1d91e2cb9db6a8329caee3ef2b85ed4bf",
      "6b34947861a712693b1397b7287065d010d73532fc4c1a787771aa2c2009c3c7",
      "f56a4f5a13664d4d8afab4e94394617636b0437bb2b4a21b4bde29e9e0d3d8f9",
      "bc9f8d145170967205eac5dbd41a687a409b6168c99ee95921b25ce8d21fbf4d",
      "0ec01a694d2e660844f7f285b6e0c977b2fcf583ab6c80e4de4548b9c973b9e6"
    ]
  ],
  [
    "lib/widgets/checkout/mercadopago_form.dart",
    [
      "474724c6a91b92ac4f1acd922ba55663338829432c0a149bc65ad5955a0b237b"
    ]
  ],
  [
    "lib/widgets/checkout/mercadopago_form_stub.dart",
    [
      "bf9ac1062484c4a72bcdd1de285895d382169d19048e3111397b11e72f783e3d",
      "1e79438eed6b151c479055354fff2298847a2752346626efd7d2e04079901539"
    ]
  ],
  [
    "lib/widgets/checkout/mercadopago_form_web.dart",
    [
      "28707b11fdb5cb53fff07d3ea2dd05d1db1c9fe7c4cb352abc35ad01fe8bb553",
      "325174146d26d21d25889c6289644f7d0a434bbfb58d72510241386212e382ad",
      "065acf1fdb965194dc99b7f127355e10658c6a5d0952211ea4659a53e7ea436c"
    ]
  ],
  [
    "scripts/infinitepay-build-config.mjs",
    [
      "b2bd768ba849ec1b5f9e2ce399e827cfb37bf35195baa75628c858768fe6fa3f",
      "1bffebf515f6f56be4116efe0d1b6cf94de3c998cf01fbc225e94ad541b14bb1"
    ]
  ],
  [
    "pubspec.yaml",
    [
      "a4175898cad2fb934ea6b1338473d3d2d9b5ed92d39cea88afa779e20602af10",
      "eb864f345eb28c42b56bc3304fd2c1ee2cbdfce690cc790f272f29d72d2bb781"
    ]
  ],
  [
    "pubspec.lock",
    [
      "349aeae4e40f86a3fd23f0c822991847e9f30dcef52ca915fc825530b3060549",
      "93f35a733a107414d797ae1762f41ae078785bfda90db280fb1c4c1d45fbfeab"
    ]
  ],
  [
    "web/mercadopago-checkout.html",
    [
      "b91fc16b87e8ded2ef270ae2a6525951192e0a28847acf9140a8cbdaa5e08328",
      "9cf425a566000372c3e15ab2c703b103481d60db0d385c3ed16480774dec9f7d",
      "177742803e0e24f3b4270c86a3ba3d11362ef72f5831553f0ba173d3ccb8766e"
    ]
  ],
  [
    "web/mercadopago-checkout.js",
    [
      "3fa4c8f80e3281e767c104d786461c3cd968119a433bf0af0f0c065e7f2aa880",
      "455f9a8d2afcb9a7c996e9b5fc0bd2d8031910eafd3a80930663c4c9dc523760",
      "d347a8da336b58ed329f96270fa04a47f53b93ec03aed26d8183539afc75d96a",
      "a8666e94d1738a96812a8d6e3a012730f0dd0535590798a31a72baa5bdacf1f6",
      "048634f5c557c82bcd9e865b9842d418ebd226bafcc882c76214d019762b5f2d",
      "eff22643cca48a686abed312bc196cf907fc5d1f97d8f575c106c928c5ec6424"
    ]
  ]
];
const identityAnchor="    Navigator.pop(bottomSheetContext);\n\n    final result = await Navigator.push<CheckoutResult>(";
const identityGate="    Navigator.pop(bottomSheetContext);\n\n    final user = FirebaseAuth.instance.currentUser;\n    if (user == null || user.isAnonymous) {\n      final identified = await Navigator.push<bool>(\n        context,\n        MaterialPageRoute(builder: (_) => const CheckoutIdentityScreen()),\n      );\n      if (!mounted || identified != true) return;\n    }\n\n    final result = await Navigator.push<CheckoutResult>(";
const identityImport="import '../auth/checkout_identity_screen.dart';";
const legacySuggestion="  Widget _buildManeSmartCartCard({\n    required Produto suggestion,\n    required VoidCallback onDismiss,\n    required VoidCallback onAdd,\n  }) {\n    return Container(\n      padding: const EdgeInsets.all(15),\n      decoration: BoxDecoration(\n        color: const Color(0xFFFFFAE6),\n        borderRadius: BorderRadius.circular(17),\n        border: Border.all(color: const Color(0xFFFFE7A1)),\n      ),\n      child: Column(\n        crossAxisAlignment: CrossAxisAlignment.start,\n        children: [\n          Row(\n            children: [\n              const Icon(\n                Icons.auto_awesome_rounded,\n                color: Color(0xFF9C7100),\n                size: 20,\n              ),\n              const SizedBox(width: 8),\n              const Expanded(\n                child: Text(\n                  'Man\u00e9 Inteligente',\n                  style: TextStyle(\n                    color: textColor,\n                    fontWeight: FontWeight.w900,\n                  ),\n                ),\n              ),\n              IconButton(\n                tooltip: 'Dispensar sugest\u00e3o',\n                onPressed: onDismiss,\n                icon: const Icon(Icons.close_rounded, size: 20),\n              ),\n            ],\n          ),\n          const SizedBox(height: 8),\n          Row(\n            children: [\n              if (suggestion.imagem.trim().isNotEmpty) ...[\n                ClipRRect(\n                  borderRadius: BorderRadius.circular(10),\n                  child: Image.network(\n                    suggestion.imagem,\n                    width: 68,\n                    height: 68,\n                    fit: BoxFit.cover,\n                    errorBuilder: (_, __, ___) => const SizedBox(\n                      width: 68,\n                      height: 68,\n                      child: Icon(Icons.fastfood_outlined),\n                    ),\n                  ),\n                ),\n                const SizedBox(width: 12),\n              ],\n              Expanded(\n                child: Column(\n                  crossAxisAlignment: CrossAxisAlignment.start,\n                  children: [\n                    Text(\n                      suggestion.nome,\n                      style: const TextStyle(\n                        color: textColor,\n                        fontWeight: FontWeight.w800,\n                      ),\n                    ),\n                    const SizedBox(height: 3),\n                    Text(\n                      _formatPrice(suggestion.preco),\n                      style: const TextStyle(\n                        color: primaryColor,\n                        fontWeight: FontWeight.w800,\n                      ),\n                    ),\n                  ],\n                ),\n              ),\n              const SizedBox(width: 8),\n              TextButton.icon(\n                onPressed: onAdd,\n                icon: const Icon(Icons.add_rounded, size: 18),\n                label: const Text('Adicionar'),\n              ),\n            ],\n          ),\n          const SizedBox(height: 5),\n          const Text(\n            'Opcional: o produto s\u00f3 entra no carrinho se voc\u00ea confirmar.',\n            style: TextStyle(color: mutedColor, fontSize: 11),\n          ),\n        ],\n      ),\n    );\n  }\n\n";
const currentSuggestion="  Widget _buildManeSmartCartCard({\n    required Produto suggestion,\n    required VoidCallback onDismiss,\n    required VoidCallback onAdd,\n  }) => CartSuggestionCard(\n    product: suggestion,\n    onDismiss: onDismiss,\n    onAdd: onAdd,\n  );\n\n";
const suggestionImport="import '../../widgets/cart/cart_suggestion_card.dart';";
const restaurantSummaryImport="import '../../widgets/restaurant/restaurant_summary.dart';";
const restaurantSections=[{"start": "  Widget _buildRestaurantSummary({", "end": "  Widget _restaurantInformationLine(", "accepted": ["e07941a110a8869cac09dfe3e496aae410b71a4e92566b98c714ae7c53b5dfe0", "470035c5db5331ae2102a4083c5031977ab2255d258fe362cb0405519057cd0e"]}, {"start": "  Widget _buildRestaurantCarousel({", "end": "  Widget _buildSearchField()", "accepted": ["676d5f8924c02a3e6be0ed1aa7224df6cb45eee0baa370f45e03b4485de588e2", "550bd0497f42dcbadcba8401284c31650d54cc17b3af07830bef1d69613cb7c2", "52d4f3c69bf2ab1e9ecfa72f4ff55eaa4f9250dd19f9fca69415aa64fd58ec05"]}, {"start": "  List<Produto> _availableProducts(", "end": "  String _productsErrorMessage(", "accepted": ["f2e861cf795a19316fdd5fccbbcb51e1bf82bf8624fc842611667b083e7ddc4a"]}, {"start": "  Widget _buildProductImage({", "end": "  Widget _buildAddButton(", "accepted": ["2f10fedea7ebc2e1227b00ec5077ef7bffbb67b86c6aaf1a1acf24274ad0a3a3"]}, {"start": "class _RestaurantCarouselPhoto extends StatelessWidget {", "end": "class _RestaurantCarouselPlaceholder extends StatelessWidget {", "accepted": ["fa3f1e61774e3983568d82545a96b413892fe7ea8a25b877dfc0ca660c66e8f3"]}, {"start": "  // Recomendação local e determinística, sem enviar dados pessoais a IA.\n", "end": "  Widget _buildManeSmartCartCard({", "accepted": ["21ea6555354e57f9786bf5c52142e13d627c91a0079a89837bf95603f37863bd"]}];
function reviewedSection(text,start,end){
 if(text.split(start).length!==2||text.split(end).length!==2)throw Error('Secao do restaurante precisa ser revisada. Nada foi aplicado.');
 const a=text.indexOf(start),b=text.indexOf(end,a);
 if(b<0)throw Error('Fim da secao do restaurante nao encontrado. Nada foi aplicado.');
 return text.slice(a,b);
}
const oldCarouselFields="  final PageController _restaurantCarouselController = PageController(\n    viewportFraction: 1.0,\n  );\n  int _restaurantCarouselPage = 0;\n  Timer? _restaurantCarouselTimer;\n  int _restaurantCarouselActiveImages = 0;\n\n";
const newCarouselFields="  final GlobalKey<ContinuousBannerPagerState> _restaurantCarouselKey = GlobalKey<ContinuousBannerPagerState>();\n  int _restaurantCarouselPage = 0;\n\n";
const oldCarouselMethods="  void _configureRestaurantCarouselAutoPlay(int activeImages) {\n    if (_restaurantCarouselActiveImages == activeImages &&\n        (_restaurantCarouselTimer?.isActive ?? false)) {\n      return;\n    }\n\n    _restaurantCarouselTimer?.cancel();\n    _restaurantCarouselActiveImages = activeImages;\n\n    if (activeImages < 2) {\n      return;\n    }\n\n    _restaurantCarouselTimer = Timer.periodic(\n      const Duration(milliseconds: 2500),\n      (_) {\n        if (!mounted || !_restaurantCarouselController.hasClients) {\n          return;\n        }\n\n        final nextPage = (_restaurantCarouselPage + 1) % activeImages;\n\n        _restaurantCarouselController.animateToPage(\n          nextPage,\n          duration: const Duration(milliseconds: 520),\n          curve: Curves.easeInOutCubic,\n        );\n      },\n    );\n  }\n\n  void _restartRestaurantCarouselAutoPlay(int activeImages) {\n    _restaurantCarouselTimer?.cancel();\n    _restaurantCarouselActiveImages = 0;\n    _configureRestaurantCarouselAutoPlay(activeImages);\n  }\n\n";
const oldCarouselDispose="    _restaurantCarouselTimer?.cancel();\n    _restaurantCarouselController.dispose();\n";
const continuousBannerImport="import '../../widgets/restaurant/continuous_banner_pager.dart';";
// These files gained performance changes together. Merge only that reviewed
// change against its original base, keeping unrelated local layout and behavior.
const performanceBase='c5cffb2c56e3e03ce5767deb7a3916f0af146e4e';
const performancePaths=new Set([
 'lib/screens/home/promo_banner.dart',
 'lib/screens/home/home_screen.dart',
 'lib/widgets/restaurant/restaurant_header.dart',
 'lib/services/product_image_url.dart',
 'lib/widgets/restaurant/continuous_banner_pager.dart',
]);
function deduplicatePerformanceStreams(path,text){
 const fields={
  'lib/screens/home/home_screen.dart':['_restaurantsStream','restaurantes'],
  'lib/screens/home/promo_banner.dart':['_bannersStream','admin_banners'],
 };
 const field=fields[path];
 if(!field)return text;
 const [name,collection]=field;
 // Only identical, known queries can be removed. A customized initializer
 // requires review rather than guessing which query the restaurant intended.
 const declaration=new RegExp(String.raw`^[ \t]*(?:late\s+)?final\s+Stream\s*<\s*QuerySnapshot\s*<\s*Map\s*<\s*String\s*,\s*dynamic\s*>\s*>\s*>\s+${name}\s*=\s*FirebaseFirestore\s*\.\s*instance\s*\.\s*collection\s*\(\s*['"]${collection}['"]\s*\)\s*\.\s*snapshots\s*\(\s*\)\s*;[ \t]*(?:\n(?:[ \t]*\n)*|$)`,'gm');
 const declarations=[...text.matchAll(declaration)];
 const assignments=text.match(new RegExp(String.raw`\b${name}\s*(?:=|;)`,'g'))??[];
 if(assignments.length>1&&assignments.length!==declarations.length)throw Error('Declaracoes diferentes de '+name+' em '+path+'. Envie esse arquivo para revisar; nada foi aplicado.');
 if(declarations.length<2)return text;
 let seen=false;
 return text.replace(declaration,match=>{
  if(seen)return '';
  seen=true;
  return match.trimEnd()+'\n';
 });
}
function mergePerformanceFile(path,previous,target){
 const base=normalize(git('show',performanceBase+':'+path));
 const directory=mkdtempSync(join(tmpdir(),'mane-client-merge-'));
 try{
  const ours=join(directory,'local.dart'),ancestor=join(directory,'base.dart'),theirs=join(directory,'updated.dart');
  writeFileSync(ours,deduplicatePerformanceStreams(path,normalize(previous.toString('utf8'))));
  writeFileSync(ancestor,base);
  writeFileSync(theirs,normalize(target));
  const result=spawnSync('git',['merge-file','-p','--',ours,ancestor,theirs],{encoding:'utf8',maxBuffer:8*1024*1024});
  if(result.error||result.status!==0)throw Error('Alteracoes locais em conflito: '+path+'. Envie esse arquivo para revisar; nada foi aplicado.');
  return deduplicatePerformanceStreams(path,result.stdout);
 }finally{rmSync(directory,{recursive:true,force:true});}
}
const oldSuggestionAddAction="                              onAdd: () async {\n                                final selectedItem =\n                                    await Navigator.push<ItemCarrinho>(\n                                      bottomSheetContext,\n                                      MaterialPageRoute(\n                                        builder: (_) => ProductDetailsScreen(\n                                          produto: suggestion,\n                                          itemInicial:\n                                              _cartItems[suggestion.id],\n                                          optionGroups:\n                                              _optionGroupsByProductId[suggestion\n                                                  .id] ??\n                                              const <ProductOptionGroup>[],\n                                        ),\n                                      ),\n                                    );\n                                if (!mounted || selectedItem == null) return;\n                                setState(() {\n                                  _cartItems[suggestion.id] = selectedItem;\n                                  _maneSmartOfferShown = true;\n                                });\n                                updateCartSheet(() => offerDismissed = true);\n                              },";
const quickSuggestionAddAction="                              onAdd: () {\n                                if (offerDismissed || _maneSmartOfferShown) {\n                                  return;\n                                }\n                                var added = false;\n                                setState(() {\n                                  added = addSuggestedProductToCart(\n                                    cart: _cartItems,\n                                    product: suggestion,\n                                    requiresOptions: _suggestionNeedsOptions(\n                                      suggestion.id,\n                                    ),\n                                  );\n                                  if (added) _maneSmartOfferShown = true;\n                                });\n                                if (!added) return;\n                                HapticFeedback.selectionClick();\n                                updateCartSheet(() => offerDismissed = true);\n                              },";
const quickSuggestionImport="import '../../services/cart_suggestion_action.dart';";
const plans=[];
for(const [path,accepted] of files){
 const file=resolve(root,path);let target=git('show',source+':'+path);
 if(existsSync(file)&&(process.platform==='win32'?realpathSync(file).toLowerCase()!==file.toLowerCase():realpathSync(file)!==file))throw Error('Link simbolico recusado: '+path);
 const previous=existsSync(file)?readFileSync(file):null;
 if(previous&&hash(previous.toString('utf8'))===hash(target))continue;
 if(previous&&!accepted.includes(hash(previous.toString('utf8')))){
  if(performancePaths.has(path)){
   target=mergePerformanceFile(path,previous,target);
   if(hash(previous.toString('utf8'))===hash(target))continue;
  }else if(path==='lib/screens/restaurant/restaurant_details_screen.dart'&&target.includes(identityGate)){
   let local=normalize(previous.toString('utf8'));
   const checkoutImport="import '../checkout/checkout_screen.dart';";
   if(!local.includes(identityGate)||!local.includes(identityImport)){
    if(local.includes('CheckoutIdentityScreen')||local.split(identityAnchor).length!==2||local.split(checkoutImport).length!==2)throw Error('Trecho do carrinho precisa ser revisado. Nada foi aplicado.');
    local=local.replace(checkoutImport,checkoutImport+'\n'+identityImport).replace(identityAnchor,identityGate);
   }
   if(target.includes(currentSuggestion)&&!local.includes(currentSuggestion)){
    if(local.split(legacySuggestion).length!==2)throw Error('Sugestao local precisa ser revisada. Nada foi aplicado.');
    local=local.replace(legacySuggestion,currentSuggestion);
   }
   if(target.includes(suggestionImport)&&!local.includes(suggestionImport)){
    const headerImport="import '../../widgets/restaurant/restaurant_header.dart';";
    if(local.split(headerImport).length!==2)throw Error('Importacao do carrinho precisa ser revisada. Nada foi aplicado.');
    local=local.replace(headerImport,headerImport+'\n'+suggestionImport);
   }
   if(target.includes(continuousBannerImport)){
    if(local.includes('  final PageController _restaurantCarouselController')){
     if(local.split(oldCarouselFields).length!==2||local.split(oldCarouselDispose).length!==2||local.split(oldCarouselMethods).length!==2)throw Error('Controle local dos banners precisa ser revisado. Nada foi aplicado.');
     local=local.replace(oldCarouselFields,()=>newCarouselFields).replace(oldCarouselDispose,'').replace(oldCarouselMethods,'');
    }
    if(!local.includes(continuousBannerImport)){
     const headerImport="import '../../widgets/restaurant/restaurant_header.dart';";
     if(local.split(headerImport).length!==2)throw Error('Importacao dos banners precisa ser revisada. Nada foi aplicado.');
     local=local.replace(headerImport,headerImport+'\n'+continuousBannerImport);
    }
   }
   // Apply state changes separately from reviewed rendering sections so local
   // checkout/custom behavior survives. Reject unfamiliar state before writing.
   if(target.includes('ValueNotifier<int> _restaurantCarouselPage')){
    const oldPage='  int _restaurantCarouselPage = 0;';
    const newPage='  final ValueNotifier<int> _restaurantCarouselPage = ValueNotifier<int>(0);';
    if(!local.includes(newPage)){
     if(local.split(oldPage).length!==2)throw Error('Estado dos banners precisa ser revisado. Nada foi aplicado.');
     local=local.replace(oldPage,()=>newPage);
    }
    const disposal='    _restaurantCarouselPage.dispose();';
    const disposeAnchor='    _searchController.dispose();';
    if(!local.includes(disposal)){
     if(local.split(disposeAnchor).length!==2)throw Error('Dispose dos banners precisa ser revisado. Nada foi aplicado.');
     local=local.replace(disposeAnchor,disposal+'\n'+disposeAnchor);
    }
    const cache='  QuerySnapshot<Map<String, dynamic>>? _catalogSnapshot;';
    const cacheAnchor='  List<Produto> _maneSmartCatalog = const <Produto>[];';
    if(!local.includes(cache)){
     if(local.split(cacheAnchor).length!==2)throw Error('Cache do catalogo precisa ser revisado. Nada foi aplicado.');
     local=local.replace(cacheAnchor,cacheAnchor+'\n'+cache);
    }
   }
   if(target.includes(quickSuggestionImport)){
    if(!local.includes(quickSuggestionAddAction)){
     if(local.split(oldSuggestionAddAction).length!==2)throw Error('Acao local da sugestao precisa ser revisada. Nada foi aplicado.');
     local=local.replace(oldSuggestionAddAction,()=>quickSuggestionAddAction);
    }
    if(!local.includes(quickSuggestionImport)){
     const importAnchor="import '../../services/product_image_url.dart';";
     if(local.split(importAnchor).length!==2)throw Error('Importacao da sugestao precisa ser revisada. Nada foi aplicado.');
     local=local.replace(importAnchor,importAnchor+'\n'+quickSuggestionImport);
    }
   }
   if(target.includes(restaurantSummaryImport)){
    for(const section of restaurantSections){
     const current=reviewedSection(local,section.start,section.end);
     const updated=reviewedSection(target,section.start,section.end);
     if(current===updated)continue;
     if(!section.accepted.includes(hash(current)))throw Error('Resumo local do restaurante precisa ser preservado/revisado. Nada foi aplicado.');
     local=local.replace(current,()=>updated);
    }
    if(!local.includes(restaurantSummaryImport)){
     const headerImport="import '../../widgets/restaurant/restaurant_header.dart';";
     if(local.split(headerImport).length!==2)throw Error('Importacao do resumo precisa ser revisada. Nada foi aplicado.');
     local=local.replace(headerImport,headerImport+'\n'+restaurantSummaryImport);
    }
   }
   if(local===normalize(previous.toString('utf8')))continue;
   target=local;
  }else throw Error('Arquivo local precisa ser preservado: '+path+'. Nada foi aplicado.');
 }
 if(!previous&&accepted.length&&!['lib/widgets/restaurant/continuous_banner_pager.dart','lib/widgets/cart/cart_suggestion_card.dart'].includes(path)&&!path.startsWith('web/mercadopago')&&!path.includes('mercadopago'))throw Error('Arquivo ausente: '+path+'. Nada foi aplicado.');
 const crlf=previous?.includes(Buffer.from('\r\n'));
 plans.push({file,previous,data:Buffer.from(crlf?normalize(target).replaceAll('\n','\r\n'):normalize(target))});
}
try{for(const p of plans){mkdirSync(dirname(p.file),{recursive:true});writeFileSync(p.file,p.data);}}
catch(error){for(const p of plans){if(p.previous)writeFileSync(p.file,p.previous);else if(existsSync(p.file))unlinkSync(p.file);}throw error;}
process.stdout.write('Atualizacao do cliente preparada: '+plans.length+' arquivo(s). Nenhuma cobranca, build ou publicacao realizada.\n');
