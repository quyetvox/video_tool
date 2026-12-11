import 'package:flutter/material.dart';
import '../../../../theme/app_theme.dart';
import '../../../../widgets/app_kit.dart';
import '../../../../widgets/settings_section_card.dart';
import '../controllers/movie_review_controller.dart';
import '../models/movie_review_model.dart';

class ReviewActsStructureTab extends StatelessWidget {
  final MovieReviewState state;
  final MovieReviewController controller;

  const ReviewActsStructureTab({
    super.key,
    required this.state,
    required this.controller,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final hookColor = c.warning;
    final storyColor = c.success;
    final reviewColor = c.ai;
    final outroColor = c.info;

    final actConfig = state.actConfig;
    final budget = state.wordBudget;

    return ListView(
      padding: const EdgeInsets.all(AppSpace.md),
      children: [
        // ── 1. THANH TỶ LỆ TỔNG QUAN ──
        SettingsSectionCard(
          title: '1. Phân Bổ Tỷ Lệ Thời Lượng (Tổng 100%)',
          icon: Icons.pie_chart_outline,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Bố cục: ${state.reviewStyle.label}',
                  style: t.label.copyWith(fontWeight: FontWeight.w600, color: c.textSecondary),
                ),
                AppButton.ghost(
                  height: AppSize.compact,
                  icon: Icons.refresh_rounded,
                  label: 'Khôi phục chuẩn',
                  onPressed: () => controller.resetActRatios(),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.sm),

            // Visual Segmented Bar
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.control),
              child: SizedBox(
                height: 18,
                child: Row(
                  children: [
                    if (actConfig.enableHook && actConfig.hookPct > 0)
                      Expanded(
                        flex: (actConfig.hookPct * 100).round(),
                        child: Container(
                          color: hookColor,
                          alignment: Alignment.center,
                          child: Text(
                            '${(actConfig.hookPct * 100).round()}%',
                            style: t.caption.copyWith(fontWeight: FontWeight.w600, color: c.onAccent),
                          ),
                        ),
                      ),
                    if (actConfig.enableStory && actConfig.storyPct > 0)
                      Expanded(
                        flex: (actConfig.storyPct * 100).round(),
                        child: Container(
                          color: storyColor,
                          alignment: Alignment.center,
                          child: Text(
                            '${(actConfig.storyPct * 100).round()}%',
                            style: t.caption.copyWith(
                              fontWeight: FontWeight.w600,
                              color: Colors.white, // ui-exempt: text on semantic segment bar
                            ),
                          ),
                        ),
                      ),
                    if (actConfig.enableReview && actConfig.reviewPct > 0)
                      Expanded(
                        flex: (actConfig.reviewPct * 100).round(),
                        child: Container(
                          color: reviewColor,
                          alignment: Alignment.center,
                          child: Text(
                            '${(actConfig.reviewPct * 100).round()}%',
                            style: t.caption.copyWith(
                              fontWeight: FontWeight.w600,
                              color: Colors.white, // ui-exempt: text on semantic segment bar
                            ),
                          ),
                        ),
                      ),
                    if (actConfig.enableOutro && actConfig.outroPct > 0)
                      Expanded(
                        flex: (actConfig.outroPct * 100).round(),
                        child: Container(
                          color: outroColor,
                          alignment: Alignment.center,
                          child: Text(
                            '${(actConfig.outroPct * 100).round()}%',
                            style: t.caption.copyWith(
                              fontWeight: FontWeight.w600,
                              color: Colors.white, // ui-exempt: text on semantic segment bar
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpace.sm),

            // Legend indicators
            Wrap(
              spacing: AppSpace.md,
              runSpacing: AppSpace.xs,
              children: [
                _buildLegendItem(c, t, 'Hook', hookColor, actConfig.enableHook, actConfig.hookPct, budget.hookWords),
                _buildLegendItem(c, t, 'Cốt truyện', storyColor, actConfig.enableStory, actConfig.storyPct, budget.storyWords),
                _buildLegendItem(c, t, 'Bình luận', reviewColor, actConfig.enableReview, actConfig.reviewPct, budget.reviewWords),
                _buildLegendItem(c, t, 'Outro', outroColor, actConfig.enableOutro, actConfig.outroPct, budget.outroWords),
              ],
            ),
            const SizedBox(height: AppSpace.xs),
            Text(
              '💡 Cơ chế Story-Anchor: Kéo tỷ lệ Hook, Review, Outro sẽ tự động bù trừ vào Cốt truyện để luôn đạt tròn 100%.',
              style: t.caption.copyWith(color: c.textMuted, height: 1.3),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.sm),

        // ── 2. CẤU HÌNH TỪNG HỒI ──
        SettingsSectionCard(
          title: '2. Tùy Chỉnh Hồi Kịch Bản',
          icon: Icons.tune_outlined,
          children: [
            // 2.1 Hook
            _buildActCard(
              context: context,
              title: 'Mở đầu kịch tính (Hook)',
              subtitle: 'Gợi mở nút thắt éo le hoặc cao trào ấn tượng để giữ chân người xem trong 5-15s đầu.',
              color: hookColor,
              enabled: actConfig.enableHook,
              pct: actConfig.hookPct,
              wordCount: budget.hookWords,
              onToggle: (val) => controller.toggleAct('hook', val),
              onPctChanged: (val) => controller.updateActPct('hook', val),
              minPct: 0.05,
              maxPct: 0.40,
            ),
            const SizedBox(height: AppSpace.sm),

            // 2.2 Story
            _buildActCard(
              context: context,
              title: 'Cốt truyện chính (Storyline)',
              subtitle: 'Kể lại các diễn biến kịch bản theo chuỗi các hồi và cảnh quay tiêu biểu của phim.',
              color: storyColor,
              enabled: actConfig.enableStory,
              pct: actConfig.storyPct,
              wordCount: budget.storyWords,
              onToggle: (val) => controller.toggleAct('story', val),
              onPctChanged: (val) => controller.updateActPct('story', val),
              minPct: 0.20,
              maxPct: 0.90,
              isStoryAnchor: true,
            ),
            const SizedBox(height: AppSpace.sm),

            // 2.3 Review
            _buildActCard(
              context: context,
              title: 'Bình luận & Phê bình (Review)',
              subtitle: 'Mổ xẻ ý nghĩa biểu tượng, diễn xuất, kỹ xảo, triết lý hoặc các cú twist bất ngờ.',
              color: reviewColor,
              enabled: actConfig.enableReview,
              pct: actConfig.reviewPct,
              wordCount: budget.reviewWords,
              onToggle: (val) => controller.toggleAct('review', val),
              onPctChanged: (val) => controller.updateActPct('review', val),
              minPct: 0.05,
              maxPct: 0.50,
            ),
            const SizedBox(height: AppSpace.sm),

            // 2.4 Outro
            _buildActCard(
              context: context,
              title: 'Kết bài & Kêu gọi (Outro)',
              subtitle: 'Tổng kết thông điệp cốt lõi, chấm điểm và kêu gọi người xem like / subscribe.',
              color: outroColor,
              enabled: actConfig.enableOutro,
              pct: actConfig.outroPct,
              wordCount: budget.outroWords,
              onToggle: (val) => controller.toggleAct('outro', val),
              onPctChanged: (val) => controller.updateActPct('outro', val),
              minPct: 0.02,
              maxPct: 0.25,
            ),
          ],
        ),
        const SizedBox(height: AppSpace.sm),

        // ── 3. CHỌN CHƯƠNG TỪ BLUEPRINT ──
        SettingsSectionCard(
          title: '3. Danh Sách Chương Cốt Truyện',
          icon: Icons.list_alt_outlined,
          children: [
            if (actConfig.availableChapters.isEmpty) ...[
              Container(
                padding: const EdgeInsets.all(AppSpace.md),
                decoration: BoxDecoration(
                  color: c.surfaceRaised,
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  border: Border.all(color: c.border, width: 1),
                ),
                child: Row(
                  children: [
                    Icon(Icons.info_outline, size: 16, color: c.accentText),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: Text(
                        'Chưa có danh sách chương. Sau khi chạy Phân tích Phim (Bước 1), AI sẽ tự động lập dàn ý các chương cốt truyện tại đây.',
                        style: t.label.copyWith(color: c.textSecondary, height: 1.3),
                      ),
                    ),
                  ],
                ),
              ),
            ] else ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Đã phát hiện ${actConfig.availableChapters.length} chương từ Blueprint:',
                    style: t.label.copyWith(fontWeight: FontWeight.w600, color: c.text),
                  ),
                  Row(
                    children: [
                      AppButton.ghost(
                        height: AppSize.compact,
                        label: 'Chọn hết',
                        onPressed: () => controller.selectAllChapters(true),
                      ),
                      const SizedBox(width: AppSpace.xs),
                      AppButton.ghost(
                        height: AppSize.compact,
                        label: 'Bỏ chọn',
                        onPressed: () => controller.selectAllChapters(false),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.xs),
              ...actConfig.availableChapters.map((ch) {
                final chId = ch['chapter_id'] as int? ?? 0;
                final chTitle = ch['title'] as String? ?? 'Chương $chId';
                final timeRange = ch['time_range'] as String? ?? '';
                final isSelected = actConfig.selectedChapterIds.isEmpty || actConfig.selectedChapterIds.contains(chId);

                return CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(
                    chTitle,
                    style: t.label.copyWith(
                      fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                      color: isSelected ? c.text : c.textMuted,
                    ),
                  ),
                  subtitle: timeRange.isNotEmpty
                      ? Text(timeRange, style: t.caption.copyWith(color: c.textMuted))
                      : null,
                  value: isSelected,
                  activeColor: storyColor,
                  onChanged: (val) => controller.toggleChapter(chId),
                );
              }),
            ],
          ],
        ),
      ],
    );
  }

  Widget _buildLegendItem(
    AppThemeColors c,
    AppText t,
    String name,
    Color color,
    bool enabled,
    double pct,
    int words,
  ) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: enabled ? color : c.textMuted,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: AppSpace.xs),
        Text(
          '$name: ${enabled ? "${(pct * 100).round()}% (~$words từ)" : "Tắt"}',
          style: t.caption.copyWith(
            color: enabled ? c.text : c.textMuted,
            fontWeight: enabled ? FontWeight.w500 : FontWeight.w400,
          ),
        ),
      ],
    );
  }

