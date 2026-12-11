import 'package:flutter/material.dart';
import '../../../../theme/app_theme.dart';
import '../../../../core/studio_state_notifier.dart';
import '../../../../models/studio_state.dart';
import '../../../../models/video_file.dart';
import '../../../../widgets/app_kit.dart';
import 'studio_clip_inspector_card.dart';

/// 'props' Tab: Export settings including filename, speed scaling, resolution, FPS, ratio, and bitrate.
class StudioExportTab extends StatelessWidget {
  final StudioSnapshot state;
  final StudioStateNotifier notifier;
  final VideoFile? video;
  final StudioToolMode toolMode;
  final TextEditingController exportFilenameController;
  final String exportResolution;
  final String exportFps;
  final String exportRatio;
  final String exportBitrate;
  final ValueChanged<String> onResolutionChanged;
  final ValueChanged<String> onFpsChanged;
  final ValueChanged<String> onRatioChanged;
  final ValueChanged<String> onBitrateChanged;
  final VoidCallback onResetDefaultFilename;
  final void Function(double speed) onSpeedChanged;

  const StudioExportTab({
    super.key,
    required this.state,
    required this.notifier,
    required this.video,
    required this.toolMode,
    required this.exportFilenameController,
    required this.exportResolution,
    required this.exportFps,
    required this.exportRatio,
    required this.exportBitrate,
    required this.onResolutionChanged,
    required this.onFpsChanged,
    required this.onRatioChanged,
    required this.onBitrateChanged,
    required this.onResetDefaultFilename,
    required this.onSpeedChanged,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        StudioClipInspectorCard(state: state, notifier: notifier),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Tên file xuất:', style: t.caption.copyWith(color: c.textSecondary)),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
              decoration: BoxDecoration(
                color: c.inset,
                borderRadius: BorderRadius.circular(AppRadius.chip),
                border: Border.all(color: c.border, width: 1),
              ),
              child: Text(
                toolMode == StudioToolMode.merge
                    ? '📁 merge/'
                    : (toolMode == StudioToolMode.cut || toolMode == StudioToolMode.split ? '📁 cut/' : '📁 output/'),
                style: t.mono(size: 10, weight: FontWeight.w600, color: c.accentText),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.xs),
        AppTextField(
          controller: exportFilenameController,
          isMonospace: true,
          height: AppSize.form,
          hint: 'Nhập tên file xuất...',
          prefixIcon: Icon(Icons.movie_creation_outlined, size: 14, color: c.textMuted),
          suffixIcon: AppIconButton(
            icon: Icons.restore_rounded,
            tooltip: 'Khôi phục tên mặc định',
            onPressed: onResetDefaultFilename,
          ),
        ),
        const SizedBox(height: AppSpace.sm),

        // ⚡ Bộ điều chỉnh Tốc độ Video Gốc (Speed Scaling)
        Text('Tốc độ video gốc:', style: t.caption.copyWith(color: c.textSecondary)),
        const SizedBox(height: AppSpace.xs),
        Wrap(
          spacing: AppSpace.xs,
          runSpacing: AppSpace.xs,
          children: [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0].map((speed) {
            final isSelected = (state.videoSpeed - speed).abs() < 0.01;
            return InkWell(
              onTap: () => onSpeedChanged(speed),
              borderRadius: BorderRadius.circular(AppRadius.chip),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
                decoration: BoxDecoration(
                  color: isSelected ? c.accent.tint(0.2) : c.inset,
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                  border: Border.all(
                    color: isSelected ? c.accent : c.border,
                    width: 1,
                  ),
                ),
                child: Text(
                  '${speed}x',
                  style: t.num(
                    size: 10,
                    weight: isSelected ? FontWeight.w600 : FontWeight.w400,
                    color: isSelected ? c.accentText : c.textSecondary,
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: AppSpace.sm),

        Text('Độ phân giải:', style: t.caption.copyWith(color: c.textSecondary)),
        DropdownButton<String>(
          value: exportResolution,
          isExpanded: true,
          dropdownColor: c.surface,
          style: t.label.copyWith(color: c.text),
          items: ['Giữ nguyên (1920x1080)', '1080x1920 (Dọc 9:16)', '1280x720']
              .map((e) => DropdownMenuItem(value: e, child: Text(e)))
              .toList(),
          onChanged: (v) {
            if (v != null) onResolutionChanged(v);
          },
        ),
        const SizedBox(height: AppSpace.sm),

        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('FPS:', style: t.caption.copyWith(color: c.textSecondary)),
                  DropdownButton<String>(
                    value: exportFps,
                    isExpanded: true,
                    dropdownColor: c.surface,
                    style: t.label.copyWith(color: c.text),
                    items: ['30 fps', '60 fps', '24 fps']
                        .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) onFpsChanged(v);
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Tỷ lệ:', style: t.caption.copyWith(color: c.textSecondary)),
                  DropdownButton<String>(
                    value: exportRatio,
                    isExpanded: true,
                    dropdownColor: c.surface,
                    style: t.label.copyWith(color: c.text),
                    items: ['16:9 (Ngang)', '9:16 (Dọc TikTok)', '1:1 (Vuông)']
                        .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) onRatioChanged(v);
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.sm),

        Text('Chất lượng bitrate khi xuất:', style: t.caption.copyWith(color: c.textSecondary)),
        const SizedBox(height: AppSpace.xxs),
        DropdownButton<String>(
          value: exportBitrate,
          isExpanded: true,
          dropdownColor: c.surface,
          style: t.label.copyWith(color: c.text),
          items: const [
            DropdownMenuItem(value: 'auto', child: Text('⚡ Tự động (Khớp theo video gốc - Khuyên dùng)')),
            DropdownMenuItem(value: '6M', child: Text('6.0M (Siêu nét - 2K/4K)')),
            DropdownMenuItem(value: '4M', child: Text('4.0M (Chuẩn nét)')),
            DropdownMenuItem(value: '2.5M', child: Text('2.5M (Trung bình - Cân bằng)')),
            DropdownMenuItem(value: '1.5M', child: Text('1.5M (Tiết kiệm dung lượng)')),
            DropdownMenuItem(value: '0.5M', child: Text('0.5M (Siêu nhẹ - Chia sẻ nhanh)')),
          ],
          onChanged: (v) {
            if (v != null) onBitrateChanged(v);
          },
        ),
      ],
    );
  }
}
