import 'package:flutter/material.dart';
import '../../../core/cloud_storage_state.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/app_kit.dart';
import '../../../widgets/tool_header_toolbar.dart';

/// Top and sub-header toolbar for Cloud Storage.
/// Contains Breadcrumbs, Search, View switcher, and Batch action buttons.
class CloudStorageToolbar extends StatelessWidget {
  final CloudStorageState state;
  final CloudStorageNotifier notifier;
  final VoidCallback onOpenConfig;
  final VoidCallback onSyncDownBatch;
  final VoidCallback onSyncUpBatch;
  final VoidCallback onOffloadBatch;
  final VoidCallback onDeleteBatch;

  const CloudStorageToolbar({
    super.key,
    required this.state,
    required this.notifier,
    required this.onOpenConfig,
    required this.onSyncDownBatch,
    required this.onSyncUpBatch,
    required this.onOffloadBatch,
    required this.onDeleteBatch,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // ── TOP HEADER BAR (40px) ──
        ToolHeaderToolbar(
          icon: Icon(Icons.cloud_sync_outlined, color: c.accentText, size: 16),
          title: 'Google Cloud Storage (GCS)',
          badge: Container(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xxs),
            decoration: BoxDecoration(
              color: state.isConnected ? c.success.tint() : c.danger.tint(),
              borderRadius: BorderRadius.circular(AppRadius.chip),
              border: Border.all(
                color: state.isConnected ? c.success.tint(0.28) : c.danger.tint(0.28),
                width: 1,
              ),
            ),
            child: Text(
              state.isConnected ? '● ĐÃ KẾT NỐI' : '● MẤT KẾT NỐI',
              style: t.caption.copyWith(
                fontWeight: FontWeight.w600,
                color: state.isConnected ? c.success : c.danger,
              ),
            ),
          ),
          actions: [
            // Search Box
            SizedBox(
              width: 180,
              child: AppSearchField(
                hint: 'Tìm kiếm tệp...',
                onChanged: (val) => notifier.setSearchQuery(val),
              ),
            ),
            const SizedBox(width: AppSpace.sm),

            // Grid / Table View Switcher
            Container(
              height: AppSize.control,
              decoration: BoxDecoration(
                color: c.inset,
                borderRadius: BorderRadius.circular(AppRadius.control),
                border: Border.all(color: c.border, width: 1),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppIconButton(
                    icon: Icons.view_list_outlined,
                    size: 14,
                    buttonSize: AppSize.control - 2,
                    color: !state.isGridView ? c.accentText : c.textMuted,
                    tooltip: 'Xem dạng Danh sách',
                    onPressed: () => notifier.setViewMode(false),
                  ),
                  AppIconButton(
                    icon: Icons.grid_view_outlined,
                    size: 14,
                    buttonSize: AppSize.control - 2,
                    color: state.isGridView ? c.accentText : c.textMuted,
                    tooltip: 'Xem dạng Lưới',
                    onPressed: () => notifier.setViewMode(true),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpace.sm),

            // Config GCS Key Dialog Button
            AppButton.secondary(
              label: 'Cấu hình GCS',
              icon: Icons.settings_outlined,
              onPressed: onOpenConfig,
            ),
          ],
        ),

        // ── BREADCRUMB BAR & BATCH ACTIONS ──
        Container(
          constraints: const BoxConstraints(minHeight: AppSize.form),
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: AppSpace.xs),
          decoration: BoxDecoration(
            color: c.surface,
            border: Border(bottom: BorderSide(color: c.border, width: 1)),
          ),
          child: Row(
            children: [
              if (state.currentPath.isNotEmpty) ...[
                AppIconButton(
                  icon: Icons.arrow_back_rounded,
                  size: 14,
                  color: c.accentText,
                  tooltip: 'Quay lại thư mục cha',
                  onPressed: () => notifier.navigateUp(),
                ),
                const SizedBox(width: AppSpace.sm),
              ],

              // Breadcrumbs
              Expanded(
                child: _buildBreadcrumbs(c, t, state, notifier),
              ),

              // Batch Action Buttons (wrap safely for narrow widths like 1024x700)
              if (state.selectedPaths.isNotEmpty) ...[
                const SizedBox(width: AppSpace.sm),
                Flexible(
                  child: Wrap(
                    spacing: AppSpace.xs,
                    runSpacing: AppSpace.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    alignment: WrapAlignment.end,
                    children: [
                      Text(
                        'Đã chọn: ${state.selectedPaths.length}',
                        style: t.label.copyWith(color: c.accentText, fontWeight: FontWeight.w600),
                      ),
                      _buildBatchButton(
                        t: t,
                        icon: Icons.cloud_download_outlined,
                        label: 'Tải về (${state.selectedPaths.length})',
                        color: c.info,
                        onTap: onSyncDownBatch,
                      ),
                      _buildBatchButton(
                        t: t,
                        icon: Icons.cloud_upload_outlined,
                        label: 'Đẩy lên (${state.selectedPaths.length})',
                        color: c.accentText,
                        onTap: onSyncUpBatch,
                      ),
                      _buildBatchButton(
                        t: t,
                        icon: Icons.cleaning_services_outlined,
                        label: 'Giải phóng',
                        color: c.warning,
                        onTap: onOffloadBatch,
                      ),
                      _buildBatchButton(
                        t: t,
                        icon: Icons.delete_outline,
                        label: 'Xóa',
                        color: c.danger,
                        onTap: onDeleteBatch,
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBreadcrumbs(
    AppThemeColors c,
    AppText t,
    CloudStorageState state,
    CloudStorageNotifier notifier,
  ) {
    final List<Widget> crumbs = [];

    // Root crumb
    crumbs.add(
      InkWell(
        onTap: () => notifier.loadBrowse(''),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.home_outlined, size: 14, color: c.accentText),
            const SizedBox(width: AppSpace.xs),
            Text(
              state.bucketName,
              style: t.label.copyWith(
                fontWeight: state.currentPath.isEmpty ? FontWeight.w600 : FontWeight.w400,
                color: state.currentPath.isEmpty ? c.text : c.accentText,
              ),
            ),
          ],
        ),
      ),
    );

    crumbs.add(Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
      child: Text('/', style: t.label.copyWith(color: c.textMuted)),
    ));

    crumbs.add(
      InkWell(
        onTap: () => notifier.loadBrowse(''),
        child: Text(
          state.basePrefix,
          style: t.label.copyWith(
            fontWeight: state.currentPath.isEmpty ? FontWeight.w600 : FontWeight.w400,
            color: state.currentPath.isEmpty ? c.text : c.accentText,
          ),
        ),
      ),
    );

    if (state.currentPath.isNotEmpty) {
      final parts = state.currentPath.split('/');
      String accumulated = '';
      for (int i = 0; i < parts.length; i++) {
        accumulated = accumulated.isEmpty ? parts[i] : '$accumulated/${parts[i]}';
        final isLast = i == parts.length - 1;
        final targetPath = accumulated;

        crumbs.add(Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
          child: Text('/', style: t.label.copyWith(color: c.textMuted)),
        ));

        crumbs.add(
          InkWell(
            onTap: isLast ? null : () => notifier.loadBrowse(targetPath),
            child: Text(
              parts[i],
              style: t.label.copyWith(
                fontWeight: isLast ? FontWeight.w600 : FontWeight.w400,
                color: isLast ? c.text : c.accentText,
              ),
            ),
          ),
        );
      }
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: crumbs),
    );
  }

  Widget _buildBatchButton({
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
        height: AppSize.compact,
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
        decoration: BoxDecoration(
          color: color.tint(),
          borderRadius: BorderRadius.circular(AppRadius.chip),
          border: Border.all(color: color.tint(0.28), width: 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: color),
            const SizedBox(width: AppSpace.xs),
            Text(
              label,
              style: t.caption.copyWith(color: color, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}
