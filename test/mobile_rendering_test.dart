import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mane_delivery/services/product_image_url.dart';
import 'package:mane_delivery/widgets/restaurant/continuous_banner_pager.dart';
import 'package:mane_delivery/widgets/restaurant/restaurant_header.dart';

void main() {
  test('image budgets cap high-density displays and share nearby sizes', () {
    expect(imageDecodeWidth(100, 4, maximumWidth: 600), 256);
    expect(imageDecodeWidth(101, 4, maximumWidth: 600), 256);
    expect(imageDecodeWidth(2000, 3), 1600);
    expect(imageDecodeWidth(400, 1), 448);
    expect(imageDecodeWidth(double.infinity, double.nan), 448);
  });

  test('only plain Cloudinary uploads are resized without cropping', () {
    const url = 'https://res.cloudinary.com/demo/image/upload/v123/banner.jpg';
    final resized = productImageUrl(url, maximumWidth: 832);
    expect(resized, contains('/f_auto,q_auto:good,c_limit,w_832/v123/'));
    expect(
      productImageUrl(resized, maximumWidth: 256),
      productImageUrl(url, maximumWidth: 256),
    );
    expect(productImageUrl(url, maximumWidth: 5000), contains('w_1600/'));
    for (final untouched in [
      '$url?signature=private',
      url.replaceFirst('/v123/', '/s--signed--/v123/'),
      url.replaceFirst('/v123/', '/c_crop,w_80/v123/'),
      url.replaceFirst('res.cloudinary.com', 'storage.googleapis.com'),
    ]) {
      expect(productImageUrl(untouched, maximumWidth: 256), untouched);
    }
  });

  testWidgets('autoplay updates dots without rebuilding the catalog', (
    tester,
  ) async {
    final page = ValueNotifier<int>(0);
    var catalogBuilds = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            catalogBuilds++;
            return Column(
              children: [
                SizedBox(
                  height: 140,
                  child: ContinuousBannerPager(
                    count: 2,
                    onIndexChanged: (index) => page.value = index,
                    itemBuilder: (_, index) => Text('Banner $index'),
                  ),
                ),
                BannerPageIndicator(page: page, count: 2, color: Colors.amber),
                const Text('Cardápio'),
              ],
            );
          },
        ),
      ),
    );
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 2500));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      final widths = tester
          .widgetList<AnimatedContainer>(
            find.descendant(
              of: find.byType(BannerPageIndicator),
              matching: find.byType(AnimatedContainer),
            ),
          )
          .map((dot) => dot.constraints!.maxWidth)
          .toList();
      expect(widths[page.value], 24);
    }
    expect(catalogBuilds, 1);
    await tester.pumpWidget(const SizedBox());
    page.dispose();
  });

  testWidgets('header touch actions work after collapsing without blur', (
    tester,
  ) async {
    var favorites = 0, shares = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomScrollView(
            slivers: [
              RestaurantHeader(
                restaurantName: 'Pizza Floripa',
                imageUrl: '',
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
    expect(find.byType(BackdropFilter), findsNothing);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -450));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Compartilhar'));
    await tester.tap(find.byTooltip('Adicionar aos favoritos'));
    expect(shares, 1);
    expect(favorites, 1);
    expect(tester.takeException(), isNull);
  });
}
