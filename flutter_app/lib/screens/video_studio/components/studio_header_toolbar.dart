import 'package:flutter/material.dart';
import '../../../theme/app_theme.dart';
import '../../../models/studio_draft.dart';
import '../../../models/studio_state.dart';
import '../../../models/video_file.dart';
import '../../../widgets/app_kit.dart';

/// Top Header Toolbar for Video Studio.
/// Contains tool mode indicator, selected video badge, undo/redo, draft actions, and primary Export CTA.
class StudioHeaderToolbar extends StatelessWidget {
  final StudioToolMode toolMode;
  final VideoFile? selectedVideo;
  final bool canUndo;
  final bool canRedo;
  final VoidCallback? onUndo;
  final VoidCallback? onRedo;
  final StudioDraft? activeDraft;
  final List<StudioDraft> availableDrafts;
  final VoidCallback? onSaveDraft;
  final VoidCallback? onShowDraftsMenu;
  final VoidCallback? onClearSession;
  final bool isProcessing;
  final double exportProgress;
  final VoidCallback? onExport;

  const StudioHeaderToolbar({
    super.key,
    required this.toolMode,
    required this.selectedVideo,
    required this.canUndo,
    required this.canRedo,
    this.onUndo,
    this.onRedo,
    this.activeDraft,
    required this.availableDrafts,
    this.onSaveDraft,
    this.onShowDraftsMenu,
    this.onClearSession,
    required this.isProcessing,
    required this.exportProgress,
    this.onExport,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;

    return Container(
      height: AppSize.bar,
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(bottom: BorderSide(color: c.border)),
      ),
      child: Row(
        children: [
          Icon(
            toolMode == StudioToolMode.cut
                ? Icons.content_cut
                : (toolMode == StudioToolMode.split
                    ? Icons.splitscreen
                    : (toolMode == StudioToolMode.merge ? Icons.layers : Icons.auto_awesome_mosaic)),
            size: 16,
            color: toolMode == StudioToolMode.cut ? c.danger : c.accentText,
          ),
          const SizedBox(width: AppSpace.sm),
          Flexible(
            child: Text(
              'Biên tập & Ghép nối',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: t.body.copyWith(color: c.textSecondary),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
            child: Text('›', style: t.body.copyWith(color: c.textMuted)),
          ),
          Flexible(
            child: Text(
              toolMode == StudioToolMode.cut
                  ? 'Cắt bỏ rác (Cut)'
                  : (toolMode == StudioToolMode.split
                      ? 'Chia clip (Split)'
                      : (toolMode == StudioToolMode.merge ? 'Ghép video (Merge)' : 'Biên tập đa lớp')),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: t.bodyStrong.copyWith(
                color: toolMode == StudioToolMode.cut ? c.danger : c.accentText,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),

          const SizedBox(width: AppSpace.md),

          // Active Video Switcher pill
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xxs),
              decoration: BoxDecoration(
                color: c.accent.tint(),
                borderRadius: BorderRadius.circular(AppRadius.chip),
                border: Border.all(color: c.accent.tint(0.28)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.movie_outlined, size: 12, color: c.accentText),
                  const SizedBox(width: AppSpace.xs),
                  Flexible(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 160),
                      child: Text(
                        selectedVideo?.basename ?? 'Chọn video từ sidebar',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.label.copyWith(color: c.text),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          const Spacer(),

          // Undo / Redo using AppIconButton
          AppIconButton(
            icon: Icons.undo,
            color: canUndo ? c.text : c.textMuted,
            tooltip: 'Hoàn tác (Ctrl+Z)',
            onPressed: canUndo ? onUndo : null,
          ),
          const SizedBox(width: AppSpace.xxs),
          AppIconButton(
            icon: Icons.redo,
            color: canRedo ? c.text : c.textMuted,
            tooltip: 'Làm lại (Ctrl+Shift+Z)',
            onPressed: canRedo ? onRedo : null,
          ),

          const SizedBox(width: AppSpace.sm),

          // 💾 Save Draft Button
          AppButton.secondary(
            icon: Icons.save_outlined,
            label: activeDraft != null ? '💾 Lưu (${activeDraft!.name})' : 'Lưu nháp',
            fontSize: 11,
            onPressed: onSaveDraft,
          ),
          const SizedBox(width: AppSpace.xs),

          // 📂 Drafts Switcher Button
          AppButton(
            variant: availableDrafts.isNotEmpty ? AppButtonVariant.secondary : AppButtonVariant.ghost,
            icon: Icons.folder_open_rounded,
            label: 'Bản nháp (${availableDrafts.length}) ▾',
            fontSize: 11,
            onPressed: onShowDraftsMenu,
          ),
          const SizedBox(width: AppSpace.xs),

          // 🗑️ Clear Session Button
          AppButton.ghost(
            icon: Icons.refresh_rounded,
            label: 'Làm mới',
            fontSize: 11,
            onPressed: onClearSession,
          ),
          const SizedBox(width: AppSpace.sm),

          // Master Export CTA Button
          AppButton.primary(
            icon: Icons.download,
            isLoading: isProcessing,
            label: isProcessing
                ? (toolMode == StudioToolMode.composite && exportProgress > 0
                    ? 'Đang Render... ${(exportProgress * 100).toInt()}%'
                    : 'Đang Xử Lý...')
                : (toolMode == StudioToolMode.cut
                    ? 'Cắt bỏ rác & Xuất'
                    : (toolMode == StudioToolMode.split
                        ? 'Xuất các đoạn chia'
                        : (toolMode == StudioToolMode.composite ? 'Xuất Video Đa Lớp' : 'Ghép & Xuất video'))),
            fontSize: 11,
            onPressed: isProcessing ? null : onExport,
          ),
        ],
      ),
    );
  }
}
