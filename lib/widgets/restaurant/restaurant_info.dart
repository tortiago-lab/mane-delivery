import 'package:flutter/material.dart';

const Color _backgroundColor = Color(0xFFFFFFFF);
const Color _surfaceColor = Colors.white;
const Color _surfaceSoftColor = Color(0xFFF7F7F7);
const Color _accentColor = Color(0xFFFFC400);
const Color _textColor = Color(0xFF1B1B1B);
const Color _mutedColor = Color(0xFF74777C);
const Color _borderColor = Color(0xFFE8E8E8);

class RestaurantInfo extends StatelessWidget {
  final String restaurantName;
  final String category;
  final double rating;
  final String deliveryTime;
  final double deliveryFee;
  final bool isOpen;

  const RestaurantInfo({
    super.key,
    required this.restaurantName,
    required this.category,
    required this.rating,
    required this.deliveryTime,
    required this.deliveryFee,
    required this.isOpen,
  });


  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 430;
    final safeRating = rating > 0 ? rating.clamp(0.0, 5.0).toDouble() : 4.8;

    return ColoredBox(
      color: _backgroundColor,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1280),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              compact ? 16 : 22,
              compact ? 16 : 20,
              compact ? 16 : 22,
              8,
            ),
            child: Container(
              width: double.infinity,
              padding: EdgeInsets.fromLTRB(
                compact ? 16 : 20,
                compact ? 16 : 18,
                compact ? 16 : 20,
                compact ? 16 : 18,
              ),
              decoration: BoxDecoration(
                color: _surfaceColor,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: _borderColor),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.045),
                    blurRadius: 26,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              category,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _mutedColor,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 7),
                            _StarRating(rating: safeRating),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      _StatusBadge(isOpen: isOpen),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(
                    width: double.infinity,
                    padding: EdgeInsets.symmetric(
                      horizontal: compact ? 10 : 14,
                      vertical: 13,
                    ),
                    decoration: BoxDecoration(
                      color: _surfaceSoftColor,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _CompactInfo(
                            icon: Icons.schedule_rounded,
                            title: deliveryTime,
                            subtitle: 'Tempo de entrega',
                          ),
                        ),
                        Container(
                          width: 1,
                          height: 40,
                          color: _borderColor,
                        ),
                        Expanded(
                          child: _CompactInfo(
                            icon: Icons.delivery_dining_rounded,
                            title: _formatDeliveryFee(),
                            subtitle: 'Taxa de entrega',
                          ),
                        ),
                        if (!compact) ...[
                          Container(
                            width: 1,
                            height: 40,
                            color: _borderColor,
                          ),
                          const Expanded(
                            child: _CompactInfo(
                              icon: Icons.verified_rounded,
                              title: 'Pedido online',
                              subtitle: 'Cardápio digital',
                            ),
                          ),
                        ],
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
  }

  String _formatDeliveryFee() {
    if (deliveryFee == 0) {
      return 'Grátis';
    }

    return 'R\$ ${deliveryFee.toStringAsFixed(2).replaceAll('.', ',')}';
  }
}

class _StarRating extends StatelessWidget {
  final double rating;

  const _StarRating({required this.rating});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (index) {
        final value = rating - index;
        final icon = value >= 0.75
            ? Icons.star_rounded
            : value >= 0.25
            ? Icons.star_half_rounded
            : Icons.star_outline_rounded;

        return Padding(
          padding: EdgeInsets.only(right: index == 4 ? 0 : 2),
          child: Icon(icon, color: _accentColor, size: 18),
        );
      }),
    );
  }
}

class _CompactInfo extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _CompactInfo({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: _accentColor.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: _accentColor, size: 18),
          ),
          const SizedBox(width: 9),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _textColor,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _mutedColor,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final bool isOpen;

  const _StatusBadge({required this.isOpen});

  @override
  Widget build(BuildContext context) {
    final color = isOpen ? const Color(0xFF159669) : const Color(0xFFC34A4A);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: 0.24),
                  blurRadius: 7,
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Text(
            isOpen ? 'Aberto' : 'Fechado',
            style: TextStyle(
              color: color,
              fontSize: 10.5,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}
