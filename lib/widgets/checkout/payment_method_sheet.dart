import 'package:flutter/material.dart';

const Color _primaryColor = Color(0xFF1C1C1C);
const Color _accentColor = Color(0xFFFFC400);
const Color _backgroundColor = Color(0xFFF7F7F7);
const Color _mutedColor = Color(0xFF74777C);
const Color _borderColor = Color(0xFFE8E8E8);

class PaymentMethodSheet extends StatelessWidget {
  final String? selectedMethod;
  final bool infinitePayVisible;
  final bool infinitePayEnabled;
  final String infinitePayMessage;

  const PaymentMethodSheet({
    super.key,
    required this.selectedMethod,
    required this.infinitePayVisible,
    required this.infinitePayEnabled,
    required this.infinitePayMessage,
  });

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 650),
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(29)),
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 25),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 45,
                    height: 5,
                    decoration: BoxDecoration(
                      color: const Color(0xFFD5DADF),
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  const SizedBox(height: 22),
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Forma de pagamento',
                      style: TextStyle(
                        color: _primaryColor,
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  const SizedBox(height: 7),
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Escolha como deseja pagar seu pedido.',
                      style: TextStyle(color: _mutedColor, fontSize: 14),
                    ),
                  ),
                  const SizedBox(height: 17),
                  if (infinitePayVisible) ...[
                    _buildOption(
                      context: context,
                      icon: Icons.credit_card_rounded,
                      title: 'InfinitePay',
                      subtitle: infinitePayMessage,
                      enabled: infinitePayEnabled,
                    ),
                    const SizedBox(height: 9),
                  ],
                  _buildOption(
                    context: context,
                    icon: Icons.pix_rounded,
                    title: 'Pix',
                    subtitle: 'Pagamento rápido via Pix',
                  ),
                  const SizedBox(height: 9),
                  _buildOption(
                    context: context,
                    icon: Icons.credit_card_rounded,
                    title: 'Cartão de crédito',
                    subtitle: 'Pagamento na entrega',
                  ),
                  const SizedBox(height: 9),
                  _buildOption(
                    context: context,
                    icon: Icons.payments_outlined,
                    title: 'Dinheiro',
                    subtitle: 'Pagamento na entrega',
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOption({
    required BuildContext context,
    required IconData icon,
    required String title,
    required String subtitle,
    bool enabled = true,
  }) {
    final selected = enabled && selectedMethod == title;

    return Material(
      color: selected ? const Color(0xFFFFF3EF) : _backgroundColor,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: enabled
            ? () {
                Navigator.pop(context, title);
              }
            : null,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: selected ? _accentColor : _borderColor),
          ),
          child: Row(
            children: [
              Container(
                width: 49,
                height: 49,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  icon,
                  color: selected ? _accentColor : _primaryColor,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: _primaryColor,
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: const TextStyle(color: _mutedColor, fontSize: 13),
                    ),
                  ],
                ),
              ),
              Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: selected ? _accentColor : const Color(0xFFA6B0B5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
