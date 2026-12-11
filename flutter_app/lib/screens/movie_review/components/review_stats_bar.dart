import 'package:flutter/material.dart';
import '../../../../theme/app_theme.dart';
import '../models/movie_review_model.dart';

class ReviewStatsBar extends StatelessWidget {
  final MovieReviewState state;

  const ReviewStatsBar({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final budget = state.wordBudget;
    final currentWords = state.currentWordCount;
    final targetWords = budget.totalWords;

    final estSec = state.estimatedDurationSec;
    final targetSec = state.targetDurationSec.toDouble();

    final isWordCountGood = (currentWords - targetWords).abs() <= (targetWords * 0.15);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg, vertical: AppSpace.sm),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(bottom: BorderSide(color: c.border, width: 1)),
      ),
      child: Row(
        children: [
          // Thể loại Badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
            decoration: BoxDecoration(
              color: c.accent.tint(),
              borderRadius: BorderRadius.circular(AppRadius.control),
              border: Border.all(color: c.accent.tint(0.28), width: 1),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.movie_filter_outlined, size: 14, color: c.accentText),
                const SizedBox(width: AppSpace.xs),
                Text(
                  state.genre.label,
                  style: t.label.copyWith(fontWeight: FontWeight.w600, color: c.accentText),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpace.md),

          // Định dạng Tỷ lệ Badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
            decoration: BoxDecoration(
              color: c.surfaceRaised,
              borderRadius: BorderRadius.circular(AppRadius.control),
              border: Border.all(color: c.border, width: 1),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  state.aspectRatio == '9:16' ? Icons.stay_current_portrait_outlined : Icons.tv_outlined,
                  size: 14,
                  color: c.textSecondary,
                ),
                const SizedBox(width: AppSpace.xs),
                Text(
                  state.aspectRatio == '9:16' ? '9:16 Dọc (TikTok/Shorts)' : '16:9 Ngang (YouTube)',
                  style: t.label.copyWith(color: c.textSecondary),
                ),
              ],
            ),
          ),

          const Spacer(),

          // Thống kê Số chữ
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.text_snippet_outlined,
                size: 14,
                color: isWordCountGood ? c.success : c.warning,
              ),
              const SizedBox(width: AppSpace.xs),
              Text(
                'Số chữ: ',
                style: t.label.copyWith(color: c.textSecondary),
              ),
              Text(
                '$currentWords',
                style: t.mono(
                  size: 11,
                  weight: FontWeight.w600,
                  color: isWordCountGood ? c.success : c.warning,
                ),
              ),
              Text(
                ' / $targetWords chữ',
                style: t.label.copyWith(color: c.textMuted),
              ),
            ],
          ),
          const SizedBox(width: AppSpace.lg),

          // Thống kê Thời lượng ước tính
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.timer_outlined, size: 14, color: c.accentText),
              const SizedBox(width: AppSpace.xs),
              Text(
                'Thời lượng: ',
                style: t.label.copyWith(color: c.textSecondary),
              ),
              Text(
                _formatDuration(estSec),
                style: t.mono(size: 11, weight: FontWeight.w600, color: c.text),
              ),
              Text(
                ' / ${_formatDuration(targetSec)}',
                style: t.mono(size: 11, color: c.textMuted),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _formatDuration(double sec) {
    final m = (sec / 60).floor();
    final s = (sec % 60).floor();
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }
}
