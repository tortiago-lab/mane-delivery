import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mane_delivery/screens/orders/order_tracking_screen.dart';
import 'package:mane_delivery/services/infinitepay_checkout_service.dart';

void main() {
  Future<void> showCard(
    WidgetTester tester,
    Future<void> Function(String orderId) resume,
  ) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: InfinitePayResumePaymentCard(
          orderId: 'existingOrder123',
          onResumePayment: resume,
        ),
      ),
    ),
  );

  testWidgets('resumes only the same saved order and blocks duplicate taps', (
    tester,
  ) async {
    final request = Completer<void>();
    final orderIds = <String>[];
    await showCard(tester, (orderId) {
      orderIds.add(orderId);
      return request.future;
    });
    expect(find.textContaining('confirmação automática'), findsOneWidget);
    expect(find.textContaining('Já realizei o pagamento'), findsNothing);

    await tester.tap(find.text('Continuar na InfinitePay'));
    await tester.tap(find.text('Continuar na InfinitePay'));
    await tester.pump();
    expect(orderIds, ['existingOrder123']);
    expect(find.text('Consultando pagamento...'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(
            find.byWidgetPredicate((widget) => widget is FilledButton),
          )
          .onPressed,
      isNull,
    );

    request.complete();
    await tester.pumpAndSettle();
    expect(find.text('Continuar na InfinitePay'), findsOneWidget);
    expect(find.text('Pagamento confirmado'), findsNothing);
  });

  for (final code in [
    'attempt_in_progress',
    'checkout_expired',
    'order_not_pending',
  ]) {
    testWidgets('$code keeps payment unconfirmed and stops further attempts', (
      tester,
    ) async {
      var requests = 0;
      await showCard(tester, (_) async {
        requests++;
        throw InfinitePayCheckoutException(
          'Consulte o restaurante antes de pagar.',
          code: code,
        );
      });
      await tester.tap(find.text('Continuar na InfinitePay'));
      await tester.pumpAndSettle();
      expect(
        find.text('Consulte o restaurante antes de pagar.'),
        findsOneWidget,
      );
      expect(find.text('Aguarde a conferência do pedido'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.byWidgetPredicate((widget) => widget is FilledButton),
            )
            .onPressed,
        isNull,
      );
      expect(requests, 1);
      expect(find.text('Pagamento confirmado'), findsNothing);
    });
  }

  testWidgets('connection error permits retry without exposing raw failures', (
    tester,
  ) async {
    var requests = 0;
    await showCard(tester, (_) async {
      requests++;
      throw StateError('private diagnostic data');
    });
    await tester.tap(find.text('Continuar na InfinitePay'));
    await tester.pumpAndSettle();
    expect(find.textContaining('neste mesmo pedido'), findsOneWidget);
    expect(find.textContaining('private diagnostic data'), findsNothing);
    await tester.tap(find.text('Continuar na InfinitePay'));
    await tester.pumpAndSettle();
    expect(requests, 2);
  });
}
