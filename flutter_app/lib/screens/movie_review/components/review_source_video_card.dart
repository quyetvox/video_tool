import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import '../../../../models/video_file.dart';
import '../../../../theme/app_theme.dart';
import '../../../../widgets/app_kit.dart';
import '../../../../widgets/settings_section_card.dart';
import '../../../../widgets/video_thumbnail_widget.dart';
import '../controllers/movie_review_controller.dart';
import '../models/movie_review_model.dart';
import 'movie_video_picker_dialog.dart';

class ReviewSourceVideoCard extends StatefulWidget {
  final MovieReviewState state;
  final MovieReviewController controller;
  final String projectName;
  final List<VideoFile> videoFiles;

  const ReviewSourceVideoCard({
    super.key,
    required this.state,
    required this.controller,
    required this.projectName,
    this.videoFiles = const [],
  });

  @override
  State<ReviewSourceVideoCard> createState() => _ReviewSourceVideoCardState();
}

class _ReviewSourceVideoCardState extends State<ReviewSourceVideoCard> {
  late final TextEditingController _urlController;
  late final TextEditingController _seriesNameController;

  @override
  void initState() {
    super.initState();
    _urlController = TextEditingController(text: widget.state.videoUrl ?? '');
    _seriesNameController = TextEditingController(text: widget.state.seriesName);
  }

