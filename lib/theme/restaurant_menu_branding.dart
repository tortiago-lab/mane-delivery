import 'package:flutter/material.dart';

/// Optional menu accent, scoped to a single restaurant's settings document.
class RestaurantMenuBranding {
  const RestaurantMenuBranding._({
    required this.color,
    required this.configured,
  });

  static const defaults = RestaurantMenuBranding._(
    color: Color(0xFFFFC400),
    configured: false,
  );

  factory RestaurantMenuBranding.fromSettings(Map<String, dynamic>? settings) {
    final value = settings?['menuBrandColor'];
    if (value is! String) return defaults;
    final hex = value.trim();
    if (!RegExp(r'^#?[0-9a-fA-F]{6}$').hasMatch(hex)) return defaults;
    final rgb = hex.startsWith('#') ? hex.substring(1) : hex;
    return RestaurantMenuBranding._(
      color: Color(0xFF000000 | int.parse(rgb, radix: 16)),
      configured: true,
    );
  }

  final Color color;
  final bool configured;

  /// Preserve the legacy foreground, otherwise guarantee readable contrast.
  Color get onColor {
    if (!configured) return const Color(0xFF1C1C1C);
    return _contrast(color, Colors.black) >= _contrast(color, Colors.white)
        ? Colors.black
        : Colors.white;
  }

  /// Preserve the hue, darkening only when needed for text on white surfaces.
  Color get inkColor {
    if (!configured) return const Color(0xFF1C1C1C);
    if (_contrast(color, Colors.white) >= 4.5) return color;
    var low = 0.0;
    var high = 1.0;
    for (var i = 0; i < 24; i++) {
      final midpoint = (low + high) / 2;
      final candidate = Color.lerp(color, Colors.black, midpoint)!;
      if (_contrast(candidate, Colors.white) >= 4.5) {
        high = midpoint;
      } else {
        low = midpoint;
      }
    }
    return Color.lerp(color, Colors.black, high)!;
  }

  static double _contrast(Color first, Color second) {
    final a = first.computeLuminance();
    final b = second.computeLuminance();
    return a > b ? (a + 0.05) / (b + 0.05) : (b + 0.05) / (a + 0.05);
  }

  /// Change accent colors locally, retaining the app's typography and geometry.
  ThemeData theme(ThemeData base) {
    if (!configured) return base;
    final ink = inkColor;
    final filled = base.filledButtonTheme.style ?? const ButtonStyle();
    final elevated = base.elevatedButtonTheme.style ?? const ButtonStyle();
    final text = base.textButtonTheme.style ?? const ButtonStyle();
    final outlined = base.outlinedButtonTheme.style ?? const ButtonStyle();

    WidgetStateProperty<Color?> enabledColor(
      Color enabled,
      WidgetStateProperty<Color?>? previous,
    ) => WidgetStateProperty.resolveWith((states) {
      // Let the existing theme or Material defaults retain disabled styling.
      if (states.contains(WidgetState.disabled)) {
        return previous?.resolve(states);
      }
      return enabled;
    });

    ButtonStyle solidButton(ButtonStyle style) => style.copyWith(
      backgroundColor: enabledColor(color, style.backgroundColor),
      foregroundColor: enabledColor(onColor, style.foregroundColor),
      iconColor: enabledColor(onColor, style.iconColor),
    );

    final chipLabel =
        base.chipTheme.labelStyle ??
        base.textTheme.labelLarge ??
        const TextStyle();
    final chipColor = Color.alphaBlend(
      color.withValues(alpha: 0.14),
      Colors.white,
    );

    return base.copyWith(
      colorScheme: base.colorScheme.copyWith(
        primary: color,
        onPrimary: onColor,
      ),
      filledButtonTheme: FilledButtonThemeData(style: solidButton(filled)),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: solidButton(elevated),
      ),
      textButtonTheme: TextButtonThemeData(
        style: text.copyWith(
          foregroundColor: enabledColor(ink, text.foregroundColor),
          iconColor: enabledColor(ink, text.iconColor),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: outlined.copyWith(
          foregroundColor: enabledColor(ink, outlined.foregroundColor),
          iconColor: enabledColor(ink, outlined.iconColor),
          side: WidgetStateProperty.resolveWith((states) {
            final original = outlined.side?.resolve(states);
            if (states.contains(WidgetState.disabled)) return original;
            return (original ?? const BorderSide()).copyWith(color: ink);
          }),
        ),
      ),
      progressIndicatorTheme: base.progressIndicatorTheme.copyWith(color: ink),
      checkboxTheme: base.checkboxTheme.copyWith(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (!states.contains(WidgetState.disabled) &&
              states.contains(WidgetState.selected)) {
            return color;
          }
          return base.checkboxTheme.fillColor?.resolve(states);
        }),
        checkColor: enabledColor(onColor, base.checkboxTheme.checkColor),
      ),
      chipTheme: base.chipTheme.copyWith(
        selectedColor: chipColor,
        secondarySelectedColor: chipColor,
        color: WidgetStateProperty.resolveWith((states) {
          if (!states.contains(WidgetState.disabled) &&
              states.contains(WidgetState.selected)) {
            return chipColor;
          }
          return base.chipTheme.color?.resolve(states);
        }),
        checkmarkColor: ink,
        labelStyle: chipLabel.copyWith(
          color: WidgetStateColor.resolveWith((states) {
            if (!states.contains(WidgetState.disabled) &&
                states.contains(WidgetState.selected)) {
              return ink;
            }
            return WidgetStateProperty.resolveAs<Color?>(
                  chipLabel.color,
                  states,
                ) ??
                base.colorScheme.onSurface;
          }),
        ),
        secondaryLabelStyle: (base.chipTheme.secondaryLabelStyle ?? chipLabel)
            .copyWith(color: ink),
      ),
    );
  }
}
