import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import '../../../../theme/app_theme.dart';
import '../../../../utils/app_path_utils.dart';
import '../../../../widgets/app_kit.dart';
import '../../../../widgets/video_player_widget.dart';
import '../controllers/movie_review_controller.dart';
import '../models/movie_review_model.dart';
import 'review_step_progress_widget.dart';

class ReviewPreviewPanel extends StatefulWidget {
  final MovieReviewState state;
  final MovieReviewController controller;

  const ReviewPreviewPanel({
    super.key,
    required this.state,
    required this.controller,
  });

  @override
  State<ReviewPreviewPanel> createState() => _ReviewPreviewPanelState();
}

class _ReviewPreviewPanelState extends State<ReviewPreviewPanel> {
  int _activeTab = 0; // 0: Xuất Bản & Logs, 1: Tiến Trình 7 Bước

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final state = widget.state;
    final controller = widget.controller;
    final hasOutput = state.outputVideoPath != null && File(state.outputVideoPath!).existsSync();

    return Container(
      color: c.surface,
      child: Column(
        children: [
          // ── HEADER WITH 2-TAB SWITCHER ──
          Container(
            padding: const EdgeInsets.fromLTRB(AppSpace.md, AppSpace.sm, AppSpace.md, AppSpace.sm),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: c.border, width: 1)),
            ),
            child: Row(
              children: [
                _buildHeaderTab(
                  index: 0,
                  label: '🎬 Xuất Bản & Logs',
                  isActive: _activeTab == 0,
                  c: c,
                  t: t,
                ),
                const SizedBox(width: AppSpace.sm),
                _buildHeaderTab(
                  index: 1,
                  label: '📋 Tiến Trình 7 Bước',
                  isActive: _activeTab == 1,
                  c: c,
                  t: t,
                ),
              ],
            ),
          ),

