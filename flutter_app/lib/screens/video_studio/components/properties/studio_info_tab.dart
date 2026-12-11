import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import '../../../../theme/app_theme.dart';
import '../../../../models/studio_state.dart';
import '../../../../models/video_file.dart';
import '../../../../utils/time_format_utils.dart';

/// 'info' Tab: Detailed video technical metadata and layer counts.
class StudioInfoTab extends StatelessWidget {
  final StudioSnapshot state;
  final VideoFile? video;
  final double duration;
  final double currentTime;
  final String exportResolution;
  final String exportRatio;
  final String exportFps;

  const StudioInfoTab({
    super.key,
    required this.state,
    required this.video,
    required this.duration,
    required this.currentTime,
    required this.exportResolution,
    required this.exportRatio,
    required this.exportFps,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '📊 Thông tin chi tiết video:',
          style: t.label.copyWith(color: c.textSecondary, fontWeight: FontWeight.w600),
        ),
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
              _buildInfoRow(c, t, 'Tên tệp:', video?.basename ?? 'Chưa chọn'),
              _buildInfoRow(c, t, 'Định dạng:', video != null ? p.extension(video!.fullPath).toUpperCase() : 'N/A'),
              _buildInfoRow(c, t, 'Dung lượng:', video != null ? TimeFormatUtils.formatFileSize(video!.sizeBytes) : '0 MB'),
              _buildInfoRow(c, t, 'Thời lượng:', TimeFormatUtils.formatSubtitleTime(duration)),
              _buildInfoRow(c, t, 'Vị trí Playhead:', TimeFormatUtils.formatSubtitleTime(currentTime)),
              _buildInfoRow(c, t, 'Độ phân giải xuất:', exportResolution),
              _buildInfoRow(c, t, 'Tỷ lệ khung hình:', exportRatio),
              _buildInfoRow(c, t, 'Tốc độ khung hình:', exportFps),
            ],
          ),
        ),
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
              Text('Đa lớp (Layers count):', style: t.label.copyWith(color: c.accentText, fontWeight: FontWeight.w600)),
              const SizedBox(height: AppSpace.xs),
              Text('• Lớp phủ hình ảnh: ${state.overlayClips.length} ảnh', style: t.caption.copyWith(color: c.textSecondary)),
              Text('• Nhạc nền / SFX: ${state.audioClips.length} clip', style: t.caption.copyWith(color: c.textSecondary)),
              Text('• Câu phụ đề: ${state.subtitles.length} câu', style: t.caption.copyWith(color: c.textSecondary)),
              Text('• Vùng cắt rác: ${state.cutSegments.length} đoạn', style: t.caption.copyWith(color: c.textSecondary)),
              Text('• Phân đoạn chia: ${state.splitSegments.length} đoạn', style: t.caption.copyWith(color: c.textSecondary)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildInfoRow(AppThemeColors c, AppText t, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xxs),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: t.caption.copyWith(color: c.textSecondary)),
          Text(
            value,
            style: t.mono(size: 10, weight: FontWeight.w500, color: c.text),
          ),
        ],
      ),
    );
  }
}
