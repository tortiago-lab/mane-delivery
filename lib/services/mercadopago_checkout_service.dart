import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

class MercadoPagoCheckoutService {
  static const enabled = bool.fromEnvironment(
    'MERCADOPAGO_CHECKOUT',
    defaultValue: false,
  );
  static const testEnabled = bool.fromEnvironment(
    'MERCADOPAGO_TEST_CHECKOUT',
    defaultValue: false,
  );
  static const workerUrl = String.fromEnvironment(
    'MERCADOPAGO_WORKER_URL',
    defaultValue:
        'https://mane-delivery-pagamentos.mane-delivery-tiago.workers.dev',
  );

  static Future<String?> availableMode(String restaurantId) async {
    if ((!testEnabled && !enabled) || !kIsWeb) return null;
    try {
      final token = await FirebaseAuth.instance.currentUser?.getIdToken();
      if (token == null) return null;
      final uri = Uri.parse(workerUrl)
          .resolve('/mercadopago/availability')
          .replace(queryParameters: {'restaurantId': restaurantId});
      final response = await http
          .get(uri, headers: {'Authorization': 'Bearer $token'})
          .timeout(const Duration(seconds: 8));
      final data = jsonDecode(response.body);
      if (response.statusCode == 200 &&
          data is Map &&
          data['available'] == true) {
        if (data['mode'] == 'production' && enabled) return 'production';
        if (data['mode'] == 'test' && testEnabled) return 'test';
      }
      return null;
    } catch (_) {
      return null;
    }
  }
}
