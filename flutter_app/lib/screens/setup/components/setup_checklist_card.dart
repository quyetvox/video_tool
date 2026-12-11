import 'dart:io';
import 'package:flutter/material.dart';
import '../../../core/ai_environment_service.dart';
import '../../../core/runtime_components_service.dart';
import '../../../models/models_status.dart';
import '../../../theme/app_palette.dart';
import '../../../theme/tokens.dart';
import '../../../widgets/ai_setup_dialog.dart';
import '../../../widgets/app_kit.dart';
import '../../../widgets/runtime_components_dialog.dart';
import '../../../widgets/settings_section_card.dart';

class SetupChecklistCard extends StatelessWidget {
  final ModelsStatus status;
  final bool isAiReady;
  final ValueChanged<bool> onAiReadyChanged;

  const SetupChecklistCard({
    super.key,
    required this.status,
    required this.isAiReady,
    required this.onAiReadyChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SettingsSectionCard(
      icon: Icons.fact_check_outlined,
      title: 'Kiểm Tra Trạng Thái Models Offline & Môi Trường',
      padding: const EdgeInsets.all(AppSpace.lg),
      children: [
        _buildCheckItem(context, 'Whisper ASR Model Weights', status.whisperFound),
        _buildCheckItem(context, 'Demucs Music / Voice Separator', status.demucsFound),
        _buildCheckItem(
          context,
          Platform.isMacOS
              ? 'Apple Vision OCR (macOS Native)'
              : 'RapidOCR Engine (ONNX Runtime)',
          status.paddleOcrFound,
        ),
        _buildCheckItem(context, 'Python Runtime (Base Engine)', status.pythonFound),
        const SizedBox(height: AppSpace.xs),
        const AppDivider(),
        const SizedBox(height: AppSpace.xs),
        _buildAiRuntimeCheckItem(context),
        _ComponentCheckItem(
          icon: Icons.movie_creation_outlined,
          title: 'FFmpeg & FFprobe (Xử lý video)',
          subtitle: 'Render, mờ hóa, thumbnail — tải một lần khi chạy app',
          isReady: () => RuntimeComponentsService.isFfmpegReady(),
          installer: (onProgress) =>
              RuntimeComponentsService.downloadAndInstallFfmpeg(onProgress: onProgress),
          dialogTitle: 'Cài Đặt FFmpeg & FFprobe',
          dialogSubtitle: 'Công cụ xử lý video cốt lõi (render, blur, thumbnails)',
          dialogDescription:
              'Để ứng dụng có dung lượng siêu nhẹ, FFmpeg/FFprobe được tách khỏi bộ cài và chỉ tải một lần duy nhất vào thư mục ứng dụng người dùng.',
          dialogBadges: const ['ffmpeg', 'ffprobe'],
        ),
        _ComponentCheckItem(
          icon: Icons.cloud_outlined,
          title: 'Gói Cloud (Google GenAI, GCS, yt-dlp)',
          subtitle: 'Movie Review, Vlog Story, GCS Sync, Media Downloader',
          isReady: () => RuntimeComponentsService.isCloudDepsReady(),
          installer: (onProgress) =>
              RuntimeComponentsService.downloadAndInstallCloudDeps(onProgress: onProgress),
          dialogTitle: 'Cài Đặt Gói Cloud Python',
          dialogSubtitle: 'Thư viện cho các tính năng Google AI & Storage & tải video',
          dialogDescription:
              'Các thư viện cloud (google-genai, google-cloud-storage, google-auth, yt-dlp) được tách khỏi bộ cài và chỉ tải một lần duy nhất khi bạn dùng tính năng liên quan.',
          dialogBadges: const ['Google GenAI', 'GCS Storage', 'yt-dlp'],
        ),
      ],
    );
  }

  Widget _buildCheckItem(BuildContext context, String title, bool isAvailable) {
    final c = context.colors;
    final t = context.text;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
      child: Row(
        children: [
          Icon(
            isAvailable ? Icons.check_circle_outline : Icons.cancel_outlined,
            color: isAvailable ? c.success : c.danger,
            size: 16,
          ),
          const SizedBox(width: AppSpace.sm),
          Expanded(child: Text(title, style: t.body.copyWith(color: c.text))),
          Text(
            isAvailable ? 'Sẵn sàng' : 'Chưa có',
            style: t.bodyStrong.copyWith(
              color: isAvailable ? c.success : c.danger,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAiRuntimeCheckItem(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
      child: Row(
        children: [
          Icon(
            isAiReady ? Icons.check_circle_outline : Icons.warning_amber_rounded,
            color: isAiReady ? c.success : c.warning,
            size: 16,
          ),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Gói AI Nâng Cao (Torch CPU, Demucs, Whisper)',
                  style: t.body.copyWith(fontWeight: FontWeight.w500, color: c.text),
                ),
                Text(
                  'Tải theo yêu cầu để giảm kích thước cài đặt ban đầu',
                  style: t.label.copyWith(color: c.textMuted),
                ),
              ],
            ),
          ),
          if (!isAiReady)
            AppButton.ai(
              icon: Icons.cloud_download_outlined,
              label: 'Cài đặt ngay',
              onPressed: () async {
                final ok = await AiSetupDialog.show(context);
                if (ok) {
                  final ready = await AiEnvironmentService.isAiReady();
                  onAiReadyChanged(ready);
                }
              },
            )
          else
            Text(
              'Sẵn sàng',
              style: t.bodyStrong.copyWith(color: c.success),
            ),
        ],
      ),
    );
  }
}

/// Hàng checklist cho một Runtime Component (FFmpeg / Gói Cloud) —
/// tải lần đầu khi chạy app, thay vì nhúng vào bộ cài.
class _ComponentCheckItem extends StatefulWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool Function() isReady;
  final Future<bool> Function(void Function(double, String) onProgress) installer;
  final String dialogTitle;
  final String dialogSubtitle;
  final String dialogDescription;
  final List<String> dialogBadges;

