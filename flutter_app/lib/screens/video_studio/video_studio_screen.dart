import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import '../../theme/app_theme.dart';
import '../../core/providers.dart';
import '../../core/studio_state_notifier.dart';
import '../../models/studio_draft.dart';
import '../../models/studio_state.dart';
import '../../models/video_file.dart';
import '../../widgets/video_player_widget.dart';
import '../../widgets/video_gizmo_toolbar.dart';
import '../../widgets/multitrack_timeline_widget.dart';
import '../../widgets/studio_sidebar_widget.dart';
import '../../widgets/studio_canvas_overlay.dart';
import '../../core/audio_sync_player.dart';
import '../../core/studio_draft_service.dart';
import '../../core/studio_export_service.dart';
import '../../core/thumbnail_service.dart';
import '../../widgets/studio_keyboard_handler.dart';
import '../../widgets/app_kit.dart';
import '../../widgets/license_dialog.dart';
import '../../core/license_service.dart';
import '../../utils/app_path_utils.dart';
import '../../widgets/resizable_collapsible_panel.dart';
import 'components/studio_header_toolbar.dart';
import 'components/studio_tools_panel.dart';
import 'components/studio_audio_mixer.dart';
import 'components/properties/studio_properties_panel.dart';

class VideoStudioScreen extends ConsumerStatefulWidget {
  const VideoStudioScreen({super.key});

  @override
  ConsumerState<VideoStudioScreen> createState() => _VideoStudioScreenState();
}

class _VideoStudioScreenState extends ConsumerState<VideoStudioScreen> {
  final GlobalKey<VideoPlayerWidgetState> _videoPlayerKey = GlobalKey<VideoPlayerWidgetState>();
  final AudioSyncPlayer _audioSyncPlayer = AudioSyncPlayer();
  double _currentTime = 0.0;
  double _duration = 100.0;
  bool _isProcessing = false;
  double _exportProgress = 0.0;
  bool _isVideoPlaying = false;
  int _activeMergeIndex = 0;
  bool _overwriteOriginalCut = false;
  double _lastAutoSeekSec = -1.0;

  // Multi-Draft state
  StudioDraft? _activeDraft;
  List<StudioDraft> _availableDrafts = [];
  String _lastLoadedVideoStem = '';

  // Export settings
  late final TextEditingController _exportFilenameController;
  String _lastAutoExportStem = '';
  StudioToolMode? _lastAutoToolMode;
  String _exportResolution = 'Giữ nguyên (1920x1080)';
  String _exportFps = '30 fps';
  String _exportRatio = '16:9 (Ngang)';
  String _exportBitrate = 'auto';