          // ── BODY CONTENT ──
          Expanded(
            child: _activeTab == 1
                ? ListView(
                    padding: const EdgeInsets.all(AppSpace.md),
                    children: [
                      ReviewStepProgressWidget(
                        state: state,
                        workspacePath: controller.workspacePath,
                        outputVideoPath: state.outputVideoPath,
                        onRerunStep: (stepId) => controller.rerunFromStep(stepId),
                        onDeleteStepCache: (stepId) => controller.deleteStepCache(stepId),
                      ),
                      const SizedBox(height: AppSpace.md),
                      Container(
                        padding: const EdgeInsets.all(AppSpace.sm),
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
                                Icon(Icons.folder_outlined, size: 14, color: c.textMuted),
                                const SizedBox(width: AppSpace.xs),
                                Text(
                                  'Thư mục lưu trữ workspace:',
                                  style: t.label.copyWith(fontWeight: FontWeight.w600, color: c.textSecondary),
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpace.xs),
                            SelectableText(
                              controller.workspacePath,
                              style: t.mono(size: 10, color: c.textMuted),
                            ),
                          ],
                        ),
                      ),
                    ],
                  )
                : ListView(
                    padding: const EdgeInsets.all(AppSpace.md),
                    children: [
                      // 1. KẾT QUẢ VIDEO HOẶC PREVIEW CARD
                      if (hasOutput)
                        Container(
                          padding: const EdgeInsets.all(AppSpace.md),
                          decoration: BoxDecoration(
                            color: c.surfaceRaised,
                            borderRadius: BorderRadius.circular(AppRadius.card),
                            border: Border.all(color: c.success.tint(0.45), width: 1),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(Icons.check_circle_outline, color: c.success, size: 16),
                                  const SizedBox(width: AppSpace.sm),
                                  Expanded(
                                    child: Text(
                                      'Video Review Hoàn Tất!',
                                      style: t.subtitle.copyWith(color: c.success),
                                    ),
                                  ),
                                  AppIconButton(
                                    icon: Icons.folder_open_outlined,
                                    size: 16,
                                    color: c.accentText,
                                    tooltip: 'Mở thư mục chứa video',
                                    onPressed: () {
                                      AppPathUtils.openLocalFolder(state.outputVideoPath);
                                    },
                                  ),
                                ],
                              ),
                              const SizedBox(height: AppSpace.sm),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(AppRadius.control),
                                child: AspectRatio(
                                  aspectRatio: state.aspectRatio == '9:16' ? 9 / 16 : 16 / 9,
                                  child: VideoPlayerWidget(
                                    key: ValueKey(state.outputVideoPath!),
                                    videoPath: state.outputVideoPath!,
                                    autoPlay: false,
                                  ),
                                ),
                              ),
                              const SizedBox(height: AppSpace.sm),
                              Text(
                                p.basename(state.outputVideoPath!),
                                style: t.label.copyWith(fontWeight: FontWeight.w600, color: c.text),
                              ),
                              const SizedBox(height: AppSpace.xxs),
                              Text(
                                state.outputVideoPath!,
                                style: t.caption.copyWith(color: c.textMuted),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        )
                      else
                        Container(
                          padding: const EdgeInsets.all(AppSpace.lg),
                          decoration: BoxDecoration(
                            color: c.surfaceRaised,
                            borderRadius: BorderRadius.circular(AppRadius.card),
                            border: Border.all(color: c.border, width: 1),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(Icons.movie_filter_outlined, size: 16, color: c.accentText),
                                  const SizedBox(width: AppSpace.sm),
                                  Text(
                                    'Thông Số Video Review Dự Kiến',
                                    style: t.bodyStrong,
                                  ),
                                ],
                              ),
                              const SizedBox(height: AppSpace.md),
                              _buildInfoRow(c, t, 'Tổng câu thoại:', '${state.segments.length} phân đoạn'),
                              _buildInfoRow(c, t, 'Kho cảnh minh họa:', '${state.availableScenes.length} scenes'),
                              _buildInfoRow(c, t, 'Thời lượng ước tính:', '~${(state.estimatedDurationSec / 60).toStringAsFixed(1)} phút'),
                              _buildInfoRow(c, t, 'Tỷ lệ khung hình:', state.aspectRatio == '9:16' ? '9:16 Dọc (TikTok)' : '16:9 Ngang (YouTube)'),
                              _buildInfoRow(c, t, 'Ngôn ngữ review:', state.targetLang.toUpperCase()),
                              _buildInfoRow(c, t, 'Giọng đọc:', state.ttsVoice == 'hoai_my' ? 'Hoài My (Nữ)' : 'Nam Minh (Nam)'),
                              _buildInfoRow(c, t, 'Phụ đề ASS:', state.burnSubtitles ? 'Ghép nổi (Đồng bộ TTS)' : 'Tắt'),
                              _buildInfoRow(c, t, 'Inpaint xóa sub:', state.enableInpaint ? 'Bật làm mờ' : 'Tắt'),
                            ],
                          ),
                        ),

                      const SizedBox(height: AppSpace.lg),

                      // 2. NÚT DỰNG & XUẤT VIDEO HOẶC THẺ TIẾN ĐỘ ĐANG XỬ LÝ
                      if (state.isRendering)
                        _buildRenderingProgressCard(c, t, state, controller)
                      else
                        AppButton.primary(
                          width: double.infinity,
                          height: AppSize.form,
                          icon: Icons.movie_creation_outlined,
                          label: '🎬 DỰNG & XUẤT VIDEO REVIEW',
                          onPressed: state.segments.isEmpty
                              ? null
                              : () => controller.startRender(),
                        ),

                      const SizedBox(height: AppSpace.lg),

                      // 3. CONSOLE LOGS TRỰC TIẾP
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Text('Console Logs', style: t.label.copyWith(fontWeight: FontWeight.w600, color: c.textSecondary)),
                              const SizedBox(width: AppSpace.sm),
                              Text('(${state.consoleLogs.length} dòng)', style: t.caption.copyWith(color: c.textMuted)),
                            ],
                          ),
                          AppIconButton(
                            icon: Icons.copy_rounded,
                            size: 14,
                            color: c.accentText,
                            tooltip: 'Sao chép toàn bộ logs',
                            onPressed: state.consoleLogs.isEmpty
                                ? null
                                : () {
                                    Clipboard.setData(ClipboardData(text: state.consoleLogs.join('\n')));
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('Đã sao chép toàn bộ console logs vào Clipboard!'),
                                        duration: Duration(seconds: 2),
                                      ),
                                    );
                                  },
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpace.xs),
                      Container(
                        height: 180,
                        padding: const EdgeInsets.all(AppSpace.sm),
                        decoration: BoxDecoration(
                          color: c.inset,
                          borderRadius: BorderRadius.circular(AppRadius.control),
                          border: Border.all(color: c.border, width: 1),
                        ),
                        child: state.consoleLogs.isEmpty
                            ? Center(child: Text('Chưa có log tiến trình.', style: t.caption.copyWith(color: c.textMuted)))
                            : ListView.builder(
                                reverse: true,
                                itemCount: state.consoleLogs.length,
                                itemBuilder: (ctx, idx) {
                                  final log = state.consoleLogs[state.consoleLogs.length - 1 - idx];
                                  return Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 1.5),
                                    child: SelectableText(
                                      log,
                                      style: t.mono(size: 10, color: c.textSecondary),
                                    ),
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderTab({
    required int index,
    required String label,
    required bool isActive,
    required AppThemeColors c,
    required AppText t,
  }) {
    return InkWell(
      onTap: () => setState(() => _activeTab = index),
      borderRadius: BorderRadius.circular(AppRadius.control),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
        decoration: BoxDecoration(
          color: isActive ? c.accent.tint() : Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadius.control),
          border: Border.all(
            color: isActive ? c.accent : Colors.transparent,
            width: 1,
          ),
        ),
        child: Text(
          label,
          style: t.label.copyWith(
            fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
            color: isActive ? c.accentText : c.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _buildRenderingProgressCard(
    AppThemeColors c,
    AppText t,
    MovieReviewState state,
    MovieReviewController controller,
  ) {
    final pctInt = (state.progress * 100).clamp(0, 100).toInt();
    return Container(
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: c.surfaceRaised,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: c.accent.tint(0.35), width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(c.accent),
                    ),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  Text(
                    'Đang Dựng Video Review...',
                    style: t.bodyStrong,
                  ),
                ],
              ),
              Text(
                '$pctInt%',
                style: t.mono(
                  size: 14,
                  weight: FontWeight.w600,
                  color: c.accentText,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.chip),
            child: LinearProgressIndicator(
              value: state.progress.clamp(0.0, 1.0),
              minHeight: 2,
              backgroundColor: c.border,
              valueColor: AlwaysStoppedAnimation<Color>(c.accent),
            ),
          ),
          const SizedBox(height: AppSpace.sm),
          Text(
            state.statusMessage.isEmpty ? 'Đang xử lý...' : state.statusMessage,
            style: t.label.copyWith(
              color: c.textSecondary,
              fontStyle: FontStyle.italic,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: AppSpace.md),
          AppButton(
            width: double.infinity,
            height: AppSize.form,
            icon: Icons.stop_circle_outlined,
            label: 'Hủy Bỏ Tiến Trình',
            variant: AppButtonVariant.danger,
            onPressed: controller.cancelProcess,
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(AppThemeColors c, AppText t, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: t.label.copyWith(color: c.textSecondary)),
          Text(value, style: t.label.copyWith(fontWeight: FontWeight.w600, color: c.text)),
        ],
      ),
    );
  }
}
