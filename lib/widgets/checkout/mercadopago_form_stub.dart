import 'package:flutter/material.dart';

class MercadoPagoForm extends StatelessWidget {
  const MercadoPagoForm({
    super.key,
    required this.orderId,
    required this.workerUrl,
    this.mode = 'test',
  });
  final String orderId;
  final String workerUrl;
  final String mode;
  @override
  Widget build(BuildContext context) => const Center(
    child: Text('Abra a versão web do Mané para pagar com Mercado Pago.'),
  );
}
