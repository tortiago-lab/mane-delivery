import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/restaurant.dart';
import '../../providers/restaurant_provider.dart';
import '../restaurant/restaurant_details_screen.dart';

// Identidade visual premium do Mané Delivery.
const Color _primaryColor = Color(0xFF1C1C1C);
const Color _accentColor = Color(0xFFFFC400);
const Color _backgroundColor = Color(0xFFFFFFFF);
const Color _surfaceColor = Colors.white;
const Color _surfaceSoftColor = Color(0xFFF7F7F7);
const Color _textColor = Color(0xFF1B1B1B);
const Color _mutedColor = Color(0xFF74777C);
const Color _borderColor = Color(0xFFE8E8E8);
const Color _successColor = Color(0xFF43C77A);

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _searchController = TextEditingController();

  String _selectedCategory = 'Todos';

  @override
  void initState() {
    super.initState();
    _searchController.addListener(_updateSearch);
  }

  @override
  void dispose() {
    _searchController.removeListener(_updateSearch);
    _searchController.dispose();
    super.dispose();
  }

  void _updateSearch() {
    if (mounted) setState(() {});
  }

  String _normalize(String value) {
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

  List<String> _categories(List<Restaurant> restaurants) {
    final categories = restaurants
        .map((restaurant) => restaurant.category.trim())
        .where((category) => category.isNotEmpty)
        .toSet()
        .toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

    return ['Todos', ...categories];
  }

  List<Restaurant> _filteredRestaurants(List<Restaurant> restaurants) {
    final query = _normalize(_searchController.text);
    final selected = _normalize(_selectedCategory);

    final filtered = restaurants.where((restaurant) {
      final name = _normalize(restaurant.name);
      final category = _normalize(restaurant.category);

      final matchesCategory = selected == 'todos' || category == selected;
      final matchesSearch =
          query.isEmpty || name.contains(query) || category.contains(query);

      return restaurant.active && matchesCategory && matchesSearch;
    }).toList();

    filtered.sort((first, second) {
      if (first.isOpen != second.isOpen) {
        return first.isOpen ? -1 : 1;
      }
      return first.name.toLowerCase().compareTo(second.name.toLowerCase());
    });

    return filtered;
  }

  void _clearSearch() {
    _searchController.clear();
  }

  void _clearFilters() {
    _searchController.clear();
    setState(() {
      _selectedCategory = 'Todos';
    });
  }

  void _openRestaurant(Restaurant restaurant) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (context) {
          return RestaurantDetailsScreen(
            restaurantId: restaurant.id,
            restaurantName: restaurant.name,
            imageUrl: restaurant.image,
            category: restaurant.category,
            rating: restaurant.rating,
            deliveryTime: restaurant.deliveryTime,
            deliveryFee: restaurant.deliveryFee,
          );
        },
      ),
    );
  }

  String _price(double value) {
    return 'R\$ ${value.toStringAsFixed(2).replaceAll('.', ',')}';
  }

  @override
  Widget build(BuildContext context) {
    final restaurantProvider = context.watch<RestaurantProvider>();
    final restaurants = restaurantProvider.restaurants;
    final categories = _categories(restaurants);

    if (!categories.contains(_selectedCategory)) {
      _selectedCategory = 'Todos';
    }

    final filteredRestaurants = _filteredRestaurants(restaurants);

    return Scaffold(
      backgroundColor: _backgroundColor,
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          slivers: [
            SliverToBoxAdapter(child: _buildHeader()),
            SliverToBoxAdapter(child: _buildSearchArea()),
            SliverToBoxAdapter(child: _buildCategoryList(categories)),
            SliverToBoxAdapter(
              child: _buildResultHeader(filteredRestaurants.length),
            ),
            if (filteredRestaurants.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _buildEmptyState(),
              )
            else
              _buildRestaurantGrid(filteredRestaurants),
            const SliverToBoxAdapter(child: SizedBox(height: 110)),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: _accentColor,
              borderRadius: BorderRadius.circular(16),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x33FFC400),
                  blurRadius: 16,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: const Icon(
              Icons.manage_search_rounded,
              color: Color(0xFF05090D),
              size: 27,
            ),
          ),
          const SizedBox(width: 13),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Buscar',
                  style: TextStyle(
                    color: _textColor,
                    fontSize: 26,
                    height: 1,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.7,
                  ),
                ),
                SizedBox(height: 5),
                Text(
                  'Encontre seu próximo pedido favorito',
                  style: TextStyle(
                    color: _mutedColor,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: _surfaceSoftColor,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _borderColor),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.bolt_rounded, color: _accentColor, size: 17),
                SizedBox(width: 4),
                Text(
                  'Floripa',
                  style: TextStyle(
                    color: _textColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchArea() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(19),
          boxShadow: const [
            BoxShadow(
              color: Color(0x14000000),
              blurRadius: 18,
              offset: Offset(0, 7),
            ),
          ],
        ),
        child: TextField(
          controller: _searchController,
          textInputAction: TextInputAction.search,
          cursorColor: _primaryColor,
          style: const TextStyle(
            color: Color(0xFF172026),
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
          decoration: InputDecoration(
            hintText: 'Restaurante, comida ou categoria',
            hintStyle: const TextStyle(
              color: Color(0xFF7C8B92),
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
            ),
            prefixIcon: const Icon(
              Icons.search_rounded,
              color: Color(0xFF1C1C1C),
              size: 25,
            ),
            suffixIcon: _searchController.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Limpar busca',
                    onPressed: _clearSearch,
                    icon: const Icon(
                      Icons.close_rounded,
                      color: Color(0xFF64757C),
                    ),
                  ),
            filled: true,
            fillColor: Colors.white,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 16,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(19),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(19),
              borderSide: const BorderSide(color: _accentColor, width: 1.8),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCategoryList(List<String> categories) {
    return SizedBox(
      height: 57,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: categories.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final category = categories[index];
          final selected = category == _selectedCategory;

          return _CategoryChip(
            label: category,
            selected: selected,
            onSelected: () {
              setState(() {
                _selectedCategory = category;
              });
            },
          );
        },
      ),
    );
  }

  Widget _buildResultHeader(int resultCount) {
    final filtersActive =
        _selectedCategory != 'Todos' ||
        _searchController.text.trim().isNotEmpty;

    return Padding(
      padding: const EdgeInsets.fromLTRB(19, 13, 15, 12),
      child: Row(
        children: [
          const Expanded(
            child: Text(
              'Resultados',
              style: TextStyle(
                color: _textColor,
                fontSize: 20,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.4,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: _surfaceSoftColor,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _borderColor),
            ),
            child: Text(
              '$resultCount',
              style: const TextStyle(
                color: _accentColor,
                fontSize: 12,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          if (filtersActive) ...[
            const SizedBox(width: 6),
            IconButton(
              tooltip: 'Limpar filtros',
              onPressed: _clearFilters,
              style: IconButton.styleFrom(
                backgroundColor: _surfaceSoftColor,
                foregroundColor: _mutedColor,
                side: const BorderSide(color: _borderColor),
              ),
              icon: const Icon(Icons.filter_alt_off_rounded, size: 19),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRestaurantGrid(List<Restaurant> restaurants) {
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverLayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.crossAxisExtent;
          final columns = width >= 1040
              ? 3
              : width >= 680
              ? 2
              : 1;

          return SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: columns == 1 ? 2.05 : 1.34,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                final restaurant = restaurants[index];
                return _RestaurantSearchCard(
                  restaurant: restaurant,
                  priceFormatter: _price,
                  onTap: () => _openRestaurant(restaurant),
                );
              },
              childCount: restaurants.length,
            ),
          );
        },
      ),
    );
  }

  Widget _buildEmptyState() {
    final hasFilters =
        _selectedCategory != 'Todos' ||
        _searchController.text.trim().isNotEmpty;

    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(30, 30, 30, 120),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                color: _surfaceColor,
                shape: BoxShape.circle,
                border: Border.all(color: _borderColor),
              ),
              child: const Icon(
                Icons.search_off_rounded,
                color: _accentColor,
                size: 49,
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'Nada por aqui ainda',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _textColor,
                fontSize: 21,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Tente outro nome ou escolha uma categoria diferente.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _mutedColor,
                fontSize: 14,
                height: 1.4,
              ),
            ),
            if (hasFilters) ...[
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: _clearFilters,
                style: FilledButton.styleFrom(
                  backgroundColor: _accentColor,
                  foregroundColor: const Color(0xFF1C1C1C),
                  minimumSize: const Size(0, 50),
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text(
                  'Limpar filtros',
                  style: TextStyle(fontWeight: FontWeight.w900),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onSelected;

  const _CategoryChip({
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: 'Categoria $label',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onSelected,
          borderRadius: BorderRadius.circular(15),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: selected ? _accentColor : _surfaceSoftColor,
              borderRadius: BorderRadius.circular(15),
              border: Border.all(
                color: selected ? _accentColor : _borderColor,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (selected) ...[
                  const Icon(
                    Icons.check_rounded,
                    color: Color(0xFF05090D),
                    size: 16,
                  ),
                  const SizedBox(width: 5),
                ],
                Text(
                  label,
                  style: TextStyle(
                    color: selected
                        ? const Color(0xFF1C1C1C)
                        : _textColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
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

class _RestaurantSearchCard extends StatefulWidget {
  final Restaurant restaurant;
  final String Function(double value) priceFormatter;
  final VoidCallback onTap;

  const _RestaurantSearchCard({
    required this.restaurant,
    required this.priceFormatter,
    required this.onTap,
  });

  @override
  State<_RestaurantSearchCard> createState() => _RestaurantSearchCardState();
}

class _RestaurantSearchCardState extends State<_RestaurantSearchCard> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final restaurant = widget.restaurant;

    return Semantics(
      button: restaurant.isOpen,
      label: restaurant.name,
      child: MouseRegion(
        cursor: restaurant.isOpen
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onEnter: (_) {
          if (restaurant.isOpen) setState(() => _hovered = true);
        },
        onExit: (_) {
          setState(() {
            _hovered = false;
            _pressed = false;
          });
        },
        child: GestureDetector(
          onTapDown: restaurant.isOpen
              ? (_) => setState(() => _pressed = true)
              : null,
          onTapCancel: restaurant.isOpen
              ? () => setState(() => _pressed = false)
              : null,
          onTapUp: restaurant.isOpen
              ? (_) {
                  setState(() => _pressed = false);
                  widget.onTap();
                }
              : null,
          child: AnimatedScale(
            duration: const Duration(milliseconds: 140),
            scale: _pressed ? 0.985 : 1,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              transform: Matrix4.translationValues(0, _hovered ? -3 : 0, 0),
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: _surfaceColor,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: _hovered
                      ? _accentColor.withValues(alpha: 0.55)
                      : _borderColor,
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x44000000),
                    blurRadius: 18,
                    offset: Offset(0, 8),
                  ),
                ],
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 128,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        _RestaurantImage(imageUrl: restaurant.image),
                        Positioned(
                          top: 9,
                          left: 9,
                          child: _OpenBadge(isOpen: restaurant.isOpen),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(13, 12, 12, 12),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  restaurant.name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: _textColor,
                                    fontSize: 16.5,
                                    height: 1.08,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: -0.2,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 7),
                              _RatingBadge(rating: restaurant.rating),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Text(
                            restaurant.category,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: _mutedColor,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 7,
                            runSpacing: 6,
                            children: [
                              _InfoChip(
                                icon: Icons.schedule_rounded,
                                text: restaurant.deliveryTime,
                              ),
                              _InfoChip(
                                icon: Icons.delivery_dining_rounded,
                                text: restaurant.deliveryFee <= 0
                                    ? 'Grátis'
                                    : widget.priceFormatter(
                                        restaurant.deliveryFee,
                                      ),
                                highlighted: restaurant.deliveryFee <= 0,
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  restaurant.isOpen
                                      ? 'Ver cardápio'
                                      : 'Fechado no momento',
                                  style: TextStyle(
                                    color: restaurant.isOpen
                                        ? _accentColor
                                        : _mutedColor,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                              Icon(
                                Icons.arrow_forward_rounded,
                                color: restaurant.isOpen
                                    ? _accentColor
                                    : _mutedColor,
                                size: 19,
                              ),
                            ],
                          ),
                        ],
                      ),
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

class _RestaurantImage extends StatelessWidget {
  final String imageUrl;

  const _RestaurantImage({required this.imageUrl});

  Widget _placeholder() {
    return const ColoredBox(
      color: _surfaceSoftColor,
      child: Center(
        child: Icon(
          Icons.restaurant_rounded,
          color: _accentColor,
          size: 38,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (imageUrl.trim().isEmpty) return _placeholder();

    return Image.network(
      imageUrl,
      fit: BoxFit.cover,
      filterQuality: FilterQuality.high,
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return const ColoredBox(
          color: _surfaceSoftColor,
          child: Center(
            child: SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                color: _accentColor,
                strokeWidth: 2.4,
              ),
            ),
          ),
        );
      },
      errorBuilder: (_, __, ___) => _placeholder(),
    );
  }
}

class _OpenBadge extends StatelessWidget {
  final bool isOpen;

  const _OpenBadge({required this.isOpen});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: isOpen ? _successColor : const Color(0xFFC8423A),
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [
          BoxShadow(color: Color(0x55000000), blurRadius: 8),
        ],
      ),
      child: Text(
        isOpen ? 'Aberto' : 'Fechado',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 9.5,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}

class _RatingBadge extends StatelessWidget {
  final double rating;

  const _RatingBadge({required this.rating});

  @override
  Widget build(BuildContext context) {
    final display = rating > 0 ? rating.clamp(0.0, 5.0).toDouble() : 4.8;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
      decoration: BoxDecoration(
        color: _accentColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: _accentColor.withValues(alpha: 0.22)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.star_rounded, color: _accentColor, size: 14),
          const SizedBox(width: 3),
          Text(
            display.toStringAsFixed(1),
            style: const TextStyle(
              color: _textColor,
              fontSize: 10.5,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  final IconData icon;
  final String text;
  final bool highlighted;

  const _InfoChip({
    required this.icon,
    required this.text,
    this.highlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = highlighted ? _successColor : _mutedColor;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
      decoration: BoxDecoration(
        color: _surfaceSoftColor,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: _borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 13),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(
              color: color,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
