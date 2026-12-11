import 'package:flutter/material.dart';
import '../theme/app_palette.dart';
import '../theme/tokens.dart';
import 'app_kit.dart';

class ConfirmDialog {
  static Future<bool> show(
    BuildContext context, {
    required String title,
    required String message,
    String confirmText = 'Xác nhận',
    String cancelText = 'Hủy',
    bool isDestructive = false,
    IconData icon = Icons.warning_amber_rounded,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) {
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
              Icon(
                icon,
                color: isDestructive ? c.danger : c.accentText,
                size: 20,
              ),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: Text(title, style: t.title.copyWith(color: c.text)),
              ),
            ],
          ),
          content: Text(message, style: t.body.copyWith(color: c.textSecondary)),
          actionsPadding: const EdgeInsets.symmetric(
            horizontal: AppSpace.lg,
            vertical: AppSpace.md,
          ),
          actions: [
            AppButton.ghost(
              label: cancelText,
              height: AppSize.form,
              onPressed: () => Navigator.of(context).pop(false),
            ),
            const SizedBox(width: AppSpace.sm),
            if (isDestructive)
              AppButton.danger(
                label: confirmText,
                height: AppSize.form,
                onPressed: () => Navigator.of(context).pop(true),
              )
            else
              AppButton.primary(
                label: confirmText,
                height: AppSize.form,
                onPressed: () => Navigator.of(context).pop(true),
              ),
          ],
        );
      },
    );
    return result ?? false;
  }
}
