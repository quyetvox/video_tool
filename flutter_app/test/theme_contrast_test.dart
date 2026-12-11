import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sub_video_desktop/theme/app_palette.dart';

double _linearize(int channel) {
  final c = channel / 255.0;
  return c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
}

double _relativeLuminance(Color color) {
  final r = _linearize(color.red);
  final g = _linearize(color.green);
  final b = _linearize(color.blue);
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

double _contrastRatio(Color fg, Color bg) {
  final l1 = _relativeLuminance(fg);
  final l2 = _relativeLuminance(bg);
  final lighter = math.max(l1, l2);
  final darker = math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  for (final entry in <String, AppThemeColors>{
    'dark': AppThemeColors.dark,
    'light': AppThemeColors.light,
  }.entries) {
    final mode = entry.key;
    final c = entry.value;

    group('WCAG contrast ($mode)', () {
      test('primary & secondary text meet AA (>= 4.5:1)', () {
        expect(_contrastRatio(c.text, c.surface), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(c.text, c.bg), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(c.text, c.inset), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(c.textSecondary, c.surface), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(c.textSecondary, c.bg), greaterThanOrEqualTo(4.5));
      });

      test('muted text meets >= 4.5 on surface and >= 3.0 on inset', () {
        expect(_contrastRatio(c.textMuted, c.surface), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(c.textMuted, c.inset), greaterThanOrEqualTo(3.0));
      });

      test('accent text & onAccent meet AA (>= 4.5:1)', () {
        expect(_contrastRatio(c.accentText, c.surface), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(c.onAccent, c.accent), greaterThanOrEqualTo(4.5));
      });

      test('semantic status & ai colors on surface meet AA (>= 4.5:1)', () {
        expect(_contrastRatio(c.success, c.surface), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(c.warning, c.surface), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(c.danger, c.surface), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(c.info, c.surface), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(c.ai, c.surface), greaterThanOrEqualTo(4.5));
      });

      test('console log colors on inset meet readability thresholds', () {
        expect(_contrastRatio(c.logTimestamp, c.inset), greaterThanOrEqualTo(3.0));
        expect(_contrastRatio(c.logInfo, c.inset), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(c.logProgress, c.inset), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(c.logSuccess, c.inset), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(c.logWarning, c.inset), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(c.logError, c.inset), greaterThanOrEqualTo(4.5));
      });
    });
  }
}
