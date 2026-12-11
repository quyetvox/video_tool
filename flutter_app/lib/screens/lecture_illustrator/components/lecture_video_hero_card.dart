import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../../../theme/app_theme.dart';
import '../../../../widgets/video_gizmo_toolbar.dart';
import '../../../../widgets/video_player_widget.dart';
import '../controllers/lecture_illustrator_controller.dart';
import '../models/lecture_illustrator_model.dart';

class LectureVideoHeroCard extends ConsumerWidget {
  final LectureIllustratorState state;
  final LectureIllustratorController controller;
  final GlobalKey<VideoPlayerWidgetState>? playerKey;
  final Function(double currentSeconds)? onPositionChanged;
  final VoidCallback? onToggleFullscreen;

  const LectureVideoHeroCard({
    super.key,
    required this.state,
    required this.controller,
    this.playerKey,
    this.onPositionChanged,
    this.onToggleFullscreen,
  });

  String _formatDuration(double seconds) {
    final mins = (seconds ~/ 60).toString().padLeft(2, '0');
    final secs = (seconds % 60).toStringAsFixed(1).padLeft(4, '0');
    return '$mins:$secs';
  }

  Widget _buildTextViewer(BuildContext context, String filePath) {
    final c = context.colors;
    final t = context.text;
    String content = '';
    try {
      content = File(filePath).readAsStringSync();
    } catch (_) {
      content = 'Không thể đọc nội dung tệp văn bản.';
    }

    final lines = content.split('\n');
    final wordCount = content.trim().isEmpty ? 0 : RegExp(r'\S+').allMatches(content).length;

    return Container(
      color: c.inset,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: AppSpace.sm),
            decoration: BoxDecoration(
              color: c.surfaceRaised.withOpacity(0.5),
              border: Border(bottom: BorderSide(color: c.border, width: 1)),
            ),
            child: Row(
              children: [
                Icon(Icons.description_outlined, size: 14, color: c.accentText),
                const SizedBox(width: AppSpace.xs),
                Text(
                  'Xem trước kịch bản (${lines.length} dòng • $wordCount từ)',
                  style: t.label.copyWith(color: c.textSecondary),
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpace.lg),
              child: SelectableText(
                content,
                style: t.mono(size: 12, color: c.text, height: 1.6),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = context.text;
    final renderedVideo = controller.outputVideoPath;
    final hasRendered = renderedVideo != null && File(renderedVideo).existsSync();

    final hasFile = state.videoPath != null &&
        state.videoPath!.isNotEmpty &&
        File(state.videoPath!).existsSync();

    final ext = (state.videoPath != null) ? p.extension(state.videoPath!).toLowerCase() : '';
    final isText = {'.txt', '.md', '.markdown'}.contains(ext);
    final isAudio = {'.wav', '.mp3', '.m4a', '.aac', '.flac'}.contains(ext);

    IconData headerIcon = Icons.video_library_outlined;
    Color headerIconColor = c.accentText;
    if (hasRendered) {
      headerIcon = Icons.check_circle_outline;
      headerIconColor = c.success;
    } else if (isText) {
      headerIcon = Icons.description_outlined;
      headerIconColor = c.accentText;
    } else if (isAudio) {
      headerIcon = Icons.audiotrack_outlined;
      headerIconColor = c.warning;
    }

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: c.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Info Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: AppSpace.sm),
            decoration: BoxDecoration(
              color: c.surfaceRaised.withOpacity(0.4),
              border: Border(bottom: BorderSide(color: c.border)),
            ),
            child: Row(
              children: [
                Icon(headerIcon, size: 16, color: headerIconColor),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: Text(
                    hasRendered
                        ? '${p.basename(renderedVideo)} (Đã xuất bản)'
                        : ((state.videoName != null && state.videoName!.isNotEmpty)
                            ? state.videoName!
                            : 'Xem trước bài giảng'),
                    style: t.bodyStrong.copyWith(
                      color: hasRendered ? c.success : c.text,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (state.videoDuration > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
                    decoration: BoxDecoration(
                      color: c.surface,
                      borderRadius: BorderRadius.circular(AppRadius.chip),
                      border: Border.all(color: c.border),
                    ),
                    child: Text(
                      _formatDuration(state.videoDuration),
                      style: t.mono(size: 10, weight: FontWeight.w600, color: c.textSecondary),
                    ),
                  ),
              ],
            ),
          ),

          // 2. Video / Text / Audio View Area
          Expanded(
            child: Container(
              color: hasFile && isText ? c.inset : c.canvasBg,
              child: hasRendered
                  ? VideoPlayerWidget(
                      key: playerKey,
                      videoPath: renderedVideo,
                      onPositionChanged: onPositionChanged,
                      onToggleFullscreen: onToggleFullscreen,
                    )
                  : hasFile
                      ? (isText
                          ? _buildTextViewer(context, state.videoPath!)
                          : VideoPlayerWidget(
                              key: playerKey,
                              videoPath: state.videoPath!,
                              onPositionChanged: onPositionChanged,
                              onToggleFullscreen: onToggleFullscreen,
                            ))
                      : Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.dashboard_customize_outlined, size: 48, color: c.textMuted),
                              const SizedBox(height: AppSpace.sm),
                              Text(
                                'Chưa chọn tài sản bài giảng',
                                style: t.subtitle.copyWith(color: c.textSecondary),
                              ),
                              const SizedBox(height: AppSpace.xs),
                              Text(
                                'Hỗ trợ Video (.mp4), Âm thanh (.mp3, .wav) hoặc Văn bản (.md, .txt)',
                                style: t.label.copyWith(color: c.textMuted),
                              ),
                            ],
                          ),
                        ),
            ),
          ),

          // 3. Gizmo Toolbar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
            decoration: BoxDecoration(
              color: c.inset,
              border: Border(top: BorderSide(color: c.border)),
            ),
            child: Row(
              children: [
                const Expanded(child: VideoGizmoToolbar()),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
                  decoration: BoxDecoration(
                    color: c.surfaceRaised,
                    borderRadius: BorderRadius.circular(AppRadius.chip),
                    border: Border.all(color: c.border.withOpacity(0.5)),
                  ),
                  child: Text(
                    'Preset: ${state.config.visualLayoutPreset.toUpperCase()}',
                    style: t.caption.copyWith(fontWeight: FontWeight.w600, color: c.accentText),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
