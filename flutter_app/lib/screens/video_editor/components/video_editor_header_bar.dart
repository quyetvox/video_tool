import 'package:flutter/material.dart';
import '../../../../theme/app_theme.dart';
import '../../../../models/video_file.dart';
import '../../../../widgets/app_kit.dart';
import '../../../../widgets/config_save_button.dart';
import '../../../../widgets/tool_header_toolbar.dart';

/// Thanh công cụ Sub-Header chuẩn mực dành riêng cho Tab Video Editor (Biên Tập & Dịch Video).
/// Chứa breadcrumb tệp video đang chọn và các nút kích hoạt quy trình cốt lõi: Voice, Sub, Resume.
class VideoEditorHeaderBar extends StatelessWidget {
  final VideoFile? selectedVideo;
  final bool isProcessing;
  final VoidCallback onTriggerVoice;
  final VoidCallback onTriggerSub;
  final VoidCallback onTriggerResume;
  final VoidCallback? onStop;

  const VideoEditorHeaderBar({
    super.key,
    required this.selectedVideo,
    required this.isProcessing,
    required this.onTriggerVoice,
    required this.onTriggerSub,
    required this.onTriggerResume,
    this.onStop,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final hasVideo = selectedVideo != null;
    final isOutput = selectedVideo?.category == VideoCategory.output;

    return ToolHeaderToolbar(
      icon: Icon(
        Icons.movie_creation_outlined,
        size: 16,
        color: c.accentText,
      ),
      title: 'Biên Tập & Dịch Video',
      breadcrumb: selectedVideo?.basename ?? 'Chưa chọn video',
      badge: isProcessing
          ? Container(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xxs),
              decoration: BoxDecoration(
                color: c.warning.tint(),
                borderRadius: BorderRadius.circular(AppRadius.chip),
                border: Border.all(
                  color: c.warning.tint(0.28),
                  width: 1,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 9,
                    height: 9,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.5,
                      valueColor: AlwaysStoppedAnimation<Color>(c.warning),
                    ),
                  ),
                  const SizedBox(width: AppSpace.xs),
                  Text(
                    'Đang xử lý...',
                    style: t.label.copyWith(
                      fontWeight: FontWeight.w600,
                      color: c.warning,
                    ),
                  ),
                ],
              ),
            )
          : (selectedVideo != null
              ? Container(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xxs),
                  decoration: BoxDecoration(
                    color: isOutput
                        ? c.success.tint()
                        : c.surfaceRaised.withOpacity(0.5),
                    borderRadius: BorderRadius.circular(AppRadius.chip),
                    border: Border.all(
                      color: isOutput
                          ? c.success.tint(0.28)
                          : c.border.withOpacity(0.5),
                      width: 1,
                    ),
                  ),
                  child: Text(
                    isOutput ? '✓ Đã xuất video' : 'Gốc',
                    style: t.label.copyWith(
                      fontWeight: FontWeight.w600,
                      color: isOutput ? c.success : c.textSecondary,
                    ),
                  ),
                )
              : null),
      actions: [
        const ConfigSaveButton(),
        const SizedBox(width: AppSpace.xs),

        // ⏹️ Nút Dừng khi đang xử lý
        if (isProcessing && onStop != null) ...[
          AppButton.danger(
            icon: Icons.stop_rounded,
            label: 'Dừng',
            onPressed: onStop,
          ),
          const SizedBox(width: 8),
        ],

        // 🎙️ Voice Button (Vàng Amber Primary - CTA dịch lồng tiếng chính)
        AppButton.primary(
          icon: Icons.mic,
          label: 'Voice',
          onPressed: hasVideo && !isProcessing ? onTriggerVoice : null,
        ),

        const SizedBox(width: 6),

        // ⚡ Sub Button (Tím AI - Dịch phụ đề AI)
        AppButton.ai(
          icon: Icons.subtitles,
          label: 'Sub',
          onPressed: hasVideo && !isProcessing ? onTriggerSub : null,
        ),

        const SizedBox(width: 6),

        // ▶️ Resume Button (Vàng Secondary tint - Khôi phục tiến trình)
        AppButton.secondary(
          icon: Icons.play_arrow,
          label: 'Resume',
          onPressed: hasVideo && !isProcessing ? onTriggerResume : null,
        ),
      ],
    );
  }
}
