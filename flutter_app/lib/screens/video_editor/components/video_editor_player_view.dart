import 'package:flutter/material.dart';
import '../../../theme/app_theme.dart';
import '../../../models/video_file.dart';
import '../../../widgets/video_player_widget.dart';

class VideoEditorPlayerView extends StatelessWidget {
  final VideoFile? selectedVideo;
  final bool isPlayerFullscreen;
  final GlobalKey<VideoPlayerWidgetState> playerKey;
  final VoidCallback onToggleFullscreen;
  final ValueChanged<double> onPositionChanged;
  final ValueChanged<double> onDurationChanged;

  const VideoEditorPlayerView({
    super.key,
    required this.selectedVideo,
    required this.isPlayerFullscreen,
    required this.playerKey,
    required this.onToggleFullscreen,
    required this.onPositionChanged,
    required this.onDurationChanged,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;

    if (selectedVideo == null) {
      return Container(
        color: c.inset,
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.video_library_outlined, size: 48, color: c.textMuted),
              const SizedBox(height: AppSpace.sm),
              Text('Chưa chọn video nào', style: t.subtitle.copyWith(color: c.textSecondary)),
            ],
          ),
        ),
      );
    }

    if (isPlayerFullscreen) {
      return Container(
        color: c.inset,
        child: Center(
          child: Text(
            'Đang phát toàn màn hình...',
            style: t.body.copyWith(color: c.textMuted),
          ),
        ),
      );
    }

    return Container(
      color: c.surfaceDark,
      child: VideoPlayerWidget(
        key: playerKey,
        videoPath: selectedVideo!.fullPath,
        isFullscreen: false,
        onToggleFullscreen: onToggleFullscreen,
        onPositionChanged: onPositionChanged,
        onDurationChanged: onDurationChanged,
      ),
    );
  }
}
