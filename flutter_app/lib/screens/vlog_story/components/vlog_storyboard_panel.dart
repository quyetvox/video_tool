import 'package:flutter/material.dart';
import '../../../../theme/app_palette.dart';
import '../../../../theme/app_typography.dart';
import '../../../../theme/tokens.dart';
import '../../../../widgets/app_kit.dart';
import '../controllers/vlog_story_controller.dart';
import '../models/vlog_segment_model.dart';

class VlogStoryboardPanel extends StatefulWidget {
  final VlogStoryState state;
  final VlogStoryController controller;

  const VlogStoryboardPanel({
    super.key,
    required this.state,
    required this.controller,
  });

  @override
  State<VlogStoryboardPanel> createState() => _VlogStoryboardPanelState();
}

class _VlogStoryboardPanelState extends State<VlogStoryboardPanel> {
  final Map<int, TextEditingController> _controllers = {};

  @override
  void didUpdateWidget(covariant VlogStoryboardPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncControllers();
  }

  @override
  void initState() {
    super.initState();
    _syncControllers();
  }

  void _syncControllers() {
    final currentIds = widget.state.segments.map((s) => s.id).toSet();

    // Dọn dẹp controllers không còn tồn tại
    _controllers.removeWhere((id, ctrl) {
      if (!currentIds.contains(id)) {
        ctrl.dispose();
        return true;
      }
      return false;
    });

    // Tạo mới hoặc cập nhật controllers
    for (final seg in widget.state.segments) {
      if (!_controllers.containsKey(seg.id)) {
        _controllers[seg.id] = TextEditingController(text: seg.text);
      } else {
        // Chỉ cập nhật nếu text khác biệt hoàn toàn (được nạp từ file) và không đang focus
        if (_controllers[seg.id]!.text != seg.text && _controllers[seg.id]!.selection.isCollapsed) {
          _controllers[seg.id]!.text = seg.text;
        }
      }
    }
  }

  @override
  void dispose() {
    for (final ctrl in _controllers.values) {
      ctrl.dispose();
    }
    _controllers.clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final segments = widget.state.segments;

    return Container(
      color: c.surface,
      child: Column(
        children: [
          // 1. Header Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: AppSpace.sm),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: c.border)),
            ),
            child: Row(
              children: [
                Icon(Icons.view_timeline_outlined, size: 16, color: c.accentText),
                const SizedBox(width: AppSpace.sm),
                Text(
                  'Bảng Storyboard (${segments.length})',
                  style: t.subtitle.copyWith(color: c.text),
                ),
                const Spacer(),
                IconButton(
                  icon: Icon(Icons.add_circle_outline, size: 20, color: c.accentText),
                  tooltip: 'Thêm phân cảnh',
                  onPressed: () => widget.controller.addSegment(),
                ),
              ],
            ),
          ),

          // 2. Danh Sách Phân Cảnh
          Expanded(
            child: segments.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpace.xl),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.auto_stories_outlined, size: 20, color: c.textMuted),
                          const SizedBox(height: AppSpace.md),
                          Text(
                            'Chưa có kịch bản phân cảnh',
                            style: t.subtitle.copyWith(color: c.textMuted),
                          ),
                          const SizedBox(height: AppSpace.xs),
                          Text(
                            'Nhấn "Tạo Kịch Bản AI" ở cột bên trái để AI xem video và phân cảnh tự động.',
                            textAlign: TextAlign.center,
                            style: t.body.copyWith(color: c.textMuted),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(AppSpace.md),
                    itemCount: segments.length,
                    itemBuilder: (ctx, index) {
                      final seg = segments[index];
                      final ctrl = _controllers[seg.id] ?? TextEditingController(text: seg.text);
                      return _buildSegmentCard(seg, ctrl, c, t);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildSegmentCard(VlogSegment seg, TextEditingController ctrl, AppThemeColors c, AppText t) {
    final isPlaying = widget.state.currentlyPlayingSegmentId == seg.id;

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpace.md),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: c.surfaceRaised,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(
          color: isPlaying
              ? c.accent
              : (seg.isOverBudget ? c.danger.tint(0.5) : c.border),
          width: isPlaying ? 1.5 : 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Card
          Container(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
            decoration: BoxDecoration(
              color: c.surface,
              border: Border(bottom: BorderSide(color: c.border)),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
                  decoration: BoxDecoration(
                    color: c.accent.tint(),
                    borderRadius: BorderRadius.circular(AppRadius.chip),
                  ),
                  child: Text('#${seg.id}', style: t.mono(size: 11, weight: FontWeight.w600, color: c.accentText)),
                ),
                const SizedBox(width: AppSpace.sm),
                Text(
                  seg.formatTimeRange(),
                  style: t.mono(size: 11, weight: FontWeight.w500, color: c.textSecondary),
                ),
                const Spacer(),

                // Word count indicator
                if (seg.isMusicBreak)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
                    decoration: BoxDecoration(
                      color: c.textMuted.tint(),
                      borderRadius: BorderRadius.circular(AppRadius.chip),
                    ),
                    child: Text('🎵 Khoảng thở', style: t.caption.copyWith(color: c.textMuted)),
                  )
                else
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
                    decoration: BoxDecoration(
                      color: seg.isOverBudget
                          ? c.danger.tint()
                          : (seg.isWarningBudget ? c.warning.tint() : c.success.tint()),
                      borderRadius: BorderRadius.circular(AppRadius.chip),
                    ),
                    child: Text(
                      '${seg.wordCount}/${seg.maxWords} từ',
                      style: t.caption.copyWith(
                        fontWeight: FontWeight.w600,
                        color: seg.isOverBudget
                            ? c.danger
                            : (seg.isWarningBudget ? c.warning : c.success),
                      ),
                    ),
                  ),
                const SizedBox(width: AppSpace.xs),
                InkWell(
                  onTap: () => widget.controller.removeSegment(seg.id),
                  child: Icon(Icons.close, size: 16, color: c.textMuted),
                ),
              ],
            ),
          ),

          // Visual Description
          if (seg.visualDesc.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpace.sm, AppSpace.xs, AppSpace.sm, AppSpace.xxs),
              child: Row(
                children: [
                  Icon(Icons.visibility_outlined, size: 14, color: c.textMuted),
                  const SizedBox(width: AppSpace.xs),
                  Expanded(
                    child: Text(
                      seg.visualDesc,
                      style: t.label.copyWith(fontStyle: FontStyle.italic, color: c.textMuted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),

          // Text Field Soạn Thảo (Không giật focus con trỏ)
          Padding(
            padding: const EdgeInsets.all(AppSpace.sm),
            child: AppTextField(
              controller: ctrl,
              maxLines: 2,
              height: 48,
              hint: 'Nhập lời thoại hoặc để trống làm khoảng thở...',
              onChanged: (newText) {
                widget.controller.updateSegmentText(seg.id, newText);
              },
            ),
          ),

          // Footer Card: Nút Nghe Thử TTS
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.sm, 0, AppSpace.sm, AppSpace.sm),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                isPlaying
                    ? AppButton.danger(
                        icon: Icons.stop_circle_outlined,
                        label: 'Dừng',
                        height: AppSize.compact,
                        onPressed: () => widget.controller.previewTts(seg.id, seg.text),
                      )
                    : AppButton.ghost(
                        icon: Icons.volume_up_outlined,
                        label: 'Nghe Thử TTS',
                        height: AppSize.compact,
                        onPressed: seg.text.trim().isEmpty
                            ? null
                            : () => widget.controller.previewTts(seg.id, seg.text),
                      ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