  const _ComponentCheckItem({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.isReady,
    required this.installer,
    required this.dialogTitle,
    required this.dialogSubtitle,
    required this.dialogDescription,
    required this.dialogBadges,
  });

  @override
  State<_ComponentCheckItem> createState() => _ComponentCheckItemState();
}

class _ComponentCheckItemState extends State<_ComponentCheckItem> {
  bool? _ready;

  @override
  void initState() {
    super.initState();
    _ready = widget.isReady();
  }

  void _refresh() {
    if (mounted) setState(() => _ready = widget.isReady());
  }

  Future<void> _install() async {
    final ok = await RuntimeComponentsDialog.show(
      context,
      RuntimeComponentsDialog(
        title: widget.dialogTitle,
        headerSubtitle: widget.dialogSubtitle,
        description: widget.dialogDescription,
        badges: widget.dialogBadges,
        installer: widget.installer,
      ),
    );
    if (ok) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final ready = _ready ?? false;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
      child: Row(
        children: [
          Icon(
            ready ? Icons.check_circle_outline : Icons.warning_amber_rounded,
            color: ready ? c.success : c.warning,
            size: 16,
          ),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(widget.icon, size: 14, color: c.textSecondary),
                    const SizedBox(width: AppSpace.xs),
                    Expanded(
                      child: Text(
                        widget.title,
                        style: t.body.copyWith(fontWeight: FontWeight.w500, color: c.text),
                      ),
                    ),
                  ],
                ),
                Text(
                  widget.subtitle,
                  style: t.label.copyWith(color: c.textMuted),
                ),
              ],
            ),
          ),
          if (!ready)
            AppButton.ai(
              icon: Icons.cloud_download_outlined,
              label: 'Cài đặt ngay',
              onPressed: _install,
            )
          else
            Text(
              'Sẵn sàng',
              style: t.bodyStrong.copyWith(color: c.success),
            ),
        ],
      ),
    );
  }
}
