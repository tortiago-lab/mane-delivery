import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mane_delivery/widgets/restaurant/continuous_banner_pager.dart';

void main() {
  Future<void> open(
    WidgetTester tester, {
    required GlobalKey<ContinuousBannerPagerState> key,
    int count = 2,
    bool autoPlay = true,
    ValueChanged<int>? changed,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 180,
            child: ContinuousBannerPager(
              key: key,
              count: count,
              autoPlay: autoPlay,
              onIndexChanged: changed ?? (_) {},
              itemBuilder: (_, index) => Center(child: Text('Banner $index')),
            ),
          ),
        ),
      ),
    );
  }

  double physicalPage(WidgetTester tester) =>
      tester.widget<PageView>(find.byType(PageView)).controller!.page!;

  testWidgets('autoplay always advances, including last banner to first', (
    tester,
  ) async {
    final key = GlobalKey<ContinuousBannerPagerState>();
    final seen = <int>[];
    await open(tester, key: key, changed: seen.add);
    final start = physicalPage(tester);
    for (var i = 1; i <= 4; i++) {
      await tester.pump(const Duration(milliseconds: 2500));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(physicalPage(tester), closeTo(start + i, 0.01));
    }
    expect(seen, [1, 0, 1, 0]);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('next and previous cross the boundary in their own direction', (
    tester,
  ) async {
    final key = GlobalKey<ContinuousBannerPagerState>();
    final seen = <int>[];
    await open(tester, key: key, autoPlay: false, changed: seen.add);
    final start = physicalPage(tester);
    key.currentState!.previous();
    await tester.pumpAndSettle();
    expect(physicalPage(tester), closeTo(start - 1, 0.01));
    key.currentState!.next();
    await tester.pumpAndSettle();
    expect(physicalPage(tester), closeTo(start, 0.01));
    expect(seen, [1, 0]);
  });
  testWidgets('manual swipe past the last banner continues forward', (
    tester,
  ) async {
    final key = GlobalKey<ContinuousBannerPagerState>();
    await open(tester, key: key, autoPlay: false);
    final start = physicalPage(tester);
    for (var i = 1; i <= 3; i++) {
      await tester.drag(find.byType(PageView), const Offset(-700, 0));
      await tester.pumpAndSettle();
      expect(physicalPage(tester), closeTo(start + i, 0.01));
    }
  });
  testWidgets('single banner stays still and disposing removes autoplay', (
    tester,
  ) async {
    final key = GlobalKey<ContinuousBannerPagerState>();
    await open(tester, key: key, count: 1);
    final start = physicalPage(tester);
    await tester.pump(const Duration(seconds: 10));
    expect(physicalPage(tester), start);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
    expect(tester.takeException(), isNull);
  });
  testWidgets('repeated next clicks cannot cause a burst of transitions', (
    tester,
  ) async {
    final key = GlobalKey<ContinuousBannerPagerState>();
    await open(tester, key: key, autoPlay: false);
    final start = physicalPage(tester);
    key.currentState!.next();
    key.currentState!.next();
    key.currentState!.next();
    await tester.pumpAndSettle();
    expect(physicalPage(tester), closeTo(start + 1, 0.01));
  });
}
