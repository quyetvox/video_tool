import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import '../../../theme/app_theme.dart';
import '../../../utils/time_format_utils.dart';
import '../../../widgets/app_kit.dart';
import '../models/html_to_video_models.dart';

class HtmlPropertiesInspector extends StatelessWidget {
  final String htmlPath;
  final String outputPath;
  final int width;
  final int height;
  final double fps;
  final String durationStr;
  final String numWorkers;
  final String codec;
  final HtmlAudioSourceMode audioSourceMode;
  final String scriptPath;
  final String audioPath;
  final bool burnSubtitles;
  final bool isRunning;
  final bool isCompleted;
  final VoidCallback onStartRender;
  final VoidCallback onOpenOutputFile;
  final VoidCallback onOpenOutputFolder;

  const HtmlPropertiesInspector({
    super.key,
    required this.htmlPath,
    required this.outputPath,
    required this.width,
    required this.height,
    required this.fps,
    required this.durationStr,
    required this.numWorkers,
    required this.codec,
    required this.audioSourceMode,
    required this.scriptPath,
    required this.audioPath,
    required this.burnSubtitles,
    required this.isRunning,
    required this.isCompleted,
    required this.onStartRender,
    required this.onOpenOutputFile,
    required this.onOpenOutputFolder,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final outFile = outputPath.isNotEmpty ? File(outputPath) : null;
    final outExists = outFile != null && outFile.existsSync();
    final outSizeStr = outExists ? TimeFormatUtils.formatFileSize(outFile.lengthSync()) : '--';

    String modeLabel;
    switch (audioSourceMode) {
      case HtmlAudioSourceMode.autoScript:
        modeLabel = 'Tự động từ Kịch bản';
        break;
      case HtmlAudioSourceMode.manualAudio:
        modeLabel = 'Ghép Audio/Sub sẵn';
        break;
      case HtmlAudioSourceMode.videoOnly:
        modeLabel = 'Chỉ Hình ảnh HTML';
        break;
    }

    return Container(
      color: c.surface,
      child: Column(
        children: [
          // ── HEADER 40PX ──
          Container(
            height: AppSize.bar,
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
            decoration: BoxDecoration(
              color: c.inset,
              border: Border(bottom: BorderSide(color: c.border)),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline_rounded, size: 14, color: c.textSecondary),
                const SizedBox(width: AppSpace.xs),
                Text(
                  'THUỘC TÍNH & ĐẦU RA',
                  style: t.label.copyWith(
                    fontWeight: FontWeight.w600,
                    color: c.text,
                    letterSpacing: 0.4,
                  ),
                ),
              ],
            ),
          ),

          // ── BODY ──
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(AppSpace.md),
              children: [
                Text(
                  'THÔNG SỐ KẾT XUẤT (RENDER SPEC)',
                  style: t.caption.copyWith(
                    color: c.textSecondary,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: AppSpace.sm),
                _buildInfoRow(c, t, 'File HTML', htmlPath.isNotEmpty ? p.basename(htmlPath) : 'Chưa chọn'),
                _buildInfoRow(c, t, 'File Đích', outputPath.isNotEmpty ? p.basename(outputPath) : 'Chưa đặt'),
                _buildInfoRow(c, t, 'Độ Phân Giải', '${width}x$height px'),
                _buildInfoRow(c, t, 'Khung Hình', '${fps.toInt()} FPS'),
                _buildInfoRow(c, t, 'Thời Lượng', '${durationStr}s'),
                _buildInfoRow(
                  c,
                  t,
                  'Đa Luồng',
                  numWorkers == '0' ? 'Auto Scene Workers' : '$numWorkers Workers',
                ),
                _buildInfoRow(c, t, 'Video Codec', codec == 'libx264' ? 'H.264 (MP4)' : 'H.265 (HEVC)'),
                Divider(color: c.border, height: 20),
                Text(
                  'ÂM THANH & PHỤ ĐỀ',
                  style: t.caption.copyWith(
                    color: c.textSecondary,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: AppSpace.sm),
                _buildInfoRow(c, t, 'Chế Độ Audio', modeLabel),
                if (audioSourceMode == HtmlAudioSourceMode.autoScript)
                  _buildInfoRow(
                    c,
                    t,
                    'File Kịch Bản',
                    scriptPath.isNotEmpty ? p.basename(scriptPath) : 'Chưa chọn',
                  ),
                if (audioSourceMode == HtmlAudioSourceMode.manualAudio)
                  _buildInfoRow(
                    c,
                    t,
                    'File Audio',
                    audioPath.isNotEmpty ? p.basename(audioPath) : 'Chưa chọn',
                  ),
                _buildInfoRow(c, t, 'Đốt Phụ Đề', burnSubtitles ? 'Bật (Hardsub)' : 'Tắt'),
                Divider(color: c.border, height: 20),
                Text(
                  'KẾT QUẢ FILE MP4',
                  style: t.caption.copyWith(
                    color: c.textSecondary,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: AppSpace.sm),
                _buildInfoRow(c, t, 'Trạng Thái', outExists ? 'Đã có file MP4' : 'Chưa xuất'),
                _buildInfoRow(c, t, 'Dung Lượng', outSizeStr),
                const SizedBox(height: AppSpace.md),
                AppButton.primary(
                  icon: Icons.movie_creation_rounded,
                  label: isRunning ? 'Đang Kết Xuất...' : 'Xuất Video MP4',
                  isLoading: isRunning,
                  height: AppSize.form,
                  onPressed: (htmlPath.isNotEmpty && !isRunning) ? onStartRender : null,
                ),
                if (outExists) ...[
                  const SizedBox(height: AppSpace.sm),
                  AppButton.secondary(
                    icon: Icons.play_circle_outline_rounded,
                    label: 'Mở Bằng Trình Phát Hệ Thống',
                    height: AppSize.control,
                    onPressed: onOpenOutputFile,
                  ),
                  const SizedBox(height: AppSpace.xs),
                  AppButton.ghost(
                    icon: Icons.folder_open_rounded,
                    label: 'Hiển Thị Trong Thư Mục',
                    height: AppSize.control,
                    onPressed: onOpenOutputFolder,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(AppThemeColors c, AppText t, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 88,
            child: Text(
              label,
              style: t.label.copyWith(color: c.textSecondary),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: t.label.copyWith(
                color: c.text,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