  @override
  void didUpdateWidget(covariant ReviewSourceVideoCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.state.videoUrl != oldWidget.state.videoUrl && !widget.state.isSeriesMode) {
      final nextUrl = widget.state.videoUrl ?? '';
      if (_urlController.text != nextUrl) {
        _urlController.text = nextUrl;
      }
    }
    if (widget.state.seriesName != oldWidget.state.seriesName) {
      if (_seriesNameController.text != widget.state.seriesName) {
        _seriesNameController.text = widget.state.seriesName;
      }
    }
  }

  @override
  void dispose() {
    _urlController.dispose();
    _seriesNameController.dispose();
    super.dispose();
  }

  void _openVideoPicker(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => MovieVideoPickerDialog(
        projectName: widget.projectName,
        videoFiles: widget.videoFiles,
        currentSelectedPath: widget.state.videoPath,
        onVideoSelected: (file) {
          if (widget.state.isSeriesMode) {
            widget.controller.addEpisodesFromSources(
              [file.fullPath],
              projectName: widget.projectName,
            );
          } else {
            widget.controller.selectVideoFromProject(
              projectName: widget.projectName,
              videoPath: file.fullPath,
              videoName: file.name,
              apiKey: widget.state.apiKey,
              aiModel: widget.state.aiModel,
            );
          }
        },
      ),
    );
  }

  Future<void> _submitUrl([String? raw]) async {
    final text = (raw ?? _urlController.text).trim();
    if (text.isEmpty || widget.state.isProbingUrl) return;
    if (widget.state.isSeriesMode) {
      final urls = RegExp(r'https?://[^\s,]+')
          .allMatches(text)
          .map((m) => m.group(0)!)
          .toList();
      final sources = urls.isNotEmpty
          ? urls
          : text.split(RegExp(r'[\r\n]+')).map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
      widget.controller.addEpisodesFromSources(
        sources,
        projectName: widget.projectName,
      );
      _urlController.clear();
      return;
    }
    await widget.controller.selectVideoFromUrl(
      text,
      projectName: widget.projectName,
    );
  }

  Future<void> _pasteAndConnect() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (text.isNotEmpty) {
      _urlController.text = text;
      await _submitUrl(text);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final state = widget.state;
    final isBusy = state.isProbingUrl || state.isAnalyzing || state.isRendering;

    return SettingsSectionCard(
      title: 'Video Phim Nguồn (Link Stream / Local)',
      icon: Icons.video_file_outlined,
      subtitle: state.isSeriesMode
          ? 'Ghép nhiều tập (file hoặc link stream) thành 1 video review tổng hợp liền mạch'
          : 'Dán link xem & review trực tiếp không cần tải full video về máy',
      children: [
        // 0. CÔNG TẮC CHẾ ĐỘ PHIM BỘ NHIỀU TẬP (SERIES REVIEW)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
          decoration: BoxDecoration(
            color: state.isSeriesMode ? c.accent.tint() : c.surfaceRaised,
            borderRadius: BorderRadius.circular(AppRadius.control),
            border: Border.all(
              color: state.isSeriesMode ? c.accent.tint(0.45) : c.border,
              width: 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                Icons.collections_bookmark_outlined,
                size: 16,
                color: state.isSeriesMode ? c.accentText : c.textSecondary,
              ),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Phim bộ nhiều tập (Series Review)',
                      style: t.label.copyWith(fontWeight: FontWeight.w600, color: c.text),
                    ),
                    Text(
                      state.isSeriesMode
                          ? 'Đã chọn ${state.episodes.length} tập • Kéo thả để sắp thứ tự tập'
                          : 'Bật để nhập nhiều tập và gộp thành 1 video review cả bộ',
                      style: t.caption.copyWith(color: c.textSecondary),
                    ),
                  ],
                ),
              ),
              SizedBox(
                height: AppSize.compact,
                child: Switch(
                  value: state.isSeriesMode,
                  activeColor: c.accent,
                  onChanged: isBusy ? null : (val) => widget.controller.setSeriesMode(val),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.sm),

        if (state.isSeriesMode) ...[
          // Tên bộ phim
          AppTextField(
            controller: _seriesNameController,
            enabled: !isBusy,
            label: 'Tên bộ phim (dùng giữ mạch AI & đặt tên file xuất)',
            hint: 'VD: Harry Potter, Trò Chơi Con Mực Season 1...',
            prefixIcon: Icon(Icons.movie_edit, size: 16, color: c.accentText),
            onChanged: (val) => widget.controller.setSeriesName(val),
          ),
          const SizedBox(height: AppSpace.sm),
        ],

        // 1. Ô DÁN LINK STREAM TRỰC TIẾP (ZERO-DOWNLOAD)
        Row(
          children: [
            Expanded(
              child: AppTextField(
                controller: _urlController,
                enabled: !isBusy,
                height: AppSize.form,
                hint: state.isSeriesMode
                    ? 'Dán 1 hoặc nhiều link tập phim (YouTube, Bilibili, MP4...)...'
                    : 'Dán link YouTube, Bilibili, Douyin, TikTok, MP4...',
                prefixIcon: Icon(Icons.link_rounded, size: 16, color: c.accentText),
                suffixIcon: AppIconButton(
                  icon: Icons.content_paste_rounded,
                  size: 14,
                  color: c.accentText,
                  tooltip: state.isSeriesMode ? 'Dán link từ Clipboard & Thêm tập' : 'Dán từ Clipboard & Kết nối ngay',
                  onPressed: isBusy ? null : _pasteAndConnect,
                ),
                onSubmitted: (val) => _submitUrl(val),
              ),
            ),
            const SizedBox(width: AppSpace.xs),
            AppButton.primary(
              height: AppSize.form,
              icon: state.isProbingUrl
                  ? Icons.hourglass_top_rounded
                  : (state.isSeriesMode ? Icons.add_link_rounded : Icons.cloud_sync_outlined),
              label: state.isProbingUrl
                  ? 'Đang nối...'
                  : (state.isSeriesMode ? '+ Thêm link' : 'Kết nối'),
              onPressed: isBusy ? null : () => _submitUrl(),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.sm),

        // 2A. DANH SÁCH TẬP KÉO THẢ KHI Ở CHẾ ĐỘ PHIM BỘ (SERIES)
        if (state.isSeriesMode) ...[
          if (state.episodes.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: AppSpace.md, horizontal: AppSpace.sm),
              decoration: BoxDecoration(
                color: c.inset,
                borderRadius: BorderRadius.circular(AppRadius.control),
                border: Border.all(color: c.border, width: 1),
              ),
              child: Text(
                'Chưa có tập nào. Hãy dán link hoặc chọn nhiều file tập phim từ máy tính theo thứ tự.',
                textAlign: TextAlign.center,
                style: t.label.copyWith(color: c.textMuted),
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 220),
              child: ReorderableListView.builder(
                shrinkWrap: true,
                buildDefaultDragHandles: false,
                itemCount: state.episodes.length,
                onReorder: isBusy ? (_, __) {} : widget.controller.reorderEpisodes,
                itemBuilder: (ctx, index) {
                  final src = state.episodes[index];
                  final isRemote = src.startsWith('http://') || src.startsWith('https://');
                  final displayLabel = isRemote ? src : p.basename(src);
                  return Container(
                    key: ValueKey('series_ep_${index}_$src'),
                    margin: const EdgeInsets.only(bottom: AppSpace.xs),
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
                    decoration: BoxDecoration(
                      color: c.surfaceRaised,
                      borderRadius: BorderRadius.circular(AppRadius.control),
                      border: Border.all(color: c.border, width: 1),
                    ),
                    child: Row(
                      children: [
                        ReorderableDragStartListener(
                          index: index,
                          enabled: !isBusy,
                          child: Icon(Icons.drag_indicator_rounded, size: 16, color: c.textMuted),
                        ),
                        const SizedBox(width: AppSpace.xs),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
                          decoration: BoxDecoration(
                            color: c.accent.tint(),
                            borderRadius: BorderRadius.circular(AppRadius.chip),
                          ),
                          child: Text(
                            'Tập ${index + 1}',
                            style: t.caption.copyWith(fontWeight: FontWeight.w600, color: c.accentText),
                          ),
                        ),
                        const SizedBox(width: AppSpace.xs),
                        Icon(
                          isRemote ? Icons.cloud_outlined : Icons.movie_outlined,
                          size: 14,
                          color: isRemote ? c.accentText : c.textSecondary,
                        ),
                        const SizedBox(width: AppSpace.xs),
                        Expanded(
                          child: Text(
                            displayLabel,
                            style: t.label.copyWith(color: c.text),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        AppIconButton(
                          icon: Icons.close_rounded,
                          size: 14,
                          color: c.danger,
                          tooltip: 'Xóa tập này',
                          onPressed: isBusy ? null : () => widget.controller.removeEpisodeAt(index),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          const SizedBox(height: AppSpace.sm),
        ]

        // 2B. HIỂN THỊ VIDEO ĐANG CHỌN KHI Ở CHẾ ĐỘ PHIM LẺ 1 TẬP
        else if (state.videoPath != null) ...[
          Container(
            padding: const EdgeInsets.all(AppSpace.sm),
            decoration: BoxDecoration(
              color: c.surfaceRaised,
              borderRadius: BorderRadius.circular(AppRadius.control),
              border: Border.all(
                color: state.isRemoteStream ? c.accent.tint(0.45) : c.border,
                width: 1,
              ),
            ),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                  child: _buildThumbnail(state, c),
                ),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        state.videoName ?? '',
                        style: t.label.copyWith(fontWeight: FontWeight.w600, color: c.text),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: AppSpace.xxs),
                      Wrap(
                        spacing: AppSpace.xs,
                        runSpacing: AppSpace.xxs,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (state.isRemoteStream)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
                              decoration: BoxDecoration(
                                color: c.accent.tint(),
                                borderRadius: BorderRadius.circular(AppRadius.chip),
                              ),
                              child: Text(
                                '🌐 Live Stream (Zero-Download)',
                                style: t.caption.copyWith(fontWeight: FontWeight.w600, color: c.accentText),
                              ),
                            ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.check_circle_outline, size: 12, color: c.success),
                              const SizedBox(width: AppSpace.xxs),
                              Text(
                                state.hasCachedData ? 'Đã có kịch bản lưu' : 'Sẵn sàng phân tích',
                                style: t.caption.copyWith(
                                  color: state.hasCachedData ? c.success : c.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                AppIconButton(
                  icon: Icons.swap_horiz_rounded,
                  size: 16,
                  color: c.accentText,
                  tooltip: 'Đổi phim từ project',
                  onPressed: () => _openVideoPicker(context),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.sm),
        ],

        // 3. NÚT CHỌN FILE LOCAL NẾU ĐÃ CÓ SẴN TRÊN MÁY
        Row(
          children: [
            Expanded(
              child: AppButton.secondary(
                icon: Icons.video_library_outlined,
                label: state.isSeriesMode ? '+ Từ Project...' : 'Từ Project...',
                onPressed: isBusy ? null : () => _openVideoPicker(context),
              ),
            ),
            const SizedBox(width: AppSpace.xs),
            Expanded(
              child: AppButton.secondary(
                icon: Icons.folder_open_outlined,
                label: state.isSeriesMode ? '+ Chọn nhiều file...' : 'File máy tính...',
                onPressed: isBusy
                    ? null
                    : () async {
                        final result = await FilePicker.platform.pickFiles(
                          type: FileType.custom,
                          allowMultiple: state.isSeriesMode,
                          allowedExtensions: ['mp4', 'mkv', 'mov', 'avi', 'flv', 'webm', 'ts', 'm4v'],
                        );
                        if (result != null && result.files.isNotEmpty) {
                          if (state.isSeriesMode) {
                            final paths = result.files
                                .map((f) => f.path)
                                .whereType<String>()
                                .where((s) => s.isNotEmpty)
                                .toList();
                            widget.controller.addEpisodesFromSources(
                              paths,
                              projectName: widget.projectName,
                            );
                          } else if (result.files.single.path != null) {
                            final filePath = result.files.single.path!;
                            widget.controller.selectVideoFromProject(
                              projectName: widget.projectName,
                              videoPath: filePath,
                              videoName: p.basename(filePath),
                              apiKey: state.apiKey,
                              aiModel: state.aiModel,
                            );
                          }
                        }
                      },
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildThumbnail(MovieReviewState state, AppThemeColors c) {
    if (state.isRemoteStream) {
      final thumb = state.thumbnailUrl;
      if (thumb != null && thumb.isNotEmpty) {
        return Image.network(
          thumb,
          width: 72,
          height: 44,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _streamFallbackThumb(c),
        );
      }
      return _streamFallbackThumb(c);
    }
    return VideoThumbnailWidget(
      videoPath: state.videoPath!,
      width: 72,
      height: 44,
      showDuration: true,
    );
  }

  Widget _streamFallbackThumb(AppThemeColors c) {
    return Container(
      width: 72,
      height: 44,
      color: c.inset,
      alignment: Alignment.center,
      child: Icon(Icons.cloud_done_outlined, size: 20, color: c.accentText),
    );
  }
}
