import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import '../../../../core/python_bridge.dart';
import '../../../../theme/app_theme.dart';
import '../../../../widgets/app_kit.dart';
import '../models/movie_review_model.dart';
import 'scene_picker_dialog.dart';

class ReviewStoryboardCard extends StatefulWidget {
  final ScriptSegment segment;
  final String projectName;
  final String videoName;
  final String? workspacePath;
  final double ttsSpeed;
  final List<SceneMeta> availableScenes;
  final bool isPlayingTts;
  final ValueChanged<String> onTextChanged;
  final ValueChanged<SceneMeta> onAddScene;
  final ValueChanged<int> onRemoveScene;
  final VoidCallback onDeleteSegment;
  final VoidCallback onPreviewTts;
  final VoidCallback onSplitSegment;
  final VoidCallback onMergeWithNext;

  const ReviewStoryboardCard({
    super.key,
    required this.segment,
    required this.projectName,
    required this.videoName,
    this.workspacePath,
    required this.ttsSpeed,
    required this.availableScenes,
    this.isPlayingTts = false,
    required this.onTextChanged,
    required this.onAddScene,
    required this.onRemoveScene,
    required this.onDeleteSegment,
    required this.onPreviewTts,
    required this.onSplitSegment,
    required this.onMergeWithNext,
  });

  @override
  State<ReviewStoryboardCard> createState() => _ReviewStoryboardCardState();
}

