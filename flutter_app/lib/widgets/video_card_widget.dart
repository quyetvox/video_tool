import 'package:flutter/material.dart';
import '../models/video_file.dart';
import '../theme/app_palette.dart';
import '../theme/tokens.dart';
import '../utils/time_format_utils.dart';
import 'app_kit.dart';
import 'video_thumbnail_widget.dart';

class VideoCardWidget extends StatelessWidget {
  final VideoFile video;
  final bool isSelected;
  final bool isRunning;
  final VoidCallback onSelect;
  final VoidCallback? onTranslateVoice;
  final VoidCallback? onTranslateOcr;
  final VoidCallback? onResumeJob;
  final VoidCallback? onOpenSubtitleEditor;
  final VoidCallback? onOpenStudio;
  final VoidCallback? onRename;
  final VoidCallback? onDelete;

  const VideoCardWidget({
    super.key,
    required this.video,
    required this.isSelected,
    this.isRunning = false,
    required this.onSelect,
    this.onTranslateVoice,
    this.onTranslateOcr,
    this.onResumeJob,
    this.onOpenSubtitleEditor,
    this.onOpenStudio,
    this.onRename,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;

    Color badgeColor;
    String badgeText;
    switch (video.category) {
      case VideoCategory.src:
        badgeColor = c.info;
        badgeText = 'GỐC (SRC)';
        break;
      case VideoCategory.cut:
        badgeColor = c.warning;
        badgeText = 'ĐÃ CẮT (CUT)';
        break;
      case VideoCategory.merge:
        badgeColor = c.ai;
        badgeText = 'ĐÃ GHÉP';
        break;
      case VideoCategory.output:
        badgeColor = c.success;
        badgeText = 'XUẤT (OUTPUT)';
        break;
      case VideoCategory.workspace:
        badgeColor = c.textMuted;
        badgeText = 'WORKSPACE';
        break;
      case VideoCategory.cloudOnly:
        badgeColor = c.info;
        badgeText = 'CLOUD ONLY';
        break;
    }

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(
          color: (isSelected || isRunning) ? c.accent : c.border,
          width: 1,
        ),
      ),
      color: isSelected ? c.surfaceRaised : c.surface,
      child: InkWell(
        onTap: onSelect,
        borderRadius: BorderRadius.circular(AppRadius.card),
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header: Badge + Category + Running Spinner / Action Menu
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xxs),
                    decoration: BoxDecoration(
                      color: badgeColor.tint(),
                      borderRadius: BorderRadius.circular(AppRadius.chip),
                      border: Border.all(color: badgeColor.tint(0.28)),
                    ),
                    child: Text(
                      badgeText,
                      style: t.caption.copyWith(
                        fontWeight: FontWeight.w600,
                        color: badgeColor,
                      ),
                    ),
                  ),
                  if (video.sizeBytes >= 1024 * 1024 * 1024) ...[
                    const SizedBox(width: AppSpace.xs),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
                      decoration: BoxDecoration(
                        color: c.ai.tint(),
                        borderRadius: BorderRadius.circular(AppRadius.chip),
                        border: Border.all(color: c.ai.tint(0.28)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.auto_awesome_motion_outlined, size: 12, color: c.ai),
                          const SizedBox(width: AppSpace.xxs),
                          Text(
                            'VIDEO LỚN (CHUNKER)',
                            style: t.caption.copyWith(
                              fontWeight: FontWeight.w600,
                              color: c.ai,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const Spacer(),
                  if (isRunning) ...[
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2, color: c.accent),
                    ),
                    const SizedBox(width: AppSpace.xs),
                    Text('Đang chạy...', style: t.caption.copyWith(color: c.info)),
                  ] else ...[
                    PopupMenuButton<String>(
                      icon: Icon(Icons.more_vert_outlined, size: 16, color: c.textSecondary),
                      tooltip: 'Tùy chọn video',
                      padding: EdgeInsets.zero,
                      onSelected: (val) {
                        switch (val) {
                          case 'voice':
                            onTranslateVoice?.call();
                            break;
                          case 'ocr':
                            onTranslateOcr?.call();
                            break;
                          case 'resume':
                            onResumeJob?.call();
                            break;
                          case 'sub':
                            onOpenSubtitleEditor?.call();
                            break;
                          case 'studio':
                            onOpenStudio?.call();
                            break;
                          case 'rename':
                            onRename?.call();
                            break;
                          case 'delete':
                            onDelete?.call();
                            break;
                        }
                      },
                      itemBuilder: (context) => [
                        PopupMenuItem(
                          value: 'voice',
                          child: Row(
                            children: [
                              Icon(Icons.mic_outlined, size: 16, color: c.accentText),
                              const SizedBox(width: AppSpace.sm),
                              Text('Dịch Voice (Whisper + Demucs + TTS)', style: t.body),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: 'ocr',
                          child: Row(
                            children: [
                              Icon(Icons.subtitles_outlined, size: 16, color: c.accentText),
                              const SizedBox(width: AppSpace.sm),
                              Text('Dịch Sub Hardsub (OCR Only ~0s)', style: t.body),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: 'resume',
                          child: Row(
                            children: [
                              Icon(Icons.replay_outlined, size: 16, color: c.success),
                              const SizedBox(width: AppSpace.sm),
                              Text('Resume Pipeline', style: t.body),
                            ],
                          ),
                        ),
                        const PopupMenuDivider(),
                        PopupMenuItem(
                          value: 'sub',
                          child: Row(
                            children: [
                              Icon(Icons.edit_note_outlined, size: 16, color: c.textSecondary),
                              const SizedBox(width: AppSpace.sm),
                              Text('Chỉnh sửa phụ đề s08', style: t.body),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: 'studio',
                          child: Row(
                            children: [
                              Icon(Icons.content_cut_outlined, size: 16, color: c.textSecondary),
                              const SizedBox(width: AppSpace.sm),
                              Text('Mở Video Studio / Cắt video', style: t.body),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: 'rename',
                          child: Row(
                            children: [
                              Icon(Icons.drive_file_rename_outline, size: 16, color: c.textSecondary),
                              const SizedBox(width: AppSpace.sm),
                              Text('Đổi tên file', style: t.body),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: 'delete',
                          child: Row(
                            children: [
                              Icon(Icons.delete_outline, size: 16, color: c.danger),
                              const SizedBox(width: AppSpace.sm),
                              Text('Xóa file', style: t.body.copyWith(color: c.danger)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
              const SizedBox(height: AppSpace.sm),

              // Thumbnail Image + Video Name
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  VideoThumbnailWidget(
                    videoPath: video.fullPath,
                    width: 58,
                    height: 58,
                    showDuration: true,
                    borderRadius: BorderRadius.circular(AppRadius.control),
                  ),
                  const SizedBox(width: AppSpace.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          video.basename,
                          style: t.subtitle.copyWith(
                            color: isSelected ? c.accentText : c.text,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: AppSpace.xs),
                        Row(
                          children: [
                            Text(
                              TimeFormatUtils.formatFileSize(video.sizeBytes),
                              style: t.label.copyWith(color: c.textMuted),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.sm),

              // Quick Action Buttons using AppButton
              Row(
                children: [
                  Expanded(
                    child: AppButton.secondary(
                      icon: Icons.mic_outlined,
                      label: 'Voice',
                      fontSize: 11,
                      onPressed: onTranslateVoice,
                    ),
                  ),
                  const SizedBox(width: AppSpace.xs),
                  Expanded(
                    child: AppButton.ghost(
                      icon: Icons.subtitles_outlined,
                      label: 'OCR Only',
                      fontSize: 11,
                      onPressed: onTranslateOcr,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
