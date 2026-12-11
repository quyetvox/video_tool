import 'package:flutter/material.dart';
import '../theme/app_palette.dart';
import '../theme/tokens.dart';
import 'app_kit.dart';

/// Dialog cài đặt Runtime Component (FFmpeg / Gói Cloud Python) — tải lần đầu
/// khi chạy app. Parameterized version của [AiSetupDialog].
class RuntimeComponentsDialog extends StatefulWidget {
  final String title;
  final String headerSubtitle;
  final String description;
  final List<String> badges;
  final Future<bool> Function(void Function(double progress, String message) onProgress) installer;

  const RuntimeComponentsDialog({
    super.key,
    required this.title,
    required this.headerSubtitle,
    required this.description,
    required this.badges,
    required this.installer,
  });

  static Future<bool> show(BuildContext context, RuntimeComponentsDialog dialog) async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => dialog,
    );
    return result ?? false;
  }

  @override
  State<RuntimeComponentsDialog> createState() => _RuntimeComponentsDialogState();
}

class _RuntimeComponentsDialogState extends State<RuntimeComponentsDialog> {
  bool _isProcessing = false;
  double _progress = 0.0;
  String _statusText = '';
  bool _isSuccess = false;

  @override
  void initState() {
    super.initState();
    _statusText = 'Chưa cài đặt. Sẽ tải một lần duy nhất vào thư mục ứng dụng người dùng.';
  }

  Future<void> _startDownload() async {
    setState(() {
      _isProcessing = true;
      _progress = 0.05;
      _statusText = 'Đang khởi tạo kết nối tải...';
    });

    final success = await widget.installer((p, msg) {
      if (mounted) {
        setState(() {
          _progress = p;
          _statusText = msg;
        });
      }
    });

    if (mounted) {
      setState(() {
        _isProcessing = false;
        _isSuccess = success;
        if (success) _statusText = '🎉 Cài đặt thành công!';
      });
      if (success) {
        Future.delayed(const Duration(milliseconds: 1200), () {
          if (mounted) Navigator.of(context).pop(true);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;

    return Dialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: c.border, width: 1),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: AppSpace.xl, vertical: AppSpace.lg),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 580),
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: c.ai.tint(),
                      borderRadius: BorderRadius.circular(AppRadius.control),
                    ),
                    child: Icon(Icons.cloud_download_outlined, color: c.ai, size: 20),
                  ),
                  const SizedBox(width: AppSpace.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.title, style: t.heading.copyWith(color: c.text)),
                        const SizedBox(height: AppSpace.xxs),
                        Text(
                          widget.headerSubtitle,
                          style: t.body.copyWith(color: c.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  if (!_isProcessing)
                    AppIconButton(
                      icon: Icons.close_rounded,
                      tooltip: 'Đóng',
                      onPressed: () => Navigator.of(context).pop(false),
                    ),
                ],
              ),
              const SizedBox(height: AppSpace.lg),
              const AppDivider(),
              const SizedBox(height: AppSpace.lg),
              Container(
                padding: const EdgeInsets.all(AppSpace.md),
                decoration: BoxDecoration(
                  color: c.surfaceRaised,
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  border: Border.all(color: c.border, width: 1),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.info_outline, size: 16, color: c.info),
                        const SizedBox(width: AppSpace.sm),
                        Text(
                          'Tối Ưu Hoá Kích Thước Bộ Cài Ứng Dụng',
                          style: t.subtitle.copyWith(color: c.text),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.sm),
                    Text(
                      widget.description,
                      style: t.body.copyWith(color: c.textSecondary),
                    ),
                    if (widget.badges.isNotEmpty) ...[
                      const SizedBox(height: AppSpace.sm),
                      Wrap(
                        spacing: AppSpace.sm,
                        runSpacing: AppSpace.xs,
                        children: [
                          for (final badge in widget.badges) _buildBadge(context, badge, c.ai),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: AppSpace.lg),
              Text(
                _statusText,
                style: t.body.copyWith(
                  fontWeight: _isSuccess ? FontWeight.w600 : FontWeight.w500,
                  color: _isSuccess
                      ? c.success
                      : (_isProcessing ? c.info : c.textSecondary),
                ),
              ),
              if (_isProcessing) ...[
                const SizedBox(height: AppSpace.md),
                LinearProgressIndicator(
                  value: _progress > 0 ? _progress : null,
                  backgroundColor: c.border,
                  color: c.ai,
                  minHeight: 2,
                ),
              ],
              const SizedBox(height: AppSpace.lg),
              if (!_isProcessing && !_isSuccess)
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    AppButton.ghost(
                      label: 'Để Sau',
                      height: AppSize.form,
                      onPressed: () => Navigator.of(context).pop(false),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    AppButton.ai(
                      icon: Icons.cloud_download_outlined,
                      label: 'Tải Tự Động (Khuyến Nghị)',
                      height: AppSize.form,
                      onPressed: _startDownload,
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBadge(BuildContext context, String label, Color color) {
    final t = context.text;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.sm,
        vertical: AppSpace.xxs,
      ),
      decoration: BoxDecoration(
        color: color.tint(),
        borderRadius: BorderRadius.circular(AppRadius.chip),
        border: Border.all(color: color.tint(.28), width: 1),
      ),
      child: Text(
        label,
        style: t.caption.copyWith(color: color),
      ),
    );
  }
}
