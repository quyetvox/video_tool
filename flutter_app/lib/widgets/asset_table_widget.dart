import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'dart:io';
import '../core/library_filter_state.dart';
import '../core/thumbnail_service.dart';
import '../models/video_file.dart';
import '../theme/app_palette.dart';
import '../theme/app_typography.dart';
import '../theme/tokens.dart';
import '../utils/time_format_utils.dart';
import 'app_kit.dart';
import 'library_filter_bar.dart';
import 'video_thumbnail_widget.dart';

class AssetTableWidget extends ConsumerStatefulWidget {
  final List<VideoFile> files;
  final VideoFile? selectedFile;
  final Function(VideoFile file) onSelectFile;
  final Set<String> runningRelPaths;
  final VoidCallback onRefresh;
  final Function(VideoFile file) onOpenTrimmer;
  final Function(VideoFile file) onDeleteFile;
  final Function(VideoFile file) onRenameFile;
  final Function(List<VideoFile> selectedFiles)? onBatchTranslateVoice;
  final Function(List<VideoFile> selectedFiles)? onBatchTranslateSub;
  final Function(List<VideoFile> selectedFiles)? onBatchUploadCloud;
  final Function(List<VideoFile> selectedFiles)? onBatchSyncDown;
  final Function(List<VideoFile> selectedFiles)? onBatchOffload;
  final Function(List<VideoFile> selectedFiles)? onBatchDelete;
  final VoidCallback? onImportFile;
  final bool showFilterBar;

  const AssetTableWidget({
    super.key,
    required this.files,
    required this.selectedFile,
    required this.onSelectFile,
    required this.runningRelPaths,
    required this.onRefresh,
    required this.onOpenTrimmer,
    required this.onDeleteFile,
    required this.onRenameFile,
    this.onBatchTranslateVoice,
    this.onBatchTranslateSub,
    this.onBatchUploadCloud,
    this.onBatchSyncDown,
    this.onBatchOffload,
    this.onBatchDelete,
    this.onImportFile,
    this.externalSelectedPaths,
    this.onSelectionChanged,
    this.showFilterBar = true,
  });

  final Set<String>? externalSelectedPaths;
  final ValueChanged<Set<String>>? onSelectionChanged;

  @override
  ConsumerState<AssetTableWidget> createState() => _AssetTableWidgetState();
}

class _AssetTableWidgetState extends ConsumerState<AssetTableWidget> {
  bool _isGridView = false;
  final Set<String> _selectedPaths = {};

  @override
  void initState() {
    super.initState();
    if (widget.externalSelectedPaths != null) {
      _selectedPaths.addAll(widget.externalSelectedPaths!);
    }
  }

