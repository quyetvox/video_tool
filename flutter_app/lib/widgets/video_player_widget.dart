import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import '../core/providers.dart';
import '../theme/app_palette.dart';
import '../theme/tokens.dart';
import '../utils/time_format_utils.dart';
import 'interactive_visual_frame_overlay.dart';

class VideoPlayerWidget extends ConsumerStatefulWidget {
  final String videoPath;
  final bool autoPlay;
  final bool isFullscreen;
  final double volume;
  final bool isMuted;
  final VoidCallback? onToggleFullscreen;
  final Function(double currentSeconds)? onPositionChanged;
  final Function(double durationSeconds)? onDurationChanged;
  final Function(bool isPlaying)? onPlayingChanged;
  final VoidCallback? onCompleted;
  final double playbackRate;
  final Widget? overlayWidget;
  final double? forcedAspectRatio;
  final String? audioUrl;
  final Map<String, String>? httpHeaders;
  final bool showDefaultGizmoOverlay;

  const VideoPlayerWidget({
    super.key,
    required this.videoPath,
    this.autoPlay = false,
    this.isFullscreen = false,
    this.volume = 100.0,
    this.isMuted = false,
    this.playbackRate = 1.0,
    this.onToggleFullscreen,
    this.onPositionChanged,
    this.onDurationChanged,
    this.onPlayingChanged,
    this.onCompleted,
    this.overlayWidget,
    this.forcedAspectRatio,
    this.audioUrl,
    this.httpHeaders,
    this.showDefaultGizmoOverlay = true,
  });

  @override
  ConsumerState<VideoPlayerWidget> createState() => VideoPlayerWidgetState();
}

class VideoPlayerWidgetState extends ConsumerState<VideoPlayerWidget> {
  late final Player _player;
  late final VideoController _controller;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  bool _isPlaying = false;
  double _volume = 100.0;
  double _lastNonZeroVolume = 100.0;
  double _videoAspectRatio = 9 / 16;
  double get _effectiveAspectRatio => widget.forcedAspectRatio ?? _videoAspectRatio;

  @override
  void initState() {
    super.initState();
    _player = Player();
    _controller = VideoController(_player);

    _player.stream.videoParams.listen((params) {
      if (!mounted) return;
      if (params.w != null && params.h != null && params.h! > 0) {
        setState(() {
          _videoAspectRatio = params.w! / params.h!;
        });
      }
    });

    _player.stream.position.listen((pos) {
      if (!mounted) return;
      setState(() => _position = pos);
      widget.onPositionChanged?.call(pos.inMilliseconds / 1000.0);
    });

    _player.stream.duration.listen((dur) {
      if (!mounted) return;
      setState(() => _duration = dur);
      widget.onDurationChanged?.call(dur.inMilliseconds / 1000.0);
    });

    _player.stream.playing.listen((playing) {
      if (!mounted) return;
      setState(() => _isPlaying = playing);
      widget.onPlayingChanged?.call(playing);
    });

    _player.stream.completed.listen((completed) {
      if (!mounted) return;
      if (completed) {
        widget.onCompleted?.call();
      }
    });

    _player.setVolume(widget.isMuted ? 0 : widget.volume.clamp(0.0, 100.0));
    _player.setRate(widget.playbackRate.clamp(0.25, 4.0));
    _loadVideo(widget.videoPath);
  }

