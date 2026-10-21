import 'package:flutter/material.dart';

class AppTheme {
  static ThemeData lightTheme = ThemeData(
    useMaterial3: true,

    scaffoldBackgroundColor: Colors.white,

    colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFFFFC400)),

    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,

      elevation: 0,

      iconTheme: IconThemeData(color: Color(0xFF1C1C1C)),

      titleTextStyle: TextStyle(
        color: Colors.black,

        fontSize: 20,

        fontWeight: FontWeight.bold,
      ),
    ),

    textTheme: const TextTheme(
      bodyLarge: TextStyle(fontSize: 16, color: Colors.black),

      bodyMedium: TextStyle(fontSize: 14, color: Colors.grey),

      titleLarge: TextStyle(
        fontSize: 22,

        fontWeight: FontWeight.bold,

        color: Colors.black,
      ),
    ),
  );
}
