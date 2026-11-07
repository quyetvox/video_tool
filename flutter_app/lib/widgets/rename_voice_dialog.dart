import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/app_colors.dart';
import '../core/providers.dart';
import 'app_kit.dart';

class RenameVoiceDialog extends ConsumerStatefulWidget {
  final String voiceId;
  final String currentName;

  const RenameVoiceDialog({
    super.key,
    required this.voiceId,
    required this.currentName,
  });

  static Future<String?> show(
    BuildContext context, {
    required String voiceId,
    required String currentName,
  }) {
    return showDialog<String>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => RenameVoiceDialog(
        voiceId: voiceId,
        currentName: currentName,
      ),
    );
  }

  @override
  ConsumerState<RenameVoiceDialog> createState() => _RenameVoiceDialogState();
}

class _RenameVoiceDialogState extends ConsumerState<RenameVoiceDialog> {
  late final TextEditingController _nameCtrl;
  bool _isSaving = false;
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.currentName);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleSave() async {
    final newName = _nameCtrl.text.trim();
    if (newName.isEmpty) {
      setState(() => _errorMsg = 'Vui lòng nhập tên mới cho giọng đọc.');
      return;
    }
    if (newName == widget.currentName) {
      Navigator.of(context).pop(newName);
      return;
    }

    setState(() {
      _isSaving = true;
      _errorMsg = null;
    });

    try {
      final notifier = ref.read(customVoicesProvider.notifier);
      final ok = await notifier.updateVoiceName(widget.voiceId, newName);
      if (ok) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('✨ Đã đổi tên giọng thành công: "$newName"'),
              backgroundColor: AppColors.statusCompleted,
              duration: const Duration(seconds: 2),
            ),
          );
          Navigator.of(context).pop(newName);
        }
      } else {
        setState(() {
          _isSaving = false;
          _errorMsg = 'Không thể đổi tên giọng. Vui lòng thử lại.';
        });
      }
    } catch (e) {
      setState(() {
        _isSaving = false;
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
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: c.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: c.primary.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(Icons.edit_note_rounded, color: c.primary, size: 20),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Chỉnh Sửa Tên Giọng Đọc',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: c.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Mã giọng: ${widget.voiceId}',
                          style: TextStyle(fontSize: 10.5, color: c.textMuted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              Text(
                'Tên mới sẽ tự động hiển thị trong tất cả các danh sách chọn giọng TTS trên toàn bộ hệ thống:',
                style: TextStyle(fontSize: 11, color: c.textSecondary, height: 1.3),
              ),
              const SizedBox(height: 12),

              AppTextField(
                controller: _nameCtrl,
                label: 'Tên giọng mới',
                hint: 'Ví dụ: Giọng Thuyết Minh Ban Mai, Giọng Đọc Cá Nhân...',
                autofocus: true,
                onSubmitted: (_) => _handleSave(),
              ),

              if (_errorMsg != null) ...[
                const SizedBox(height: 8),
                Text(
                  _errorMsg!,
                  style: TextStyle(fontSize: 11, color: c.statusFailed),
                ),
              ],

              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
                    child: const Text('Hủy'),
                  ),
                  const SizedBox(width: 8),
                  AppButton.primary(
                    label: _isSaving ? 'Đang lưu...' : 'Lưu Tên Mới',
                    icon: Icons.check_rounded,
                    height: 32,
                    isLoading: _isSaving,
                    onPressed: _isSaving ? null : _handleSave,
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
