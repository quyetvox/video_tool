import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import '../core/app_constants.dart';
import '../core/file_service.dart';
import '../core/license_service.dart';
import '../core/providers.dart';
import '../theme/app_palette.dart';
import '../theme/tokens.dart';
import '../utils/app_path_utils.dart';
import '../widgets/app_kit.dart';
import '../widgets/license_dialog.dart';
import '../widgets/update_dialog.dart';

/// Compact 40px application header ("Hairline" Design System v2).
class TopHeader extends ConsumerWidget {
  final int selectedNavIndex;
  final Function(int) onSelectNav;
  final VoidCallback? onToggleSidebar;
  final bool isSidebarCollapsed;

  const TopHeader({
    super.key,
    required this.selectedNavIndex,
    required this.onSelectNav,
    this.onToggleSidebar,
    this.isSidebarCollapsed = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = context.text;

    return Container(
      height: AppSize.bar,
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(
          bottom: BorderSide(color: c.border, width: 1),
        ),
      ),
      child: Row(
        children: [
          // 1. Left: ☰ Nav toggle
          if (onToggleSidebar != null) ...[
            AppIconButton(
              icon: Icons.menu,
              size: 16,
              buttonSize: AppSize.control,
              color: isSidebarCollapsed ? c.textSecondary : c.accentText,
              backgroundColor:
                  isSidebarCollapsed ? Colors.transparent : c.surfaceRaised,
              borderRadius: BorderRadius.circular(AppRadius.control),
              tooltip: isSidebarCollapsed
                  ? 'Mở rộng thanh điều hướng'
                  : 'Thu gọn thanh điều hướng',
              onPressed: onToggleSidebar,
            ),
            const SizedBox(width: AppSpace.sm),
          ],

          // 2. Logo + App Name
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.chip),
            child: Image.asset(
              'assets/images/logo.png',
              width: 20,
              height: 20,
              fit: BoxFit.cover,
              errorBuilder: (ctx, err, stack) => Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: c.accent.tint(),
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                  border: Border.all(color: c.accent.tint(.28), width: 1),
                ),
                child: Icon(Icons.bolt_outlined, color: c.accentText, size: 14),
              ),
            ),
          ),
          const SizedBox(width: AppSpace.sm),
          Text(
            AppConstants.appName,
            style: t.bodyStrong.copyWith(color: c.text),
          ),
          const SizedBox(width: AppSpace.xs),
          Icon(Icons.chevron_right, size: 14, color: c.textMuted),
          const SizedBox(width: AppSpace.xs),

          // 3. Global Project Switcher
          const _ProjectSwitcher(),
          const SizedBox(width: AppSpace.xs),

          // 4. Compact '+' Upload / New Project Action Menu
          _QuickAddMenu(onSelectNav: onSelectNav),

          const Spacer(),

          // 5. Cloud Sync Status Pill
          _CloudStatusButton(onTap: () => onSelectNav(3)),
          const SizedBox(width: AppSpace.xs),

          // 6. 3-State Theme Switcher (System / Light / Dark)
          const _ThemeModeButton(),
          const SizedBox(width: AppSpace.xs),

          // 7. Neutral Mono Version Chip (vX.Y · pA.B)
          const _VersionChip(),
          const SizedBox(width: AppSpace.xs),

          // 8. Overflow Menu (⋯)
          const _OverflowMenuButton(),
        ],
      ),
    );
  }
}

