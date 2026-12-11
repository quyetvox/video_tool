import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import '../core/providers.dart';
import '../core/asset_library_service.dart';
import '../core/studio_state_notifier.dart';
import '../core/thumbnail_service.dart';
import '../core/library_filter_state.dart';
import '../models/studio_asset.dart';
import '../models/studio_state.dart';
import '../models/video_file.dart';
import '../theme/app_palette.dart';
import '../theme/tokens.dart';
import '../utils/app_path_utils.dart';
import '../utils/time_format_utils.dart';
import 'app_kit.dart';
import 'library_filter_bar.dart';
import 'video_thumbnail_widget.dart';

enum AudioFilter { all, music, sfx }

class StudioSidebarWidget extends ConsumerStatefulWidget {
  final double width;
  final VoidCallback? onCollapse;
  final double currentTime;
  final double duration;

  const StudioSidebarWidget({
    super.key,
    this.width = 240,
    this.onCollapse,
    this.currentTime = 0.0,
    this.duration = 60.0,
  });

  @override
  ConsumerState<StudioSidebarWidget> createState() => _StudioSidebarWidgetState();
}

class _StudioSidebarWidgetState extends ConsumerState<StudioSidebarWidget> {
  int _activeTab = 0; // 0: Videos, 1: Âm thanh, 2: Lớp phủ
  String _searchQuery = '';
  AudioFilter _audioFilter = AudioFilter.all;

