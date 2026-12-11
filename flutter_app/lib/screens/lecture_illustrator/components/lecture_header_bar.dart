import 'package:flutter/material.dart';
import '../../../../theme/app_theme.dart';
import '../../../../widgets/app_kit.dart';
import '../../../../widgets/config_save_button.dart';
import '../../../../widgets/tool_header_toolbar.dart';
import '../controllers/lecture_illustrator_controller.dart';
import '../models/lecture_illustrator_model.dart';

class LectureHeaderBar extends StatelessWidget {
  final LectureIllustratorState state;
  final LectureIllustratorController controller;

  const LectureHeaderBar({
    super.key,
    required this.state,
    required this.controller,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final isBusy = state.isAnalyzing || state.isRendering;
    final hasVideo = state.videoPath != null && state.videoPath!.isNotEmpty;

    return ToolHeaderToolbar(
      icon: Icon(
        Icons.school_outlined,
        size: 16,
        color: c.accentText,
      ),
      title: 'AI Lecture Illustrator',
      breadcrumb: (state.videoName != null && state.videoName!.isNotEmpty)
          ? state.videoName!
          : 'Chưa chọn video bài giảng',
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
                    width: 9,
                    height: 9,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.5,
                      valueColor: AlwaysStoppedAnimation<Color>(c.warning),
                    ),
                  ),
                  const SizedBox(width: AppSpace.xs),
                  Text(
                    state.isAnalyzing ? 'Đang phân tích bài giảng...' : 'Đang xuất video...',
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
                '${state.batches.length} phân đoạn • ${state.config.visualLayoutPreset.toUpperCase()}',
                style: t.label.copyWith(color: c.textSecondary),
              ),
            ),
      actions: [
        const ConfigSaveButton(),
        const SizedBox(width: AppSpace.xs),

        if (isBusy) ...[
          AppButton.danger(
            icon: Icons.stop_rounded,
            label: 'Dừng',
            onPressed: controller.cancelProcess,
          ),
          const SizedBox(width: 8),
        ],

        AppButton(
          label: 'Phân Tích Bài Giảng',
          icon: Icons.psychology_outlined,
          variant: AppButtonVariant.secondary,
          onPressed: (!hasVideo || isBusy) ? null : () => controller.startAnalysis(),
        ),

        const SizedBox(width: 8),

        AppButton(
          label: 'Xuất Video',
          icon: Icons.movie_creation_outlined,
          variant: AppButtonVariant.primary,
          onPressed: (!hasVideo || state.batches.isEmpty || isBusy)
              ? null
              : () => controller.startRender(),
        ),
      ],
    );
  }
}
