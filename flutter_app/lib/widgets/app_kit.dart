import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'compact_switch.dart';

// Export AppInputFields for backwards compatibility
export 'app_input_fields.dart';

/// ═══════════════════════════════════════════════════════════════════════════
/// ── 🔘 APP BUTTON SYSTEM (HAIRLINE 28PX / 32PX) ────────────────────────────
/// ═══════════════════════════════════════════════════════════════════════════

enum AppButtonVariant {
  primary,
  secondary,
  ghost,
  ai,
  danger,
  success,
  info,
  @Deprecated('Use AppButtonVariant.secondary or AppButtonVariant.ghost')
  outlined,
  @Deprecated('Use AppButtonVariant.ai')
  accent,
}

class AppButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final double height;
  final double? width;
  final bool isLoading;
  final double? fontSize;
  final EdgeInsetsGeometry? padding;
  final BorderRadius? borderRadius;
  final double? progress;

  const AppButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.variant = AppButtonVariant.primary,
    this.height = AppSize.control,
    this.width,
    this.isLoading = false,
    this.fontSize,
    this.padding,
    this.borderRadius,
    this.progress,
  });

  const AppButton.primary({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.height = AppSize.control,
    this.width,
    this.isLoading = false,
    this.fontSize,
    this.padding,
    this.borderRadius,
    this.progress,
  }) : variant = AppButtonVariant.primary;

  const AppButton.secondary({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.height = AppSize.control,
    this.width,
    this.isLoading = false,
    this.fontSize,
    this.padding,
    this.borderRadius,
    this.progress,
  }) : variant = AppButtonVariant.secondary;

  @Deprecated('Use AppButton.secondary or AppButton.ghost')
  const AppButton.outlined({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.height = AppSize.control,
    this.width,
    this.isLoading = false,
    this.fontSize,
    this.padding,
    this.borderRadius,
    this.progress,
  }) : variant = AppButtonVariant.outlined;

  const AppButton.ghost({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.height = AppSize.control,
    this.width,
    this.isLoading = false,
    this.fontSize,
    this.padding,
    this.borderRadius,
    this.progress,
  }) : variant = AppButtonVariant.ghost;

  const AppButton.ai({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.height = AppSize.control,
    this.width,
    this.isLoading = false,
    this.fontSize,
    this.padding,
    this.borderRadius,
    this.progress,
  }) : variant = AppButtonVariant.ai;

  @Deprecated('Use AppButton.ai')
  const AppButton.accent({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.height = AppSize.control,
    this.width,
    this.isLoading = false,
    this.fontSize,
    this.padding,
    this.borderRadius,
    this.progress,
  }) : variant = AppButtonVariant.accent;

  const AppButton.success({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.height = AppSize.control,
    this.width,
    this.isLoading = false,
    this.fontSize,
    this.padding,
    this.borderRadius,
    this.progress,
  }) : variant = AppButtonVariant.success;

  const AppButton.danger({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.height = AppSize.control,
    this.width,
    this.isLoading = false,
    this.fontSize,
    this.padding,
    this.borderRadius,
    this.progress,
  }) : variant = AppButtonVariant.danger;

  const AppButton.info({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.height = AppSize.control,
    this.width,
    this.isLoading = false,
    this.fontSize,
    this.padding,
    this.borderRadius,
    this.progress,
  }) : variant = AppButtonVariant.info;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final isDisabled = onPressed == null && !isLoading;

    Color bg;
    Color fg;
    BorderSide borderSide = BorderSide.none;

    switch (variant) {
      case AppButtonVariant.primary:
        bg = c.accent;
        fg = c.onAccent;
        break;
      case AppButtonVariant.secondary:
      // ignore: deprecated_member_use_from_same_package
      case AppButtonVariant.outlined:
        bg = c.surfaceRaised;
        fg = c.text;
        borderSide = BorderSide(color: c.border, width: 1);
        break;
      case AppButtonVariant.ghost:
        bg = Colors.transparent;
        fg = c.textSecondary;
        break;
      case AppButtonVariant.ai:
      // ignore: deprecated_member_use_from_same_package
      case AppButtonVariant.accent:
        bg = c.ai.tint();
        fg = c.ai;
        borderSide = BorderSide(color: c.ai.tint(.28), width: 1);
        break;
      case AppButtonVariant.danger:
        bg = c.danger.tint();
        fg = c.danger;
        borderSide = BorderSide(color: c.danger.tint(.28), width: 1);
        break;
      case AppButtonVariant.success:
        bg = c.success.tint();
        fg = c.success;
        borderSide = BorderSide(color: c.success.tint(.28), width: 1);
        break;
      case AppButtonVariant.info:
        bg = c.info.tint();
        fg = c.info;
        borderSide = BorderSide(color: c.info.tint(.28), width: 1);
        break;
    }

    final radius = borderRadius ?? BorderRadius.circular(AppRadius.control);
    final effectiveBorder = isDisabled && borderSide != BorderSide.none
        ? borderSide.copyWith(color: borderSide.color.withOpacity(0.45))
        : borderSide;

    final btnStyle = ElevatedButton.styleFrom(
      backgroundColor: bg,
      foregroundColor: fg,
      disabledBackgroundColor: bg,
      disabledForegroundColor: fg.withOpacity(0.45),
      elevation: 0,
      shadowColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.compact,
      padding: padding ?? const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: effectiveBorder,
      ),
      minimumSize: Size(width ?? 0, height),
    ).copyWith(
      overlayColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.hovered)) {
          if (variant == AppButtonVariant.ghost) return c.surfaceRaised;
          if (variant == AppButtonVariant.primary) return c.onAccent.tint(0.08);
          return fg.tint(0.08);
        }
        return null;
      }),
    );

    final textStyle = t.bodyStrong.copyWith(
      fontSize: fontSize,
      color: isDisabled ? fg.withOpacity(0.45) : fg,
      height: 1.0,
    );

    final iconSize = fontSize != null ? fontSize! + 2.0 : 14.0;

    final labelWidget = isLoading
        ? Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                width: 12,
                height: 12,
                child: CircularProgressIndicator(
                  strokeWidth: 1.8,
                  color: fg,
                ),
              ),
              if (label.isNotEmpty) ...[
                const SizedBox(width: AppSpace.xs),
                Text(label, style: textStyle),
              ],
            ],
          )
        : Text(label, style: textStyle);

    final contentWidget = icon != null && !isLoading
        ? Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: iconSize,
                color: isDisabled ? fg.withOpacity(0.45) : fg,
              ),
              if (label.isNotEmpty) ...[
                const SizedBox(width: AppSpace.xs),
                labelWidget,
              ],
            ],
          )
        : labelWidget;

    Widget buttonWidget = SizedBox(
      height: height,
      width: width,
      child: ElevatedButton( // ui-exempt: base AppButton Material wrapper
        style: btnStyle,
        onPressed: isLoading ? null : onPressed,
        child: contentWidget,
      ),
    );

    if (progress != null && progress! > 0.0) {
      final pVal = progress!.clamp(0.0, 1.0);
      buttonWidget = SizedBox(
        height: height,
        width: width,
        child: Stack(
          children: [
            buttonWidget,
            Positioned(
              left: AppSpace.xs,
              right: AppSpace.xs,
              bottom: AppSpace.xxs,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.chip),
                child: LinearProgressIndicator(
                  value: pVal,
                  minHeight: 2,
                  backgroundColor: fg.withOpacity(0.2),
                  valueColor: AlwaysStoppedAnimation<Color>(fg),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return buttonWidget;
  }
}

/// ═══════════════════════════════════════════════════════════════════════════
/// ── 🔀 APP SEGMENT BUTTON (TOOLBAR MODE & TAB SWITCHER) ────────────────────
/// ═══════════════════════════════════════════════════════════════════════════
class AppSegmentButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool isSelected;
  final Color? activeColor;
  final VoidCallback onTap;
  final double height;
  final EdgeInsetsGeometry? padding;
  final String? shortcutKey;

  const AppSegmentButton({
    super.key,
    required this.label,
    this.icon,
    required this.isSelected,
    this.activeColor,
    required this.onTap,
    this.height = AppSize.control,
    this.padding,
    this.shortcutKey,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final hasCustomColor = activeColor != null;
    final bg = !isSelected
        ? Colors.transparent
        : (hasCustomColor ? activeColor!.tint() : c.accent);
    final fg = !isSelected
        ? c.textSecondary
        : (hasCustomColor ? c.text : c.onAccent);
    final iconColor = !isSelected
        ? c.textSecondary
        : (hasCustomColor ? activeColor! : c.onAccent);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.control),
      child: Container(
        height: height,
        padding: padding ?? const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(AppRadius.control),
          border: isSelected && hasCustomColor
              ? Border.all(color: activeColor!.tint(.28), width: 1)
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 14, color: iconColor),
              const SizedBox(width: AppSpace.xs),
            ],
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
                style: isSelected
                    ? t.bodyStrong.copyWith(color: fg, height: 1.0)
                    : t.label.copyWith(color: fg, height: 1.0),
              ),
            ),
            if (shortcutKey != null) ...[
              const SizedBox(width: AppSpace.xs),
              Text(
                shortcutKey!,
                style: t.caption.copyWith(
                  color: isSelected ? fg.withOpacity(0.85) : c.textMuted,
                  height: 1.0,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// ═══════════════════════════════════════════════════════════════════════════
/// ── ⚡ APP ACTION BUTTON (COLOR OUTLINE & TINT PILL) ────────────────────────
/// ═══════════════════════════════════════════════════════════════════════════
class AppActionButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final Color color;
  final VoidCallback? onPressed;
  final double height;
  final double? width;
  final bool isFullWidth;
  final bool isFilled;
  final double? fontSize;
  final EdgeInsetsGeometry? padding;

  const AppActionButton({
    super.key,
    required this.label,
    this.icon,
    required this.color,
    this.onPressed,
    this.height = AppSize.control,
    this.width,
    this.isFullWidth = false,
    this.isFilled = false,
    this.fontSize,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final bg = isFilled ? color : color.tint();
    final Color fg;
    if (!isFilled) {
      fg = color;
    } else if (color == c.accent) {
      fg = c.onAccent;
    } else if (ThemeData.estimateBrightnessForColor(color) == Brightness.light) {
      fg = c.isDark ? c.bg : c.text;
    } else {
      fg = c.isDark ? c.text : c.surface;
    }

    final btn = OutlinedButton.styleFrom(
      backgroundColor: bg,
      foregroundColor: fg,
      side: BorderSide(
        color: isFilled ? color : color.tint(.28),
        width: 1,
      ),
      padding: padding ?? const EdgeInsets.symmetric(horizontal: AppSpace.sm + AppSpace.xxs, vertical: AppSpace.xs),
      minimumSize: Size(isFullWidth ? double.infinity : (width ?? 0), height),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.control)),
      elevation: 0,
    );

    final textWidget = Text(
      label,
      style: t.bodyStrong.copyWith(
        fontSize: fontSize,
        color: fg,
        height: 1.0,
      ),
    );

    final iconSize = fontSize != null ? fontSize! + 2.0 : 14.0;

    return SizedBox(
      height: height,
      width: isFullWidth ? double.infinity : width,
      child: icon != null
          ? OutlinedButton.icon(
              style: btn,
              icon: Icon(icon, size: iconSize, color: fg),
              label: textWidget,
              onPressed: onPressed,
            )
          : OutlinedButton( // ui-exempt: base AppKit outlined button wrapper
              style: btn,
              onPressed: onPressed,
              child: textWidget,
            ),
    );
  }
}

/// ═══════════════════════════════════════════════════════════════════════════
/// ── 🏷️ APP FILTER CHIP (COMPACT PILL 24PX) ─────────────────────────────────
/// ═══════════════════════════════════════════════════════════════════════════
class AppFilterChip extends StatelessWidget {
  final String label;
  final int? count;
  final bool isSelected;
  final VoidCallback onTap;
  final Color? color;
  final double height;

  const AppFilterChip({
    super.key,
    required this.label,
    this.count,
    required this.isSelected,
    required this.onTap,
    this.color,
    this.height = AppSize.compact,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final chipColor = color ?? c.accent;
    final chipTextColor = color ?? c.accentText;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.chip),
      child: Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xxs),
        decoration: BoxDecoration(
          color: isSelected ? chipColor.tint() : c.inset,
          borderRadius: BorderRadius.circular(AppRadius.chip),
          border: Border.all(
            color: isSelected ? chipColor.tint(.28) : c.border,
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(
              label,
              style: t.label.copyWith(
                color: isSelected ? chipTextColor : c.textSecondary,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                height: 1.0,
              ),
            ),
            if (count != null) ...[
              const SizedBox(width: AppSpace.xs),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: 1),
                decoration: BoxDecoration(
                  color: isSelected ? chipColor.tint(.20) : c.surfaceRaised,
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                ),
                child: Text(
                  '$count',
                  style: t.num(
                    size: 10,
                    weight: FontWeight.w500,
                    color: isSelected ? chipTextColor : c.textMuted,
                    height: 1.0,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// ═══════════════════════════════════════════════════════════════════════════
/// ── 🎯 APP ICON BUTTON (STANDARDIZED MICRO ICON BUTTON) ────────────────────
/// ═══════════════════════════════════════════════════════════════════════════
class AppIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final Color? color;
  final Color? backgroundColor;
  final double size;
  final double buttonSize;
  final BorderRadius? borderRadius;
  final BorderSide? border;

  const AppIconButton({
    super.key,
    required this.icon,
    this.onPressed,
    this.tooltip,
    this.color,
    this.backgroundColor,
    this.size = 14,
    this.buttonSize = AppSize.compact,
    this.borderRadius,
    this.border,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final iconColor = color ?? c.textSecondary;
    final isEnabled = onPressed != null;

    final child = Container(
      width: buttonSize,
      height: buttonSize,
      decoration: BoxDecoration(
        color: backgroundColor ?? Colors.transparent,
        borderRadius: borderRadius ?? BorderRadius.circular(AppRadius.chip),
        border: border != null ? Border.fromBorderSide(border!) : null,
      ),
      child: IconButton(
        icon: Icon(
          icon,
          size: size,
          color: isEnabled ? iconColor : c.textMuted.withOpacity(0.45),
        ),
        padding: EdgeInsets.zero,
        constraints: BoxConstraints(minWidth: buttonSize, minHeight: buttonSize),
        splashRadius: buttonSize / 2,
        onPressed: onPressed,
      ),
    );

    if (tooltip != null && tooltip!.isNotEmpty) {
      return Tooltip(message: tooltip!, child: child);
    }
    return child;
  }
}

/// ═══════════════════════════════════════════════════════════════════════════
/// ── 🎚️ APP SLIDER ROW ──────────────────────────────────────────────────────
/// ═══════════════════════════════════════════════════════════════════════════
class AppSliderRow extends StatelessWidget {
  final String label;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;
  final String Function(double)? formatValue;

  const AppSliderRow({
    super.key,
    required this.label,
    required this.value,
    this.min = 0.0,
    this.max = 1.0,
    required this.onChanged,
    this.formatValue,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final displayVal = formatValue != null ? formatValue!(value) : value.toStringAsFixed(2);

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  label,
                  style: t.label.copyWith(color: c.textSecondary),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: AppSpace.sm),
              Text(
                displayVal,
                style: t.mono(
                  size: 11,
                  weight: FontWeight.w600,
                  color: c.accentText,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.xxs),
          SliderTheme(
            data: SliderThemeData(
              trackHeight: 2.5,
              activeTrackColor: c.accent,
              inactiveTrackColor: c.surfaceRaised,
              thumbColor: c.accent,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 4.5),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 8),
            ),
            child: Slider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }
}

/// ═══════════════════════════════════════════════════════════════════════════
/// ── 🔘 APP TOGGLE ROW ──────────────────────────────────────────────────────
/// ═══════════════════════════════════════════════════════════════════════════
class AppToggleRow extends StatelessWidget {
  final String label;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const AppToggleRow({
    super.key,
    required this.label,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: t.body.copyWith(fontWeight: FontWeight.w500),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: AppSpace.xxs),
                  Text(
                    subtitle!,
                    style: t.label.copyWith(color: c.textMuted),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: AppSpace.sm),
          CompactSwitch(
            value: value,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

/// ═══════════════════════════════════════════════════════════════════════════
/// ── 🗂️ APP SECTION CARD ────────────────────────────────────────────────────
/// ═══════════════════════════════════════════════════════════════════════════
class AppSectionCard extends StatelessWidget {
  final String title;
  final IconData? icon;
  final Widget? trailing;
  final List<Widget> children;
  final EdgeInsetsGeometry padding;

  const AppSectionCard({
    super.key,
    required this.title,
    this.icon,
    this.trailing,
    required this.children,
    this.padding = const EdgeInsets.all(AppSpace.md),
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: c.border, width: 1),
      ),
      color: c.surface,
      child: Padding(
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                if (icon != null) ...[
                  Icon(icon, color: c.textSecondary, size: 14),
                  const SizedBox(width: AppSpace.sm),
                ],
                Expanded(
                  child: Text(
                    title,
                    style: t.subtitle,
                  ),
                ),
                if (trailing != null) trailing!,
              ],
            ),
            const SizedBox(height: AppSpace.md),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// ═══════════════════════════════════════════════════════════════════════════
/// ── 🏷️ APP STATUS BADGE ────────────────────────────────────────────────────
/// ═══════════════════════════════════════════════════════════════════════════
enum AppStatusType { running, completed, failed, pending, idle }

class AppStatusBadge extends StatelessWidget {
  final String label;
  final AppStatusType type;
  final IconData? icon;

  const AppStatusBadge({
    super.key,
    required this.label,
    this.type = AppStatusType.idle,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final Color bg;
    final Color borderColor;
    final Color fg;

    switch (type) {
      case AppStatusType.running:
        bg = c.warning.tint();
        borderColor = c.warning.tint(.28);
        fg = c.warning;
        break;
      case AppStatusType.completed:
        bg = c.success.tint();
        borderColor = c.success.tint(.28);
        fg = c.success;
        break;
      case AppStatusType.failed:
        bg = c.danger.tint();
        borderColor = c.danger.tint(.28);
        fg = c.danger;
        break;
      case AppStatusType.pending:
        bg = c.accent.tint();
        borderColor = c.accent.tint(.28);
        fg = c.accentText;
        break;
      case AppStatusType.idle:
        bg = c.surfaceRaised;
        borderColor = c.border;
        fg = c.textMuted;
        break;
    }

    return Container(
      height: 18,
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm - AppSpace.xxs),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.chip),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11, color: fg),
            const SizedBox(width: AppSpace.xs),
          ],
          Text(
            label,
            style: t.caption.copyWith(color: fg, height: 1.0),
          ),
        ],
      ),
    );
  }
}

/// ═══════════════════════════════════════════════════════════════════════════
/// ── 📑 APP TAB BAR (HAIRLINE UNDERLINE TABS 32PX) ──────────────────────────
/// ═══════════════════════════════════════════════════════════════════════════
class AppTabBar extends StatelessWidget {
  final List<String> tabs;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final bool isScrollable;

  const AppTabBar({
    super.key,
    required this.tabs,
    required this.selectedIndex,
    required this.onChanged,
    this.isScrollable = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;

    final children = List.generate(tabs.length, (index) {
      final isSelected = index == selectedIndex;
      final tab = InkWell(
        onTap: () => onChanged(index),
        child: Container(
          height: AppSize.form,
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: isSelected ? c.accent : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          child: Text(
            tabs[index],
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: t.bodyStrong.copyWith(
              color: isSelected ? c.text : c.textSecondary,
              height: 1.0,
            ),
          ),
        ),
      );
      return isScrollable ? tab : Expanded(child: tab);
    });

    return Container(
      height: AppSize.form,
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: c.border, width: 1),
        ),
      ),
      child: isScrollable
          ? SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: children),
            )
          : Row(children: children),
    );
  }
}

/// ═══════════════════════════════════════════════════════════════════════════
/// ── ➖ APP DIVIDER (1PX HAIRLINE) ───────────────────────────────────────────
/// ═══════════════════════════════════════════════════════════════════════════
class AppDivider extends StatelessWidget {
  final bool vertical;

  const AppDivider({super.key, this.vertical = false});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    if (vertical) {
      return VerticalDivider(width: 1, thickness: 1, color: c.border);
    }
    return Divider(height: 1, thickness: 1, color: c.border);
  }
}
