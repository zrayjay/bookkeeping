import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_type.dart';

class AppTheme {
  static const canvas = Color(0xFFF3F6FB);
  static const surface = Color(0xFFFFFFFF);
  static const ink = Color(0xFF101828);
  static const muted = Color(0xFF667085);
  static const secondary = Color(0xFF475467);
  static const primary = Color(0xFF2F6BFF);
  static const primarySoft = Color(0xFFE8EFFF);
  static const income = Color(0xFF0E9F6E);
  static const expense = Color(0xFFFF5C39);
  static const pine = income;
  static const clay = expense;
  static const copper = Color(0xFFF5A524);
  static const line = Color(0xFFE6EAF0);
  static const chip = Color(0xFFF2F4F7);
  static const yellow = copper;
  static const yellowDeep = ink;
  static const brass = copper;
  static const forest = income;
  static const warning = copper;
  static const headerHint = secondary;
  static const serif = 'PingFang SC';
  static const display = 'PingFang SC';

  static List<BoxShadow> get cardShadow => const [
        BoxShadow(
          color: Color(0x14101828),
          blurRadius: 24,
          offset: Offset(0, 10),
        ),
      ];

  static ThemeData light() {
    const scheme = ColorScheme.light(
      primary: primary,
      onPrimary: Colors.white,
      secondary: income,
      onSecondary: Colors.white,
      error: expense,
      onError: Colors.white,
      surface: surface,
      onSurface: ink,
      outline: line,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: scheme,
      scaffoldBackgroundColor: canvas,
      canvasColor: canvas,
      splashFactory: InkRipple.splashFactory,
      textTheme: _textTheme(ink: ink, secondary: secondary),
      appBarTheme: const AppBarTheme(
        backgroundColor: canvas,
        foregroundColor: ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle: SystemUiOverlayStyle.dark,
        titleTextStyle: TextStyle(
          fontSize: AppType.nav,
          fontWeight: FontWeight.w700,
          color: ink,
        ),
      ),
      dividerTheme: const DividerThemeData(color: line, thickness: 1, space: 1),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: Colors.white,
          minimumSize: const Size(48, 52),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ink,
          minimumSize: const Size(48, 52),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          side: const BorderSide(color: line),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        labelStyle: const TextStyle(color: secondary),
        hintStyle: const TextStyle(color: muted),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: primary, width: 1.4),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: ink,
        contentTextStyle: const TextStyle(color: Colors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: chip,
        selectedColor: primary,
        side: BorderSide.none,
        labelStyle: const TextStyle(color: ink, fontWeight: FontWeight.w600),
        secondaryLabelStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: surface,
        elevation: 0,
        modalBarrierColor: Color(0x59000000),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
    );
  }

  static ThemeData dark() {
    const canvas = Color(0xFF111318);
    const surface = Color(0xFF1C1F26);
    const ink = Color(0xFFF5F7FA);
    const line = Color(0xFF2C3340);
    const scheme = ColorScheme.dark(
      primary: Color(0xFF6B93FF),
      onPrimary: Colors.white,
      secondary: Color(0xFF3DDC97),
      onSecondary: Colors.black,
      error: Color(0xFFFF6B6B),
      onError: Colors.white,
      surface: surface,
      onSurface: ink,
      outline: line,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: canvas,
      canvasColor: canvas,
      splashFactory: InkRipple.splashFactory,
      textTheme: _textTheme(ink: ink, secondary: const Color(0xFFB7C0CE)),
      appBarTheme: const AppBarTheme(
        backgroundColor: canvas,
        foregroundColor: ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: AppType.nav,
          fontWeight: FontWeight.w700,
          color: ink,
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: surface,
        elevation: 0,
        modalBarrierColor: Color(0x59000000),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
    );
  }

  static TextTheme _textTheme({
    required Color ink,
    required Color secondary,
  }) {
    return TextTheme(
      displaySmall: TextStyle(
        fontSize: AppType.input,
        height: 1.02,
        fontWeight: FontWeight.w700,
        color: ink,
        fontFeatures: AppType.tabular,
      ),
      headlineLarge: TextStyle(
        fontSize: AppType.display,
        height: 1.05,
        fontWeight: FontWeight.w700,
        color: ink,
        fontFeatures: AppType.tabular,
      ),
      headlineMedium: TextStyle(
        fontSize: AppType.page,
        fontWeight: FontWeight.w700,
        color: ink,
      ),
      titleMedium: TextStyle(
        fontSize: AppType.title,
        fontWeight: FontWeight.w700,
        color: ink,
      ),
      bodyLarge: TextStyle(fontSize: AppType.body, height: 1.45, color: ink),
      bodyMedium: TextStyle(fontSize: AppType.body, height: 1.45, color: ink),
      bodySmall: TextStyle(fontSize: AppType.caption, height: 1.4, color: secondary),
      labelLarge: TextStyle(
        fontSize: AppType.metric,
        fontWeight: FontWeight.w700,
        color: ink,
        fontFeatures: AppType.tabular,
      ),
    );
  }
}
