import 'package:flutter/material.dart';
import '../../../../theme/app_palette.dart';
import '../../../../theme/tokens.dart';
import '../../../../utils/time_format_utils.dart';
import '../../../../widgets/app_kit.dart';
import '../controllers/vlog_story_controller.dart';

class VlogSubtitleInspector extends StatefulWidget {
  final VlogStoryState state;
  final VlogStoryController controller;
  final double currentTime;
  final Function(double timeSec)? onSeekToSubtitle;

  const VlogSubtitleInspector({
    super.key,
    required this.state,
    required this.controller,
    required this.currentTime,
    this.onSeekToSubtitle,
  });

  @override
  State<VlogSubtitleInspector> createState() => _VlogSubtitleInspectorState();
}

class _VlogSubtitleInspectorState extends State<VlogSubtitleInspector> {
  final Map<int, TextEditingController> _textControllers = {};

  @override
  void initState() {
    super.initState();
    _syncControllers();
  }

  @override
  void didUpdateWidget(covariant VlogSubtitleInspector oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncControllers();
  }

  void _syncControllers() {
    final currentIds = widget.state.segments.map((s) => s.id).toSet();

    // Xóa controller không còn dùng
    _textControllers.removeWhere((id, ctrl) {
      if (!currentIds.contains(id)) {
        ctrl.dispose();
        return true;
      }
      return false;
    });

    // Tạo mới hoặc cập nhật khi text thay đổi từ bên ngoài (nạp file)
    for (final seg in widget.state.segments) {
      if (!_textControllers.containsKey(seg.id)) {
        _textControllers[seg.id] = TextEditingController(text: seg.text);
      } else {
        if (_textControllers[seg.id]!.text != seg.text && _textControllers[seg.id]!.selection.isCollapsed) {
          _textControllers[seg.id]!.text = seg.text;
        }
      }
    }
  }

  @override
  void dispose() {
    for (final ctrl in _textControllers.values) {
      ctrl.dispose();
    }
    _textControllers.clear();
    super.dispose();
  }

