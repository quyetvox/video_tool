import 'package:flutter/material.dart';
import 'app_typography.dart';

/// Semantic color palette for Sub-Video AI ("Hairline" Design System v2).
class AppThemeColors extends ThemeExtension<AppThemeColors> {
  final Color bg;
  final Color surface;
  final Color surfaceRaised;
  final Color inset;
  final Color border;
  final Color borderStrong;
  final Color text;
  final Color textSecondary;
  final Color textMuted;
  final Color accent;
  final Color accentText;
  final Color onAccent;
  final Color success;
  final Color warning;
  final Color danger;
  final Color info;
  final Color ai;
  final Color canvasBg;

  // Timeline track colors
  final Color trackVideo;
  final Color trackAudio;
  final Color trackSfx;
  final Color trackMusic;
  final Color trackSubtitle;
  final Color trackCut;

  // Console log colors
  final Color logTimestamp;
  final Color logInfo;
  final Color logProgress;
  final Color logSuccess;
  final Color logWarning;
  final Color logError;

  const AppThemeColors({
    required this.bg,
    required this.surface,
    required this.surfaceRaised,
    required this.inset,
    required this.border,
    required this.borderStrong,
    required this.text,
    required this.textSecondary,
    required this.textMuted,
    required this.accent,
    required this.accentText,
    required this.onAccent,
    required this.success,
    required this.warning,
    required this.danger,
    required this.info,
    required this.ai,
    required this.canvasBg,
    required this.trackVideo,
    required this.trackAudio,
    required this.trackSfx,
    required this.trackMusic,
    required this.trackSubtitle,
    required this.trackCut,
    required this.logTimestamp,
    required this.logInfo,
    required this.logProgress,
    required this.logSuccess,
    required this.logWarning,
    required this.logError,
  });

  static const dark = AppThemeColors(
    bg: Color(0xFF0B0C0F),
    surface: Color(0xFF121317),
    surfaceRaised: Color(0xFF181A1F),
    inset: Color(0xFF0E0F12),
    border: Color(0xFF22252C),
    borderStrong: Color(0xFF2E323B),
    text: Color(0xFFECEDEF),
    textSecondary: Color(0xFFA1A4AD),
    textMuted: Color(0xFF7A7D87),
    accent: Color(0xFFF5A623),
    accentText: Color(0xFFF5A623),
    onAccent: Color(0xFF1A1202),
    success: Color(0xFF3FCF8E),
    warning: Color(0xFFF2B33D),
    danger: Color(0xFFF06A6A),
    info: Color(0xFF5AA9F7),
    ai: Color(0xFFA78BFA),
    canvasBg: Color(0xFF0A0A0C),
    trackVideo: Color(0xFF3B82F6),
    trackAudio: Color(0xFF10B981),
    trackSfx: Color(0xFFF59E0B),
    trackMusic: Color(0xFFA78BFA),
    trackSubtitle: Color(0xFF06B6D4),
    trackCut: Color(0xFFF06A6A),
    logTimestamp: Color(0xFF7A7D87),
    logInfo: Color(0xFFD1D5DB),
    logProgress: Color(0xFF38BDF8),
    logSuccess: Color(0xFF3FCF8E),
    logWarning: Color(0xFFF2B33D),
    logError: Color(0xFFF06A6A),
  );

  static const light = AppThemeColors(
    bg: Color(0xFFF6F7F9),
    surface: Color(0xFFFFFFFF),
    surfaceRaised: Color(0xFFF0F2F5),
    inset: Color(0xFFF6F7F9),
    border: Color(0xFFE4E6EB),
    borderStrong: Color(0xFFD0D4DB),
    text: Color(0xFF14161A),
    textSecondary: Color(0xFF555B66),
    textMuted: Color(0xFF6F7683),
    accent: Color(0xFFD97706),
    accentText: Color(0xFFB45309),
    onAccent: Color(0xFF1A1202),
    success: Color(0xFF0F7B4F),
    warning: Color(0xFF9A6700),
    danger: Color(0xFFC62828),
    info: Color(0xFF1D5FD0),
    ai: Color(0xFF6D45D8),
    canvasBg: Color(0xFF0A0A0C),
    trackVideo: Color(0xFF2563EB),
    trackAudio: Color(0xFF059669),
    trackSfx: Color(0xFFD97706),
    trackMusic: Color(0xFF7C3AED),
    trackSubtitle: Color(0xFF0891B2),
    trackCut: Color(0xFFDC2626),
    logTimestamp: Color(0xFF6F7683),
    logInfo: Color(0xFF1E293B),
    logProgress: Color(0xFF0369A1),
    logSuccess: Color(0xFF0F7B4F),
    logWarning: Color(0xFF9A6700),
    logError: Color(0xFFC62828),
  );

