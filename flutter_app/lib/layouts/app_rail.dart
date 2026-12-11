import 'package:flutter/material.dart';
import '../theme/app_palette.dart';
import '../theme/tokens.dart';

/// Navigation item definition shared between [AppRail] and [NavPanel].
class NavItemDef {
  final int index;
  final String label;
  final IconData icon;

  const NavItemDef({
    required this.index,
    required this.label,
    required this.icon,
  });
}

/// Navigation group definition shared between [AppRail] and [NavPanel].
class NavGroupDef {
  final String title;
  final List<NavItemDef> items;

  const NavGroupDef({
    required this.title,
    required this.items,
  });
}

/// Canonical navigation groups and indices (0..12) matching MainLayout's IndexedStack.
const List<NavGroupDef> appTopNavGroups = [
  NavGroupDef(
    title: 'LÀM VIỆC',
    items: [
      NavItemDef(index: 0, label: 'Video Editor', icon: Icons.ondemand_video_outlined),
      NavItemDef(index: 1, label: 'Ghép & Cắt Studio', icon: Icons.movie_creation_outlined),
      NavItemDef(index: 2, label: 'Tải Video', icon: Icons.download_for_offline_outlined),
    ],
  ),
  NavGroupDef(
    title: 'AI TOOLS',
    items: [
      NavItemDef(index: 7, label: 'Review Phim', icon: Icons.movie_filter_outlined),
      NavItemDef(index: 8, label: 'Kể Chuyện Vlog', icon: Icons.auto_stories_outlined),
      NavItemDef(index: 9, label: 'Minh Họa Bài Giảng', icon: Icons.school_outlined),
      NavItemDef(index: 10, label: 'Tạo Giọng Đọc', icon: Icons.record_voice_over_outlined),
      NavItemDef(index: 12, label: 'Training Giọng', icon: Icons.psychology_outlined),
      NavItemDef(index: 11, label: 'HTML → Video', icon: Icons.code_outlined),
    ],
  ),
];

const NavGroupDef appSystemNavGroup = NavGroupDef(
  title: 'HỆ THỐNG',
  items: [
    NavItemDef(index: 3, label: 'Cloud GCS', icon: Icons.cloud_outlined),
    NavItemDef(index: 4, label: 'Config YAML', icon: Icons.tune_outlined),
    NavItemDef(index: 5, label: 'Process Logs', icon: Icons.terminal_outlined),
    NavItemDef(index: 6, label: 'Cài đặt', icon: Icons.settings_outlined),
  ],
);

/// Compact 48px icon-only navigation rail ("Hairline" Design System v2).
class AppRail extends StatelessWidget {
  final int selectedNavIndex;
  final ValueChanged<int> onSelectNav;

  const AppRail({
    super.key,
    required this.selectedNavIndex,
    required this.onSelectNav,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    return Container(
      width: AppSize.rail,
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(
          right: BorderSide(color: c.border, width: 1),
        ),
      ),
      child: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
              child: Column(
                children: [
                  for (int g = 0; g < appTopNavGroups.length; g++) ...[
                    if (g > 0)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpace.sm,
                          vertical: AppSpace.xs,
                        ),
                        child: Divider(height: 1, thickness: 1, color: c.border),
                      ),
                    for (final item in appTopNavGroups[g].items)
                      _RailItem(
                        item: item,
                        isActive: selectedNavIndex == item.index,
                        onTap: () => onSelectNav(item.index),
                      ),
                  ],
                ],
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: c.border, width: 1),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final item in appSystemNavGroup.items)
                  _RailItem(
                    item: item,
                    isActive: selectedNavIndex == item.index,
                    onTap: () => onSelectNav(item.index),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RailItem extends StatefulWidget {
  final NavItemDef item;
  final bool isActive;
  final VoidCallback onTap;

  const _RailItem({
    required this.item,
    required this.isActive,
    required this.onTap,
  });

  @override
  State<_RailItem> createState() => _RailItemState();
}

class _RailItemState extends State<_RailItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.xs,
        vertical: AppSpace.xxs,
      ),
      child: Tooltip(
        message: widget.item.label,
        waitDuration: const Duration(milliseconds: 400),
        child: MouseRegion(
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: InkWell(
            onTap: widget.onTap,
            borderRadius: BorderRadius.circular(AppRadius.control),
            child: AnimatedContainer(
              duration: AppMotion.fast,
              width: AppSize.rail - AppSpace.sm,
              height: AppSize.form,
              decoration: BoxDecoration(
                color: widget.isActive || _hovered
                    ? c.surfaceRaised
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(AppRadius.control),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (widget.isActive)
                    Positioned(
                      left: 0,
                      top: AppSpace.xs + AppSpace.xxs,
                      bottom: AppSpace.xs + AppSpace.xxs,
                      child: Container(
                        width: 2,
                        decoration: BoxDecoration(
                          color: c.accent,
                          borderRadius: BorderRadius.circular(AppRadius.chip),
                        ),
                      ),
                    ),
                  Icon(
                    widget.item.icon,
                    size: 16,
                    color: widget.isActive
                        ? c.accentText
                        : (_hovered ? c.text : c.textSecondary),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
