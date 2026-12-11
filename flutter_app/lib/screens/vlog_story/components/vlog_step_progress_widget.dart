import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import '../../../../theme/app_palette.dart';
import '../../../../theme/tokens.dart';
import '../controllers/vlog_story_controller.dart';

const List<Map<String, String>> vlogStorySteps = [
  {
    'id': 'vs01_vision',
    'label': '1. Phân Tích Thị Giác',
    'desc': 'Trích xuất keyframes & gửi Gemini Files/Vision AI',
  },
  {
    'id': 'vs02_script',
    'label': '2. Soạn Kịch Bản Vlog',
    'desc': 'Sinh lời thoại phân cảnh (vlog_script.json)',
  },
  {
    'id': 'vs03_tts',
    'label': '3. Lồng Tiếng TTS',
    'desc': 'Tổng hợp giọng đọc diễn cảm (tts_segments)',
  },
  {
    'id': 'vs04_audio_mix',
    'label': '4. Hòa Âm & Ducking',
    'desc': 'Trộn nhạc nền BGM & Smart Ducking (mixed_audio.wav)',
  },
  {
    'id': 'vs05_subtitle',
    'label': '5. Phụ Đề & Inpaint',
    'desc': 'Tạo phụ đề ASS nhịp điệu & khử sub cũ',
  },
  {
    'id': 'vs06_encode',
    'label': '6. Xuất Video Thành Phẩm',
    'desc': 'Render hoàn chỉnh xuất bản (*_vlog_story.mp4)',
  },
];

class VlogStepProgressWidget extends StatelessWidget {
  final VlogStoryState state;
  final String workspacePath;
  final String? outputVideoPath;

  const VlogStepProgressWidget({
    super.key,
    required this.state,
    required this.workspacePath,
    this.outputVideoPath,
  });

  Set<String> _resolveCompletedSteps() {
    final completed = <String>{};
    final wsDir = Directory(workspacePath);
    if (!wsDir.existsSync()) return completed;

    try {
      final wsItems = wsDir.listSync();
      final names = wsItems.map((f) => p.basename(f.path)).toSet();

      // Step 1 & 2: script
      if (names.contains('vlog_script.json')) {
        completed.add('vs01_vision');
        completed.add('vs02_script');
      }

      // Step 3: TTS
      if (names.contains('tts_segments')) {
        final ttsDir = Directory(p.join(workspacePath, 'tts_segments'));
        if (ttsDir.existsSync() && ttsDir.listSync().isNotEmpty) {
          completed.add('vs03_tts');
        }
      }

      // Step 4: Mixed Audio
      if (names.contains('mixed_audio.wav')) {
        completed.add('vs04_audio_mix');
      }

      // Step 5: Subtitles / rendered video
      if (names.contains('subtitles_vlog.ass') || names.contains('rendered_video.mp4')) {
        completed.add('vs05_subtitle');
      }

      // Step 6: Final Output
      if (outputVideoPath != null && File(outputVideoPath!).existsSync()) {
        completed.add('vs06_encode');
      }
    } catch (_) {}

    return completed;
  }

  String? _resolveCurrentRunningStep(Set<String> completed) {
    if (state.isGeneratingScript) {
      if (!completed.contains('vs01_vision')) return 'vs01_vision';
      return 'vs02_script';
    }
    if (state.isRenderingVideo) {
      if (!completed.contains('vs03_tts')) return 'vs03_tts';
      if (!completed.contains('vs04_audio_mix')) return 'vs04_audio_mix';
      if (!completed.contains('vs05_subtitle')) return 'vs05_subtitle';
      return 'vs06_encode';
    }
    return null;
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
              Icon(Icons.account_tree_outlined, size: 16, color: c.accentText),
              const SizedBox(width: AppSpace.sm),
              Text(
                'Tiến Trình 6 Bước Kể Chuyện Vlog',
                style: t.bodyStrong.copyWith(color: c.text),
              ),
              const Spacer(),
              Text(
                '${completedSteps.length}/${vlogStorySteps.length} hoàn tất',
                style: t.label.copyWith(color: c.textMuted),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          ...vlogStorySteps.map((step) {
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
                      ? c.success.tint(0.28)
                      : (isRunning ? c.accent.tint(0.4) : c.border),
                  width: 1,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    isCompleted
                        ? Icons.check_circle_outline
                        : (isRunning ? Icons.hourglass_top_outlined : Icons.radio_button_unchecked),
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
                            fontWeight: isRunning || isCompleted ? FontWeight.w600 : FontWeight.w400,
                            color: isCompleted
                                ? c.text
                                : (isRunning ? c.accentText : c.textSecondary),
                          ),
                        ),
                        Text(
                          step['desc']!,
                          style: t.caption.copyWith(color: c.textMuted),
                        ),
                      ],
                    ),
                  ),
                  if (isRunning) ...[
                    SizedBox(
                      width: 12,
                      height: 12,
                      child: CircularProgressIndicator(strokeWidth: 1.5, color: c.accent),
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
