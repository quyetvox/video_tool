import 'package:flutter/material.dart';
import '../../../theme/app_theme.dart';
import '../../../core/studio_state_notifier.dart';
import '../../../models/studio_state.dart';
import '../../../utils/time_format_utils.dart';
import '../../../widgets/app_kit.dart';
import '../../../widgets/timecode_input_widget.dart';

/// Center Tools Panel supporting CUT, SPLIT, MERGE, and COMPOSITE modes.
class StudioToolsPanel extends StatelessWidget {
  final StudioToolMode mode;
  final StudioSnapshot state;
  final StudioStateNotifier notifier;
  final double duration;
  final double currentTime;
  final bool overwriteOriginalCut;
  final ValueChanged<bool> onOverwriteOriginalCutChanged;

  const StudioToolsPanel({
    super.key,
    required this.mode,
    required this.state,
    required this.notifier,
    required this.duration,
    required this.currentTime,
    required this.overwriteOriginalCut,
    required this.onOverwriteOriginalCutChanged,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    switch (mode) {
      case StudioToolMode.cut:
        return _buildCutPanel(context, c, t);
      case StudioToolMode.split:
        return _buildSplitPanel(context, c, t);
      case StudioToolMode.merge:
        return _buildMergePanel(context, c, t);
      case StudioToolMode.composite:
        return _buildCompositePanel(context, c, t);
    }
  }

  Widget _buildCutPanel(BuildContext context, AppThemeColors c, AppText t) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '✂️ Chọn đoạn rác:',
                overflow: TextOverflow.ellipsis,
                style: t.label.copyWith(color: c.danger, fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(width: AppSpace.xs),
            InkWell(
              onTap: () => notifier.toggleCutBoxVisible(),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
                decoration: BoxDecoration(
                  color: state.showCutBox ? c.danger.tint() : c.inset,
                  border: Border.all(color: state.showCutBox ? c.danger.tint(0.28) : c.border),
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                ),
                child: Row(
                  children: [
                    Icon(state.showCutBox ? Icons.visibility : Icons.visibility_off, size: 11, color: state.showCutBox ? c.danger : c.textMuted),
                    const SizedBox(width: AppSpace.xxs),
                    Text(state.showCutBox ? 'Đang hiện' : 'Đã ẩn', style: t.caption.copyWith(color: state.showCutBox ? c.danger : c.textMuted)),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.xs),

        // Quick Preset Buttons
        Row(
          children: [
            Expanded(
              child: AppButton.secondary(
                icon: Icons.location_on,
                label: '10s Playhead',
                height: AppSize.compact,
                fontSize: 10,
                onPressed: () => notifier.setCutRange(currentTime, (currentTime + 10.0).clamp(0.0, duration)),
              ),
            ),
            const SizedBox(width: AppSpace.xs),
            Expanded(
              child: AppButton.secondary(
                icon: Icons.timer,
                label: '10s đầu',
                height: AppSize.compact,
                fontSize: 10,
                onPressed: () => notifier.setCutRange(0.0, 10.0.clamp(0.0, duration)),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.xs),

        // Timecode Inputs
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Bắt đầu:', style: t.caption.copyWith(color: c.textSecondary)),
                  const SizedBox(height: AppSpace.xxs),
                  TimecodeInputWidget(
                    value: state.currentJunkStart,
                    maxValue: duration,
                    onChanged: (val) => notifier.setCutRange(val, state.currentJunkEnd),
                    onSetFromPlayhead: () => notifier.setCutRange(currentTime, state.currentJunkEnd),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpace.xs),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Kết thúc:', style: t.caption.copyWith(color: c.textSecondary)),
                  const SizedBox(height: AppSpace.xxs),
                  TimecodeInputWidget(
                    value: state.currentJunkEnd,
                    maxValue: duration,
                    onChanged: (val) => notifier.setCutRange(state.currentJunkStart, val),
                    onSetFromPlayhead: () => notifier.setCutRange(state.currentJunkStart, currentTime),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.xs),

        AppActionButton(
          icon: Icons.add,
          label: '+ Thêm đoạn rác này',
          color: c.accentText,
          isFullWidth: true,
          fontSize: 11,
          onPressed: () => notifier.addCutSegment(state.currentJunkStart, state.currentJunkEnd),
        ),
        const SizedBox(height: 6),

        Text('Danh sách đoạn rác (${state.cutSegments.length})', style: TextStyle(color: c.textSecondary, fontSize: 10, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),

        Expanded(
          child: state.cutSegments.isEmpty
              ? Center(
                  child: Text('Chưa thêm đoạn rác nào', style: TextStyle(color: c.textMuted, fontSize: 10)),
                )
              : ListView.builder(
                  itemCount: state.cutSegments.length,
                  itemBuilder: (ctx, idx) {
                    final seg = state.cutSegments[idx];
                    return Container(
                      margin: const EdgeInsets.only(bottom: 3),
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                      decoration: BoxDecoration(
                        color: c.inset,
                        borderRadius: BorderRadius.circular(AppRadius.chip),
                        border: Border.all(color: c.border, width: 1),
                      ),
                      child: Row(
                        children: [
                          Text('${idx + 1}.', style: t.num(size: 10, weight: FontWeight.w600, color: c.danger)),
                          const SizedBox(width: AppSpace.xs),
                          Expanded(
                            child: Text(
                              '${TimeFormatUtils.formatSubtitleTime(seg.start)} ➔ ${TimeFormatUtils.formatSubtitleTime(seg.end)}',
                              style: t.mono(size: 10, color: c.text),
                            ),
                          ),
                          AppIconButton(
                            icon: Icons.close,
                            size: 11,
                            buttonSize: 20,
                            color: c.textMuted,
                            onPressed: () => notifier.removeCutSegment(seg.id),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
        const SizedBox(height: 4),

        // Overwrite Original Checkbox
        AppCheckboxRow(
          value: overwriteOriginalCut,
          activeColor: c.danger,
          label: overwriteOriginalCut ? 'Ghi đè file gốc src/' : 'Lưu vào cut/ (Giữ video gốc)',
          labelStyle: t.caption.copyWith(
            color: overwriteOriginalCut ? c.danger : c.success,
          ),
          onChanged: (val) => onOverwriteOriginalCutChanged(val ?? false),
        ),
      ],
    );
  }

  Widget _buildSplitPanel(BuildContext context, AppThemeColors c, AppText t) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('🔀 Chia clip tại vị trí con trỏ Playhead:', style: t.bodyStrong.copyWith(color: c.accentText)),
        const SizedBox(height: AppSpace.xs),
        Container(
          padding: const EdgeInsets.all(AppSpace.sm),
          decoration: BoxDecoration(
            color: c.inset,
            borderRadius: BorderRadius.circular(AppRadius.control),
            border: Border.all(color: c.border),
          ),
          child: Row(
            children: [
              Text('Vị trí chia: ', style: t.label.copyWith(color: c.textSecondary)),
              Text(
                TimeFormatUtils.formatSubtitleTime(currentTime),
                style: t.mono(size: 12, weight: FontWeight.w600, color: c.text),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.sm),

        AppButton.primary(
          icon: Icons.splitscreen,
          label: 'Chia đôi clip tại đây (Lưu vào cut/)',
          width: double.infinity,
          height: AppSize.control,
          fontSize: 11,
          onPressed: () => notifier.addSplitAt(currentTime, duration),
        ),
        const SizedBox(height: AppSpace.sm),

        Text('Các phân đoạn đã chia (${state.splitSegments.length})', style: t.label.copyWith(color: c.textSecondary, fontWeight: FontWeight.w600)),
        const SizedBox(height: AppSpace.xs),

        Expanded(
          child: state.splitSegments.isEmpty
              ? Center(
                  child: Text('Chưa có điểm chia nào. Đặt Playhead và bấm Chia đôi clip.', style: t.label.copyWith(color: c.textMuted)),
                )
              : ListView.builder(
                  itemCount: state.splitSegments.length,
                  itemBuilder: (ctx, idx) {
                    final seg = state.splitSegments[idx];
                    return Container(
                      margin: const EdgeInsets.only(bottom: AppSpace.xs),
                      padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
                      decoration: BoxDecoration(
                        color: c.inset,
                        borderRadius: BorderRadius.circular(AppRadius.chip),
                        border: Border.all(color: c.border),
                      ),
                      child: Row(
                        children: [
                          Text(seg.name, style: t.label.copyWith(color: c.info, fontWeight: FontWeight.w600)),
                          const SizedBox(width: AppSpace.sm),
                          Text('${TimeFormatUtils.formatSubtitleTime(seg.start)} - ${TimeFormatUtils.formatSubtitleTime(seg.end)}', style: t.label.copyWith(color: c.textSecondary)),
                          const Spacer(),
                          AppIconButton(
                            icon: Icons.close,
                            size: 12,
                            buttonSize: 20,
                            color: c.textMuted,
                            onPressed: () => notifier.removeSplitSegment(seg.id),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildMergePanel(BuildContext context, AppThemeColors c, AppText t) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('🥞 Danh sách video cần ghép (${state.mergePlaylist.length} file):', style: t.bodyStrong.copyWith(color: c.success)),
        const SizedBox(height: AppSpace.xs),
        Text('💡 Click video ở sidebar bên trái để thêm vào danh sách ghép (Lưu vào merge/)', style: t.label.copyWith(color: c.textMuted)),
        const SizedBox(height: AppSpace.sm),

        Expanded(
          child: state.mergePlaylist.isEmpty
              ? Center(
                  child: Text('Danh sách ghép đang trống', style: t.label.copyWith(color: c.textMuted)),
                )
              : ReorderableListView.builder(
                  buildDefaultDragHandles: false,
                  itemCount: state.mergePlaylist.length,
                  onReorder: (oldIdx, newIdx) {
                    notifier.reorderMergeItem(oldIdx, newIdx);
                  },
                  itemBuilder: (ctx, idx) {
                    final item = state.mergePlaylist[idx];
                    return Container(
                      key: ValueKey(item.id),
                      margin: const EdgeInsets.only(bottom: AppSpace.xs),
                      padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
                      decoration: BoxDecoration(
                        color: c.inset,
                        borderRadius: BorderRadius.circular(AppRadius.chip),
                        border: Border.all(color: c.border),
                      ),
                      child: Row(
                        children: [
                          ReorderableDragStartListener(
                            index: idx,
                            child: Icon(Icons.drag_handle, size: 14, color: c.textMuted),
                          ),
                          const SizedBox(width: AppSpace.sm),
                          Text('${idx + 1}.', style: t.num(size: 11, weight: FontWeight.w600, color: c.accentText)),
                          const SizedBox(width: AppSpace.sm),
                          Expanded(
                            child: Text(
                              item.name,
                              style: t.label.copyWith(color: c.text),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Text(
                            TimeFormatUtils.formatSubtitleTime(item.duration),
                            style: t.caption.copyWith(color: c.textMuted),
                          ),
                          const SizedBox(width: 6),
                          AppIconButton(
                            icon: Icons.close,
                            size: 12,
                            buttonSize: 20,
                            color: c.textMuted,
                            onPressed: () => notifier.removeMergeItem(item.id),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildCompositePanel(BuildContext context, AppThemeColors c, AppText t) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('🎬 Biên Tập & Xuất Bản Đa Lớp:', style: t.bodyStrong.copyWith(color: c.accentText)),
        const SizedBox(height: AppSpace.xs),
        Text('💡 Phối trộn Video + Lớp phủ ảnh + Nhạc nền + SFX + Subtitles thành một video hoàn chỉnh.', style: t.label.copyWith(color: c.textSecondary)),
        const SizedBox(height: AppSpace.sm),

        Container(
          padding: const EdgeInsets.all(AppSpace.sm),
          decoration: BoxDecoration(
            color: c.inset,
            borderRadius: BorderRadius.circular(AppRadius.control),
            border: Border.all(color: c.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('• Track Lớp Phủ: ${state.overlayTracks.length} track (${state.overlayClips.length} ảnh)', style: t.label.copyWith(color: c.info)),
              const SizedBox(height: AppSpace.xs),
              Text('• Track Âm Thanh: ${state.audioTracks.length} track (${state.audioClips.length} clip)', style: t.label.copyWith(color: c.success)),
              const SizedBox(height: AppSpace.xs),
              Text('• Phụ Đề: ${state.subtitles.length} câu', style: t.label.copyWith(color: c.accentText)),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.sm),
        const Spacer(),
        Container(
          padding: const EdgeInsets.all(AppSpace.sm),
          decoration: BoxDecoration(
            color: c.accent.tint(),
            borderRadius: BorderRadius.circular(AppRadius.control),
            border: Border.all(color: c.accent.tint(0.28)),
          ),
          child: Row(
            children: [
              Icon(Icons.info_outline, size: 14, color: c.accentText),
              const SizedBox(width: AppSpace.xs),
              Expanded(
                child: Text(
                  'Bấm nút "Xuất video" ở góc phải để render bản phối đa lớp vào output/.',
                  style: t.caption.copyWith(color: c.accentText),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
