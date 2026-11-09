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
  final bool mercadoPagoTestAvailable;
  final bool mercadoPagoAvailable;

  const PaymentMethodSheet({
    super.key,
    required this.selectedMethod,
    required this.infinitePayVisible,
    required this.infinitePayEnabled,
    required this.infinitePayMessage,
    this.mercadoPagoTestAvailable = false,
    this.mercadoPagoAvailable = false,
  });

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.bottomCenter,
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 480,
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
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
                  const SizedBox(height: 14),
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Forma de pagamento',
                      style: TextStyle(
                        color: _primaryColor,
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  const SizedBox(height: 7),
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Como prefere pagar?',
                      style: TextStyle(color: _mutedColor, fontSize: 14),
                    ),
                  ),
                  const SizedBox(height: 17),
                  _buildGroupTitle('Pagar agora'),
                  if (mercadoPagoAvailable) ...[
                    _buildOption(
                      context: context,
                      icon: Icons.pix_rounded,
                      title: 'Pix',
                      value: 'Mercado Pago Pix',
                      subtitle: 'Copie o código ou escaneie o QR Code',
                    ),
                    const SizedBox(height: 9),
                    _buildOption(
                      context: context,
                      icon: Icons.credit_card_rounded,
                      title: 'Cartão online',
                      value: 'Mercado Pago',
                      subtitle: 'À vista · 1x',
                    ),
                  ] else ...[
                    _buildOption(
                      context: context,
                      icon: Icons.pix_rounded,
                      title: 'Pix',
                      subtitle: 'Transferência para o restaurante',
                    ),
                  ],
                  if (mercadoPagoTestAvailable) ...[
                    const SizedBox(height: 9),
                    _buildOption(
                      context: context,
                      icon: Icons.science_outlined,
                      title: 'Mercado Pago (teste)',
                      subtitle: 'Simulação · sem cobrança real',
                    ),
                  ],
                  if (infinitePayVisible) ...[
                    const SizedBox(height: 9),
                    _buildOption(
                      context: context,
                      icon: Icons.credit_card_rounded,
                      title: 'InfinitePay',
                      subtitle: infinitePayMessage,
                      enabled: infinitePayEnabled,
                    ),
                  ],
                  const SizedBox(height: 22),
                  _buildGroupTitle('Pagar na entrega'),
                  _buildOption(
                    context: context,
                    icon: Icons.credit_card_rounded,
                    title: 'Cartão',
                    value: 'Cartão de crédito',
                  ),
                  const SizedBox(height: 9),
                  _buildOption(
                    context: context,
                    icon: Icons.payments_outlined,
                    title: 'Dinheiro',
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGroupTitle(String title) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Align(
      alignment: Alignment.centerLeft,
      child: Text(
        title,
        style: const TextStyle(
          color: _mutedColor,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );

  Widget _buildOption({
    required BuildContext context,
    required IconData icon,
    required String title,
    String? subtitle,
    String? value,
    bool enabled = true,
  }) {
    final method = value ?? title;
    final selected = enabled && selectedMethod == method;

    return Material(
      color: selected ? const Color(0xFFFFF8DD) : _backgroundColor,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: enabled
            ? () {
                Navigator.pop(context, method);
              }
            : null,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: selected ? _accentColor : _borderColor),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  icon,
                  color: !enabled ? _mutedColor : _primaryColor,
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
                    if (subtitle != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          color: _mutedColor,
                          fontSize: 13,
                        ),
                      ),
                    ],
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