  // ── Backward-compatible getter aliases (P1–P4 shim for AppColors.of) ──
  bool get isDark => bg.computeLuminance() < 0.5;
  Color get background => bg;
  Color get surfaceCard => surface;
  Color get surfaceLight => surfaceRaised;
  Color get surfaceDark => inset;
  Color get surfaceInput => inset;
  Color get borderLight => borderStrong;
  Color get borderSubtle => border.withOpacity(0.6);
  Color get borderFocus => accent;
  Color get primary => accent;
  Color get primaryHover => accentText;
  Color get primaryMuted => accent.withOpacity(0.12);
  Color get primaryDark => accentText;
  Color get primaryText => onAccent;
  Color get statusCompleted => success;
  Color get statusSuccess => success;
  Color get statusCompletedBg => success.withOpacity(0.12);
  Color get statusProcessing => warning;
  Color get statusProcessingBg => warning.withOpacity(0.12);
  Color get warningBg => warning.withOpacity(0.12);
  Color get statusFailed => danger;
  Color get statusFailedBg => danger.withOpacity(0.12);
  Color get infoBg => info.withOpacity(0.12);
  Color get textPrimary => text;
  Color get textLight => text;

  @override
  AppThemeColors copyWith({
    Color? bg,
    Color? surface,
    Color? surfaceRaised,
    Color? inset,
    Color? border,
    Color? borderStrong,
    Color? text,
    Color? textSecondary,
    Color? textMuted,
    Color? accent,
    Color? accentText,
    Color? onAccent,
    Color? success,
    Color? warning,
    Color? danger,
    Color? info,
    Color? ai,
    Color? canvasBg,
    Color? trackVideo,
    Color? trackAudio,
    Color? trackSfx,
    Color? trackMusic,
    Color? trackSubtitle,
    Color? trackCut,
    Color? logTimestamp,
    Color? logInfo,
    Color? logProgress,
    Color? logSuccess,
    Color? logWarning,
    Color? logError,
  }) {
    return AppThemeColors(
      bg: bg ?? this.bg,
      surface: surface ?? this.surface,
      surfaceRaised: surfaceRaised ?? this.surfaceRaised,
      inset: inset ?? this.inset,
      border: border ?? this.border,
      borderStrong: borderStrong ?? this.borderStrong,
      text: text ?? this.text,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      accent: accent ?? this.accent,
      accentText: accentText ?? this.accentText,
      onAccent: onAccent ?? this.onAccent,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      danger: danger ?? this.danger,
      info: info ?? this.info,
      ai: ai ?? this.ai,
      canvasBg: canvasBg ?? this.canvasBg,
      trackVideo: trackVideo ?? this.trackVideo,
      trackAudio: trackAudio ?? this.trackAudio,
      trackSfx: trackSfx ?? this.trackSfx,
      trackMusic: trackMusic ?? this.trackMusic,
      trackSubtitle: trackSubtitle ?? this.trackSubtitle,
      trackCut: trackCut ?? this.trackCut,
      logTimestamp: logTimestamp ?? this.logTimestamp,
      logInfo: logInfo ?? this.logInfo,
      logProgress: logProgress ?? this.logProgress,
      logSuccess: logSuccess ?? this.logSuccess,
      logWarning: logWarning ?? this.logWarning,
      logError: logError ?? this.logError,
    );
  }

  @override
  AppThemeColors lerp(covariant ThemeExtension<AppThemeColors>? other, double t) {
    if (other is! AppThemeColors) return this;
    return AppThemeColors(
      bg: Color.lerp(bg, other.bg, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceRaised: Color.lerp(surfaceRaised, other.surfaceRaised, t)!,
      inset: Color.lerp(inset, other.inset, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderStrong: Color.lerp(borderStrong, other.borderStrong, t)!,
      text: Color.lerp(text, other.text, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentText: Color.lerp(accentText, other.accentText, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      info: Color.lerp(info, other.info, t)!,
      ai: Color.lerp(ai, other.ai, t)!,
      canvasBg: Color.lerp(canvasBg, other.canvasBg, t)!,
      trackVideo: Color.lerp(trackVideo, other.trackVideo, t)!,
      trackAudio: Color.lerp(trackAudio, other.trackAudio, t)!,
      trackSfx: Color.lerp(trackSfx, other.trackSfx, t)!,
      trackMusic: Color.lerp(trackMusic, other.trackMusic, t)!,
      trackSubtitle: Color.lerp(trackSubtitle, other.trackSubtitle, t)!,
      trackCut: Color.lerp(trackCut, other.trackCut, t)!,
      logTimestamp: Color.lerp(logTimestamp, other.logTimestamp, t)!,
      logInfo: Color.lerp(logInfo, other.logInfo, t)!,
      logProgress: Color.lerp(logProgress, other.logProgress, t)!,
      logSuccess: Color.lerp(logSuccess, other.logSuccess, t)!,
      logWarning: Color.lerp(logWarning, other.logWarning, t)!,
      logError: Color.lerp(logError, other.logError, t)!,
    );
  }
}

extension AppThemeContext on BuildContext {
  AppThemeColors get colors =>
      Theme.of(this).extension<AppThemeColors>() ??
      (Theme.of(this).brightness == Brightness.dark
          ? AppThemeColors.dark
          : AppThemeColors.light);

  AppText get text => AppText.of(this);
}

extension AppTint on Color {
  Color tint([double a = .12]) => withOpacity(a);
}
