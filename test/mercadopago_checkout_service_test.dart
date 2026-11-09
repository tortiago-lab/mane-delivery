import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mane_delivery/services/mercadopago_checkout_service.dart';

void main() {
  test(
    'visitante vê a opção de produção sem exigir sessão ou enviar token',
    () async {
      final client = MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/mercadopago/availability');
        expect(request.url.queryParameters['restaurantId'], 'pizza-floripa');
        expect(request.headers.containsKey('Authorization'), false);
        return http.Response(
          jsonEncode({'available': true, 'mode': 'production'}),
          200,
        );
      });
      addTearDown(client.close);
      expect(
        await MercadoPagoCheckoutService.queryMode(
          'pizza-floripa',
          productionEnabled: true,
          testModeEnabled: false,
          client: client,
          getIdToken: () async =>
              throw StateError('Não deve exigir login para listar'),
        ),
        'production',
      );
    },
  );
  test('sandbox continua oculto sem usuário de teste autenticado', () async {
    var requests = 0;
    final client = MockClient((_) async {
      requests++;
      return http.Response('{}', 200);
    });
    addTearDown(client.close);
    expect(
      await MercadoPagoCheckoutService.queryMode(
        'pizza-floripa',
        productionEnabled: false,
        testModeEnabled: true,
        client: client,
        getIdToken: () async => null,
      ),
      isNull,
    );
    expect(requests, 0);
  });
  test(
    'não exibe loja desativada nem troca ambiente silenciosamente',
    () async {
      for (final body in [
        {'available': false, 'mode': 'production'},
        {'available': true, 'mode': 'test'},
      ]) {
        final client = MockClient(
          (_) async => http.Response(jsonEncode(body), 200),
        );
        expect(
          await MercadoPagoCheckoutService.queryMode(
            'pizza-floripa',
            productionEnabled: true,
            testModeEnabled: false,
            client: client,
          ),
          isNull,
        );
        client.close();
      }
    },
  );
  test(
    'testador autenticado envia token apenas na consulta do ambiente de teste',
    () async {
      final client = MockClient((request) async {
        expect(request.headers['Authorization'], 'Bearer tester-token');
        return http.Response(
          jsonEncode({'available': true, 'mode': 'test'}),
          200,
        );
      });
      addTearDown(client.close);
      expect(
        await MercadoPagoCheckoutService.queryMode(
          'pizza-floripa',
          productionEnabled: false,
          testModeEnabled: true,
          client: client,
          getIdToken: () async => 'tester-token',
        ),
        'test',
      );
    },
  );
}
