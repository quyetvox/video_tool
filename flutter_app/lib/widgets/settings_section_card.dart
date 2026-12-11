import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Reusable Section Card used across Config Editor, Setup Screen, and Settings modals.
/// Adheres to Hairline Design System v2 with 1px borders and neutral hierarchy.
class SettingsSectionCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final String? subtitle;
  final Widget? trailing;
  final List<Widget> children;
  final EdgeInsetsGeometry padding;

  const SettingsSectionCard({
    super.key,
    required this.title,
    required this.icon,
    this.subtitle,
    this.trailing,
    required this.children,
    this.padding = const EdgeInsets.all(AppSpace.md),
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: c.border, width: 1),
      ),
      child: Padding(
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header Row
            Row(
              children: [
                Icon(icon, color: c.textSecondary, size: 14),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: t.subtitle,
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
