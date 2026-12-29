import 'package:flutter/material.dart';

import 'app_theme.dart';

/// Shared type scale for amounts, titles, and captions.
///
/// Keep list amounts close to merchant names so a bill row can be scanned as
/// one line. Hero totals stay larger, but no longer overpower the list.
class AppType {
  AppType._();

  static const double caption = 12;
  static const double body = 14;
  static const double title = 16;
  static const double nav = 17;
  static const double page = 18;
  static const double metric = 15;
  static const double display = 22;
  static const double input = 28;

  static const tabular = [FontFeature.tabularFigures()];

  static TextStyle captionStyle({
    Color color = AppTheme.muted,
    FontWeight weight = FontWeight.w400,
    double height = 1.35,
  }) {
    return TextStyle(
      fontSize: caption,
      fontWeight: weight,
      color: color,
      height: height,
    );
  }

  static TextStyle bodyStyle({
    Color color = AppTheme.ink,
    FontWeight weight = FontWeight.w400,
    double height = 1.45,
  }) {
    return TextStyle(
      fontSize: body,
      fontWeight: weight,
      color: color,
      height: height,
    );
  }

  static TextStyle titleStyle({
    Color color = AppTheme.ink,
    FontWeight weight = FontWeight.w600,
  }) {
    return TextStyle(
      fontSize: title,
      fontWeight: weight,
      color: color,
    );
  }

  static TextStyle pageStyle({
    Color color = AppTheme.ink,
    FontWeight weight = FontWeight.w700,
  }) {
    return TextStyle(
      fontSize: page,
      fontWeight: weight,
      color: color,
      height: 1.1,
    );
  }

  static TextStyle metricStyle({
    Color color = AppTheme.ink,
    FontWeight weight = FontWeight.w700,
  }) {
    return TextStyle(
      fontSize: metric,
      fontWeight: weight,
      color: color,
      fontFeatures: tabular,
    );
  }

  static TextStyle amountStyle({
    Color color = AppTheme.ink,
    FontWeight weight = FontWeight.w700,
  }) {
    return TextStyle(
      fontSize: body,
      fontWeight: weight,
      color: color,
      fontFeatures: tabular,
    );
  }

  static TextStyle displayStyle({
    Color color = AppTheme.ink,
    FontWeight weight = FontWeight.w700,
  }) {
    return TextStyle(
      fontSize: display,
      fontWeight: weight,
      color: color,
      height: 1.05,
      fontFeatures: tabular,
    );
  }
}
