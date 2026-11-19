import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mane_delivery/theme/restaurant_menu_branding.dart';

double contrast(Color first, Color second) {
  final a = first.computeLuminance();
  final b = second.computeLuminance();
  return a > b ? (a + 0.05) / (b + 0.05) : (b + 0.05) / (a + 0.05);
}

void main() {
  test('only a complete RGB hex string configures the menu', () {
    for (final value in ['#aB12Ef', 'AB12EF', '  #ab12ef  ']) {
      final branding = RestaurantMenuBranding.fromSettings({
        'menuBrandColor': value,
      });
      expect(branding.configured, isTrue);
      expect(branding.color, const Color(0xFFAB12EF));
    }
    for (final value in <dynamic>[
      null,
      '',
      '#',
      '#FFF',
      '12345',
      '1234567',
      '#12345678',
      '0x123456',
      '#GG1234',
      '123456\nABCDEF',
      0xFF123456,
      true,
      <String, dynamic>{'color': '#123456'},
      ['#123456'],
    ]) {
      expect(
        RestaurantMenuBranding.fromSettings({'menuBrandColor': value}),
        same(RestaurantMenuBranding.defaults),
      );
    }
    expect(
      RestaurantMenuBranding.fromSettings(null),
      same(RestaurantMenuBranding.defaults),
    );
    expect(
      RestaurantMenuBranding.fromSettings({}),
      same(RestaurantMenuBranding.defaults),
    );
  });

  test('legacy menus retain their original theme instance', () {
    final original = ThemeData(colorSchemeSeed: Colors.amber);
    final branding = RestaurantMenuBranding.defaults;
    expect(branding.configured, isFalse);
    expect(branding.color, const Color(0xFFFFC400));
    expect(branding.onColor, const Color(0xFF1C1C1C));
    expect(branding.inkColor, const Color(0xFF1C1C1C));
    expect(branding.theme(original), same(original));
  });

  test(
    'button foreground chooses the greater contrast and text stays accessible',
    () {
      for (final value in [
        '#FFFFFF',
        '#FFFF00',
        '#000000',
        '#001122',
        '#777777',
        '#00FF66',
        '#FF0000',
      ]) {
        final branding = RestaurantMenuBranding.fromSettings({
          'menuBrandColor': value,
        });
        final expected =
            contrast(branding.color, Colors.black) >=
                contrast(branding.color, Colors.white)
            ? Colors.black
            : Colors.white;
        expect(branding.onColor, expected);
        expect(
          contrast(branding.color, branding.onColor),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          contrast(branding.inkColor, Colors.white),
          greaterThanOrEqualTo(4.5),
        );
        if (contrast(branding.color, Colors.white) >= 4.5) {
          expect(branding.inkColor, branding.color);
        } else {
          expect(
            branding.inkColor.computeLuminance(),
            lessThan(branding.color.computeLuminance()),
          );
        }
      }
    },
  );

  test(
    'restaurant themes remain independent and preserve neutral surfaces and sizing',
    () {
      const padding = EdgeInsets.symmetric(horizontal: 31, vertical: 17);
      final original = ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.amber),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            padding: padding,
            minimumSize: const Size(90, 57),
            shape: const StadiumBorder(),
            textStyle: const TextStyle(
              fontFamily: 'RestaurantTestFont',
              fontSize: 17,
            ),
            disabledBackgroundColor: Colors.grey,
            disabledForegroundColor: Colors.white70,
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(side: const BorderSide(width: 2.5)),
        ),
      );
      final first = RestaurantMenuBranding.fromSettings({
        'menuBrandColor': '#004488',
      });
      final second = RestaurantMenuBranding.fromSettings({
        'menuBrandColor': '#EEBB00',
      });
      final firstTheme = first.theme(original);
      final secondTheme = second.theme(original);
      expect(firstTheme.colorScheme.primary, first.color);
      expect(secondTheme.colorScheme.primary, second.color);
      expect(firstTheme.colorScheme.onPrimary, first.onColor);
      expect(original.colorScheme.primary, isNot(first.color));
      expect(original.colorScheme.primary, isNot(second.color));
      expect(
        firstTheme.scaffoldBackgroundColor,
        original.scaffoldBackgroundColor,
      );
      expect(firstTheme.colorScheme.surface, original.colorScheme.surface);
      expect(firstTheme.colorScheme.secondary, original.colorScheme.secondary);
      expect(firstTheme.textTheme, original.textTheme);
      expect(firstTheme.appBarTheme, original.appBarTheme);
      final before = original.filledButtonTheme.style!;
      final after = firstTheme.filledButtonTheme.style!;
      expect(after.padding, before.padding);
      expect(after.minimumSize, before.minimumSize);
      expect(after.shape, before.shape);
      expect(after.textStyle, before.textStyle);
      const enabled = <WidgetState>{};
      const disabled = {WidgetState.disabled};
      expect(after.backgroundColor!.resolve(enabled), first.color);
      expect(after.foregroundColor!.resolve(enabled), first.onColor);
      expect(
        after.backgroundColor!.resolve(disabled),
        before.backgroundColor!.resolve(disabled),
      );
      expect(
        after.foregroundColor!.resolve(disabled),
        before.foregroundColor!.resolve(disabled),
      );
      expect(
        firstTheme.textButtonTheme.style!.foregroundColor!.resolve(enabled),
        first.inkColor,
      );
      final side = firstTheme.outlinedButtonTheme.style!.side!.resolve(
        enabled,
      )!;
      expect(side.width, 2.5);
      expect(side.color, first.inkColor);
      expect(firstTheme.progressIndicatorTheme.color, first.inkColor);
      expect(
        firstTheme.checkboxTheme.fillColor!.resolve({WidgetState.selected}),
        first.color,
      );
      expect(
        firstTheme.checkboxTheme.checkColor!.resolve({WidgetState.selected}),
        first.onColor,
      );
      expect(
        firstTheme.chipTheme.color!.resolve({WidgetState.selected}),
        isNotNull,
      );
      expect(
        firstTheme.chipTheme.color!.resolve(enabled),
        original.chipTheme.color?.resolve(enabled),
      );
    },
  );

  testWidgets(
    'local branding is inherited only by its own restaurant controls',
    (tester) async {
      final first = RestaurantMenuBranding.fromSettings({
        'menuBrandColor': '#004488',
      });
      final second = RestaurantMenuBranding.fromSettings({
        'menuBrandColor': '#FFCC00',
      });
      final original = ThemeData(colorSchemeSeed: Colors.amber);
      final seen = <String, ThemeData>{};
      Widget controls(String id) => Builder(
        builder: (context) {
          seen[id] = Theme.of(context);
          return Column(
            children: [
              FilledButton(onPressed: () {}, child: Text('$id pedido')),
              ChoiceChip(
                label: Text('$id categoria'),
                selected: true,
                onSelected: (_) {},
              ),
            ],
          );
        },
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: original,
          home: Scaffold(
            body: Column(
              children: [
                controls('app'),
                Theme(data: first.theme(original), child: controls('primeiro')),
                Theme(data: second.theme(original), child: controls('segundo')),
              ],
            ),
          ),
        ),
      );
      expect(seen['app']!.colorScheme.primary, original.colorScheme.primary);
      expect(seen['primeiro']!.colorScheme.primary, first.color);
      expect(seen['segundo']!.colorScheme.primary, second.color);
      expect(tester.takeException(), isNull);
    },
  );
}
