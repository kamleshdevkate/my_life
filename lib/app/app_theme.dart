import 'package:flutter/material.dart';

/// Shared colors and Material theme used by all MyLife screens.
abstract final class AppTheme {
  /// Main brand color used for primary buttons and selected controls.
  static const purple = Color(0xFF6652D9);

  /// Main text color for headings and emphasized labels.
  static const navy = Color(0xFF20233B);

  /// Color for amounts owed to the user and successful states.
  static const green = Color(0xFF25835B);

  /// Color for amounts the user owes and error states.
  static const red = Color(0xFFC44452);

  /// Default page background color.
  static const background = Color(0xFFF7F7FB);

  /// Creates the shared Material 3 theme and component styling.
  static ThemeData get light {
    final scheme = ColorScheme.fromSeed(seedColor: purple)
        .copyWith(primary: purple, surface: Colors.white, error: red);
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      appBarTheme: const AppBarTheme(
        backgroundColor: background,
        foregroundColor: navy,
        centerTitle: false,
        elevation: 0,
        titleTextStyle: TextStyle(
          color: navy,
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: Color(0xFFECECF3)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFFE4E4ED)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFFE4E4ED)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: purple, width: 1.5),
        ),
      ),
    );
  }
}
