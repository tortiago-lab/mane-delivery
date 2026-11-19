import 'package:flutter/material.dart';

class RestaurantSummary extends StatelessWidget {
  const RestaurantSummary({
    super.key,
    required this.name,
    required this.category,
    required this.deliveryTime,
    required this.isOpen,
    required this.onInformation,
    required this.onShare,
    this.identityColor,
  });

  final String name, category, deliveryTime;
  final bool isOpen;
  final VoidCallback onInformation, onShare;
  final Color? identityColor;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1120),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final stacked =
                constraints.maxWidth < 340 ||
                MediaQuery.textScalerOf(context).scale(1) > 1.3;
            final identity = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 26,
                    height: 1.15,
                    fontWeight: FontWeight.w800,
                    color: identityColor ?? const Color(0xFF202124),
                  ),
                ),
                if (category.trim().isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    category,
                    style: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFF74777C),
                    ),
                  ),
                ],
              ],
            );
            final statusColor = isOpen
                ? const Color(0xFF00875A)
                : const Color(0xFFB42318);
            final status = Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.circle, size: 7, color: statusColor),
                const SizedBox(width: 6),
                Text(
                  isOpen ? 'Aberto agora' : 'Fechado',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: statusColor,
                  ),
                ),
              ],
            );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (stacked) ...[
                  identity,
                  const SizedBox(height: 8),
                  status,
                ] else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: identity),
                      const SizedBox(width: 14),
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: status,
                      ),
                    ],
                  ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 16,
                  runSpacing: 8,
                  children: [
                    _detail(Icons.schedule_outlined, deliveryTime),
                    _detail(
                      Icons.delivery_dining_outlined,
                      'Entrega calculada pelo endereço',
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 10,
                  runSpacing: 0,
                  children: [
                    _action(
                      Icons.info_outline_rounded,
                      'Informações',
                      onInformation,
                    ),
                    _action(Icons.share_outlined, 'Compartilhar', onShare),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    ),
  );

  Widget _detail(IconData icon, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 16, color: const Color(0xFF74777C)),
      const SizedBox(width: 6),
      Flexible(
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            height: 1.4,
            color: Color(0xFF62666B),
          ),
        ),
      ),
    ],
  );

  Widget _action(IconData icon, String label, VoidCallback callback) =>
      TextButton.icon(
        onPressed: callback,
        icon: Icon(icon, size: 18),
        label: Text(
          label,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
        style: TextButton.styleFrom(
          foregroundColor: const Color(0xFF62666B),
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 4),
        ),
      );
}
