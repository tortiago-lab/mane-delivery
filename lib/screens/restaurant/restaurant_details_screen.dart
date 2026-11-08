import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../models/product.dart';
import '../../services/neighborhood_delivery_fees.dart';
import '../../services/delivery_fee_resolver.dart';
import '../../services/menu_visit_service.dart';
import '../../services/product_image_url.dart';
import '../../widgets/restaurant/restaurant_header.dart';
import '../checkout/checkout_screen.dart';
import '../product/product_details_screen.dart';

// Dados recebidos ao abrir o restaurante pela rota compartilhável.
class RestaurantDetailsRouteData {
  final String restaurantName;
  final String imageUrl;
  final String category;
  final double rating;
  final String deliveryTime;
  final double deliveryFee;

  const RestaurantDetailsRouteData({
    required this.restaurantName,
    required this.imageUrl,
    required this.category,
    required this.rating,
    required this.deliveryTime,
    required this.deliveryFee,
  });
}

class RestaurantDetailsScreen extends StatefulWidget {
  final String restaurantId;
  final String restaurantName;
  final String imageUrl;
  final String category;
  final double rating;
  final String deliveryTime;
  final double deliveryFee;

  const RestaurantDetailsScreen({
    super.key,
    this.restaurantId = '',
    required this.restaurantName,
    required this.imageUrl,
    required this.category,
    required this.rating,
    required this.deliveryTime,
    required this.deliveryFee,
  });

  @override
  State<RestaurantDetailsScreen> createState() {
    return _RestaurantDetailsScreenState();
  }
}

class _RestaurantDetailsScreenState extends State<RestaurantDetailsScreen> {
  // Identidade visual oficial do Mané Delivery.
  static const Color primaryColor = Color(0xFF1C1C1C);

  static const Color primaryDarkColor = Color(0xFF1C1C1C);

  static const Color accentColor = Color(0xFFFFC400);

  static const Color backgroundColor = Color(0xFFFFFFFF);

  static const Color surfaceColor = Colors.white;

  static const Color surfaceSoftColor = Color(0xFFF7F7F7);

  static const Color textColor = Color(0xFF1B1B1B);

  static const Color mutedColor = Color(0xFF74777C);

  static const Color borderColor = Color(0xFFE8E8E8);

  static const Color iconAccentColor = accentColor;

  // Ordem comercial recomendada para cardápios de conveniência.
  // Categorias não listadas continuam aparecendo normalmente depois destas.
  static const List<String> _preferredCategoryOrder = [
    'ofertas',
    'promocoes',
    'destaques',
    'mais pedidos',
    'mais vendidos',
    'combos',
    'bebidas',
    'refrigerantes',
    'energeticos',
    'aguas',
    'sucos',
    'gelos',
    'petiscos',
    'salgadinhos',
    'doces',
    'chocolates',
    'conveniencia',
    'outros',
  ];

  bool _isFavorite = false;
  String _selectedCategory = 'Todos';
  String _searchQuery = '';

  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();

  final Map<int, ItemCarrinho> _cartItems = {};
  // O Mané Inteligente nunca adiciona produtos automaticamente.
  List<Produto> _maneSmartCatalog = const <Produto>[];
  bool _maneSmartEnabled = true;
  String _maneSmartMode = 'misto';
  bool _maneSmartOfferShown = false;
  final Map<int, List<int>> _maneSmartManualLinks = {};
  final Map<int, List<ProductOptionGroup>> _optionGroupsByProductId = {};
  final GlobalKey _cartButtonKey = GlobalKey();
  final Map<int, GlobalKey> _productCardKeys = {};
  bool _cartPulse = false;

  final PageController _restaurantCarouselController = PageController(
    viewportFraction: 1.0,
  );
  int _restaurantCarouselPage = 0;
  Timer? _restaurantCarouselTimer;
  int _restaurantCarouselActiveImages = 0;

  late final Stream<QuerySnapshot<Map<String, dynamic>>> _productsStream;

  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _settingsStream;

  @override
  void initState() {
    super.initState();
    unawaited(MenuVisitService.record(_restaurantId));

    _productsStream = FirebaseFirestore.instance
        .collection('produtos')
        .where('restaurantId', isEqualTo: _restaurantId)
        .snapshots();

    _settingsStream = FirebaseFirestore.instance
        .collection('restaurantes')
        .doc(_restaurantId)
        .snapshots();

    if (kDebugMode) {
      debugPrint(
        '[Mané Delivery / Cardápio] Abrindo "${widget.restaurantName}" '
        'com restaurantId="$_restaurantId"',
      );
    }
  }