class _ProjectSwitcher extends ConsumerWidget {
  const _ProjectSwitcher();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = context.text;
    final activeProject = ref.watch(activeProjectProvider);
    final projectsAsync = ref.watch(projectsProvider);

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 180),
      child: Container(
        height: AppSize.control,
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
        decoration: BoxDecoration(
          color: c.inset,
          borderRadius: BorderRadius.circular(AppRadius.control),
          border: Border.all(color: c.border, width: 1),
        ),
        child: projectsAsync.when(
          data: (projects) {
            final items = projects.map((proj) => proj.name).toList();
            final current =
                activeProject != null && items.contains(activeProject)
                    ? activeProject
                    : (items.isNotEmpty ? items.first : null);

            if (items.isEmpty) {
              return Center(
                child: Text(
                  'Chưa có dự án',
                  style: t.label.copyWith(color: c.textMuted),
                  overflow: TextOverflow.ellipsis,
                ),
              );
            }

            return DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: current,
                isDense: true,
                isExpanded: true,
                dropdownColor: c.surfaceRaised,
                icon: Icon(
                  Icons.keyboard_arrow_down,
                  size: 14,
                  color: c.textSecondary,
                ),
                items: projects.map((proj) {
                  return DropdownMenuItem<String>(
                    value: proj.name,
                    child: Row(
                      children: [
                        Icon(
                          Icons.folder_outlined,
                          size: 14,
                          color: c.accentText,
                        ),
                        const SizedBox(width: AppSpace.xs),
                        Expanded(
                          child: Text(
                            proj.name,
                            overflow: TextOverflow.ellipsis,
                            style: t.body.copyWith(color: c.text),
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
                onChanged: (val) {
                  if (val != null) {
                    ref.read(activeProjectProvider.notifier).state = val;
                  }
                },
              ),
            );
          },
          loading: () => Center(
            child: SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(
                strokeWidth: 1.5,
                color: c.accent,
              ),
            ),
          ),
          error: (_, __) => Center(
            child: Text(
              'Lỗi dự án',
              style: t.label.copyWith(color: c.danger),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ),
    );
  }
}

class _QuickAddMenu extends ConsumerWidget {
  final Function(int) onSelectNav;

  const _QuickAddMenu({required this.onSelectNav});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = context.text;

    return PopupMenuButton<String>(
      tooltip: 'Thêm video / Dự án mới',
      offset: const Offset(0, AppSize.form),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: c.border, width: 1),
      ),
      onSelected: (val) async {
        if (val == 'upload') {
          final activeProject = ref.read(activeProjectProvider);
          final projectsDir = ref.read(projectsDirProvider);
          final result = await FilePicker.platform.pickFiles(
            type: FileType.custom,
            allowedExtensions: [
              'mp4',
              'mov',
              'mkv',
              'avi',
              'flv',
              'webm',
              'ts',
              'm4v',
            ],
            initialDirectory: AppPathUtils.getDownloadsDirectory(),
          );
          if (result != null &&
              result.files.single.path != null &&
              activeProject != null) {
            final srcDir = Directory(p.join(projectsDir, activeProject, 'src'));
            if (!srcDir.existsSync()) srcDir.createSync(recursive: true);
            final srcFile = File(result.files.single.path!);
            final destPath = p.join(srcDir.path, p.basename(srcFile.path));
            srcFile.copySync(destPath);
            ref.invalidate(projectVideosProvider);
          }
        } else if (val == 'douyin') {
          onSelectNav(2);
        } else if (val == 'new_proj') {
          _showCreateProjectDialog(context, ref);
        }
      },
      itemBuilder: (ctx) => [
        PopupMenuItem(
          value: 'upload',
          height: AppSize.form,
          child: Row(
            children: [
              Icon(Icons.folder_open_outlined, size: 14, color: c.accentText),
              const SizedBox(width: AppSpace.sm),
              Text('Chọn file từ máy tính', style: t.body.copyWith(color: c.text)),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'douyin',
          height: AppSize.form,
          child: Row(
            children: [
              Icon(Icons.link_outlined, size: 14, color: c.info),
              const SizedBox(width: AppSpace.sm),
              Text('Dán link tải video', style: t.body.copyWith(color: c.text)),
            ],
          ),
        ),
        const PopupMenuDivider(height: 1),
        PopupMenuItem(
          value: 'new_proj',
          height: AppSize.form,
          child: Row(
            children: [
              Icon(Icons.create_new_folder_outlined, size: 14, color: c.textSecondary),
              const SizedBox(width: AppSpace.sm),
              Text('Dự án mới', style: t.body.copyWith(color: c.text)),
            ],
          ),
        ),
      ],
      child: Container(
        width: AppSize.control,
        height: AppSize.control,
        decoration: BoxDecoration(
          color: c.surfaceRaised,
          borderRadius: BorderRadius.circular(AppRadius.control),
          border: Border.all(color: c.border, width: 1),
        ),
        child: Icon(Icons.add, size: 16, color: c.textSecondary),
      ),
    );
  }

  void _showCreateProjectDialog(BuildContext context, WidgetRef ref) {
    final controller = TextEditingController();
    final projectsDir = ref.read(projectsDirProvider);

    showDialog(
      context: context,
      builder: (ctx) {
        final c = ctx.colors;
        final t = ctx.text;
        return AlertDialog(
          backgroundColor: c.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.card),
            side: BorderSide(color: c.border, width: 1),
          ),
          title: Row(
            children: [
              Icon(Icons.create_new_folder_outlined, color: c.accentText, size: 16),
              const SizedBox(width: AppSpace.sm),
              Text('Tạo Dự Án Mới', style: t.title.copyWith(color: c.text)),
            ],
          ),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Nhập tên thư mục dự án (ví dụ: foods, review, decor):',
                  style: t.label.copyWith(color: c.textSecondary),
                ),
                const SizedBox(height: AppSpace.sm),
                AppTextField(
                  controller: controller,
                  autofocus: true,
                  hint: 'Tên dự án...',
                  height: AppSize.form,
                ),
                const SizedBox(height: AppSpace.sm),
                Text(
                  'Thư mục đích: $projectsDir/<tên_dự_án>',
                  style: t.caption.copyWith(color: c.textMuted),
                ),
              ],
            ),
          ),
          actions: [
            AppButton.ghost(
              label: 'Hủy',
              onPressed: () => Navigator.pop(ctx),
            ),
            AppButton.primary(
              label: 'Tạo Dự Án',
              onPressed: () {
                final name = controller.text.trim();
                if (name.isNotEmpty) {
                  FileService.createProject(projectsDir, name);
                  ref.invalidate(projectsProvider);
                  ref.read(activeProjectProvider.notifier).state = name;
                  Navigator.pop(ctx);
                }
              },
            ),
          ],
        );
      },
    );
  }
}

