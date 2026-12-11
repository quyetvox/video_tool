import 'package:flutter/material.dart';
import '../../../../theme/app_theme.dart';
import '../../../../widgets/app_kit.dart';
import '../../../../widgets/config_save_button.dart';
import '../../../../widgets/tool_header_toolbar.dart';
import '../controllers/movie_review_controller.dart';
import '../models/movie_review_model.dart';

/// Thanh công cụ Sub-Header 40px chuẩn mực dành riêng cho Tab AI Review Phim.
/// Cung cấp truy cập trực tiếp các nút cốt lõi: Phân tích kịch bản, Dựng & Xuất video, Dừng tiến trình.
class MovieReviewHeaderBar extends StatelessWidget {
  final MovieReviewState state;
  final MovieReviewController controller;

  const MovieReviewHeaderBar({
    super.key,
    required this.state,
    required this.controller,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final isBusy = state.isAnalyzing || state.isRendering;
    final hasVideo = state.hasValidSource;
    final breadcrumbText = state.isSeriesMode
        ? (state.seriesName.isNotEmpty
            ? '${state.seriesName} (${state.episodes.length} tập)'
            : 'Phim bộ (${state.episodes.length} tập)')
        : ((state.videoName != null && state.videoName!.isNotEmpty)
            ? state.videoName!
            : 'Chưa chọn video');

    return ToolHeaderToolbar(
      icon: Icon(
        Icons.local_movies_outlined,
        size: 16,
        color: c.accentText,
      ),
      title: 'AI Review Phim & Tóm Tắt',
      breadcrumb: breadcrumbText,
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
                    state.isAnalyzing ? 'Đang phân tích kịch bản...' : 'Đang dựng video...',
                    style: t.caption.copyWith(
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
                '${state.genre.label} • ~${(state.targetDurationSec / 60).toStringAsFixed(1)}p',
                style: t.caption.copyWith(color: c.textSecondary),
              ),
            ),
      actions: [
        const ConfigSaveButton(),
        const SizedBox(width: AppSpace.xs),

        // ⏹️ Nút Dừng khi đang xử lý
        if (isBusy) ...[
          AppButton.danger(
            icon: Icons.stop_rounded,
            label: 'Dừng',
            onPressed: controller.cancelProcess,
          ),
          const SizedBox(width: AppSpace.sm),
        ],

        // ✨ Nút Phân Tích Kịch Bản
        AppButton(
          icon: Icons.auto_awesome_outlined,
          label: 'Phân Tích AI',
          variant: AppButtonVariant.ai,
          onPressed: hasVideo && !isBusy ? () => controller.startAnalysis() : null,
        ),

        const SizedBox(width: AppSpace.sm),

        // 🎬 Nút Dựng & Xuất Video
        AppButton.primary(
          icon: Icons.movie_filter_outlined,
          label: 'Dựng Video',
          onPressed: hasVideo && !isBusy ? () => controller.startRender() : null,
        ),
      ],
    );
  }
}
