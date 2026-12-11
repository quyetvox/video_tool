import 'dart:io';
import 'package:flutter/material.dart';
import '../../../models/douyin_video_item.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/app_kit.dart';
import '../../../widgets/video_player_widget.dart';

/// Right Preview Panel for Douyin Downloader screen.
class DouyinPreviewPanel extends StatelessWidget {
  final DouyinVideoItem? selectedItem;
  final String activeProject;
  final ValueChanged<DouyinVideoItem> onDownloadSingle;
  final bool isProbing;
  final String? probeError;
  final VoidCallback? onRetryProbe;

  const DouyinPreviewPanel({
    super.key,
    required this.selectedItem,
    required this.activeProject,
    required this.onDownloadSingle,
    this.isProbing = false,
    this.probeError,
    this.onRetryProbe,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;

    if (selectedItem == null) {
      return Container(
        padding: const EdgeInsets.all(AppSpace.lg),
        alignment: Alignment.center,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.ondemand_video_outlined, size: 20, color: c.textMuted),
            const SizedBox(height: AppSpace.sm),
            Text('Chọn video để xem trước', style: t.body.copyWith(color: c.textMuted)),
          ],
        ),
      );
    }

    final isLocal = selectedItem!.isDownloaded &&
        selectedItem!.localFilePath != null &&
        File(selectedItem!.localFilePath!).existsSync();
    final targetPlayPath = isLocal ? selectedItem!.localFilePath! : selectedItem!.directUrl;

    return Container(
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: c.surface,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.ondemand_video_outlined, size: 16, color: c.accentText),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: Text(
                  'Xem Trước Video — #${selectedItem!.index}',
                  overflow: TextOverflow.ellipsis,
                  style: t.subtitle,
                ),
              ),
              const SizedBox(width: AppSpace.xs),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xxs),
                decoration: BoxDecoration(
                  color: isLocal ? c.success.tint() : c.warning.tint(),
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                  border: Border.all(
                    color: isLocal ? c.success.tint(0.28) : c.warning.tint(0.28),
                    width: 1,
                  ),
                ),
                child: Text(
                  isLocal ? '✓ File Local (src/)' : '⚡ Live Stream CDN',
                  style: t.caption.copyWith(
                    color: isLocal ? c.success : c.warning,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.md),

          // Preview Player (Local File OR Live CDN Stream OR Loading / Error)
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: c.canvasBg,
                borderRadius: BorderRadius.circular(AppRadius.control),
                border: Border.all(color: c.border, width: 1),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.control),
                child: isProbing
                    ? Container(
                        alignment: Alignment.center,
                        padding: const EdgeInsets.all(AppSpace.lg),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            SizedBox(
                              width: 32,
                              height: 32,
                              child: CircularProgressIndicator(strokeWidth: 2.5, color: c.accent),
                            ),
                            const SizedBox(height: AppSpace.lg),
                            Text(
                              '⚡ Đang bóc tách luồng xem trước...',
                              style: t.subtitle,
                            ),
                            const SizedBox(height: AppSpace.xs),
                            Text(
                              'Trích xuất video & âm thanh trực tuyến (Live CDN Stream)...',
                              style: t.label.copyWith(color: c.textMuted),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      )
                    : probeError != null
                        ? Container(
                            alignment: Alignment.center,
                            padding: const EdgeInsets.all(AppSpace.lg),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.warning_amber_rounded, size: 20, color: c.danger),
                                const SizedBox(height: AppSpace.md),
                                Text(
                                  'Không thể bóc tách luồng xem trước',
                                  style: t.subtitle.copyWith(color: c.danger),
                                ),
                                const SizedBox(height: AppSpace.xs),
                                Text(
                                  probeError!,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: t.label.copyWith(color: c.textMuted),
                                ),
                                if (onRetryProbe != null) ...[
                                  const SizedBox(height: AppSpace.md),
                                  AppButton.primary(
                                    label: 'Thử Lại',
                                    icon: Icons.refresh_rounded,
                                    onPressed: onRetryProbe,
                                  ),
                                ],
                              ],
                            ),
                          )
                        : VideoPlayerWidget(
                            key: ValueKey(targetPlayPath),
                            videoPath: targetPlayPath,
                            audioUrl: isLocal ? null : selectedItem!.audioUrl,
                            httpHeaders: isLocal ? null : selectedItem!.httpHeaders,
                            autoPlay: false,
                          ),
              ),
            ),
          ),

          const SizedBox(height: AppSpace.md),

          // Specs Table
          Container(
            padding: const EdgeInsets.all(AppSpace.sm),
            decoration: BoxDecoration(
              color: c.inset,
              borderRadius: BorderRadius.circular(AppRadius.control),
              border: Border.all(color: c.border, width: 1),
            ),
            child: Column(
              children: [
                if (selectedItem!.title != null && selectedItem!.title!.isNotEmpty)
                  _buildSpecRow('Tiêu đề video:', selectedItem!.title!, c, t),
                _buildSpecRow('Tên file tải về:', selectedItem!.filename, c, t),
                _buildSpecRow('Ngày đăng (Timestamp):', selectedItem!.timestampStr ?? 'N/A', c, t),
                _buildSpecRow('Video ID / Hash:', selectedItem!.shortHash, c, t),
                _buildSpecRow('Chất lượng / Bitrate:', selectedItem!.bitrateStr, c, t),
                _buildSpecRow('Lưu về thư mục:', 'resources/$activeProject/src/', c, t),
              ],
            ),
          ),

          const SizedBox(height: AppSpace.md),

          AppButton(
            label: isLocal
                ? '✓ Đã Có Trong src/ (Tải Lại Đè Video #${selectedItem!.index})'
                : 'Tải Ngay Video #${selectedItem!.index} Về src/',
            icon: isLocal ? Icons.check_circle_outline : Icons.download_outlined,
            variant: isLocal ? AppButtonVariant.secondary : AppButtonVariant.primary,
            width: double.infinity,
            height: AppSize.form,
            onPressed: () => onDownloadSingle(selectedItem!),
          ),
        ],
      ),
    );
  }

  Widget _buildSpecRow(String label, String val, AppThemeColors c, AppText t) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xxs),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: t.label.copyWith(color: c.textSecondary)),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            child: Text(
              val,
              textAlign: TextAlign.right,
              overflow: TextOverflow.ellipsis,
              style: t.mono(size: 11, color: c.text),
            ),
          ),
        ],
      ),
    );
  }
}
