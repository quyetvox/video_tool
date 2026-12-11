import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/cloud_storage_state.dart';
import '../../../theme/app_theme.dart';

/// Left sidebar for Cloud Storage with bucket metadata, filter dropdowns, and quick actions.
class CloudStorageFilterSidebar extends ConsumerWidget {
  final CloudStorageState state;
  final CloudStorageNotifier notifier;
  final VoidCallback onSyncUpProject;
  final VoidCallback onSyncDownProject;
  final VoidCallback onOffloadProject;
  final VoidCallback onCreateFolder;

  const CloudStorageFilterSidebar({
    super.key,
    required this.state,
    required this.notifier,
    required this.onSyncUpProject,
    required this.onSyncDownProject,
    required this.onOffloadProject,
    required this.onCreateFolder,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = context.text;

    return ListView(
      padding: const EdgeInsets.all(AppSpace.sm),
      children: [
        // 1. Storage Bucket Card
        Container(
          padding: const EdgeInsets.all(AppSpace.sm),
          decoration: BoxDecoration(
            color: c.inset,
            borderRadius: BorderRadius.circular(AppRadius.control),
            border: Border.all(color: c.border, width: 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.storage_outlined, size: 14, color: c.accentText),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: Text(
                      state.bucketName,
                      style: t.label.copyWith(color: c.text, fontWeight: FontWeight.w600),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: state.isConnected ? c.success : c.danger,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.xs),
              Text(
                'Thư mục gốc: ${state.basePrefix}',
                style: t.caption.copyWith(color: c.textMuted),
              ),
              const SizedBox(height: AppSpace.xxs),
              Text(
                'Vị trí: asia-southeast1',
                style: t.caption.copyWith(color: c.textMuted),
              ),
            ],
          ),
        ),

        const SizedBox(height: AppSpace.md),

        // 2. Filters Section Header
        Text(
          'BỘ LỌC',
          style: t.caption.copyWith(
            color: c.textSecondary,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.6,
          ),
        ),
        const SizedBox(height: AppSpace.sm),

        // Filter: Loại tệp
        _buildFilterDropdown(
          c: c,
          t: t,
          label: 'Loại tệp',
          value: state.filterType,
          items: const [
            DropdownMenuItem(value: 'all', child: Text('Tất cả')),
            DropdownMenuItem(value: 'video', child: Text('Video (.mp4, .mkv)')),
            DropdownMenuItem(value: 'audio', child: Text('Audio (.wav, .mp3)')),
            DropdownMenuItem(value: 'subtitle', child: Text('Phụ đề (.srt, .ass)')),
            DropdownMenuItem(value: 'document', child: Text('Tài liệu / JSON')),
            DropdownMenuItem(value: 'folder', child: Text('Thư mục (Folder)')),
          ],
          onChanged: (v) => notifier.setFilterType(v ?? 'all'),
        ),

        const SizedBox(height: AppSpace.xs),

        // Filter: Trạng thái
        _buildFilterDropdown(
          c: c,
          t: t,
          label: 'Trạng thái',
          value: state.filterStatus,
          items: const [
            DropdownMenuItem(value: 'all', child: Text('Tất cả trạng thái')),
            DropdownMenuItem(value: 'synced', child: Text('🔄 Đã đồng bộ')),
            DropdownMenuItem(value: 'cloud_only', child: Text('☁️ Chỉ trên Cloud')),
            DropdownMenuItem(value: 'local_only', child: Text('💻 Chỉ trên Local')),
            DropdownMenuItem(value: 'modified', child: Text('⚠️ Đã chỉnh sửa')),
          ],
          onChanged: (v) => notifier.setFilterStatus(v ?? 'all'),
        ),

        const SizedBox(height: AppSpace.xs),

        // Filter: Kích thước
        _buildFilterDropdown(
          c: c,
          t: t,
          label: 'Kích thước',
          value: state.filterSize,
          items: const [
            DropdownMenuItem(value: 'all', child: Text('Tất cả kích thước')),
            DropdownMenuItem(value: '<10mb', child: Text('< 10 MB')),
            DropdownMenuItem(value: '10mb-100mb', child: Text('10 MB - 100 MB')),
            DropdownMenuItem(value: '100mb-1gb', child: Text('100 MB - 1 GB')),
            DropdownMenuItem(value: '>1gb', child: Text('> 1 GB')),
          ],
          onChanged: (v) => notifier.setFilterSize(v ?? 'all'),
        ),

        const SizedBox(height: AppSpace.xs),

        // Filter: Ngày tải lên
        _buildFilterDropdown(
          c: c,
          t: t,
          label: 'Ngày tải lên',
          value: state.filterDate,
          items: const [
            DropdownMenuItem(value: 'all', child: Text('Tất cả thời gian')),
            DropdownMenuItem(value: 'today', child: Text('Hôm nay')),
            DropdownMenuItem(value: '7days', child: Text('7 ngày qua')),
            DropdownMenuItem(value: '30days', child: Text('30 ngày qua')),
          ],
          onChanged: (v) => notifier.setFilterDate(v ?? 'all'),
        ),

        const SizedBox(height: AppSpace.sm),

        // Reset Filter Button
        InkWell(
          onTap: () => notifier.resetFilters(),
          borderRadius: BorderRadius.circular(AppRadius.chip),
          child: Container(
            height: AppSize.control,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c.inset,
              borderRadius: BorderRadius.circular(AppRadius.chip),
              border: Border.all(color: c.border, width: 1),
            ),
            child: Text(
              'Đặt lại bộ lọc',
              style: t.label.copyWith(color: c.textSecondary),
            ),
          ),
        ),

        const SizedBox(height: AppSpace.lg),

        // 3. Quick Actions Header
        Text(
          'HÀNH ĐỘNG NHANH',
          style: t.caption.copyWith(
            color: c.textSecondary,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.6,
          ),
        ),
        const SizedBox(height: AppSpace.sm),

        _buildQuickActionButton(
          c: c,
          t: t,
          icon: Icons.create_new_folder_outlined,
          label: 'Tạo folder mới',
          iconColor: c.accentText,
          onTap: onCreateFolder,
        ),

        _buildQuickActionButton(
          c: c,
          t: t,
          icon: Icons.cloud_upload_outlined,
          label: 'Đẩy dự án lên GCS (Sync-Up)',
          iconColor: c.accentText,
          onTap: onSyncUpProject,
        ),

        _buildQuickActionButton(
          c: c,
          t: t,
          icon: Icons.cloud_download_outlined,
          label: 'Kéo dự án về Local (Sync-Down)',
          iconColor: c.info,
          onTap: onSyncDownProject,
        ),

        _buildQuickActionButton(
          c: c,
          t: t,
          icon: Icons.cleaning_services_outlined,
          label: 'Giải phóng bộ nhớ SSD',
          iconColor: c.warning,
          onTap: onOffloadProject,
        ),

        _buildQuickActionButton(
          c: c,
          t: t,
          icon: Icons.refresh_rounded,
          label: 'Làm mới danh mục',
          iconColor: c.success,
          onTap: () => notifier.refreshCurrent(),
        ),
      ],
    );
  }

  Widget _buildFilterDropdown({
    required AppThemeColors c,
    required AppText t,
    required String label,
    required String value,
    required List<DropdownMenuItem<String>> items,
    required ValueChanged<String?> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: t.caption.copyWith(color: c.textMuted),
        ),
        const SizedBox(height: AppSpace.xxs),
        Container(
          height: AppSize.control,
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
          decoration: BoxDecoration(
            color: c.inset,
            borderRadius: BorderRadius.circular(AppRadius.chip),
            border: Border.all(color: c.border, width: 1),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: value,
              isExpanded: true,
              dropdownColor: c.surfaceRaised,
              style: t.label.copyWith(color: c.text),
              icon: Icon(Icons.arrow_drop_down_rounded, size: 14, color: c.textSecondary),
              items: items,
              onChanged: onChanged,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildQuickActionButton({
    required AppThemeColors c,
    required AppText t,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    required Color iconColor,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.xs),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.chip),
        child: Container(
          height: AppSize.control,
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xxs),
          decoration: BoxDecoration(
            color: c.inset,
            borderRadius: BorderRadius.circular(AppRadius.chip),
            border: Border.all(color: c.border, width: 1),
          ),
          child: Row(
            children: [
              Icon(icon, size: 14, color: iconColor),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: Text(
                  label,
                  style: t.label.copyWith(color: c.text),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
