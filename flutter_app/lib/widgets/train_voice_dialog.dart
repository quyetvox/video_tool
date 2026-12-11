import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/custom_voice_service.dart';
import '../core/providers.dart';
import '../theme/app_palette.dart';
import '../theme/tokens.dart';
import '../utils/app_path_utils.dart';
import 'app_kit.dart';

class TrainVoiceDialog extends ConsumerStatefulWidget {
  final void Function(CustomVoiceInfo newVoice)? onVoiceTrained;

  const TrainVoiceDialog({
    super.key,
    this.onVoiceTrained,
  });

  static Future<CustomVoiceInfo?> show(
    BuildContext context, {
    void Function(CustomVoiceInfo newVoice)? onVoiceTrained,
  }) {
    return showDialog<CustomVoiceInfo>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => TrainVoiceDialog(onVoiceTrained: onVoiceTrained),
    );
  }

  @override
  ConsumerState<TrainVoiceDialog> createState() => _TrainVoiceDialogState();
}

class _TrainVoiceDialogState extends ConsumerState<TrainVoiceDialog> {
  final _nameController = TextEditingController();
  String? _selectedAudioPath;
  String? _selectedAudioName;
  bool _isTraining = false;
  double _progress = 0.0;
  String _statusMsg = '';
  String? _errorMsg;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _pickAudioFile() async {
    try {
      final res = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['m4a', 'mp3', 'wav', 'flac', 'ogg', 'aac'],
        dialogTitle: 'Chọn file ghi âm giọng nói mẫu',
        initialDirectory: AppPathUtils.getDownloadsDirectory(),
      );
      if (res != null && res.files.isNotEmpty && res.files.single.path != null) {
        setState(() {
          _selectedAudioPath = res.files.single.path;
          _selectedAudioName = res.files.single.name;
          if (_nameController.text.trim().isEmpty) {
            final stem = res.files.single.name.replaceAll(RegExp(r'\.[a-zA-Z0-9]+$'), '');
            _nameController.text = stem;
          }
          _errorMsg = null;
        });
      }
    } catch (e) {
      setState(() => _errorMsg = 'Lỗi chọn file: $e');
    }
  }

  Future<void> _startTraining() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _errorMsg = 'Vui lòng nhập tên cho giọng đọc.');
      return;
    }
    if (_selectedAudioPath == null) {
      setState(() => _errorMsg = 'Vui lòng chọn một file ghi âm mẫu.');
      return;
    }

    setState(() {
      _isTraining = true;
      _progress = 0.1;
      _statusMsg = 'Đang trích xuất đặc trưng âm sắc và training giọng (VieNeu-TTS)...';
      _errorMsg = null;
    });

    try {
      final notifier = ref.read(customVoicesProvider.notifier);
      final newVoice = await notifier.trainVoice(
        name: name,
        audioPath: _selectedAudioPath!,
        onProgress: (pct, stage, msg) {
          if (mounted) {
            setState(() {
              _progress = pct;
              _statusMsg = msg;
            });
          }
        },
      );

      if (newVoice != null) {
        widget.onVoiceTrained?.call(newVoice);
        if (mounted) {
          final c = context.colors;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('✨ Đã hoàn tất training giọng mới: "${newVoice.name}" và thêm vào danh sách chọn!'),
              backgroundColor: c.success,
              duration: const Duration(seconds: 3),
            ),
          );
          Navigator.of(context).pop(newVoice);
        }
      } else {
        setState(() {
          _isTraining = false;
          _errorMsg = 'Training giọng thất bại. Vui lòng kiểm tra file âm thanh.';
        });
      }
    } catch (e) {
      setState(() {
        _isTraining = false;
        _errorMsg = 'Lỗi: $e';
      });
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
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(AppSpace.sm),
                    decoration: BoxDecoration(
                      color: c.accent.tint(),
                      borderRadius: BorderRadius.circular(AppRadius.control),
                    ),
                    child: Icon(Icons.record_voice_over_rounded, color: c.accentText, size: 20),
                  ),
                  const SizedBox(width: AppSpace.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '🎙️ Training Giọng Mới (VieNeu-TTS)',
                          style: t.title.copyWith(color: c.text),
                        ),
                        const SizedBox(height: AppSpace.xxs),
                        Text(
                          'Chuẩn Neural 48kHz — Chỉ cần 1 file mẫu từ 30-60 giây',
                          style: t.label.copyWith(color: c.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  if (!_isTraining)
                    AppIconButton(
                      icon: Icons.close_rounded,
                      tooltip: 'Đóng',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                ],
              ),
              const SizedBox(height: AppSpace.lg),

              // Tên giọng đọc
              AppTextField(
                controller: _nameController,
                enabled: !_isTraining,
                label: 'Tên Giọng Nói',
                hint: 'Ví dụ: Giọng Thuyết Minh Của Tôi',
              ),
              const SizedBox(height: AppSpace.md),

              // File ghi âm mẫu
              InkWell(
                onTap: _isTraining ? null : _pickAudioFile,
                borderRadius: BorderRadius.circular(AppRadius.control),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpace.md,
                    vertical: AppSpace.md,
                  ),
                  decoration: BoxDecoration(
                    color: c.surfaceRaised,
                    borderRadius: BorderRadius.circular(AppRadius.control),
                    border: Border.all(
                      color: _selectedAudioPath != null ? c.accent : c.border,
                      width: 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _selectedAudioPath != null ? Icons.audio_file_outlined : Icons.upload_file_outlined,
                        color: _selectedAudioPath != null ? c.accentText : c.textSecondary,
                        size: 20,
                      ),
                      const SizedBox(width: AppSpace.md),
                      Expanded(
                        child: Text(
                          _selectedAudioName ?? 'Chọn file ghi âm (.m4a, .mp3, .wav)...',
                          style: t.body.copyWith(
                            color: _selectedAudioPath != null ? c.text : c.textSecondary,
                            fontWeight: _selectedAudioPath != null ? FontWeight.w500 : FontWeight.w400,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpace.sm,
                          vertical: AppSpace.xs,
                        ),
                        decoration: BoxDecoration(
                          color: c.accent.tint(),
                          borderRadius: BorderRadius.circular(AppRadius.chip),
                        ),
                        child: Text(
                          'Duyệt file',
                          style: t.label.copyWith(
                            color: c.accentText,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Thông báo lỗi nếu có
              if (_errorMsg != null) ...[
                const SizedBox(height: AppSpace.md),
                Text(
                  _errorMsg!,
                  style: t.label.copyWith(color: c.danger),
                ),
              ],

              // Tiến trình huấn luyện
              if (_isTraining) ...[
                const SizedBox(height: AppSpace.lg),
                LinearProgressIndicator(
                  value: _progress > 0 ? _progress : null,
                  minHeight: 2,
                  backgroundColor: c.border,
                  valueColor: AlwaysStoppedAnimation<Color>(c.accent),
                ),
                const SizedBox(height: AppSpace.sm),
                Text(
                  _statusMsg.isNotEmpty ? _statusMsg : 'Đang xử lý...',
                  style: t.label.copyWith(
                    color: c.textSecondary,
                    fontStyle: FontStyle.italic,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],

              const SizedBox(height: AppSpace.lg),

              // Buttons Action
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (!_isTraining)
                    AppButton.ghost(
                      label: 'Hủy',
                      height: AppSize.form,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  const SizedBox(width: AppSpace.sm),
                  AppButton.primary(
                    icon: Icons.auto_awesome_outlined,
                    label: _isTraining ? 'Đang training...' : '🚀 Bắt đầu Training',
                    height: AppSize.form,
                    isLoading: _isTraining,
                    onPressed: _isTraining ? null : _startTraining,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

