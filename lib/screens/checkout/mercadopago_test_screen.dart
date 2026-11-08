import 'package:flutter/material.dart';
import '../../services/mercadopago_checkout_service.dart';
import '../../widgets/checkout/mercadopago_form.dart';

class MercadoPagoTestScreen extends StatelessWidget {
  const MercadoPagoTestScreen({super.key, required this.orderId});
  final String orderId;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Mercado Pago · teste')),
    body: MercadoPagoForm(
      orderId: orderId,
      workerUrl: MercadoPagoCheckoutService.workerUrl,
    ),
  );
}