  @override
  void didUpdateWidget(covariant AssetTableWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.externalSelectedPaths != null && !setEquals(widget.externalSelectedPaths, oldWidget.externalSelectedPaths)) {
      setState(() {
        _selectedPaths.clear();
        _selectedPaths.addAll(widget.externalSelectedPaths!);
      });
    }
  }

  void _setSelection(VoidCallback fn) {
    setState(fn);
    widget.onSelectionChanged?.call(_selectedPaths);
  }

  String _formatTimeAgo(DateTime dateTime) {
    final diff = DateTime.now().difference(dateTime);
    if (diff.inSeconds < 60) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    if (diff.inDays < 30) return '${(diff.inDays / 7).floor()}w ago';
    return '${(diff.inDays / 30).floor()}mo ago';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final activeFilter = ref.watch(activeProjectFilterProvider);
    final filtered = widget.files.where((f) {
      final rawFolder = activeFilter.folderPath?.trim();
      if (rawFolder != null && rawFolder.isNotEmpty) {
        final targetFolder = rawFolder.replaceAll('\\', '/');
        final matchesFolder = f.folderRelPath == targetFolder ||
            (activeFilter.includeSubfolders &&
                f.folderRelPath.startsWith('$targetFolder/'));
        if (!matchesFolder) return false;
      }
      final q = activeFilter.searchQuery.trim().toLowerCase();
      if (q.isNotEmpty) {
        final matchesQuery = f.basename.toLowerCase().contains(q) ||
            f.folderRelPath.toLowerCase().contains(q);
        if (!matchesQuery) return false;
      }
      return true;
    }).toList();

    final allSelected = filtered.isNotEmpty && _selectedPaths.length == filtered.length;
    final selectedVideoFiles = widget.files.where((f) => _selectedPaths.contains(f.fullPath)).toList();

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
      ),
      child: Column(
        children: [
          // ── HEADER TOOLBAR ──
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: AppSpace.sm),
            child: Row(
              children: [
                Text(
                  'Tài sản (${filtered.length})',
                  style: t.title,
                ),
                const SizedBox(width: AppSpace.sm),
                IconButton(
                  icon: Icon(Icons.refresh_outlined, size: 16, color: c.textSecondary),
                  tooltip: 'Làm mới danh sách',
                  onPressed: widget.onRefresh,
                ),
                if (widget.onImportFile != null) ...[
                  const SizedBox(width: AppSpace.xs),
                  IconButton(
                    icon: Icon(Icons.file_upload_outlined, size: 16, color: c.accentText),
                    tooltip: 'Nhập Tệp vào dự án (.mp4, .mp3, .wav, .txt, .md)',
                    onPressed: widget.onImportFile,
                  ),
                ],
                const Spacer(),

                // View Toggle (Table / Grid)
                IconButton(
                  icon: Icon(_isGridView ? Icons.view_list_outlined : Icons.grid_view_outlined, size: 16, color: c.textSecondary),
                  tooltip: _isGridView ? 'Chuyển sang dạng Bảng' : 'Chuyển sang dạng Lưới',
                  onPressed: () => setState(() => _isGridView = !_isGridView),
                ),
              ],
            ),
          ),

          if (widget.showFilterBar)
            const Padding(
              padding: EdgeInsets.fromLTRB(AppSpace.md, 0, AppSpace.md, AppSpace.sm),
              child: Align(
                alignment: Alignment.centerLeft,
                child: LibraryFilterBar(
                  showSearch: true,
                  padding: EdgeInsets.zero,
                ),
              ),
            ),

          // ── MAIN TABLE / GALLERY ──
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Text(
                      'Không tìm thấy video nào trong thư mục này',
                      style: t.body.copyWith(color: c.textMuted),
                    ),
                  )
                : _isGridView
                    ? _buildGridView(filtered)
                    : _buildGalleryListView(filtered, allSelected),
          ),

          // ── FLOATING BATCH ACTIONS BAR ──
          if (_selectedPaths.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: AppSpace.sm),
              decoration: BoxDecoration(
                color: c.inset,
                border: Border(top: BorderSide(color: c.border)),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
                    decoration: BoxDecoration(
                      color: c.accent.tint(),
                      borderRadius: BorderRadius.circular(AppRadius.chip),
                      border: Border.all(color: c.accent.tint(0.28)),
                    ),
                    child: Text(
                      '${_selectedPaths.length} video đã chọn',
                      style: t.label.copyWith(color: c.accentText, fontWeight: FontWeight.w600),
                    ),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  AppButton.ghost(
                    icon: Icons.close_outlined,
                    label: 'Bỏ chọn',
                    height: AppSize.control,
                    onPressed: () => _setSelection(() => _selectedPaths.clear()),
                  ),

                  const Spacer(),

                  // 1. Dịch Voice (N)
                  _buildBatchActionButton(
                    c: c,
                    t: t,
                    icon: Icons.mic_outlined,
                    label: 'Dịch Voice (${_selectedPaths.length})',
                    color: c.success,
                    onTap: () {
                      final selected = List<VideoFile>.from(selectedVideoFiles);
                      _setSelection(() => _selectedPaths.clear());
                      widget.onBatchTranslateVoice?.call(selected);
                    },
                  ),
                  const SizedBox(width: AppSpace.xs),

                  // 2. Dịch Sub (N)
                  _buildBatchActionButton(
                    c: c,
                    t: t,
                    icon: Icons.subtitles_outlined,
                    label: 'Dịch Sub (${_selectedPaths.length})',
                    color: c.accentText,
                    onTap: () {
                      final selected = List<VideoFile>.from(selectedVideoFiles);
                      _setSelection(() => _selectedPaths.clear());
                      widget.onBatchTranslateSub?.call(selected);
                    },
                  ),
                  const SizedBox(width: AppSpace.xs),

                  // 3. Upload Cloud
                  _buildBatchActionButton(
                    c: c,
                    t: t,
                    icon: Icons.cloud_upload_outlined,
                    label: 'Upload Cloud (${_selectedPaths.length})',
                    color: c.info,
                    onTap: () {
                      final selected = List<VideoFile>.from(selectedVideoFiles);
                      _setSelection(() => _selectedPaths.clear());
                      widget.onBatchUploadCloud?.call(selected);
                    },
                  ),
                  const SizedBox(width: AppSpace.xs),

                  // 4. Download Cloud
                  _buildBatchActionButton(
                    c: c,
                    t: t,
                    icon: Icons.cloud_download_outlined,
                    label: 'Download (${_selectedPaths.length})',
                    color: c.trackSubtitle,
                    onTap: () {
                      final selected = List<VideoFile>.from(selectedVideoFiles);
                      _setSelection(() => _selectedPaths.clear());
                      widget.onBatchSyncDown?.call(selected);
                    },
                  ),
                  const SizedBox(width: AppSpace.xs),

                  // 5. Offload SSD
                  _buildBatchActionButton(
                    c: c,
                    t: t,
                    icon: Icons.cleaning_services_outlined,
                    label: 'Offload SSD (${_selectedPaths.length})',
                    color: c.warning,
                    onTap: () {
                      final selected = List<VideoFile>.from(selectedVideoFiles);
                      _setSelection(() => _selectedPaths.clear());
                      widget.onBatchOffload?.call(selected);
                    },
                  ),
                  const SizedBox(width: AppSpace.xs),

                  // 6. Delete All
                  _buildBatchActionButton(
                    c: c,
                    t: t,
                    icon: Icons.delete_forever_outlined,
                    label: 'Xóa (${_selectedPaths.length})',
                    color: c.danger,
                    onTap: () {
                      final selected = List<VideoFile>.from(selectedVideoFiles);
                      setState(() => _selectedPaths.clear());
                      widget.onBatchDelete?.call(selected);
                    },
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// Modern List Gallery View strictly matching Image 2
  Widget _buildGalleryListView(List<VideoFile> filtered, bool allSelected) {
    final c = context.colors;
    final t = context.text;
    return ListView.builder(
      itemCount: filtered.length + 1,
      itemBuilder: (ctx, idx) {
        if (idx == 0) {
          // Table Header
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: AppSpace.sm),
            decoration: BoxDecoration(
              color: c.surface,
              border: Border(bottom: BorderSide(color: c.border)),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 22,
                  child: Checkbox(
                    value: allSelected,
                    activeColor: c.accent,
                    checkColor: c.onAccent,
                    side: BorderSide(color: c.textMuted, width: 1),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.chip)),
                    onChanged: (val) {
                      _setSelection(() {
                        if (val == true) {
                          _selectedPaths.addAll(filtered.map((f) => f.fullPath));
                        } else {
                          _selectedPaths.clear();
                        }
                      });
                    },
                  ),
                ),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  flex: 7,
                  child: Text('Name', style: t.label.copyWith(color: c.textSecondary)),
                ),
                Expanded(
                  flex: 3,
                  child: Text('Status', style: t.label.copyWith(color: c.textSecondary)),
                ),
                SizedBox(
                  width: 65,
                  child: Text('Duration', style: t.label.copyWith(color: c.textSecondary)),
                ),
                SizedBox(
                  width: 75,
                  child: Text('Updated', style: t.label.copyWith(color: c.textSecondary)),
                ),
                const SizedBox(width: 36),
              ],
            ),
          );
        }

        final file = filtered[idx - 1];
        final isSelected = widget.selectedFile?.fullPath == file.fullPath;
        final isChecked = _selectedPaths.contains(file.fullPath);
        final isRunning = widget.runningRelPaths.any((p) => p.contains(file.stem) || file.fullPath.contains(p));

        // Format updated relative time
        DateTime lastMod = DateTime.now();
        try {
          lastMod = File(file.fullPath).lastModifiedSync();
        } catch (_) {}
        final updatedAgo = _formatTimeAgo(lastMod);

        return InkWell(
          onTap: () => widget.onSelectFile(file),
          hoverColor: c.surfaceRaised.tint(0.5),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: AppSpace.sm),
            decoration: BoxDecoration(
              color: isSelected ? c.surfaceRaised : Colors.transparent,
              border: Border(
                bottom: BorderSide(color: c.border, width: 1),
                left: BorderSide(
                  color: isSelected ? c.accent : Colors.transparent,
                  width: 2,
                ),
              ),
            ),
            child: Row(
              children: [
                // 1. Checkbox
                SizedBox(
                  width: 22,
                  child: Checkbox(
                    value: isChecked,
                    activeColor: c.accent,
                    checkColor: c.onAccent,
                    side: BorderSide(color: c.textMuted, width: 1),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.chip)),
                    onChanged: (val) {
                      _setSelection(() {
                        if (val == true) {
                          _selectedPaths.add(file.fullPath);
                        } else {
                          _selectedPaths.remove(file.fullPath);
                        }
                      });
                    },
                  ),
                ),
                const SizedBox(width: AppSpace.sm),

                // 2. Name Column (flex: 7) - Thumbnail + Title + Subtitle Specs
                Expanded(
                  flex: 7,
                  child: Row(
                    children: [
                      // 16:9 Curved Thumbnail or Dedicated Format Icon
                      if (file.isText)
                        Container(
                          width: 88,
                          height: 50,
                          decoration: BoxDecoration(
                            color: c.inset,
                            borderRadius: BorderRadius.circular(AppRadius.control),
                            border: Border.all(color: c.accent.tint(0.28)),
                          ),
                          child: Center(
                            child: Icon(Icons.description_outlined, color: c.accentText, size: 20),
                          ),
                        )
                      else if (file.isAudio)
                        Container(
                          width: 88,
                          height: 50,
                          decoration: BoxDecoration(
                            color: c.inset,
                            borderRadius: BorderRadius.circular(AppRadius.control),
                            border: Border.all(color: c.warning.tint(0.28)),
                          ),
                          child: Center(
                            child: Icon(Icons.audiotrack_outlined, color: c.warning, size: 20),
                          ),
                        )
                      else
                        ClipRRect(
                          borderRadius: BorderRadius.circular(AppRadius.control),
                          child: SizedBox(
                            width: 88,
                            height: 50,
                            child: VideoThumbnailWidget(
                              videoPath: file.fullPath,
                              width: 88,
                              height: 50,
                              borderRadius: BorderRadius.circular(AppRadius.control),
                            ),
                          ),
                        ),
                      const SizedBox(width: AppSpace.md),

                      // Text Block
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              file.basename,
                              style: t.body.copyWith(
                                fontWeight: FontWeight.w500,
                                color: isSelected ? c.accentText : c.text,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: AppSpace.xxs),
                            Text(
                              '${file.displayFolder} • ${TimeFormatUtils.formatFileSize(file.sizeBytes)}',
                              style: t.caption.copyWith(color: c.textMuted),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // 3. Status Pill Badge Column (flex: 3)
                Expanded(
                  flex: 3,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: _buildStatusPill(c, t, file, isRunning),
                  ),
                ),

                // 4. Duration Column (65px)
                SizedBox(
                  width: 65,
                  child: ValueListenableBuilder<double?>(
                    valueListenable: ThumbnailService.instance.getDurationNotifier(file.fullPath),
                    builder: (context, durSec, _) {
                      final durFormatted = ThumbnailService.formatDuration(durSec);
                      return Text(
                        durFormatted,
                        style: t.mono(size: 11, color: c.textSecondary),
                      );
                    },
                  ),
                ),

                // 5. Updated Column (75px)
                SizedBox(
                  width: 75,
                  child: Text(
                    updatedAgo,
                    style: t.label.copyWith(color: c.textMuted),
                  ),
                ),

                // 6. Action 3-dots Menu (36px)
                SizedBox(
                  width: 36,
                  child: PopupMenuButton<String>(
                    icon: Icon(Icons.more_vert_outlined, size: 16, color: c.textSecondary),
                    tooltip: 'Thao tác tệp',
                    offset: const Offset(0, 32),
                    color: c.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.control),
                      side: BorderSide(color: c.border),
                    ),
                    onSelected: (action) {
                      if (action == 'rename') {
                        widget.onRenameFile(file);
                      } else if (action == 'trim') {
                        widget.onOpenTrimmer(file);
                      } else if (action == 'delete') {
                        widget.onDeleteFile(file);
                      } else if (action == 'copy_path') {
                        Clipboard.setData(ClipboardData(text: file.fullPath));
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: const Text('📋 Đã sao chép đường dẫn file!'),
                            backgroundColor: c.success,
                            duration: const Duration(seconds: 1),
                          ),
                        );
                      }
                    },
                    itemBuilder: (ctx) => [
                      PopupMenuItem(
                        value: 'rename',
                        child: Row(
                          children: [
                            Icon(Icons.drive_file_rename_outline, size: 14, color: c.textSecondary),
                            const SizedBox(width: AppSpace.sm),
                            Text('Đổi Tên Video', style: t.body),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'trim',
                        child: Row(
                          children: [
                            Icon(Icons.content_cut_outlined, size: 14, color: c.accentText),
                            const SizedBox(width: AppSpace.sm),
                            Text('Cắt Video (Trimmer)', style: t.body),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'copy_path',
                        child: Row(
                          children: [
                            Icon(Icons.copy_outlined, size: 14, color: c.info),
                            const SizedBox(width: AppSpace.sm),
                            Text('Sao Chép Đường Dẫn', style: t.body),
                          ],
                        ),
                      ),
                      const PopupMenuDivider(height: 1),
                      PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            Icon(Icons.delete_outline, size: 14, color: c.danger),
                            const SizedBox(width: AppSpace.sm),
                            Text('Xóa Vĩnh Viễn', style: t.body.copyWith(color: c.danger)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Status Pill Widget according to Image 2 design
  Widget _buildStatusPill(AppThemeColors c, AppText t, VideoFile file, bool isRunning) {
    if (isRunning) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xxs),
        decoration: BoxDecoration(
          color: c.warning.tint(),
          borderRadius: BorderRadius.circular(AppRadius.chip),
          border: Border.all(color: c.warning.tint(0.28)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 8,
              height: 8,
              child: CircularProgressIndicator(strokeWidth: 1.5, color: c.warning),
            ),
            const SizedBox(width: AppSpace.xs),
            Text(
              'Processing',
              style: t.label.copyWith(color: c.warning),
            ),
          ],
        ),
      );
    }

    if (file.category == VideoCategory.output) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xxs),
        decoration: BoxDecoration(
          color: c.success.tint(),
          borderRadius: BorderRadius.circular(AppRadius.chip),
          border: Border.all(color: c.success.tint(0.28)),
        ),
        child: Text(
          'Completed',
          style: t.label.copyWith(color: c.success),
        ),
      );
    }

    // Default Ready status
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xxs),
      decoration: BoxDecoration(
        color: c.surfaceRaised,
        borderRadius: BorderRadius.circular(AppRadius.chip),
        border: Border.all(color: c.border),
      ),
      child: Text(
        'Ready',
        style: t.label.copyWith(color: c.success),
      ),
    );
  }

  Widget _buildGridView(List<VideoFile> filtered) {
    final c = context.colors;
    final t = context.text;
    return GridView.builder(
      padding: const EdgeInsets.all(AppSpace.md),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        childAspectRatio: 1.35,
        crossAxisSpacing: AppSpace.md,
        mainAxisSpacing: AppSpace.md,
      ),
      itemCount: filtered.length,
      itemBuilder: (ctx, idx) {
        final file = filtered[idx];
        final isSelected = widget.selectedFile?.fullPath == file.fullPath;

        return InkWell(
          onTap: () => widget.onSelectFile(file),
          borderRadius: BorderRadius.circular(AppRadius.card),
          child: Container(
            decoration: BoxDecoration(
              color: isSelected ? c.surfaceRaised : c.inset,
              borderRadius: BorderRadius.circular(AppRadius.card),
              border: Border.all(
                color: isSelected ? c.accent : c.border,
                width: 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Visual Thumbnail with Duration Overlay or Dedicated Icon
                Expanded(
                  child: file.isText
                      ? Container(
                          decoration: BoxDecoration(
                            color: c.surfaceRaised,
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.card)),
                          ),
                          child: Center(
                            child: Icon(Icons.description_outlined, color: c.accentText, size: 20),
                          ),
                        )
                      : file.isAudio
                          ? Container(
                              decoration: BoxDecoration(
                                color: c.surfaceRaised,
                                borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.card)),
                              ),
                              child: Center(
                                child: Icon(Icons.audiotrack_outlined, color: c.warning, size: 20),
                              ),
                            )
                          : ClipRRect(
                              borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.card)),
                              child: VideoThumbnailWidget(
                                videoPath: file.fullPath,
                                showDuration: true,
                                borderRadius: BorderRadius.zero,
                              ),
                            ),
                ),

                // Video Info
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.sm),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        file.basename,
                        style: t.bodyStrong.copyWith(
                          color: isSelected ? c.accentText : c.text,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: AppSpace.xs),
                      Row(
                        children: [
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
                              decoration: BoxDecoration(
                                color: c.surfaceRaised,
                                borderRadius: BorderRadius.circular(AppRadius.chip),
                              ),
                              child: Text(
                                file.displayFolder,
                                style: t.caption.copyWith(color: c.textSecondary, fontWeight: FontWeight.w600),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpace.xs),
                          Text(
                            TimeFormatUtils.formatFileSize(file.sizeBytes),
                            style: t.label.copyWith(color: c.textMuted),
                          ),
                          const Spacer(),
                          ValueListenableBuilder<double?>(
                            valueListenable: ThumbnailService.instance.getDurationNotifier(file.fullPath),
                            builder: (context, durSec, _) {
                              final durStr = ThumbnailService.formatDuration(durSec);
                              return Text(
                                durStr,
                                style: t.mono(size: 11, color: c.text, weight: FontWeight.w500),
                              );
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildBatchActionButton({
    required AppThemeColors c,
    required AppText t,
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.control),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
        decoration: BoxDecoration(
          color: c.surfaceRaised,
          borderRadius: BorderRadius.circular(AppRadius.control),
          border: Border.all(color: color.tint(0.28), width: 1.0),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: AppSpace.xs),
            Text(
              label,
              style: t.label.copyWith(color: color, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}