class _CloudStatusButton extends ConsumerWidget {
  final VoidCallback onTap;

  const _CloudStatusButton({required this.onTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final cloud = ref.watch(cloudStorageProvider);

    final IconData icon;
    final Color iconColor;
    final String tooltip;

    if (cloud.isLoading) {
      icon = Icons.cloud_sync_outlined;
      iconColor = c.info;
      tooltip = 'Cloud GCS: Đang đồng bộ...';
    } else if (cloud.isConnected) {
      icon = Icons.cloud_done_outlined;
      iconColor = c.success;
      tooltip = cloud.bucketName.isNotEmpty
          ? 'Cloud GCS: Đã kết nối (${cloud.bucketName})'
          : 'Cloud GCS: Đã kết nối';
    } else {
      icon = Icons.cloud_off_outlined;
      iconColor = c.textMuted;
      tooltip = 'Cloud GCS: Chưa kết nối';
    }

    return AppIconButton(
      icon: icon,
      size: 16,
      buttonSize: AppSize.control,
      color: iconColor,
      borderRadius: BorderRadius.circular(AppRadius.control),
      tooltip: tooltip,
      onPressed: onTap,
    );
  }
}

class _ThemeModeButton extends ConsumerWidget {
  const _ThemeModeButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final mode = ref.watch(appThemeModeProvider);

    final IconData icon;
    final String label;
    switch (mode) {
      case ThemeMode.light:
        icon = Icons.light_mode_outlined;
        label = 'Giao diện: Sáng';
        break;
      case ThemeMode.dark:
        icon = Icons.dark_mode_outlined;
        label = 'Giao diện: Tối';
        break;
      case ThemeMode.system:
        icon = Icons.brightness_auto_outlined;
        label = 'Giao diện: Theo hệ thống';
        break;
    }

    return PopupMenuButton<ThemeMode>(
      tooltip: label,
      offset: const Offset(0, AppSize.form),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: c.border, width: 1),
      ),
      onSelected: (selected) {
        ref.read(appThemeModeProvider.notifier).setThemeMode(selected);
      },
      itemBuilder: (ctx) => [
        _buildThemeMenuItem(
          ctx,
          mode: ThemeMode.system,
          current: mode,
          icon: Icons.brightness_auto_outlined,
          label: 'Theo hệ thống',
        ),
        _buildThemeMenuItem(
          ctx,
          mode: ThemeMode.light,
          current: mode,
          icon: Icons.light_mode_outlined,
          label: 'Sáng (Light)',
        ),
        _buildThemeMenuItem(
          ctx,
          mode: ThemeMode.dark,
          current: mode,
          icon: Icons.dark_mode_outlined,
          label: 'Tối (Dark)',
        ),
      ],
      child: SizedBox(
        width: AppSize.control,
        height: AppSize.control,
        child: Center(
          child: Icon(icon, size: 16, color: c.textSecondary),
        ),
      ),
    );
  }

  PopupMenuItem<ThemeMode> _buildThemeMenuItem(
    BuildContext context, {
    required ThemeMode mode,
    required ThemeMode current,
    required IconData icon,
    required String label,
  }) {
    final c = context.colors;
    final t = context.text;
    final isSelected = mode == current;

    return PopupMenuItem<ThemeMode>(
      value: mode,
      height: AppSize.form,
      child: Row(
        children: [
          Icon(
            icon,
            size: 14,
            color: isSelected ? c.accentText : c.textSecondary,
          ),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            child: Text(
              label,
              style: (isSelected ? t.bodyStrong : t.body).copyWith(
                color: isSelected ? c.text : c.textSecondary,
              ),
            ),
          ),
          if (isSelected)
            Icon(Icons.check, size: 14, color: c.accentText),
        ],
      ),
    );
  }
}

