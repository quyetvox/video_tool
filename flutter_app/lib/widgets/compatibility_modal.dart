import 'package:flutter/material.dart';
import '../theme/app_palette.dart';
import '../theme/tokens.dart';
import 'app_kit.dart';

class CompatibilityModal extends StatelessWidget {
  final List<String> differences;
  final VoidCallback onNormalize;

  const CompatibilityModal({
    super.key,
    required this.differences,
    required this.onNormalize,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    return AlertDialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: c.border, width: 1),
      ),
      title: Row(
        children: [
          Icon(Icons.warning_amber_rounded, color: c.warning, size: 20),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            child: Text(
              'Phát hiện video không cùng thông số định dạng',
              style: t.title.copyWith(color: c.text),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Các video trong danh sách ghép có thông số kỹ thuật khác nhau, cần chuẩn hóa để ghép chuẩn xác và không bị lỗi hình/tiếng:',
              style: t.body.copyWith(color: c.textSecondary),
            ),
            const SizedBox(height: AppSpace.md),
            Container(
              padding: const EdgeInsets.all(AppSpace.md),
              decoration: BoxDecoration(
                color: c.inset,
                borderRadius: BorderRadius.circular(AppRadius.control),
                border: Border.all(color: c.border, width: 1),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Các điểm khác biệt:',
                    style: t.label.copyWith(
                      color: c.danger,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AppSpace.xs),
                  ...differences.map((diff) => Padding(
                        padding: const EdgeInsets.only(
                          left: AppSpace.sm,
                          top: AppSpace.xxs,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('• ', style: t.label.copyWith(color: c.danger)),
                            Expanded(
                              child: Text(
                                diff,
                                style: t.label.copyWith(color: c.text),
                              ),
                            ),
                          ],
                        ),
                      )),
                ],
              ),
            ),
            const SizedBox(height: AppSpace.md),
            Container(
              padding: const EdgeInsets.all(AppSpace.sm),
              decoration: BoxDecoration(
                color: c.info.tint(),
                borderRadius: BorderRadius.circular(AppRadius.control),
                border: Border.all(color: c.info.tint(.28), width: 1),
              ),
              child: Row(
                children: [
                  Icon(Icons.lightbulb_outline, size: 14, color: c.info),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: Text(
                      'Auto-Normalize sẽ sử dụng chip Apple Silicon VideoToolbox để chuẩn hóa kích thước, FPS và âm thanh trong ~1-2 giây.',
                      style: t.label.copyWith(color: c.info),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        AppButton.ghost(
          label: 'Huỷ bỏ',
          height: AppSize.form,
          onPressed: () => Navigator.pop(context),
        ),
        const SizedBox(width: AppSpace.sm),
        AppButton.primary(
          icon: Icons.auto_awesome_outlined,
          label: 'Đồng ý & Tự Động Chuẩn Hóa',
          height: AppSize.form,
          onPressed: () {
            Navigator.pop(context);
            onNormalize();
          },
        ),
      ],
    );
  }
}
