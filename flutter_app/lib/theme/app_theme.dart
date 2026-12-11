import 'package:flutter/material.dart';
import 'app_palette.dart';
import 'app_typography.dart';
import 'tokens.dart';

export 'app_palette.dart';
export 'app_typography.dart';
export 'tokens.dart';

/// Unified ThemeData builder for Sub-Video AI ("Hairline" Design System v2).
class AppTheme {
  const AppTheme._();

  static ThemeData get darkTheme => _build(AppThemeColors.dark, Brightness.dark);
  static ThemeData get lightTheme => _build(AppThemeColors.light, Brightness.light);

  static ThemeData _build(AppThemeColors c, Brightness b) {
    final t = AppText.fromColors(c);
    final isDark = b == Brightness.dark;
    final shadowAlpha = isDark ? 0.18 : 0.08;
    const blackShadow = Color(0xFF000000);

    final colorScheme = ColorScheme(
      brightness: b,
      primary: c.accent,
      onPrimary: c.onAccent,
      secondary: c.ai,
      onSecondary: c.text,
      error: c.danger,
      onError: c.text,
      surface: c.surface,
      onSurface: c.text,
      surfaceContainerHighest: c.surfaceRaised,
      onSurfaceVariant: c.textSecondary,
      outline: c.border,
      outlineVariant: c.borderStrong,
    );

    final menuShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.card),
      side: BorderSide(color: c.border, width: 1),
    );

    final menuStyle = MenuStyle(
      backgroundColor: WidgetStatePropertyAll(c.surface),
      surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
      shadowColor: WidgetStatePropertyAll(blackShadow.withOpacity(shadowAlpha)),
      elevation: const WidgetStatePropertyAll(4),
      shape: WidgetStatePropertyAll(menuShape),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(vertical: AppSpace.xs),
      ),
    );

    final base = ThemeData(
      useMaterial3: true,
      brightness: b,
      fontFamily: AppText.uiFontFamily,
      scaffoldBackgroundColor: c.bg,
      colorScheme: colorScheme,
      textTheme: AppText.buildTextTheme(c),
      iconTheme: IconThemeData(color: c.textSecondary, size: 16),
      visualDensity: VisualDensity.compact,
      splashFactory: NoSplash.splashFactory,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      dividerColor: c.border,
      dividerTheme: DividerThemeData(
        color: c.border,
        thickness: 1,
        space: 1,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: c.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 4,
        shadowColor: blackShadow.withOpacity(shadowAlpha),
        shape: menuShape,
        textStyle: t.body,
      ),
      menuTheme: MenuThemeData(style: menuStyle),
      dropdownMenuTheme: DropdownMenuThemeData(
        textStyle: t.body,
        menuStyle: menuStyle,
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 400),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.sm,
          vertical: AppSpace.xs,
        ),
        textStyle: t.caption.copyWith(color: c.surface),
        decoration: BoxDecoration(
          color: c.text,
          borderRadius: BorderRadius.circular(AppRadius.chip),
        ),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thickness: const WidgetStatePropertyAll(8),
        radius: const Radius.circular(AppRadius.chip),
        thumbColor: WidgetStatePropertyAll(c.borderStrong),
        thumbVisibility: const WidgetStatePropertyAll(false),
        trackVisibility: const WidgetStatePropertyAll(false),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return c.onAccent;
          return c.textSecondary;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return c.accent;
          return c.surfaceRaised;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.transparent;
          return c.borderStrong;
        }),
        trackOutlineWidth: const WidgetStatePropertyAll(1),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return c.accent;
          return Colors.transparent;
        }),
        checkColor: WidgetStatePropertyAll(c.onAccent),
        side: BorderSide(color: c.borderStrong, width: 1),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.chip),
        ),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return c.accent;
          return c.borderStrong;
        }),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: c.accent,
        inactiveTrackColor: c.borderStrong,
        thumbColor: c.accent,
        overlayColor: c.accent.withOpacity(0.12),
        trackHeight: 2,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.inset,
        isDense: true,
        hintStyle: t.body.copyWith(color: c.textMuted),
        labelStyle: t.label.copyWith(color: c.textSecondary),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpace.sm,
          vertical: AppSpace.xs,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.control),
          borderSide: BorderSide(color: c.border, width: 1),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.control),
          borderSide: BorderSide(color: c.border, width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.control),
          borderSide: BorderSide(color: c.accent, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.control),
          borderSide: BorderSide(color: c.danger, width: 1),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.control),
          borderSide: BorderSide(color: c.danger, width: 1.5),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: c.surface,
        contentTextStyle: t.body,
        behavior: SnackBarBehavior.floating,
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.control),
          side: BorderSide(color: c.border, width: 1),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: c.accent,
        linearTrackColor: c.border,
        linearMinHeight: 2,
      ),
      extensions: [c],
    );

    return base.copyWith(
      cardTheme: base.cardTheme.copyWith(
        color: c.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: BorderSide(color: c.border, width: 1),
        ),
      ),
      dialogTheme: base.dialogTheme.copyWith(
        backgroundColor: c.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 4,
        shadowColor: blackShadow.withOpacity(shadowAlpha),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: BorderSide(color: c.border, width: 1),
        ),
        titleTextStyle: t.title,
        contentTextStyle: t.body.copyWith(color: c.textSecondary),
      ),
      tabBarTheme: base.tabBarTheme.copyWith(
        indicatorColor: c.accent,
        indicatorSize: TabBarIndicatorSize.label,
        labelColor: c.text,
        unselectedLabelColor: c.textSecondary,
        labelStyle: t.bodyStrong,
        unselectedLabelStyle: t.body,
        dividerColor: c.border,
      ),
    );
  }
}
