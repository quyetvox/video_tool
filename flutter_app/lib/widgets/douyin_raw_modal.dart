import 'package:flutter/material.dart';
import 'dart:io';
import '../theme/app_palette.dart';
import '../theme/tokens.dart';
import 'app_kit.dart';

class DouyinRawModal extends StatefulWidget {
  final String filePath;
  final VoidCallback onSaved;

  const DouyinRawModal({
    super.key,
    required this.filePath,
    required this.onSaved,
  });

  @override
  State<DouyinRawModal> createState() => _DouyinRawModalState();
}

class _DouyinRawModalState extends State<DouyinRawModal> {
  late TextEditingController _controller;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    String initialContent = '';
    final file = File(widget.filePath);
    if (file.existsSync()) {
      try {
        initialContent = file.readAsStringSync();
      } catch (_) {}
    }
    _controller = TextEditingController(text: initialContent);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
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
      child: Container(
        width: 650,
        height: 500,
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.edit_note_outlined, color: c.accentText, size: 20),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: Text(
                    'Sửa File Link Raw: ${widget.filePath.split('/').last}',
                    overflow: TextOverflow.ellipsis,
                    style: t.title.copyWith(color: c.text),
                  ),
                ),
                AppIconButton(
                  icon: Icons.close_rounded,
                  tooltip: 'Đóng',
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.sm),
            Text(
              'Mỗi dòng là 1 đường link Douyin / TikTok hoặc URL trực tiếp:',
              style: t.label.copyWith(color: c.textMuted),
            ),
            const SizedBox(height: AppSpace.md),
            Expanded(
              child: AppTextField(
                controller: _controller,
                maxLines: null,
                isMonospace: true,
                hint: 'https://v.douyin.com/...',
              ),
            ),
            const SizedBox(height: AppSpace.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                AppButton.ghost(
                  label: 'Hủy',
                  height: AppSize.form,
                  onPressed: () => Navigator.pop(context),
                ),
                const SizedBox(width: AppSpace.sm),
                AppButton.primary(
                  icon: Icons.save_outlined,
                  label: 'Lưu File',
                  height: AppSize.form,
                  isLoading: _isSaving,
                  onPressed: _isSaving
                      ? null
                      : () {
                          setState(() => _isSaving = true);
                          final file = File(widget.filePath);
                          try {
                            file.writeAsStringSync(_controller.text);
                            widget.onSaved();
                            Navigator.pop(context);
                          } catch (e) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Lỗi khi lưu file: $e')),
                            );
                          } finally {
                            if (mounted) setState(() => _isSaving = false);
                          }
                        },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
