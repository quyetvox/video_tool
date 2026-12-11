import 'package:flutter/material.dart';
import '../../../theme/app_palette.dart';
import '../../../theme/tokens.dart';
import '../../../widgets/app_kit.dart';
import '../../../widgets/tool_header_toolbar.dart';
import '../controllers/tts_studio_controller.dart';
import '../models/tts_models.dart';

class TtsHeaderBar extends StatelessWidget {
  final TtsStudioState state;
  final TtsStudioController controller;
  final VoidCallback onSplitScript;
  final VoidCallback onRenderFull;
  final VoidCallback onSendToHtmlToMp4;
  final VoidCallback onSendToVideoStudio;

  const TtsHeaderBar({
    super.key,
    required this.state,
    required this.controller,
    required this.onSplitScript,
    required this.onRenderFull,
    required this.onSendToHtmlToMp4,
    required this.onSendToVideoStudio,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final isBusy = state.isSplitting || state.isRenderingFull;
    final total = state.segments.length;
    final doneCount = state.segments.where((s) => s.audioPath != null).length;
    final estDur = state.totalDuration > 0
        ? state.totalDuration
        : state.segments.fold<double>(0.0, (sum, s) => sum + s.duration);
    final activeVoice = state.availableVoices.firstWhere(
      (v) => v.id == state.defaultVoice,
      orElse: () => TtsVoice.defaultVoices.first,
    );

    return ToolHeaderToolbar(
      icon: Icon(
        Icons.record_voice_over_outlined,
        size: 16,
        color: c.accentText,
      ),
      title: 'Tạo Giọng Đọc AI (TTS Studio)',
      breadcrumb: total > 0
          ? '$total câu thoại • Đã nghe/tạo: $doneCount/$total • Tổng: ~${estDur.toStringAsFixed(1)}s'
          : 'Chưa phân tách câu thoại',
      badge: isBusy
          ? Container(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xxs),
              decoration: BoxDecoration(
                color: c.warning.tint(),
                borderRadius: BorderRadius.circular(AppRadius.chip),
                border: Border.all(color: c.warning.tint(0.28), width: 1),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 10,
                    height: 10,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.5,
                      valueColor: AlwaysStoppedAnimation<Color>(c.warning),
                    ),
                  ),
                  const SizedBox(width: AppSpace.xs),
                  Text(
                    state.statusMessage,
                    style: t.label.copyWith(
                      fontWeight: FontWeight.w600,
                      color: c.warning,
                    ),
                  ),
                ],
              ),
            )
          : Container(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xxs),
              decoration: BoxDecoration(
                color: c.surfaceRaised,
                borderRadius: BorderRadius.circular(AppRadius.chip),
                border: Border.all(color: c.border, width: 1),
              ),
              child: Text(
                '${activeVoice.flagEmoji} ${activeVoice.name} • ${state.defaultSpeed.toStringAsFixed(2)}x',
                style: t.label.copyWith(
                  color: c.textSecondary,
                ),
              ),
            ),
      actions: [
        AppButton.secondary(
          icon: Icons.bolt,
          label: 'Phân Tách Câu',
          isLoading: state.isSplitting,
          onPressed: isBusy ? null : onSplitScript,
        ),
        const SizedBox(width: AppSpace.xs),
        AppButton.primary(
          icon: Icons.auto_awesome_outlined,
          label: state.isRenderingFull ? 'Đang tạo Audio...' : 'Tạo & Ghép Master Audio',
          isLoading: state.isRenderingFull,
          onPressed: (total == 0 || isBusy) ? null : onRenderFull,
        ),
        const SizedBox(width: AppSpace.xs),
        AppButton.ai(
          icon: Icons.html_rounded,
          label: 'Gửi sang HTML to MP4',
          onPressed: isBusy ? null : onSendToHtmlToMp4,
        ),
      ],
    );
  }
}

