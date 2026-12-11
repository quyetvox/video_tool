import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sub_video_desktop/core/providers.dart';
import 'package:sub_video_desktop/theme/app_theme.dart';

Map<String, Color> _paletteFields(AppThemeColors c) => {
      'bg': c.bg,
      'surface': c.surface,
      'surfaceRaised': c.surfaceRaised,
      'inset': c.inset,
      'border': c.border,
      'borderStrong': c.borderStrong,
      'text': c.text,
      'textSecondary': c.textSecondary,
      'textMuted': c.textMuted,
      'accent': c.accent,
      'accentText': c.accentText,
      'onAccent': c.onAccent,
      'success': c.success,
      'warning': c.warning,
      'danger': c.danger,
      'info': c.info,
      'ai': c.ai,
      'canvasBg': c.canvasBg,
      'trackVideo': c.trackVideo,
      'trackAudio': c.trackAudio,
      'trackSfx': c.trackSfx,
      'trackMusic': c.trackMusic,
      'trackSubtitle': c.trackSubtitle,
      'trackCut': c.trackCut,
      'logTimestamp': c.logTimestamp,
      'logInfo': c.logInfo,
      'logProgress': c.logProgress,
      'logSuccess': c.logSuccess,
      'logWarning': c.logWarning,
      'logError': c.logError,
    };

void main() {
  test('dark and light palettes expose the exact same 30 color fields', () {
    final darkMap = _paletteFields(AppThemeColors.dark);
    final lightMap = _paletteFields(AppThemeColors.light);

    expect(darkMap.keys.toList(), equals(lightMap.keys.toList()));
    expect(darkMap.length, 30);
    expect(AppThemeColors.dark.bg, isNot(equals(AppThemeColors.light.bg)));
    expect(AppThemeColors.dark.surface, isNot(equals(AppThemeColors.light.surface)));
    expect(AppThemeColors.dark.text, isNot(equals(AppThemeColors.light.text)));
    expect(AppThemeColors.dark.canvasBg, equals(AppThemeColors.light.canvasBg));
  });

  test('lerp(0) == a and lerp(1) == b for all palette fields', () {
    const a = AppThemeColors.dark;
    const b = AppThemeColors.light;

    final atZero = a.lerp(b, 0.0);
    final atOne = a.lerp(b, 1.0);
    final withNull = a.lerp(null, 0.5);

    expect(_paletteFields(atZero), equals(_paletteFields(a)));
    expect(_paletteFields(atOne), equals(_paletteFields(b)));
    expect(_paletteFields(withNull), equals(_paletteFields(a)));
  });

  test('copyWith overrides targeted field only', () {
    const custom = Color(0xFF123456);
    final updated = AppThemeColors.dark.copyWith(accent: custom);
    expect(updated.accent, equals(custom));
    expect(updated.bg, equals(AppThemeColors.dark.bg));
    expect(updated.text, equals(AppThemeColors.dark.text));
  });

  test('AppTheme builds dark and light ThemeData with extensions and Inter font', () {
    final dark = AppTheme.darkTheme;
    final light = AppTheme.lightTheme;

    expect(dark.brightness, Brightness.dark);
    expect(light.brightness, Brightness.light);
    expect(dark.scaffoldBackgroundColor, AppThemeColors.dark.bg);
    expect(light.scaffoldBackgroundColor, AppThemeColors.light.bg);
    expect(dark.extension<AppThemeColors>(), isNotNull);
    expect(light.extension<AppThemeColors>(), isNotNull);
    expect(dark.textTheme.bodyMedium?.fontFamily, 'Inter');
    expect(light.textTheme.bodyMedium?.fontFamily, 'Inter');
  });

  test('ThemeModeNotifier defaults to system and persists system/light/dark', () async {
    SharedPreferences.setMockInitialValues({});
    final notifier = ThemeModeNotifier();
    expect(notifier.state, ThemeMode.system);

    await notifier.setThemeMode(ThemeMode.light);
    expect(notifier.state, ThemeMode.light);

    await notifier.setThemeMode(ThemeMode.dark);
    expect(notifier.state, ThemeMode.dark);

    await notifier.setThemeMode(ThemeMode.system);
    expect(notifier.state, ThemeMode.system);
  });
}