  String _formatTime(double sec) {
    return TimeFormatUtils.formatDuration(sec);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final segments = widget.state.segments;
    final isProcessing = widget.state.isProcessing;

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(
          right: BorderSide(color: c.border),
        ),
      ),
      child: Column(
        children: [
          // ── 1. HEADER TOOLBAR ──
          Container(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: AppSpace.sm),
            decoration: BoxDecoration(
              color: c.surfaceRaised,
              border: Border(bottom: BorderSide(color: c.border)),
            ),
            child: Row(
              children: [
                Icon(Icons.subtitles_outlined, size: 16, color: c.accentText),
                const SizedBox(width: AppSpace.sm),
                Text(
                  'Phụ Đề & Lời Kể (${segments.length})',
                  style: t.subtitle.copyWith(color: c.text),
                ),
                const SizedBox(width: AppSpace.sm),
                if (segments.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
                    decoration: BoxDecoration(
                      color: c.success.tint(),
                      borderRadius: BorderRadius.circular(AppRadius.chip),
                      border: Border.all(color: c.success.tint(0.28)),
                    ),
                    child: Text(
                      'Sẵn sàng Render',
                      style: t.caption.copyWith(color: c.success, fontWeight: FontWeight.w600),
                    ),
                  ),
                const Spacer(),
                // Nút Thêm câu
                IconButton(
                  icon: const Icon(Icons.add_circle_outline, size: 16),
                  tooltip: 'Thêm phân cảnh mới',
                  color: c.accentText,
                  onPressed: isProcessing ? null : () => widget.controller.addSegment(),
                ),
                // Nút Lưu kịch bản
                IconButton(
                  icon: const Icon(Icons.save_outlined, size: 16),
                  tooltip: 'Lưu kịch bản vào workspace',
                  color: c.textSecondary,
                  onPressed: segments.isEmpty || isProcessing ? null : () => widget.controller.saveScriptToDisk(),
                ),
              ],
            ),
          ),

          // ── 2. TABLE HEADER ──
          Container(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: AppSpace.xs),
            decoration: BoxDecoration(
              color: c.inset,
              border: Border(bottom: BorderSide(color: c.border)),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 32,
                  child: Text('#', style: t.label.copyWith(fontWeight: FontWeight.w600, color: c.textMuted)),
                ),
                SizedBox(
                  width: 140,
                  child: Text('Mốc thời gian', style: t.label.copyWith(fontWeight: FontWeight.w600, color: c.textMuted)),
                ),
                Expanded(
                  child: Text('Nội dung lời kể (Click để sửa)', style: t.label.copyWith(fontWeight: FontWeight.w600, color: c.textMuted)),
                ),
                SizedBox(
                  width: 72,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Text('Thao tác', style: t.label.copyWith(fontWeight: FontWeight.w600, color: c.textMuted)),
                  ),
                ),
              ],
            ),
          ),

          // ── 3. TABLE BODY (LIST OF SUBTITLES) ──
          Expanded(
            child: segments.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.speaker_notes_off_outlined, size: 20, color: c.textMuted),
                        const SizedBox(height: AppSpace.sm),
                        Text(
                          'Chưa có kịch bản lời kể cho video này',
                          style: t.subtitle.copyWith(fontWeight: FontWeight.w500, color: c.textSecondary),
                        ),
                        const SizedBox(height: AppSpace.xs),
                        Text(
                          'Bấm "Tạo Kịch Bản AI" bên dưới để bắt đầu',
                          style: t.label.copyWith(color: c.textMuted),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    itemCount: segments.length,
                    padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
                    itemBuilder: (context, index) {
                      final seg = segments[index];
                      final isCurrentActive = widget.currentTime >= seg.start && widget.currentTime < seg.end;
                      final isPlayingTts = widget.state.currentlyPlayingSegmentId == seg.id;
                      final ctrl = _textControllers[seg.id];

                      return Container(
                        margin: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xxs),
                        decoration: BoxDecoration(
                          color: isCurrentActive ? c.accent.tint(0.08) : Colors.transparent,
                          borderRadius: BorderRadius.circular(AppRadius.control),
                          border: Border.all(
                            color: isCurrentActive ? c.accent.tint(0.4) : c.border,
                          ),
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            // # ID
                            SizedBox(
                              width: 24,
                              child: Text(
                                '${seg.id}',
                                style: t.mono(
                                  size: 11,
                                  weight: FontWeight.w600,
                                  color: isCurrentActive ? c.accentText : c.textMuted,
                                ),
                              ),
                            ),

                            // Timestamp Badge (Clickable to Seek)
                            InkWell(
                              borderRadius: BorderRadius.circular(AppRadius.chip),
                              onTap: () => widget.onSeekToSubtitle?.call(seg.start),
                              child: Container(
                                width: 136,
                                padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xs),
                                decoration: BoxDecoration(
                                  color: c.inset,
                                  borderRadius: BorderRadius.circular(AppRadius.chip),
                                  border: Border.all(color: c.border),
                                ),
                                child: Row(
                                  children: [
                                    Icon(Icons.play_circle_outline, size: 14, color: isCurrentActive ? c.accentText : c.textMuted),
                                    const SizedBox(width: AppSpace.xs),
                                    Expanded(
                                      child: Text(
                                        '${_formatTime(seg.start)} - ${_formatTime(seg.end)}',
                                        style: t.mono(
                                          size: 10,
                                          weight: FontWeight.w600,
                                          color: isCurrentActive ? c.accentText : c.text,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: AppSpace.sm),

                            // Editable Text Field
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  AppTextField(
                                    controller: ctrl,
                                    maxLines: 2,
                                    height: 40,
                                    hint: seg.isMusicBreak ? '[Khoảng lặng âm nhạc]' : 'Nhập lời kể...',
                                    onChanged: (newText) {
                                      widget.controller.updateSegmentText(seg.id, newText);
                                    },
                                  ),
                                  const SizedBox(height: AppSpace.xxs),
                                  Row(
                                    children: [
                                      Text(
                                        '${seg.wordCount}/${seg.maxWords} từ (${seg.duration.toStringAsFixed(1)}s)',
                                        style: t.caption.copyWith(
                                          color: seg.wordCount > seg.maxWords ? c.danger : c.textMuted,
                                        ),
                                      ),
                                      if (seg.visualDesc.isNotEmpty) ...[
                                        const SizedBox(width: AppSpace.sm),
                                        Expanded(
                                          child: Text(
                                            '🎬 ${seg.visualDesc}',
                                            style: t.caption.copyWith(color: c.textMuted, fontStyle: FontStyle.italic),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: AppSpace.xs),

                            // Actions: TTS Preview + Delete
                            SizedBox(
                              width: 64,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  IconButton(
                                    icon: Icon(
                                      isPlayingTts ? Icons.graphic_eq : Icons.volume_up_outlined,
                                      size: 16,
                                      color: isPlayingTts ? c.accentText : c.textSecondary,
                                    ),
                                    tooltip: isPlayingTts ? 'Đang phát thử...' : 'Nghe thử câu thoại',
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                                    onPressed: isProcessing ? null : () => widget.controller.previewTts(seg.id, ctrl?.text ?? seg.text),
                                  ),
                                  IconButton(
                                    icon: Icon(Icons.delete_outline, size: 16, color: c.textMuted),
                                    tooltip: 'Xóa câu này',
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                                    onPressed: isProcessing ? null : () => widget.controller.removeSegment(seg.id),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),

          // ── 4. ACTION FOOTER (GENERATE & RESUME RENDER) ──
          Container(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: AppSpace.sm),
            decoration: BoxDecoration(
              color: c.surface,
              border: Border(top: BorderSide(color: c.border)),
            ),
            child: Row(
              children: [
                // Secondary: Sinh kịch bản AI (Hoặc tạo lại)
                AppButton.ai(
                  onPressed: isProcessing ? null : () => widget.controller.generateScript(),
                  icon: Icons.auto_awesome_outlined,
                  label: segments.isEmpty ? 'Tạo Kịch Bản AI' : 'Tạo Lại Kịch Bản',
                ),
                const Spacer(),

                // Primary CTA: Tiếp Tục / Resume Render Video
                AppButton.primary(
                  onPressed: (segments.isEmpty || isProcessing)
                      ? null
                      : () => widget.controller.renderFinalVideo(),
                  icon: Icons.movie_creation_outlined,
                  label: 'Tiếp Tục Render (Resume)',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