  @override
  void dispose() {
    _restaurantCarouselTimer?.cancel();
    _restaurantCarouselController.dispose();
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  // Prioriza o ID recebido pela navegação. Quando a rota não o entrega,
  // recupera o identificador do endereço /restaurante/ID (inclusive rotas #/).
  // O nome convertido em slug é apenas o último recurso de compatibilidade.
  String get _restaurantId {
    final explicitId = widget.restaurantId.trim();
    if (explicitId.isNotEmpty) return explicitId;

    for (final path in <String>[Uri.base.path, Uri.base.fragment]) {
      if (path.isEmpty) continue;
      final segments = Uri.tryParse(path)?.pathSegments ?? <String>[];
      for (var i = 0; i < segments.length - 1; i++) {
        if (segments[i].toLowerCase() == 'restaurante') {
          final id = Uri.decodeComponent(segments[i + 1]).trim();
          if (id.isNotEmpty) return id;
        }
      }
    }

    return widget.restaurantName
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[áàâãä]'), 'a')
        .replaceAll(RegExp(r'[éèêë]'), 'e')
        .replaceAll(RegExp(r'[íìîï]'), 'i')
        .replaceAll(RegExp(r'[óòôõö]'), 'o')
        .replaceAll(RegExp(r'[úùûü]'), 'u')
        .replaceAll('ç', 'c')
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
  }

  String _settingText(
    Map<String, dynamic>? settings,
    String field,
    String fallback,
  ) {
    final value = settings?[field]?.toString().trim() ?? '';

    return value.isEmpty ? fallback : value;
  }

  double _settingNumber(
    Map<String, dynamic>? settings,
    String field,
    double fallback,
  ) {
    final value = settings?[field];

    return value is num ? value.toDouble() : fallback;
  }

  Map<String, double> _deliveryFeesFromSettings(
    Map<String, dynamic>? settings,
  ) {
    return restaurantDeliveryFees(settings);
  }

  String _neighborhoodLabel(String key) {
    final words = key
        .replaceAll('_', '-')
        .split('-')
        .where((word) => word.trim().isNotEmpty)
        .toList();

    return words
        .map(
          (word) => word.length == 1
              ? word.toUpperCase()
              : '${word[0].toUpperCase()}${word.substring(1)}',
        )
        .join(' ');
  }

  Future<_CartDeliveryFeeInfo> _resolveCartDeliveryFee({
    required Map<String, double> deliveryFees,
    required double fallbackFee,
  }) async {
    if (deliveryFees.isEmpty) {
      return _CartDeliveryFeeInfo(fee: fallbackFee, neighborhood: null);
    }

    const missingAddress = _CartDeliveryFeeInfo(
      fee: null,
      neighborhood: null,
      notice:
          'Complete o endereço no seu perfil. A taxa será calculada '
          'automaticamente pelo bairro cadastrado.',
    );
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return missingAddress;

    try {
      final profile = await FirebaseFirestore.instance
          .collection('customer_profiles')
          .doc(user.uid)
          .get()
          .timeout(const Duration(seconds: 12));
      final address = profile.data()?['address'];
      if (address is! Map) return missingAddress;
      final neighborhood = address['neighborhood']?.toString().trim() ?? '';
      if (neighborhood.isEmpty) return missingAddress;

      final key = DeliveryFeeResolver.findNeighborhoodKey(
        deliveryFees,
        neighborhood,
      );
      if (key != null) {
        return _CartDeliveryFeeInfo(
          fee: deliveryFees[key],
          neighborhood: _neighborhoodLabel(key),
        );
      }
      return _CartDeliveryFeeInfo(
        fee: null,
        neighborhood: neighborhood,
        outsideArea: true,
        notice:
            'Este restaurante não atende o bairro do seu cadastro. '
            'Confira seu endereço no perfil ou escolha outro restaurante.',
      );
    } catch (error) {
      debugPrint('Erro ao calcular taxa no carrinho: $error');
      return const _CartDeliveryFeeInfo(
        fee: null,
        neighborhood: null,
        notice:
            'Não foi possível consultar seu endereço para calcular a entrega. '
            'Tente novamente. A taxa é automática pelo cadastro.',
      );
    }
  }

  int _numericProductId(String value) {
    var hash = 0;

    for (final codeUnit in value.codeUnits) {
      hash = 0x1fffffff & (hash * 31 + codeUnit);
    }

    return hash;
  }

  Produto _productFromDocument(
    QueryDocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data();

    final productId = (data['productId'] ?? document.id).toString();

    final price = data['price'];
    final extrasData = data['extras'];
    final optionGroupsData = data['optionGroups'];

    final extras = <AdicionalProduto>[];
    final optionGroups = <ProductOptionGroup>[];

    if (extrasData is List) {
      for (var index = 0; index < extrasData.length; index++) {
        final item = extrasData[index];

        if (item is! Map) {
          continue;
        }

        final extraData = Map<String, dynamic>.from(item);

        final extraName = (extraData['name'] ?? '').toString().trim();

        final extraPrice = extraData['price'];

        if (extraName.isEmpty || extraPrice is! num || extraPrice < 0) {
          continue;
        }

        final extraId = (extraData['id'] ?? '$productId-$index').toString();

        extras.add(
          AdicionalProduto(
            id: _numericProductId('$productId-$extraId'),
            nome: extraName,
            preco: extraPrice.toDouble(),
          ),
        );
      }
    }

    if (optionGroupsData is List) {
      for (
        var groupIndex = 0;
        groupIndex < optionGroupsData.length;
        groupIndex++
      ) {
        final rawGroup = optionGroupsData[groupIndex];

        if (rawGroup is! Map) {
          continue;
        }

        final groupData = Map<String, dynamic>.from(rawGroup);
        final groupName = (groupData['name'] ?? '').toString().trim();

        if (groupName.isEmpty) {
          continue;
        }

        final groupId = (groupData['id'] ?? 'grupo-$groupIndex').toString();
        final required = groupData['required'] == true;

        final rawMin = groupData['minSelections'];
        final rawMax = groupData['maxSelections'];

        var minSelections = rawMin is num
            ? rawMin.toInt()
            : required
            ? 1
            : 0;
        var maxSelections = rawMax is num ? rawMax.toInt() : 1;

        if (minSelections < 0) minSelections = 0;
        if (required && minSelections < 1) minSelections = 1;
        if (maxSelections < 1) maxSelections = 1;
        if (maxSelections < minSelections) maxSelections = minSelections;

        final options = <AdicionalProduto>[];
        final rawOptions = groupData['options'];

        if (rawOptions is List) {
          for (
            var optionIndex = 0;
            optionIndex < rawOptions.length;
            optionIndex++
          ) {
            final rawOption = rawOptions[optionIndex];

            if (rawOption is! Map) {
              continue;
            }

            final optionData = Map<String, dynamic>.from(rawOption);
            final optionName = (optionData['name'] ?? '').toString().trim();
            final optionPrice = optionData['price'];

            if (optionName.isEmpty || optionPrice is! num || optionPrice < 0) {
              continue;
            }

            final optionId = (optionData['id'] ?? '$groupId-$optionIndex')
                .toString();

            options.add(
              AdicionalProduto(
                id: _numericProductId('$productId-$groupId-$optionId'),
                nome: optionName,
                preco: optionPrice.toDouble(),
              ),
            );
          }
        }

        if (options.isEmpty) {
          continue;
        }

        optionGroups.add(
          ProductOptionGroup(
            id: groupId,
            nome: groupName,
            obrigatorio: required,
            minSelecoes: minSelections,
            maxSelecoes: maxSelections,
            opcoes: options,
          ),
        );
      }
    }

    final numericProductId = _numericProductId(productId);
    _optionGroupsByProductId[numericProductId] = optionGroups;
    final links = data['maneSuggestedProductIds'];
    _maneSmartManualLinks[numericProductId] = links is List
        ? links
              .whereType<String>()
              .map(_numericProductId)
              .where((id) => id != numericProductId)
              .toList()
        : <int>[];

    return Produto(
      id: numericProductId,
      nome: (data['name'] ?? 'Produto').toString(),
      descricao: (data['description'] ?? '').toString(),
      categoria: (data['category'] ?? 'Outros').toString(),
      preco: price is num ? price.toDouble() : 0,
      imagem: (data['imageUrl'] ?? '').toString(),
      adicionaisDisponiveis: extras,
    );
  }

  String _normalizeText(String value) {
    return value
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[áàâãä]'), 'a')
        .replaceAll(RegExp(r'[éèêë]'), 'e')
        .replaceAll(RegExp(r'[íìîï]'), 'i')
        .replaceAll(RegExp(r'[óòôõö]'), 'o')
        .replaceAll(RegExp(r'[úùûü]'), 'u')
        .replaceAll('ç', 'c');
  }

  int _categoryRank(String category) {
    final normalizedCategory = _normalizeText(category);

    for (var index = 0; index < _preferredCategoryOrder.length; index++) {
      final preferredCategory = _preferredCategoryOrder[index];

      if (normalizedCategory == preferredCategory ||
          normalizedCategory.contains(preferredCategory)) {
        return index;
      }
    }

    return _preferredCategoryOrder.length;
  }

  int _compareCategories(String first, String second) {
    final firstRank = _categoryRank(first);
    final secondRank = _categoryRank(second);

    if (firstRank != secondRank) {
      return firstRank.compareTo(secondRank);
    }

    return _normalizeText(first).compareTo(_normalizeText(second));
  }

  // Catálogos antigos nem sempre gravam isAvailable. A ausência do campo
  // não significa que o produto deva ser escondido. Valores explicitamente
  // falsos e status de indisponibilidade continuam sendo respeitados.
  bool _unavailableFlag(Object? value) {
    if (value == null) return false;
    if (value is bool) return !value;
    if (value is num) return value == 0;
    if (value is String) {
      const unavailable = <String>{
        'false',
        '0',
        'nao',
        'não',
        'off',
        'inativo',
        'inativa',
        'indisponivel',
        'indisponível',
        'esgotado',
        'esgotada',
        'hidden',
        'disabled',
        'inactive',
        'unavailable',
      };
      return unavailable.contains(value.trim().toLowerCase());
    }
    return false;
  }

  bool _isProductAvailable(Map<String, dynamic> data) {
    if (data['deleted'] == true || data['isDeleted'] == true) {
      return false;
    }

    for (final field in <String>[
      'isAvailable',
      'available',
      'isActive',
      'active',
      'ativo',
      'disponivel',
      'disponível',
      'visible',
      'isVisible',
    ]) {
      if (data.containsKey(field) && _unavailableFlag(data[field])) {
        return false;
      }
    }

    final status = data['status']?.toString().trim().toLowerCase();
    if (status != null &&
        <String>{
          'inativo',
          'inativa',
          'indisponivel',
          'indisponível',
          'esgotado',
          'esgotada',
          'hidden',
          'disabled',
          'inactive',
          'unavailable',
          'deleted',
          'arquivado',
          'arquivada',
        }.contains(status)) {
      return false;
    }

    return true;
  }

  List<Produto> _availableProducts(
    QuerySnapshot<Map<String, dynamic>> snapshot,
  ) {
    final products = snapshot.docs
        .where((document) => _isProductAvailable(document.data()))
        .map(_productFromDocument)
        .toList();

    // Guarda somente produtos disponíveis do restaurante atual.
    _maneSmartCatalog = products;

    products.sort((first, second) {
      final categoryComparison = _compareCategories(
        first.categoria,
        second.categoria,
      );

      if (categoryComparison != 0) {
        return categoryComparison;
      }

      return _normalizeText(first.nome).compareTo(_normalizeText(second.nome));
    });

    return products;
  }

  String _productsErrorMessage(Object? error) {
    if (error is FirebaseException && error.code == 'permission-denied') {
      return 'O Firebase negou acesso aos produtos. Verifique as regras de leitura da coleção produtos.';
    }
    return 'Não foi possível ler os produtos no Firebase. Verifique a conexão e o console do navegador.';
  }

  List<String> _categories(List<Produto> products) {
    final categories =
        products
            .map((product) => product.categoria.trim())
            .where((category) => category.isNotEmpty)
            .toSet()
            .toList()
          ..sort(_compareCategories);

    return ['Todos', ...categories];
  }

  List<Produto> _filteredProducts(List<Produto> products) {
    final normalizedQuery = _normalizeText(_searchQuery);

    final selectedCategoryExists =
        _selectedCategory == 'Todos' ||
        products.any((product) => product.categoria == _selectedCategory);

    final effectiveCategory = selectedCategoryExists
        ? _selectedCategory
        : 'Todos';

    return products.where((product) {
      final matchesCategory =
          effectiveCategory == 'Todos' ||
          product.categoria == effectiveCategory;

      if (!matchesCategory) {
        return false;
      }

      if (normalizedQuery.isEmpty) {
        return true;
      }

      final searchableText = _normalizeText(
        '${product.nome} ${product.descricao} ${product.categoria}',
      );

      return searchableText.contains(normalizedQuery);
    }).toList();
  }

  List<ItemCarrinho> get _selectedCartItems {
    return _cartItems.values.toList();
  }

  int get _cartItemCount {
    return _cartItems.values.fold(0, (total, item) => total + item.quantidade);
  }

  double get _cartTotal {
    return _cartItems.values.fold(0, (total, item) => total + item.valorTotal);
  }

  int _productQuantity(int productId) {
    return _cartItems[productId]?.quantidade ?? 0;
  }

  String _formatPrice(double value) {
    return 'R\$ ${value.toStringAsFixed(2).replaceAll('.', ',')}';
  }

  void _clearMenuFilters() {
    _searchController.clear();
    _searchFocusNode.unfocus();

    setState(() {
      _searchQuery = '';
      _selectedCategory = 'Todos';
    });
  }

  Rect? _rectFromContext(BuildContext sourceContext) {
    final renderObject = sourceContext.findRenderObject();

    if (renderObject is! RenderBox || !renderObject.hasSize) {
      return null;
    }

    final topLeft = renderObject.localToGlobal(Offset.zero);
    return topLeft & renderObject.size;
  }

  Rect? _rectFromKey(GlobalKey key) {
    final keyContext = key.currentContext;
    return keyContext == null ? null : _rectFromContext(keyContext);
  }

  void _triggerCartPulse() {
    if (!mounted) {
      return;
    }

    setState(() {
      _cartPulse = true;
    });

    Future<void>.delayed(const Duration(milliseconds: 180), () {
      if (!mounted) {
        return;
      }

      setState(() {
        _cartPulse = false;
      });
    });
  }

  void _flyProductToCart(Produto product, Rect? sourceRect) {
    if (!mounted || sourceRect == null) {
      return;
    }

    final overlay = Overlay.of(context, rootOverlay: true);
    final screenSize = MediaQuery.sizeOf(context);
    final targetRect =
        _rectFromKey(_cartButtonKey) ??
        Rect.fromCenter(
          center: Offset(screenSize.width / 2, screenSize.height - 46),
          width: 44,
          height: 44,
        );

    late final OverlayEntry overlayEntry;
    overlayEntry = OverlayEntry(
      builder: (overlayContext) {
        return _FlyingProductOverlay(
          startRect: sourceRect,
          targetRect: targetRect,
          imageUrl: product.imagem,
          onComplete: () {
            overlayEntry.remove();
            _triggerCartPulse();
          },
        );
      },
    );

    overlay.insert(overlayEntry);
  }

  void _animateProductCardToCart(Produto product) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }

