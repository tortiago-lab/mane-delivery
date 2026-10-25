import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mane_delivery/widgets/restaurant/menu_category_button.dart';

void main() {
  testWidgets('troca a seleção e mantém os números separados dos nomes', (
    tester,
  ) async {
    var selected = 'Todos';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => Row(
              children: [
                for (final label in ['Todos', 'Combos'])
                  MenuCategoryButton(
                    label: label,
                    count: label == 'Todos' ? 12 : 2,
                    icon: Icons.restaurant,
                    selected: label == selected,
                    onTap: () => setState(() => selected = label),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    expect(find.text('12'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    await tester.tap(find.text('Combos'));
    await tester.pumpAndSettle();
    expect(selected, 'Combos');
    final button = tester.widget<MenuCategoryButton>(
      find.widgetWithText(MenuCategoryButton, 'Combos'),
    );
    expect(button.selected, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('suporta nome longo, fonte ampliada e navegação horizontal', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: Scaffold(
            body: SizedBox(
              height: 120,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  MenuCategoryButton(
                    label: 'Caseirinhos Especiais da Tai',
                    count: 10,
                    icon: Icons.storefront,
                    selected: true,
                    onTap: () {},
                  ),
                  MenuCategoryButton(
                    label: 'Combos',
                    count: 1,
                    icon: Icons.inventory_2,
                    selected: false,
                    onTap: () {},
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(
      find.bySemanticsLabel('Caseirinhos Especiais da Tai, 10 produtos'),
      findsOneWidget,
    );
    await tester.drag(find.byType(ListView), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(find.text('Combos').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });
}
