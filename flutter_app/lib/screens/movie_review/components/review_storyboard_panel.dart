import 'package:flutter/material.dart';
import '../../../../theme/app_theme.dart';
import '../../../../widgets/app_kit.dart';
import '../controllers/movie_review_controller.dart';
import '../models/movie_review_model.dart';
import 'review_stats_bar.dart';
import 'review_storyboard_card.dart';
import 'review_video_hero_card.dart';

class ReviewStoryboardPanel extends StatelessWidget {
  final MovieReviewState state;
  final MovieReviewController controller;

  const ReviewStoryboardPanel({
    super.key,
    required this.state,
    required this.controller,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    final hookCount = state.segments.where((s) => s.section == 'hook').length;
    final storyCount = state.segments.where((s) => s.section == 'storytelling' || s.section == 'story').length;
    final reviewCount = state.segments.where((s) => s.section == 'review').length;
    final outroCount = state.segments.where((s) => s.section == 'outro').length;

    final filteredSegments = state.activeSectionTab == 'all'
        ? state.segments
        : state.segments.where((s) {
            if (state.activeSectionTab == 'storytelling') {
              return s.section == 'storytelling' || s.section == 'story';
            }
            return s.section == state.activeSectionTab;
          }).toList();

    return Column(
      children: [
        // 1. Top Stats Bar
        ReviewStatsBar(state: state),

        // 2. Section Navigation Tabs
        Container(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg, vertical: AppSpace.sm),
          decoration: BoxDecoration(
            color: c.surface,
            border: Border(bottom: BorderSide(color: c.border, width: 1)),
          ),
          child: Row(
            children: [
              _buildTabButton(context, 'all', 'Tất cả (${state.segments.length})'),
              const SizedBox(width: AppSpace.sm),
              _buildTabButton(context, 'hook', '🪝 Hook ($hookCount)'),
              const SizedBox(width: AppSpace.sm),
              _buildTabButton(context, 'storytelling', '📖 Story ($storyCount)'),
              const SizedBox(width: AppSpace.sm),
              _buildTabButton(context, 'review', '🔍 Review ($reviewCount)'),
              const SizedBox(width: AppSpace.sm),
              _buildTabButton(context, 'outro', '🎬 Outro ($outroCount)'),
              const Spacer(),
              if (state.segments.isNotEmpty)
                AppButton.secondary(
                  height: AppSize.control,
                  icon: Icons.add_rounded,
                  label: 'Thêm câu thoại',
                  onPressed: () {
                    final section = state.activeSectionTab == 'all' ? 'storytelling' : state.activeSectionTab;
                    controller.addSegment(section);
                  },
                ),
            ],
          ),
        ),

        // 3. Body Workspace
        Expanded(
          child: Container(
            color: c.bg,
            child: state.isAnalyzing
                ? _buildAnalyzingState(context)
                : (state.segments.isEmpty
                    ? (state.videoPath != null
                        ? ReviewVideoHeroCard(state: state, controller: controller)
                        : _buildEmptyState(context))
                    : ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: filteredSegments.length,
                        itemBuilder: (context, index) {
                          final seg = filteredSegments[index];
                          return ReviewStoryboardCard(
                            key: ValueKey('seg_${seg.id}'),
                            segment: seg,
                            projectName: state.projectName ?? 'default',
                            videoName: state.videoName ?? '',
                            workspacePath: controller.workspacePath,
                            ttsSpeed: state.ttsSpeed,
                            availableScenes: state.availableScenes,
                            isPlayingTts: state.currentlyPlayingSegmentId == seg.id,
                            onTextChanged: (newText) => controller.updateSegmentText(seg.id, newText),
                            onAddScene: (sc) => controller.addSceneToSegment(seg.id, sc),
                            onRemoveScene: (scId) => controller.removeSceneFromSegment(seg.id, scId),
                            onDeleteSegment: () => controller.deleteSegment(seg.id),
                            onPreviewTts: () => controller.previewTts(seg.id, seg.voiceoverText),
                            onSplitSegment: () => controller.splitSegment(seg.id),
                            onMergeWithNext: () => controller.mergeWithNextSegment(seg.id),
                          );
                        },
                      )),
          ),
        ),
      ],
    );
  }

  Widget _buildTabButton(BuildContext context, String tabId, String label) {
    final c = context.colors;
    final t = context.text;
    final isActive = state.activeSectionTab == tabId;

    return InkWell(
      onTap: () => controller.setActiveTab(tabId),
      borderRadius: BorderRadius.circular(AppRadius.control),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
        decoration: BoxDecoration(
          color: isActive ? c.accent.tint() : Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadius.control),
          border: Border.all(
            color: isActive ? c.accent.tint(0.28) : Colors.transparent,
            width: 1,
          ),
        ),
        child: Text(
          label,
          style: t.label.copyWith(
            fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
            color: isActive ? c.accentText : c.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _buildAnalyzingState(BuildContext context) {
    final c = context.colors;
    final t = context.text;

    return Center(
      child: Container(
        width: 480,
        padding: const EdgeInsets.all(AppSpace.xl),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: Border.all(color: c.border, width: 1),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 40,
              height: 40,
              child: CircularProgressIndicator(strokeWidth: 3, color: c.accent),
            ),
            const SizedBox(height: AppSpace.lg),
            Text(
              'AI Two-Stage Movie Review Engine',
              style: t.title,
            ),
            const SizedBox(height: AppSpace.sm),
            Text(
              state.statusMessage,
              textAlign: TextAlign.center,
              style: t.body.copyWith(color: c.textSecondary),
            ),
            const SizedBox(height: AppSpace.lg),
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.chip),
              child: LinearProgressIndicator(
                value: state.progress > 0 ? state.progress : null,
                minHeight: 2,
                backgroundColor: c.border,
                valueColor: AlwaysStoppedAnimation<Color>(c.accent),
              ),
            ),
            const SizedBox(height: AppSpace.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Tiến độ: ${(state.progress * 100).toStringAsFixed(0)}%',
                  style: t.label.copyWith(color: c.textMuted),
                ),
                AppButton(
                  label: 'Hủy bỏ',
                  variant: AppButtonVariant.danger,
                  onPressed: controller.cancelProcess,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    final c = context.colors;
    final t = context.text;

    return Center(
      child: Container(
        width: 520,
        padding: const EdgeInsets.all(AppSpace.xl),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: Border.all(color: c.border, width: 1),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(AppSpace.lg),
              decoration: BoxDecoration(
                color: c.accent.tint(),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.movie_creation_outlined, size: 20, color: c.accentText),
            ),
            const SizedBox(height: AppSpace.lg),
            Text(
              'Studio Review Phim Tự Động (AI SOP)',
              style: t.heading,
            ),
            const SizedBox(height: AppSpace.sm),
            Text(
              'Hệ thống áp dụng công nghệ Two-Stage Hierarchical tiết kiệm 90% token, tự động bóc tách dàn ý 5 hồi và sinh kịch bản chuẩn tỷ lệ vàng 4 phần:\n'
              '• The Hook (5%) — Mở bài giật gân\n'
              '• Storytelling (70%) — Mạch truyện chính\n'
              '• The Review (20%) — Đánh giá & Nhặt sạn\n'
              '• The Outro (5%) — Chấm điểm & CTA',
              textAlign: TextAlign.left,
              style: t.body.copyWith(height: 1.5, color: c.textSecondary),
            ),
            const SizedBox(height: AppSpace.lg),
            Text(
              '👈 Vui lòng chọn file phim ở thanh bên trái và bấm "🚀 PHÂN TÍCH & TẠO KỊCH BẢN"',
              textAlign: TextAlign.center,
              style: t.bodyStrong.copyWith(color: c.accentText),
            ),
          ],
        ),
      ),
    );
  }
}
