import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mane_delivery/widgets/restaurant/restaurant_summary.dart';

void main() {
  for (final width in [320.0, 390.0, 1100.0]) {
    for (final scale in [1.0, 1.8]) {
      testWidgets(
        'restaurant summary keeps information readable at $width / $scale',
        (tester) async {
          tester.view.physicalSize = Size(width, 1000);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          var info = 0, shared = 0;
          await tester.pumpWidget(
            MaterialApp(
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: Scaffold(
                body: RestaurantSummary(
                  name: 'Pizza Floripa e restaurante com nome comprido',
                  category: 'Pizzas',
                  deliveryTime: '30–35 min',
                  isOpen: true,
                  onInformation: () => info++,
                  onShare: () => shared++,
                ),
              ),
            ),
          );
          expect(tester.takeException(), isNull);
          expect(find.text('Aberto agora'), findsOneWidget);
          expect(find.text('Entrega calculada pelo endereço'), findsOneWidget);
          expect(find.textContaining('R\$'), findsNothing);
          expect(find.text('Pedido mínimo'), findsNothing);
          await tester.tap(find.text('Informações'));
          expect(info, 1);
          await tester.tap(find.text('Compartilhar'));
          expect(shared, 1);
        },
      );
    }
  }
  testWidgets('closed restaurant is visibly identified', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RestaurantSummary(
            name: 'Pizza Floripa',
            category: '',
            deliveryTime: 'A consultar',
            isOpen: false,
            onInformation: () {},
            onShare: () {},
          ),
        ),
      ),
    );
    expect(find.text('Fechado'), findsOneWidget);
    expect(find.text('Aberto agora'), findsNothing);
  });
}
