import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

class InfinitePayCheckoutException implements Exception {
  final String message;
  final String? code;

  const InfinitePayCheckoutException(this.message, {this.code});

  @override
  String toString() => message;
}

/// Opens only a server-authorized checkout for an existing customer's order.
/// Payment confirmation remains exclusively on the payment server.
class InfinitePayCheckoutService {
  static const String configuredWorkerUrl = String.fromEnvironment(
    'INFINITEPAY_WORKER_URL',
    defaultValue:
        'https://mane-delivery-pagamentos.mane-delivery-tiago.workers.dev',
  );

  final http.Client? _httpClient;
  final Future<String?> Function() _getIdToken;
  final String _workerUrl;

  InfinitePayCheckoutService({
    http.Client? httpClient,
    Future<String?> Function()? getIdToken,
    String workerUrl = configuredWorkerUrl,
  }) : _httpClient = httpClient,
       _getIdToken = getIdToken ?? _currentUserToken,
       _workerUrl = workerUrl;

  static Future<String?> _currentUserToken() async {
    return FirebaseAuth.instance.currentUser?.getIdToken(true);
  }

  Future<Uri> createCheckout({required String orderId}) async {
    final normalizedId = orderId.trim().replaceFirst(RegExp(r'^#'), '');
    if (!RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(normalizedId)) {
      throw const InfinitePayCheckoutException('Pedido não identificado.');
    }
    final base = Uri.tryParse(_workerUrl.trim());
    if (base == null ||
        base.scheme != 'https' ||
        !base.hasAuthority ||
        base.host.isEmpty ||
        base.userInfo.isNotEmpty) {
      throw const InfinitePayCheckoutException(
        'O pagamento online ainda não está disponível.',
      );
    }

    try {
      final token = await _getIdToken().timeout(const Duration(seconds: 15));
      if (token == null || token.isEmpty) {
        throw const InfinitePayCheckoutException(
          'Não foi possível identificar sua sessão. Reabra o aplicativo.',
          code: 'unauthenticated',
        );
      }
      final headers = {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      };
      final body = jsonEncode({'orderId': normalizedId});
      final uri = base.resolve('/checkout');
      final response =
          await (_httpClient?.post(uri, headers: headers, body: body) ??
                  http.post(uri, headers: headers, body: body))
              .timeout(const Duration(seconds: 25));
      dynamic payload;
      try {
        payload = jsonDecode(response.body);
      } on FormatException {
        throw const InfinitePayCheckoutException(
          'O serviço de pagamento está indisponível. Tente novamente neste pedido.',
        );
      }
      if (response.statusCode != 200 ||
          payload is! Map ||
          payload['checkoutUrl'] is! String) {
        final code = payload is Map ? payload['error']?.toString() : null;
        throw _responseError(code);
      }
      final checkout = Uri.tryParse(payload['checkoutUrl'] as String);
      if (checkout == null ||
          checkout.scheme != 'https' ||
          checkout.host.isEmpty ||
          checkout.userInfo.isNotEmpty) {
        throw const InfinitePayCheckoutException(
          'O serviço retornou um link de pagamento inválido. Fale com o restaurante.',
        );
      }
      return checkout;
    } on TimeoutException {
      throw const InfinitePayCheckoutException(
        'A consulta demorou mais que o esperado. Tente novamente neste mesmo '
        'pedido; não crie outro para repetir o pagamento.',
      );
    } on http.ClientException {
      throw const InfinitePayCheckoutException(
        'Não foi possível conectar ao pagamento. Verifique a conexão e tente '
        'novamente neste pedido.',
      );
    } on FirebaseAuthException {
      throw const InfinitePayCheckoutException(
        'Não foi possível validar sua sessão. Reabra o aplicativo.',
        code: 'unauthenticated',
      );
    }
  }

  InfinitePayCheckoutException _responseError(String? code) {
    final message = switch (code) {
      'attempt_in_progress' =>
        'Este pagamento está em verificação. Não faça outro pagamento; '
            'fale com o restaurante pelo chat.',
      'order_not_pending' =>
        'Este pedido não está mais aguardando pagamento. Confira o status '
            'atualizado antes de pagar.',
      'checkout_expired' =>
        'O link deste pedido expirou. Fale com o restaurante para conferir '
            'a situação do pedido antes de fazer outro pagamento.',
      'unauthenticated' || 'order_not_owned' =>
        'Não foi possível validar o acesso a este pedido. Reabra o aplicativo.',
      'checkout_not_activated' ||
      'restaurant_not_enabled' ||
      'merchant_not_approved' ||
      'handle_only_payments_not_authorized' =>
        'O pagamento online está indisponível para este restaurante. '
            'Fale com o restaurante pelo chat.',
      'price_verification_failed' ||
      'attempt_mismatch' ||
      'missing_trusted_address' =>
        'Os dados deste pedido precisam ser conferidos. Fale com o restaurante '
            'antes de tentar pagar novamente.',
      _ =>
        'Não foi possível abrir o pagamento. Tente novamente neste mesmo pedido.',
    };
    return InfinitePayCheckoutException(message, code: code);
  }
}
