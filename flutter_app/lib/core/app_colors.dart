import 'package:flutter/material.dart';
import '../theme/app_palette.dart';

/// Compatibility alias for legacy code expecting AppFallbackPalette / AppColorTokens.
typedef AppFallbackPalette = AppThemeColors;
typedef AppColorTokens = AppThemeColors;

/// Centralized Color Tokens & Compatibility Shim for Sub-Video Desktop App.
/// New code should use `context.colors` (from `theme/app_palette.dart`).
class AppColors {
  // ── Engine Console Log Colors ──
  static const Color logTimestamp = Color(0xFF7A7D87);
  static const Color logInfo = Color(0xFFD1D5DB);
  static const Color logProgress = Color(0xFF38BDF8);
  static const Color logSuccess = Color(0xFF3FCF8E);
  static const Color logWarning = Color(0xFFF2B33D);
  static const Color logError = Color(0xFFF06A6A);

  /// Phân giải màu sắc trực quan chuẩn cho từng dòng log trong Engine Console.
  static Color resolveLogColor(
    String text, {
    String? type,
    bool isError = false,
    bool isSuccess = false,
    AppThemeColors? palette,
  }) {
    final cErr = palette?.logError ?? logError;
    final cSucc = palette?.logSuccess ?? logSuccess;
    final cWarn = palette?.logWarning ?? logWarning;
    final cProg = palette?.logProgress ?? logProgress;
    final cInfo = palette?.logInfo ?? logInfo;

    if (isError || type == 'stderr' || type == 'system-error') {
      return cErr;
    }

    final lower = text.toLowerCase();

    // 1. Error / Traceback
    if (lower.contains('traceback (most recent call last):') ||
        lower.contains('error:') ||
        lower.contains('exception:')) {
      return cErr;
    }

    // 2. Success / Completed
    if (isSuccess ||
        type == 'system-success' ||
        text.contains('🎉') ||
        text.contains('✔') ||
        text.contains('[✓]') ||
        lower.contains('completed successfully') ||
        lower.contains('hoàn tất') ||
        lower.contains('hoàn thành')) {
      return cSucc;
    }

    // 3. Warning (Vàng)
    if (type == 'system-warning' ||
        lower.contains('warning:') ||
        lower.contains('cảnh báo') ||
        lower.contains('userwarning') ||
        lower.contains('deprecationwarning') ||
        lower.contains('futurewarning')) {
      return cWarn;
    }

    // 4. Progress / Step Action (Xanh Cyan)
    if (text.contains('⚡') ||
        text.contains('→') ||
        text.contains('⏳') ||
        text.contains('[->]') ||
        text.contains('[Đoạn ') ||
        text.contains('[Chunk ') ||
        lower.contains('tiến độ') ||
        lower.contains('bắt đầu xử lý') ||
        lower.contains('executing ') ||
        lower.contains('finalizing output') ||
        lower.contains('trạng thái: running')) {
      return cProg;
    }

    // 5. Default Info / Regular Log
    return cInfo;
  }

  /// Automatically resolves to either Dark or Light palette based on active Theme.
  static bool isDark(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark;
  }

  /// Shortcut helper to access theme dynamic colors in any widget.
  static AppThemeColors of(BuildContext context) {
    return Theme.of(context).extension<AppThemeColors>() ??
        (isDark(context) ? AppThemeColors.dark : AppThemeColors.light);
  }
}
