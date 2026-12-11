import 'dart:io';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import '../core/providers.dart';
import '../core/studio_state_notifier.dart';
import '../core/thumbnail_service.dart';
import '../models/studio_state.dart';
import '../theme/app_palette.dart';
import '../theme/tokens.dart';
import '../utils/time_format_utils.dart';
import 'app_kit.dart';

class MultitrackTimelineWidget extends ConsumerStatefulWidget {
  final double duration;
  final double currentTime;
  final Function(double) onSeek;

  const MultitrackTimelineWidget({
    super.key,
    required this.duration,
    required this.currentTime,
    required this.onSeek,
  });

  @override
  ConsumerState<MultitrackTimelineWidget> createState() => _MultitrackTimelineWidgetState();
}

class _MultitrackTimelineWidgetState extends ConsumerState<MultitrackTimelineWidget> {
  double _zoomLevel = 1.0;
  final ScrollController _scrollController = ScrollController();
  final FocusNode _focusNode = FocusNode();
  double? _junkDragStartX;
  double _junkInitialStart = 0;
  double _junkInitialEnd = 0;

  @override
  void dispose() {
    _scrollController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _handleZoomChange(double newZoom) {
    setState(() {
      _zoomLevel = newZoom.clamp(0.2, 10.0);
    });
  }

  @override
  Widget build(BuildContext context) {
    final selectedVideo = ref.watch(selectedVideoProvider);
    final studioState = ref.watch(studioStateProvider);
    final studioNotifier = ref.read(studioStateProvider.notifier);
    final toolMode = ref.watch(studioToolModeProvider);
    final isCompositeMode = toolMode == StudioToolMode.composite;
    final effectiveDuration = widget.duration > 0 ? widget.duration : 100.0;
    final isMergeMode = toolMode == StudioToolMode.merge;
    final c = context.colors;
    final t = context.text;

    return Container(
      decoration: BoxDecoration(
        color: c.inset,
        border: Border(top: BorderSide(color: c.border, width: 1)),
      ),
      child: Column(
        children: [
          // ── Toolbar: Modes, Presets, Zoom Controls ───────────────────────
          Container(
            height: AppSize.bar,
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
            decoration: BoxDecoration(
              color: c.surface,
              border: Border(bottom: BorderSide(color: c.border)),
            ),
            child: Row(
              children: [
                // Mode Switchers using Global AppSegmentButton
                AppSegmentButton(
                  icon: Icons.content_cut_outlined,
                  label: 'Cắt bỏ rác',
                  shortcutKey: '(C)',
                  isSelected: toolMode == StudioToolMode.cut,
                  activeColor: c.trackCut,
                  onTap: () => ref.read(studioToolModeProvider.notifier).state = StudioToolMode.cut,
                ),
                const SizedBox(width: AppSpace.xs),
                AppSegmentButton(
                  icon: Icons.splitscreen_outlined,
                  label: 'Chia clip',
                  shortcutKey: '(S)',
                  isSelected: toolMode == StudioToolMode.split,
                  activeColor: c.accent,
                  onTap: () => ref.read(studioToolModeProvider.notifier).state = StudioToolMode.split,
                ),
                const SizedBox(width: AppSpace.xs),
                AppSegmentButton(
                  icon: Icons.layers_outlined,
                  label: 'Ghép video',
                  shortcutKey: '(M)',
                  isSelected: toolMode == StudioToolMode.merge,
                  activeColor: c.success,
                  onTap: () => ref.read(studioToolModeProvider.notifier).state = StudioToolMode.merge,
                ),
                const SizedBox(width: AppSpace.xs),
                AppSegmentButton(
                  icon: Icons.movie_edit,
                  label: 'Biên tập đa lớp',
                  isSelected: toolMode == StudioToolMode.composite,
                  activeColor: c.ai,
                  onTap: () => ref.read(studioToolModeProvider.notifier).state = StudioToolMode.composite,
                ),
                const SizedBox(width: AppSpace.sm),

                if (isCompositeMode) ...[
                  VerticalDivider(width: 1, indent: 8, endIndent: 8, color: c.border),
                  const SizedBox(width: AppSpace.sm),
                  AppActionButton(
                    icon: Icons.add_photo_alternate_outlined,
                    label: '+ Track Lớp Phủ',
                    color: c.info,
                    fontSize: 11,
                    onPressed: () => studioNotifier.addOverlayTrack(),
                  ),
                  const SizedBox(width: AppSpace.xs),
                  AppActionButton(
                    icon: Icons.blur_on_outlined,
                    label: '+ Che Mờ',
                    color: c.trackCut,
                    fontSize: 11,
                    onPressed: () {
                      final start = widget.currentTime.clamp(0.0, effectiveDuration - 2.0);
                      final end = (start + 5.0).clamp(start + 0.5, effectiveDuration);
                      studioNotifier.addInpaintClip(
                        start: start,
                        end: end,
                      );
                    },
                  ),
                  const SizedBox(width: AppSpace.xs),
                  AppActionButton(
                    icon: Icons.library_music_outlined,
                    label: '+ Track Âm Thanh',
                    color: c.trackAudio,
                    fontSize: 11,
                    onPressed: () => studioNotifier.addAudioTrack(),
                  ),
                ],

                const Spacer(),

                // Global AppIconButton for Undo / Redo
                AppIconButton(
                  icon: Icons.undo_outlined,
                  tooltip: 'Hoàn tác (Ctrl+Z)',
                  color: studioNotifier.canUndo ? c.text : c.textMuted,
                  onPressed: studioNotifier.canUndo ? () => studioNotifier.undo() : null,
                ),
                const SizedBox(width: AppSpace.xxs),
                AppIconButton(
                  icon: Icons.redo_outlined,
                  tooltip: 'Làm lại (Ctrl+Shift+Z)',
                  color: studioNotifier.canRedo ? c.text : c.textMuted,
                  onPressed: studioNotifier.canRedo ? () => studioNotifier.redo() : null,
                ),

                const SizedBox(width: AppSpace.sm),
                VerticalDivider(width: 1, indent: 8, endIndent: 8, color: c.border),
                const SizedBox(width: AppSpace.sm),

                // Zoom controls
                IconButton(
                  icon: Icon(Icons.remove_outlined, size: 14, color: c.textSecondary),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: AppSize.compact, minHeight: AppSize.compact),
                  tooltip: 'Thu nhỏ timeline (-)',
                  onPressed: () => _handleZoomChange(_zoomLevel - 0.5),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
                  decoration: BoxDecoration(
                    color: c.surfaceRaised,
                    borderRadius: BorderRadius.circular(AppRadius.chip),
                  ),
                  child: Text(
                    '${(_zoomLevel * 100).toInt()}%',
                    style: t.mono(size: 10, color: c.accentText, weight: FontWeight.w600),
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.add_outlined, size: 14, color: c.textSecondary),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: AppSize.compact, minHeight: AppSize.compact),
                  tooltip: 'Phóng to timeline (+)',
                  onPressed: () => _handleZoomChange(_zoomLevel + 0.5),
                ),
                const SizedBox(width: AppSpace.xs),
                InkWell(
                  onTap: () => _handleZoomChange(1.0),
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xxs),
                    decoration: BoxDecoration(
                      color: _zoomLevel == 1.0 ? c.accent.tint() : c.surfaceRaised,
                      borderRadius: BorderRadius.circular(AppRadius.chip),
                      border: Border.all(color: _zoomLevel == 1.0 ? c.accent.tint(0.28) : c.border),
                    ),
                    child: Text(
                      'Fit',
                      style: t.caption.copyWith(
                        fontWeight: FontWeight.w600,
                        color: _zoomLevel == 1.0 ? c.accentText : c.textSecondary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // 2. Multitrack Canvas Area
          Expanded(
            child: Row(
              children: [
                // Track Headers Column (Left 140px)
                Container(
                  width: 140,
                  decoration: BoxDecoration(
                    color: c.surface,
                    border: Border(right: BorderSide(color: c.border)),
                  ),
                  child: ListView(
                    children: [
                      // Ruler placeholder header
                      Container(
                        height: 22,
                        decoration: BoxDecoration(
                          color: c.inset,
                          border: Border(bottom: BorderSide(color: c.border)),
                        ),
                        alignment: Alignment.centerLeft,
                        padding: const EdgeInsets.only(left: AppSpace.sm),
                        child: Text('Tracks', style: t.caption.copyWith(color: c.textMuted, fontWeight: FontWeight.w600)),
                      ),

                      // Track 1: Video gốc
                      _buildTrackHeader(
                        height: 48,
                        title: isMergeMode ? 'Chuỗi video' : 'Video gốc',
                        icon: Icons.movie_outlined,
                        color: c.trackVideo,
                        hasMute: true,
                        isMuted: studioState.mixState.origMuted,
                        onToggleMute: () => studioNotifier.toggleMuteVideo(),
                      ),

                      if (isCompositeMode) ...[
                        // Dynamic Overlay Tracks
                        ...studioState.overlayTracks.map((track) {
                          final isTrackSelected = studioState.selectedTrackId == track.id;
                          return _buildTrackHeader(
                            height: 36,
                            title: track.name,
                            icon: Icons.image_outlined,
                            color: c.info,
                            tag: '+ Ảnh',
                            secondaryTag: '+ Mờ',
                            secondaryTagColor: c.trackCut,
                            isSelected: isTrackSelected,
                            onHeaderTap: () => studioNotifier.selectTrack(track.id),
                            onTagTap: () => _pickAndAddOverlayImage(context, track.id, effectiveDuration),
                            onSecondaryTagTap: () {
                              final start = widget.currentTime.clamp(0.0, effectiveDuration - 2.0);
                              final end = (start + 5.0).clamp(start + 0.5, effectiveDuration);
                              studioNotifier.addInpaintClip(
                                trackId: track.id,
                                start: start,
                                end: end,
                              );
                            },
                            isVisible: track.visible,
                            isLocked: track.locked,
                            onToggleVisible: () => studioNotifier.toggleTrackVisible(track.id),
                            onToggleLock: () => studioNotifier.toggleTrackLocked(track.id),
                            onDelete: studioState.overlayTracks.length > 1
                                ? () => studioNotifier.removeOverlayTrack(track.id)
                                : null,
                          );
                        }),

                        // Dynamic Audio Tracks
                        ...studioState.audioTracks.map((track) {
                          final isTrackSelected = studioState.selectedTrackId == track.id;
                          return _buildTrackHeader(
                            height: 36,
                            title: track.name,
                            icon: Icons.music_note_outlined,
                            color: c.trackAudio,
                            tag: '+ Âm thanh',
                            isSelected: isTrackSelected,
                            hasMute: true,
                            isMuted: track.muted,
                            onToggleMute: () => studioNotifier.toggleAudioTrackMute(track.id),
                            onHeaderTap: () => studioNotifier.selectTrack(track.id),
                            onTagTap: () => _pickAndAddAudio(context, track.id, effectiveDuration),
                            onDelete: studioState.audioTracks.length > 1
                                ? () => studioNotifier.removeAudioTrack(track.id)
                                : null,
                          );
                        }),

                        // Subtitle Track
                        _buildTrackHeader(
                          height: 34,
                          title: 'Subtitle',
                          icon: Icons.subtitles_outlined,
                          color: c.trackSubtitle,
                          tag: '+ Sub',
                          onTagTap: () => _addQuickSubtitle(effectiveDuration),
                        ),
                      ],
                    ],
                  ),
                ),

                // Track Timelines Canvas (Right)
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final baseWidth = constraints.maxWidth;
                      final canvasWidth = baseWidth * _zoomLevel;

                      final progress = (widget.currentTime / effectiveDuration).clamp(0.0, 1.0);
                      final playheadX = progress * canvasWidth;

                      final junkStartX = (studioState.currentJunkStart / effectiveDuration).clamp(0.0, 1.0) * canvasWidth;
                      final junkEndX = (studioState.currentJunkEnd / effectiveDuration).clamp(0.0, 1.0) * canvasWidth;
                      final junkWidth = (junkEndX - junkStartX).clamp(0.0, canvasWidth);

                      return Listener(
                        onPointerSignal: (pointerSignal) {
                          if (pointerSignal is PointerScrollEvent) {
                            final isCmdOrCtrl = HardwareKeyboard.instance.isMetaPressed || HardwareKeyboard.instance.isControlPressed;
                            if (isCmdOrCtrl) {
                              final delta = pointerSignal.scrollDelta.dy;
                              _handleZoomChange(_zoomLevel - delta * 0.003);
                            } else {
                              final delta = pointerSignal.scrollDelta.dx != 0 ? pointerSignal.scrollDelta.dx : pointerSignal.scrollDelta.dy;
                              if (_scrollController.hasClients) {
                                final newOffset = (_scrollController.offset + delta).clamp(0.0, _scrollController.position.maxScrollExtent);
                                _scrollController.jumpTo(newOffset);
                              }
                            }
                          }
                        },
                        child: Scrollbar(
                          controller: _scrollController,
                          thumbVisibility: true,
                          trackVisibility: true,
                          child: SingleChildScrollView(
                            controller: _scrollController,
                            scrollDirection: Axis.horizontal,
                            child: SizedBox(
                              width: canvasWidth,
                              child: Stack(
                                children: [
                                  Column(
                                    children: [
                                      // 1. Time Ruler (Only Time Ruler accepts direct seek clicks & drags)
                                      GestureDetector(
                                        behavior: HitTestBehavior.opaque,
                                        onTapDown: (details) {
                                          final localX = details.localPosition.dx.clamp(0.0, canvasWidth);
                                          final sec = (localX / canvasWidth) * effectiveDuration;
                                          widget.onSeek(sec);
                                        },
                                        onHorizontalDragStart: (details) {
                                          final localX = details.localPosition.dx.clamp(0.0, canvasWidth);
                                          final sec = (localX / canvasWidth) * effectiveDuration;
                                          widget.onSeek(sec);
                                        },
                                        onHorizontalDragUpdate: (details) {
                                          final localX = details.localPosition.dx.clamp(0.0, canvasWidth);
                                          final sec = (localX / canvasWidth) * effectiveDuration;
                                          widget.onSeek(sec);
                                        },
                                        child: Container(
                                          height: 22,
                                          decoration: BoxDecoration(
                                            color: c.inset,
                                            border: Border(bottom: BorderSide(color: c.border)),
                                          ),
                                          child: CustomPaint(
                                            size: Size(canvasWidth, 22),
                                            painter: _TimelineRulerPainter(
                                              duration: effectiveDuration,
                                              canvasWidth: canvasWidth,
                                              borderColor: c.border,
                                              textStyle: t.mono(size: 10, color: c.textMuted),
                                            ),
                                          ),
                                        ),
                                      ),

                                        // Track 1: Video gốc with Thumbnail Strip & Split/Merge Blocks
                                        Container(
                                          height: 48,
                                          decoration: BoxDecoration(
                                            border: Border(bottom: BorderSide(color: c.border)),
                                          ),
                                          child: Stack(
                                            children: [
                                              // Case 1: Split segments render
                                              if (toolMode == StudioToolMode.split && studioState.splitSegments.isNotEmpty)
                                                ...studioState.splitSegments.map((seg) {
                                                  final startX = (seg.start / effectiveDuration).clamp(0.0, 1.0) * canvasWidth;
                                                  final endX = (seg.end / effectiveDuration).clamp(0.0, 1.0) * canvasWidth;
                                                  final segW = (endX - startX).clamp(10.0, canvasWidth);
                                                  return Positioned(
                                                    left: startX,
                                                    width: segW,
                                                    top: 2,
                                                    bottom: 2,
                                                    child: Container(
                                                      margin: const EdgeInsets.symmetric(horizontal: 1),
                                                      decoration: BoxDecoration(
                                                        color: c.trackVideo.tint(0.2),
                                                        borderRadius: BorderRadius.circular(AppRadius.chip),
                                                        border: Border.all(color: c.trackVideo.tint(0.8), width: 1),
                                                      ),
                                                      clipBehavior: Clip.antiAlias,
                                                      child: Stack(
                                                        fit: StackFit.expand,
                                                        children: [
                                                          if (selectedVideo != null)
                                                            _buildThumbnailStrip(selectedVideo.fullPath, seg.end - seg.start, segW, startSec: seg.start),
                                                          Container(
                                                            padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
                                                            alignment: Alignment.topLeft,
                                                            color: c.canvasBg.tint(0.4),
                                                            child: Text(
                                                              '🎬 ${seg.name}',
                                                              style: t.caption.copyWith(
                                                                color: Colors.white, // ui-exempt: video strip label over thumbnail
                                                                fontWeight: FontWeight.w600,
                                                              ),
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                  );
                                                })
                                              // Case 2: Merge Playlist video blocks
                                              else if (toolMode == StudioToolMode.merge && studioState.mergePlaylist.isNotEmpty)
                                                ..._buildMergeTimelineBlocks(studioState, studioNotifier, effectiveDuration, canvasWidth)
                                              // Case 3: Single full video (only when a video is actually loaded)
                                              else if (!isMergeMode && selectedVideo != null)
                                                Positioned.fill(
                                                  child: Container(
                                                    margin: const EdgeInsets.symmetric(vertical: 2, horizontal: 1),
                                                    decoration: BoxDecoration(
                                                      color: c.trackVideo.tint(0.2),
                                                      borderRadius: BorderRadius.circular(AppRadius.chip),
                                                      border: Border.all(color: c.trackVideo.tint(0.6)),
                                                    ),
                                                    clipBehavior: Clip.antiAlias,
                                                    child: Stack(
                                                      fit: StackFit.expand,
                                                      children: [
                                                        _buildThumbnailStrip(selectedVideo.fullPath, effectiveDuration, canvasWidth),
                                                        Container(
                                                          padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
                                                          alignment: Alignment.topLeft,
                                                          color: c.canvasBg.tint(0.35),
                                                          child: Text(
                                                            '🎬 Video gốc (${TimeFormatUtils.formatShortTime(effectiveDuration)})',
                                                            style: t.label.copyWith(
                                                              color: Colors.white, // ui-exempt: video strip label over thumbnail
                                                              fontWeight: FontWeight.w600,
                                                            ),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ),

                                            // Red Junk Slice with drag move and left/right resize handles
                                            if (toolMode == StudioToolMode.cut && selectedVideo != null && studioState.showCutBox && junkWidth > 0)
                                              Positioned(
                                                left: junkStartX,
                                                width: junkWidth,
                                                top: 2,
                                                bottom: 2,
                                                child: Stack(
                                                  clipBehavior: Clip.none,
                                                  children: [
                                                    // Main Body - Drag to Move
                                                    GestureDetector(
                                                      onHorizontalDragStart: (details) {
                                                        _junkDragStartX = details.globalPosition.dx;
                                                        _junkInitialStart = studioState.currentJunkStart;
                                                        _junkInitialEnd = studioState.currentJunkEnd;
                                                      },
                                                      onHorizontalDragUpdate: (details) {
                                                        if (_junkDragStartX == null) return;
                                                        final deltaX = details.globalPosition.dx - _junkDragStartX!;
                                                        final dtSec = (deltaX / canvasWidth) * effectiveDuration;
                                                        final curLen = _junkInitialEnd - _junkInitialStart;
                                                        final maxStart = (effectiveDuration - curLen).clamp(0.0, effectiveDuration);
                                                        final newStart = (_junkInitialStart + dtSec).clamp(0.0, maxStart);
                                                        final newEnd = newStart + curLen;
                                                        studioNotifier.setCutRange(newStart, newEnd);
                                                      },
                                                      onHorizontalDragEnd: (_) => _junkDragStartX = null,
                                                      onHorizontalDragCancel: () => _junkDragStartX = null,
                                                      child: Container(
                                                        decoration: BoxDecoration(
                                                          color: c.trackCut.tint(0.35),
                                                          borderRadius: BorderRadius.circular(AppRadius.chip),
                                                          border: Border.all(color: c.trackCut, width: 1.5),
                                                        ),
                                                        child: Center(
                                                          child: Row(
                                                            mainAxisSize: MainAxisSize.min,
                                                            children: [
                                                              const Icon(Icons.content_cut_outlined, size: 12, color: Colors.white), // ui-exempt: timeline cut slice label
                                                              const SizedBox(width: AppSpace.xs),
                                                              Text(
                                                                'Đoạn rác',
                                                                style: t.caption.copyWith(
                                                                  color: Colors.white, // ui-exempt: timeline cut slice label
                                                                  fontWeight: FontWeight.w600,
                                                                ),
                                                              ),
                                                            ],
                                                          ),
                                                        ),
                                                      ),
                                                    ),

                                                    // Left Handle - Resize Start
                                                    Positioned(
                                                      left: 0,
                                                      top: 0,
                                                      bottom: 0,
                                                      width: 8,
                                                      child: MouseRegion(
                                                        cursor: SystemMouseCursors.resizeLeftRight,
                                                        child: GestureDetector(
                                                          behavior: HitTestBehavior.opaque,
                                                          onHorizontalDragStart: (details) {
                                                            _junkDragStartX = details.globalPosition.dx;
                                                            _junkInitialStart = studioState.currentJunkStart;
                                                            _junkInitialEnd = studioState.currentJunkEnd;
                                                          },
                                                          onHorizontalDragUpdate: (details) {
                                                            if (_junkDragStartX == null) return;
                                                            final deltaX = details.globalPosition.dx - _junkDragStartX!;
                                                            final dtSec = (deltaX / canvasWidth) * effectiveDuration;
                                                            final newStart = (_junkInitialStart + dtSec).clamp(0.0, _junkInitialEnd - 0.2);
                                                            studioNotifier.setCutRange(newStart, _junkInitialEnd);
                                                          },
                                                          onHorizontalDragEnd: (_) => _junkDragStartX = null,
                                                          onHorizontalDragCancel: () => _junkDragStartX = null,
                                                          child: Container(
                                                            decoration: BoxDecoration(
                                                              color: c.trackCut,
                                                              borderRadius: const BorderRadius.horizontal(left: Radius.circular(AppRadius.chip)),
                                                            ),
                                                            child: const Center(
                                                              child: Icon(Icons.drag_indicator, size: 8, color: Colors.white), // ui-exempt: timeline resize handle icon
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ),

                                                    // Right Handle - Resize End
                                                    Positioned(
                                                      right: 0,
                                                      top: 0,
                                                      bottom: 0,
                                                      width: 8,
                                                      child: MouseRegion(
                                                        cursor: SystemMouseCursors.resizeLeftRight,
                                                        child: GestureDetector(
                                                          behavior: HitTestBehavior.opaque,
                                                          onHorizontalDragStart: (details) {
                                                            _junkDragStartX = details.globalPosition.dx;
                                                            _junkInitialStart = studioState.currentJunkStart;
                                                            _junkInitialEnd = studioState.currentJunkEnd;
                                                          },
                                                          onHorizontalDragUpdate: (details) {
                                                            if (_junkDragStartX == null) return;
                                                            final deltaX = details.globalPosition.dx - _junkDragStartX!;
                                                            final dtSec = (deltaX / canvasWidth) * effectiveDuration;
                                                            final newEnd = (_junkInitialEnd + dtSec).clamp(_junkInitialStart + 0.2, effectiveDuration);
                                                            studioNotifier.setCutRange(_junkInitialStart, newEnd);
                                                          },
                                                          onHorizontalDragEnd: (_) => _junkDragStartX = null,
                                                          onHorizontalDragCancel: () => _junkDragStartX = null,
                                                          child: Container(
                                                            decoration: BoxDecoration(
                                                              color: c.trackCut,
                                                              borderRadius: const BorderRadius.horizontal(right: Radius.circular(AppRadius.chip)),
                                                            ),
                                                            child: const Center(
                                                              child: Icon(Icons.drag_indicator, size: 8, color: Colors.white), // ui-exempt: timeline resize handle icon
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),

                                            // Split markers
                                            if (toolMode == StudioToolMode.split)
                                              ...studioState.splitSegments.map((seg) {
                                                final segX = (seg.start / effectiveDuration).clamp(0.0, 1.0) * canvasWidth;
                                                return Positioned(
                                                  left: segX,
                                                  top: 0,
                                                  bottom: 0,
                                                  child: Container(
                                                    width: 2,
                                                    color: c.info,
                                                  ),
                                                );
                                              }),
                                          ],
                                        ),
                                      ),

                                      if (isCompositeMode) ...[
                                        // Dynamic Overlay Tracks
                                        ...studioState.overlayTracks.map((track) {
                                          final clips = studioState.overlayClips.where((c) => c.trackId == track.id).toList();
                                          return Container(
                                            height: 36,
                                            decoration: BoxDecoration(
                                              border: Border(bottom: BorderSide(color: c.borderSubtle)),
                                            ),
                                            child: Stack(
                                              clipBehavior: Clip.none,
                                              children: clips.map((cClip) {
                                                final startX = (cClip.start / effectiveDuration).clamp(0.0, 1.0) * canvasWidth;
                                                final endX = (cClip.end / effectiveDuration).clamp(0.0, 1.0) * canvasWidth;
                                                final clipW = (endX - startX).clamp(12.0, canvasWidth - startX);
                                                final isSelected = studioState.selectedClipId == cClip.id;
                                                final isClipInpaint = cClip.isInpaint;
                                                final clipColor = isClipInpaint ? c.trackCut : c.info;
                                                final accentColor = isClipInpaint ? c.trackCut : c.info;
                                                final title = isClipInpaint
                                                    ? (cClip.inpaintEngine == 'box_color'
                                                        ? '🧹 Hộp màu'
                                                        : (cClip.inpaintEngine == 'ffmpeg_blur'
                                                            ? '🧹 Mờ (${cClip.blurRadius}px)'
                                                            : '🧹 AI Inpaint'))
                                                    : '🖼️ ${cClip.name}';

                                                return _InteractiveTimelineClip(
                                                  key: ValueKey(cClip.id),
                                                  clipId: cClip.id,
                                                  startX: startX,
                                                  width: clipW,
                                                  trackHeight: 32,
                                                  color: clipColor,
                                                  accentColor: accentColor,
                                                  title: title,
                                                  isSelected: isSelected,
                                                  canvasWidth: canvasWidth,
                                                  effectiveDuration: effectiveDuration,
                                                  currentStart: cClip.start,
                                                  currentEnd: cClip.end,
                                                  onSelect: () => studioNotifier.selectClip(cClip.id),
                                                  onStartChanged: (newStart) => studioNotifier.moveOverlayClip(cClip.id, newStart, effectiveDuration),
                                                  onResizeStart: (newStart) => studioNotifier.resizeOverlayClipStart(cClip.id, newStart, effectiveDuration),
                                                  onEndChanged: (newEnd) => studioNotifier.resizeOverlayClip(cClip.id, newEnd, effectiveDuration),
                                                  onDelete: () => studioNotifier.removeOverlayClip(cClip.id),
                                                );
                                              }).toList(),
                                            ),
                                          );
                                        }),

                                        // Dynamic Audio Tracks
                                        ...studioState.audioTracks.map((track) {
                                          return _buildAudioTrackContainer(
                                            clips: studioState.audioClips.where((a) => a.trackId == track.id).toList(),
                                            canvasWidth: canvasWidth,
                                            effectiveDuration: effectiveDuration,
                                            selectedClipId: studioState.selectedClipId,
                                            color: c.trackAudio,
                                            accentColor: c.trackAudio,
                                            icon: '🎵',
                                            onSelect: (id) => studioNotifier.selectClip(id),
                                            onMove: (id, start) => studioNotifier.moveAudioClip(id, start, effectiveDuration),
                                            onResizeStart: (id, start) => studioNotifier.resizeAudioClipStart(id, start, effectiveDuration),
                                            onResize: (id, end) => studioNotifier.resizeAudioClip(id, end, effectiveDuration),
                                            onDelete: (id) => studioNotifier.removeAudioClip(id),
                                          );
                                        }),

                                        // Subtitle Track
                                        Container(
                                          height: 34,
                                          decoration: BoxDecoration(
                                            border: Border(bottom: BorderSide(color: c.borderSubtle)),
                                          ),
                                          child: Stack(
                                            clipBehavior: Clip.none,
                                            children: studioState.subtitles.map((sub) {
                                              final startX = (sub.start / effectiveDuration).clamp(0.0, 1.0) * canvasWidth;
                                              final endX = (sub.end / effectiveDuration).clamp(0.0, 1.0) * canvasWidth;
                                              final subW = (endX - startX).clamp(12.0, canvasWidth - startX);
                                              final isSelected = studioState.selectedClipId == sub.id;

                                              return _InteractiveTimelineClip(
                                                key: ValueKey(sub.id),
                                                clipId: sub.id,
                                                startX: startX,
                                                width: subW,
                                                trackHeight: 30,
                                                color: c.trackSubtitle,
                                                accentColor: c.trackSubtitle,
                                                title: sub.textTrans.isNotEmpty ? sub.textTrans : (sub.textOrig.isNotEmpty ? sub.textOrig : 'Phụ đề'),
                                                isSelected: isSelected,
                                                canvasWidth: canvasWidth,
                                                effectiveDuration: effectiveDuration,
                                                currentStart: sub.start,
                                                currentEnd: sub.end,
                                                onSelect: () => studioNotifier.selectClip(sub.id),
                                                onStartChanged: (newStart) => studioNotifier.moveSubtitleClip(sub.id, newStart, effectiveDuration),
                                                onResizeStart: (newStart) => studioNotifier.resizeSubtitleClipStart(sub.id, newStart, effectiveDuration),
                                                onEndChanged: (newEnd) => studioNotifier.resizeSubtitleClip(sub.id, newEnd, effectiveDuration),
                                                onDelete: () => studioNotifier.removeSubtitleClip(sub.id),
                                              );
                                            }).toList(),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),

                                  // Draggable Playhead Scrubber Handle & Vertical Line
                                  Positioned(
                                    left: (playheadX - 10).clamp(0.0, canvasWidth - 20),
                                    top: 0,
                                    bottom: 0,
                                    width: 20,
                                    child: MouseRegion(
                                      cursor: SystemMouseCursors.grab,
                                      child: GestureDetector(
                                        behavior: HitTestBehavior.opaque,
                                        onHorizontalDragUpdate: (details) {
                                          final newPlayheadX = (playheadX + details.delta.dx).clamp(0.0, canvasWidth);
                                          final sec = (newPlayheadX / canvasWidth) * effectiveDuration;
                                          widget.onSeek(sec);
                                        },
                                        child: Stack(
                                          alignment: Alignment.topCenter,
                                          children: [
                                            Container(
                                              width: 2,
                                              color: c.danger,
                                            ),
                                            Container(
                                              width: 12,
                                              height: 12,
                                              decoration: BoxDecoration(
                                                color: c.danger,
                                                shape: BoxShape.circle,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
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

  Widget _buildThumbnailStrip(String videoPath, double durationSec, double clipWidthPx, {double startSec = 0.0}) {
    final notifier = ThumbnailService.instance.getStripNotifier(videoPath, durationSec, clipWidthPx, startSec: startSec);
    return ValueListenableBuilder<List<String?>>(
      valueListenable: notifier,
      builder: (context, thumbs, child) {
        if (thumbs.isEmpty) {
          return Container(color: context.colors.canvasBg);
        }
        return Row(
          children: thumbs.map((path) {
            return Expanded(
              child: (path != null && File(path).existsSync())
                  ? Image.file(
                      File(path),
                      fit: BoxFit.cover,
                      height: double.infinity,
                      errorBuilder: (ctx, err, stack) => const SizedBox.shrink(),
                    )
                  : Container(color: context.colors.canvasBg.tint(0.6)),
            );
          }).toList(),
        );
      },
    );
  }

  List<Widget> _buildMergeTimelineBlocks(
    StudioSnapshot studioState,
    StudioStateNotifier studioNotifier,
    double effectiveDuration,
    double canvasWidth,
  ) {
    final c = context.colors;
    final t = context.text;
    final playlist = studioState.mergePlaylist;
    final widgets = <Widget>[];
    double accumulatedSec = 0.0;
    final totalPlaylistDur = playlist.fold(0.0, (acc, item) => acc + (item.duration > 0 ? item.duration : 10.0));
    final calcTotalDur = totalPlaylistDur > 0 ? totalPlaylistDur : effectiveDuration;

    for (int i = 0; i < playlist.length; i++) {
      final item = playlist[i];
      final itemDur = item.duration > 0 ? item.duration : (calcTotalDur / playlist.length);
      final clipStartSec = accumulatedSec;
      final startX = (accumulatedSec / calcTotalDur).clamp(0.0, 1.0) * canvasWidth;
      final segW = ((itemDur / calcTotalDur).clamp(0.0, 1.0) * canvasWidth).clamp(28.0, canvasWidth);
      accumulatedSec += itemDur;

      final isSelected = studioState.selectedClipId == item.id;

      widgets.add(
        Positioned(
          left: startX,
          width: segW,
          top: 2,
          bottom: 2,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              studioNotifier.selectClip(item.id);
              widget.onSeek(clipStartSec);
            },
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 1.5),
              decoration: BoxDecoration(
                color: isSelected ? c.success.tint(0.35) : c.success.tint(0.2),
                borderRadius: BorderRadius.circular(AppRadius.chip),
                border: Border.all(
                  color: isSelected ? c.accent : c.success.tint(0.8),
                  width: isSelected ? 2.0 : 1.0,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _buildThumbnailStrip(item.fullPath, itemDur, segW),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
                    alignment: Alignment.topLeft,
                    color: c.canvasBg.tint(0.55),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${i + 1}. ${item.name} (${TimeFormatUtils.formatShortTime(itemDur)})',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: t.caption.copyWith(
                              color: isSelected ? c.accent : Colors.white, // ui-exempt: timeline merge block label
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (isSelected) ...[
                          if (i > 0)
                            InkWell(
                              onTap: () => studioNotifier.reorderMergeItem(i, i - 1),
                              child: Container(
                                padding: const EdgeInsets.all(2),
                                margin: const EdgeInsets.symmetric(horizontal: 1),
                                decoration: BoxDecoration(color: c.canvasBg.tint(0.85), borderRadius: BorderRadius.circular(AppRadius.chip)),
                                child: Icon(Icons.arrow_back, size: 10, color: c.info),
                              ),
                            ),
                          if (i < playlist.length - 1)
                            InkWell(
                              onTap: () => studioNotifier.reorderMergeItem(i, i + 1),
                              child: Container(
                                padding: const EdgeInsets.all(2),
                                margin: const EdgeInsets.symmetric(horizontal: 1),
                                decoration: BoxDecoration(color: c.canvasBg.tint(0.85), borderRadius: BorderRadius.circular(AppRadius.chip)),
                                child: Icon(Icons.arrow_forward, size: 10, color: c.info),
                              ),
                            ),
                          InkWell(
                            onTap: () => studioNotifier.removeMergeItem(item.id),
                            child: Container(
                              padding: const EdgeInsets.all(2),
                              margin: const EdgeInsets.only(left: 2),
                              decoration: BoxDecoration(color: c.danger.tint(0.85), borderRadius: BorderRadius.circular(AppRadius.chip)),
                              child: const Icon(Icons.close, size: 10, color: Colors.white), // ui-exempt: timeline merge block close icon
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    return widgets;
  }

  Widget _buildAudioTrackContainer({
    required List<AudioClip> clips,
    required double canvasWidth,
    required double effectiveDuration,
    required String? selectedClipId,
    required Color color,
    required Color accentColor,
    required String icon,
    required ValueChanged<String> onSelect,
    required Function(String id, double newStart) onMove,
    required Function(String id, double newStart) onResizeStart,
    required Function(String id, double newEnd) onResize,
    required ValueChanged<String> onDelete,
  }) {
    return Container(
      height: 36,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: context.colors.border)),
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: clips.map((a) {
          final startX = (a.start / effectiveDuration).clamp(0.0, 1.0) * canvasWidth;
          final endX = (a.end / effectiveDuration).clamp(0.0, 1.0) * canvasWidth;
          final clipW = (endX - startX).clamp(12.0, canvasWidth - startX);
          final isSelected = selectedClipId == a.id;

          return _InteractiveTimelineClip(
            key: ValueKey(a.id),
            clipId: a.id,
            startX: startX,
            width: clipW,
            trackHeight: 32,
            color: color,
            accentColor: accentColor,
            title: '$icon ${a.name}',
            isSelected: isSelected,
            canvasWidth: canvasWidth,
            effectiveDuration: effectiveDuration,
            currentStart: a.start,
            currentEnd: a.end,
            onSelect: () => onSelect(a.id),
            onStartChanged: (newStart) => onMove(a.id, newStart),
            onResizeStart: (newStart) => onResizeStart(a.id, newStart),
            onEndChanged: (newEnd) => onResize(a.id, newEnd),
            onDelete: () => onDelete(a.id),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildTrackHeader({
    required double height,
    required String title,
    required IconData icon,
    required Color color,
    String? tag,
    String? secondaryTag,
    Color? secondaryTagColor,
    bool isSelected = false,
    bool isVisible = true,
    bool isLocked = false,
    bool hasMute = false,
    bool isMuted = false,
    VoidCallback? onHeaderTap,
    VoidCallback? onTagTap,
    VoidCallback? onSecondaryTagTap,
    VoidCallback? onToggleVisible,
    VoidCallback? onToggleLock,
    VoidCallback? onToggleMute,
    VoidCallback? onDelete,
  }) {
    final c = context.colors;
    final t = context.text;
    return InkWell(
      onTap: onHeaderTap,
      child: Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
        decoration: BoxDecoration(
          color: isSelected ? color.tint() : Colors.transparent,
          border: Border(
            bottom: BorderSide(color: c.border),
            left: isSelected ? BorderSide(color: color, width: 3) : BorderSide.none,
          ),
        ),
        child: Row(
          children: [
            Icon(icon, size: 12, color: color),
            const SizedBox(width: AppSpace.xs),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.caption.copyWith(color: c.text, fontWeight: FontWeight.w600),
              ),
            ),
            if (tag != null) ...[
              InkWell(
                onTap: onTagTap,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: color.tint(0.18),
                    borderRadius: BorderRadius.circular(AppRadius.chip),
                    border: Border.all(color: color.tint(0.5), width: 1),
                  ),
                  child: Text(
                    tag,
                    style: t.caption.copyWith(color: color, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              const SizedBox(width: AppSpace.xs),
            ],
            if (secondaryTag != null) ...[
              InkWell(
                onTap: onSecondaryTagTap,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: (secondaryTagColor ?? color).tint(0.18),
                    borderRadius: BorderRadius.circular(AppRadius.chip),
                    border: Border.all(color: (secondaryTagColor ?? color).tint(0.5), width: 1),
                  ),
                  child: Text(
                    secondaryTag,
                    style: t.caption.copyWith(color: secondaryTagColor ?? color, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              const SizedBox(width: AppSpace.xs),
            ],
            if (hasMute)
              InkWell(
                onTap: onToggleMute,
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: Icon(
                    isMuted ? Icons.volume_off_outlined : Icons.volume_up_outlined,
                    size: 12,
                    color: isMuted ? c.danger : c.textSecondary,
                  ),
                ),
              ),
            if (onToggleVisible != null)
              InkWell(
                onTap: onToggleVisible,
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: Icon(
                    isVisible ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                    size: 12,
                    color: isVisible ? c.textSecondary : c.danger,
                  ),
                ),
              ),
            if (onToggleLock != null)
              InkWell(
                onTap: onToggleLock,
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: Icon(
                    isLocked ? Icons.lock_outlined : Icons.lock_open_outlined,
                    size: 12,
                    color: isLocked ? c.warning : c.textMuted,
                  ),
                ),
              ),
            if (onDelete != null)
              InkWell(
                onTap: onDelete,
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: Icon(Icons.delete_outline, size: 12, color: c.danger),
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _pickAndAddOverlayImage(BuildContext context, String trackId, double maxDuration) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['png', 'jpg', 'jpeg', 'webp'],
    );
    if (result != null && result.files.single.path != null) {
      final path = result.files.single.path!;
      final name = result.files.single.name;
      final start = widget.currentTime.clamp(0.0, maxDuration - 2.0);
      final end = (start + 5.0).clamp(start + 0.5, maxDuration);

      ref.read(studioStateProvider.notifier).addOverlayClip(
            OverlayClip(
              id: 'clip_ov_${DateTime.now().millisecondsSinceEpoch}',
              trackId: trackId,
              name: name,
              imagePath: path,
              start: start,
              end: end,
            ),
          );
    }
  }

  void _pickAndAddAudio(BuildContext context, String trackId, double maxDuration) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['mp3', 'wav', 'aac', 'm4a', 'flac'],
    );
    if (result != null && result.files.single.path != null) {
      final path = result.files.single.path!;
      final name = result.files.single.name;
      final start = widget.currentTime.clamp(0.0, maxDuration - 2.0);
      final end = (start + 10.0).clamp(start + 0.5, maxDuration);

      ref.read(studioStateProvider.notifier).addAudioClip(
            AudioClip(
              id: 'clip_audio_${DateTime.now().millisecondsSinceEpoch}',
              trackId: trackId,
              name: name,
              fullPath: path,
              start: start,
              end: end,
            ),
          );
    }
  }

  void _addQuickSubtitle(double maxDuration) {
    final start = widget.currentTime.clamp(0.0, maxDuration - 2.0);
    final end = (start + 3.0).clamp(start + 0.5, maxDuration);

    ref.read(studioStateProvider.notifier).addSubtitleClip(
          SubtitleClip(
            id: 'sub_${DateTime.now().millisecondsSinceEpoch}',
            start: start,
            end: end,
            textOrig: 'Đoạn phụ đề mới',
            textTrans: 'Đoạn phụ đề dịch',
          ),
        );
  }
}

class _InteractiveTimelineClip extends StatefulWidget {
  final String clipId;
  final double startX;
  final double width;
  final double trackHeight;
  final Color color;
  final Color accentColor;
  final String title;
  final bool isSelected;
  final double canvasWidth;
  final double effectiveDuration;
  final double currentStart;
  final double currentEnd;
  final VoidCallback onSelect;
  final ValueChanged<double> onStartChanged;
  final ValueChanged<double>? onResizeStart;
  final ValueChanged<double> onEndChanged;
  final VoidCallback onDelete;

  const _InteractiveTimelineClip({
    super.key,
    required this.clipId,
    required this.startX,
    required this.width,
    required this.trackHeight,
    required this.color,
    required this.accentColor,
    required this.title,
    required this.isSelected,
    required this.canvasWidth,
    required this.effectiveDuration,
    required this.currentStart,
    required this.currentEnd,
    required this.onSelect,
    required this.onStartChanged,
    this.onResizeStart,
    required this.onEndChanged,
    required this.onDelete,
  });

  @override
  State<_InteractiveTimelineClip> createState() => _InteractiveTimelineClipState();
}

enum _TimelineClipDragType { none, move, resizeStart, resizeEnd }

class _InteractiveTimelineClipState extends State<_InteractiveTimelineClip> {
  double? _dragStartGlobalX;
  double _initialStart = 0;
  double _initialEnd = 0;
  _TimelineClipDragType _dragType = _TimelineClipDragType.none;

  @override
  Widget build(BuildContext context) {
    final timeRangeText = '${TimeFormatUtils.formatShortTime(widget.currentStart)} - ${TimeFormatUtils.formatShortTime(widget.currentEnd)}';
    final durationText = '${(widget.currentEnd - widget.currentStart).toStringAsFixed(1)}s';

    return Positioned(
      left: widget.startX,
      width: widget.width,
      top: 2,
      height: widget.trackHeight,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Main Body with 1:1 Absolute Drag to Move
          GestureDetector(
            onTap: widget.onSelect,
            onHorizontalDragStart: (details) {
              widget.onSelect();
              _dragStartGlobalX = details.globalPosition.dx;
              _initialStart = widget.currentStart;
              _initialEnd = widget.currentEnd;
              setState(() => _dragType = _TimelineClipDragType.move);
            },
            onHorizontalDragUpdate: (details) {
              if (_dragStartGlobalX == null) return;
              final deltaX = details.globalPosition.dx - _dragStartGlobalX!;
              final dtSec = (deltaX / widget.canvasWidth) * widget.effectiveDuration;
              final clipLen = _initialEnd - _initialStart;
              final maxStart = (widget.effectiveDuration - clipLen).clamp(0.0, widget.effectiveDuration);
              final newStart = (_initialStart + dtSec).clamp(0.0, maxStart);
              widget.onStartChanged(newStart);
            },
            onHorizontalDragEnd: (_) {
              _dragStartGlobalX = null;
              if (mounted) setState(() => _dragType = _TimelineClipDragType.none);
            },
            onHorizontalDragCancel: () {
              _dragStartGlobalX = null;
              if (mounted) setState(() => _dragType = _TimelineClipDragType.none);
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
              decoration: BoxDecoration(
                color: Color.alphaBlend(
                  widget.color.withOpacity(widget.isSelected ? 0.4 : 0.22),
                  context.colors.canvasBg,
                ),
                borderRadius: BorderRadius.circular(AppRadius.chip),
                border: Border.all(
                  color: widget.isSelected ? context.colors.text : widget.accentColor.tint(0.85),
                  width: widget.isSelected ? 1.5 : 1.0,
                ),
              ),
              alignment: Alignment.centerLeft,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.caption.copyWith(
                        color: Colors.white, // ui-exempt: timeline clip label on dark canvasBg
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (widget.width > 90) ...[
                    const SizedBox(width: AppSpace.xs),
                    Text(
                      timeRangeText,
                      style: context.text.mono(
                        size: 10,
                        color: Colors.white.withOpacity(0.75), // ui-exempt: timeline clip timecode on dark canvasBg
                        weight: FontWeight.w500,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          // Left Handle for Resizing Start (1:1 Cursor Lock)
          if (widget.onResizeStart != null)
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: 10,
              child: MouseRegion(
                cursor: SystemMouseCursors.resizeLeftRight,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragStart: (details) {
                    widget.onSelect();
                    _dragStartGlobalX = details.globalPosition.dx;
                    _initialStart = widget.currentStart;
                    _initialEnd = widget.currentEnd;
                    setState(() => _dragType = _TimelineClipDragType.resizeStart);
                  },
                  onHorizontalDragUpdate: (details) {
                    if (_dragStartGlobalX == null) return;
                    final deltaX = details.globalPosition.dx - _dragStartGlobalX!;
                    final dtSec = (deltaX / widget.canvasWidth) * widget.effectiveDuration;
                    final newStart = (_initialStart + dtSec).clamp(0.0, _initialEnd - 0.1);
                    widget.onResizeStart!(newStart);
                  },
                  onHorizontalDragEnd: (_) {
                    _dragStartGlobalX = null;
                    if (mounted) setState(() => _dragType = _TimelineClipDragType.none);
                  },
                  onHorizontalDragCancel: () {
                    _dragStartGlobalX = null;
                    if (mounted) setState(() => _dragType = _TimelineClipDragType.none);
                  },
                  child: Container(
                    decoration: BoxDecoration(
                      color: widget.isSelected ? context.colors.text : widget.accentColor.tint(0.8),
                      borderRadius: const BorderRadius.horizontal(left: Radius.circular(AppRadius.chip)),
                    ),
                    child: Center(
                      child: Icon(Icons.drag_indicator, size: 8, color: context.colors.canvasBg),
                    ),
                  ),
                ),
              ),
            ),

          // Right Handle for Resizing End (1:1 Cursor Lock)
          Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            width: 10,
            child: MouseRegion(
              cursor: SystemMouseCursors.resizeLeftRight,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragStart: (details) {
                  widget.onSelect();
                  _dragStartGlobalX = details.globalPosition.dx;
                  _initialStart = widget.currentStart;
                  _initialEnd = widget.currentEnd;
                  setState(() => _dragType = _TimelineClipDragType.resizeEnd);
                },
                onHorizontalDragUpdate: (details) {
                  if (_dragStartGlobalX == null) return;
                  final deltaX = details.globalPosition.dx - _dragStartGlobalX!;
                  final dtSec = (deltaX / widget.canvasWidth) * widget.effectiveDuration;
                  final newEnd = (_initialEnd + dtSec).clamp(_initialStart + 0.1, widget.effectiveDuration);
                  widget.onEndChanged(newEnd);
                },
                onHorizontalDragEnd: (_) {
                  _dragStartGlobalX = null;
                  if (mounted) setState(() => _dragType = _TimelineClipDragType.none);
                },
                onHorizontalDragCancel: () {
                  _dragStartGlobalX = null;
                  if (mounted) setState(() => _dragType = _TimelineClipDragType.none);
                },
                child: Container(
                  decoration: BoxDecoration(
                    color: widget.isSelected ? context.colors.text : widget.accentColor.tint(0.8),
                    borderRadius: const BorderRadius.horizontal(right: Radius.circular(AppRadius.chip)),
                  ),
                  child: Center(
                    child: Icon(Icons.drag_indicator, size: 8, color: context.colors.canvasBg),
                  ),
                ),
              ),
            ),
          ),

          // Delete Button when selected
          if (widget.isSelected && _dragType == _TimelineClipDragType.none)
            Positioned(
              top: -8,
              right: -6,
              child: GestureDetector(
                onTap: widget.onDelete,
                child: Container(
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    color: context.colors.danger,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.close, size: 10, color: Colors.white), // ui-exempt: timeline clip delete icon
                ),
              ),
            ),

          // Real-time HUD Floating Tooltip while dragging
          if (_dragType != _TimelineClipDragType.none)
            Positioned(
              top: -24,
              left: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
                decoration: BoxDecoration(
                  color: context.colors.surface,
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                  border: Border.all(color: widget.accentColor, width: 1),
                ),
                child: Text(
                  '$timeRangeText ($durationText)',
                  style: context.text.mono(size: 10, color: context.colors.text, weight: FontWeight.w600),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _TimelineRulerPainter extends CustomPainter {
  final double duration;
  final double canvasWidth;
  final Color borderColor;
  final TextStyle textStyle;

  _TimelineRulerPainter({
    required this.duration,
    required this.canvasWidth,
    required this.borderColor,
    required this.textStyle,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = borderColor
      ..strokeWidth = 1;

    const stepSec = 10; // 10s tick interval
    final totalTicks = (duration / stepSec).ceil();

    for (int i = 0; i <= totalTicks; i++) {
      final sec = i * stepSec;
      if (sec > duration) break;
      final x = (sec / duration) * canvasWidth;

      canvas.drawLine(Offset(x, size.height - 8), Offset(x, size.height), paint);

      final textSpan = TextSpan(text: TimeFormatUtils.formatShortTime(sec.toDouble()), style: textStyle);
      final textPainter = TextPainter(text: textSpan, textDirection: TextDirection.ltr);
      textPainter.layout();
      textPainter.paint(canvas, Offset(x + 2, 2));
    }
  }

  @override
  bool shouldRepaint(covariant _TimelineRulerPainter oldDelegate) {
    return oldDelegate.duration != duration || oldDelegate.canvasWidth != canvasWidth;
  }
}
