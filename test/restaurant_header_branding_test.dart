import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mane_delivery/theme/restaurant_menu_branding.dart';
import 'package:mane_delivery/widgets/restaurant/restaurant_header.dart';

void main() {
  for (final hex in [null, '#284536', '#FFF0A0']) {
    for (final width in [320.0, 1100.0]) {
      testWidgets('header preserves actions with brand $hex at $width', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final brand = RestaurantMenuBranding.fromSettings({
          'menuBrandColor': hex,
        });
        var favorites = 0, shares = 0;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: CustomScrollView(
                slivers: [
                  RestaurantHeader(
                    restaurantName: 'Restaurante da Ilha',
                    imageUrl: '',
                    branding: brand,
                    isFavorite: false,
                    onFavoritePressed: () => favorites++,
                    onSharePressed: () => shares++,
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 2000)),
                ],
              ),
            ),
          ),
        );
        expect(
          find.byWidgetPredicate(
            (widget) => widget is ColoredBox && widget.color == brand.color,
          ),
          findsWidgets,
        );
        expect(tester.takeException(), isNull);
        await tester.tap(find.byTooltip('Compartilhar'));
        await tester.tap(find.byTooltip('Adicionar aos favoritos'));
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -450));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Compartilhar'));
        await tester.tap(find.byTooltip('Adicionar aos favoritos'));
        expect(shares, 2);
        expect(favorites, 2);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
