import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import '../../../../core/python_bridge.dart';
import '../../../../models/video_file.dart';
import '../../../../theme/app_theme.dart';
import '../../../../widgets/app_kit.dart';
import '../../../../widgets/video_thumbnail_widget.dart';

class MovieVideoPickerDialog extends StatefulWidget {
  final List<VideoFile> videoFiles;
  final String? currentSelectedPath;
  final String projectName;
  final ValueChanged<VideoFile> onVideoSelected;

  const MovieVideoPickerDialog({
    super.key,
    required this.videoFiles,
    this.currentSelectedPath,
    required this.projectName,
    required this.onVideoSelected,
  });

  @override
  State<MovieVideoPickerDialog> createState() => _MovieVideoPickerDialogState();
}

class _MovieVideoPickerDialogState extends State<MovieVideoPickerDialog> {
  static const String _allFoldersValue = '__all__';
  String _searchQuery = '';
  String? _selectedFolder;

  bool _hasCachedScript(VideoFile file) {
    final root = PythonBridge.resolveRootDir();
    final safeName = p.withoutExtension(file.name).replaceAll(RegExp(r'[^\w\-]+'), '_');
    final scriptPath = p.join(root, 'resources', widget.projectName, 'workspace', 'movie_review', safeName, 'review_script.json');
    return File(scriptPath).existsSync();
  }

  String _formatFileSize(int bytes) {
    if (bytes <= 0) return '0 B';
    final mb = bytes / (1024 * 1024);
    if (mb >= 1024) {
      return '${(mb / 1024).toStringAsFixed(2)} GB';
    }
    return '${mb.toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;

    final folderCounts = <String, int>{};
    for (final file in widget.videoFiles) {
      final folder = file.folderRelPath.replaceAll('\\', '/').trim();
      if (folder.isEmpty) continue;
      folderCounts[folder] = (folderCounts[folder] ?? 0) + 1;
    }
    final folderPaths = folderCounts.keys.toList()..sort();

    final filtered = widget.videoFiles.where((f) {
      if (_selectedFolder != null) {
        final norm = f.folderRelPath.replaceAll('\\', '/').trim();
        if (norm != _selectedFolder && !norm.startsWith('$_selectedFolder/')) {
          return false;
        }
      }
      if (_searchQuery.isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      return f.name.toLowerCase().contains(q) ||
          f.folderRelPath.toLowerCase().contains(q);
    }).toList();

    return Dialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: c.border, width: 1),
      ),
      child: Container(
        width: 740,
        height: 540,
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              children: [
                Icon(Icons.movie_filter_outlined, size: 20, color: c.accentText),
                const SizedBox(width: AppSpace.sm),
                Text(
                  'Chọn Video Phim Nguồn (src/)',
                  style: t.heading,
                ),
                const SizedBox(width: AppSpace.sm),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xxs),
                  decoration: BoxDecoration(
                    color: c.accent.tint(),
                    borderRadius: BorderRadius.circular(AppRadius.control),
                    border: Border.all(color: c.accent.tint(0.28), width: 1),
                  ),
                  child: Text(
                    widget.projectName,
                    style: t.label.copyWith(fontWeight: FontWeight.w600, color: c.accentText),
                  ),
                ),
                const Spacer(),
                AppIconButton(
                  icon: Icons.close_rounded,
                  size: 16,
                  color: c.textSecondary,
                  tooltip: 'Đóng',
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.md),

