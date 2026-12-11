import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/providers.dart';
import '../../../../models/app_config.dart';
import '../../../../theme/app_theme.dart';
import '../../../../widgets/app_kit.dart';
import '../../../../widgets/region_picker_dialog.dart';
import '../../../../widgets/video_thumbnail_widget.dart';
import '../controllers/movie_review_controller.dart';
import '../models/movie_review_model.dart';

class ReviewVideoHeroCard extends ConsumerWidget {
  final MovieReviewState state;
  final MovieReviewController controller;

  const ReviewVideoHeroCard({
    super.key,
    required this.state,
    required this.controller,
  });

  String _formatFileSize(String path) {
    try {
      final bytes = File(path).lengthSync();
      if (bytes < 1024 * 1024) {
        return '${(bytes / 1024).toStringAsFixed(1)} KB';
      } else if (bytes < 1024 * 1024 * 1024) {
        return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
      } else {
        return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
      }
    } catch (_) {
      return '-- MB';
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = context.text;
    final config = ref.watch(configProvider);
    final videoPath = state.videoPath!;
    final videoName = state.videoName ?? 'video';
    final fileSize = _formatFileSize(videoPath);
    final budget = WordBudget.calculate(state.targetDurationSec, state.ttsSpeed);

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.xl, horizontal: AppSpace.lg),
        child: Container(
          width: 580,
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(color: c.border, width: 1),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Header with Video Badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg, vertical: AppSpace.md),
                decoration: BoxDecoration(
                  color: c.surfaceRaised,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.card)),
                  border: Border(bottom: BorderSide(color: c.border, width: 1)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.movie_filter_outlined, size: 20, color: c.accentText),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            videoName,
                            style: t.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: AppSpace.xxs),
                          Row(
                            children: [
                              Text(
                                'Dung lượng: $fileSize',
                                style: t.label.copyWith(color: c.textMuted),
                              ),
                              const SizedBox(width: AppSpace.sm),
                              Container(
                                width: 3,
                                height: 3,
                                decoration: BoxDecoration(color: c.textMuted, shape: BoxShape.circle),
                              ),
                              const SizedBox(width: AppSpace.sm),
                              Text(
                                'Tỷ lệ: ${state.aspectRatio}',
                                style: t.label.copyWith(color: c.textMuted),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
                      decoration: BoxDecoration(
                        color: c.warning.tint(),
                        borderRadius: BorderRadius.circular(AppRadius.control),
                        border: Border.all(color: c.warning.tint(0.28), width: 1),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.pending_outlined, size: 14, color: c.warning),
                          const SizedBox(width: AppSpace.xs),
                          Text(
                            'Chưa phân tích',
                            style: t.label.copyWith(fontWeight: FontWeight.w600, color: c.warning),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // 2. Big Video Thumbnail 16:9 Preview
              Padding(
                padding: const EdgeInsets.all(AppSpace.lg),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.card),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        VideoThumbnailWidget(
                          videoPath: videoPath,
                          showDuration: true,
                        ),
                        // Visual Region Gizmo Overlay (Inpaint & Subtitle)
                        _buildRegionVisualGizmo(context, ref, config, c, t),
                        // Dark gradient overlay
                        Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.transparent,
                                c.canvasBg.withOpacity(0.6),
                              ],
                            ),
                          ),
                        ),
                        // Bottom overlay info
                        Positioned(
                          left: AppSpace.md,
                          bottom: AppSpace.md,
                          right: AppSpace.md,
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
                                decoration: BoxDecoration(
                                  color: c.canvasBg.withOpacity(0.85),
                                  borderRadius: BorderRadius.circular(AppRadius.control),
                                  border: Border.all(color: c.accent, width: 1),
                                ),
                                child: Text(
                                  'SOP: ${state.genre.label}',
                                  style: t.label.copyWith(fontWeight: FontWeight.w600, color: c.accentText),
                                ),
                              ),
                              const Spacer(),
                              Text(
                                'Mục tiêu: ~${(state.targetDurationSec / 60).toStringAsFixed(1)} phút (${budget.totalWords} từ)',
                                style: t.label.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white, // ui-exempt: text over dark video thumbnail
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // 3. Golden Ratio SOP Blueprint Preview
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg),
                child: Container(
                  padding: const EdgeInsets.all(AppSpace.md),
                  decoration: BoxDecoration(
                    color: c.surfaceRaised,
                    borderRadius: BorderRadius.circular(AppRadius.control),
                    border: Border.all(color: c.border, width: 1),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.auto_awesome_outlined, size: 14, color: c.accentText),
                          const SizedBox(width: AppSpace.xs),
                          Text(
                            'Kịch Bản Tỷ Lệ Vàng 4 Hồi Dự Kiến (Two-Stage AI):',
                            style: t.bodyStrong,
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpace.sm),
                      Row(
                        children: [
                          _buildRatioBadge(c, t, '🪝 Hook 5%', '${budget.hookWords} từ', c.warning),
                          const SizedBox(width: AppSpace.xs),
                          _buildRatioBadge(c, t, '📖 Story 70%', '${budget.storyWords} từ', c.accentText),
                          const SizedBox(width: AppSpace.xs),
                          _buildRatioBadge(c, t, '🔍 Review 20%', '${budget.reviewWords} từ', c.info),
                          const SizedBox(width: AppSpace.xs),
                          _buildRatioBadge(c, t, '🎬 Outro 5%', '${budget.outroWords} từ', c.success),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              // 4. Hero Call To Action Button
              Padding(
                padding: const EdgeInsets.all(AppSpace.lg),
                child: AppButton.primary(
                  width: double.infinity,
                  height: AppSize.form,
                  icon: Icons.rocket_launch_outlined,
                  label: '🚀 PHÂN TÍCH & TẠO KỊCH BẢN CHO ${videoName.toUpperCase()}',
                  isLoading: state.isAnalyzing,
                  onPressed: state.isAnalyzing ? null : () => controller.startAnalysis(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRatioBadge(AppThemeColors c, AppText t, String title, String words, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.xs, horizontal: AppSpace.xs),
        decoration: BoxDecoration(
          color: color.tint(),
          borderRadius: BorderRadius.circular(AppRadius.control),
          border: Border.all(color: color.tint(0.28), width: 1),
        ),
        child: Column(
          children: [
            Text(
              title,
              style: t.caption.copyWith(fontWeight: FontWeight.w600, color: color),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: AppSpace.xxs),
            Text(
              words,
              style: t.caption.copyWith(fontWeight: FontWeight.w600, color: c.textSecondary),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRegionVisualGizmo(
    BuildContext context,
    WidgetRef ref,
    AppConfig config,
    AppThemeColors c,
    AppText t,
  ) {
    final region = config.inpaintRegion ?? const [0.58, 0.08, 0.64, 0.94];
    final subRegion = config.subtitleRegion;

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;

        final top = (region[0] * h).clamp(0.0, h);
        final left = (region[1] * w).clamp(0.0, w);
        final bottom = (region[2] * h).clamp(0.0, h);
        final right = (region[3] * w).clamp(0.0, w);
        final boxW = (right - left).clamp(4.0, w);
        final boxH = (bottom - top).clamp(4.0, h);

        return Stack(
          children: [
            // 1. Inpaint Bounding Box
            if (state.enableInpaint)
              Positioned(
                top: top,
                left: left,
                width: boxW,
                height: boxH,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(
                      sigmaX: ((config.inpaintBlurRadius) * 0.45).clamp(2.0, 30.0),
                      sigmaY: ((config.inpaintBlurRadius) * 0.45).clamp(2.0, 30.0),
                    ),
                    child: Container(
                      decoration: BoxDecoration(
                        color: config.inpaintEngine == 'box_color'
                            ? c.info.tint(0.25)
                            : Colors.transparent,
                        border: Border.all(color: c.info, width: 1.5),
                        borderRadius: BorderRadius.circular(AppRadius.chip),
                      ),
                      alignment: Alignment.center,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
                        decoration: BoxDecoration(
                          color: c.canvasBg.withOpacity(0.8),
                          borderRadius: BorderRadius.circular(AppRadius.chip),
                        ),
                        child: Text(
                          '🟦 VÙNG CHE SUB CŨ (INPAINT)',
                          style: t.caption.copyWith(
                            fontWeight: FontWeight.w600,
                            color: c.info,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),

            // 2. Subtitle Preview Bar
            if (state.burnSubtitles)
              Positioned(
                left: AppSpace.lg,
                right: AppSpace.lg,
                bottom: subRegion != null && subRegion.length == 4
                    ? ((1.0 - subRegion[2]) * h).clamp(8.0, h - 30)
                    : 14.0,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xxs),
                  decoration: BoxDecoration(
                    color: c.canvasBg.withOpacity(0.6),
                    borderRadius: BorderRadius.circular(AppRadius.chip),
                    border: Border.all(color: c.accent.withOpacity(0.7), width: 1),
                  ),
                  child: Text(
                    '🟨 [Demo Sub] Một đứa trẻ ba tuổi rưỡi đi lạc giữa rừng sâu...',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: config.fontName.isNotEmpty ? config.fontName : 'Inter',
                      fontSize: ((double.tryParse(config.fontSize) ?? 34.0) * 0.35).clamp(10.0, 15.0), // ui-exempt: scaled subtitle preview
                      fontWeight: FontWeight.w600,
                      color: Colors.white, // ui-exempt: subtitle demo text over video
                      shadows: const [
                        Shadow(
                          color: Colors.black, // ui-exempt: subtitle outline shadow
                          blurRadius: 4,
                          offset: Offset(1, 1),
                        ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),

            // 3. Quick Action: Button Căn Chỉnh Vùng Trực Tiếp Trên Video
            Positioned(
              top: AppSpace.sm,
              right: AppSpace.sm,
              child: Material(
                color: c.canvasBg.withOpacity(0.75),
                borderRadius: BorderRadius.circular(AppRadius.control),
                child: InkWell(
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  onTap: () async {
                    final res = await RegionPickerDialog.show(
                      context,
                      title: 'Căn Chỉnh Vùng Inpaint Xóa Sub Cũ',
                      initialRegion: config.inpaintRegion,
                    );
                    if (res != null) {
                      ref.read(configProvider.notifier).setField(
                            (s) => s.copyWith(inpaintRegion: res),
                          );
                    }
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.crop_rounded, size: 14, color: c.accent),
                        const SizedBox(width: AppSpace.xs),
                        Text(
                          'Căn chỉnh vùng',
                          style: t.label.copyWith(
                            fontWeight: FontWeight.w600,
                            color: Colors.white, // ui-exempt: text over dark video
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
