import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

class MercadoPagoCheckoutService {
  static const testEnabled = bool.fromEnvironment(
    'MERCADOPAGO_TEST_CHECKOUT',
    defaultValue: false,
  );
  static const workerUrl = String.fromEnvironment(
    'MERCADOPAGO_WORKER_URL',
    defaultValue:
        'https://mane-delivery-pagamentos.mane-delivery-tiago.workers.dev',
  );

  static Future<bool> available(String restaurantId) async {
    if (!testEnabled || !kIsWeb) return false;
    try {
      final token = await FirebaseAuth.instance.currentUser?.getIdToken();
      if (token == null) return false;
      final uri = Uri.parse(workerUrl)
          .resolve('/mercadopago/availability')
          .replace(queryParameters: {'restaurantId': restaurantId});
      final response = await http
          .get(uri, headers: {'Authorization': 'Bearer $token'})
          .timeout(const Duration(seconds: 8));
      final data = jsonDecode(response.body);
      return response.statusCode == 200 &&
          data is Map &&
          data['available'] == true &&
          data['mode'] == 'test';
    } catch (_) {
      return false;
    }
  }
}
