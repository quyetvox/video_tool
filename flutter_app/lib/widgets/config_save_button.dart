import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/providers.dart';
import '../theme/app_theme.dart';
import 'app_kit.dart';

/// Compact 28px save button for project `config.yaml` with dirty/saved states.
class ConfigSaveButton extends ConsumerWidget {
  final VoidCallback? onSaved;
  final Future<void> Function()? onBeforeSave;

  const ConfigSaveButton({
    super.key,
    this.onSaved,
    this.onBeforeSave,
  });

  Future<void> _handleSave(BuildContext context, WidgetRef ref) async {
    if (onBeforeSave != null) {
      await onBeforeSave!();
    }
    await ref.read(configProvider.notifier).save();
    onSaved?.call();
    if (!context.mounted) return;
    final c = context.colors;
    final t = context.text;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '✓ Đã lưu cấu hình dự án vào config.yaml!',
          style: t.bodyStrong.copyWith(color: c.onAccent),
        ),
        backgroundColor: c.success,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(configProvider);
    final notifier = ref.read(configProvider.notifier);
    final hasUnsaved = notifier.hasUnsavedChanges;
    final isJustSaved = notifier.isJustSaved;
    final c = context.colors;

    if (isJustSaved) {
      return AppButton.success(
        label: 'Đã lưu file',
        icon: Icons.check_circle_outline,
        height: AppSize.control,
        onPressed: () => _handleSave(context, ref),
      );
    }

    if (hasUnsaved) {
      return Tooltip(
        message: 'Có thay đổi Session chưa lưu vào config.yaml (⌘S / Ctrl+S)',
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            AppButton.secondary(
              label: 'Lưu*',
              icon: Icons.save_outlined,
              height: AppSize.control,
              onPressed: () => _handleSave(context, ref),
            ),
            Positioned(
              top: -2,
              right: -2,
              child: Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: c.warning,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Tooltip(
      message: 'Lưu cấu hình vào config.yaml (⌘S / Ctrl+S)',
      child: AppButton.secondary(
        label: 'Lưu cấu hình',
        icon: Icons.save_outlined,
        height: AppSize.control,
        onPressed: () => _handleSave(context, ref),
      ),
    );
  }
}
