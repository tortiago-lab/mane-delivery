import 'package:flutter/material.dart';

class MercadoPagoForm extends StatelessWidget {
  const MercadoPagoForm({
    super.key,
    required this.orderId,
    required this.workerUrl,
    this.mode = 'test',
    this.initialPaymentMethod = 'all',
  });
  final String orderId;
  final String workerUrl;
  final String mode;
  final String initialPaymentMethod;
  @override
  Widget build(BuildContext context) => const Center(
    child: Text('Abra a versão web do Mané para pagar com Mercado Pago.'),
  );
}
