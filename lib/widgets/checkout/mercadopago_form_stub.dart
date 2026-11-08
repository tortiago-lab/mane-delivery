import 'package:flutter/material.dart';

class MercadoPagoForm extends StatelessWidget {
  const MercadoPagoForm({
    super.key,
    required this.orderId,
    required this.workerUrl,
  });
  final String orderId;
  final String workerUrl;
  @override
  Widget build(BuildContext context) => const Center(
    child: Text('Abra a versão web do Mané para testar o Mercado Pago.'),
  );
}