class _VersionChip extends ConsumerWidget {
  const _VersionChip();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = context.text;
    final engineInfoAsync = ref.watch(activeEngineInfoProvider);

    final String chipText = engineInfoAsync.when(
      data: (info) => '${AppConstants.appVersion} · p${info.version}',
      loading: () => AppConstants.appVersion,
      error: (_, __) => AppConstants.appVersion,
    );

    final String tooltipText = engineInfoAsync.when(
      data: (info) =>
          'GUI: ${AppConstants.appVersion}\nCore Engine: ${info.version} (${info.source})',
      loading: () => 'GUI: ${AppConstants.appVersion}\nCore Engine: đang tải...',
      error: (_, __) => 'GUI: ${AppConstants.appVersion}',
    );

    return Tooltip(
      message: tooltipText,
      waitDuration: const Duration(milliseconds: 400),
      child: InkWell(
        onTap: () => UpdateDialog.show(context),
        borderRadius: BorderRadius.circular(AppRadius.chip),
        child: Container(
          height: AppSize.compact,
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: c.surfaceRaised,
            borderRadius: BorderRadius.circular(AppRadius.chip),
            border: Border.all(color: c.border, width: 1),
          ),
          child: Text(
            chipText,
            style: t.mono(size: 10, color: c.textSecondary, height: 1.0),
          ),
        ),
      ),
    );
  }
}

class _OverflowMenuButton extends ConsumerWidget {
  const _OverflowMenuButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = context.text;
    final hasUnsaved = ref.watch(
      configProvider.select((_) => ref.read(configProvider.notifier).hasUnsavedChanges),
    );
    final license = ref.watch(licenseInfoProvider);

    return PopupMenuButton<String>(
      tooltip: 'Tùy chọn khác',
      offset: const Offset(0, AppSize.form),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: c.border, width: 1),
      ),
      onSelected: (val) async {
        if (val == 'save') {
          ref.read(configProvider.notifier).save();
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Đã lưu cấu hình dự án thành công.',
                  style: t.body.copyWith(color: c.text),
                ),
                duration: const Duration(seconds: 2),
              ),
            );
          }
        } else if (val == 'update') {
          UpdateDialog.show(context);
        } else if (val == 'license') {
          final prevValid = ref.read(licenseInfoProvider).isValid;
          final latest = await ref.read(licenseInfoProvider.notifier).refresh();
          if (prevValid && !latest.isValid && context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Bản quyền trên thiết bị này đã bị thu hồi hoặc chuyển sang thiết bị khác.',
                  style: t.body.copyWith(color: c.text),
                ),
                duration: const Duration(seconds: 4),
              ),
            );
          }
          if (context.mounted) {
            LicenseDialog.show(context);
          }
        }
      },
      itemBuilder: (ctx) => [
        PopupMenuItem(
          value: 'save',
          height: AppSize.form,
          child: Row(
            children: [
              Icon(
                Icons.save_outlined,
                size: 14,
                color: hasUnsaved ? c.accentText : c.textSecondary,
              ),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: Text(
                  hasUnsaved ? 'Lưu cấu hình *' : 'Lưu cấu hình',
                  style: t.body.copyWith(color: c.text),
                ),
              ),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'update',
          height: AppSize.form,
          child: Row(
            children: [
              Icon(Icons.system_update_alt_outlined, size: 14, color: c.textSecondary),
              const SizedBox(width: AppSpace.sm),
              Text('Kiểm tra cập nhật', style: t.body.copyWith(color: c.text)),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'license',
          height: AppSize.form,
          child: Row(
            children: [
              Icon(
                Icons.workspace_premium_outlined,
                size: 14,
                color: license.isValid ? c.success : c.warning,
              ),
              const SizedBox(width: AppSpace.sm),
              Text('Bản quyền', style: t.body.copyWith(color: c.text)),
            ],
          ),
        ),
      ],
      child: SizedBox(
        width: AppSize.control,
        height: AppSize.control,
        child: Center(
          child: Icon(Icons.more_horiz, size: 16, color: c.textSecondary),
        ),
      ),
    );
  }
}
