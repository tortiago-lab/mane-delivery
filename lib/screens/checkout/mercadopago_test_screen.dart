import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../services/mercadopago_checkout_service.dart';
import '../../services/restaurant_push_dispatcher.dart';
import '../../widgets/checkout/mercadopago_form.dart';

class MercadoPagoTestScreen extends StatelessWidget {
  const MercadoPagoTestScreen({super.key, required this.orderId});
  final String orderId;
  @override
  Widget build(BuildContext context) =>
      MercadoPagoPaymentScreen(orderId: orderId, testMode: true);
}

class MercadoPagoPaymentScreen extends StatelessWidget {
  const MercadoPagoPaymentScreen({
    super.key,
    required this.orderId,
    this.testMode = false,
    this.initialPaymentMethod = 'all',
  });
  final String orderId;
  final bool testMode;
  final String initialPaymentMethod;
  Future<void> _track(BuildContext context) async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('pedidos')
          .doc(orderId)
          .get(const GetOptions(source: Source.server));
      final data = doc.data();
      if (!context.mounted) return;
      if (data == null ||
          data['customerId'] != FirebaseAuth.instance.currentUser?.uid ||
          data['paymentMethod'] != 'Mercado Pago') {
        throw StateError('order_not_owned');
      }
      if (data['status'] == 'Cancelado') {
        Navigator.pop(context, false);
        return;
      }
      if (data['paymentStatus'] == 'Pago' &&
          data['mercadoPagoReconciliationStatus'] != 'review_required') {
        RestaurantPushDispatcher.notify(orderId);
      }
      Navigator.pop(context, true);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Não foi possível consultar o pedido. Tente novamente.',
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(testMode ? 'Mercado Pago · teste' : 'Pagamento'),
    ),
    body: MercadoPagoForm(
      orderId: orderId,
      workerUrl: MercadoPagoCheckoutService.workerUrl,
      mode: testMode ? 'test' : 'production',
      initialPaymentMethod: initialPaymentMethod,
    ),
    bottomNavigationBar: testMode
        ? null
        : SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: FilledButton.icon(
                onPressed: () => _track(context),
                icon: const Icon(Icons.receipt_long_outlined),
                label: const Text('Acompanhar pedido'),
              ),
            ),
          ),
  );
}

/// Back returns to the existing checkout with its cart and pending payment.
/// Only explicit tracking/cancellation results may change the parent flow.
Future<void> openMercadoPagoPayment(
  BuildContext context, {
  required String orderId,
  required String initialPaymentMethod,
  required VoidCallback onCancelled,
  required VoidCallback onTrack,
}) async {
  final result = await Navigator.push<bool>(
    context,
    MaterialPageRoute(
      builder: (_) => MercadoPagoPaymentScreen(
        orderId: orderId,
        initialPaymentMethod: initialPaymentMethod,
      ),
    ),
  );
  if (!context.mounted) return;
  if (result == false) {
    onCancelled();
  } else if (result == true) {
    onTrack();
  }
}
