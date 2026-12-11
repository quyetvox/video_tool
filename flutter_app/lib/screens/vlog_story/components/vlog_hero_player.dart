import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../theme/app_palette.dart';
import '../../../../theme/tokens.dart';
import '../../../../widgets/video_gizmo_toolbar.dart';
import '../../../../widgets/video_player_widget.dart';
import '../controllers/vlog_story_controller.dart';

class VlogHeroPlayer extends ConsumerStatefulWidget {
  final VlogStoryState state;
  final VlogStoryController controller;

  const VlogHeroPlayer({
    super.key,
    required this.state,
    required this.controller,
  });

  @override
  ConsumerState<VlogHeroPlayer> createState() => _VlogHeroPlayerState();
}

class _VlogHeroPlayerState extends ConsumerState<VlogHeroPlayer> {
  bool _showOutputVideo = false;

  String _formatDuration(double seconds) {
    final mins = (seconds ~/ 60).toString().padLeft(2, '0');
    final secs = (seconds % 60).toStringAsFixed(1).padLeft(4, '0');
    return '$mins:$secs';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final state = widget.state;
    final hasVideo = state.videoPath.isNotEmpty && File(state.videoPath).existsSync();
    final hasOutput = state.outputVideoPath != null && File(state.outputVideoPath!).existsSync();

    final activePath = (_showOutputVideo && hasOutput) ? state.outputVideoPath! : state.videoPath;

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
          // 1. Header Bar: Video Info & Switcher
          Container(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: AppSpace.sm),
            decoration: BoxDecoration(
              color: c.surfaceRaised,
              border: Border(bottom: BorderSide(color: c.border)),
            ),
            child: Row(
              children: [
                Icon(
                  _showOutputVideo ? Icons.auto_awesome_outlined : Icons.videocam_outlined,
                  size: 16,
                  color: c.accentText,
                ),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: Text(
                    state.videoName.isNotEmpty ? state.videoName : 'Chưa chọn video',
                    style: t.subtitle.copyWith(color: c.text),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (state.duration > 0) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xxs),
                    decoration: BoxDecoration(
                      color: c.surface,
                      borderRadius: BorderRadius.circular(AppRadius.control),
                      border: Border.all(color: c.border),
                    ),
                    child: Text(
                      '⏱️ ${_formatDuration(state.duration)}',
                      style: t.mono(size: 11, color: c.textMuted),
                    ),
                  ),
                  const SizedBox(width: AppSpace.sm),
                ],
                if (hasOutput) ...[
                  ChoiceChip(
                    label: Text('Gốc', style: t.label),
                    selected: !_showOutputVideo,
                    onSelected: (val) => setState(() => _showOutputVideo = !val),
                  ),
                  const SizedBox(width: AppSpace.xs),
                  ChoiceChip(
                    label: Text('Thành Phẩm ✨', style: t.label),
                    selected: _showOutputVideo,
                    selectedColor: c.accent.tint(0.2),
                    onSelected: (val) => setState(() => _showOutputVideo = val),
                  ),
                ],
              ],
            ),
          ),

          // 1.5. Gizmo Layer Toolbar
          VideoGizmoToolbar(
            enabled: hasVideo,
          ),

          // 2. Video Player Body
          Expanded(
            child: hasVideo
                ? VideoPlayerWidget(
                    videoPath: activePath,
                    key: ValueKey(activePath),
                  )
                : Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.video_collection_outlined, size: 20, color: c.textMuted),
                        const SizedBox(height: AppSpace.md),
                        Text(
                          'Chọn một video vlog từ Sidebar để bắt đầu kể chuyện',
                          style: t.subtitle.copyWith(fontWeight: FontWeight.w400, color: c.textMuted),
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
