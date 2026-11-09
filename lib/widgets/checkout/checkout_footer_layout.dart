import 'package:flutter/material.dart';

/// Centers checkout actions while keeping the bottom bar at its content height.
class CheckoutFooterLayout extends StatelessWidget {
  final Widget child;

  const CheckoutFooterLayout({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Center(heightFactor: 1, child: child);
  }
}

/// Keeps the total and one primary action visible without covering the summary.
class CheckoutSummaryFooter extends StatelessWidget {
  const CheckoutSummaryFooter({
    super.key,
    required this.total,
    required this.actionLabel,
    required this.actionIcon,
    required this.onContinue,
    this.busy = false,
  });

  final String total;
  final String actionLabel;
  final IconData actionIcon;
  final VoidCallback? onContinue;
  final bool busy;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    child: SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: Color(0xFFE8E8E8))),
        ),
        child: CheckoutFooterLayout(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final stacked =
                    constraints.maxWidth < 330 ||
                    MediaQuery.textScalerOf(context).scale(1) > 1.4;
                final summary = Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Total',
                      style: TextStyle(fontSize: 12, color: Color(0xFF74777C)),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        total,
                        maxLines: 1,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                );
                final action = FilledButton(
                  onPressed: onContinue,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF1C1C1C),
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(50),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 13,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (busy) ...[
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Flexible(
                        child: Text(
                          busy ? 'Enviando...' : actionLabel,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (!busy && !stacked) ...[
                        const SizedBox(width: 8),
                        Icon(actionIcon, size: 19),
                      ],
                    ],
                  ),
                );
                return stacked
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [summary, const SizedBox(height: 10), action],
                      )
                    : Row(
                        children: [
                          Expanded(child: summary),
                          const SizedBox(width: 16),
                          Expanded(flex: 2, child: action),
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
