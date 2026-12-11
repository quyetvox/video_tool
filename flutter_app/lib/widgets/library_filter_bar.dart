import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/library_filter_state.dart';
import '../core/providers.dart';
import '../theme/app_palette.dart';
import '../theme/tokens.dart';
import 'app_kit.dart';

/// Unified, compact, theme-aware filter bar for video resource galleries
/// (`All`, `Gốc`, `Cắt`, `Ghép`, `Dịch`), folder selector, and per-project
/// search field — wired to [activeProjectFilterProvider],
/// [projectFolderOptionsProvider], [projectVideosProvider], and
/// [libraryFilterProvider] without changing the active tool tab.
class LibraryFilterBar extends ConsumerStatefulWidget {
  final ValueChanged<LibraryFilter>? onFilterChanged;
  final EdgeInsetsGeometry? padding;
  final bool showSearch;
  final bool compact;

  const LibraryFilterBar({
    super.key,
    this.onFilterChanged,
    this.padding,
    this.showSearch = true,
    this.compact = false,
  });

  @override
  ConsumerState<LibraryFilterBar> createState() => _LibraryFilterBarState();
}

class _LibraryFilterBarState extends ConsumerState<LibraryFilterBar> {
  static const String _allFoldersValue = '__all__';
  int _resetNonce = 0;

  String _shortLabel(LibraryFilter filter) {
    switch (filter) {
      case LibraryFilter.all:
        return 'All';
      case LibraryFilter.src:
        return 'Gốc';
      case LibraryFilter.cut:
        return 'Cắt';
      case LibraryFilter.merge:
        return 'Ghép';
      case LibraryFilter.output:
        return 'Dịch';
    }
  }

  int _countFor(
    LibraryFilter filter, {
    required int srcCount,
    required int cutCount,
    required int mergeCount,
    required int outCount,
    required int customCount,
  }) {
    switch (filter) {
      case LibraryFilter.all:
        return srcCount + cutCount + mergeCount + outCount + customCount;
      case LibraryFilter.src:
        return srcCount;
      case LibraryFilter.cut:
        return cutCount;
      case LibraryFilter.merge:
        return mergeCount;
      case LibraryFilter.output:
        return outCount;
    }
  }

  void _selectCategory(String? project, LibraryFilter filter) {
    ref
        .read(projectResourceFilterMapProvider.notifier)
        .setCategory(project, filter);
    ref.read(libraryFilterProvider.notifier).state = filter;
    widget.onFilterChanged?.call(filter);
  }

