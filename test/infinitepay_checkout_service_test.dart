import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mane_delivery/services/infinitepay_checkout_service.dart';

void main() {
  const workerUrl = 'https://payments.example';

  test(
    'resumes the same order with a fresh token and no browser prices',
    () async {
      final client = MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url, Uri.parse('$workerUrl/checkout'));
        expect(request.headers['Authorization'], 'Bearer customer-token');
        expect(jsonDecode(request.body), {'orderId': 'savedOrder123'});
        return http.Response(
          jsonEncode({
            'checkoutUrl': 'https://checkout.infinitepay.io/saved-link',
          }),
          200,
        );
      });
      addTearDown(client.close);
      final service = InfinitePayCheckoutService(
        httpClient: client,
        getIdToken: () async => 'customer-token',
        workerUrl: workerUrl,
      );

      expect(
        await service.createCheckout(orderId: '#savedOrder123'),
        Uri.parse('https://checkout.infinitepay.io/saved-link'),
      );
    },
  );

  test('never calls checkout without the existing customer session', () async {
    var requests = 0;
    final client = MockClient((_) async {
      requests++;
      return http.Response('{}', 500);
    });
    addTearDown(client.close);
    final service = InfinitePayCheckoutService(
      httpClient: client,
      getIdToken: () async => null,
      workerUrl: workerUrl,
    );

    await expectLater(
      service.createCheckout(orderId: 'savedOrder123'),
      throwsA(
        isA<InfinitePayCheckoutException>().having(
          (error) => error.code,
          'code',
          'unauthenticated',
        ),
      ),
    );
    expect(requests, 0);
  });

  for (final entry in {
    'attempt_in_progress': 'Não faça outro pagamento',
    'checkout_expired': 'antes de fazer outro pagamento',
    'order_not_pending': 'Confira o status atualizado antes de pagar',
  }.entries) {
    test(
      '${entry.key} preserves the saved order without creating a new link',
      () async {
        var requests = 0;
        final client = MockClient((_) async {
          requests++;
          return http.Response(jsonEncode({'error': entry.key}), 409);
        });
        addTearDown(client.close);
        final service = InfinitePayCheckoutService(
          httpClient: client,
          getIdToken: () async => 'customer-token',
          workerUrl: workerUrl,
        );

        await expectLater(
          service.createCheckout(orderId: 'savedOrder123'),
          throwsA(
            isA<InfinitePayCheckoutException>()
                .having((error) => error.code, 'code', entry.key)
                .having(
                  (error) => error.message,
                  'message',
                  contains(entry.value),
                ),
          ),
        );
        expect(requests, 1);
      },
    );
  }

  for (final url in [
    'http://payments.example',
    'https://user:password@payments.example',
    '',
  ]) {
    test(
      'rejects unsafe Worker configuration $url before retrieving a token',
      () async {
        var tokenRequests = 0;
        final service = InfinitePayCheckoutService(
          getIdToken: () async {
            tokenRequests++;
            return 'customer-token';
          },
          workerUrl: url,
        );
        await expectLater(
          service.createCheckout(orderId: 'savedOrder123'),
          throwsA(isA<InfinitePayCheckoutException>()),
        );
        expect(tokenRequests, 0);
      },
    );
  }

  for (final body in [
    '<html>unavailable</html>',
    jsonEncode({'checkoutUrl': 'http://checkout.infinitepay.io/insecure'}),
    jsonEncode({'checkoutUrl': 'https:///missing-host'}),
  ]) {
    test(
      'refuses malformed responses or unsafe provider links: $body',
      () async {
        final client = MockClient((_) async => http.Response(body, 200));
        addTearDown(client.close);
        final service = InfinitePayCheckoutService(
          httpClient: client,
          getIdToken: () async => 'customer-token',
          workerUrl: workerUrl,
        );
        await expectLater(
          service.createCheckout(orderId: 'savedOrder123'),
          throwsA(isA<InfinitePayCheckoutException>()),
        );
      },
    );
  }

  test(
    'timeout instructs retrying the same order, with no automatic retry',
    () async {
      var requests = 0;
      final client = MockClient((_) async {
        requests++;
        throw TimeoutException('provider stalled');
      });
      addTearDown(client.close);
      final service = InfinitePayCheckoutService(
        httpClient: client,
        getIdToken: () async => 'customer-token',
        workerUrl: workerUrl,
      );
      await expectLater(
        service.createCheckout(orderId: 'savedOrder123'),
        throwsA(
          isA<InfinitePayCheckoutException>().having(
            (error) => error.message,
            'message',
            contains('não crie outro'),
          ),
        ),
      );
      expect(requests, 1);
    },
  );
}
