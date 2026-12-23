import 'package:flutter/material.dart';

import 'app_theme.dart';

class AppOverlayColors {
  const AppOverlayColors({
    required this.surface,
    required this.ink,
    required this.secondary,
    required this.muted,
    required this.line,
    required this.chip,
    required this.primary,
    required this.primarySoft,
    required this.danger,
    required this.dangerSoft,
    required this.handle,
  });

  final Color surface;
  final Color ink;
  final Color secondary;
  final Color muted;
  final Color line;
  final Color chip;
  final Color primary;
  final Color primarySoft;
  final Color danger;
  final Color dangerSoft;
  final Color handle;

  static const light = AppOverlayColors(
    surface: Color(0xFFFFFFFF),
    ink: Color(0xFF101828),
    secondary: Color(0xFF475467),
    muted: Color(0xFF667085),
    line: Color(0xFFE6EAF0),
    chip: Color(0xFFF2F4F7),
    primary: AppTheme.primary,
    primarySoft: AppTheme.primarySoft,
    danger: Color(0xFFE5484D),
    dangerSoft: Color(0xFFFFF1F1),
    handle: Color(0xFFD0D5DD),
  );

  static const dark = AppOverlayColors(
    surface: Color(0xFF1C1F26),
    ink: Color(0xFFF5F7FA),
    secondary: Color(0xFFB8C0CC),
    muted: Color(0xFF8B95A5),
    line: Color(0xFF2C3340),
    chip: Color(0xFF262B35),
    primary: Color(0xFF6B93FF),
    primarySoft: Color(0xFF243152),
    danger: Color(0xFFFF6B6B),
    dangerSoft: Color(0xFF3A2426),
    handle: Color(0xFF4B5565),
  );

  static AppOverlayColors of(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }
}
