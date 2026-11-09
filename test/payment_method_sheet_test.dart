import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mane_delivery/widgets/checkout/payment_method_sheet.dart';

void main() {
  Future<void> openSheet(
    WidgetTester tester, {
    bool visible = true,
    bool enabled = false,
    bool mercadoPago = false,
    bool mercadoPagoLive = false,
    ValueChanged<String?>? onResult,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                final result = await showModalBottomSheet<String>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => PaymentMethodSheet(
                    selectedMethod: null,
                    mercadoPagoTestAvailable: mercadoPago,
                    mercadoPagoAvailable: mercadoPagoLive,
                    infinitePayVisible: visible,
                    infinitePayEnabled: enabled,
                    infinitePayMessage: enabled
                        ? 'Pix ou cartão'
                        : 'Aguardando ativação pelo administrador.',
                  ),
                );
                onResult?.call(result);
              },
              child: const Text('Pagar'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Pagar'));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'InfinitePay aparece com motivo enquanto bloqueada e não inicia pagamento',
    (tester) async {
      await openSheet(tester);
      expect(find.text('InfinitePay'), findsOneWidget);
      expect(
        find.text('Aguardando ativação pelo administrador.'),
        findsOneWidget,
      );
      await tester.tap(find.text('InfinitePay'));
      await tester.pumpAndSettle();
      expect(find.text('Forma de pagamento'), findsOneWidget);
      expect(find.text('Pix'), findsOneWidget);
      expect(find.text('Dinheiro'), findsOneWidget);
    },
  );

  testWidgets('quando habilitada devolve InfinitePay para o checkout', (
    tester,
  ) async {
    String? result;
    await openSheet(tester, enabled: true, onResult: (value) => result = value);
    await tester.tap(find.text('InfinitePay'));
    await tester.pumpAndSettle();
    expect(result, 'InfinitePay');
  });

  testWidgets('desativação explícita oculta InfinitePay e mantém Pix manual', (
    tester,
  ) async {
    String? result;
    await openSheet(
      tester,
      visible: false,
      onResult: (value) => result = value,
    );
    expect(find.text('InfinitePay'), findsNothing);
    await tester.tap(find.text('Pix'));
    await tester.pumpAndSettle();
    expect(result, 'Pix');
  });
  testWidgets('janela compacta permite rolar em telas baixas', (tester) async {
    tester.view.physicalSize = const Size(1036, 558);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    String? result;
    await openSheet(tester, enabled: true, onResult: (value) => result = value);
    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(find.byType(PaymentMethodSheet)).width,
      lessThanOrEqualTo(640),
    );
    final surface = find
        .descendant(
          of: find.byType(PaymentMethodSheet),
          matching: find.byType(ConstrainedBox),
        )
        .first;
    expect(tester.getSize(surface).width, lessThanOrEqualTo(480));
    await tester.ensureVisible(find.text('Dinheiro'));
    await tester.tap(find.text('Dinheiro'));
    await tester.pumpAndSettle();
    expect(result, 'Dinheiro');
  });
  testWidgets(
    'Mercado Pago permanece oculto até teste autorizado e retorna opção de simulação',
    (tester) async {
      await openSheet(tester, visible: false);
      expect(find.text('Mercado Pago (teste)'), findsNothing);
      Navigator.of(tester.element(find.byType(PaymentMethodSheet))).pop();
      await tester.pumpAndSettle();
      String? result;
      await openSheet(
        tester,
        visible: false,
        mercadoPago: true,
        onResult: (value) => result = value,
      );
      await tester.tap(find.text('Mercado Pago (teste)'));
      await tester.pumpAndSettle();
      expect(result, 'Mercado Pago (teste)');
    },
  );
  testWidgets(
    'produção agrupa pagamento online e oculta o Pix manual duplicado',
    (tester) async {
      String? result;
      await openSheet(
        tester,
        visible: false,
        mercadoPagoLive: true,
        onResult: (value) => result = value,
      );
      expect(find.text('Mercado Pago (teste)'), findsNothing);
      expect(find.text('Pix'), findsOneWidget);
      expect(find.text('Mercado Pago'), findsNothing);
      expect(find.text('Pagar agora'), findsOneWidget);
      expect(find.text('Pagar na entrega'), findsOneWidget);
      expect(find.text('Copie o código ou escaneie o QR Code'), findsOneWidget);
      await tester.tap(find.text('Pix'));
      await tester.pumpAndSettle();
      expect(result, 'Mercado Pago Pix');
    },
  );
  testWidgets('cartão na entrega mantém o método esperado pelo pedido', (
    tester,
  ) async {
    String? result;
    await openSheet(
      tester,
      visible: false,
      mercadoPagoLive: true,
      onResult: (value) => result = value,
    );
    await tester.ensureVisible(find.text('Cartão'));
    await tester.tap(find.text('Cartão'));
    await tester.pumpAndSettle();
    expect(result, 'Cartão de crédito');
  });
  testWidgets('cartão online usa o provedor sem virar cartão na entrega', (
    tester,
  ) async {
    String? result;
    await openSheet(
      tester,
      visible: false,
      mercadoPagoLive: true,
      onResult: (value) => result = value,
    );
    await tester.tap(find.text('Cartão online'));
    await tester.pumpAndSettle();
    expect(result, 'Mercado Pago');
  });
}
