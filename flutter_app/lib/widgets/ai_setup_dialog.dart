import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../core/ai_environment_service.dart';
import '../theme/app_palette.dart';
import '../theme/tokens.dart';
import 'app_kit.dart';

class AiSetupDialog extends StatefulWidget {
  const AiSetupDialog({super.key});

  static Future<bool> show(BuildContext context) async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => const AiSetupDialog(),
    );
    return result ?? false;
  }

  @override
  State<AiSetupDialog> createState() => _AiSetupDialogState();
}

class _AiSetupDialogState extends State<AiSetupDialog> {
  bool _isProcessing = false;
  double _progress = 0.0;
  String _statusText = 'Chưa cài đặt Gói AI Nâng Cao (PyTorch, Whisper, Demucs).';
  bool _isSuccess = false;

  Future<void> _startAutoDownload() async {
    setState(() {
      _isProcessing = true;
      _progress = 0.05;
      _statusText = 'Đang khởi tạo kết nối tải gói AI...';
    });

    final success = await AiEnvironmentService.downloadAndInstall(
      onProgress: (p, msg) {
        if (mounted) {
          setState(() {
            _progress = p;
            _statusText = msg;
          });
        }
      },
    );

    if (mounted) {
      setState(() {
        _isProcessing = false;
        _isSuccess = success;
        if (success) {
          _statusText = '🎉 Cài đặt Gói AI Nâng Cao thành công!';
        }
      });
      if (success) {
        Future.delayed(const Duration(milliseconds: 1200), () {
          if (mounted) Navigator.of(context).pop(true);
        });
      }
    }
  }

  Future<void> _pickLocalZip() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['zip'],
      dialogTitle: 'Chọn tệp SubVideo-AI-Runtime Zip ngoại tuyến',
    );

    if (result == null || result.files.isEmpty || result.files.first.path == null) {
      return;
    }

    final file = File(result.files.first.path!);

    setState(() {
      _isProcessing = true;
      _progress = 0.1;
      _statusText = 'Bắt đầu giải nén từ tệp: ${result.files.first.name}...';
    });

    final success = await AiEnvironmentService.installFromLocalZip(
      file,
      onProgress: (p, msg) {
        if (mounted) {
          setState(() {
            _progress = p;
            _statusText = msg;
          });
        }
      },
    );

    if (mounted) {
      setState(() {
        _isProcessing = false;
        _isSuccess = success;
        if (success) {
          _statusText = '🎉 Cài đặt Gói AI Nâng Cao từ tệp ngoại tuyến thành công!';
        }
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
              // Header
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: c.ai.tint(),
                      borderRadius: BorderRadius.circular(AppRadius.control),
                    ),
                    child: Icon(Icons.psychology_outlined, color: c.ai, size: 20),
                  ),
                  const SizedBox(width: AppSpace.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Cài Đặt Gói AI Nâng Cao (AI Runtime)',
                          style: t.heading.copyWith(color: c.text),
                        ),
                        const SizedBox(height: AppSpace.xxs),
                        Text(
                          'Yêu cầu để tách nhạc nền Demucs & nhận diện giọng nói Whisper',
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

              // Description box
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
                      'Để ứng dụng có dung lượng siêu nhẹ (~80MB) và cập nhật tức thì, các thư viện AI nặng (PyTorch, Demucs, Whisper, OpenCV) được tách rời và chỉ tải một lần duy nhất vào thư mục ứng dụng người dùng.',
                      style: t.body.copyWith(color: c.textSecondary),
                    ),
                    const SizedBox(height: AppSpace.sm),
                    Wrap(
                      spacing: AppSpace.sm,
                      runSpacing: AppSpace.xs,
                      children: [
                        _buildBadge(context, 'PyTorch (CPU/MPS)', c.warning),
                        _buildBadge(context, 'Demucs Separator', c.success),
                        _buildBadge(context, 'Whisper ASR', c.info),
                        _buildBadge(context, 'OpenCV & Scipy', c.ai),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: AppSpace.lg),

              // Progress & Status message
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

              // Action Buttons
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
                    AppButton.secondary(
                      icon: Icons.folder_zip_outlined,
                      label: 'Cài Từ File Zip Offline',
                      height: AppSize.form,
                      onPressed: _pickLocalZip,
                    ),
                    const SizedBox(width: AppSpace.sm),
                    AppButton.ai(
                      icon: Icons.cloud_download_outlined,
                      label: 'Tải Tự Động (Khuyến Nghị)',
                      height: AppSize.form,
                      onPressed: _startAutoDownload,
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
