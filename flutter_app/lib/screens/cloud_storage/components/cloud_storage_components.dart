import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../models/cloud_item.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/app_kit.dart';

/// Status badge for cloud items (Synced, Local Only, Modified, Cloud Only).
class CloudStorageStatusBadge extends StatelessWidget {
  final CloudItem item;
  final bool mini;

  const CloudStorageStatusBadge({
    super.key,
    required this.item,
    this.mini = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;

    if (mini) {
      final color = item.isSynced ? c.success : (item.isLocalOnly ? c.accentText : c.info);
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: 1),
        decoration: BoxDecoration(
          color: color.tint(),
          borderRadius: BorderRadius.circular(AppRadius.chip),
        ),
        child: Text(
          item.isSynced ? 'SYNC' : (item.isLocalOnly ? 'LOCAL' : 'CLOUD'),
          style: t.caption.copyWith(
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      );
    }

    final Color color;
    final String label;
    if (item.isSynced) {
      color = c.success;
      label = '🔄 Đã Đồng Bộ';
    } else if (item.isLocalOnly) {
      color = c.accentText;
      label = '💻 Chỉ Local';
    } else if (item.isModified) {
      color = c.warning;
      label = '⚠️ Khác Biệt';
    } else {
      color = c.info;
      label = '☁️ Chỉ Cloud';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
      decoration: BoxDecoration(
        color: color.tint(),
        borderRadius: BorderRadius.circular(AppRadius.chip),
        border: Border.all(color: color.tint(0.28), width: 1),
      ),
      child: Text(
        label,
        style: t.caption.copyWith(
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// Key-Value row with optional copy button for Cloud Storage Inspector.
class CloudStorageDetailRow extends StatelessWidget {
  final String label;
  final String value;
  final bool canCopy;

  const CloudStorageDetailRow({
    super.key,
    required this.label,
    required this.value,
    this.canCopy = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xxs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: t.caption.copyWith(color: c.textMuted)),
          const SizedBox(height: AppSpace.xxs),
          Row(
            children: [
              Expanded(
                child: SelectableText(
                  value,
                  style: t.label.copyWith(
                    color: c.text,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              if (canCopy)
                AppIconButton(
                  icon: Icons.copy_outlined,
                  size: 12,
                  buttonSize: AppSize.compact,
                  color: c.accentText,
                  tooltip: 'Sao chép',
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: value));
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('📋 Đã sao chép: $value'),
                        duration: const Duration(seconds: 1),
                      ),
                    );
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }
}