  Widget _buildActCard({
    required BuildContext context,
    required String title,
    required String subtitle,
    required Color color,
    required bool enabled,
    required double pct,
    required int wordCount,
    required ValueChanged<bool> onToggle,
    required ValueChanged<double> onPctChanged,
    required double minPct,
    required double maxPct,
    bool isStoryAnchor = false,
  }) {
    final c = context.colors;
    final t = context.text;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.sm),
      decoration: BoxDecoration(
        color: c.surfaceRaised,
        borderRadius: BorderRadius.circular(AppRadius.control),
        border: Border.all(
          color: enabled ? color.tint(0.35) : c.border,
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppCheckbox(
                value: enabled,
                onChanged: (v) => onToggle(v ?? false),
              ),
              const SizedBox(width: AppSpace.xs),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: t.label.copyWith(
                        fontWeight: FontWeight.w600,
                        color: enabled ? c.text : c.textMuted,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: t.caption.copyWith(color: c.textMuted, height: 1.2),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpace.xs),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
                decoration: BoxDecoration(
                  color: enabled ? color.tint(0.15) : Colors.transparent,
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                  border: Border.all(color: enabled ? color : c.border, width: 1),
                ),
                child: Text(
                  enabled ? '${(pct * 100).round()}% (~$wordCount từ)' : 'Đã tắt (0%)',
                  style: t.caption.copyWith(
                    fontWeight: FontWeight.w600,
                    color: enabled ? color : c.textMuted,
                  ),
                ),
              ),
            ],
          ),
          if (enabled) ...[
            const SizedBox(height: AppSpace.xs),
            Row(
              children: [
                Text(
                  '${(minPct * 100).round()}%',
                  style: t.caption.copyWith(color: c.textMuted),
                ),
                Expanded(
                  child: Slider(
                    value: pct.clamp(minPct, maxPct),
                    min: minPct,
                    max: maxPct,
                    divisions: ((maxPct - minPct) * 100).round(),
                    activeColor: color,
                    inactiveColor: c.border,
                    onChanged: onPctChanged,
                  ),
                ),
                Text(
                  '${(maxPct * 100).round()}%',
                  style: t.caption.copyWith(color: c.textMuted),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
