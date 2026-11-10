import 'package:flutter/material.dart';

/// Marketing invitation in the existing header contact area.
class HomeHeaderInvitation extends StatelessWidget {
  const HomeHeaderInvitation({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerRight,
    heightFactor: 1,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 400;
          return Tooltip(
            message: 'Fale com o Mané Delivery pelo WhatsApp',
            child: TextButton(
              onPressed: onPressed,
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFFFFC400),
                minimumSize: const Size(0, 48),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: 'Venha fazer parte dos\n',
                            style: TextStyle(
                              color: const Color(0xFFFFF6D8),
                              fontSize: compact ? 13 : 15,
                              fontWeight: FontWeight.w600,
                              height: 1.65,
                            ),
                          ),
                          TextSpan(
                            text: 'melhores sabores de Floripa',
                            style: TextStyle(
                              color: const Color(0xFFFFC400),
                              fontSize: compact ? 20 : 25,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.5,
                              height: 1.14,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Icon(Icons.arrow_forward_rounded, size: 23),
                ],
              ),
            ),
          );
        },
      ),
    ),
  );
}
