import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import '../../../theme/app_theme.dart';
import '../../../widgets/app_kit.dart';
import '../../../widgets/video_player_widget.dart';
import '../models/html_to_video_models.dart';

class HtmlVideoHeroCanvas extends StatelessWidget {
  final String htmlPath;
  final String outputPath;
  final String? activePreviewVideoPath;
  final bool showVideoPlayer;
  final ValueChanged<bool> onTogglePreviewMode;
  final HtmlAudioSourceMode audioSourceMode;
  final String scriptPath;
  final String audioPath;
  final String assPath;
  final String voice;
  final int width;
  final int height;
  final double fps;
  final String durationStr;
  final String numWorkers;
  final bool burnSubtitles;
  final bool isRunning;
  final bool isCompleted;
  final double progress;
  final String statusMessage;
  final GlobalKey<VideoPlayerWidgetState> playerKey;
  final VoidCallback onToggleFullscreen;
  final VoidCallback onPickHtml;
  final VoidCallback onOpenHtmlInBrowser;
  final VoidCallback onOpenOutputFile;
  final VoidCallback onOpenOutputFolder;
  final VoidCallback onStartRender;

  const HtmlVideoHeroCanvas({
    super.key,
    required this.htmlPath,
    required this.outputPath,
    required this.activePreviewVideoPath,
    required this.showVideoPlayer,
    required this.onTogglePreviewMode,
    required this.audioSourceMode,
    required this.scriptPath,
    required this.audioPath,
    required this.assPath,
    required this.voice,
    required this.width,
    required this.height,
    required this.fps,
    required this.durationStr,
    required this.numWorkers,
    required this.burnSubtitles,
    required this.isRunning,
    required this.isCompleted,
    required this.progress,
    required this.statusMessage,
    required this.playerKey,
    required this.onToggleFullscreen,
    required this.onPickHtml,
    required this.onOpenHtmlInBrowser,
    required this.onOpenOutputFile,
    required this.onOpenOutputFolder,
    required this.onStartRender,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final hasPreviewVideo = activePreviewVideoPath != null &&
        activePreviewVideoPath!.isNotEmpty &&
        File(activePreviewVideoPath!).existsSync();

    return Container(
      decoration: BoxDecoration(
        color: c.inset,
        border: Border(right: BorderSide(color: c.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── TOP CANVAS MODE SWITCHER BAR (40PX) ──
          Container(
            height: AppSize.bar,
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
            decoration: BoxDecoration(
              color: c.surface,
              border: Border(bottom: BorderSide(color: c.border)),
            ),
            child: Row(
              children: [
                AppSegmentButton(
                  icon: Icons.html_rounded,
                  label: 'Cấu Hình Scene HTML',
                  isSelected: !showVideoPlayer || !hasPreviewVideo,
                  onTap: () => onTogglePreviewMode(false),
                ),
                const SizedBox(width: 6),
                AppSegmentButton(
                  icon: Icons.play_circle_outline_rounded,
                  label: hasPreviewVideo
                      ? 'Xem Video (${p.basename(activePreviewVideoPath!)})'
                      : 'Trình Phát Video MP4',
                  isSelected: showVideoPlayer && hasPreviewVideo,
                  onTap: () {
                    if (hasPreviewVideo) {
                      onTogglePreviewMode(true);
                    }
                  },
                ),
                const Spacer(),
                if (htmlPath.isNotEmpty)
                  AppButton.ghost(
                    icon: Icons.open_in_browser_rounded,
                    label: 'Xem thử HTML trên Trình duyệt',
                    onPressed: onOpenHtmlInBrowser,
                  ),
              ],
            ),
          ),

          // ── MAIN CANVAS CONTENT ──
          Expanded(
            child: (showVideoPlayer && hasPreviewVideo)
                ? VideoPlayerWidget(
                    key: ValueKey(activePreviewVideoPath),
                    videoPath: activePreviewVideoPath!,
                    onToggleFullscreen: onToggleFullscreen,
                  )
                : _buildHtmlHeroOverview(context, c, t, hasPreviewVideo),
          ),
        ],
      ),
    );
  }

  Widget _buildHtmlHeroOverview(
    BuildContext context,
    AppThemeColors c,
    AppText t,
    bool hasPreviewVideo,
  ) {
    final hasHtml = htmlPath.trim().isNotEmpty;

    if (!hasHtml) {
      return Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 420),
          padding: const EdgeInsets.all(AppSpace.xl),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(color: c.border),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(AppSpace.md),
                decoration: BoxDecoration(
                  color: c.accent.tint(),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.html_rounded, size: 32, color: c.accentText),
              ),
              const SizedBox(height: AppSpace.md),
              Text(
                'Chưa chọn tệp HTML hoạt họa',
                style: t.title.copyWith(color: c.text),
              ),
              const SizedBox(height: AppSpace.xs),
              Text(
                'Chọn file .html bài giảng hoặc slide hoạt họa để kết xuất sang MP4 tốc độ cao với đa luồng Scene Split & thuyết minh tự động.',
                textAlign: TextAlign.center,
                style: t.body.copyWith(
                  color: c.textSecondary,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: AppSpace.lg),
              AppButton.primary(
                icon: Icons.folder_open_rounded,
                label: 'Chọn File .HTML Nguồn',
                height: AppSize.form,
                onPressed: onPickHtml,
              ),
            ],
          ),
        ),
      );
    }

    String audioSummary;
    switch (audioSourceMode) {
      case HtmlAudioSourceMode.autoScript:
        audioSummary = scriptPath.isNotEmpty
            ? 'Tự động từ kịch bản: ${p.basename(scriptPath)} ($voice)'
            : 'Tự động từ kịch bản (Chưa chọn file .txt/.md)';
        break;
      case HtmlAudioSourceMode.manualAudio:
        audioSummary = audioPath.isNotEmpty
            ? 'Ghép Audio sẵn: ${p.basename(audioPath)}'
            : 'Ghép Audio/Sub sẵn (Chưa chọn file)';
        break;
      case HtmlAudioSourceMode.videoOnly:
        audioSummary = 'Chỉ xuất hình ảnh HTML (Không âm thanh)';
        break;
    }

    final workerText = numWorkers == '0'
        ? 'Tự động phân luồng theo Scene'
        : '$numWorkers Worker song song (-c:v copy)';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── HERO SUMMARY CARD ──
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: c.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(AppSpace.sm),
                          decoration: BoxDecoration(
                            color: c.accent.tint(),
                            borderRadius: BorderRadius.circular(AppRadius.control),
                          ),
                          child: Icon(Icons.movie_filter_rounded, color: c.accentText, size: 20),
                        ),
                        const SizedBox(width: AppSpace.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                p.basename(htmlPath),
                                style: t.title.copyWith(color: c.text),
                              ),
                              const SizedBox(height: AppSpace.xxs),
                              Text(
                                htmlPath,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: t.mono(size: 11, color: c.textMuted),
                              ),
                            ],
                          ),
                        ),
                        AppButton.secondary(
                          icon: Icons.swap_horiz_rounded,
                          label: 'Đổi File',
                          onPressed: isRunning ? null : onPickHtml,
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Divider(color: c.border, height: 1),
                    const SizedBox(height: 14),
                    _buildPipelineSummaryRow(
                      c: c,
                      t: t,
                      icon: Icons.speed_rounded,
                      title: 'Cấu hình Khung hình & Đa luồng',
                      value: '${width}x$height • ${fps.toInt()} FPS • Thời lượng ${durationStr}s • $workerText',
                    ),
                    const SizedBox(height: AppSpace.sm),
                    _buildPipelineSummaryRow(
                      c: c,
                      t: t,
                      icon: Icons.record_voice_over_rounded,
                      title: 'Nguồn Thuyết minh & Âm thanh',
                      value: audioSummary,
                    ),
                    const SizedBox(height: AppSpace.sm),
                    _buildPipelineSummaryRow(
                      c: c,
                      t: t,
                      icon: Icons.subtitles_outlined,
                      title: 'Phụ đề & Đầu ra MP4',
                      value:
                          '${burnSubtitles ? "Đốt cứng phụ đề vào video" : "Không đốt phụ đề"} → ${outputPath.isNotEmpty ? p.basename(outputPath) : "Chưa đặt tên"}',
                    ),
                  ],
                ),
              ),

              const SizedBox(height: AppSpace.md),

              // ── PROGRESS / ACTION BANNER ──
              Container(
                padding: const EdgeInsets.all(AppSpace.lg),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(AppRadius.card),
                  border: Border.all(
                    color: isRunning
                        ? c.warning.withOpacity(0.6)
                        : isCompleted
                            ? c.success.withOpacity(0.6)
                            : c.border,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          isRunning
                              ? Icons.autorenew_rounded
                              : isCompleted
                                  ? Icons.check_circle_rounded
                                  : Icons.bolt_rounded,
                          size: 16,
                          color: isRunning
                              ? c.warning
                              : isCompleted
                                  ? c.success
                                  : c.accentText,
                        ),
                        const SizedBox(width: AppSpace.sm),
                        Expanded(
                          child: Text(
                            statusMessage,
                            style: t.bodyStrong.copyWith(color: c.text),
                          ),
                        ),
                        Text(
                          '${(progress * 100).toStringAsFixed(0)}%',
                          style: t.mono(
                            size: 12,
                            weight: FontWeight.w600,
                            color: isCompleted ? c.success : c.accentText,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.sm),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.chip),
                      child: LinearProgressIndicator(
                        value: progress.clamp(0.0, 1.0),
                        minHeight: 6,
                        backgroundColor: c.inset,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          isCompleted ? c.success : c.accent,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpace.md),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        if (hasPreviewVideo) ...[
                          AppButton.secondary(
                            icon: Icons.play_arrow_rounded,
                            label: 'Phát Video Trong App',
                            onPressed: () => onTogglePreviewMode(true),
                          ),
                          const SizedBox(width: AppSpace.sm),
                        ],
                        if (isCompleted && outputPath.isNotEmpty) ...[
                          AppButton.secondary(
                            icon: Icons.open_in_new_rounded,
                            label: 'Mở File MP4',
                            onPressed: onOpenOutputFile,
                          ),
                          const SizedBox(width: AppSpace.sm),
                          AppButton.secondary(
                            icon: Icons.folder_open_rounded,
                            label: 'Hiện Thư Mục',
                            onPressed: onOpenOutputFolder,
                          ),
                          const SizedBox(width: AppSpace.sm),
                        ],
                        if (!isRunning)
                          AppButton.primary(
                            icon: Icons.movie_creation_rounded,
                            label: isCompleted ? 'Kết Xuất Lại MP4' : 'Bắt Đầu Xuất Video MP4',
                            height: AppSize.form,
                            onPressed: onStartRender,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPipelineSummaryRow({
    required AppThemeColors c,
    required AppText t,
    required IconData icon,
    required String title,
    required String value,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 14, color: c.accentText),
        const SizedBox(width: AppSpace.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: t.label.copyWith(color: c.textSecondary),
              ),
              const SizedBox(height: AppSpace.xxs),
              Text(
                value,
                style: t.bodyStrong.copyWith(color: c.text),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