  @override
  void initState() {
    super.initState();
    _exportFilenameController = TextEditingController();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final projectsDir = ref.read(projectsDirProvider);
      final activeProject = ref.read(activeProjectProvider);
      final projectDir = activeProject != null ? '$projectsDir/$activeProject' : projectsDir;
      _refreshDrafts(projectDir);
    });
  }

  @override
  void dispose() {
    _exportFilenameController.dispose();
    _audioSyncPlayer.dispose();
    super.dispose();
  }

  String _getDefaultExportFilename(StudioToolMode mode, VideoFile? video, List<MergeItem> mergePlaylist) {
    if (mode == StudioToolMode.composite) {
      return video != null ? '${video.stem}_edited.mp4' : 'studio_edited.mp4';
    } else if (mode == StudioToolMode.merge) {
      if (mergePlaylist.isNotEmpty) {
        final firstStem = p.basenameWithoutExtension(mergePlaylist.first.fullPath);
        return '${firstStem}_merged.mp4';
      }
      return 'merged_${DateTime.now().millisecondsSinceEpoch}.mp4';
    } else if (mode == StudioToolMode.cut) {
      return video != null ? '${video.stem}_cut.mp4' : 'video_cut.mp4';
    } else if (mode == StudioToolMode.split) {
      return video != null ? 'part_01_${video.stem}.mp4' : 'part_01_video.mp4';
    }
    return 'output.mp4';
  }

  Future<void> _refreshDrafts(String projectDir, {VideoFile? videoToLoad, StudioStateNotifier? notifier}) async {
    if (projectDir.isEmpty) return;
    final list = await StudioDraftService.listProjectDrafts(projectDir);
    if (mounted) {
      setState(() {
        _availableDrafts = list;
        if (_activeDraft != null && !list.any((d) => d.id == _activeDraft!.id)) {
          _activeDraft = null;
        }
      });
    }

    if (videoToLoad != null && notifier != null) {
      final videoDrafts = list.where((d) => d.videoStem == videoToLoad.stem || d.videoPath.contains(videoToLoad.stem)).toList();
      if (videoDrafts.isNotEmpty) {
        final draft = videoDrafts.first;
        if (mounted) setState(() => _activeDraft = draft);
        notifier.loadSnapshot(draft.snapshot, draftName: draft.name);
      } else {
        if (mounted) setState(() => _activeDraft = null);
        notifier.loadSubtitlesFromPipeline(projectDir, videoToLoad.stem);
      }
    }
  }

  void _saveCurrentDraft(BuildContext context, String projectDir, VideoFile video, StudioSnapshot state, StudioToolMode mode) async {
    final c = context.colors;
    final t = context.text;
    final nameController = TextEditingController(text: _activeDraft?.name ?? 'Bản nháp ${_availableDrafts.length + 1}');
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: BorderSide(color: c.border),
        ),
        title: Row(
          children: [
            Icon(Icons.save_as_rounded, color: c.info, size: 20),
            const SizedBox(width: AppSpace.sm),
            Text('Lưu bản nháp studio', style: t.subtitle.copyWith(color: c.text)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppTextField(
              controller: nameController,
              autofocus: true,
              label: 'Đặt tên để phân biệt phiên bản biên tập này:',
              hint: 'Ví dụ: Bản TikTok 60s, Bản Sub tiếng Anh...',
            ),
          ],
        ),
        actions: [
          AppButton.ghost(
            label: 'Huỷ',
            onPressed: () => Navigator.pop(ctx, null),
          ),
          AppButton.primary(
            label: 'Lưu bản nháp',
            onPressed: () {
              final val = nameController.text.trim();
              Navigator.pop(ctx, val.isNotEmpty ? val : 'Bản nháp ${_availableDrafts.length + 1}');
            },
          ),
        ],
      ),
    );

    if (result != null && result.isNotEmpty) {
      final draftId = _activeDraft?.name == result
          ? _activeDraft!.id
          : 'draft_${DateTime.now().millisecondsSinceEpoch}';
      final draft = StudioDraft(
        id: draftId,
        name: result,
        videoPath: video.fullPath,
        videoStem: video.stem,
        updatedAt: DateTime.now(),
        toolMode: mode,
        snapshot: state,
      );
      final ok = await StudioDraftService.saveDraft(projectDir, draft);
      if (ok) {
        if (mounted) {
          setState(() => _activeDraft = draft);
        }
        await _refreshDrafts(projectDir);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Đã lưu bản nháp "$result" thành công!'),
              backgroundColor: c.success,
              duration: const Duration(seconds: 2),
            ),
          );
        }
      }
    }
  }

  void _showDraftsMenu(BuildContext context, String projectDir, VideoFile? currentVideo, StudioStateNotifier notifier) {
    final c = context.colors;
    final t = context.text;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Dialog(
          backgroundColor: c.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.card),
            side: BorderSide(color: c.border, width: 1),
          ),
          child: Container(
            width: 640,
            constraints: const BoxConstraints(maxHeight: 520),
            padding: const EdgeInsets.all(AppSpace.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.folder_copy_outlined, color: c.accentText, size: 20),
                    const SizedBox(width: AppSpace.sm),
                    Text(
                      'Quản lý bản nháp dự án (${_availableDrafts.length})',
                      style: t.title.copyWith(color: c.text),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: Icon(Icons.close, size: 18, color: c.textSecondary),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                Divider(color: c.border, height: 20),
                if (_availableDrafts.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(AppSpace.xl),
                    alignment: Alignment.center,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.inventory_2_outlined, size: 42, color: c.textMuted),
                        const SizedBox(height: AppSpace.sm),
                        Text('Chưa có bản nháp nào được lưu trong dự án này.', style: t.body.copyWith(color: c.textSecondary)),
                        const SizedBox(height: AppSpace.xs),
                        Text('Bấm "Lưu nháp" ở thanh trên cùng để lưu lại cấu hình các layer hiện tại.', style: t.label.copyWith(color: c.textMuted)),
                      ],
                    ),
                  )
                else
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: _availableDrafts.length,
                      separatorBuilder: (_, __) => const SizedBox(height: AppSpace.sm),
                      itemBuilder: (context, idx) {
                        final draft = _availableDrafts[idx];
                        final isCurrent = _activeDraft?.id == draft.id;
                        final dateStr = '${draft.updatedAt.hour.toString().padLeft(2, '0')}:${draft.updatedAt.minute.toString().padLeft(2, '0')} • ${draft.updatedAt.day}/${draft.updatedAt.month}/${draft.updatedAt.year}';
                        final videoName = draft.videoPath.isNotEmpty ? p.basename(draft.videoPath) : draft.videoStem;

                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: AppSpace.sm),
                          decoration: BoxDecoration(
                            color: isCurrent ? c.surfaceRaised : c.inset,
                            borderRadius: BorderRadius.circular(AppRadius.control),
                            border: Border.all(
                              color: isCurrent ? c.accent : c.border,
                              width: isCurrent ? 1.5 : 1.0,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                isCurrent ? Icons.check_circle_rounded : Icons.description_outlined,
                                color: isCurrent ? c.accentText : c.info,
                                size: 22,
                              ),
                              const SizedBox(width: AppSpace.md),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          draft.name,
                                          style: t.bodyStrong.copyWith(
                                            color: isCurrent ? c.accentText : c.text,
                                          ),
                                        ),
                                        const SizedBox(width: AppSpace.sm),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
                                          decoration: BoxDecoration(
                                            color: c.info.tint(),
                                            borderRadius: BorderRadius.circular(AppRadius.chip),
                                          ),
                                          child: Text(
                                            draft.toolMode.name.toUpperCase(),
                                            style: t.caption.copyWith(color: c.info, fontWeight: FontWeight.w600),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: AppSpace.xs),
                                    Text(
                                      '🎬 Video: $videoName',
                                      style: t.label.copyWith(color: c.textSecondary),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: AppSpace.xxs),
                                    Text(
                                      '🕒 $dateStr  •  🖼️ ${draft.overlayCount} ảnh  •  🎵 ${draft.audioCount} nhạc/sfx  •  📝 ${draft.subtitleCount} sub',
                                      style: t.caption.copyWith(color: c.textMuted),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: AppSpace.sm),
                              AppButton(
                                variant: isCurrent ? AppButtonVariant.primary : AppButtonVariant.secondary,
                                label: isCurrent ? 'Đang mở' : 'Mở bản này',
                                onPressed: isCurrent
                                    ? null
                                    : () async {
                                        if (draft.videoPath.isNotEmpty && File(draft.videoPath).existsSync()) {
                                          final fileObj = File(draft.videoPath);
                                          final stat = fileObj.statSync();
                                          final bname = p.basename(draft.videoPath);
                                          VideoCategory cat = VideoCategory.src;
                                          if (draft.videoPath.contains('/cut/')) {
                                            cat = VideoCategory.cut;
                                          } else if (draft.videoPath.contains('/merge/')) {
                                            cat = VideoCategory.merge;
                                          } else if (draft.videoPath.contains('/output/')) {
                                            cat = VideoCategory.output;
                                          }

                                          final targetVideo = VideoFile(
                                            name: bname,
                                            basename: bname,
                                            relPath: draft.videoPath,
                                            fullPath: draft.videoPath,
                                            sizeBytes: stat.size,
                                            mtime: stat.modified.millisecondsSinceEpoch / 1000.0,
                                            category: cat,
                                          );
                                          ref.read(selectedVideoProvider.notifier).state = targetVideo;
                                          _videoPlayerKey.currentState?.loadVideo(targetVideo.fullPath);
                                        }

                                        setState(() => _activeDraft = draft);
                                        notifier.loadSnapshot(draft.snapshot, draftName: draft.name);
                                        ref.read(studioToolModeProvider.notifier).state = draft.toolMode;
                                        Navigator.pop(ctx);

                                        if (context.mounted) {
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            SnackBar(
                                              content: Text('Đã nạp bản nháp "${draft.name}" thành công!'),
                                              backgroundColor: c.success,
                                              duration: const Duration(seconds: 2),
                                            ),
                                          );
                                        }
                                      },
                              ),
                              const SizedBox(width: AppSpace.xs),
                              IconButton(
                                icon: Icon(Icons.delete_outline, size: 18, color: c.danger),
                                tooltip: 'Xoá bản nháp',
                                onPressed: () async {
                                  final ok = await StudioDraftService.deleteDraft(projectDir, draft.videoStem, draft.id);
                                  if (ok) {
                                    await _refreshDrafts(projectDir);
                                    setModalState(() {});
                                  }
                                },
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                const SizedBox(height: AppSpace.md),
                AppButton.secondary(
                  icon: Icons.add_rounded,
                  label: 'Tạo bản nháp mới từ đầu (Trống)',
                  width: double.infinity,
                  height: AppSize.form,
                  onPressed: () {
                    setState(() => _activeDraft = null);
                    notifier.resetToEmpty();
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Đã tạo bản nháp mới (Trống)!'), duration: Duration(seconds: 1)),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<double> _getMergeOffsets(List<MergeItem> playlist) {
    final offsets = <double>[];
    double acc = 0.0;
    for (final item in playlist) {
      offsets.add(acc);
      acc += (item.duration > 0 ? item.duration : 10.0);
    }
    return offsets;
  }

  double _getMergeTotalDuration(List<MergeItem> playlist) {
    if (playlist.isEmpty) return 10.0;
    return playlist.fold<double>(0.0, (acc, item) => acc + (item.duration > 0 ? item.duration : 10.0));
  }

  void _handlePositionChanged(double sec, StudioToolMode mode, StudioSnapshot state) {
    if (mode == StudioToolMode.merge && state.mergePlaylist.isNotEmpty) {
      final safeIdx = _activeMergeIndex.clamp(0, state.mergePlaylist.length - 1);
      final offsets = _getMergeOffsets(state.mergePlaylist);
      final startOffset = safeIdx < offsets.length ? offsets[safeIdx] : 0.0;
      final globalSec = startOffset + sec;
      setState(() => _currentTime = globalSec);
      return;
    }

    final speed = (state.videoSpeed > 0) ? state.videoSpeed : 1.0;
    final timelineSec = sec / speed;
    setState(() => _currentTime = timelineSec);

    if (mode == StudioToolMode.composite) {
      _audioSyncPlayer.updateTracks(state.audioTracks);
      _audioSyncPlayer.updateClips(state.audioClips);
      _audioSyncPlayer.updateMixState(state.mixState);
      _audioSyncPlayer.syncPosition(timelineSec, _isVideoPlaying);
    } else {
      _audioSyncPlayer.pause();
    }

    if (mode == StudioToolMode.cut && state.cutSegments.isNotEmpty) {
      for (final cut in state.cutSegments) {
        if (sec >= cut.start && sec < cut.end) {
          if ((_lastAutoSeekSec - cut.end).abs() > 0.3) {
            _lastAutoSeekSec = cut.end;
            _videoPlayerKey.currentState?.seekTo(cut.end);
          }
          return;
        }
      }
    }
  }

  void _handleVideoCompleted(StudioToolMode mode, StudioSnapshot state) {
    if (mode == StudioToolMode.merge && state.mergePlaylist.isNotEmpty) {
      if (_activeMergeIndex + 1 < state.mergePlaylist.length) {
        setState(() {
          _activeMergeIndex++;
        });
        final nextItem = state.mergePlaylist[_activeMergeIndex];
        _videoPlayerKey.currentState?.loadVideo(nextItem.fullPath, autoPlay: true);
      } else {
        setState(() {
          _activeMergeIndex = 0;
          _currentTime = 0.0;
        });
        final firstItem = state.mergePlaylist[0];
        _videoPlayerKey.currentState?.loadVideo(firstItem.fullPath, autoPlay: false);
      }
    }
  }

  void _handleSeek(double targetSec, StudioToolMode mode, StudioSnapshot state) {
    if (mode == StudioToolMode.merge && state.mergePlaylist.isNotEmpty) {
      final offsets = _getMergeOffsets(state.mergePlaylist);
      int targetIdx = 0;
      for (int i = state.mergePlaylist.length - 1; i >= 0; i--) {
        if (targetSec >= offsets[i]) {
          targetIdx = i;
          break;
        }
      }
      final localSec = (targetSec - offsets[targetIdx]).clamp(0.0, state.mergePlaylist[targetIdx].duration);
      if (targetIdx != _activeMergeIndex) {
        setState(() {
          _activeMergeIndex = targetIdx;
          _currentTime = targetSec;
        });
        _videoPlayerKey.currentState?.loadVideo(
          state.mergePlaylist[targetIdx].fullPath,
          autoPlay: _isVideoPlaying,
          seekSeconds: localSec,
        );
      } else {
        setState(() => _currentTime = targetSec);
        _videoPlayerKey.currentState?.seekTo(localSec);
      }
      return;
    }

    final speed = (state.videoSpeed > 0) ? state.videoSpeed : 1.0;
    setState(() => _currentTime = targetSec);
    _videoPlayerKey.currentState?.seekTo(targetSec * speed);
    if (mode == StudioToolMode.composite) {
      _audioSyncPlayer.seek(targetSec);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selectedVideo = ref.watch(selectedVideoProvider);
    final toolMode = ref.watch(studioToolModeProvider);
    final studioState = ref.watch(studioStateProvider);
    final studioNotifier = ref.read(studioStateProvider.notifier);
    final projectsDir = ref.watch(projectsDirProvider);
    final activeProject = ref.watch(activeProjectProvider);
    final projectDir = activeProject != null ? '$projectsDir/$activeProject' : projectsDir;

    if (selectedVideo != null && selectedVideo.stem != _lastLoadedVideoStem) {
      _lastLoadedVideoStem = selectedVideo.stem;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _refreshDrafts(projectDir, videoToLoad: selectedVideo, notifier: studioNotifier);
      });
    }

    final currentStem = selectedVideo?.stem ?? '';
    if (currentStem != _lastAutoExportStem || toolMode != _lastAutoToolMode) {
      _lastAutoExportStem = currentStem;
      _lastAutoToolMode = toolMode;
      _exportFilenameController.text = _getDefaultExportFilename(toolMode, selectedVideo, studioState.mergePlaylist);
    }

    final c = context.colors;

    return StudioKeyboardHandler(
      onTogglePlay: () => _videoPlayerKey.currentState?.togglePlay(),
      onDeleteSelected: () => studioNotifier.deleteSelectedItem(),
      child: Scaffold(
        backgroundColor: c.bg,
        body: Column(
          children: [
            // ── 1. Top Bar Header Toolbar ───────────────────────────────────────────
            StudioHeaderToolbar(
              toolMode: toolMode,
              selectedVideo: selectedVideo,
              canUndo: studioNotifier.canUndo,
              canRedo: studioNotifier.canRedo,
              onUndo: () => studioNotifier.undo(),
              onRedo: () => studioNotifier.redo(),
              activeDraft: _activeDraft,
              availableDrafts: _availableDrafts,
              onSaveDraft: selectedVideo != null
                  ? () => _saveCurrentDraft(context, projectDir, selectedVideo, studioState, toolMode)
                  : null,
              onShowDraftsMenu: projectDir.isNotEmpty
                  ? () => _showDraftsMenu(context, projectDir, selectedVideo, studioNotifier)
                  : null,
              onClearSession: () => _showClearSessionDialog(context, toolMode, studioState),
              isProcessing: _isProcessing,
              exportProgress: _exportProgress,
              onExport: () => _executeMasterExport(selectedVideo, toolMode, studioState),
            ),

            // ── 2. Middle Body: Workspace & Lower Multitrack Timeline Canvas (Vertical Resizable) ──
            Expanded(
              child: ResizableCollapsiblePanel(
                side: PanelSide.bottom,
                initialHeight: 280.0,
                minHeight: 120.0,
                maxHeight: 560.0,
                collapseTooltip: 'Thu gọn Timeline',
                expandTooltip: 'Mở rộng Timeline',
                panel: MultitrackTimelineWidget(
                  duration: (toolMode == StudioToolMode.merge && studioState.mergePlaylist.isNotEmpty)
                      ? _getMergeTotalDuration(studioState.mergePlaylist)
                      : (_duration / (studioState.videoSpeed > 0 ? studioState.videoSpeed : 1.0)),
                  currentTime: _currentTime,
                  onSeek: (sec) => _handleSeek(sec, toolMode, studioState),
                ),
                child: ResizableCollapsiblePanel(
                  side: PanelSide.left,
                  initialWidth: 320,
                  minWidth: 240,
                  maxWidth: 480,
                  collapseTooltip: 'Thu gọn danh sách video',
                  expandTooltip: 'Mở danh sách video',
                  panel: StudioSidebarWidget(
                    width: double.infinity,
                    onCollapse: () {},
                    currentTime: _currentTime,
                    duration: (toolMode == StudioToolMode.merge && studioState.mergePlaylist.isNotEmpty)
                        ? _getMergeTotalDuration(studioState.mergePlaylist)
                        : (_duration / (studioState.videoSpeed > 0 ? studioState.videoSpeed : 1.0)),
                  ),
                  child: ResizableCollapsiblePanel(
                    side: PanelSide.right,
                    initialWidth: 400,
                    minWidth: 280,
                    maxWidth: 650,
                    collapseTooltip: 'Thu gọn thuộc tính studio',
                    expandTooltip: 'Mở thuộc tính studio',
                    panel: StudioPropertiesPanel(
                      state: studioState,
                      notifier: studioNotifier,
                      video: selectedVideo,
                      toolMode: toolMode,
                      duration: _duration,
                      currentTime: _currentTime,
                      onReloadPipeline: selectedVideo != null
                          ? () {
                              final ok = studioNotifier.loadSubtitlesFromPipeline(projectDir, selectedVideo.stem);
                              final count = ref.read(studioStateProvider).subtitles.length;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(ok
                                      ? 'Đã nạp $count phụ đề từ Bước 8c Pipeline!'
                                      : 'Không tìm thấy file phụ đề bước 8c cho video này.'),
                                  duration: const Duration(seconds: 2),
                                ),
                              );
                            }
                          : null,
                      exportFilenameController: _exportFilenameController,
                      exportResolution: _exportResolution,
                      exportFps: _exportFps,
                      exportRatio: _exportRatio,
                      exportBitrate: _exportBitrate,
                      onResolutionChanged: (val) => setState(() => _exportResolution = val),
                      onFpsChanged: (val) => setState(() => _exportFps = val),
                      onRatioChanged: (val) => setState(() => _exportRatio = val),
                      onBitrateChanged: (val) => setState(() => _exportBitrate = val),
                      onResetDefaultFilename: () {
                        _exportFilenameController.text = _getDefaultExportFilename(toolMode, selectedVideo, studioState.mergePlaylist);
                      },
                      onSpeedChanged: (speed) {
                        studioNotifier.setVideoSpeed(speed);
                        _videoPlayerKey.currentState?.setPlaybackRate(speed);
                      },
                      onSeek: (sec) => _handleSeek(sec, toolMode, studioState),
                    ),
                    child: ResizableCollapsiblePanel(
                      side: PanelSide.right,
                      initialWidth: 230,
                      minWidth: 180,
                      maxWidth: 380,
                      collapseTooltip: 'Thu gọn công cụ studio',
                      expandTooltip: 'Mở rộng công cụ studio',
                      panel: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: c.surface,
                          border: Border(
                            bottom: BorderSide(color: c.border),
                          ),
                        ),
                        child: StudioToolsPanel(
                          mode: toolMode,
                          state: studioState,
                          notifier: studioNotifier,
                          duration: _duration,
                          currentTime: _currentTime,
                          overwriteOriginalCut: _overwriteOriginalCut,
                          onOverwriteOriginalCutChanged: (v) => setState(() => _overwriteOriginalCut = v),
                        ),
                      ),
                      child: Container(
                        decoration: BoxDecoration(
                          color: c.canvasBg,
                          border: Border(
                            bottom: BorderSide(color: c.border),
                          ),
                        ),
                        child: (selectedVideo != null || (toolMode == StudioToolMode.merge && studioState.mergePlaylist.isNotEmpty))
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (toolMode == StudioToolMode.composite)
                                    VideoGizmoToolbar(
                                      onLayerSelected: (layer) {
                                        switch (layer) {
                                          case FrameLayerType.inpaint:
                                            ref.read(activeStudioGizmoLayerProvider.notifier).state = StudioGizmoLayer.inpaint;
                                            if (!studioState.inpaintConfig.enabled) {
                                              studioNotifier.updateInpaintConfig(enabled: true);
                                            }
                                            break;
                                          case FrameLayerType.primarySub:
                                            ref.read(activeStudioGizmoLayerProvider.notifier).state = StudioGizmoLayer.primarySub;
                                            if (!studioState.subStyle.showMainSub) {
                                              studioNotifier.updateSubStyle(studioState.subStyle.copyWith(showMainSub: true));
                                            }
                                            break;
                                          case FrameLayerType.secondarySub:
                                            ref.read(activeStudioGizmoLayerProvider.notifier).state = StudioGizmoLayer.secondarySub;
                                            if (!studioState.subStyle.showSubSub) {
                                              studioNotifier.updateSubStyle(studioState.subStyle.copyWith(showSubSub: true));
                                            }
                                            break;
                                          case FrameLayerType.watermark:
                                            ref.read(activeStudioGizmoLayerProvider.notifier).state = StudioGizmoLayer.watermark;
                                            if (!studioState.inpaintConfig.watermarkEnabled) {
                                              studioNotifier.updateInpaintConfig(watermarkEnabled: true);
                                            }
                                            break;
                                        }
                                      },
                                      onResetLayer: (layer) {
                                        switch (layer) {
                                          case FrameLayerType.inpaint:
                                            studioNotifier.updateInpaintRegion(const [0.72, 0.05, 0.88, 0.95]);
                                            break;
                                          case FrameLayerType.primarySub:
                                            studioNotifier.updateSubtitleRegion(const [0.76, 0.05, 0.86, 0.95]);
                                            break;
                                          case FrameLayerType.secondarySub:
                                            studioNotifier.updateSubtitleSecondaryRegion(const [0.87, 0.05, 0.95, 0.95]);
                                            break;
                                          case FrameLayerType.watermark:
                                            studioNotifier.updateWatermarkRegion(const [0.02, 0.85, 0.05, 0.95]);
                                            break;
                                        }
                                      },
                                      trailing: AppButton(
                                        label: '+ Che Mờ',
                                        icon: Icons.blur_on,
                                        height: 24,
                                        fontSize: 10,
                                        variant: AppButtonVariant.danger,
                                        onPressed: () {
                                          final start = _currentTime.clamp(0.0, _duration - 2.0);
                                          final end = (start + 5.0).clamp(start + 0.5, _duration);
                                          studioNotifier.addInpaintClip(
                                            start: start,
                                            end: end,
                                          );
                                        },
                                      ),
                                    ),
                                  Expanded(
                                    child: VideoPlayerWidget(
                                      key: _videoPlayerKey,
                                      showDefaultGizmoOverlay: false,
                                      videoPath: (toolMode == StudioToolMode.merge && studioState.mergePlaylist.isNotEmpty)
                                          ? studioState.mergePlaylist[_activeMergeIndex.clamp(0, studioState.mergePlaylist.length - 1)].fullPath
                                          : (selectedVideo?.fullPath ?? ''),
                                      volume: studioState.mixState.origVolume.toDouble(),
                                      isMuted: studioState.mixState.origMuted,
                                      playbackRate: studioState.videoSpeed,
                                      onPositionChanged: (sec) => _handlePositionChanged(sec, toolMode, studioState),
                                      onDurationChanged: (dur) {
                                        if (toolMode != StudioToolMode.merge) {
                                          setState(() => _duration = dur);
                                        }
                                      },
                                      onPlayingChanged: (playing) {
                                        setState(() => _isVideoPlaying = playing);
                                        if (toolMode == StudioToolMode.composite) {
                                          _audioSyncPlayer.syncPosition(_currentTime, playing);
                                        }
                                      },
                                      onCompleted: () => _handleVideoCompleted(toolMode, studioState),
                                      overlayWidget: StudioCanvasOverlay(
                                        currentSeconds: _currentTime,
                                        isPlaying: _isVideoPlaying,
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            : Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.movie_filter_outlined, size: 36, color: c.textMuted),
                                    const SizedBox(height: 8),
                                    Text('Chưa có video nào được chọn', style: context.text.bodyStrong.copyWith(color: c.textSecondary)),
                                    const SizedBox(height: AppSpace.xs),
                                    Text('Chọn một video từ sidebar bên trái để bắt đầu', style: context.text.label.copyWith(color: c.textMuted)),
                                  ],
                                ),
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // ── 4. Audio Mixer Footer Bar (Auto-hidden in MERGE mode) ───────
            if (toolMode != StudioToolMode.merge)
              StudioAudioMixerBar(
                state: studioState,
                notifier: studioNotifier,
                onVideoVolumeChanged: (vol, isMuted) {
                  _videoPlayerKey.currentState?.setVolume(isMuted ? 0.0 : vol.toDouble());
                },
              ),
          ],
        ),
      ),
    );
  }

  void _executeMasterExport(VideoFile? video, StudioToolMode mode, StudioSnapshot state) async {
    final license = ref.read(licenseInfoProvider);
    if (!license.isValid) {
      LicenseDialog.show(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('⚠️ Vui lòng kích hoạt bản quyền hoặc đăng ký nhận 7 ngày dùng thử miễn phí để xuất video!'),
          backgroundColor: context.colors.warning,
        ),
      );
      return;
    }

    final projectsDir = ref.read(projectsDirProvider);
    final activeProject = ref.read(activeProjectProvider);
    final projectDir = activeProject != null ? '$projectsDir/$activeProject' : projectsDir;

    if (mode == StudioToolMode.cut && video != null) {
      _executeCutAndExport(video, state, projectDir);
    } else if (mode == StudioToolMode.split && video != null) {
      _executeSplitAndExport(video, state, projectDir);
    } else if (mode == StudioToolMode.merge) {
      _executeMergeAndExport(state, projectDir);
    } else if (mode == StudioToolMode.composite && video != null) {
      _executeCompositeExport(video, state, projectDir);
    }
  }

  void _executeCutAndExport(VideoFile video, StudioSnapshot state, String projectDir) async {
    if (state.cutSegments.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Vui lòng thêm ít nhất 1 đoạn rác vào danh sách cắt.')));
      return;
    }
    setState(() => _isProcessing = true);
    final res = await StudioExportService.exportCutVideo(
      video: video,
      cutSegments: state.cutSegments,
      projectDir: projectDir,
      overwriteOriginal: _overwriteOriginalCut,
      videoBitrate: _exportBitrate,
      fps: _exportFps,
    );
    setState(() => _isProcessing = false);

    if (res.success) {
      ref.invalidate(projectVideosProvider);
      if (mounted) {
        _showExportSuccessDialog(
          context,
          _overwriteOriginalCut ? 'Cắt & Ghi đè file gốc hoàn tất!' : 'Cắt video thành công (Lưu vào cut/)!',
          res.outputPath ?? video.fullPath,
        );
      }
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Lỗi cắt video: ${res.output}')));
      }
    }
  }

  void _executeSplitAndExport(VideoFile video, StudioSnapshot state, String projectDir) async {
    if (state.splitSegments.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Vui lòng tạo ít nhất 1 điểm chia clip trước khi xuất.')));
      return;
    }
    setState(() => _isProcessing = true);
    final res = await StudioExportService.exportSplitSegments(
      video: video,
      splitSegments: state.splitSegments,
      projectDir: projectDir,
      videoBitrate: _exportBitrate,
      fps: _exportFps,
    );
    setState(() => _isProcessing = false);

    if (res.success) {
      ref.invalidate(projectVideosProvider);
      if (mounted) {
        _showExportSuccessDialog(
          context,
          'Đã chia thành ${state.splitSegments.length} clip (Lưu vào cut/)!',
          res.outputPath ?? projectDir,
        );
      }
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Lỗi chia video: ${res.output}')));
      }
    }
  }

  void _executeMergeAndExport(StudioSnapshot state, String projectDir) async {
    if (state.mergePlaylist.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Cần ít nhất 2 video trong danh sách để ghép.')));
      return;
    }

    setState(() => _isProcessing = true);
    final customName = _exportFilenameController.text.trim();
    final res = await StudioExportService.exportMergeVideo(
      mergePlaylist: state.mergePlaylist,
      projectDir: projectDir,
      customFilename: customName.isNotEmpty ? customName : null,
      videoBitrate: _exportBitrate,
      fps: _exportFps,
      resolution: _exportResolution,
      ratio: _exportRatio,
    );
    setState(() => _isProcessing = false);

    if (res.success) {
      ref.invalidate(projectVideosProvider);
      if (mounted) {
        _showExportSuccessDialog(
          context,
          'Ghép & Xuất video thành công (Lưu vào merge/)!',
          res.outputPath ?? projectDir,
        );
      }
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Lỗi ghép video: ${res.output}')));
      }
    }
  }

  void _executeCompositeExport(VideoFile video, StudioSnapshot state, String projectDir) async {
    setState(() {
      _isProcessing = true;
      _exportProgress = 0.0;
    });
    final customName = _exportFilenameController.text.trim();
    final canvasSize = StudioCanvasOverlay.lastCanvasSize;
    final res = await StudioExportService.exportCompositeVideo(
      video: video,
      state: state,
      projectDir: projectDir,
      customFilename: customName.isNotEmpty ? customName : null,
      videoSpeed: state.videoSpeed,
      videoBitrate: _exportBitrate,
      fps: _exportFps,
      resolution: _exportResolution,
      ratio: _exportRatio,
      canvasWidth: canvasSize.width,
      canvasHeight: canvasSize.height,
      onProgress: (pct) {
        if (mounted) setState(() => _exportProgress = pct / 100.0);
      },
    );
    setState(() {
      _isProcessing = false;
      _exportProgress = 0.0;
    });

    if (res.success && res.outputPath != null) {
      ref.invalidate(projectVideosProvider);
      if (mounted) {
        _showExportSuccessDialog(
          context,
          'Render bản phối đa lớp hoàn tất!',
          res.outputPath!,
        );
      }
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Lỗi render đa lớp: ${res.output}')));
      }
    }
  }

  Future<void> _clearStudioSession(StudioToolMode toolMode) async {
    final notifier = ref.read(studioStateProvider.notifier);
    notifier.clearAllSession();
    ref.read(selectedVideoProvider.notifier).state = null;
    ref.read(isGizmoActiveProvider.notifier).state = false;
    ref.read(activeStudioGizmoLayerProvider.notifier).state = StudioGizmoLayer.none;
    _audioSyncPlayer.clearSession();
    await ThumbnailService.instance.clearSessionCache();

    if (mounted) {
      setState(() {
        _activeDraft = null;
        _lastLoadedVideoStem = '';
        _lastAutoExportStem = '';
        _currentTime = 0.0;
        _duration = 100.0;
        _isVideoPlaying = false;
        _activeMergeIndex = 0;
        _lastAutoSeekSec = -1.0;
        _exportFilenameController.text = _getDefaultExportFilename(toolMode, null, const []);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Đã xoá toàn bộ tài nguyên trên Timeline và xoá cache session!'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  void _showClearSessionDialog(BuildContext context, StudioToolMode toolMode, StudioSnapshot state) {
    final c = context.colors;
    final t = context.text;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: BorderSide(color: c.border),
        ),
        title: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: c.danger, size: 20),
            const SizedBox(width: AppSpace.sm),
            Text('Làm mới toàn bộ Timeline & Session?',
                style: t.subtitle.copyWith(color: c.text)),
          ],
        ),
        content: Text(
          'Xác nhận xoá toàn bộ tài nguyên trên Timeline (video, lớp phủ, âm thanh, phụ đề, điểm cắt/ghép) và xoá sạch cache session hiện tại?',
          style: t.body.copyWith(color: c.textSecondary),
        ),
        actions: [
          AppButton.ghost(
            label: 'Hủy',
            onPressed: () => Navigator.pop(ctx),
          ),
          AppButton.danger(
            label: 'Xoá & Làm mới',
            onPressed: () {
              Navigator.pop(ctx);
              _clearStudioSession(toolMode);
            },
          ),
        ],
      ),
    );
  }

  void _showExportSuccessDialog(BuildContext context, String title, String targetPath) {
    final c = context.colors;
    final t = context.text;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: BorderSide(color: c.border),
        ),
        title: Row(
          children: [
            Icon(Icons.check_circle_rounded, color: c.success, size: 20),
            const SizedBox(width: AppSpace.sm),
            Text(title, style: t.subtitle.copyWith(color: c.text)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Tệp video đã được lưu và cập nhật vào thư mục dự án:', style: t.body.copyWith(color: c.textSecondary)),
            const SizedBox(height: AppSpace.sm),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpace.sm),
              decoration: BoxDecoration(
                color: c.inset,
                borderRadius: BorderRadius.circular(AppRadius.control),
                border: Border.all(color: c.border),
              ),
              child: SelectableText(
                targetPath,
                style: t.mono(size: 11, color: c.info),
              ),
            ),
          ],
        ),
        actions: [
          AppButton.ghost(
            icon: Icons.folder_open,
            label: 'Mở thư mục chứa',
            onPressed: () {
              AppPathUtils.openLocalFolder(targetPath);
            },
          ),
          AppButton.success(
            icon: Icons.play_circle_fill_rounded,
            label: 'Xem video ngay',
            onPressed: () {
              if (Platform.isMacOS) {
                Process.run('open', [targetPath]);
              } else if (Platform.isWindows) {
                Process.run('cmd', ['/c', 'start', '', targetPath]);
              } else {
                Process.run('xdg-open', [targetPath]);
              }
            },
          ),
          AppButton.secondary(
            label: 'Đóng',
            onPressed: () => Navigator.pop(ctx),
          ),
        ],
      ),
    );
  }
}
