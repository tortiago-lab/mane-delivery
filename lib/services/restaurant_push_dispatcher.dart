import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Best-effort notification; an outage must not roll back a saved order.
class RestaurantPushDispatcher {
  RestaurantPushDispatcher._();

  static const _endpoint = String.fromEnvironment(
    'RESTAURANT_PUSH_ENDPOINT',
    defaultValue: 'https://mane-restaurant-push.'
        'mane-delivery-tiago.workers.dev/notify-order',
  );

  static void notify(String orderId) {
    if (_endpoint.isEmpty) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    unawaited(_send(orderId, user));
  }

  static Future<void> _send(String orderId, User user) async {
    try {
      final endpoint = Uri.tryParse(_endpoint);
      if (endpoint == null || endpoint.scheme != 'https' ||
          endpoint.host.isEmpty || endpoint.userInfo.isNotEmpty ||
          endpoint.path != '/notify-order' || endpoint.hasQuery ||
          endpoint.hasFragment) {
        debugPrint('Push: configure um endpoint HTTPS válido em /notify-order.');
        return;
      }
      for (var attempt = 0; attempt < 3; attempt++) {
        try {
          final token = await user.getIdToken().timeout(const Duration(seconds: 10));
          if (token == null) return;
          final response = await http.post(
            endpoint,
            headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'},
            body: jsonEncode({'orderId': orderId}),
          ).timeout(const Duration(seconds: 15));
          if (response.statusCode == 200) return;
          if (response.statusCode < 500 && response.statusCode != 429) {
            debugPrint('Push: registro recusado (HTTP ${response.statusCode}).');
            return;
          }
        } catch (_) {
          // A retry uses the same order ID; the backend deduplicates devices.
        }
        if (attempt < 2) await Future<void>.delayed(Duration(seconds: 2 << attempt));
      }
      debugPrint('Push: aviso não confirmado; o pedido permanece salvo.');
    } catch (_) {
      debugPrint('Push: envio indisponível; o pedido permanece salvo.');
    }
  }
}
