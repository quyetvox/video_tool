import 'package:flutter/material.dart';
import '../theme/app_palette.dart';
import '../theme/tokens.dart';
import 'app_rail.dart';

/// Expanded 224px navigation panel ("Hairline" Design System v2).
class NavPanel extends StatelessWidget {
  final int selectedNavIndex;
  final ValueChanged<int> onSelectNav;

  const NavPanel({
    super.key,
    required this.selectedNavIndex,
    required this.onSelectNav,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    return Container(
      width: AppSize.nav,
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(
          right: BorderSide(color: c.border, width: 1),
        ),
      ),
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.sm,
                vertical: AppSpace.sm,
              ),
              children: [
                for (int g = 0; g < appTopNavGroups.length; g++) ...[
                  if (g > 0) const SizedBox(height: AppSpace.md),
                  _SectionHeader(title: appTopNavGroups[g].title),
                  for (final item in appTopNavGroups[g].items)
                    _NavPanelItem(
                      item: item,
                      isActive: selectedNavIndex == item.index,
                      onTap: () => onSelectNav(item.index),
                    ),
                ],
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.sm,
              vertical: AppSpace.sm,
            ),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: c.border, width: 1),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                _SectionHeader(title: appSystemNavGroup.title),
                for (final item in appSystemNavGroup.items)
                  _NavPanelItem(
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

class _SectionHeader extends StatelessWidget {
  final String title;

  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.sm,
        AppSpace.xs,
        AppSpace.sm,
        AppSpace.xs,
      ),
      child: Text(
        title,
        style: t.caption.copyWith(
          color: c.textMuted,
          letterSpacing: 0.6,
        ),
      ),
    );
  }
}

class _NavPanelItem extends StatefulWidget {
  final NavItemDef item;
  final bool isActive;
  final VoidCallback onTap;

  const _NavPanelItem({
    required this.item,
    required this.isActive,
    required this.onTap,
  });

  @override
  State<_NavPanelItem> createState() => _NavPanelItemState();
}

class _NavPanelItemState extends State<_NavPanelItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xxs),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: InkWell(
          onTap: widget.onTap,
          borderRadius: BorderRadius.circular(AppRadius.control),
          child: AnimatedContainer(
            duration: AppMotion.fast,
            height: AppSize.control,
            decoration: BoxDecoration(
              color: widget.isActive || _hovered
                  ? c.surfaceRaised
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadius.control),
            ),
            child: Stack(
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
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
                  child: Row(
                    children: [
                      Icon(
                        widget.item.icon,
                        size: 16,
                        color: widget.isActive
                            ? c.accentText
                            : (_hovered ? c.text : c.textSecondary),
                      ),
                      const SizedBox(width: AppSpace.sm),
                      Expanded(
                        child: Text(
                          widget.item.label,
                          overflow: TextOverflow.ellipsis,
                          style: (widget.isActive ? t.bodyStrong : t.body).copyWith(
                            color: widget.isActive
                                ? c.text
                                : (_hovered ? c.text : c.textSecondary),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
