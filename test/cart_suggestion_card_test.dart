import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mane_delivery/models/product.dart';
import 'package:mane_delivery/widgets/cart/cart_suggestion_card.dart';

void main() {
  for (final width in [320.0, 390.0, 900.0]) {
    for (final scale in [1.0, 1.8]) {
      testWidgets(
        'cart suggestion fits $width px at text scale $scale without automatic additions',
        (tester) async {
          tester.view.physicalSize = Size(width, 900);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          var added = 0, dismissed = 0;
          await tester.pumpWidget(
            MaterialApp(
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: Scaffold(
                body: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: SizedBox(
                      width: 600,
                      child: CartSuggestionCard(
                        product: const Produto(
                          id: 1,
                          nome:
                              'Coca-Cola Original 2L para acompanhar seu pedido',
                          preco: 15,
                          imagem: '',
                          descricao: '',
                        ),
                        onAdd: () => added++,
                        onDismiss: () => dismissed++,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          expect(tester.takeException(), isNull);
          expect(find.text('Sugestão para seu pedido'), findsOneWidget);
          expect(find.text('Mané Inteligente'), findsNothing);
          expect(
            find.text('Opcional: este item ainda não está no carrinho.'),
            findsOneWidget,
          );
          expect(find.text('R\$ 15,00'), findsOneWidget);
          expect(added, 0);
          await tester.tap(find.text('Sugestão para seu pedido'));
          await tester.tap(find.text('R\$ 15,00'));
          expect(added, 0);
          expect(dismissed, 0);
          await tester.tap(find.text('Adicionar ao carrinho'));
          expect(added, 1);
          await tester.tap(find.byTooltip('Dispensar sugestão'));
          expect(dismissed, 1);
        },
      );
    }
  }
}
