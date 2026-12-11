import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import '../../../../theme/app_theme.dart';
import '../../../../widgets/app_kit.dart';
import '../controllers/lecture_illustrator_controller.dart';
import '../models/lecture_illustrator_model.dart';

const List<Map<String, String>> lectureIllustratorSteps = [
  {
    'id': 'li01_asr',
    'label': '1. Nhận Diện Giọng Nói (ASR)',
    'desc': 'Trích xuất câu thoại & timestamps Whisper (s05_asr.json)',
  },
  {
    'id': 'li02_translate',
    'label': '2. Dịch Thuật & Tri Thức',
    'desc': 'Dịch song ngữ & Phân tích ý đồ sư phạm (lecture_project.json)',
  },
  {
    'id': 'li03_tts',
    'label': '3. Lồng Tiếng TTS Audio-Anchor',
    'desc': 'Sinh giọng đọc AI theo tốc độ thật (thư mục tts/)',
  },
  {
    'id': 'li04_scenes',
    'label': '4. Soạn Kịch Bản Hoạt Cảnh',
    'desc': 'Lập layout HTML/CSS, Mermaid & Motion Concept',
  },
  {
    'id': 'li05_subtitle',
    'label': '5. Phụ Đề ASS & Inpaint',
    'desc': 'Sinh phụ đề song ngữ và áp dụng xóa sub cũ',
  },
  {
    'id': 'li06_encode',
    'label': '6. Xuất Video Thành Phẩm',
    'desc': 'Biên tập composite video & hòa âm (*_illustrated.mp4)',
  },
];

class LectureStepProgressWidget extends StatelessWidget {
  final LectureIllustratorState state;
  final String workspacePath;
  final String? outputVideoPath;
  final LectureIllustratorController? controller;

  const LectureStepProgressWidget({
    super.key,
    required this.state,
    required this.workspacePath,
    this.outputVideoPath,
    this.controller,
  });

  Set<String> _resolveCompletedSteps() {
    final completed = <String>{};
    final wsDir = Directory(workspacePath);
    if (!wsDir.existsSync()) return completed;

    try {
      final wsItems = wsDir.listSync();
      final names = wsItems.map((f) => p.basename(f.path)).toSet();

      // Step 1: ASR
      if (names.contains('s05_asr.json')) {
        completed.add('li01_asr');
      }

      // Step 2 & 4: Project JSON có batches và scenes
      if (names.contains('lecture_project.json') && state.batches.isNotEmpty) {
        completed.add('li02_translate');
        completed.add('li04_scenes');
      }

      // Step 3: TTS
      if (names.contains('tts')) {
        final ttsDir = Directory(p.join(workspacePath, 'tts'));
        if (ttsDir.existsSync() && ttsDir.listSync().isNotEmpty) {
          completed.add('li03_tts');
        }
      }

      // Step 5: Subtitle
      if (names.contains('subtitles_lecture.ass') ||
          names.contains('rendered_batches') ||
          names.contains('clean_video.mp4')) {
        completed.add('li05_subtitle');
      }

      // Step 6: Final Output
      if (outputVideoPath != null && File(outputVideoPath!).existsSync()) {
        completed.add('li06_encode');
      }
    } catch (_) {}

    return completed;
  }

  String? _resolveCurrentRunningStep(Set<String> completed) {
    if (state.isAnalyzing) {
      if (!completed.contains('li01_asr')) return 'li01_asr';
      if (!completed.contains('li02_translate')) return 'li02_translate';
      if (!completed.contains('li03_tts')) return 'li03_tts';
      return 'li04_scenes';
    }
    if (state.isRendering) {
      if (!completed.contains('li05_subtitle')) return 'li05_subtitle';
      return 'li06_encode';
    }
    return null;
  }