class _ReviewStoryboardCardState extends State<ReviewStoryboardCard> {
  late final TextEditingController _textController;

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController(text: widget.segment.voiceoverText);
  }

  @override
  void didUpdateWidget(covariant ReviewStoryboardCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.segment.voiceoverText != widget.segment.voiceoverText &&
        _textController.text != widget.segment.voiceoverText) {
      _textController.text = widget.segment.voiceoverText;
    }
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  String get _resolvedWorkspacePath {
    if (widget.workspacePath != null && widget.workspacePath!.isNotEmpty) {
      return widget.workspacePath!;
    }
    final root = PythonBridge.resolveRootDir();
    final safeName = p.withoutExtension(widget.videoName).replaceAll(RegExp(r'[^\w\-]+'), '_');
    return p.join(root, 'resources', widget.projectName, 'workspace', 'movie_review', safeName);
  }

  Color _getSectionColor(String section, AppThemeColors c) {
    switch (section.toLowerCase()) {
      case 'hook':
        return c.warning;
      case 'review':
        return c.ai;
      case 'outro':
        return c.success;
      case 'storytelling':
      default:
        return c.accentText;
    }
  }

  String _getSectionLabel(String section) {
    switch (section.toLowerCase()) {
      case 'hook':
        return '🪝 Hook (Mở bài 5%)';
      case 'review':
        return '🔍 Đánh giá (Review 20%)';
      case 'outro':
        return '🎬 Kết luận (Outro 5%)';
      case 'storytelling':
      default:
        return '📖 Kể chuyện (Story 70%)';
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final sectionColor = _getSectionColor(widget.segment.section, c);

    final words = widget.segment.voiceoverText.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
    final wpm = 140.0 * widget.ttsSpeed;
    final estSec = wpm > 0 ? (words / wpm) * 60.0 : 0.0;

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpace.md),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: c.border, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: AppSpace.sm),
            decoration: BoxDecoration(
              color: c.surfaceRaised,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.card)),
              border: Border(bottom: BorderSide(color: c.border, width: 1)),
            ),
            child: Row(
              children: [
                // Tag Phân đoạn
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xxs),
                  decoration: BoxDecoration(
                    color: sectionColor.tint(),
                    borderRadius: BorderRadius.circular(AppRadius.chip),
                    border: Border.all(color: sectionColor.tint(0.28), width: 1),
                  ),
                  child: Text(
                    _getSectionLabel(widget.segment.section),
                    style: t.caption.copyWith(fontWeight: FontWeight.w600, color: sectionColor),
                  ),
                ),
                const SizedBox(width: AppSpace.sm),
                if (widget.segment.episode != null) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
                    decoration: BoxDecoration(
                      color: c.accent.tint(),
                      borderRadius: BorderRadius.circular(AppRadius.chip),
                    ),
                    child: Text(
                      'Tập ${widget.segment.episode}',
                      style: t.caption.copyWith(fontWeight: FontWeight.w600, color: c.accentText),
                    ),
                  ),
                  const SizedBox(width: AppSpace.xs),
                ],
                Text(
                  'Câu #${widget.segment.id.toString().padLeft(2, '0')}',
                  style: t.bodyStrong,
                ),
                const Spacer(),

                // Thống kê số chữ & thời lượng của câu
                Text(
                  '$words chữ (~${estSec.toStringAsFixed(1)}s)',
                  style: t.label.copyWith(color: c.textSecondary),
                ),
                const SizedBox(width: AppSpace.md),

                // 1. Nút Nghe thử TTS
                AppIconButton(
                  icon: widget.isPlayingTts ? Icons.stop_circle_outlined : Icons.volume_up_outlined,
                  size: 16,
                  color: widget.isPlayingTts ? c.warning : c.accentText,
                  tooltip: widget.isPlayingTts ? 'Dừng phát âm thanh' : 'Nghe thử giọng đọc câu này',
                  onPressed: widget.onPreviewTts,
                ),
                const SizedBox(width: AppSpace.xs),

                // 2. Nút Tách phân cảnh
                AppIconButton(
                  icon: Icons.call_split_rounded,
                  size: 16,
                  color: c.textSecondary,
                  tooltip: 'Tách phân cảnh (Split câu thoại)',
                  onPressed: widget.onSplitSegment,
                ),
                const SizedBox(width: AppSpace.xs),

                // 3. Nút Gộp với phân cảnh kế tiếp
                AppIconButton(
                  icon: Icons.merge_type_rounded,
                  size: 16,
                  color: c.textSecondary,
                  tooltip: 'Gộp với phân cảnh tiếp theo',
                  onPressed: widget.onMergeWithNext,
                ),
                const SizedBox(width: AppSpace.xs),

                // 4. Xóa câu thoại
                AppIconButton(
                  icon: Icons.delete_outline,
                  size: 16,
                  color: c.danger,
                  tooltip: 'Xóa phân cảnh này',
                  onPressed: widget.onDeleteSegment,
                ),
              ],
            ),
          ),

          // Soạn thảo câu thoại (Preserves cursor)
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.md, AppSpace.sm, AppSpace.md, AppSpace.sm),
            child: AppTextField(
              controller: _textController,
              maxLines: null,
              style: t.subtitle.copyWith(fontWeight: FontWeight.w400, height: 1.4),
              hint: 'Nhập câu thoại voiceover cho phân cảnh này...',
              onChanged: widget.onTextChanged,
            ),
          ),

          // Dải thumbnail cảnh minh họa (scenes_to_use)
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.md, 0, AppSpace.md, AppSpace.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'Cảnh ghép minh họa (${widget.segment.scenesToUse.length}):',
                      style: t.label.copyWith(color: c.textSecondary),
                    ),
                    const Spacer(),
                    // Nút Thêm Cảnh
                    InkWell(
                      onTap: () {
                        showDialog(
                          context: context,
                          builder: (ctx) => ScenePickerDialog(
                            availableScenes: widget.availableScenes,
                            videoName: widget.videoName,
                            projectName: widget.projectName,
                            workspacePath: _resolvedWorkspacePath,
                            onSceneSelected: widget.onAddScene,
                          ),
                        );
                      },
                      borderRadius: BorderRadius.circular(AppRadius.chip),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.add_photo_alternate_outlined, size: 14, color: c.accentText),
                            const SizedBox(width: AppSpace.xs),
                            Text(
                              '+ Thêm cảnh',
                              style: t.label.copyWith(fontWeight: FontWeight.w600, color: c.accentText),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.sm),

                // Danh sách ngang các thumbnail cảnh
                if (widget.segment.scenesToUse.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: AppSpace.md),
                    decoration: BoxDecoration(
                      color: c.inset,
                      borderRadius: BorderRadius.circular(AppRadius.control),
                      border: Border.all(color: c.border, width: 1),
                    ),
                    child: Center(
                      child: Text(
                        'Chưa gán cảnh minh họa. Bấm "+ Thêm cảnh" để chọn từ kho ảnh.',
                        style: t.label.copyWith(color: c.textMuted),
                      ),
                    ),
                  )
                else
                  SizedBox(
                    height: 72,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: widget.segment.scenesToUse.length,
                      separatorBuilder: (_, __) => const SizedBox(width: AppSpace.sm),
                      itemBuilder: (context, idx) {
                        final sc = widget.segment.scenesToUse[idx];
                        final imgFile = sc.resolveKeyframeFile(_resolvedWorkspacePath);

                        return Container(
                          width: 105,
                          decoration: BoxDecoration(
                            color: c.surfaceRaised,
                            borderRadius: BorderRadius.circular(AppRadius.control),
                            border: Border.all(color: c.border, width: 1),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              if (imgFile.existsSync())
                                Image.file(imgFile, fit: BoxFit.cover)
                              else
                                Container(
                                  color: c.canvasBg,
                                  child: Center(
                                    child: Icon(Icons.movie_outlined, size: 20, color: c.textMuted),
                                  ),
                                ),

                              // Label Scene & Delete button
                              Positioned(
                                top: AppSpace.xxs,
                                right: AppSpace.xxs,
                                child: InkWell(
                                  onTap: () => widget.onRemoveScene(sc.sceneId),
                                  child: Container(
                                    padding: const EdgeInsets.all(AppSpace.xxs),
                                    decoration: BoxDecoration(
                                      color: c.canvasBg.withOpacity(0.75),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.close_rounded,
                                      size: 12,
                                      color: Colors.white, // ui-exempt: icon over dark video keyframe
                                    ),
                                  ),
                                ),
                              ),

                              Positioned(
                                left: 0,
                                right: 0,
                                bottom: 0,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
                                  color: c.canvasBg.withOpacity(0.8),
                                  child: Text(
                                    '#${sc.sceneId} (${sc.startSec.toStringAsFixed(0)}s)',
                                    style: t.caption.copyWith(
                                      color: Colors.white, // ui-exempt: text over dark video keyframe
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ],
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
}
