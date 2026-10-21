import 'package:flutter/material.dart';

class AppTheme {
  // Identidade visual oficial do Mané Delivery.
  static const Color primaryColor = Color(0xFFFFC400);
  static const Color primaryDarkColor = Color(0xFF1C1C1C);
  static const Color accentColor = Color(0xFFFFC400);
  static const Color accentDarkColor = Color(0xFF1C1C1C);
  static const Color backgroundColor = Color(0xFFFFFFFF);
  static const Color textColor = Color(0xFF1B1B1B);
  static const Color mutedColor = Color(0xFF74777C);

  static const Color iconPrimaryColor = primaryColor;
  static const Color iconAccentColor = accentDarkColor;

  static final ColorScheme _lightColorScheme =
      ColorScheme.fromSeed(
        seedColor: primaryColor,
        brightness: Brightness.light,
      ).copyWith(
        primary: primaryColor,
        onPrimary: primaryDarkColor,
        primaryContainer: const Color(0xFFFFF4C2),
        onPrimaryContainer: primaryDarkColor,
        secondary: accentColor,
        onSecondary: primaryDarkColor,
        secondaryContainer: const Color(0xFFFFF2BE),
        onSecondaryContainer: primaryDarkColor,
        surface: Colors.white,
        onSurface: textColor,
        error: const Color(0xFFB42318),
        onError: Colors.white,
        outline: const Color(0xFFE8E8E8),
      );

  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: _lightColorScheme,
      primaryColor: primaryColor,
      scaffoldBackgroundColor: backgroundColor,
      canvasColor: backgroundColor,
      cardColor: Colors.white,

      splashColor: accentColor.withValues(alpha: 0.14),
      highlightColor: primaryColor.withValues(alpha: 0.06),

      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        foregroundColor: primaryColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        iconTheme: IconThemeData(color: iconPrimaryColor, size: 24),
        actionsIconTheme: IconThemeData(color: iconPrimaryColor, size: 24),
        titleTextStyle: TextStyle(
          color: textColor,
          fontSize: 20,
          fontWeight: FontWeight.w900,
          letterSpacing: -0.25,
        ),
      ),

      iconTheme: const IconThemeData(color: iconPrimaryColor, size: 23),

      primaryIconTheme: const IconThemeData(color: iconPrimaryColor, size: 23),

      textTheme: const TextTheme(
        displayLarge: TextStyle(
          color: textColor,
          fontSize: 34,
          fontWeight: FontWeight.w900,
          height: 1.1,
        ),
        displayMedium: TextStyle(
          color: textColor,
          fontSize: 30,
          fontWeight: FontWeight.w900,
          height: 1.1,
        ),
        displaySmall: TextStyle(
          color: textColor,
          fontSize: 26,
          fontWeight: FontWeight.w900,
          height: 1.1,
        ),
        headlineLarge: TextStyle(
          color: textColor,
          fontSize: 25,
          fontWeight: FontWeight.w900,
          height: 1.15,
        ),
        headlineMedium: TextStyle(
          color: textColor,
          fontSize: 22,
          fontWeight: FontWeight.w900,
          height: 1.15,
        ),
        headlineSmall: TextStyle(
          color: textColor,
          fontSize: 20,
          fontWeight: FontWeight.w900,
          height: 1.2,
        ),
        titleLarge: TextStyle(
          color: textColor,
          fontSize: 20,
          fontWeight: FontWeight.w900,
          height: 1.2,
        ),
        titleMedium: TextStyle(
          color: textColor,
          fontSize: 17,
          fontWeight: FontWeight.w800,
          height: 1.25,
        ),
        titleSmall: TextStyle(
          color: textColor,
          fontSize: 14,
          fontWeight: FontWeight.w800,
          height: 1.25,
        ),
        bodyLarge: TextStyle(
          color: textColor,
          fontSize: 16,
          fontWeight: FontWeight.w500,
          height: 1.45,
        ),
        bodyMedium: TextStyle(
          color: mutedColor,
          fontSize: 14,
          fontWeight: FontWeight.w500,
          height: 1.4,
        ),
        bodySmall: TextStyle(
          color: mutedColor,
          fontSize: 12,
          fontWeight: FontWeight.w500,
          height: 1.35,
        ),
        labelLarge: TextStyle(
          color: textColor,
          fontSize: 15,
          fontWeight: FontWeight.w900,
        ),
        labelMedium: TextStyle(
          color: mutedColor,
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
        labelSmall: TextStyle(
          color: mutedColor,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),

      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        hintStyle: const TextStyle(
          color: mutedColor,
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
        labelStyle: const TextStyle(
          color: mutedColor,
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
        floatingLabelStyle: const TextStyle(
          color: primaryColor,
          fontSize: 14,
          fontWeight: FontWeight.w800,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: Color(0xFFDCE5E6)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: Color(0xFFDCE5E6)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: primaryColor, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: Color(0xFFB42318)),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: Color(0xFFB42318), width: 1.6),
        ),
      ),

      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primaryColor,
          foregroundColor: primaryDarkColor,
          disabledBackgroundColor: const Color(0xFFB4C0C2),
          disabledForegroundColor: Colors.white,
          minimumSize: const Size(0, 54),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 15),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
      ),

      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: accentColor,
          foregroundColor: primaryDarkColor,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          minimumSize: const Size(0, 52),
          padding: const EdgeInsets.symmetric(horizontal: 21, vertical: 14),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(17),
          ),
        ),
      ),

      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: primaryColor,
          side: const BorderSide(color: primaryColor, width: 1.2),
          minimumSize: const Size(0, 50),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),

      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primaryColor,
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),

      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: accentColor,
        foregroundColor: primaryDarkColor,
        elevation: 4,
        focusElevation: 5,
        hoverElevation: 5,
      ),

      snackBarTheme: SnackBarThemeData(
        backgroundColor: primaryDarkColor,
        contentTextStyle: const TextStyle(
          color: Colors.white,
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
        actionTextColor: accentColor,
        behavior: SnackBarBehavior.floating,
        elevation: 5,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),

      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.white,
        modalBackgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        showDragHandle: false,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
        ),
      ),

      dividerTheme: const DividerThemeData(
        color: Color(0xFFE1E8E9),
        thickness: 1,
        space: 1,
      ),

      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: accentColor,
        linearTrackColor: Color(0xFFDDE7E8),
        circularTrackColor: Color(0xFFDDE7E8),
      ),

      listTileTheme: const ListTileThemeData(
        iconColor: iconPrimaryColor,
        textColor: textColor,
        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      ),

      chipTheme: ChipThemeData(
        backgroundColor: Colors.white,
        selectedColor: primaryColor,
        disabledColor: const Color(0xFFE4EAEA),
        labelStyle: const TextStyle(
          color: textColor,
          fontSize: 13,
          fontWeight: FontWeight.w800,
        ),
        secondaryLabelStyle: const TextStyle(
          color: Colors.white,
          fontSize: 13,
          fontWeight: FontWeight.w900,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        side: const BorderSide(color: Color(0xFFDCE4E5)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        showCheckmark: false,
      ),

      textSelectionTheme: TextSelectionThemeData(
        cursorColor: primaryColor,
        selectionColor: accentColor.withValues(alpha: 0.35),
        selectionHandleColor: primaryColor,
      ),
    );
  }
}
