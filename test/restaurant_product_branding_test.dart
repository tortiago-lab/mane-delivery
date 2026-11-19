import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mane_delivery/models/product.dart';
import 'package:mane_delivery/screens/product/product_details_screen.dart';
import 'package:mane_delivery/theme/restaurant_menu_branding.dart';

const _extras = [
  AdicionalProduto(id: 1, nome: 'Bacon extra', preco: 5),
  AdicionalProduto(id: 2, nome: 'Queijo extra', preco: 3),
];

const _product = Produto(
  id: 101,
  nome: 'Hambúrguer da casa',
  descricao: 'Pão, carne e molho da casa.',
  preco: 29.90,
  imagem: '',
  adicionaisDisponiveis: _extras,
);

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  // Render the new scroll position before tapping, away from the fixed bars.
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pumpAndSettle();
  expect(finder.hitTestable(), findsOneWidget);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  final identities = <String, RestaurantMenuBranding>{
    'legado': RestaurantMenuBranding.defaults,
    'verde escuro': RestaurantMenuBranding.fromSettings({
      'menuBrandColor': '#284536',
    }),
    'amarelo claro': RestaurantMenuBranding.fromSettings({
      'menuBrandColor': '#FFF2B0',
    }),
  };

  for (final entry in identities.entries) {
    testWidgets(
      'brand ${entry.key} preserves required options, quantity and cart result',
      (tester) async {
        tester.view.physicalSize = const Size(390, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        ItemCarrinho? submitted;

        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () async {
                      submitted = await Navigator.of(context)
                          .push<ItemCarrinho>(
                            MaterialPageRoute(
                              builder: (_) => ProductDetailsScreen(
                                produto: _product,
                                branding: entry.value,
                                optionGroups: const [
                                  ProductOptionGroup(
                                    id: 'extras',
                                    nome: 'Escolha seu adicional',
                                    obrigatorio: true,
                                    minSelecoes: 1,
                                    maxSelecoes: 1,
                                    opcoes: _extras,
                                  ),
                                ],
                              ),
                            ),
                          );
                    },
                    child: const Text('Abrir produto'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Abrir produto'));
        await tester.pumpAndSettle();
        expect(find.text('Complete as opções obrigatórias'), findsOneWidget);
        await tester.tap(find.text('Complete as opções obrigatórias'));
        await tester.pumpAndSettle();
        expect(submitted, isNull);

        await _tapVisible(tester, find.text('Bacon extra'));
        expect(find.text('R\$ 34,90'), findsOneWidget);

        // Choosing a second item in a single-choice group replaces the first.
        await _tapVisible(tester, find.text('Queijo extra'));
        expect(find.text('R\$ 32,90'), findsOneWidget);
        expect(
          tester.widget<Icon>(find.byIcon(Icons.circle_rounded)).color,
          entry.value.onColor,
        );
        expect(
          find.byWidgetPredicate(
            (widget) =>
                widget is AnimatedContainer &&
                widget.constraints?.maxWidth == 25 &&
                (widget.decoration as BoxDecoration?)?.color ==
                    entry.value.color,
          ),
          findsOneWidget,
        );

        await _tapVisible(tester, find.byIcon(Icons.add_rounded));
        expect(find.text('R\$ 65,80'), findsOneWidget);
        await tester.enterText(find.byType(TextField), 'Molho separado');
        await tester.tap(find.text('Adicionar ao carrinho'));
        await tester.pumpAndSettle();

        expect(submitted, isNotNull);
        expect(submitted!.quantidade, 2);
        expect(submitted!.adicionaisSelecionados.single.id, 2);
        expect(
          submitted!.adicionaisSelecionados.single.nome,
          'Escolha seu adicional: Queijo extra',
        );
        expect(submitted!.observacao, 'Molho separado');
        expect(submitted!.valorTotal, closeTo(65.80, 0.001));
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'legacy extra selection still works without a branding argument',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: ProductDetailsScreen(produto: _product)),
      );
      await tester.pumpAndSettle();
      final screen = tester.widget<ProductDetailsScreen>(
        find.byType(ProductDetailsScreen),
      );
      expect(screen.branding, same(RestaurantMenuBranding.defaults));
      await _tapVisible(tester, find.text('Bacon extra'));
      expect(find.text('R\$ 34,90'), findsOneWidget);
      await _tapVisible(tester, find.text('Bacon extra'));
      expect(find.text('R\$ 34,90'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