  Future<void> _showClearCacheDialog(BuildContext context) async {
    if (controller == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final c = ctx.colors;
        final t = ctx.text;
        return AlertDialog(
          backgroundColor: c.surface,
          title: Row(
            children: [
              Icon(Icons.delete_sweep_rounded, color: c.danger, size: 18),
              const SizedBox(width: AppSpace.sm),
              Text('Xóa Bộ Nhớ Đệm Bài Giảng', style: t.title.copyWith(color: c.text)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Thao tác này sẽ xóa sạch các tệp âm thanh (TTS) và các cảnh hoạt cảnh đã xuất trong thư mục đệm của bài giảng.',
                style: t.body.copyWith(color: c.text),
              ),
              const SizedBox(height: AppSpace.sm),
              Text(
                '• Kịch bản phân đoạn và câu dịch sẽ được giữ nguyên.\n• Cho phép bạn xuất lại video hoặc đổi giọng đọc mới tinh.',
                style: t.label.copyWith(color: c.textMuted),
              ),
            ],
          ),
          actions: [
            AppButton.ghost(
              label: 'Hủy',
              onPressed: () => Navigator.pop(ctx, false),
            ),
            AppButton.danger(
              icon: Icons.delete_forever,
              label: 'Xóa Bộ Đệm (Cache)',
              onPressed: () => Navigator.pop(ctx, true),
            ),
          ],
        );
      },
    );

    if (confirmed == true && context.mounted) {
      final success = await controller!.clearProjectCache(clearAudio: true, clearScenes: true);
      if (context.mounted) {
        final c = context.colors;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(success ? '🧹 Đã xóa bộ nhớ đệm âm thanh & cảnh bài giảng!' : 'Có lỗi khi xóa bộ nhớ đệm.'),
            backgroundColor: success ? c.success : c.danger,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final completedSteps = _resolveCompletedSteps();
    final runningStep = _resolveCurrentRunningStep(completedSteps);

    return Container(
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.account_tree_outlined, size: 15, color: c.accentText),
              const SizedBox(width: AppSpace.sm),
              Text(
                'Tiến Trình 6 Bước Minh Họa Bài Giảng',
                style: t.bodyStrong.copyWith(color: c.text),
              ),
              const Spacer(),
              if (controller != null && !state.isAnalyzing && !state.isRendering) ...[
                Tooltip(
                  message: 'Xóa bộ nhớ đệm âm thanh TTS và cảnh hoạt họa',
                  child: InkWell(
                    onTap: () => _showClearCacheDialog(context),
                    borderRadius: BorderRadius.circular(AppRadius.chip),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
                      decoration: BoxDecoration(
                        color: c.danger.tint(),
                        borderRadius: BorderRadius.circular(AppRadius.chip),
                        border: Border.all(color: c.danger.tint(0.28), width: 1),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.delete_sweep_outlined, size: 11, color: c.danger),
                          const SizedBox(width: AppSpace.xxs),
                          Text(
                            'Xóa Cache',
                            style: t.caption.copyWith(fontWeight: FontWeight.w600, color: c.danger),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpace.sm),
              ],
              Text(
                '${completedSteps.length}/${lectureIllustratorSteps.length} hoàn tất',
                style: t.label.copyWith(color: c.textMuted),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          ...lectureIllustratorSteps.map((step) {
            final stepId = step['id']!;
            final isCompleted = completedSteps.contains(stepId);
            final isRunning = runningStep == stepId;

            return Container(
              margin: const EdgeInsets.only(bottom: AppSpace.xs),
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
              decoration: BoxDecoration(
                color: c.surfaceRaised,
                borderRadius: BorderRadius.circular(AppRadius.control),
                border: Border.all(
                  color: isCompleted
                      ? c.success.withOpacity(0.4)
                      : (isRunning ? c.accent.withOpacity(0.5) : c.border),
                  width: 1,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    isCompleted
                        ? Icons.check_circle_rounded
                        : (isRunning ? Icons.hourglass_top_rounded : Icons.radio_button_unchecked_rounded),
                    size: 14,
                    color: isCompleted
                        ? c.success
                        : (isRunning ? c.accentText : c.textMuted),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          step['label']!,
                          style: t.label.copyWith(
                            fontWeight: isRunning ? FontWeight.w600 : FontWeight.w500,
                            color: isCompleted
                                ? c.success
                                : (isRunning ? c.accentText : c.text),
                          ),
                        ),
                        const SizedBox(height: AppSpace.xxs),
                        Text(
                          step['desc']!,
                          style: t.caption.copyWith(
                            color: isRunning ? c.text : c.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (isRunning) ...[
                    const SizedBox(width: AppSpace.xs),
                    const SizedBox(
                      width: 10,
                      height: 10,
                      child: CircularProgressIndicator(strokeWidth: 1.5),
                    ),
                  ],
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}
