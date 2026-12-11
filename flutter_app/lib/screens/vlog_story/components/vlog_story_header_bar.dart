import 'package:flutter/material.dart';
import '../../../../theme/app_palette.dart';
import '../../../../theme/tokens.dart';
import '../../../../widgets/app_kit.dart';
import '../../../../widgets/config_save_button.dart';
import '../../../../widgets/tool_header_toolbar.dart';
import '../controllers/vlog_story_controller.dart';
import '../models/vlog_segment_model.dart';

/// Thanh công cụ Sub-Header 44px chuẩn mực dành riêng cho Tab Kể Chuyện Vlog.
/// Cung cấp truy cập trực tiếp các nút: Tạo kịch bản AI, Tiếp tục dựng / Xuất video, Dừng tiến trình.
class VlogStoryHeaderBar extends StatelessWidget {
  final VlogStoryState state;
  final VlogStoryController controller;

  const VlogStoryHeaderBar({
    super.key,
    required this.state,
    required this.controller,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final isBusy = state.isProcessing;
    final hasVideo = state.videoPath.isNotEmpty;

    return ToolHeaderToolbar(
      icon: Icon(
        Icons.auto_stories_outlined,
        size: 16,
        color: c.accentText,
      ),
      title: 'AI Kể Chuyện Vlog',
      breadcrumb: state.videoName.isNotEmpty
          ? state.videoName
          : 'Chưa chọn video',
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
                    state.statusMessage.isNotEmpty
                        ? state.statusMessage
                        : (state.isGeneratingScript ? 'Đang tạo kịch bản...' : 'Đang dựng video...'),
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
                '${state.style.label} • ${state.segments.length} đoạn',
                style: t.label.copyWith(
                  color: c.textSecondary,
                ),
              ),
            ),
      actions: [
        const ConfigSaveButton(),
        const SizedBox(width: AppSpace.xs),

        // ⏹️ Nút Dừng khi đang xử lý
        if (isBusy) ...[
          AppButton.danger(
            icon: Icons.stop_outlined,
            label: 'Dừng',
            onPressed: controller.cancelActiveTask,
          ),
          const SizedBox(width: AppSpace.sm),
        ],

        // ✨ Nút Tạo Kịch Bản AI
        AppButton.ai(
          icon: Icons.auto_awesome_outlined,
          label: 'Tạo Kịch Bản',
          onPressed: hasVideo && !isBusy ? () => controller.generateScript() : null,
        ),

        const SizedBox(width: AppSpace.xs),

        // 🚀 Nút Xuất Video / Resume Render
        AppButton.primary(
          icon: Icons.movie_filter_outlined,
          label: 'Xuất Video',
          onPressed: hasVideo && !isBusy ? () => controller.renderFinalVideo() : null,
        ),
      ],
    );
  }
}
