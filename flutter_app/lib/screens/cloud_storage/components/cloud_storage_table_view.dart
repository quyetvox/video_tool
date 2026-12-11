import 'package:flutter/material.dart';
import '../../../core/cloud_storage_state.dart';
import '../../../models/cloud_item.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/app_kit.dart';
import 'cloud_storage_components.dart';

/// Table View for Cloud Storage files and folders.
class CloudStorageTableView extends StatelessWidget {
  final List<CloudItem> items;
  final CloudStorageState state;
  final CloudStorageNotifier notifier;
  final void Function(CloudItem item) onSyncUp;
  final void Function(CloudItem item) onSyncDown;
  final void Function(CloudItem item) onOffload;
  final void Function(CloudItem item) onDelete;

  const CloudStorageTableView({
    super.key,
    required this.items,
    required this.state,
    required this.notifier,
    required this.onSyncUp,
    required this.onSyncDown,
    required this.onOffload,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final isAllSelected = items.isNotEmpty && items.every((e) => state.selectedPaths.contains(e.path));

    return ListView.builder(
      itemCount: items.length + 1,
      itemBuilder: (ctx, idx) {
        if (idx == 0) {
          // Table Header
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: AppSpace.xs),
            decoration: BoxDecoration(
              color: c.inset,
              border: Border(bottom: BorderSide(color: c.border, width: 1)),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: AppSize.compact,
                  child: AppCheckbox(
                    value: isAllSelected,
                    onChanged: (val) => notifier.selectAllPaths(val ?? false),
                  ),
                ),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  flex: 4,
                  child: Text('TÊN', style: t.caption.copyWith(color: c.textMuted, fontWeight: FontWeight.w600)),
                ),
                Expanded(
                  flex: 2,
                  child: Text('LOẠI', style: t.caption.copyWith(color: c.textMuted, fontWeight: FontWeight.w600)),
                ),
                Expanded(
                  flex: 2,
                  child: Text('KÍCH THƯỚC', style: t.caption.copyWith(color: c.textMuted, fontWeight: FontWeight.w600)),
                ),
                Expanded(
                  flex: 2,
                  child: Text('TRẠNG THÁI', style: t.caption.copyWith(color: c.textMuted, fontWeight: FontWeight.w600)),
                ),
                Expanded(
                  flex: 2,
                  child: Text('NGÀY SỬA ĐỔI', style: t.caption.copyWith(color: c.textMuted, fontWeight: FontWeight.w600)),
                ),
                SizedBox(
                  width: 110,
                  child: Text('THAO TÁC', style: t.caption.copyWith(color: c.textMuted, fontWeight: FontWeight.w600)),
                ),
              ],
            ),
          );
        }

        final item = items[idx - 1];
        final isSelected = state.selectedItem?.path == item.path;
        final isChecked = state.selectedPaths.contains(item.path);

        return InkWell(
          onTap: () => notifier.selectItem(item),
          onDoubleTap: () => notifier.navigateInto(item),
          child: Container(
            constraints: const BoxConstraints(minHeight: AppSize.form),
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: AppSpace.xs),
            decoration: BoxDecoration(
              color: isSelected ? c.surfaceRaised : Colors.transparent,
              border: Border(bottom: BorderSide(color: c.border, width: 1)),
            ),
            child: Row(
              children: [
                // Checkbox
                SizedBox(
                  width: AppSize.compact,
                  child: AppCheckbox(
                    value: isChecked,
                    onChanged: (_) => notifier.toggleSelectPath(item.path),
                  ),
                ),
                const SizedBox(width: AppSpace.sm),

                // Name & Icon
                Expanded(
                  flex: 4,
                  child: Row(
                    children: [
                      Icon(
                        item.isFolder
                            ? Icons.folder_outlined
                            : (item.isVideo
                                ? Icons.videocam_outlined
                                : (item.ext == 'json' ? Icons.code_outlined : Icons.insert_drive_file_outlined)),
                        size: 14,
                        color: item.isFolder
                            ? c.accentText
                            : (item.isVideo ? c.info : c.textSecondary),
                      ),
                      const SizedBox(width: AppSpace.xs),
                      Flexible(
                        child: Text(
                          item.name,
                          style: t.label.copyWith(
                            fontWeight: isSelected || item.isFolder ? FontWeight.w600 : FontWeight.w400,
                            color: c.text,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),

                // Type
                Expanded(
                  flex: 2,
                  child: Text(
                    item.isFolder ? 'Folder' : item.ext.toUpperCase(),
                    style: t.label.copyWith(color: c.textMuted),
                  ),
                ),

                // Size
                Expanded(
                  flex: 2,
                  child: Text(
                    item.sizeStr,
                    style: t.mono(size: 11, weight: FontWeight.w600, color: c.accentText),
                  ),
                ),

                // Sync Status Badge
                Expanded(
                  flex: 2,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: CloudStorageStatusBadge(item: item),
                  ),
                ),

                // Modified Date
                Expanded(
                  flex: 2,
                  child: Text(
                    item.modifiedStr,
                    style: t.caption.copyWith(color: c.textMuted),
                  ),
                ),

                // Per-Row 4 Action Icons
                SizedBox(
                  width: 110,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppIconButton(
                        icon: Icons.cloud_upload_outlined,
                        size: 14,
                        color: c.accentText,
                        tooltip: 'Tải lên Cloud (Sync-Up)',
                        onPressed: () => onSyncUp(item),
                      ),
                      AppIconButton(
                        icon: Icons.cloud_download_outlined,
                        size: 14,
                        color: c.info,
                        tooltip: 'Tải về máy (Sync-Down)',
                        onPressed: () => onSyncDown(item),
                      ),
                      AppIconButton(
                        icon: Icons.cleaning_services_outlined,
                        size: 14,
                        color: c.warning,
                        tooltip: 'Giải phóng SSD (Offload)',
                        onPressed: () => onOffload(item),
                      ),
                      AppIconButton(
                        icon: Icons.delete_outline,
                        size: 14,
                        color: c.danger,
                        tooltip: 'Xóa trên Cloud',
                        onPressed: () => onDelete(item),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
