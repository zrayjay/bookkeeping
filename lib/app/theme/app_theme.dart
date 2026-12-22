import 'package:flutter/material.dart';

class AppTheme {
  static const ink = Color(0xFF1B1712);
  static const paper = Color(0xFFF6F0E6);
  static const card = Color(0xFFFFFBF5);
  static const copper = Color(0xFFB8612F);
  static const pine = Color(0xFF2F6B4F);
  static const clay = Color(0xFF8C3A2F);
  static const line = Color(0xFFE4D8C8);

  static ThemeData light() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: const ColorScheme.light(
        primary: copper,
        onPrimary: Colors.white,
        secondary: pine,
        surface: paper,
        onSurface: ink,
        error: clay,
      ),
      scaffoldBackgroundColor: paper,
    );
    return base.copyWith(
      appBarTheme: const AppBarTheme(
        backgroundColor: paper,
        foregroundColor: ink,
        elevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: card,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: line),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: card,
        indicatorColor: copper.withValues(alpha: 0.14),
        labelTextStyle: WidgetStateProperty.all(
          const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: copper,
          foregroundColor: Colors.white,
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
    );
  }
}
