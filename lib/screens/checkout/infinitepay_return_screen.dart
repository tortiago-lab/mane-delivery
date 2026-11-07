import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../orders/order_tracking_screen.dart';
import '../orders/orders_screen.dart';

/// A URL de retorno é só uma dica de navegação, nunca um comprovante.
String? infinitePayReturnOrderId(String? route) {
  final uri = Uri.tryParse(route ?? '');
  if (uri == null || uri.path != '/pagamento-retorno') return null;
  final ids = uri.queryParametersAll['orderId'];
  if (ids == null || ids.length != 1) return null;
  final id = ids.single;
  return RegExp(r'^[a-zA-Z0-9_-]{1,128}$').hasMatch(id) ? id : null;
}

bool ownsInfinitePayReturnOrder(Map<String, dynamic> data, String? uid) =>
    uid != null &&
    uid.isNotEmpty &&
    data['customerId'] == uid &&
    data['paymentMethod'] == 'InfinitePay';

class InfinitePayReturnScreen extends StatefulWidget {
  const InfinitePayReturnScreen({required this.orderId, super.key});
  final String? orderId;

  @override
  State<InfinitePayReturnScreen> createState() => _InfinitePayReturnState();
}

class _InfinitePayReturnState extends State<InfinitePayReturnScreen> {
  late Future<Map<String, dynamic>> _order;

  @override
  void initState() {
    super.initState();
    _order = _loadOrder();
  }

  Future<Map<String, dynamic>> _loadOrder() async {
    final id = widget.orderId;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (id == null || uid == null) throw StateError('Pedido não identificado.');
    final snapshot = await FirebaseFirestore.instance
        .collection('pedidos')
        .doc(id)
        .get(const GetOptions(source: Source.server))
        .timeout(const Duration(seconds: 15));
    final data = snapshot.data();
    if (data == null || !ownsInfinitePayReturnOrder(data, uid)) {
      throw StateError('Pedido indisponível para esta conta.');
    }
    return data;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
    future: _order,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Scaffold(
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(),
                SizedBox(height: 20),
                Text('Consultando a confirmação do seu pedido…'),
              ],
            ),
          ),
        );
      }
      if (snapshot.hasError || !snapshot.hasData) {
        return Scaffold(
          appBar: AppBar(title: const Text('Seu pagamento')),
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.receipt_long_outlined, size: 48),
                  const SizedBox(height: 16),
                  const Text(
                    'Ainda não foi possível consultar seu pedido.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Não refaça o pagamento se você já pagou. Confira seus pedidos na mesma conta usada na compra.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: () => setState(() {
                      _order = _loadOrder();
                    }),
                    child: const Text('Consultar novamente'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(context).pushReplacement(
                      MaterialPageRoute<void>(
                        builder: (_) => const OrdersScreen(),
                      ),
                    ),
                    child: const Text('Ver meus pedidos'),
                  ),
                ],
              ),
            ),
          ),
        );
      }
      final data = snapshot.data!;
      return OrderTrackingScreen(
        orderId: widget.orderId!,
        restaurantId: data['restaurantId']?.toString() ?? '',
        restaurantName: data['restaurantName']?.toString() ?? 'Restaurante',
        total: data['total'] is num ? (data['total'] as num).toDouble() : 0,
        paymentMethod: 'InfinitePay',
        deliveryAddress: data['deliveryAddress']?.toString() ?? '',
        initialStatus: data['status']?.toString() ?? 'Aguardando pagamento',
      );
    },
  );
}
