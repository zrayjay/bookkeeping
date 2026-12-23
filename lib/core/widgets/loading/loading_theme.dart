import 'package:flutter/material.dart';

class LoadingTheme {
  const LoadingTheme({
    required this.primary,
    required this.canvas,
    required this.surface,
    required this.ink,
    required this.secondary,
    required this.muted,
    required this.line,
    required this.bone,
    required this.highlight,
    required this.danger,
    required this.chip,
  });

  final Color primary;
  final Color canvas;
  final Color surface;
  final Color ink;
  final Color secondary;
  final Color muted;
  final Color line;
  final Color bone;
  final Color highlight;
  final Color danger;
  final Color chip;

  static const delay = Duration(milliseconds: 160);
  static const minVisible = Duration(milliseconds: 280);
  static const fade = Duration(milliseconds: 180);
  static const shimmer = Duration(milliseconds: 1400);
  static const pulse = Duration(milliseconds: 900);

  static LoadingTheme of(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    if (dark) {
      return const LoadingTheme(
        primary: Color(0xFF6B93FF),
        canvas: Color(0xFF111318),
        surface: Color(0xFF1C1F26),
        ink: Color(0xFFF5F7FA),
        secondary: Color(0xFFB8C0CC),
        muted: Color(0xFF8B95A5),
        line: Color(0xFF2C3340),
        bone: Color(0xFF262B35),
        highlight: Color(0xFF343B48),
        danger: Color(0xFFFF6B6B),
        chip: Color(0xFF262B35),
      );
    }
    return const LoadingTheme(
      primary: Color(0xFF2F6BFF),
      canvas: Color(0xFFF3F6FB),
      surface: Color(0xFFFFFFFF),
      ink: Color(0xFF101828),
      secondary: Color(0xFF475467),
      muted: Color(0xFF667085),
      line: Color(0xFFE6EAF0),
      bone: Color(0xFFE8EDF5),
      highlight: Color(0xFFF7F9FC),
      danger: Color(0xFFFF5C39),
      chip: Color(0xFFF2F4F7),
    );
  }
}
