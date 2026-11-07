import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/app_colors.dart';
import '../core/custom_voice_service.dart';
import '../core/providers.dart';
import '../utils/app_path_utils.dart';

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
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('✨ Đã hoàn tất training giọng mới: "${newVoice.name}" và thêm vào danh sách chọn!'),
              backgroundColor: AppColors.statusCompleted,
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
    final c = AppColors.of(context);

    return Dialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: c.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: c.primary.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(Icons.record_voice_over_rounded, color: c.primary, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '🎙️ Training Giọng Mới (VieNeu-TTS)',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: c.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Chuẩn Neural 48kHz — Chỉ cần 1 file mẫu từ 30-60 giây',
                          style: TextStyle(fontSize: 11, color: c.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  if (!_isTraining)
                    IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () => Navigator.of(context).pop(),
                      splashRadius: 18,
                    ),
                ],
              ),
              const SizedBox(height: 18),

              // Tên giọng đọc
              TextField(
                controller: _nameController,
                enabled: !_isTraining,
                decoration: InputDecoration(
                  labelText: 'Tên Giọng Nói',
                  hintText: 'Ví dụ: Giọng Thuyết Minh Của Tôi',
                  isDense: true,
                  filled: true,
                  fillColor: c.surfaceLight,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: c.border)),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: c.border)),
                ),
              ),
              const SizedBox(height: 14),

              // File ghi âm mẫu
              InkWell(
                onTap: _isTraining ? null : _pickAudioFile,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  decoration: BoxDecoration(
                    color: c.surfaceLight,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: _selectedAudioPath != null ? c.primary : c.border),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _selectedAudioPath != null ? Icons.audio_file_rounded : Icons.upload_file_rounded,
                        color: _selectedAudioPath != null ? c.primary : c.textSecondary,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _selectedAudioName ?? 'Chọn file ghi âm (.m4a, .mp3, .wav)...',
                          style: TextStyle(
                            fontSize: 12,
                            color: _selectedAudioPath != null ? c.textPrimary : c.textSecondary,
                            fontWeight: _selectedAudioPath != null ? FontWeight.w500 : FontWeight.normal,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: c.primary.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          'Duyệt file',
                          style: TextStyle(fontSize: 11, color: c.primary, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Thông báo lỗi nếu có
              if (_errorMsg != null) ...[
                const SizedBox(height: 12),
                Text(
                  _errorMsg!,
                  style: const TextStyle(fontSize: 11.5, color: Colors.redAccent),
                ),
              ],

              // Tiến trình huấn luyện
              if (_isTraining) ...[
                const SizedBox(height: 16),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: _progress > 0 ? _progress : null,
                    minHeight: 6,
                    backgroundColor: c.border,
                    valueColor: AlwaysStoppedAnimation<Color>(c.primary),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _statusMsg.isNotEmpty ? _statusMsg : 'Đang xử lý...',
                  style: TextStyle(fontSize: 11.5, color: c.textSecondary, fontStyle: FontStyle.italic),
                  textAlign: TextAlign.center,
                ),
              ],

              const SizedBox(height: 20),

              // Buttons Action
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (!_isTraining)
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text('Hủy', style: TextStyle(color: c.textSecondary)),
                    ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    onPressed: _isTraining ? null : _startTraining,
                    icon: _isTraining
                        ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.auto_awesome, size: 15),
                    label: Text(
                      _isTraining ? 'Đang training...' : '🚀 Bắt đầu Training',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: c.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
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

