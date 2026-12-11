import 'package:flutter/material.dart';
import 'nav_panel.dart';

/// Legacy compatibility wrapper delegating to [NavPanel].
/// New code should use [AppRail] or [NavPanel] directly.
@Deprecated('Use AppRail or NavPanel instead')
class ModernSidebar extends StatelessWidget {
  final int selectedNavIndex;
  final ValueChanged<int> onSelectNav;
  final String? activeLibraryFilter;
  final ValueChanged<String>? onSelectLibraryFilter;

  const ModernSidebar({
    super.key,
    required this.selectedNavIndex,
    required this.onSelectNav,
    this.activeLibraryFilter,
    this.onSelectLibraryFilter,
  });

  @override
  Widget build(BuildContext context) {
    return NavPanel(
      selectedNavIndex: selectedNavIndex,
      onSelectNav: onSelectNav,
    );
  }
}
