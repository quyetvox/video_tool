import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/providers.dart';
import '../theme/app_palette.dart';
import '../theme/tokens.dart';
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
          final c = context.colors;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('✨ Đã đổi tên giọng thành công: "$newName"'),
              backgroundColor: c.success,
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
    final c = context.colors;
    final t = context.text;

    return Dialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: c.border, width: 1),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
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
                    child: Icon(Icons.edit_note_rounded, color: c.accentText, size: 20),
                  ),
                  const SizedBox(width: AppSpace.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Chỉnh Sửa Tên Giọng Đọc',
                          style: t.title.copyWith(color: c.text),
                        ),
                        const SizedBox(height: AppSpace.xxs),
                        Text(
                          'Mã giọng: ${widget.voiceId}',
                          style: t.label.copyWith(color: c.textMuted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.md),

              Text(
                'Tên mới sẽ tự động hiển thị trong tất cả các danh sách chọn giọng TTS trên toàn bộ hệ thống:',
                style: t.label.copyWith(color: c.textSecondary),
              ),
              const SizedBox(height: AppSpace.md),

              AppTextField(
                controller: _nameCtrl,
                label: 'Tên giọng mới',
                hint: 'Ví dụ: Giọng Thuyết Minh Ban Mai, Giọng Đọc Cá Nhân...',
                autofocus: true,
                onSubmitted: (_) => _handleSave(),
              ),

              if (_errorMsg != null) ...[
                const SizedBox(height: AppSpace.sm),
                Text(
                  _errorMsg!,
                  style: t.label.copyWith(color: c.danger),
                ),
              ],

              const SizedBox(height: AppSpace.lg),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  AppButton.ghost(
                    label: 'Hủy',
                    height: AppSize.form,
                    onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  AppButton.primary(
                    label: _isSaving ? 'Đang lưu...' : 'Lưu Tên Mới',
                    icon: Icons.check_rounded,
                    height: AppSize.form,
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
