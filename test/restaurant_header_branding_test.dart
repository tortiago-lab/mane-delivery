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
  for (final width in [320.0, 1100.0]) {
    for (final scale in [1.0, 1.8, 2.0]) {
      testWidgets(
        'long restaurant identity remains separated at $width / $scale',
        (tester) async {
          tester.view.physicalSize = Size(width, 1000);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          const name =
              'Restaurante Artesanal da Ilha com Hamburgueria, Pizzaria e Sabores Especiais do Nosso Bairro em Florianópolis';
          const category = 'Cozinha artesanal da casa';
          const afterHeader = ValueKey('content-after-restaurant-header');
          final topPadding = width < 600 ? 24.0 : 0.0;
          await tester.pumpWidget(
            MaterialApp(
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(scale),
                  padding: EdgeInsets.only(top: topPadding),
                ),
                child: child!,
              ),
              home: Scaffold(
                body: CustomScrollView(
                  slivers: [
                    RestaurantHeader(
                      restaurantName: name,
                      subtitle: category,
                      imageUrl: '',
                      isFavorite: false,
                      onFavoritePressed: () {},
                      onSharePressed: () {},
                    ),
                    const SliverToBoxAdapter(
                      child: SizedBox(key: afterHeader, height: 2000),
                    ),
                  ],
                ),
              ),
            ),
          );
          final titleRect = tester.getRect(find.text(name));
          final coverBottom = tester.getTopLeft(find.byKey(afterHeader)).dy;
          expect(titleRect.top, greaterThanOrEqualTo(0));
          expect(titleRect.bottom, lessThanOrEqualTo(coverBottom));
          if (width >= 600) {
            final categoryRect = tester.getRect(find.text(category));
            expect(
              categoryRect.top,
              greaterThanOrEqualTo(titleRect.bottom + 5),
            );
            expect(categoryRect.bottom, lessThanOrEqualTo(coverBottom));
          }
          expect(tester.takeException(), isNull);
          await tester.drag(
            find.byType(CustomScrollView),
            const Offset(0, -40),
          );
          await tester.pumpAndSettle();
          final badge = find.byKey(const ValueKey('restaurant-menu-badge'));
          if (badge.evaluate().isNotEmpty) {
            expect(
              tester.getRect(badge).overlaps(tester.getRect(find.text(name))),
              isFalse,
            );
          }
          expect(tester.takeException(), isNull);
          await tester.drag(
            find.byType(CustomScrollView),
            const Offset(0, -500),
          );
          await tester.pumpAndSettle();
          final collapsedTitle = tester.getRect(find.text(name));
          final toolbar = tester.widget<SliverAppBar>(
            find.byType(SliverAppBar),
          );
          expect(collapsedTitle.top, greaterThanOrEqualTo(topPadding));
          expect(
            collapsedTitle.bottom,
            lessThanOrEqualTo(topPadding + toolbar.toolbarHeight + 1),
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