      final productKey = _productCardKeys[product.id];
      final sourceRect = productKey == null ? null : _rectFromKey(productKey);
      _flyProductToCart(product, sourceRect);
    });
  }

  void _removeProduct(Produto product) {
    HapticFeedback.selectionClick();

    setState(() {
      final currentItem = _cartItems[product.id];

      if (currentItem == null) {
        return;
      }

      if (currentItem.quantidade <= 1) {
        _cartItems.remove(product.id);
      } else {
        _cartItems[product.id] = currentItem.copyWith(
          quantidade: currentItem.quantidade - 1,
        );
      }
    });
  }

  // Recomendação local e determinística, sem enviar dados pessoais a IA.
  // A seleção só usa produtos disponíveis e não presentes no carrinho.
  int _maneSmartScore(Produto original, Produto candidate) {
    final source = _normalizeText('${original.nome} ${original.categoria}');
    final target = _normalizeText('${candidate.nome} ${candidate.categoria}');

    bool hasAny(String value, List<String> terms) =>
        terms.any((term) => value.contains(term));

    const meals = <String>[
      'hamburg',
      'burger',
      'lanche',
      'sanduiche',
      'pizza',
      'pastel',
      'salgado',
      'cachorro quente',
      'hot dog',
      'marmita',
      'prato feito',
    ];
    const beverages = <String>[
      'refrigerante',
      'suco',
      'agua',
      'bebidas',
      'bebida',
      'energetico',
    ];
    const alcoholic = <String>[
      'cerveja',
      'whisky',
      'vodka',
      'gin',
      'destilado',
      'drink',
    ];
    const sweets = <String>['acai', 'sorvete', 'sobremesa', 'doce', 'bolo'];

    if (hasAny(source, alcoholic)) {
      if (hasAny(target, ['gelo'])) return 100;
      if (hasAny(target, ['amendoim', 'petisco', 'salgadinho'])) return 75;
      if (hasAny(target, ['energetico', 'agua tonica'])) return 60;
    }
    if (hasAny(source, meals)) {
      if (hasAny(target, ['batata', 'fritas'])) return 100;
      if (hasAny(target, ['refrigerante', 'suco'])) return 90;
      if (hasAny(target, ['sobremesa', 'doce'])) return 40;
    }
    if (hasAny(source, beverages)) {
      if (hasAny(target, ['salgadinho', 'petisco', 'amendoim'])) return 85;
      if (hasAny(target, ['gelo'])) return 70;
    }
    if (hasAny(source, sweets)) {
      if (hasAny(target, ['cafe', 'cappuccino'])) return 70;
      if (hasAny(source, ['acai']) &&
          hasAny(target, ['granola', 'leite em po', 'pacoca'])) {
        return 100;
      }
    }
    return 0;
  }

  // Prioriza combinações escolhidas pelo restaurante.
  // Sem combinação válida, utiliza o motor de recomendação automático.
  Produto? _maneSmartSuggestionForCart() {
    if (!_maneSmartEnabled || _maneSmartOfferShown || _cartItems.isEmpty) {
      return null;
    }
    final inCart = _selectedCartItems.map((item) => item.produto).toList();
    final possible = _maneSmartCatalog.where(
      (candidate) =>
          candidate.preco > 0 && !_cartItems.containsKey(candidate.id),
    );

    // No modo Misto ou Personalizado, prefere os pares configurados pela loja.
    if (_maneSmartMode != 'automatico') {
      for (final original in inCart) {
        final configuredIds =
            _maneSmartManualLinks[original.id] ?? const <int>[];
        for (final id in configuredIds) {
          for (final candidate in possible) {
            if (candidate.id == id) return candidate;
          }
        }
      }
    }

    // No modo Personalizado, nao exibe sugestoes automaticas.
    if (_maneSmartMode == 'personalizado') return null;

    Produto? best;
    var bestScore = 0;
    for (final original in inCart) {
      for (final candidate in possible) {
        final score = _maneSmartScore(original, candidate);
        if (score > bestScore) {
          best = candidate;
          bestScore = score;
        }
      }
    }
    return best;
  }

  Widget _buildManeSmartCartCard({
    required Produto suggestion,
    required VoidCallback onDismiss,
    required VoidCallback onAdd,
  }) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFAE6),
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: const Color(0xFFFFE7A1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.auto_awesome_rounded,
                color: Color(0xFF9C7100),
                size: 20,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'O Mané recomenda',
                  style: TextStyle(
                    color: textColor,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Dispensar sugestão',
                onPressed: onDismiss,
                icon: const Icon(Icons.close_rounded, size: 20),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              if (suggestion.imagem.trim().isNotEmpty) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.network(
                    suggestion.imagem,
                    width: 68,
                    height: 68,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const SizedBox(
                      width: 68,
                      height: 68,
                      child: Icon(Icons.fastfood_outlined),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      suggestion.nome,
                      style: const TextStyle(
                        color: textColor,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _formatPrice(suggestion.preco),
                      style: const TextStyle(
                        color: primaryColor,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              TextButton.icon(
                onPressed: onAdd,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Adicionar'),
              ),
            ],
          ),
          const SizedBox(height: 5),
          const Text(
            'Opcional: o produto só entra no carrinho se você confirmar.',
            style: TextStyle(color: mutedColor, fontSize: 11),
          ),
        ],
      ),
    );
  }

  Future<void> _openProductDetails(Produto product) async {
    HapticFeedback.lightImpact();

    final updating = _cartItems.containsKey(product.id);

    final selectedItem = await Navigator.push<ItemCarrinho>(
      context,
      MaterialPageRoute(
        builder: (context) {
          return ProductDetailsScreen(
            produto: product,
            itemInicial: _cartItems[product.id],
            optionGroups:
                _optionGroupsByProductId[product.id] ??
                const <ProductOptionGroup>[],
          );
        },
      ),
    );

    if (!mounted || selectedItem == null) {
      return;
    }

    setState(() {
      _cartItems[product.id] = selectedItem;
    });

    _animateProductCardToCart(product);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          updating
              ? 'Item atualizado no carrinho.'
              : '${product.nome} foi adicionado ao carrinho.',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _toggleFavorite() {
    setState(() {
      _isFavorite = !_isFavorite;
    });

    final message = _isFavorite
        ? '${widget.restaurantName} foi adicionado aos favoritos.'
        : '${widget.restaurantName} foi removido dos favoritos.';

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _shareRestaurant(String restaurantName) async {
    final restaurantUrl = Uri.parse(
      'https://manedeliveryapp.com.br/restaurante/${Uri.encodeComponent(_restaurantId)}',
    );

    await Clipboard.setData(
      ClipboardData(
        text:
            'Conheça o restaurante $restaurantName no Mané Delivery!\n$restaurantUrl',
      ),
    );

    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Link do restaurante copiado.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _goToCheckout(
    BuildContext bottomSheetContext, {
    required double deliveryFee,
    required double minimumOrder,
    required bool isOpen,
  }) async {
    if (!isOpen) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Este restaurante está fechado no momento.'),
          behavior: SnackBarBehavior.floating,
        ),
      );

      return;
    }

    if (_cartTotal < minimumOrder) {
      final missingValue = minimumOrder - _cartTotal;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Adicione mais ${_formatPrice(missingValue)} para atingir o pedido mínimo.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );

      return;
    }

    Navigator.pop(bottomSheetContext);

    final result = await Navigator.push<CheckoutResult>(
      context,
      MaterialPageRoute(
        builder: (context) {
          return CheckoutScreen(
            restaurantId: _restaurantId,
            restaurantName: widget.restaurantName,
            items: _selectedCartItems,
            itemCount: _cartItemCount,
            subtotal: _cartTotal,
            deliveryFee: deliveryFee,
          );
        },
      ),
    );

    if (!mounted || result == null) {
      return;
    }

    setState(() {
      _cartItems.clear();
    });

    if (result == CheckoutResult.submitted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Pedido cancelado e carrinho esvaziado.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _openCart({
    required double deliveryFee,
    required Map<String, double> deliveryFees,
    required double minimumOrder,
    required bool isOpen,
  }) async {
    // Escolhe a sugestão uma única vez nesta compra.
    final suggestion = _maneSmartSuggestionForCart();

    final deliveryInfo = await _resolveCartDeliveryFee(
      deliveryFees: deliveryFees,
      fallbackFee: deliveryFee,
    );

    if (!mounted) return;
    if (suggestion != null) _maneSmartOfferShown = true;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (bottomSheetContext) {
        var offerDismissed = false;
        return StatefulBuilder(
          builder: (bottomSheetContext, updateCartSheet) => Align(
            alignment: Alignment.bottomCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Container(
                height: MediaQuery.sizeOf(context).height * 0.84,
                decoration: const BoxDecoration(
                  color: surfaceColor,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
                ),
                child: SafeArea(
                  top: false,
                  child: Column(
                    children: [
                      const SizedBox(height: 12),
                      Container(
                        width: 46,
                        height: 5,
                        decoration: BoxDecoration(
                          color: mutedColor.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 20, 20, 15),
                        child: Row(
                          children: [
                            Container(
                              width: 46,
                              height: 46,
                              decoration: BoxDecoration(
                                color: accentColor.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(15),
                              ),
                              child: const Icon(
                                Icons.shopping_bag_rounded,
                                color: iconAccentColor,
                              ),
                            ),
                            const SizedBox(width: 13),
                            const Expanded(
                              child: Text(
                                'Seu carrinho',
                                style: TextStyle(
                                  color: textColor,
                                  fontSize: 22,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: primaryColor.withValues(alpha: 0.09),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                '$_cartItemCount itens',
                                style: const TextStyle(
                                  color: primaryColor,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Divider(height: 1),
                      Expanded(
                        child: ListView.separated(
                          padding: const EdgeInsets.all(20),
                          itemCount:
                              _selectedCartItems.length +
                              ((suggestion != null && !offerDismissed) ? 1 : 0),
                          separatorBuilder: (context, index) {
                            return const SizedBox(height: 12);
                          },
                          itemBuilder: (context, index) {
                            final items = _selectedCartItems;
                            if (index < items.length) {
                              return _buildCartItem(items[index]);
                            }
                            return _buildManeSmartCartCard(
                              suggestion: suggestion!,
                              onDismiss: () {
                                updateCartSheet(() => offerDismissed = true);
                              },
                              onAdd: () async {
                                final selectedItem =
                                    await Navigator.push<ItemCarrinho>(
                                      bottomSheetContext,
                                      MaterialPageRoute(
                                        builder: (_) => ProductDetailsScreen(
                                          produto: suggestion,
                                          itemInicial:
                                              _cartItems[suggestion.id],
                                          optionGroups:
                                              _optionGroupsByProductId[suggestion
                                                  .id] ??
                                              const <ProductOptionGroup>[],
                                        ),
                                      ),
                                    );
                                if (!mounted || selectedItem == null) return;
                                setState(
                                  () =>
                                      _cartItems[suggestion.id] = selectedItem,
                                );
                                updateCartSheet(() => offerDismissed = true);
                              },
                            );
                          },
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
                        decoration: const BoxDecoration(
                          color: surfaceColor,
                          border: Border(top: BorderSide(color: borderColor)),
                        ),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                const Text(
                                  'Subtotal',
                                  style: TextStyle(
                                    color: mutedColor,
                                    fontSize: 14,
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  _formatPrice(_cartTotal),
                                  style: const TextStyle(
                                    color: textColor,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 9),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    deliveryInfo.neighborhood == null
                                        ? 'Taxa de entrega'
                                        : 'Taxa de entrega (${deliveryInfo.neighborhood})',
                                    style: const TextStyle(
                                      color: mutedColor,
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  deliveryInfo.fee == null
                                      ? (deliveryInfo.outsideArea
                                            ? 'Não atendido'
                                            : 'A calcular')
                                      : deliveryInfo.fee == 0
                                      ? 'Grátis'
                                      : _formatPrice(deliveryInfo.fee!),
                                  style: TextStyle(
                                    color: deliveryInfo.fee == 0
                                        ? const Color(0xFF218C4A)
                                        : primaryColor,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ],
                            ),
                            if (deliveryInfo.notice != null) ...[
                              const SizedBox(height: 8),
                              Text(
                                deliveryInfo.notice!,
                                style: const TextStyle(
                                  color: mutedColor,
                                  fontSize: 12.5,
                                ),
                              ),
                            ],
                            if (deliveryInfo.fee != null) ...[
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 12),
                                child: Divider(height: 1),
                              ),
                              Row(
                                children: [
                                  const Text(
                                    'Total',
                                    style: TextStyle(
                                      color: textColor,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                  const Spacer(),
                                  Text(
                                    _formatPrice(
                                      _cartTotal + deliveryInfo.fee!,
                                    ),
                                    style: const TextStyle(
                                      color: primaryColor,
                                      fontSize: 22,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                            if (minimumOrder > 0) ...[
                              const SizedBox(height: 7),
                              Row(
                                children: [
                                  const Text(
                                    'Pedido mínimo',
                                    style: TextStyle(
                                      color: mutedColor,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                  const Spacer(),
                                  Text(
                                    _formatPrice(minimumOrder),
                                    style: const TextStyle(
                                      color: mutedColor,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                            const SizedBox(height: 16),
                            SizedBox(
                              width: double.infinity,
                              height: 56,
                              child: FilledButton(
                                onPressed: () {
                                  _goToCheckout(
                                    bottomSheetContext,
                                    deliveryFee: deliveryFee,
                                    minimumOrder: minimumOrder,
                                    isOpen: isOpen,
                                  );
                                },
                                style: FilledButton.styleFrom(
                                  backgroundColor: isOpen
                                      ? accentColor
                                      : const Color(0xFF94A0A7),
                                  foregroundColor: isOpen
                                      ? primaryDarkColor
                                      : Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                ),
                                child: const Text(
                                  'Continuar pedido',
                                  style: TextStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildCartItem(ItemCarrinho item) {
    final product = item.produto;

    final grouped = <String, List<String>>{};
    final legacyExtras = <String>[];

    for (final addition in item.adicionaisSelecionados) {
      final separatorIndex = addition.nome.indexOf(': ');
      if (separatorIndex > 0) {
        final group = addition.nome.substring(0, separatorIndex).trim();
        final option = addition.nome.substring(separatorIndex + 2).trim();
        if (group.isNotEmpty && option.isNotEmpty) {
          grouped.putIfAbsent(group, () => <String>[]).add(option);
          continue;
        }
      }
      legacyExtras.add(addition.nome);
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: surfaceSoftColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE9E9E9)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildProductImage(
            imageUrl: product.imagem,
            width: 72,
            height: 70,
            borderRadius: 15,
            iconSize: 28,
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product.nome,
                  style: const TextStyle(
                    color: textColor,
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  '${item.quantidade}x ${_formatPrice(item.valorUnitario)}',
                  style: const TextStyle(color: mutedColor, fontSize: 12.5),
                ),
                if (grouped.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  ...grouped.entries.map(
                    (entry) => Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Text(
                        '${entry.key}: ${entry.value.join(', ')}',
                        style: const TextStyle(
                          color: mutedColor,
                          fontSize: 11.5,
                          height: 1.3,
                        ),
                      ),
                    ),
                  ),
                ],
                if (legacyExtras.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Adicionais: ${legacyExtras.join(', ')}',
                    style: const TextStyle(color: mutedColor, fontSize: 11.5),
                  ),
                ],
                if (item.observacao.trim().isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Obs.: ${item.observacao}',
                    style: const TextStyle(color: mutedColor, fontSize: 11.5),
                  ),
                ],
              ],
            ),
          ),
          Text(
            _formatPrice(item.valorTotal),
            style: const TextStyle(
              color: accentColor,
              fontSize: 14,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _settingsStream,
      builder: (context, settingsSnapshot) {
        final settings = settingsSnapshot.data?.data();

        final isOpen = settings?['isOpen'] as bool? ?? true;

        final deliveryFee = _settingNumber(
          settings,
          'deliveryFee',
          widget.deliveryFee,
        );

        final deliveryFees = _deliveryFeesFromSettings(settings);

        final minimumOrder = _settingNumber(settings, 'minimumOrder', 0);

        final estimatedTime = _settingText(
          settings,
          'estimatedTime',
          widget.deliveryTime,
        );

        final restaurantName = _settingText(
          settings,
          'restaurantName',
          widget.restaurantName,
        );

        // imageUrl continua sendo a imagem padrão/legada do restaurante.
        // A identidade visual nova usa banner e logo em campos separados.
        final imageUrl = _settingText(settings, 'imageUrl', widget.imageUrl);

        final bannerUrl = _settingText(
          settings,
          'bannerUrl',
          _settingText(
            settings,
            'coverImageUrl',
            _settingText(settings, 'headerImageUrl', imageUrl),
          ),
        );

        final logoUrl = _settingText(
          settings,
          'logoUrl',
          _settingText(settings, 'profileImageUrl', imageUrl),
        );

        final category = _settingText(settings, 'category', widget.category);

        // O restaurante pode desligar a recomendação nas configura????es.
        _maneSmartEnabled = settings?['maneInteligenteEnabled'] != false;
        final savedMode = (settings?['maneInteligenteMode'] ?? 'misto')
            .toString();
        _maneSmartMode =
            const {'automatico', 'personalizado', 'misto'}.contains(savedMode)
            ? savedMode
            : 'misto';

        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _productsStream,
          builder: (context, productsSnapshot) {
            final products = productsSnapshot.hasData
                ? _availableProducts(productsSnapshot.data!)
                : <Produto>[];

            final filteredProducts = _filteredProducts(products);
            final totalDocuments = productsSnapshot.data?.docs.length ?? 0;

            if (kDebugMode && productsSnapshot.hasData && products.isEmpty) {
              debugPrint(
                '[Mané Delivery / Cardápio] restaurante="${widget.restaurantName}" '
                'id="$_restaurantId" documentos=$totalDocuments '
                'disponiveis=${products.length}. '
                'Confira restaurantId e isAvailable em Firestore/produtos.',
              );
            }
            if (kDebugMode && productsSnapshot.hasError) {
              debugPrint(
                '[Mané Delivery / Cardápio] Erro Firebase: ${productsSnapshot.error}',
              );
            }

            return Scaffold(
              backgroundColor: backgroundColor,
              body: CustomScrollView(
                cacheExtent: 700,
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                slivers: [
                  RestaurantHeader(
                    restaurantName: restaurantName,
                    imageUrl: bannerUrl,
                    logoUrl: logoUrl,
                    isFavorite: _isFavorite,
                    onFavoritePressed: _toggleFavorite,
                    onSharePressed: () => _shareRestaurant(restaurantName),
                  ),
                  SliverToBoxAdapter(
                    child: _buildRestaurantSummary(
                      restaurantName: restaurantName,
                      category: category,
                      deliveryTime: estimatedTime,
                      deliveryFee: deliveryFee,
                      minimumOrder: minimumOrder,
                      isOpen: isOpen,
                      settings: settings,
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: _buildRestaurantCarousel(
                      settings: settings,
                      restaurantName: restaurantName,
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: _buildMenuHeader(
                      restaurantName: restaurantName,
                      totalCount: products.length,
                      visibleCount: filteredProducts.length,
                    ),
                  ),
                  if (products.isNotEmpty)
                    SliverToBoxAdapter(child: _buildSearchField()),
                  if (products.isNotEmpty)
                    SliverToBoxAdapter(child: _buildCategorySelector(products)),
                  if (productsSnapshot.connectionState ==
                          ConnectionState.waiting &&
                      !productsSnapshot.hasData)
                    const SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: CircularProgressIndicator(color: accentColor),
                      ),
                    )
                  else if (productsSnapshot.hasError)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: _buildMessage(
                        icon: Icons.cloud_off_rounded,
                        title: 'Não foi possível carregar o cardápio',
                        subtitle: _productsErrorMessage(productsSnapshot.error),
                      ),
                    )
                  else if (products.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: _buildMessage(
                        icon: Icons.restaurant_menu_rounded,
                        title: 'Cardápio em preparação',
                        subtitle: totalDocuments > 0
                            ? 'Os produtos cadastrados estão marcados como indisponíveis. Confira o painel do restaurante.'
                            : 'Nenhum produto vinculado a este restaurante foi encontrado. Confira o ID no cadastro dos produtos.',
                      ),
                    )
                  else if (filteredProducts.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: _buildEmptyResultsMessage(),
                    )
                  else
                    _buildProductsSliver(filteredProducts),
                ],
              ),
              bottomNavigationBar: _cartItemCount > 0
                  ? _buildBottomCart(
                      deliveryFee: deliveryFee,
                      deliveryFees: deliveryFees,
                      minimumOrder: minimumOrder,
                      isOpen: isOpen,
                    )
                  : null,
            );
          },
        );
      },
    );
  }

  void _configureRestaurantCarouselAutoPlay(int activeImages) {
    if (_restaurantCarouselActiveImages == activeImages &&
        (_restaurantCarouselTimer?.isActive ?? false)) {
      return;
    }

    _restaurantCarouselTimer?.cancel();
    _restaurantCarouselActiveImages = activeImages;

    if (activeImages < 2) {
      return;
    }

    _restaurantCarouselTimer = Timer.periodic(
      const Duration(milliseconds: 2500),
      (_) {
        if (!mounted || !_restaurantCarouselController.hasClients) {
          return;
        }

        final nextPage = (_restaurantCarouselPage + 1) % activeImages;

        _restaurantCarouselController.animateToPage(
          nextPage,
          duration: const Duration(milliseconds: 520),
          curve: Curves.easeInOutCubic,
        );
      },
    );
  }

  void _restartRestaurantCarouselAutoPlay(int activeImages) {
    _restaurantCarouselTimer?.cancel();
    _restaurantCarouselActiveImages = 0;
    _configureRestaurantCarouselAutoPlay(activeImages);
  }

  List<String> _restaurantCarouselImages(Map<String, dynamic>? settings) {
    final images = <String>[];

    final rawList = settings?['carouselImages'];
    if (rawList is List) {
      for (final item in rawList) {
        final url = item?.toString().trim() ?? '';
        if (url.isNotEmpty && !images.contains(url)) {
          images.add(url);
        }
        if (images.length == 2) {
          break;
        }
      }
    }

    final fallbackFields = <String>[
      'carouselImage1',
      'carouselImage2',
      'bannerImage1',
      'bannerImage2',
    ];

    for (final field in fallbackFields) {
      if (images.length == 2) {
        break;
      }

      final url = settings?[field]?.toString().trim() ?? '';
      if (url.isNotEmpty && !images.contains(url)) {
        images.add(url);
      }
    }

    while (images.length < 2) {
      images.add('');
    }

    return images.take(2).toList(growable: false);
  }

  Widget _buildRestaurantCarousel({
    required Map<String, dynamic>? settings,
    required String restaurantName,
  }) {
    final images = _restaurantCarouselImages(settings);
    final activeImages = images
        .where((image) => image.trim().isNotEmpty)
        .length;
    final pageCount = activeImages == 0 ? 2 : activeImages;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }

      if (_restaurantCarouselPage >= pageCount &&
          _restaurantCarouselController.hasClients) {
        _restaurantCarouselController.jumpToPage(0);
        setState(() {
          _restaurantCarouselPage = 0;
        });
      }

      _configureRestaurantCarouselAutoPlay(activeImages);
    });

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1120),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final compact = width < 600;

            return Padding(
              padding: EdgeInsets.fromLTRB(
                compact ? 8 : 12,
                compact ? 14 : 18,
                compact ? 8 : 12,
                4,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'DESTAQUES',
                                style: TextStyle(
                                  color: accentColor,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 1.2,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                'Conheça $restaurantName',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: textColor,
                                  fontSize: compact ? 18 : 21,
                                  height: 1.05,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: -0.35,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (!compact) ...[
                          _CarouselArrowButton(
                            icon: Icons.arrow_back_rounded,
                            tooltip: 'Foto anterior',
                            onPressed: () {
                              if (activeImages < 2) {
                                return;
                              }

                              final target =
                                  (_restaurantCarouselPage - 1 + activeImages) %
                                  activeImages;

                              _restaurantCarouselController.animateToPage(
                                target,
                                duration: const Duration(milliseconds: 380),
                                curve: Curves.easeInOutCubic,
                              );
                            },
                          ),
                          const SizedBox(width: 8),
                          _CarouselArrowButton(
                            icon: Icons.arrow_forward_rounded,
                            tooltip: 'Próxima foto',
                            onPressed: () {
                              if (activeImages < 2) {
                                return;
                              }

                              final target =
                                  (_restaurantCarouselPage + 1) % activeImages;

                              _restaurantCarouselController.animateToPage(
                                target,
                                duration: const Duration(milliseconds: 380),
                                curve: Curves.easeInOutCubic,
                              );
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Proporção dos banners: 3:1. A imagem cobre toda a área.
                  // Artes com outra proporção podem ter as bordas recortadas.
                  // As imagens continuam vindo do painel via Firestore.
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 10),
                    child: AspectRatio(
                      aspectRatio: 3,
                      child: PageView.builder(
                        controller: _restaurantCarouselController,
                        itemCount: pageCount,
                        padEnds: false,
                        physics: pageCount > 1
                            ? const BouncingScrollPhysics()
                            : const NeverScrollableScrollPhysics(),
                        onPageChanged: (index) {
                          if (!mounted) return;

                          setState(() {
                            _restaurantCarouselPage = index;
                          });

                          _restartRestaurantCarouselAutoPlay(activeImages);
                        },
                        itemBuilder: (context, index) {
                          return _RestaurantCarouselPhoto(
                            imageUrl: index < images.length
                                ? images[index]
                                : '',
                            index: index,
                            restaurantName: restaurantName,
                            compact: compact,
                          );
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(pageCount, (index) {
                      final selected = index == _restaurantCarouselPage;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        width: selected ? 24 : 7,
                        height: 7,
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        decoration: BoxDecoration(
                          color: selected
                              ? accentColor
                              : const Color(0xFFD9D9D9),
                          borderRadius: BorderRadius.circular(999),
                        ),
                      );
                    }),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildMenuHeader({
    required String restaurantName,
    required int totalCount,
    required int visibleCount,
  }) {
    final isFiltering =
        _selectedCategory != 'Todos' || _searchQuery.trim().isNotEmpty;

    final countLabel = totalCount == 1 ? '1 item' : '$totalCount itens';

    final subtitle = isFiltering
        ? visibleCount == 1
              ? '1 produto encontrado'
              : '$visibleCount produtos encontrados'
        : 'Escolha seus favoritos e monte seu pedido do seu jeito.';

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1280),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 26, 16, 13),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(
                width: 5,
                height: 54,
                decoration: BoxDecoration(
                  color: accentColor,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'CARDÁPIO DIGITAL',
                      style: TextStyle(
                        color: accentColor,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.35,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Cardápio de $restaurantName',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: textColor,
                        fontSize: 23,
                        height: 1.06,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.55,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: mutedColor,
                        fontSize: 12.3,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: surfaceSoftColor,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: borderColor),
                ),
                child: Text(
                  countLabel,
                  style: const TextStyle(
                    color: textColor,
                    fontSize: 10.8,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSearchField() {
    final hasQuery = _searchQuery.trim().isNotEmpty;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1280),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 5, 16, 5),
          child: Container(
            decoration: BoxDecoration(
              color: surfaceColor,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.045),
                  blurRadius: 18,
                  offset: const Offset(0, 7),
                ),
              ],
            ),
            child: TextField(
              controller: _searchController,
              focusNode: _searchFocusNode,
              textInputAction: TextInputAction.search,
              autocorrect: false,
              style: const TextStyle(
                color: Color(0xFF101820),
                fontWeight: FontWeight.w700,
              ),
              decoration: InputDecoration(
                hintText: 'Buscar produto no cardápio',
                hintStyle: const TextStyle(
                  color: mutedColor,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  color: primaryColor,
                ),
                suffixIcon: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 160),
                  child: hasQuery
                      ? IconButton(
                          key: const ValueKey('clear-menu-search'),
                          tooltip: 'Limpar busca',
                          onPressed: () {
                            _searchController.clear();

                            setState(() {
                              _searchQuery = '';
                            });
                          },
                          icon: const Icon(
                            Icons.close_rounded,
                            color: primaryColor,
                          ),
                        )
                      : const SizedBox.shrink(
                          key: ValueKey('empty-menu-search-action'),
                        ),
                ),
                filled: true,
                fillColor: surfaceColor,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 16,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(18),
                  borderSide: const BorderSide(color: Color(0xFFDCE3E6)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(18),
                  borderSide: const BorderSide(color: Color(0xFFDCE3E6)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(18),
                  borderSide: const BorderSide(color: accentColor, width: 1.7),
                ),
              ),
              onChanged: (value) {
                setState(() {
                  _searchQuery = value;
                });
              },
              onSubmitted: (value) {
                _searchFocusNode.unfocus();
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRestaurantSummary({
    required String restaurantName,
    required String category,
    required String deliveryTime,
    required double deliveryFee,
    required double minimumOrder,
    required bool isOpen,
    required Map<String, dynamic>? settings,
  }) {
    final rawTime = deliveryTime.trim();
    final timeLabel = rawTime.isEmpty
        ? 'A consultar'
        : RegExp(r'^\d+(?:\s*[-–]\s*\d+)?$').hasMatch(rawTime)
        ? '$rawTime min'
        : rawTime;
    final statusColor = isOpen
        ? const Color(0xFF00875A)
        : const Color(0xFFB42318);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1120),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                restaurantName,
                style: const TextStyle(
                  color: textColor,
                  fontSize: 26,
                  height: 1.15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (category.trim().isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  category,
                  style: const TextStyle(color: mutedColor, fontSize: 14),
                ),
              ],
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.circle, color: statusColor, size: 8),
                    const SizedBox(width: 7),
                    Text(
                      isOpen ? 'Aberto agora' : 'Fechado no momento',
                      style: TextStyle(
                        color: statusColor,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.rating > 0) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Icon(
                      Icons.star_rounded,
                      color: accentColor,
                      size: 23,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      widget.rating.toStringAsFixed(1).replaceAll('.', ','),
                      style: const TextStyle(
                        color: textColor,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: borderColor),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: _buildRestaurantMetric(
                          Icons.schedule_rounded,
                          timeLabel,
                          'Entrega estimada',
                        ),
                      ),
                      const VerticalDivider(
                        width: 1,
                        thickness: 1,
                        indent: 10,
                        endIndent: 10,
                        color: borderColor,
                      ),
                      Expanded(
                        child: _buildRestaurantMetric(
                          Icons.delivery_dining_rounded,
                          deliveryFee > 0
                              ? _formatPrice(deliveryFee)
                              : 'Grátis',
                          'Taxa de entrega',
                        ),
                      ),
                      const VerticalDivider(
                        width: 1,
                        thickness: 1,
                        indent: 10,
                        endIndent: 10,
                        color: borderColor,
                      ),
                      Expanded(
                        child: _buildRestaurantMetric(
                          Icons.shopping_bag_outlined,
                          minimumOrder > 0
                              ? _formatPrice(minimumOrder)
                              : 'Sem mínimo',
                          'Pedido mínimo',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  TextButton.icon(
                    onPressed: () => _showRestaurantInformation(
                      restaurantName: restaurantName,
                      category: category,
                      timeLabel: timeLabel,
                      deliveryFee: deliveryFee,
                      minimumOrder: minimumOrder,
                      isOpen: isOpen,
                      settings: settings,
                    ),
                    style: TextButton.styleFrom(
                      foregroundColor: textColor,
                      minimumSize: const Size(0, 48),
                    ),
                    icon: const Icon(Icons.info_outline_rounded, size: 21),
                    label: const Text('Informações'),
                  ),
                  TextButton.icon(
                    onPressed: () => _shareRestaurant(restaurantName),
                    style: TextButton.styleFrom(
                      foregroundColor: textColor,
                      minimumSize: const Size(0, 48),
                    ),
                    icon: const Icon(Icons.share_outlined, size: 21),
                    label: const Text('Compartilhar'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRestaurantMetric(IconData icon, String value, String label) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: const BoxDecoration(
              color: Color(0xFFFFF7DA),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: const Color(0xFFC28B00), size: 18),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  value,
                  style: const TextStyle(
                    color: textColor,
                    fontSize: 13,
                    height: 1.2,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  label,
                  style: const TextStyle(
                    color: mutedColor,
                    fontSize: 10.5,
                    height: 1.2,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showRestaurantInformation({
    required String restaurantName,
    required String category,
    required String timeLabel,
    required double deliveryFee,
    required double minimumOrder,
    required bool isOpen,
    required Map<String, dynamic>? settings,
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.8,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    restaurantName,
                    style: const TextStyle(
                      fontSize: 23,
                      fontWeight: FontWeight.w800,
                      color: textColor,
                    ),
                  ),
                  if (category.trim().isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(category, style: const TextStyle(color: mutedColor)),
                  ],
                  const SizedBox(height: 18),
                  _restaurantInformationLine(
                    'Funcionamento',
                    isOpen ? 'Aberto agora' : 'Fechado no momento',
                  ),
                  _restaurantInformationLine('Entrega estimada', timeLabel),
                  _restaurantInformationLine(
                    'Taxa de entrega',
                    deliveryFee > 0 ? _formatPrice(deliveryFee) : 'Grátis',
                  ),
                  _restaurantInformationLine(
                    'Pedido mínimo',
                    minimumOrder > 0
                        ? _formatPrice(minimumOrder)
                        : 'Sem mínimo',
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => Navigator.of(sheetContext).pop(),
                      style: TextButton.styleFrom(foregroundColor: textColor),
                      child: const Text('Fechar'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _restaurantInformationLine(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: mutedColor, fontSize: 12)),
          const SizedBox(height: 3),
          Text(
            value,
            style: const TextStyle(
              color: textColor,
              fontWeight: FontWeight.w600,
              fontSize: 15,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessage({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Padding(
      padding: const EdgeInsets.all(30),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: iconAccentColor, size: 60),
          const SizedBox(height: 18),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: textColor,
              fontSize: 20,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: const TextStyle(color: mutedColor),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyResultsMessage() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 28, 28, 130),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 78,
            height: 78,
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.search_off_rounded,
              color: iconAccentColor,
              size: 38,
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'Nenhum produto encontrado',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: textColor,
              fontSize: 20,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Tente outro nome ou limpe os filtros do cardápio.',
            textAlign: TextAlign.center,
            style: TextStyle(color: mutedColor, fontSize: 13.5, height: 1.4),
          ),
          const SizedBox(height: 18),
          OutlinedButton.icon(
            onPressed: _clearMenuFilters,
            style: OutlinedButton.styleFrom(
              foregroundColor: accentColor,
              side: const BorderSide(color: accentColor),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(15),
              ),
            ),
            icon: const Icon(Icons.filter_alt_off_rounded),
            label: const Text(
              'Limpar filtros',
              style: TextStyle(fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ),
    );
  }

  IconData _categoryIcon(String category) {
    final normalizedCategory = _normalizeText(category);

    if (normalizedCategory == 'todos') {
      return Icons.grid_view_rounded;
    }

    if (normalizedCategory.contains('oferta') ||
        normalizedCategory.contains('promoc') ||
        normalizedCategory.contains('destaque')) {
      return Icons.local_offer_rounded;
    }

    if (normalizedCategory.contains('combo')) {
      return Icons.inventory_2_rounded;
    }

    if (normalizedCategory.contains('bebida') ||
        normalizedCategory.contains('refrigerante') ||
        normalizedCategory.contains('suco') ||
        normalizedCategory.contains('agua') ||
        normalizedCategory.contains('energetico')) {
      return Icons.local_drink_rounded;
    }

    if (normalizedCategory.contains('gelo')) {
      return Icons.ac_unit_rounded;
    }

    if (normalizedCategory.contains('doce') ||
        normalizedCategory.contains('chocolate')) {
      return Icons.cake_rounded;
    }

    if (normalizedCategory.contains('petisco') ||
        normalizedCategory.contains('salgadinho')) {
      return Icons.tapas_rounded;
    }

    return Icons.storefront_rounded;
  }

  Widget _buildCategorySelector(List<Produto> products) {
    final categories = _categories(products);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1280),
        child: SizedBox(
          height: 72,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: categories.length,
            separatorBuilder: (context, index) {
              return const SizedBox(width: 9);
            },
            itemBuilder: (context, index) {
              final category = categories[index];
              final selected = category == _selectedCategory;
              final productCount = category == 'Todos'
                  ? products.length
                  : products
                        .where((product) => product.categoria == category)
                        .length;

              return ChoiceChip(
                avatar: Icon(
                  _categoryIcon(category),
                  size: 17,
                  color: selected ? primaryDarkColor : mutedColor,
                ),
                label: Text('$category · $productCount'),
                selected: selected,
                showCheckmark: false,
                selectedColor: accentColor,
                backgroundColor: surfaceColor,
                side: BorderSide(color: selected ? accentColor : borderColor),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
                labelPadding: const EdgeInsets.only(left: 2, right: 5),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 9,
                ),
                onSelected: (value) {
                  if (!value) {
                    return;
                  }

                  HapticFeedback.selectionClick();
                  _searchFocusNode.unfocus();

                  setState(() {
                    _selectedCategory = category;
                  });
                },
                labelStyle: TextStyle(
                  color: selected ? primaryDarkColor : textColor,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w900,
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildProductsSliver(List<Produto> products) {
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.crossAxisExtent;

        final padding = width > 1320 ? (width - 1280) / 2 : 16.0;

        final contentWidth = width - (padding * 2);

        final columns = contentWidth >= 1160
            ? 3
            : contentWidth >= 760
            ? 2
            : 1;

        if (columns == 1) {
          final showCategorySections = _selectedCategory == 'Todos';
          final entries = <Object>[];

          if (showCategorySections) {
            String? currentCategory;

            for (final product in products) {
              if (currentCategory != product.categoria) {
                currentCategory = product.categoria;
                entries.add(product.categoria);
              }

              entries.add(product);
            }
          } else {
            entries.addAll(products);
          }

          return SliverPadding(
            padding: EdgeInsets.fromLTRB(padding, 2, padding, 120),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  final entry = entries[index];

                  if (entry is String) {
                    final categoryCount = products
                        .where((product) => product.categoria == entry)
                        .length;

                    return _buildCategorySectionHeader(
                      category: entry,
                      productCount: categoryCount,
                      isFirst: index == 0,
                    );
                  }

                  final product = entry as Produto;

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _buildProductCard(product),
                  );
                },
                childCount: entries.length,
                addAutomaticKeepAlives: false,
              ),
            ),
          );
        }

        return SliverPadding(
          padding: EdgeInsets.fromLTRB(padding, 12, padding, 120),
          sliver: SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              crossAxisSpacing: 15,
              mainAxisSpacing: 15,
              mainAxisExtent: 218,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                return _buildProductCard(products[index]);
              },
              childCount: products.length,
              addAutomaticKeepAlives: false,
            ),
          ),
        );
      },
    );
  }

  Widget _buildCategorySectionHeader({
    required String category,
    required int productCount,
    required bool isFirst,
  }) {
    final countLabel = productCount == 1 ? '1 item' : '$productCount itens';

    return Padding(
      padding: EdgeInsets.fromLTRB(2, isFirst ? 12 : 20, 2, 10),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(
              _categoryIcon(category),
              color: iconAccentColor,
              size: 20,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Text(
              category,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: textColor,
                fontSize: 18,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          Text(
            countLabel,
            style: const TextStyle(
              color: mutedColor,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  // Cardápio responsivo: no celular a imagem reduz proporcionalmente,
  // o texto ocupa somente o espaço disponível e os controles não vazam.
  Widget _buildProductCard(Produto product) {
    final quantity = _productQuantity(product.id);
    final description = product.descricao.trim();

    return Semantics(
      button: true,
      label: '${product.nome}, ${_formatPrice(product.preco)}',
      child: RepaintBoundary(
        key: _productCardKeys.putIfAbsent(product.id, () => GlobalKey()),
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            onTap: () => _openProductDetails(product),
            borderRadius: BorderRadius.circular(20),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFFEAEAEA), width: 1),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.035),
                    blurRadius: 18,
                    offset: const Offset(0, 7),
                  ),
                ],
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final availableWidth = constraints.maxWidth;
                  final narrow = availableWidth < 325;
                  final veryNarrow = availableWidth < 235;
                  // O tamanho é calculado pelo espaço real dentro do card.
                  // Nunca força 124 px em celulares muito estreitos.
                  final imageSize = veryNarrow
                      ? 74.0
                      : narrow
                      ? 82.0
                      : availableWidth < 460
                      ? 106.0
                      : 120.0;
                  final gap = narrow ? 10.0 : 14.0;

                  final textContent = Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        product.nome,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: textColor,
                          fontSize: narrow ? 15.2 : 17.0,
                          height: 1.17,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.25,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        description.isNotEmpty
                            ? description
                            : 'Toque para ver os detalhes deste produto.',
                        maxLines: narrow ? 2 : 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: mutedColor,
                          fontSize: narrow ? 12.0 : 13.0,
                          height: 1.32,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                      const SizedBox(height: 13),
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          Text(
                            _formatPrice(product.preco),
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: textColor,
                              fontSize: narrow ? 16 : 17,
                              height: 1.05,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.2,
                            ),
                          ),
                          if (quantity > 0)
                            _buildQuantitySelector(product, quantity)
                          else
                            _buildAddButton(product),
                        ],
                      ),
                    ],
                  );

                  // A foto fica livre de controles: o botão + aparece
                  // junto ao preço, sem cobrir o produto.
                  final productImage = _buildProductImage(
                    imageUrl: product.imagem,
                    width: imageSize,
                    height: imageSize,
                    borderRadius: 16,
                    iconSize: 28,
                  );

                  // Se a largura for extremamente pequena, empilha os itens
                  // em vez de causar a faixa preta/amarela do RenderFlex.
                  if (veryNarrow) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Align(
                          alignment: Alignment.centerRight,
                          child: productImage,
                        ),
                        const SizedBox(height: 10),
                        textContent,
                      ],
                    );
                  }

                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: textContent),
                      SizedBox(width: gap),
                      productImage,
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildProductImage({
    required String imageUrl,
    required double width,
    required double height,
    required double borderRadius,
    required double iconSize,
  }) {
    final placeholder = Container(
      width: width,
      height: height,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: surfaceSoftColor,
        borderRadius: BorderRadius.circular(borderRadius),
      ),
      child: Icon(
        Icons.fastfood_rounded,
        size: iconSize,
        color: iconAccentColor,
      ),
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: imageUrl.trim().isEmpty
          ? placeholder
          : Image.network(
              productImageUrl(imageUrl, maximumWidth: 600),
              width: width,
              height: height,
              fit: BoxFit.cover,
              cacheWidth: (width * 3).round(),
              filterQuality: FilterQuality.high,
              gaplessPlayback: true,
              excludeFromSemantics: true,
              loadingBuilder: (context, child, loadingProgress) {
                if (loadingProgress == null) {
                  return child;
                }

                return placeholder;
              },
              errorBuilder: (context, error, stackTrace) {
                return placeholder;
              },
            ),
    );
  }

  Widget _buildAddButton(Produto product) {
    return Semantics(
      button: true,
      label: 'Ver detalhes de ${product.nome}',
      child: Material(
        color: Colors.white,
        elevation: 3,
        shadowColor: Colors.black.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: () => _openProductDetails(product),
          borderRadius: BorderRadius.circular(12),
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: accentColor, width: 1.4),
            ),
            child: const Icon(
              Icons.add_rounded,
              color: primaryDarkColor,
              size: 23,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildQuantitySelector(Produto product, int quantity) {
    return Semantics(
      label: '$quantity unidades de ${product.nome}',
      child: Container(
        height: 38,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFE2E2E2)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            InkWell(
              onTap: () => _removeProduct(product),
              borderRadius: BorderRadius.circular(12),
              child: const SizedBox(
                width: 34,
                height: 38,
                child: Icon(Icons.remove_rounded, color: textColor, size: 17),
              ),
            ),
            Text(
              '$quantity',
              style: const TextStyle(
                color: textColor,
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
              ),
            ),
            Semantics(
              button: true,
              label: 'Ver detalhes de ${product.nome}',
              child: InkWell(
                onTap: () => _openProductDetails(product),
                borderRadius: BorderRadius.circular(12),
                child: const SizedBox(
                  width: 34,
                  height: 38,
                  child: Icon(Icons.add_rounded, color: textColor, size: 17),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomCart({
    required double deliveryFee,
    required Map<String, double> deliveryFees,
    required double minimumOrder,
    required bool isOpen,
  }) {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
        decoration: BoxDecoration(
          color: backgroundColor,
          border: Border(
            top: BorderSide(color: borderColor.withValues(alpha: 0.72)),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.07),
              blurRadius: 20,
              offset: const Offset(0, -5),
            ),
          ],
        ),
        child: AnimatedScale(
          key: _cartButtonKey,
          scale: _cartPulse ? 1.045 : 1.0,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutBack,
          child: SizedBox(
            height: 58,
            child: FilledButton(
              onPressed: () {
                _openCart(
                  deliveryFee: deliveryFee,
                  deliveryFees: deliveryFees,
                  minimumOrder: minimumOrder,
                  isOpen: isOpen,
                );
              },
              style: FilledButton.styleFrom(
                backgroundColor: isOpen ? accentColor : const Color(0xFF45515A),
                foregroundColor: primaryDarkColor,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(19),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 35,
                    height: 35,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: primaryDarkColor.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(
                        color: primaryDarkColor.withValues(alpha: 0.16),
                      ),
                    ),
                    child: Text(
                      '$_cartItemCount',
                      style: const TextStyle(
                        color: primaryDarkColor,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Ver carrinho',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  Text(
                    _formatPrice(_cartTotal),
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RestaurantCarouselPhoto extends StatelessWidget {
  final String imageUrl;
  final int index;
  final String restaurantName;
  final bool compact;

  const _RestaurantCarouselPhoto({
    required this.imageUrl,
    required this.index,
    required this.restaurantName,
    required this.compact,
  });

  @override
  Widget build(BuildContext context) {
    final hasImage = imageUrl.trim().isNotEmpty;
    final radius = BorderRadius.circular(compact ? 18 : 22);

    return ClipRRect(
      borderRadius: radius,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0xFF111111),
          border: Border.all(color: const Color(0xFFE5E5E5), width: 1),
        ),
        child: hasImage
            ? Image.network(
                imageUrl,
                width: double.infinity,
                height: double.infinity,
                fit: BoxFit.cover,
                alignment: Alignment.center,
                filterQuality: FilterQuality.high,
                gaplessPlayback: true,
                loadingBuilder: (context, child, loadingProgress) {
                  if (loadingProgress == null) return child;
                  return _RestaurantCarouselPlaceholder(
                    index: index,
                    restaurantName: restaurantName,
                  );
                },
                errorBuilder: (context, error, stackTrace) {
                  return _RestaurantCarouselPlaceholder(
                    index: index,
                    restaurantName: restaurantName,
                  );
                },
              )
            : _RestaurantCarouselPlaceholder(
                index: index,
                restaurantName: restaurantName,
              ),
      ),
    );
  }
}

class _RestaurantCarouselPlaceholder extends StatelessWidget {
  final int index;
  final String restaurantName;

  const _RestaurantCarouselPlaceholder({
    required this.index,
    required this.restaurantName,
  });

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0xFFFFF6D3),
            const Color(0xFFFFC400).withValues(alpha: 0.22),
            const Color(0xFFF4F4F4),
          ],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            right: -18,
            top: -18,
            child: Icon(
              index == 0
                  ? Icons.restaurant_rounded
                  : Icons.local_dining_rounded,
              size: 150,
              color: const Color(0xFF1C1C1C).withValues(alpha: 0.055),
            ),
          ),
          Center(
            child: Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.86),
                shape: BoxShape.circle,
                border: Border.all(
                  color: const Color(0xFFFFC400).withValues(alpha: 0.40),
                ),
              ),
              child: const Icon(
                Icons.add_a_photo_rounded,
                color: Color(0xFF1C1C1C),
                size: 25,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CarouselArrowButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  const _CarouselArrowButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: const Color(0xFFF5F5F5),
        shape: const CircleBorder(),
        child: InkWell(
          onTap: onPressed,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 38,
            height: 38,
            child: Icon(icon, color: const Color(0xFF1C1C1C), size: 19),
          ),
        ),
      ),
    );
  }
}

class _FlyingProductOverlay extends StatefulWidget {
  final Rect startRect;
  final Rect targetRect;
  final String imageUrl;
  final VoidCallback onComplete;

  const _FlyingProductOverlay({
    required this.startRect,
    required this.targetRect,
    required this.imageUrl,
    required this.onComplete,
  });

  @override
  State<_FlyingProductOverlay> createState() => _FlyingProductOverlayState();
}

class _FlyingProductOverlayState extends State<_FlyingProductOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _animation;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 620),
    );

    _animation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeInOutCubic,
    );

    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        widget.onComplete();
      }
    });

    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _animation,
        builder: (context, child) {
          final t = _animation.value;
          final startCenter = widget.startRect.center;
          final targetCenter = widget.targetRect.center;

          final x = startCenter.dx + ((targetCenter.dx - startCenter.dx) * t);
          final linearY =
              startCenter.dy + ((targetCenter.dy - startCenter.dy) * t);
          final arcHeight = 86.0 * 4 * t * (1 - t);
          final y = linearY - arcHeight;
          final size = 62.0 - (26.0 * t);
          final opacity = t < 0.84 ? 1.0 : (1.0 - t) / 0.16;

          return Stack(
            children: [
              Positioned(
                left: x - (size / 2),
                top: y - (size / 2),
                child: Opacity(
                  opacity: opacity.clamp(0.0, 1.0),
                  child: Transform.scale(
                    scale: 1.0 + (0.10 * (1 - t)),
                    child: Container(
                      width: size,
                      height: size,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.22),
                            blurRadius: 16,
                            offset: const Offset(0, 7),
                          ),
                        ],
                      ),
                      child: ClipOval(
                        child: widget.imageUrl.trim().isEmpty
                            ? const ColoredBox(
                                color: Color(0xFFFFC400),
                                child: Center(
                                  child: Icon(
                                    Icons.fastfood_rounded,
                                    color: Color(0xFF1C1C1C),
                                    size: 26,
                                  ),
                                ),
                              )
                            : Image.network(
                                widget.imageUrl,
                                fit: BoxFit.cover,
                                filterQuality: FilterQuality.medium,
                                errorBuilder: (context, error, stackTrace) {
                                  return const ColoredBox(
                                    color: Color(0xFFFFC400),
                                    child: Center(
                                      child: Icon(
                                        Icons.fastfood_rounded,
                                        color: Color(0xFF1C1C1C),
                                        size: 26,
                                      ),
                                    ),
                                  );
                                },
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _CartDeliveryFeeInfo {
  final double? fee;
  final String? neighborhood;
  final bool outsideArea;
  final String? notice;

  const _CartDeliveryFeeInfo({
    required this.fee,
    required this.neighborhood,
    this.outsideArea = false,
    this.notice,
  });
}
