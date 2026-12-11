import 'package:flutter/material.dart';
import '../../../core/cloud_storage_state.dart';
import '../../../models/cloud_item.dart';
import '../../../theme/app_theme.dart';
import '../../../utils/time_format_utils.dart';
import '../../../widgets/app_kit.dart';
import 'cloud_storage_components.dart';

/// Right Inspector detail panel for selected CloudItem.
class CloudStorageInspector extends StatelessWidget {
  final CloudItem? item;
  final CloudStorageState state;
  final VoidCallback onSyncUp;
  final VoidCallback onSyncDown;
  final VoidCallback onOffload;
  final VoidCallback onDelete;

  const CloudStorageInspector({
    super.key,
    required this.item,
    required this.state,
    required this.onSyncUp,
    required this.onSyncDown,
    required this.onOffload,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;

    if (item == null) {
      return Center(
        child: Text(
          'Chọn tệp để xem chi tiết',
          style: t.body.copyWith(color: c.textMuted),
        ),
      );
    }

    final current = item!;

    return ListView(
      padding: const EdgeInsets.all(AppSpace.md),
      children: [
        // Big Icon Preview
        Center(
          child: Container(
            width: AppSize.rail,
            height: AppSize.rail,
            decoration: BoxDecoration(
              color: c.inset,
              borderRadius: BorderRadius.circular(AppRadius.control),
              border: Border.all(color: c.border, width: 1),
            ),
            child: Icon(
              current.isFolder
                  ? Icons.folder_outlined
                  : (current.isVideo ? Icons.videocam_outlined : Icons.insert_drive_file_outlined),
              size: 20,
              color: current.isFolder ? c.accentText : c.info,
            ),
          ),
        ),
        const SizedBox(height: AppSpace.sm),
        Center(
          child: Text(
            current.name,
            textAlign: TextAlign.center,
            style: t.bodyStrong,
          ),
        ),
        const SizedBox(height: AppSpace.xs),
        Center(
          child: CloudStorageStatusBadge(item: current),
        ),

        const SizedBox(height: AppSpace.sm),
        const AppDivider(),
        const SizedBox(height: AppSpace.sm),

        Text(
          'CHI TIẾT',
          style: t.caption.copyWith(
            color: c.textSecondary,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.6,
          ),
        ),
        const SizedBox(height: AppSpace.xs),

        CloudStorageDetailRow(
          label: 'Đường dẫn GCS',
          value: current.gcsUri.isNotEmpty
              ? current.gcsUri
              : 'gs://${state.bucketName}/${state.basePrefix}/${current.path}',
          canCopy: true,
        ),
        CloudStorageDetailRow(
          label: 'Kích thước',
          value: current.isFolder
              ? '${current.itemCount} mục (${TimeFormatUtils.formatFileSize(current.sizeBytes)})'
              : current.sizeStr,
        ),
        CloudStorageDetailRow(label: 'Cập nhật lần cuối', value: current.modifiedStr),
        CloudStorageDetailRow(label: 'Lớp lưu trữ', value: current.storageClass),
        const CloudStorageDetailRow(label: 'Vị trí Bucket', value: 'asia-southeast1 (Singapore)'),

        const SizedBox(height: AppSpace.sm),
        const AppDivider(),
        const SizedBox(height: AppSpace.sm),

        Text(
          'THAO TÁC',
          style: t.caption.copyWith(
            color: c.textSecondary,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.6,
          ),
        ),
        const SizedBox(height: AppSpace.sm),

        // Action: Copy URI
        _buildInspectorActionButton(
          t: t,
          icon: Icons.copy_outlined,
          label: 'Sao chép URI (gs://)',
          color: c.info,
          onTap: () {
            final uri = current.gcsUri.isNotEmpty
                ? current.gcsUri
                : 'gs://${state.bucketName}/${state.basePrefix}/${current.path}';
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('📋 Đã sao chép: $uri'), duration: const Duration(seconds: 1)),
            );
          },
        ),

        const SizedBox(height: AppSpace.xs),

        // Action: Sync-Up
        _buildInspectorActionButton(
          t: t,
          icon: Icons.cloud_upload_outlined,
          label: 'Tải lên Cloud (Sync-Up)',
          color: c.accentText,
          onTap: onSyncUp,
        ),

        const SizedBox(height: AppSpace.xs),

        // Action: Sync-Down
        _buildInspectorActionButton(
          t: t,
          icon: Icons.cloud_download_outlined,
          label: 'Đồng bộ về máy (Sync-Down)',
          color: c.info,
          onTap: onSyncDown,
        ),

        const SizedBox(height: AppSpace.xs),

        // Action: Offload
        _buildInspectorActionButton(
          t: t,
          icon: Icons.cleaning_services_outlined,
          label: 'Giải phóng bộ nhớ SSD',
          color: c.warning,
          onTap: onOffload,
        ),

        const SizedBox(height: AppSpace.xs),

        // Action: Delete
        _buildInspectorActionButton(
          t: t,
          icon: Icons.delete_outline,
          label: 'Xóa vĩnh viễn trên Cloud',
          color: c.danger,
          onTap: onDelete,
        ),
      ],
    );
  }

  Widget _buildInspectorActionButton({
    required AppText t,
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.chip),
      child: Container(
        height: AppSize.control,
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
        decoration: BoxDecoration(
          color: color.tint(),
          borderRadius: BorderRadius.circular(AppRadius.chip),
          border: Border.all(color: color.tint(0.28), width: 1),
        ),
        child: Row(
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: AppSpace.sm),
            Expanded(
              child: Text(
                label,
                style: t.label.copyWith(color: color, fontWeight: FontWeight.w600),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
