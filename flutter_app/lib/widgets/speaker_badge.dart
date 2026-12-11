import 'package:flutter/material.dart';
import '../theme/app_palette.dart';
import '../theme/tokens.dart';

/// Reusable Speaker Badge used across Video Studio, Subtitle Editor and inspectors.
/// Displays speaker persona with gender-aware colors and click-to-toggle capability.
class SpeakerBadgeWidget extends StatelessWidget {
  final String speaker;
  final String gender;
  final VoidCallback? onTap;
  final String? tooltip;
  final EdgeInsetsGeometry? margin;
  final double fontSize;

  const SpeakerBadgeWidget({
    super.key,
    required this.speaker,
    this.gender = '',
    this.onTap,
    this.tooltip,
    this.margin,
    this.fontSize = 10,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final rawSpeaker = speaker.trim();
    final rawGender = gender.trim().toLowerCase();

    final isMale = rawSpeaker.toLowerCase() == 'nam' ||
        rawSpeaker.toLowerCase() == 'male' ||
        rawGender == 'male';
    final isFemale = rawSpeaker.toLowerCase() == 'nữ' ||
        rawSpeaker.toLowerCase() == 'nu' ||
        rawSpeaker.toLowerCase() == 'female' ||
        rawGender == 'female';

    final String label;
    final Color color;
    final Color bgColor;
    final Color borderColor;

    if (isMale) {
      label = '👨 Nam';
      color = c.info;
      bgColor = c.info.tint();
      borderColor = c.info.tint(.28);
    } else if (isFemale) {
      label = '👩 Nữ';
      color = c.ai;
      bgColor = c.ai.tint();
      borderColor = c.ai.tint(.28);
    } else if (rawSpeaker.isNotEmpty) {
      label = '👤 $rawSpeaker';
      color = c.accentText;
      bgColor = c.accent.tint();
      borderColor = c.accent.tint(.28);
    } else {
      label = '👤 Mặc định';
      color = c.textMuted;
      bgColor = c.surfaceRaised;
      borderColor = c.border;
    }

    final badge = Container(
      margin: margin ?? const EdgeInsets.symmetric(horizontal: AppSpace.xs),
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xxs),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(AppRadius.chip),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Text(
        label,
        style: t.caption.copyWith(
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );

    if (onTap == null) return badge;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.chip),
      child: Tooltip(
        message: tooltip ?? 'Click để đổi người nói (Nam ↔ Nữ)',
        waitDuration: const Duration(milliseconds: 300),
        child: badge,
      ),
    );
  }
}
