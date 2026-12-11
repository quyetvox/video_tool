import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import '../../../theme/app_theme.dart';
import '../../../widgets/app_kit.dart';
import '../../../widgets/tool_header_toolbar.dart';

class HtmlHeaderBar extends StatelessWidget {
  final String htmlPath;
  final String outputPath;
  final int width;
  final int height;
  final double fps;
  final String numWorkers;
  final bool isRunning;
  final bool isCompleted;
  final double progress;
  final String statusMessage;
  final VoidCallback onPickHtml;
  final VoidCallback onStartRender;
  final VoidCallback onStopRender;
  final VoidCallback onOpenOutputFolder;
  final VoidCallback? onSwitchToTtsStudio;
  final VoidCallback? onOpenBatchConvert;

  const HtmlHeaderBar({
    super.key,
    required this.htmlPath,
    required this.outputPath,
    required this.width,
    required this.height,
    required this.fps,
    required this.numWorkers,
    required this.isRunning,
    required this.isCompleted,
    required this.progress,
    required this.statusMessage,
    required this.onPickHtml,
    required this.onStartRender,
    required this.onStopRender,
    required this.onOpenOutputFolder,
    this.onSwitchToTtsStudio,
    this.onOpenBatchConvert,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final hasHtml = htmlPath.trim().isNotEmpty;
    final workerLabel = numWorkers == '0' ? 'Auto luồng' : '$numWorkers luồng';

    return ToolHeaderToolbar(
      icon: Icon(
        Icons.html_rounded,
        size: 16,
        color: c.accentText,
      ),
      title: 'HTML to MP4 Studio',
      breadcrumb: hasHtml ? p.basename(htmlPath) : 'Chưa chọn tệp HTML nguồn',
      badge: isRunning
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
                    width: 9,
                    height: 9,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.5,
                      valueColor: AlwaysStoppedAnimation<Color>(c.warning),
                    ),
                  ),
                  const SizedBox(width: AppSpace.xs),
                  Text(
                    '${(progress * 100).toStringAsFixed(0)}% • $statusMessage',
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
                color: c.surfaceRaised.withOpacity(0.5),
                borderRadius: BorderRadius.circular(AppRadius.chip),
                border: Border.all(color: c.border.withOpacity(0.5), width: 1),
              ),
              child: Text(
                '${width}x$height • ${fps.toInt()} FPS • $workerLabel',
                style: t.label.copyWith(
                  color: c.textSecondary,
                ),
              ),
            ),
      actions: [
        if (onSwitchToTtsStudio != null) ...[
          AppButton.ghost(
            icon: Icons.record_voice_over_outlined,
            label: 'Soạn Giọng Đọc TTS',
            onPressed: isRunning ? null : onSwitchToTtsStudio,
          ),
          const SizedBox(width: 6),
        ],
        if (onOpenBatchConvert != null) ...[
          AppButton.secondary(
            icon: Icons.playlist_play_rounded,
            label: 'Convert Danh Sách',
            onPressed: isRunning ? null : onOpenBatchConvert,
          ),
          const SizedBox(width: 6),
        ],
        AppButton.secondary(
          icon: Icons.folder_open_rounded,
          label: 'Chọn HTML',
          onPressed: isRunning ? null : onPickHtml,
        ),
        if (isCompleted && outputPath.isNotEmpty) ...[
          const SizedBox(width: 6),
          AppButton.secondary(
            icon: Icons.folder_special_outlined,
            label: 'Mở Thư Mục',
            onPressed: onOpenOutputFolder,
          ),
        ],
        const SizedBox(width: 8),
        if (isRunning)
          AppButton.danger(
            icon: Icons.stop_rounded,
            label: 'Dừng Render',
            onPressed: onStopRender,
          )
        else
          AppButton.primary(
            icon: Icons.movie_creation_rounded,
            label: 'Xuất Video MP4',
            onPressed: hasHtml ? onStartRender : null,
          ),
      ],
    );
  }
}