  @override
  void didUpdateWidget(covariant VideoPlayerWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoPath != widget.videoPath ||
        oldWidget.audioUrl != widget.audioUrl ||
        oldWidget.httpHeaders != widget.httpHeaders) {
      _loadVideo(widget.videoPath);
    }
    if (oldWidget.volume != widget.volume || oldWidget.isMuted != widget.isMuted) {
      _player.setVolume(widget.isMuted ? 0 : widget.volume.clamp(0.0, 100.0));
    }
    if (oldWidget.playbackRate != widget.playbackRate) {
      _player.setRate(widget.playbackRate.clamp(0.25, 4.0));
    }
  }

  void loadVideo(
    String path, {
    bool? autoPlay,
    double seekSeconds = 0.0,
    String? audioUrl,
    Map<String, String>? httpHeaders,
  }) {
    if (path.isEmpty) return;
    final headers = httpHeaders ?? widget.httpHeaders;
    final audio = audioUrl ?? widget.audioUrl;
    if (File(path).existsSync() || path.startsWith('http')) {
      _player
          .open(
        Media(path, httpHeaders: headers),
        play: autoPlay ?? widget.autoPlay,
      )
          .then((_) {
        if (audio != null && audio.isNotEmpty) {
          // Pre-populate header cache for audio URL so mpv audio-add receives headers
          Media(audio, httpHeaders: headers);
          _player.setAudioTrack(AudioTrack.uri(audio));
        }
        if (seekSeconds > 0) {
          seekTo(seekSeconds);
        }
      });
    }
  }

  void _loadVideo(String path) => loadVideo(path);

  Future<void> seekTo(double seconds) async {
    final dur = Duration(milliseconds: (seconds * 1000).round());
    await _player.seek(dur);
  }

  Future<void> play() async => await _player.play();
  Future<void> pause() async => await _player.pause();
  Future<void> togglePlay() async => await _player.playOrPause();

  void setVolume(double vol) {
    setState(() => _volume = vol);
    _player.setVolume(vol.clamp(0.0, 100.0));
  }

  void setPlaybackRate(double rate) {
    _player.setRate(rate.clamp(0.25, 4.0));
  }

  void _toggleMute() {
    if (_volume > 0) {
      _lastNonZeroVolume = _volume;
      setState(() => _volume = 0);
      _player.setVolume(0);
    } else {
      final restore = _lastNonZeroVolume > 0 ? _lastNonZeroVolume : 80.0;
      setState(() => _volume = restore);
      _player.setVolume(restore);
    }
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final posSec = _position.inMilliseconds / 1000.0;
    final durSec = _duration.inMilliseconds / 1000.0;
    final c = context.colors;
    final t = context.text;
    final isGizmoActive = ref.watch(isGizmoActiveProvider);
    final isFocusMode = ref.watch(appFocusModeProvider);
    final isFullscreenActive = widget.isFullscreen || isFocusMode;

    if (widget.isFullscreen) {
      return Focus(
        autofocus: true,
        onKeyEvent: (node, event) {
          if (event is KeyDownEvent &&
              event.logicalKey == LogicalKeyboardKey.escape) {
            widget.onToggleFullscreen?.call();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Container(
          color: c.canvasBg,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Center(
                child: AspectRatio(
                  aspectRatio: _effectiveAspectRatio,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Video(
                        controller: _controller,
                        controls: NoVideoControls,
                      ),
                      if (widget.overlayWidget != null) widget.overlayWidget!,
                    ],
                  ),
                ),
              ),

              // Top Exit Fullscreen Button
              Positioned(
                top: AppSpace.lg,
                right: AppSpace.lg,
                child: IconButton(
                  style: IconButton.styleFrom(
                    backgroundColor: c.canvasBg.tint(0.65),
                    foregroundColor: Colors.white, // ui-exempt: fullscreen video overlay icon
                  ),
                  icon: const Icon(Icons.fullscreen_exit_rounded, size: 20),
                  tooltip: 'Thoát toàn màn hình (ESC)',
                  onPressed: () => widget.onToggleFullscreen?.call(),
                ),
              ),

              // Bottom Floating Control Bar
              Positioned(
                bottom: AppSpace.xl,
                left: AppSpace.xl,
                right: AppSpace.xl,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg, vertical: AppSpace.md),
                  decoration: BoxDecoration(
                    color: c.surface.tint(0.95),
                    borderRadius: BorderRadius.circular(AppRadius.card),
                    border: Border.all(color: c.border, width: 1),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Progress slider
                      Row(
                        children: [
                          Text(
                            TimeFormatUtils.formatDuration(posSec),
                            style: t.mono(
                              size: 12,
                              weight: FontWeight.w600,
                              color: c.accentText,
                            ),
                          ),
                          const SizedBox(width: AppSpace.sm),
                          Expanded(
                            child: SliderTheme(
                              data: SliderTheme.of(context).copyWith(
                                trackHeight: 3,
                                activeTrackColor: c.accent,
                                inactiveTrackColor: c.surfaceRaised,
                                thumbColor: c.accent,
                              ),
                              child: Slider(
                                value: posSec.clamp(0.0, durSec > 0 ? durSec : 0.0),
                                max: durSec > 0 ? durSec : 1.0,
                                onChanged: (val) {
                                  seekTo(val);
                                },
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpace.sm),
                          Text(
                            TimeFormatUtils.formatDuration(durSec),
                            style: t.mono(
                              size: 12,
                              color: c.textSecondary,
                            ),
                          ),
                        ],
                      ),

                      // Controls row
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          IconButton(
                            tooltip: 'Lùi 5s',
                            icon: const Icon(Icons.replay_5_rounded, size: 16),
                            color: c.text,
                            onPressed: () => seekTo((posSec - 5).clamp(0.0, durSec)),
                          ),
                          const SizedBox(width: AppSpace.md),
                          GestureDetector(
                            onTap: togglePlay,
                            child: Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: c.accent,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                _isPlaying
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded,
                                color: c.onAccent,
                                size: 20,
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpace.md),
                          IconButton(
                            tooltip: 'Tiến 5s',
                            icon: const Icon(Icons.forward_5_rounded, size: 16),
                            color: c.text,
                            onPressed: () => seekTo((posSec + 5).clamp(0.0, durSec)),
                          ),
                          const SizedBox(width: AppSpace.xl),
                          IconButton(
                            tooltip: _volume == 0 ? 'Bật âm thanh' : 'Tắt âm thanh',
                            icon: Icon(
                              _volume == 0
                                  ? Icons.volume_off_rounded
                                  : _volume < 50
                                      ? Icons.volume_down_rounded
                                      : Icons.volume_up_rounded,
                              color: c.textSecondary,
                              size: 16,
                            ),
                            onPressed: _toggleMute,
                          ),
                          SizedBox(
                            width: 80,
                            child: SliderTheme(
                              data: SliderTheme.of(context).copyWith(
                                trackHeight: 2,
                                activeTrackColor: c.accent,
                                inactiveTrackColor: c.surfaceRaised,
                                thumbColor: c.accent,
                                thumbShape:
                                    const RoundSliderThumbShape(enabledThumbRadius: 4),
                              ),
                              child: Slider(
                                value: _volume,
                                min: 0,
                                max: 100,
                                onChanged: (val) {
                                  setState(() => _volume = val);
                                  _player.setVolume(val);
                                },
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpace.lg),
                          IconButton(
                            icon: Icon(Icons.fullscreen_exit_rounded, size: 16, color: c.text),
                            tooltip: 'Thoát toàn màn hình (ESC)',
                            onPressed: () => widget.onToggleFullscreen?.call(),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: c.canvasBg,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: c.border, width: 1),
      ),
      child: Column(
        children: [
          // ── VIDEO SURFACE ──
          Expanded(
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.card)),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Center(
                    child: AspectRatio(
                      aspectRatio: _effectiveAspectRatio,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Video(
                            controller: _controller,
                            controls: NoVideoControls,
                          ),
                          if (widget.overlayWidget != null) widget.overlayWidget!,
                        ],
                      ),
                    ),
                  ),

                  // Interactive Visual Gizmo Overlay (Bound strictly to actual video frame)
                  if (isGizmoActive && widget.showDefaultGizmoOverlay)
                    Positioned.fill(
                      child: Center(
                        child: AspectRatio(
                          aspectRatio: _effectiveAspectRatio,
                          child: InteractiveVisualFrameOverlay(
                            videoAspectRatio: _effectiveAspectRatio,
                            onClose: () =>
                                ref.read(isGizmoActiveProvider.notifier).state = false,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),

          // ── MODERN CONTROL BAR ──
          Container(
            padding: const EdgeInsets.fromLTRB(AppSpace.md, AppSpace.xs, AppSpace.md, AppSpace.sm),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(AppRadius.card)),
              border: Border(top: BorderSide(color: c.border, width: 1)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 1. Slim Timecode Progress Track
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
                      decoration: BoxDecoration(
                        color: c.inset,
                        borderRadius: BorderRadius.circular(AppRadius.chip),
                        border: Border.all(color: c.border, width: 1),
                      ),
                      child: Text(
                        TimeFormatUtils.formatDuration(posSec),
                        style: t.mono(
                          size: 10,
                          color: c.accentText,
                          weight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 3,
                          activeTrackColor: c.accent,
                          inactiveTrackColor: c.surfaceRaised,
                          thumbColor: c.accent,
                          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
                          overlayColor: c.accent.tint(0.2),
                          overlayShape: const RoundSliderOverlayShape(overlayRadius: 10),
                        ),
                        child: Slider(
                          value: posSec.clamp(0.0, durSec > 0 ? durSec : 0.0),
                          max: durSec > 0 ? durSec : 1.0,
                          onChanged: (val) => seekTo(val),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
                      decoration: BoxDecoration(
                        color: c.inset,
                        borderRadius: BorderRadius.circular(AppRadius.chip),
                        border: Border.all(color: c.border, width: 1),
                      ),
                      child: Text(
                        TimeFormatUtils.formatDuration(durSec),
                        style: t.mono(
                          size: 10,
                          color: c.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: AppSpace.xs),

                // 2. Playback Action Buttons Row
                Row(
                  children: [
                    // Rewind 5s
                    _buildRoundIconButton(
                      c: c,
                      icon: Icons.replay_5_rounded,
                      tooltip: 'Lùi 5s',
                      size: AppSize.compact,
                      iconSize: 14,
                      onPressed: () => seekTo((posSec - 5).clamp(0.0, durSec)),
                    ),
                    const SizedBox(width: AppSpace.xs),

                    // Primary Play/Pause Button
                    GestureDetector(
                      onTap: togglePlay,
                      child: Container(
                        width: AppSize.form,
                        height: AppSize.form,
                        decoration: BoxDecoration(
                          color: c.accent,
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: Icon(
                            _isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                            color: c.onAccent,
                            size: 20,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpace.xs),

                    // Forward 5s
                    _buildRoundIconButton(
                      c: c,
                      icon: Icons.forward_5_rounded,
                      tooltip: 'Tiến 5s',
                      size: AppSize.compact,
                      iconSize: 14,
                      onPressed: () => seekTo((posSec + 5).clamp(0.0, durSec)),
                    ),

                    const Spacer(),

                    // 🎯 Gizmo Positioner Toggle Badge Button
                    Tooltip(
                      message: isGizmoActive
                          ? 'Đóng chế độ căn chỉnh vị trí'
                          : 'Bật căn chỉnh vị trí khung hình (Sub, Inpaint, Watermark)',
                      child: InkWell(
                        onTap: () => ref.read(isGizmoActiveProvider.notifier).state =
                            !isGizmoActive,
                        borderRadius: BorderRadius.circular(AppRadius.control),
                        child: AnimatedContainer(
                          duration: AppMotion.fast,
                          padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
                          decoration: BoxDecoration(
                            color: isGizmoActive
                                ? c.accent.tint(0.18)
                                : c.surfaceRaised,
                            borderRadius: BorderRadius.circular(AppRadius.control),
                            border: Border.all(
                              color: isGizmoActive ? c.accent : c.border,
                              width: 1,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.crop_free_rounded,
                                size: 14,
                                color: isGizmoActive ? c.accentText : c.textSecondary,
                              ),
                              const SizedBox(width: AppSpace.xs),
                              Text(
                                isGizmoActive ? 'Đang Chỉnh Vị Trí' : 'Căn Chỉnh',
                                style: t.label.copyWith(
                                  color: isGizmoActive ? c.accentText : c.text,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(width: AppSpace.sm),

                    // Volume Control
                    Tooltip(
                      message: _volume == 0 ? 'Bật âm thanh' : 'Tắt âm thanh',
                      child: InkWell(
                        onTap: _toggleMute,
                        borderRadius: BorderRadius.circular(AppRadius.chip),
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpace.xs),
                          child: Icon(
                            _volume == 0
                                ? Icons.volume_off_rounded
                                : _volume < 50
                                    ? Icons.volume_down_rounded
                                    : Icons.volume_up_rounded,
                            size: 16,
                            color: _volume == 0 ? c.danger : c.textSecondary,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 65,
                      child: SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 2,
                          activeTrackColor: c.accent,
                          inactiveTrackColor: c.surfaceRaised,
                          thumbColor: c.accent,
                          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 3.5),
                          overlayShape: const RoundSliderOverlayShape(overlayRadius: 6),
                        ),
                        child: Slider(
                          value: _volume,
                          min: 0,
                          max: 100,
                          onChanged: (val) {
                            setState(() => _volume = val);
                            _player.setVolume(val);
                          },
                        ),
                      ),
                    ),

                    const SizedBox(width: AppSpace.xs),

                    // ⛶ Fullscreen Button
                    _buildRoundIconButton(
                      c: c,
                      icon: isFullscreenActive ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded,
                      tooltip: isFullscreenActive
                          ? 'Thu nhỏ / Thoát toàn màn hình (ESC)'
                          : 'Xem toàn màn hình (Fullscreen)',
                      size: AppSize.compact,
                      iconSize: 16,
                      onPressed: () {
                        if (widget.onToggleFullscreen != null) {
                          widget.onToggleFullscreen!.call();
                        } else {
                          ref.read(appFocusModeProvider.notifier).state = !isFocusMode;
                        }
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRoundIconButton({
    required AppThemeColors c,
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
    double size = AppSize.compact,
    double iconSize = 14,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onPressed,
          customBorder: const CircleBorder(),
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: c.surfaceRaised,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Icon(icon, size: iconSize, color: c.text),
            ),
          ),
        ),
      ),
    );
  }
}