  @override
  Widget build(BuildContext context) {
    final toolMode = ref.watch(studioToolModeProvider);
    final isMergeMode = toolMode == StudioToolMode.merge;
    final c = context.colors;

    return Container(
      width: widget.width,
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(
          right: BorderSide(color: c.border, width: 1),
        ),
      ),
      child: Column(
        children: [
          // 1. Sidebar Header with 3 Tab Icons (AppSegmentButton)
          Container(
            height: AppSize.bar,
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xs),
            decoration: BoxDecoration(
              color: c.inset,
              border: Border(bottom: BorderSide(color: c.border)),
            ),
            child: Row(
              children: [
                AppSegmentButton(
                  icon: Icons.video_library_outlined,
                  label: 'Videos',
                  isSelected: _activeTab == 0,
                  onTap: () => setState(() {
                    _activeTab = 0;
                    _searchQuery = '';
                  }),
                ),
                const SizedBox(width: AppSpace.xxs),
                AppSegmentButton(
                  icon: Icons.music_note_outlined,
                  label: 'Âm thanh',
                  isSelected: _activeTab == 1,
                  activeColor: c.success,
                  onTap: () => setState(() {
                    _activeTab = 1;
                    _searchQuery = '';
                  }),
                ),
                const SizedBox(width: AppSpace.xxs),
                AppSegmentButton(
                  icon: Icons.image_outlined,
                  label: 'Lớp phủ',
                  isSelected: _activeTab == 2,
                  activeColor: c.accent,
                  onTap: () => setState(() {
                    _activeTab = 2;
                    _searchQuery = '';
                  }),
                ),
                if (widget.onCollapse != null) ...[
                  const Spacer(),
                  AppIconButton(
                    icon: Icons.chevron_left_outlined,
                    size: 16,
                    color: c.textSecondary,
                    tooltip: 'Thu gọn sidebar',
                    onPressed: widget.onCollapse,
                  ),
                ],
              ],
            ),
          ),

          // 2 & 3. Unified Filter Bar (Tab 0) or Search + Audio Chips (Tab 1, 2)
          if (_activeTab == 0)
            const LibraryFilterBar(
              compact: true,
              showSearch: true,
              padding: EdgeInsets.fromLTRB(AppSpace.sm, AppSpace.sm, AppSpace.sm, AppSpace.xs),
            )
          else ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpace.sm, AppSpace.sm, AppSpace.sm, AppSpace.xs),
              child: AppSearchField(
                key: ValueKey('studio_sidebar_search_$_activeTab'),
                hint: _getSearchHint(),
                height: AppSize.control,
                onChanged: (val) => setState(() => _searchQuery = val.trim().toLowerCase()),
                onClear: () => setState(() => _searchQuery = ''),
              ),
            ),
            if (_activeTab == 1) _buildAudioFilterChips(),
          ],

          // 4. Main Content List
          Expanded(
            child: _activeTab == 0
                ? _buildVideosList(isMergeMode)
                : (_activeTab == 1
                    ? _buildAudioAssetsList()
                    : _buildAssetsList(AssetType.overlay)),
          ),

          // 5. Import Button Footer (Tab 1, 2) using AppActionButton
          if (_activeTab > 0)
            Container(
              padding: const EdgeInsets.all(AppSpace.sm),
              decoration: BoxDecoration(
                color: c.inset,
                border: Border(top: BorderSide(color: c.border)),
              ),
              child: AppActionButton(
                icon: Icons.add_circle_outline,
                label: '+ Thêm ${_getTabName(_activeTab)} từ máy',
                color: c.accent,
                isFullWidth: true,
                onPressed: () => _handleImportAsset(_getAssetTypeForTab(_activeTab)),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildAudioFilterChips() {
    return Container(
      height: 24,
      margin: const EdgeInsets.fromLTRB(8, 2, 8, 4),
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          AppFilterChip(
            label: 'Tất cả',
            isSelected: _audioFilter == AudioFilter.all,
            onTap: () => setState(() => _audioFilter = AudioFilter.all),
          ),
          const SizedBox(width: 4),
          AppFilterChip(
            label: '🎵 Nhạc',
            isSelected: _audioFilter == AudioFilter.music,
            onTap: () => setState(() => _audioFilter = AudioFilter.music),
          ),
          const SizedBox(width: 4),
          AppFilterChip(
            label: '🔔 SFX',
            isSelected: _audioFilter == AudioFilter.sfx,
            onTap: () => setState(() => _audioFilter = AudioFilter.sfx),
          ),
        ],
      ),
    );
  }

  Widget _buildVideosList(bool isMergeMode) {
    final c = context.colors;
    final t = context.text;
    final videosAsync = ref.watch(projectVideosProvider);
    final selectedVideo = ref.watch(selectedVideoProvider);
    final filteredVideos = ref.watch(filteredProjectVideosProvider);

    return videosAsync.when(
      loading: () => Center(
        child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: c.accent)),
      ),
      error: (e, _) => Center(child: Text('Lỗi: $e', style: t.label.copyWith(color: c.danger))),
      data: (_) {
        final all = filteredVideos;

        if (all.isEmpty) {
          return Center(
            child: Text('Không có video phù hợp', style: t.label.copyWith(color: c.textMuted)),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xs),
          itemCount: all.length,
          itemBuilder: (ctx, idx) {
            final video = all[idx];
            final isCurrent = selectedVideo?.fullPath == video.fullPath;

            return Container(
              margin: const EdgeInsets.only(bottom: AppSpace.xs),
              decoration: BoxDecoration(
                color: isCurrent ? c.accent.tint() : c.inset,
                borderRadius: BorderRadius.circular(AppRadius.control),
                border: Border.all(
                  color: isCurrent ? c.accent : c.border,
                  width: 1,
                ),
              ),
              child: ListTile(
                dense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xxs),
                leading: SizedBox(
                  width: 54,
                  height: 34,
                  child: VideoThumbnailWidget(
                    videoPath: video.fullPath,
                    width: 54,
                    height: 34,
                    borderRadius: BorderRadius.circular(AppRadius.chip),
                  ),
                ),
                title: Text(
                  video.basename,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.label.copyWith(
                    color: isCurrent ? c.accentText : c.text,
                    fontWeight: isCurrent ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
                subtitle: Text(
                  '${video.displayFolder} • ${TimeFormatUtils.formatFileSize(video.sizeBytes)}',
                  style: t.caption.copyWith(color: c.textSecondary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: isMergeMode
                    ? IconButton(
                        icon: Icon(Icons.add_circle_outlined, size: 16, color: c.success),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        tooltip: 'Thêm vào danh sách ghép',
                        onPressed: () => _addVideoToMerge(video),
                      )
                    : (isCurrent
                        ? Icon(Icons.check_circle_outlined, size: 14, color: c.accentText)
                        : null),
                onTap: () {
                  if (isMergeMode) {
                    _addVideoToMerge(video);
                  } else {
                    ref.read(selectedVideoProvider.notifier).state = video;
                  }
                },
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildAudioAssetsList() {
    final assetsAsync = ref.watch(assetsLibraryProvider);
    final c = context.colors;
    final t = context.text;

    return assetsAsync.when(
      loading: () => Center(
        child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: c.accent)),
      ),
      error: (e, _) => Center(child: Text('Lỗi: $e', style: t.label.copyWith(color: c.danger))),
      data: (allAssets) {
        var filtered = allAssets.where((a) {
          if (a.type != AssetType.music && a.type != AssetType.sfx) return false;
          if (_audioFilter == AudioFilter.music) return a.type == AssetType.music;
          if (_audioFilter == AudioFilter.sfx) return a.type == AssetType.sfx;
          return true;
        }).toList();

        if (_searchQuery.isNotEmpty) {
          filtered = filtered.where((a) => a.name.toLowerCase().contains(_searchQuery)).toList();
        }

        if (filtered.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.audio_file_outlined,
                  size: 20,
                  color: c.textMuted,
                ),
                const SizedBox(height: AppSpace.xs),
                Text(
                  'Chưa có âm thanh',
                  style: t.label.copyWith(color: c.textSecondary),
                ),
                const SizedBox(height: AppSpace.xxs),
                Text(
                  'Bấm nút bên dưới để thêm file',
                  style: t.caption.copyWith(color: c.textMuted),
                ),
              ],
            ),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xs),
          itemCount: filtered.length,
          itemBuilder: (ctx, idx) {
            final asset = filtered[idx];
            final isMusic = asset.type == AssetType.music;
            return Container(
              margin: const EdgeInsets.only(bottom: AppSpace.xs),
              decoration: BoxDecoration(
                color: c.inset,
                borderRadius: BorderRadius.circular(AppRadius.control),
                border: Border.all(color: c.border, width: 1),
              ),
              child: ListTile(
                dense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: 0),
                leading: Container(
                  width: AppSize.compact,
                  height: AppSize.compact,
                  decoration: BoxDecoration(
                    color: c.surfaceRaised,
                    borderRadius: BorderRadius.circular(AppRadius.chip),
                  ),
                  child: Icon(
                    isMusic ? Icons.music_note_outlined : Icons.mic_outlined,
                    size: 14,
                    color: isMusic ? c.success : c.info,
                  ),
                ),
                title: Text(
                  asset.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.label.copyWith(color: c.text),
                ),
                subtitle: Text(
                  '${isMusic ? 'Nhạc' : 'SFX'} • ${TimeFormatUtils.formatFileSize(asset.sizeBytes)}',
                  style: t.caption.copyWith(color: c.textMuted),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppIconButton(
                      icon: Icons.add_circle_outline,
                      size: 16,
                      color: c.info,
                      tooltip: 'Chèn vào Timeline',
                      onPressed: () => _useAssetInTimeline(asset),
                    ),
                    const SizedBox(width: AppSpace.xs),
                    AppIconButton(
                      icon: Icons.delete_outline,
                      size: 16,
                      color: c.danger,
                      tooltip: 'Xoá khỏi kho',
                      onPressed: () => _confirmDeleteAsset(asset),
                    ),
                  ],
                ),
                onTap: () => _useAssetInTimeline(asset),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildAssetsList(AssetType type) {
    final assetsAsync = ref.watch(assetsLibraryProvider);
    final c = context.colors;
    final t = context.text;

    return assetsAsync.when(
      loading: () => Center(
        child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: c.accent)),
      ),
      error: (e, _) => Center(child: Text('Lỗi: $e', style: t.label.copyWith(color: c.danger))),
      data: (allAssets) {
        var filtered = allAssets.where((a) => a.type == type).toList();
        if (_searchQuery.isNotEmpty) {
          filtered = filtered.where((a) => a.name.toLowerCase().contains(_searchQuery)).toList();
        }

        if (filtered.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  type == AssetType.overlay ? Icons.image_not_supported_outlined : Icons.audio_file_outlined,
                  size: 20,
                  color: c.textMuted,
                ),
                const SizedBox(height: AppSpace.xs),
                Text(
                  'Chưa có ${_getTabName(_activeTab)}',
                  style: t.label.copyWith(color: c.textSecondary),
                ),
                const SizedBox(height: AppSpace.xxs),
                Text(
                  'Bấm nút bên dưới để thêm file',
                  style: t.caption.copyWith(color: c.textMuted),
                ),
              ],
            ),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xs),
          itemCount: filtered.length,
          itemBuilder: (ctx, idx) {
            final asset = filtered[idx];
            return Container(
              margin: const EdgeInsets.only(bottom: AppSpace.xs),
              decoration: BoxDecoration(
                color: c.inset,
                borderRadius: BorderRadius.circular(AppRadius.control),
                border: Border.all(color: c.border, width: 1),
              ),
              child: ListTile(
                dense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: 0),
                leading: Container(
                  width: AppSize.compact,
                  height: AppSize.compact,
                  decoration: BoxDecoration(
                    color: c.surfaceRaised,
                    borderRadius: BorderRadius.circular(AppRadius.chip),
                  ),
                  child: Icon(
                    type == AssetType.overlay
                        ? Icons.image_outlined
                        : (type == AssetType.music ? Icons.music_note_outlined : Icons.mic_outlined),
                    size: 14,
                    color: type == AssetType.music ? c.success : c.info,
                  ),
                ),
                title: Text(
                  asset.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.label.copyWith(color: c.text),
                ),
                subtitle: Text(
                  TimeFormatUtils.formatFileSize(asset.sizeBytes),
                  style: t.caption.copyWith(color: c.textMuted),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppIconButton(
                      icon: Icons.add_circle_outline,
                      size: 16,
                      color: c.info,
                      tooltip: 'Chèn vào Timeline',
                      onPressed: () => _useAssetInTimeline(asset),
                    ),
                    const SizedBox(width: AppSpace.xs),
                    AppIconButton(
                      icon: Icons.delete_outline,
                      size: 16,
                      color: c.danger,
                      tooltip: 'Xoá khỏi kho',
                      onPressed: () => _confirmDeleteAsset(asset),
                    ),
                  ],
                ),
                onTap: () => _useAssetInTimeline(asset),
              ),
            );
          },
        );
      },
    );
  }

  void _confirmDeleteAsset(StudioAsset asset) {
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
        title: Text('Xác nhận xoá tệp', style: t.subtitle),
        content: Text(
          'Bạn có chắc muốn xoá "${asset.name}" khỏi kho tài nguyên không?',
          style: t.body.copyWith(color: c.textSecondary),
        ),
        actions: [
          AppButton.ghost(
            label: 'Huỷ',
            onPressed: () => Navigator.pop(ctx),
          ),
          const SizedBox(width: AppSpace.xs),
          AppButton.danger(
            label: 'Xoá tệp',
            onPressed: () async {
              Navigator.pop(ctx);
              await AssetLibraryService.deleteAsset(asset);
              ref.read(assetsRefreshProvider.notifier).state++;
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Đã xoá "${asset.name}" khỏi kho tài nguyên')),
                );
              }
            },
          ),
        ],
      ),
    );
  }

  void _addVideoToMerge(VideoFile video) async {
    final dur = await ThumbnailService.instance.probeVideoDuration(video.fullPath);
    final item = MergeItem(
      id: 'merge_${video.stem}_${DateTime.now().millisecondsSinceEpoch}',
      name: video.basename,
      fullPath: video.fullPath,
      sizeBytes: video.sizeBytes,
      duration: dur > 0 ? dur : 10.0,
    );
    ref.read(studioStateProvider.notifier).addMergeItem(item);
  }

  void _useAssetInTimeline(StudioAsset asset) {
    final notifier = ref.read(studioStateProvider.notifier);
    final studioState = ref.read(studioStateProvider);
    final effectiveDuration = widget.duration > 0 ? widget.duration : 60.0;
    final start = widget.currentTime.clamp(0.0, (effectiveDuration - 1.0).clamp(0.0, effectiveDuration)).toDouble();

    if (asset.type == AssetType.music || asset.type == AssetType.sfx) {
      String targetTrackId;
      final selected = studioState.selectedTrackId;
      if (selected != null && studioState.audioTracks.any((t) => t.id == selected)) {
        targetTrackId = selected;
      } else if (studioState.audioTracks.isNotEmpty) {
        targetTrackId = studioState.audioTracks.first.id;
      } else {
        targetTrackId = 'track-au-${DateTime.now().millisecondsSinceEpoch}';
      }

      final dur = asset.duration?.inSeconds.toDouble() ?? (asset.type == AssetType.music ? 30.0 : 5.0);
      final end = (start + dur).clamp(start + 0.5, effectiveDuration).toDouble();

      notifier.addAudioClip(AudioClip(
        id: 'aud_${DateTime.now().millisecondsSinceEpoch}',
        trackId: targetTrackId,
        name: asset.name,
        fullPath: asset.path,
        start: start,
        end: end,
        volume: 100,
      ));
    } else if (asset.type == AssetType.overlay) {
      String targetTrackId;
      final selected = studioState.selectedTrackId;
      if (selected != null && studioState.overlayTracks.any((t) => t.id == selected)) {
        targetTrackId = selected;
      } else if (studioState.overlayTracks.isNotEmpty) {
        targetTrackId = studioState.overlayTracks.first.id;
      } else {
        targetTrackId = 'track-ov-${DateTime.now().millisecondsSinceEpoch}';
      }

      final end = (start + 10.0).clamp(start + 0.5, effectiveDuration).toDouble();

      notifier.addOverlayClip(OverlayClip(
        id: 'ov_${DateTime.now().millisecondsSinceEpoch}',
        trackId: targetTrackId,
        name: asset.name,
        imagePath: asset.path,
        start: start,
        end: end,
        x: 10,
        y: 10,
        width: 25,
        height: 25,
        opacity: 1.0,
      ));
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Đã chèn "${asset.name}" vào Timeline'),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  Future<void> _handleImportAsset(AssetType type) async {
    List<String> allowedExts;
    FileType fileType;
    if (type == AssetType.overlay) {
      fileType = FileType.custom;
      allowedExts = ['png', 'jpg', 'jpeg', 'webp'];
    } else {
      fileType = FileType.custom;
      allowedExts = ['mp3', 'wav', 'm4a', 'aac', 'ogg', 'flac'];
    }

    final result = await FilePicker.platform.pickFiles(
      type: fileType,
      allowedExtensions: allowedExts,
      allowMultiple: false,
      initialDirectory: AppPathUtils.getDownloadsDirectory(),
    );

    if (result != null && result.files.single.path != null) {
      final sourcePath = result.files.single.path!;
      final projectsDir = ref.read(projectsDirProvider);
      try {
        final imported = await AssetLibraryService.importFile(
          sourcePath: sourcePath,
          type: type,
          resourcesDir: projectsDir,
        );
        ref.read(assetsRefreshProvider.notifier).state++;
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Đã thêm "${imported.name}" vào thư viện ${imported.type.name}')),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Lỗi import: $e')),
          );
        }
      }
    }
  }

  AssetType _getAssetTypeForTab(int tab) {
    switch (tab) {
      case 1:
        return _audioFilter == AudioFilter.sfx ? AssetType.sfx : AssetType.music;
      case 2:
      default:
        return AssetType.overlay;
    }
  }

  String _getTabName(int tab) {
    switch (tab) {
      case 0:
        return 'Video';
      case 1:
        return 'Âm thanh';
      case 2:
        return 'Lớp phủ';
      default:
        return '';
    }
  }

  String _getSearchHint() {
    switch (_activeTab) {
      case 0:
        return 'Tìm video trong dự án...';
      case 1:
        return 'Tìm âm thanh, nhạc, SFX...';
      case 2:
        return 'Tìm ảnh lớp phủ...';
      default:
        return 'Tìm kiếm...';
    }
  }
}
