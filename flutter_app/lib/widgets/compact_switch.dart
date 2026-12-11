import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Compact, modern desktop switch for Sub-Video UI.
/// Clicking anywhere outside the switch does not trigger it.
class CompactSwitch extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  final Color? activeColor;

  const CompactSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.activeColor,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final effectiveActive = activeColor ?? c.accent;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(!value),
        child: AnimatedContainer(
          duration: AppMotion.fast,
          curve: Curves.easeOut,
          width: 32,
          height: 18,
          padding: const EdgeInsets.all(AppSpace.xxs),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            color: value ? effectiveActive : c.inset,
            border: Border.all(
              color: value ? effectiveActive : c.border,
              width: 1,
            ),
          ),
          child: AnimatedAlign(
            duration: AppMotion.fast,
            curve: Curves.easeOut,
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: value ? c.onAccent : c.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