  void _resetAll(String? project) {
    ref.read(projectResourceFilterMapProvider.notifier).resetProject(project);
    ref.read(libraryFilterProvider.notifier).state = LibraryFilter.all;
    setState(() => _resetNonce++);
    widget.onFilterChanged?.call(LibraryFilter.all);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final project = ref.watch(activeProjectProvider);
    final activeFilter = ref.watch(activeProjectFilterProvider);
    final legacyFilter = ref.watch(libraryFilterProvider);
    final folderOptions = ref.watch(projectFolderOptionsProvider);
    final projectVideos = ref.watch(projectVideosProvider).value ?? const {};

    final activeCategory = (activeFilter.category == LibraryFilter.all &&
            legacyFilter != LibraryFilter.all)
        ? legacyFilter
        : activeFilter.category;

    final srcCount = projectVideos['srcFiles']?.length ?? 0;
    final cutCount = projectVideos['cutFiles']?.length ?? 0;
    final mergeCount = projectVideos['mergeFiles']?.length ?? 0;
    final outCount = projectVideos['outputFiles']?.length ?? 0;
    final customCount = projectVideos['customFiles']?.length ?? 0;

    final hasActiveFolder =
        activeFilter.folderPath != null && activeFilter.folderPath!.isNotEmpty;
    final hasAnyFilter = activeCategory != LibraryFilter.all ||
        hasActiveFolder ||
        activeFilter.searchQuery.isNotEmpty;

    final searchKey = _resetNonce == 0
        ? ValueKey('library_search_${project ?? 'default'}')
        : ValueKey('library_search_${project ?? 'default'}_$_resetNonce');

    final searchField = widget.showSearch
        ? AppSearchField(
            key: searchKey,
            width: widget.compact ? null : 200,
            height: AppSize.control,
            initialValue: activeFilter.searchQuery,
            hint: 'Tìm theo tên hoặc thư mục...',
            onChanged: (val) => ref
                .read(projectResourceFilterMapProvider.notifier)
                .setSearchQuery(project, val),
            onClear: () => ref
                .read(projectResourceFilterMapProvider.notifier)
                .setSearchQuery(project, ''),
          )
        : null;

    final folderSelector = PopupMenuButton<String>(
      tooltip: 'Lọc theo thư mục',
      onSelected: (val) {
        final next = val == _allFoldersValue ? null : val;
        ref
            .read(projectResourceFilterMapProvider.notifier)
            .setFolderPath(project, next);
      },
      itemBuilder: (context) => [
        PopupMenuItem<String>(
          value: _allFoldersValue,
          child: Text(
            'Tất cả thư mục',
            style: t.label.copyWith(
              color: !hasActiveFolder ? c.accentText : c.text,
              fontWeight: !hasActiveFolder ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
        for (final opt in folderOptions)
          PopupMenuItem<String>(
            value: opt.path,
            child: Text(
              '${opt.path} (${opt.count})',
              style: t.label.copyWith(
                color: activeFilter.folderPath == opt.path
                    ? c.accentText
                    : c.text,
                fontWeight: activeFilter.folderPath == opt.path
                    ? FontWeight.w600
                    : FontWeight.w400,
              ),
            ),
          ),
      ],
      child: Container(
        height: AppSize.compact,
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
        decoration: BoxDecoration(
          color: hasActiveFolder ? c.accent.tint() : c.inset,
          borderRadius: BorderRadius.circular(AppRadius.chip),
          border: Border.all(
            color: hasActiveFolder ? c.accent : c.border,
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.folder_outlined,
              size: 13,
              color: hasActiveFolder ? c.accentText : c.textSecondary,
            ),
            const SizedBox(width: AppSpace.xs),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: widget.compact ? 110 : 150),
              child: Text(
                hasActiveFolder ? activeFilter.folderPath! : 'Thư mục',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.label.copyWith(
                  color: hasActiveFolder ? c.accentText : c.textSecondary,
                  fontWeight:
                      hasActiveFolder ? FontWeight.w600 : FontWeight.w500,
                  height: 1.0,
                ),
              ),
            ),
            const SizedBox(width: AppSpace.xxs),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 14,
              color: hasActiveFolder ? c.accentText : c.textMuted,
            ),
          ],
        ),
      ),
    );

    final chipsAndFolder = Wrap(
      spacing: AppSpace.xs,
      runSpacing: AppSpace.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final filter in LibraryFilter.values)
          AppFilterChip(
            label: _shortLabel(filter),
            count: _countFor(
              filter,
              srcCount: srcCount,
              cutCount: cutCount,
              mergeCount: mergeCount,
              outCount: outCount,
              customCount: customCount,
            ),
            isSelected: activeCategory == filter,
            onTap: () => _selectCategory(project, filter),
          ),
        folderSelector,
        if (hasAnyFilter)
          AppIconButton(
            icon: Icons.filter_alt_off_outlined,
            size: 14,
            color: c.accentText,
            tooltip: 'Xóa bộ lọc',
            onPressed: () => _resetAll(project),
          ),
      ],
    );

    return Padding(
      padding:
          widget.padding ?? const EdgeInsets.symmetric(horizontal: AppSpace.sm),
      child: widget.compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (searchField != null) ...[
                  searchField,
                  const SizedBox(height: AppSpace.xs),
                ],
                chipsAndFolder,
              ],
            )
          : Wrap(
              spacing: AppSpace.sm,
              runSpacing: AppSpace.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                chipsAndFolder,
                if (searchField != null) searchField,
              ],
            ),
    );
  }
}
