import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mane_delivery/screens/checkout/mercadopago_test_screen.dart';

void main() {
  Future<void> openPayment(
    WidgetTester tester, {
    required VoidCallback onCancelled,
    required VoidCallback onTrack,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Column(
              children: [
                const Text('Carrinho: 2 itens'),
                TextButton(
                  onPressed: () => openMercadoPagoPayment(
                    context,
                    orderId: 'same-pending-order',
                    initialPaymentMethod: 'pix',
                    onCancelled: onCancelled,
                    onTrack: onTrack,
                  ),
                  child: const Text('Retomar pagamento'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Retomar pagamento'));
    await tester.pumpAndSettle();
    expect(find.byType(MercadoPagoPaymentScreen), findsOneWidget);
  }

  testWidgets(
    'back from unpaid payment keeps cart and does not submit or cancel',
    (tester) async {
      var tracked = 0, cancelled = 0;
      await openPayment(
        tester,
        onTrack: () => tracked++,
        onCancelled: () => cancelled++,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Carrinho: 2 itens'), findsOneWidget);
      expect(tracked, 0);
      expect(cancelled, 0);
      await tester.tap(find.text('Retomar pagamento'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<MercadoPagoPaymentScreen>(
              find.byType(MercadoPagoPaymentScreen),
            )
            .orderId,
        'same-pending-order',
      );
    },
  );

  testWidgets('explicit tracking still advances the flow', (tester) async {
    var tracked = 0, cancelled = 0;
    await openPayment(
      tester,
      onTrack: () => tracked++,
      onCancelled: () => cancelled++,
    );
    Navigator.of(
      tester.element(find.byType(MercadoPagoPaymentScreen)),
    ).pop(true);
    await tester.pumpAndSettle();
    expect(tracked, 1);
    expect(cancelled, 0);
  });

  testWidgets(
    'verified cancellation only clears payment selection, not the cart',
    (tester) async {
      var tracked = 0, cancelled = 0;
      await openPayment(
        tester,
        onTrack: () => tracked++,
        onCancelled: () => cancelled++,
      );
      Navigator.of(
        tester.element(find.byType(MercadoPagoPaymentScreen)),
      ).pop(false);
      await tester.pumpAndSettle();
      expect(tracked, 0);
      expect(cancelled, 1);
      expect(find.text('Carrinho: 2 itens'), findsOneWidget);
    },
  );
}
