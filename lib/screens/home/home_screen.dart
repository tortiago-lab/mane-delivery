import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/restaurant.dart';
import '../../services/product_image_url.dart';
import '../../providers/restaurant_provider.dart';
import '../restaurant/restaurant_details_screen.dart';
import 'promo_banner.dart';

// Identidade visual premium do Mané Delivery.
const Color _primaryColor = Color(0xFF1C1C1C);

const Color _accentColor = Color(0xFFFFC400);
const Color _vectorCoralColor = Color(0xFFFF6B4A);
const Color _backgroundColor = Color(0xFFFFFFFF);
const Color _surfaceColor = Colors.white;
const Color _surfaceSoftColor = Color(0xFFF7F7F7);
const Color _textColor = Color(0xFF1B1B1B);
const Color _mutedColor = Color(0xFF74777C);
const Color _borderColor = Color(0xFFE8E8E8);

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _restaurantsStream =
      FirebaseFirestore.instance.collection('restaurantes').snapshots();
  final TextEditingController _searchController = TextEditingController();

  String _selectedCategory = 'Todos';
  String _searchText = '';
  String _sortMode = 'relevancia';
  final GlobalKey _allRestaurantsSectionKey = GlobalKey();

  final List<_CategoryItem> _categories = const [
    _CategoryItem(
      name: 'Bebidas',
      icon: Icons.local_drink_rounded,
      color: Color(0xFF2878D0),
    ),
    _CategoryItem(
      name: 'Beleza',
      icon: Icons.spa_rounded,
      color: Color(0xFFDB3D86),
    ),
    _CategoryItem(
      name: 'Casa',
      icon: Icons.home_rounded,
      color: Color(0xFFF59E0B),
    ),
    _CategoryItem(
      name: 'Comida',
      icon: Icons.restaurant_rounded,
      color: Color(0xFFFF5945),
    ),
    _CategoryItem(
      name: 'Farmácia',
      icon: Icons.local_pharmacy_rounded,
      color: Color(0xFF20A4F3),
    ),
    _CategoryItem(
      name: 'Gás',
      icon: Icons.local_fire_department_rounded,
      color: Color(0xFFFF8A00),
    ),
    _CategoryItem(
      name: 'Lojas',
      icon: Icons.storefront_rounded,
      color: Color(0xFF2A9D8F),
    ),
    _CategoryItem(
      name: 'Mercado',
      icon: Icons.shopping_cart_rounded,
      color: Color(0xFF159669),
    ),
    _CategoryItem(
      name: 'Pet',
      icon: Icons.pets_rounded,
      color: Color(0xFF9B59B6),
    ),
    _CategoryItem(
      name: 'Presentes',
      icon: Icons.card_giftcard_rounded,
      color: Color(0xFFE76F51),
    ),
    _CategoryItem(
      name: 'Serviços',
      icon: Icons.handyman_rounded,
      color: Color(0xFF6C63FF),
    ),
  ];
  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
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

  // O painel possui versões diferentes dos campos de imagem.
  // Prioriza a primeira URL realmente preenchida (não apenas != null).
  String _firstImageUrl(Map<String, dynamic> data, List<String> fields) {
    for (final field in fields) {
      final url = data[field]?.toString().trim() ?? '';
      if (url.isNotEmpty) return url;
    }
    return '';
  }

  String _createRestaurantId(String name) {
    return _normalizeText(
      name,
    ).replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
  }

  Restaurant? _findLocalRestaurant(
    String restaurantId,
    List<Restaurant> localRestaurants,
  ) {
    for (final restaurant in localRestaurants) {
      if (_createRestaurantId(restaurant.name) == restaurantId) {
        return restaurant;
      }
    }

    return null;
  }

  List<_HomeRestaurant> _restaurantsFromSnapshot(
    QuerySnapshot<Map<String, dynamic>> snapshot,
    List<Restaurant> localRestaurants,
    RestaurantProvider restaurantProvider,
  ) {
    if (snapshot.docs.isEmpty) {
      return _restaurantsFromLocal(localRestaurants, restaurantProvider);
    }

    final restaurants = snapshot.docs.map((document) {
      final data = document.data();

      final savedRestaurantId = data['restaurantId']?.toString().trim() ?? '';
      final restaurantId = savedRestaurantId.isNotEmpty
          ? savedRestaurantId
          : document.id;

      final localRestaurant = _findLocalRestaurant(
        restaurantId,
        localRestaurants,
      );

      final savedImage = _firstImageUrl(data, [
        'logoUrl',
        'profileImageUrl',
        'restaurantLogoUrl',
        'imageUrl',
      ]);
      final coverImage = _firstImageUrl(data, [
        'bannerUrl',
        'coverImageUrl',
        'headerImageUrl',
        'imageUrl',
        'logoUrl',
      ]);
      final savedCategory = data['category']?.toString().trim() ?? '';

      final rating = data['rating'];
      final deliveryFee = data['deliveryFee'];
      final minimumOrder = data['minimumOrder'];

      return _HomeRestaurant(
        id: restaurantId,
        distanceKm: restaurantProvider.distanceForRestaurant(restaurantId),
        distanceText: restaurantProvider.formattedDistanceForRestaurant(
          restaurantId,
        ),
        insideDeliveryRadius: restaurantProvider
            .isInsideRestaurantDeliveryRadius(restaurantId),
        name:
            data['restaurantName']?.toString() ??
            localRestaurant?.name ??
            'Restaurante',
        coverUrl: coverImage,
        imageUrl: savedImage.isNotEmpty
            ? savedImage
            : localRestaurant?.image ?? '',
        category: savedCategory.isNotEmpty
            ? savedCategory
            : localRestaurant?.category ?? 'Restaurante',
        rating: rating is num
            ? rating.toDouble()
            : localRestaurant?.rating ?? 0.0,
        deliveryTime:
            data['estimatedTime']?.toString() ??
            localRestaurant?.deliveryTime ??
            '30-45 min',
        deliveryFee: deliveryFee is num
            ? deliveryFee.toDouble()
            : localRestaurant?.deliveryFee ?? 0,
        minimumOrder: minimumOrder is num ? minimumOrder.toDouble() : 0,
        isOpen: data['isOpen'] is bool ? data['isOpen'] as bool : true,
      );
    }).toList();

    restaurants.sort((first, second) {
      if (first.isOpen != second.isOpen) {
        return first.isOpen ? -1 : 1;
      }

      final firstDistance = first.distanceKm;
      final secondDistance = second.distanceKm;

      if (firstDistance != null && secondDistance != null) {
        final distanceComparison = firstDistance.compareTo(secondDistance);

        if (distanceComparison != 0) {
          return distanceComparison;
        }
      } else if (firstDistance != null) {
        return -1;
      } else if (secondDistance != null) {
        return 1;
      }

      return first.name.toLowerCase().compareTo(second.name.toLowerCase());
    });

    return restaurants;
  }

  List<_HomeRestaurant> _restaurantsFromLocal(
    List<Restaurant> localRestaurants,
    RestaurantProvider restaurantProvider,
  ) {
    return localRestaurants.map((restaurant) {
      final restaurantId = restaurant.id.isNotEmpty
          ? restaurant.id
          : _createRestaurantId(restaurant.name);

      return _HomeRestaurant(
        id: restaurantId,
        distanceKm: restaurantProvider.distanceForRestaurant(restaurantId),
        distanceText: restaurantProvider.formattedDistanceForRestaurant(
          restaurantId,
        ),
        insideDeliveryRadius: restaurantProvider
            .isInsideRestaurantDeliveryRadius(restaurantId),
        name: restaurant.name,
        imageUrl: restaurant.image,
        coverUrl: '',
        category: restaurant.category,
        rating: restaurant.rating,
        deliveryTime: restaurant.deliveryTime,
        deliveryFee: restaurant.deliveryFee,
        minimumOrder: 0,
        isOpen: true,
      );
    }).toList();
  }

  bool _matchesMarketplaceCategory(String category, String selectedCategory) {
    if (selectedCategory == 'todos') return true;

    final groups = <String, List<String>>{
      'comida': [
        'comida',
        'restaurante',
        'hamburguer',
        'pizza',
        'acai',
        'brasileira',
        'doces',
        'lanches',
        'japonesa',
        'sushi',
        'marmita',
        'padaria',
      ],
      'mercado': [
        'mercado',
        'supermercado',
        'mercearia',
        'hortifruti',
        'acougue',
        'conveniencia',
      ],
      'farmacia': ['farmacia', 'drogaria', 'saude'],
      'bebidas': ['bebidas', 'adega', 'agua', 'refrigerante', 'suco'],
      'gas': ['gas', 'botijao', 'glp', 'gas de cozinha'],
      'pet': ['pet', 'petshop', 'animais', 'racao'],
      'casa': [
        'casa',
        'lar',
        'decoracao',
        'utilidades',
        'ferramentas',
        'construcao',
      ],
      'beleza': ['beleza', 'cosmeticos', 'perfumaria', 'salao', 'barbearia'],
      'presentes': ['presentes', 'flores', 'floricultura', 'cestas'],
      'lojas': [
        'loja',
        'moda',
        'roupas',
        'calcados',
        'eletronicos',
        'papelaria',
        'acessorios',
      ],
      'servicos': ['servicos', 'assistencia', 'manutencao', 'reparos'],
    };

    final keywords = groups[selectedCategory];
    if (keywords == null) return category.contains(selectedCategory);

    return keywords.any(category.contains);
  }

  List<_HomeRestaurant> _filterRestaurants(List<_HomeRestaurant> restaurants) {
    final search = _normalizeText(_searchText);
    final selectedCategory = _normalizeText(_selectedCategory);

    return restaurants.where((restaurant) {
      final name = _normalizeText(restaurant.name);
      final category = _normalizeText(restaurant.category);

      final matchesSearch =
          search.isEmpty || name.contains(search) || category.contains(search);

      final matchesCategory = _matchesMarketplaceCategory(
        category,
        selectedCategory,
      );

      return matchesSearch && matchesCategory;
    }).toList();
  }

  List<_HomeRestaurant> _sortRestaurants(List<_HomeRestaurant> source) {
    final result = List<_HomeRestaurant>.from(source);
    if (_sortMode == 'nome') {
      result.sort(
        (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
      );
    } else if (_sortMode == 'avaliacao') {
      result.sort((a, b) {
        final first = b.rating.compareTo(a.rating);
        return first != 0 ? first : a.name.compareTo(b.name);
      });
    } else if (_sortMode == 'taxa') {
      result.sort((a, b) {
        final first = a.deliveryFee.compareTo(b.deliveryFee);
        return first != 0 ? first : a.name.compareTo(b.name);
      });
    }
    return result;
  }

  void _scrollToAllRestaurants({bool clearFilters = false}) {
    if (clearFilters) _clearFilters();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final target = _allRestaurantsSectionKey.currentContext;
      if (target != null) {
        Scrollable.ensureVisible(
          target,
          duration: const Duration(milliseconds: 480),
          curve: Curves.easeInOutCubic,
          alignment: 0.08,
        );
      }
    });
  }

  Future<void> _refreshRestaurants() async {
    await FirebaseFirestore.instance.collection('restaurantes').get();
  }

  void _clearFilters() {
    _searchController.clear();

    setState(() {
      _searchText = '';
      _selectedCategory = 'Todos';
    });
  }

  void _showInformation(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: _primaryColor,
      ),
    );
  }

  Future<void> _openWhatsApp() async {
    try {
      final opened = await launchUrl(
        Uri.parse('https://wa.me/5591984080242'),
        mode: LaunchMode.externalApplication,
      );
      if (!opened && mounted) {
        _showInformation('Não foi possível abrir o WhatsApp. Tente novamente.');
      }
    } catch (_) {
      if (mounted) {
        _showInformation('Não foi possível abrir o WhatsApp. Tente novamente.');
      }
    }
  }

  void _openRestaurant(_HomeRestaurant restaurant) {
    Navigator.pushNamed(
      context,
      '/restaurante/${Uri.encodeComponent(restaurant.id)}',
      arguments: RestaurantDetailsRouteData(
        restaurantName: restaurant.name,
        imageUrl: restaurant.imageUrl,
        category: restaurant.category,
        rating: restaurant.rating,
        deliveryTime: restaurant.deliveryTime,
        deliveryFee: restaurant.deliveryFee,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final restaurantProvider = context.watch<RestaurantProvider>();
    final localRestaurants = restaurantProvider.restaurants;

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _restaurantsStream,
      builder: (context, snapshot) {
        final restaurants = snapshot.hasData
            ? _restaurantsFromSnapshot(
                snapshot.data!,
                localRestaurants,
                restaurantProvider,
              )
            : _restaurantsFromLocal(localRestaurants, restaurantProvider);

        final filteredRestaurants = _sortRestaurants(
          _filterRestaurants(restaurants),
        );
        // Destaques são uma prévia dos primeiros estabelecimentos disponíveis
        // na seleção atual. A lista abaixo continua completa.
        final featuredRestaurants = filteredRestaurants
            .where((restaurant) => restaurant.isOpen)
            .take(8)
            .toList();

        return Scaffold(
          backgroundColor: _backgroundColor,
          body: SafeArea(
            bottom: false,
            child: RefreshIndicator(
              color: _primaryColor,
              onRefresh: _refreshRestaurants,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(child: _buildHeader(restaurantProvider)),
                  SliverToBoxAdapter(child: _buildCategories()),
                  const SliverToBoxAdapter(
                    child: PromoBanner(fallback: SizedBox.shrink()),
                  ),
                  if (snapshot.hasError)
                    SliverToBoxAdapter(child: _buildFirebaseWarning()),
                  if (featuredRestaurants.isNotEmpty)
                    SliverToBoxAdapter(child: _buildFeaturedHeader()),
                  if (featuredRestaurants.isNotEmpty)
                    SliverToBoxAdapter(
                      child: _buildFeaturedCarousel(featuredRestaurants),
                    ),
                  SliverToBoxAdapter(
                    child: KeyedSubtree(
                      key: _allRestaurantsSectionKey,
                      child: _buildSectionHeader(filteredRestaurants.length),
                    ),
                  ),
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData)
                    const SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: CircularProgressIndicator(color: _accentColor),
                      ),
                    )
                  else if (filteredRestaurants.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: _buildEmptyState(),
                    )
                  else
                    _buildRestaurantList(filteredRestaurants),
                  SliverToBoxAdapter(child: _buildFooter()),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // Cabeçalho premium integrado à home, preservando a localização funcional.
  Widget _buildHeader(RestaurantProvider restaurantProvider) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final desktop = width >= 820;
        final horizontal = width < 600 ? 12.0 : 20.0;
        return Padding(
          padding: EdgeInsets.fromLTRB(horizontal, 8, horizontal, 6),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1330),
              child: Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: const Color(0xFF101113),
                  borderRadius: BorderRadius.circular(23),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.16),
                      blurRadius: 24,
                      offset: const Offset(0, 7),
                    ),
                  ],
                ),
                child: Stack(
                  children: [
                    const Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(painter: _ManeHeaderCurvePainter()),
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        width < 600 ? 9 : 15,
                        desktop ? 12 : 8,
                        width < 600 ? 9 : 15,
                        desktop ? 12 : 9,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Align(
                            alignment: Alignment.topRight,
                            child: TextButton(
                              onPressed: _openWhatsApp,
                              child: const Text(
                                'Fale com a gente',
                                style: TextStyle(
                                  color: _accentColor,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                          desktop
                              ? Row(
                                  children: [
                                    SizedBox(
                                      width: width >= 1160 ? 290 : 230,
                                      height: 97,
                                      child: _buildOfficialLogo(),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(child: _buildSearchField()),
                                    const SizedBox(width: 12),
                                    SizedBox(
                                      width: width >= 1160 ? 215 : 175,
                                      child: _buildLocationCard(
                                        restaurantProvider,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    _HeaderButton(
                                      onPressed: () => _showInformation(
                                        'As notificações do Mané Delivery aparecerão aqui.',
                                      ),
                                    ),
                                  ],
                                )
                              : Column(
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          flex: 5,
                                          child: SizedBox(
                                            height: width < 380 ? 69 : 84,
                                            child: _buildOfficialLogo(),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          flex: 4,
                                          child: _buildLocationCard(
                                            restaurantProvider,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        _HeaderButton(
                                          onPressed: () => _showInformation(
                                            'As notificações do Mané Delivery aparecerão aqui.',
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    _buildSearchField(),
                                  ],
                                ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  // Imagens oficiais, posicionadas próximas entre si sem distorcer.
  Widget _buildOfficialLogo() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final h = constraints.maxHeight;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              flex: 43,
              child: Image.asset(
                'assets/images/mane_mascote.png',
                height: h,
                alignment: Alignment.bottomRight,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.high,
                errorBuilder: (_, __, ___) => const Icon(
                  Icons.delivery_dining_rounded,
                  color: _accentColor,
                  size: 48,
                ),
              ),
            ),
            Expanded(
              flex: 57,
              child: Transform.translate(
                offset: const Offset(-5, 0),
                child: Image.asset(
                  'assets/images/mane_wordmark.png',
                  height: h * 0.90,
                  alignment: Alignment.centerLeft,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.high,
                  errorBuilder: (_, __, ___) => const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'MANÉ DELIVERY',
                      style: TextStyle(
                        color: _accentColor,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildLocationCard(RestaurantProvider restaurantProvider) {
    final hasLocation = restaurantProvider.hasCustomerLocation;
    final isLoading = restaurantProvider.isLoadingLocation;
    final locationError = restaurantProvider.locationErrorMessage;

    final title = isLoading
        ? 'LOCALIZANDO'
        : hasLocation
        ? 'ENTREGA PERTO DE VOCÊ'
        : 'LOCALIZAÇÃO';

    final subtitle = isLoading
        ? 'Aguarde um instante'
        : hasLocation
        ? 'Estabelecimentos mais próximos primeiro'
        : 'Toque para encontrar perto de você';

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: isLoading
            ? null
            : () async {
                final success = await restaurantProvider
                    .requestCustomerLocation();

                if (!mounted) {
                  return;
                }

                if (success) {
                  _showInformation(
                    'Localização ativada. Os estabelecimentos mais próximos aparecem primeiro.',
                  );
                  return;
                }

                final message = restaurantProvider.locationErrorMessage;

                if (message != null && message.isNotEmpty) {
                  _showInformation(message);
                }
              },
        borderRadius: BorderRadius.circular(16),
        child: Container(
          constraints: const BoxConstraints(minHeight: 50),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.34),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: locationError == null
                  ? Colors.white.withValues(alpha: 0.28)
                  : _vectorCoralColor.withValues(alpha: 0.72),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.10),
                blurRadius: 14,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              if (isLoading)
                const SizedBox(
                  width: 21,
                  height: 21,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: _accentColor,
                  ),
                )
              else
                Icon(
                  hasLocation
                      ? Icons.near_me_rounded
                      : Icons.location_on_rounded,
                  color: _accentColor,
                  size: 23,
                ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.72),
                        fontSize: 8.8,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.55,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12.3,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 5),
              Icon(
                hasLocation
                    ? Icons.check_circle_rounded
                    : Icons.keyboard_arrow_down_rounded,
                color: hasLocation
                    ? const Color(0xFF43D17A)
                    : Colors.white.withValues(alpha: 0.78),
                size: 19,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Barra de busca central, arredondada, sem linha externa nem sublinhado.
  Widget _buildSearchField() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 310;
        final height = compact ? 48.0 : 55.0;
        return Container(
          height: height,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(999),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.10),
                blurRadius: 14,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: TextField(
              controller: _searchController,
              onChanged: (value) => setState(() => _searchText = value),
              textInputAction: TextInputAction.search,
              style: TextStyle(
                color: _textColor,
                fontWeight: FontWeight.w600,
                fontSize: compact ? 12 : 14,
              ),
              decoration: InputDecoration(
                hintText: compact
                    ? 'Buscar lojas e produtos...'
                    : 'Buscar restaurantes, produtos...',
                hintMaxLines: 1,
                hintStyle: TextStyle(
                  color: const Color(0xFF9399A0),
                  fontSize: compact ? 12 : 14,
                ),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  color: Color(0xFF15191D),
                  size: 26,
                ),
                suffixIcon: _searchText.isNotEmpty
                    ? IconButton(
                        tooltip: 'Limpar busca',
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchText = '');
                        },
                        icon: const Icon(Icons.close_rounded),
                      )
                    : IconButton(
                        tooltip: 'Filtrar categorias',
                        onPressed: _showCategoryFilterSheet,
                        icon: const Icon(
                          Icons.tune_rounded,
                          color: Color(0xFF222529),
                          size: 20,
                        ),
                      ),
                filled: true,
                fillColor: Colors.white,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ),
        );
      },
    );
  }

  // Filtro de categorias: mesmas ilustrações premium do carrossel.
  void _showCategoryFilterSheet() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.77,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Todas as categorias',
                  style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Escolha o que deseja encontrar',
                  style: TextStyle(color: _mutedColor, fontSize: 13),
                ),
                const SizedBox(height: 18),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final largura = constraints.maxWidth;
                    final colunas = largura < 340
                        ? 3
                        : largura < 700
                        ? 4
                        : 7;
                    final tamanho = (largura - (colunas - 1) * 8) / colunas;
                    return Wrap(
                      spacing: 8,
                      runSpacing: 12,
                      children: _categories.map((categoria) {
                        return _PremiumCategoryButton(
                          key: ValueKey('filtro_${categoria.name}'),
                          name: categoria.name,
                          icon: categoria.icon,
                          color: categoria.color,
                          width: tamanho,
                          selected: _selectedCategory == categoria.name,
                          onTap: () {
                            setState(() => _selectedCategory = categoria.name);
                            Navigator.pop(sheetContext);
                          },
                        );
                      }).toList(),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Categorias 3D no mesmo formato da referência: sem cards nem título extra.
  // "Todos" permanece fixo; as demais categorias deslizam horizontalmente.
  Widget _buildCategories() {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1280),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(0, 10, 0, 7),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final categoryWidth = width < 360
                  ? 68.0
                  : width < 680
                  ? 77.0
                  : 87.0;
              return SizedBox(
                height: 107,
                child: Row(
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(left: 14, right: 3),
                      child: _PremiumCategoryButton(
                        key: const ValueKey('categoria_todos_fixa'),
                        width: categoryWidth,
                        name: 'Todos',
                        icon: Icons.dashboard_customize_rounded,
                        color: _primaryColor,
                        selected: _selectedCategory == 'Todos',
                        onTap: _clearFilters,
                      ),
                    ),
                    Expanded(
                      child: ScrollConfiguration(
                        behavior: ScrollConfiguration.of(context).copyWith(
                          dragDevices: {
                            PointerDeviceKind.touch,
                            PointerDeviceKind.mouse,
                            PointerDeviceKind.stylus,
                            PointerDeviceKind.trackpad,
                          },
                        ),
                        child: ListView.separated(
                          key: const PageStorageKey<String>(
                            'mane_delivery_carrossel_categorias',
                          ),
                          primary: false,
                          scrollDirection: Axis.horizontal,
                          physics: const BouncingScrollPhysics(),
                          padding: const EdgeInsets.only(right: 16),
                          itemCount: _categories.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 4),
                          itemBuilder: (context, index) {
                            final category = _categories[index];
                            return _PremiumCategoryButton(
                              key: ValueKey('carrossel_${category.name}'),
                              width: categoryWidth,
                              name: category.name,
                              icon: category.icon,
                              color: category.color,
                              selected: _selectedCategory == category.name,
                              onTap: () => setState(() {
                                _selectedCategory =
                                    _selectedCategory == category.name
                                    ? 'Todos'
                                    : category.name;
                              }),
                            );
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildFirebaseWarning() {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1280),
        child: Container(
          margin: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: _surfaceSoftColor,
            borderRadius: BorderRadius.circular(15),
            border: Border.all(
              color: _vectorCoralColor.withValues(alpha: 0.35),
            ),
          ),
          child: const Row(
            children: [
              Icon(Icons.cloud_off_rounded, color: _vectorCoralColor, size: 21),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Não foi possível atualizar os estabelecimentos. Exibindo os dados salvos.',
                  style: TextStyle(
                    color: _textColor,
                    fontSize: 12,
                    height: 1.35,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(int restaurantCount) {
    final filtersActive =
        _selectedCategory != 'Todos' || _searchText.trim().isNotEmpty;
    final countLabel = restaurantCount == 1
        ? '1 estabelecimento encontrado'
        : '$restaurantCount estabelecimentos encontrados';
    final filterLabel = _selectedCategory == 'Todos'
        ? countLabel
        : '$_selectedCategory • $countLabel';

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1280),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 28, 18, 14),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 650;
              final sectionTitle = Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.restaurant_rounded,
                    color: _textColor,
                    size: 28,
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      'Todos os restaurantes',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: _textColor,
                        fontSize: compact ? 18 : 23,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.5,
                      ),
                    ),
                  ),
                ],
              );
              final sortMenu = PopupMenuButton<String>(
                tooltip: 'Ordenar restaurantes',
                initialValue: _sortMode,
                onSelected: (sortMode) => setState(() => _sortMode = sortMode),
                itemBuilder: (context) => const [
                  PopupMenuItem(
                    value: 'relevancia',
                    child: Text('Mais relevantes'),
                  ),
                  PopupMenuItem(
                    value: 'avaliacao',
                    child: Text('Melhores avaliações'),
                  ),
                  PopupMenuItem(value: 'taxa', child: Text('Menor taxa')),
                  PopupMenuItem(value: 'nome', child: Text('Ordem alfabética')),
                ],
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(40),
                    border: Border.all(color: _borderColor),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.045),
                        blurRadius: 14,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _sortMode == 'nome'
                            ? 'A-Z'
                            : _sortMode == 'avaliacao'
                            ? 'Avaliação'
                            : _sortMode == 'taxa'
                            ? 'Menor taxa'
                            : 'Mais relevantes',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(width: 5),
                      const Icon(Icons.keyboard_arrow_down_rounded, size: 17),
                    ],
                  ),
                ),
              );
              final infoRow = Row(
                children: [
                  Expanded(
                    child: Text(
                      filterLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: _mutedColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (filtersActive)
                    TextButton(
                      onPressed: _clearFilters,
                      child: const Text(
                        'Limpar filtros',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                ],
              );
              if (compact) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    sectionTitle,
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        Expanded(child: infoRow),
                        const SizedBox(width: 5),
                        sortMenu,
                      ],
                    ),
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        sectionTitle,
                        const SizedBox(height: 5),
                        infoRow,
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  sortMenu,
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildFeaturedHeader() {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1280),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 22, 18, 4),
          child: Row(
            children: [
              const Icon(Icons.star_rounded, color: _accentColor, size: 29),
              const SizedBox(width: 7),
              const Expanded(
                child: Text(
                  'Restaurantes em destaque',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w900,
                    color: _textColor,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: () => _scrollToAllRestaurants(clearFilters: true),
                style: TextButton.styleFrom(
                  foregroundColor: _textColor,
                  backgroundColor: _surfaceSoftColor,
                  shape: const StadiumBorder(),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                ),
                icon: const Icon(Icons.chevron_right_rounded, size: 18),
                label: const Text(
                  'Ver todos',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Quatro cartões inteiros em uma tela de ~1024 px.
  // No celular, continuam compactos e podem ser arrastados.
  Widget _buildFeaturedCarousel(List<_HomeRestaurant> restaurants) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1280),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final mobile = width < 600;
            final double tileWidth;
            if (width >= 900) {
              tileWidth = (width - 36 - 3 * 12) / 4;
            } else if (width >= 600) {
              tileWidth = (width - 36 - 2 * 12) / 3;
            } else {
              final proposed = (width - 36 - 10) / 2.05;
              tileWidth = proposed < 143 ? 143.0 : proposed;
            }
            return SizedBox(
              height: mobile ? 224 : 249,
              child: ScrollConfiguration(
                behavior: ScrollConfiguration.of(context).copyWith(
                  dragDevices: {
                    PointerDeviceKind.touch,
                    PointerDeviceKind.mouse,
                    PointerDeviceKind.stylus,
                    PointerDeviceKind.trackpad,
                  },
                ),
                child: ListView.separated(
                  key: const PageStorageKey<String>('destaques_restaurantes'),
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 13),
                  itemCount: restaurants.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 12),
                  itemBuilder: (context, index) {
                    final restaurant = restaurants[index];
                    return SizedBox(
                      width: tileWidth,
                      child: _RestaurantHighlightCard(
                        key: ValueKey('destaque_${restaurant.id}'),
                        restaurant: restaurant,
                        onTap: () => _openRestaurant(restaurant),
                      ),
                    );
                  },
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  // Lista completa: obedece à categoria e ao texto da pesquisa.
  // Os estabelecimentos aqui obedecem ao filtro da categoria selecionada.
  Widget _buildRestaurantList(List<_HomeRestaurant> restaurants) {
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.crossAxisExtent;
        final side = width > 1280 ? (width - 1280) / 2 + 18 : 18.0;
        return SliverPadding(
          padding: EdgeInsets.fromLTRB(side, 2, side, 38),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate((context, index) {
              final restaurant = restaurants[index];
              return _RestaurantListItem(
                key: ValueKey('lista_${restaurant.id}'),
                restaurant: restaurant,
                onTap: () => _openRestaurant(restaurant),
              );
            }, childCount: restaurants.length),
          ),
        );
      },
    );
  }

  Widget _buildFooter() {
    final currentYear = DateTime.now().year;
    final bottomSafeArea = MediaQuery.of(context).padding.bottom;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(16, 14, 16, 14 + bottomSafeArea),
      decoration: const BoxDecoration(
        color: Color(0xFF03090E),
        border: Border(top: BorderSide(color: Color(0xFF16232B))),
      ),
      child: Text(
        '© $currentYear Mané Delivery  •  Paidegua Labs  •  (91) 98408-0242',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: Color(0xFF708087),
          fontSize: 9.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(30),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: _surfaceColor,
                shape: BoxShape.circle,
                border: Border.all(color: _accentColor.withValues(alpha: 0.28)),
              ),
              child: const Icon(
                Icons.search_off_rounded,
                color: _accentColor,
                size: 43,
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'Nenhum estabelecimento encontrado',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _textColor,
                fontSize: 20,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Tente outro nome, produto ou escolha uma categoria diferente.',
              textAlign: TextAlign.center,
              style: TextStyle(color: _mutedColor, fontSize: 13),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _clearFilters,
              style: FilledButton.styleFrom(
                backgroundColor: _accentColor,
                foregroundColor: const Color(0xFF111820),
              ),
              icon: const Icon(Icons.refresh_rounded),
              label: const Text(
                'Limpar filtros',
                style: TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeaderButton extends StatelessWidget {
  final VoidCallback onPressed;

  const _HeaderButton({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.34),
      shape: const CircleBorder(),
      child: InkWell(
        onTap: onPressed,
        customBorder: const CircleBorder(),
        child: Container(
          width: 45,
          height: 45,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white.withValues(alpha: 0.28)),
          ),
          child: Stack(
            children: [
              const Center(
                child: Icon(
                  Icons.notifications_none_rounded,
                  color: Colors.white,
                  size: 24,
                ),
              ),
              Positioned(
                top: 7,
                right: 8,
                child: Container(
                  width: 9,
                  height: 9,
                  decoration: const BoxDecoration(
                    color: _accentColor,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// Ilustrações vetoriais coloridas, exibidas sem cartões ou molduras.
// Sem dependências ou arquivos adicionais de imagem.
// Categorias sem cards: apenas a ilustração flutuante e o nome abaixo.
// A área de toque é maior que o desenho para facilitar o uso no celular.
class _PremiumCategoryButton extends StatefulWidget {
  final String name;
  final IconData icon;
  final Color color;
  final double width;
  final bool selected;
  final VoidCallback onTap;

  const _PremiumCategoryButton({
    super.key,
    required this.name,
    required this.icon,
    required this.color,
    required this.width,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_PremiumCategoryButton> createState() => _PremiumCategoryButtonState();
}

class _PremiumCategoryButtonState extends State<_PremiumCategoryButton> {
  bool _pressed = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final isActive = widget.selected;
    final isHighlighted = _hovered || isActive;
    // Imagens 3D do sprite único; tamanho comedido em telas pequenas.
    final iconSize = widget.width < 77 ? 53.0 : 60.0;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: Semantics(
        button: true,
        selected: isActive,
        label: 'Categoria ${widget.name}',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _pressed = true),
          onTapCancel: () => setState(() => _pressed = false),
          onTapUp: (_) => setState(() => _pressed = false),
          onTap: widget.onTap,
          child: SizedBox(
            width: widget.width,
            height: 103,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.start,
              children: [
                SizedBox(
                  height: 72,
                  child: Center(
                    child: AnimatedScale(
                      duration: const Duration(milliseconds: 160),
                      curve: Curves.easeOutCubic,
                      scale: _pressed ? 0.89 : (_hovered ? 1.06 : 1),
                      child: _Category3dIcon(
                        category: widget.name,
                        size: iconSize,
                        fallbackIcon: widget.icon,
                        fallbackColor: widget.color,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  widget.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: isHighlighted ? _textColor : const Color(0xFF4A4A4A),
                    fontSize: widget.width < 77 ? 10.4 : 11.2,
                    fontWeight: isActive ? FontWeight.w900 : FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 5),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: isActive ? 18 : 0,
                  height: 3,
                  decoration: BoxDecoration(
                    color: _accentColor,
                    borderRadius: BorderRadius.circular(50),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// Ícones 3D da home: uma única imagem 4x3, agora com recortes re-centralizados.
// O Stack posiciona o sprite dentro de uma janela fixa e evita cortes indevidos
// em telas pequenas. Nenhum card ou emoji é desenhado aqui.
class _Category3dIcon extends StatelessWidget {
  final String category;
  final double size;
  final IconData fallbackIcon;
  final Color fallbackColor;

  const _Category3dIcon({
    required this.category,
    required this.size,
    required this.fallbackIcon,
    required this.fallbackColor,
  });

  static const Map<String, int> _cellByCategory = {
    'Todos': 0,
    'Comida': 1,
    'Bebidas': 2,
    'Mercado': 3,
    'Farmácia': 4,
    'Gás': 5,
    'Lojas': 6,
    'Pet': 7,
    'Presentes': 8,
    'Serviços': 9,
    'Beleza': 10,
    'Casa': 11,
  };

  @override
  Widget build(BuildContext context) {
    final index = _cellByCategory[category];
    if (index == null) {
      return SizedBox(
        width: size,
        height: size,
        child: Icon(fallbackIcon, size: size * 0.75, color: fallbackColor),
      );
    }

    final column = index % 4;
    final row = index ~/ 4;
    return SizedBox(
      width: size,
      height: size,
      child: ClipRect(
        child: Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            Positioned(
              left: -column * size,
              top: -row * size,
              width: size * 4,
              height: size * 3,
              child: Image.asset(
                'assets/images/mane_categorias_3d_v2.png',
                fit: BoxFit.fill,
                filterQuality: FilterQuality.high,
                gaplessPlayback: true,
                errorBuilder: (context, error, stackTrace) {
                  // Mostra um ícone simples no lugar exato, se o PNG não existir.
                  return SizedBox(
                    width: size * 4,
                    height: size * 3,
                    child: Stack(
                      children: [
                        Positioned(
                          left: column * size,
                          top: row * size,
                          width: size,
                          height: size,
                          child: Icon(
                            fallbackIcon,
                            color: fallbackColor,
                            size: size * 0.75,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Destaque compacto: foto, logo redonda, nome, nota real, tempo e taxa.
class _RestaurantHighlightCard extends StatefulWidget {
  final _HomeRestaurant restaurant;
  final VoidCallback onTap;
  const _RestaurantHighlightCard({
    super.key,
    required this.restaurant,
    required this.onTap,
  });

  @override
  State<_RestaurantHighlightCard> createState() =>
      _RestaurantHighlightCardState();
}

class _RestaurantHighlightCardState extends State<_RestaurantHighlightCard> {
  bool _hovered = false;
  bool _favoriteThisSession = false;

  @override
  Widget build(BuildContext context) {
    final restaurant = widget.restaurant;
    final cover = restaurant.coverUrl.isNotEmpty
        ? restaurant.coverUrl
        : restaurant.imageUrl;
    final fee = _deliveryLabel(restaurant.deliveryFee);
    return MouseRegion(
      cursor: restaurant.isOpen
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedScale(
        scale: _hovered ? 1.015 : 1,
        duration: const Duration(milliseconds: 170),
        child: Material(
          color: Colors.white,
          elevation: _hovered ? 5 : 1.4,
          shadowColor: Colors.black.withValues(alpha: 0.13),
          borderRadius: BorderRadius.circular(17),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: restaurant.isOpen ? widget.onTap : null,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final narrow = constraints.maxWidth < 185;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: narrow ? 104 : 126,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          _RestaurantPhoto(
                            url: cover,
                            fallbackUrl: restaurant.imageUrl,
                            radius: 0,
                          ),
                          if (!restaurant.isOpen)
                            ColoredBox(
                              color: Colors.black.withValues(alpha: 0.35),
                            ),
                          Positioned(
                            bottom: 5,
                            left: 7,
                            child: _RestaurantAvatar(
                              url: restaurant.imageUrl,
                              fallbackUrl: restaurant.coverUrl,
                              diameter: narrow ? 48 : 59,
                              borderWidth: 3,
                            ),
                          ),
                          if (!restaurant.isOpen)
                            const Positioned(
                              right: 7,
                              bottom: 7,
                              child: Text(
                                'Fechado',
                                style: TextStyle(
                                  backgroundColor: _primaryColor,
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 10,
                                ),
                              ),
                            ),
                          Positioned(
                            top: 6,
                            right: 6,
                            child: Material(
                              color: Colors.white,
                              shape: const CircleBorder(),
                              child: InkWell(
                                customBorder: const CircleBorder(),
                                onTap: () {
                                  setState(
                                    () => _favoriteThisSession =
                                        !_favoriteThisSession,
                                  );
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        _favoriteThisSession
                                            ? 'Marcado como favorito nesta sessão.'
                                            : 'Removido dos favoritos desta sessão.',
                                      ),
                                      duration: const Duration(seconds: 2),
                                      behavior: SnackBarBehavior.floating,
                                    ),
                                  );
                                },
                                child: SizedBox(
                                  width: narrow ? 29 : 33,
                                  height: narrow ? 29 : 33,
                                  child: Icon(
                                    _favoriteThisSession
                                        ? Icons.favorite_rounded
                                        : Icons.favorite_border_rounded,
                                    color: _favoriteThisSession
                                        ? Colors.redAccent
                                        : _textColor,
                                    size: narrow ? 18 : 20,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          narrow ? 9 : 11,
                          6,
                          narrow ? 9 : 11,
                          9,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    restaurant.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: narrow ? 12 : 14,
                                      fontWeight: FontWeight.w900,
                                      color: _textColor,
                                    ),
                                  ),
                                ),
                                if (restaurant.rating > 0) ...[
                                  const SizedBox(width: 3),
                                  Icon(
                                    Icons.star_rounded,
                                    color: _accentColor,
                                    size: narrow ? 14 : 16,
                                  ),
                                  Text(
                                    restaurant.rating.toStringAsFixed(1),
                                    style: TextStyle(
                                      fontSize: narrow ? 10 : 11,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              restaurant.category,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: narrow ? 10 : 11,
                                color: _mutedColor,
                              ),
                            ),
                            const Spacer(),
                            Row(
                              children: [
                                Icon(
                                  Icons.access_time_rounded,
                                  size: narrow ? 12 : 14,
                                  color: _textColor,
                                ),
                                const SizedBox(width: 3),
                                Expanded(
                                  child: Text(
                                    restaurant.deliveryTime,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: narrow ? 9 : 10.5,
                                      color: _textColor,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Icon(
                                  Icons.delivery_dining_rounded,
                                  size: narrow ? 12 : 15,
                                  color: _textColor,
                                ),
                                const SizedBox(width: 3),
                                Flexible(
                                  child: Text(
                                    fee,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: narrow ? 9 : 10.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

// Uma única forma de renderizar foto/placeholder, reutilizada nos dois tipos de card.
class _RestaurantPhoto extends StatelessWidget {
  final String url;
  final String fallbackUrl;
  final double radius;

  const _RestaurantPhoto({
    required this.url,
    this.fallbackUrl = '',
    this.radius = 14,
  });

  Widget _placeholder() => const ColoredBox(
    color: Color(0xFFF4F4F4),
    child: Center(
      child: Icon(Icons.storefront_rounded, color: _accentColor, size: 30),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final primary = url.trim();
    final alternative = fallbackUrl.trim();

    return LayoutBuilder(
      builder: (context, constraints) {
        final pixels = imageDecodeWidth(
          constraints.maxWidth,
          MediaQuery.devicePixelRatioOf(context),
          maximumWidth: 1000,
        );
        Widget load(String candidate, {bool allowFallback = true}) {
          if (candidate.isEmpty) return _placeholder();
          return Image.network(
            productImageUrl(candidate, maximumWidth: pixels),
            cacheWidth: pixels,
            filterQuality: FilterQuality.medium,
            fit: BoxFit.cover,
            width: double.infinity,
            height: double.infinity,
            errorBuilder: (context, error, stackTrace) {
              if (allowFallback &&
                  alternative.isNotEmpty &&
                  alternative != candidate) {
                return load(alternative, allowFallback: false);
              }
              return _placeholder();
            },
          );
        }

        return ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: load(primary.isNotEmpty ? primary : alternative),
        );
      },
    );
  }
}

class _RestaurantAvatar extends StatelessWidget {
  final String url;
  final String fallbackUrl;
  final double diameter;
  final double borderWidth;

  const _RestaurantAvatar({
    required this.url,
    this.fallbackUrl = '',
    required this.diameter,
    this.borderWidth = 2.5,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: diameter,
      height: diameter,
      padding: EdgeInsets.all(borderWidth),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white,
        border: Border.all(color: Colors.white, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.16),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipOval(
        child: _RestaurantPhoto(url: url, fallbackUrl: fallbackUrl, radius: 0),
      ),
    );
  }
}

String _deliveryLabel(double fee) =>
    fee <= 0 ? 'Grátis' : 'R\$ ${fee.toStringAsFixed(2).replaceAll('.', ',')}';

class _RestaurantListItem extends StatefulWidget {
  final _HomeRestaurant restaurant;
  final VoidCallback onTap;
  const _RestaurantListItem({
    super.key,
    required this.restaurant,
    required this.onTap,
  });

  @override
  State<_RestaurantListItem> createState() => _RestaurantListItemState();
}

class _RestaurantListItemState extends State<_RestaurantListItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final r = widget.restaurant;
    return MouseRegion(
      cursor: r.isOpen ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 170),
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(21),
          border: Border.all(
            color: _hovered
                ? _accentColor.withValues(alpha: 0.60)
                : const Color(0xFFF1F1F1),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: _hovered ? 0.085 : 0.025),
              blurRadius: _hovered ? 20 : 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(21),
          child: InkWell(
            borderRadius: BorderRadius.circular(21),
            onTap: r.isOpen ? widget.onTap : null,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                final narrow = width < 590;
                final wide = width >= 860;
                final avatarSize = narrow ? (width < 350 ? 64.0 : 76.0) : 92.0;

                final metadata = Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: narrow ? 7 : 14,
                  runSpacing: 5,
                  children: [
                    if (r.rating > 0)
                      _RestaurantFact(
                        icon: Icons.star_rounded,
                        text: r.rating.toStringAsFixed(1),
                        color: _accentColor,
                        compact: narrow,
                      ),
                    _RestaurantFact(
                      icon: Icons.access_time_rounded,
                      text: r.deliveryTime,
                      compact: narrow,
                    ),
                    _RestaurantFact(
                      icon: Icons.delivery_dining_rounded,
                      text: _deliveryLabel(r.deliveryFee),
                      compact: narrow,
                    ),
                  ],
                );

                return Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: narrow ? 12 : 18,
                    vertical: narrow ? 12 : 14,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      _RestaurantAvatar(
                        url: r.imageUrl,
                        fallbackUrl: r.coverUrl,
                        diameter: avatarSize,
                      ),
                      SizedBox(width: narrow ? 12 : 19),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              r.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: narrow ? 15 : 19,
                                color: _textColor,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              r.category,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: _mutedColor,
                                fontSize: narrow ? 11.5 : 13,
                              ),
                            ),
                            if (!r.isOpen) ...[
                              const SizedBox(height: 3),
                              const Text(
                                'Fechado',
                                style: TextStyle(
                                  color: Color(0xFFB04A4A),
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                            const SizedBox(height: 8),
                            if (!wide) metadata,
                          ],
                        ),
                      ),
                      if (wide) ...[const SizedBox(width: 15), metadata],
                      SizedBox(width: narrow ? 4 : 12),
                      Icon(
                        Icons.chevron_right_rounded,
                        color: r.isOpen ? _textColor : _mutedColor,
                        size: narrow ? 20 : 25,
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _RestaurantFact extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;
  final bool compact;
  const _RestaurantFact({
    required this.icon,
    required this.text,
    this.color = _textColor,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: compact ? 13 : 17, color: color),
        const SizedBox(width: 3),
        Text(
          text,
          style: TextStyle(
            fontSize: compact ? 9.5 : 12,
            fontWeight: FontWeight.w700,
            color: _textColor,
          ),
        ),
      ],
    );
  }
}

class _HomeRestaurant {
  final String id;
  final String name;
  final String imageUrl;
  final String coverUrl;
  final String category;
  final double rating;
  final String deliveryTime;
  final double deliveryFee;
  final double minimumOrder;
  final bool isOpen;
  final double? distanceKm;
  final String? distanceText;
  final bool? insideDeliveryRadius;

  const _HomeRestaurant({
    required this.id,
    required this.name,
    required this.imageUrl,
    this.coverUrl = '',
    required this.category,
    required this.rating,
    required this.deliveryTime,
    required this.deliveryFee,
    required this.minimumOrder,
    required this.isOpen,
    this.distanceKm,
    this.distanceText,
    this.insideDeliveryRadius,
  });
}

class _CategoryItem {
  final String name;
  final IconData icon;
  final Color color;

  const _CategoryItem({
    required this.name,
    required this.icon,
    required this.color,
  });
}

// Curvas discretas no fundo, como na referência do cabeçalho preto.
class _ManeHeaderCurvePainter extends CustomPainter {
  const _ManeHeaderCurvePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final glow = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.55, -0.75),
        radius: 1.3,
        colors: [Colors.white.withValues(alpha: 0.075), Colors.transparent],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, glow);

    final path = Path()
      ..moveTo(size.width * 0.24, 0)
      ..quadraticBezierTo(
        size.width * 0.53,
        size.height * 0.47,
        size.width * 0.88,
        0,
      )
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height * 0.10)
      ..quadraticBezierTo(
        size.width * 0.65,
        size.height * 0.64,
        size.width * 0.24,
        0,
      )
      ..close();
    canvas.drawPath(
      path,
      Paint()..color = Colors.white.withValues(alpha: 0.025),
    );
  }

  @override
  bool shouldRepaint(covariant _ManeHeaderCurvePainter oldDelegate) => false;
}

/// Carrossel da Home com a proporção ORIGINAL dos banners (1600x500).
/// Usa BoxFit.contain para nunca cortar texto, logos ou fotos no celular.
/// A lista está na ordem aprovada pelo Mané Delivery.