            // Search Bar + Folder Filter
            Row(
              children: [
                Expanded(
                  child: AppSearchField(
                    hint: 'Tìm kiếm tên phim theo từ khóa...',
                    onChanged: (val) => setState(() => _searchQuery = val.trim()),
                    onClear: () => setState(() => _searchQuery = ''),
                  ),
                ),
                if (folderPaths.isNotEmpty) ...[
                  const SizedBox(width: AppSpace.sm),
                  PopupMenuButton<String>(
                    tooltip: 'Lọc theo thư mục',
                    onSelected: (val) {
                      setState(() {
                        _selectedFolder = val == _allFoldersValue ? null : val;
                      });
                    },
                    itemBuilder: (context) => [
                      PopupMenuItem<String>(
                        value: _allFoldersValue,
                        child: Text(
                          'Tất cả thư mục (${widget.videoFiles.length})',
                          style: t.label.copyWith(
                            color: _selectedFolder == null ? c.accentText : c.text,
                            fontWeight: _selectedFolder == null
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        ),
                      ),
                      for (final path in folderPaths)
                        PopupMenuItem<String>(
                          value: path,
                          child: Text(
                            '$path (${folderCounts[path] ?? 0})',
                            style: t.label.copyWith(
                              color: _selectedFolder == path
                                  ? c.accentText
                                  : c.text,
                              fontWeight: _selectedFolder == path
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                    ],
                    child: Container(
                      height: AppSize.control,
                      padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
                      decoration: BoxDecoration(
                        color: _selectedFolder != null ? c.accent.tint() : c.inset,
                        borderRadius: BorderRadius.circular(AppRadius.control),
                        border: Border.all(
                          color: _selectedFolder != null ? c.accent : c.border,
                          width: 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.folder_outlined,
                            size: 14,
                            color: _selectedFolder != null
                                ? c.accentText
                                : c.textSecondary,
                          ),
                          const SizedBox(width: AppSpace.xs),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 160),
                            child: Text(
                              _selectedFolder ?? 'Tất cả thư mục',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: t.label.copyWith(
                                color: _selectedFolder != null
                                    ? c.accentText
                                    : c.textSecondary,
                                fontWeight: _selectedFolder != null
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpace.xxs),
                          Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 14,
                            color: _selectedFolder != null
                                ? c.accentText
                                : c.textMuted,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: AppSpace.md),

            // Video Grid List
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.video_library_outlined, size: 20, color: c.textMuted),
                          const SizedBox(height: AppSpace.sm),
                          Text(
                            'Không tìm thấy video nào trong thư mục src/ của project.',
                            style: t.body.copyWith(color: c.textMuted),
                          ),
                        ],
                      ),
                    )
                  : GridView.builder(
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        crossAxisSpacing: AppSpace.md,
                        mainAxisSpacing: AppSpace.md,
                        childAspectRatio: 1.15,
                      ),
                      itemCount: filtered.length,
                      itemBuilder: (ctx, idx) {
                        final file = filtered[idx];
                        final isSelected = file.fullPath == widget.currentSelectedPath;
                        final hasCache = _hasCachedScript(file);

                        return InkWell(
                          borderRadius: BorderRadius.circular(AppRadius.control),
                          onTap: () {
                            widget.onVideoSelected(file);
                            Navigator.of(context).pop();
                          },
                          child: Container(
                            decoration: BoxDecoration(
                              color: isSelected ? c.accent.tint(0.08) : c.surfaceRaised,
                              borderRadius: BorderRadius.circular(AppRadius.control),
                              border: Border.all(
                                color: isSelected ? c.accent : c.border,
                                width: isSelected ? 1.5 : 1,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Thumbnail with Duration Badge
                                Expanded(
                                  child: Stack(
                                    children: [
                                      Positioned.fill(
                                        child: ClipRRect(
                                          borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.control)),
                                          child: VideoThumbnailWidget(
                                            videoPath: file.fullPath,
                                            showDuration: true,
                                          ),
                                        ),
                                      ),
                                      if (hasCache)
                                        Positioned(
                                          top: AppSpace.xs,
                                          left: AppSpace.xs,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
                                            decoration: BoxDecoration(
                                              color: c.canvasBg.withOpacity(0.85),
                                              borderRadius: BorderRadius.circular(AppRadius.chip),
                                              border: Border.all(color: c.success, width: 1),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(Icons.cached_rounded, size: 10, color: c.success),
                                                const SizedBox(width: AppSpace.xxs),
                                                Text(
                                                  'Có kịch bản',
                                                  style: t.caption.copyWith(fontWeight: FontWeight.w600, color: c.success),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      if (isSelected)
                                        Positioned(
                                          top: AppSpace.xs,
                                          right: AppSpace.xs,
                                          child: Container(
                                            padding: const EdgeInsets.all(AppSpace.xxs),
                                            decoration: BoxDecoration(
                                              color: c.accent,
                                              shape: BoxShape.circle,
                                            ),
                                            child: Icon(Icons.check_rounded, size: 12, color: c.onAccent),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),

                                // Meta Info
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        file.name,
                                        style: t.label.copyWith(fontWeight: FontWeight.w600, color: c.text),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: AppSpace.xxs),
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text(
                                            _formatFileSize(file.sizeBytes),
                                            style: t.caption.copyWith(color: c.textMuted),
                                          ),
                                          Text(
                                            'Click để chọn',
                                            style: t.caption.copyWith(color: isSelected ? c.accentText : c.textMuted),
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
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
