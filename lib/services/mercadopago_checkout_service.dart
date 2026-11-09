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
    if (!kIsWeb) return null;
    return queryMode(
      restaurantId,
      productionEnabled: enabled,
      testModeEnabled: testEnabled,
    );
  }

  @visibleForTesting
  static Future<String?> queryMode(
    String restaurantId, {
    required bool productionEnabled,
    required bool testModeEnabled,
    http.Client? client,
    Future<String?> Function()? getIdToken,
  }) async {
    if (!productionEnabled && !testModeEnabled) return null;
    try {
      final headers = <String, String>{};
      // Customers may choose their payment method before signing in.
      // Only sandbox visibility needs a tester token; production availability
      // contains public store configuration, never financial records.
      if (!productionEnabled && testModeEnabled) {
        final token =
            await (getIdToken?.call() ??
                FirebaseAuth.instance.currentUser?.getIdToken());
        if (token == null || token.isEmpty) return null;
        headers['Authorization'] = 'Bearer $token';
      }
      final uri = Uri.parse(workerUrl)
          .resolve('/mercadopago/availability')
          .replace(queryParameters: {'restaurantId': restaurantId});
      final response =
          await (client?.get(uri, headers: headers) ??
                  http.get(uri, headers: headers))
              .timeout(const Duration(seconds: 8));
      final data = jsonDecode(response.body);
      if (response.statusCode == 200 &&
          data is Map &&
          data['available'] == true) {
        if (data['mode'] == 'production' && productionEnabled) {
          return 'production';
        }
        if (data['mode'] == 'test' && testModeEnabled) return 'test';
      }
      return null;
    } catch (_) {
      return null;
    }
  }
}
