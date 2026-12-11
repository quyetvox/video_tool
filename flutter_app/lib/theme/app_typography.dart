import 'package:flutter/material.dart';
import 'app_palette.dart';

/// Typography tokens for Sub-Video AI ("Hairline" Design System v2).
/// Uses bundled Inter (UI) and JetBrainsMono (code/timecodes/numbers) with
/// weights restricted to 400, 500, and 600.
class AppText {
  static const String uiFontFamily = 'Inter';
  static const String monoFontFamily = 'JetBrainsMono';

  final Color _defaultColor;

  const AppText._(this._defaultColor);

  factory AppText.of(BuildContext context) {
    return AppText._(context.colors.text);
  }

  factory AppText.fromColors(AppThemeColors c) {
    return AppText._(c.text);
  }

  /// 10 / 14 · w500 — Overline nav group, badge, secondary tooltip
  TextStyle get caption => TextStyle(
        fontFamily: uiFontFamily,
        fontSize: 10,
        height: 14 / 10,
        fontWeight: FontWeight.w500,
        color: _defaultColor,
      );

  /// 11 / 16 · w500 — Form label, table header, chip, compact button
  TextStyle get label => TextStyle(
        fontFamily: uiFontFamily,
        fontSize: 11,
        height: 16 / 11,
        fontWeight: FontWeight.w500,
        color: _defaultColor,
      );

  /// 12 / 18 · w400 — Default app body, input, table cell
  TextStyle get body => TextStyle(
        fontFamily: uiFontFamily,
        fontSize: 12,
        height: 18 / 12,
        fontWeight: FontWeight.w400,
        color: _defaultColor,
      );

  /// 12 / 18 · w600 — Button label, active nav item, row title
  TextStyle get bodyStrong => TextStyle(
        fontFamily: uiFontFamily,
        fontSize: 12,
        height: 18 / 12,
        fontWeight: FontWeight.w600,
        color: _defaultColor,
      );

  /// 13 / 18 · w600 — Section card title, sub-header
  TextStyle get subtitle => TextStyle(
        fontFamily: uiFontFamily,
        fontSize: 13,
        height: 18 / 13,
        fontWeight: FontWeight.w600,
        color: _defaultColor,
      );

  /// 14 / 20 · w600 — Dialog title, tool name
  TextStyle get title => TextStyle(
        fontFamily: uiFontFamily,
        fontSize: 14,
        height: 20 / 14,
        fontWeight: FontWeight.w600,
        color: _defaultColor,
      );

  /// 16 / 22 · w600 — Empty state, splash, onboarding
  TextStyle get heading => TextStyle(
        fontFamily: uiFontFamily,
        fontSize: 16,
        height: 22 / 16,
        fontWeight: FontWeight.w600,
        color: _defaultColor,
      );

  /// 20 / 28 · w600 — Large display / landing empty state
  TextStyle get display => TextStyle(
        fontFamily: uiFontFamily,
        fontSize: 20,
        height: 28 / 20,
        fontWeight: FontWeight.w600,
        color: _defaultColor,
      );

  /// Monospace helper (JetBrainsMono) with tabular figures for timecodes, logs, YAML.
  TextStyle mono({
    double size = 12,
    FontWeight weight = FontWeight.w400,
    Color? color,
    double? height,
  }) {
    return TextStyle(
      fontFamily: monoFontFamily,
      fontSize: size,
      height: height ?? (size <= 11 ? 16 / size : 18 / size),
      fontWeight: weight,
      color: color ?? _defaultColor,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }

  /// Tabular numeric helper (Inter) so counters/metrics do not jitter.
  TextStyle num({
    double size = 12,
    FontWeight weight = FontWeight.w500,
    Color? color,
    double? height,
  }) {
    return TextStyle(
      fontFamily: uiFontFamily,
      fontSize: size,
      height: height ?? (size <= 11 ? 16 / size : 18 / size),
      fontWeight: weight,
      color: color ?? _defaultColor,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }

  /// Builds Material [TextTheme] mapped to Hairline typography tokens.
  static TextTheme buildTextTheme(AppThemeColors c) {
    final t = AppText.fromColors(c);
    return TextTheme(
      displaySmall: t.display,
      headlineMedium: t.heading,
      headlineSmall: t.heading,
      titleLarge: t.title,
      titleMedium: t.subtitle,
      titleSmall: t.bodyStrong,
      bodyLarge: t.body,
      bodyMedium: t.body,
      bodySmall: t.label.copyWith(color: c.textSecondary),
      labelLarge: t.bodyStrong,
      labelMedium: t.label,
      labelSmall: t.caption.copyWith(color: c.textSecondary),
    );
  }
}
