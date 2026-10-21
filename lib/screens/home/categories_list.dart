import 'package:flutter/material.dart';

class CategoriesList extends StatelessWidget {
  const CategoriesList({super.key});

  static const Color _background = Color(0xFFFFFFFF);
  static const Color _surface = Color(0xFFFFFFFF);
  static const Color _border = Color(0xFFE8E8E8);
  static const Color _accent = Color(0xFFFFC400);

  final List<Map<String, dynamic>> categories = const [
    {
      'name': 'Todos',
      'icon': Icons.grid_view_rounded,
      'color': _accent,
    },
    {
      'name': 'Hambúrguer',
      'icon': Icons.lunch_dining_rounded,
      'color': Color(0xFFFF6B4A),
    },
    {
      'name': 'Pizza',
      'icon': Icons.local_pizza_rounded,
      'color': Color(0xFFFFA928),
    },
    {
      'name': 'Mercado',
      'icon': Icons.shopping_cart_rounded,
      'color': Color(0xFF43C69C),
    },
    {
      'name': 'Bebidas',
      'icon': Icons.local_drink_rounded,
      'color': Color(0xFF5AA5E8),
    },
  ];

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: _background,
      child: SizedBox(
        height: 94,
        child: ListView.separated(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          itemCount: categories.length,
          separatorBuilder: (_, __) => const SizedBox(width: 9),
          itemBuilder: (context, index) {
            final item = categories[index];
            final selected = index == 0;
            final color = item['color'] as Color;

            return Container(
              width: 78,
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 8),
              decoration: BoxDecoration(
                color: selected ? _accent : _surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: selected ? _accent : _border,
                ),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: _accent.withValues(alpha: 0.20),
                          blurRadius: 16,
                          offset: const Offset(0, 7),
                        ),
                      ]
                    : null,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    item['icon'] as IconData,
                    color: selected
                        ? const Color(0xFF101820)
                        : color,
                    size: 27,
                  ),
                  const SizedBox(height: 7),
                  Text(
                    item['name'] as String,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: selected
                          ? const Color(0xFF101820)
                          : const Color(0xFF1B1B1B),
                      fontSize: 10.3,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
