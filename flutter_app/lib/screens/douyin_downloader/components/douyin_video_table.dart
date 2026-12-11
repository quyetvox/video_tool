import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../models/douyin_video_item.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/app_kit.dart';

/// Table / List view of extracted Douyin videos with selection, search, and download actions.
class DouyinVideoTable extends StatelessWidget {
  final List<DouyinVideoItem> displayItems;
  final DouyinVideoItem? selectedItem;
  final Set<int> selectedIndexes;
  final String searchQuery;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onToggleSelectAll;
  final ValueChanged<int> onToggleSelect;
  final ValueChanged<DouyinVideoItem> onItemSelected;
  final ValueChanged<DouyinVideoItem> onDownloadSingle;
  final int downloadingIndex;
  final bool isDownloadingAll;
  final VoidCallback? onDownloadAll;
  final bool isDownloadingSequential;
  final int sequentialCurrent;
  final int sequentialTotal;
  final String sequentialStatus;
  final VoidCallback onDownloadSequential;
  final VoidCallback onCancelSequential;

  const DouyinVideoTable({
    super.key,
    required this.displayItems,
    required this.selectedItem,
    required this.selectedIndexes,
    required this.searchQuery,
    required this.onSearchChanged,
    required this.onToggleSelectAll,
    required this.onToggleSelect,
    required this.onItemSelected,
    required this.onDownloadSingle,
    required this.downloadingIndex,
    required this.isDownloadingAll,
    required this.onDownloadAll,
    required this.isDownloadingSequential,
    required this.sequentialCurrent,
    required this.sequentialTotal,
    required this.sequentialStatus,
    required this.onDownloadSequential,
    required this.onCancelSequential,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;

    return Column(
      children: [
        // Search & Batch Download Bar
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: AppSpace.sm),
          child: Row(
            children: [
              InkWell(
                onTap: onToggleSelectAll,
                borderRadius: BorderRadius.circular(AppRadius.chip),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppCheckbox(
                        value: displayItems.isNotEmpty && displayItems.every((e) => selectedIndexes.contains(e.index)),
                        onChanged: (_) => onToggleSelectAll(),
                      ),
                      const SizedBox(width: AppSpace.sm),
                      Text(
                        'Tất cả (${displayItems.length})',
                        style: t.label.copyWith(color: c.text, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              ),
              if (selectedIndexes.isNotEmpty) ...[
                const SizedBox(width: AppSpace.sm),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xxs),
                  decoration: BoxDecoration(
                    color: c.accent.tint(),
                    borderRadius: BorderRadius.circular(AppRadius.chip),
                    border: Border.all(color: c.accent.tint(0.28), width: 1),
                  ),
                  child: Text(
                    'Đã chọn: ${selectedIndexes.length}',
                    style: t.caption.copyWith(color: c.accentText, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
              const Spacer(),
              if (isDownloadingSequential) ...[
                AppButton(
                  label: 'Dừng Tải',
                  icon: Icons.stop_circle_outlined,
                  variant: AppButtonVariant.danger,
                  height: AppSize.control,
                  onPressed: onCancelSequential,
                ),
              ] else ...[
                AppButton(
                  label: selectedIndexes.isEmpty
                      ? 'Tải Đã Chọn'
                      : 'Tải Tuần Tự (${selectedIndexes.length})',
                  icon: Icons.playlist_play_rounded,
                  variant: selectedIndexes.isNotEmpty ? AppButtonVariant.secondary : AppButtonVariant.ghost,
                  height: AppSize.control,
                  onPressed: selectedIndexes.isEmpty || isDownloadingAll ? null : onDownloadSequential,
                ),
                const SizedBox(width: AppSpace.sm),
                AppButton.primary(
                  label: 'Tải Hết (${displayItems.length})',
                  icon: Icons.download_outlined,
                  height: AppSize.control,
                  fontSize: 11,
                  isLoading: isDownloadingAll,
                  onPressed: isDownloadingAll || isDownloadingSequential ? null : onDownloadAll,
                ),
              ],
            ],
          ),
        ),

        // Sequential Download Progress Banner
        if (isDownloadingSequential)
          Container(
            margin: const EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: AppSpace.xs),
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: AppSpace.sm),
            decoration: BoxDecoration(
              color: c.success.tint(),
              borderRadius: BorderRadius.circular(AppRadius.control),
              border: Border.all(color: c.success.tint(0.28), width: 1),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    SizedBox(
                      width: 12,
                      height: 12,
                      child: CircularProgressIndicator(strokeWidth: 2, color: c.success),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: Text(
                        sequentialStatus,
                        overflow: TextOverflow.ellipsis,
                        style: t.label.copyWith(color: c.success, fontWeight: FontWeight.w600),
                      ),
                    ),
                    Text(
                      '$sequentialCurrent/$sequentialTotal',
                      style: t.mono(size: 11, weight: FontWeight.w600, color: c.text),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.xs),
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                  child: LinearProgressIndicator(
                    value: sequentialTotal > 0 ? (sequentialCurrent / sequentialTotal) : 0,
                    minHeight: 2,
                    backgroundColor: c.border,
                    valueColor: AlwaysStoppedAnimation<Color>(c.success),
                  ),
                ),
              ],
            ),
          ),

        // Search Input
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
          child: AppSearchField(
            hint: 'Lọc link theo ID, bitrate hoặc URL...',
            onChanged: onSearchChanged,
          ),
        ),

        const SizedBox(height: AppSpace.sm),

        // Items List
        Expanded(
          child: displayItems.isEmpty
              ? Center(
                  child: Text(
                    'Không có video nào khớp với bộ lọc',
                    style: t.label.copyWith(color: c.textMuted),
                  ),
                )
              : ListView.builder(
                  itemCount: displayItems.length,
                  itemBuilder: (ctx, idx) {
                    final it = displayItems[idx];
                    final isSelected = selectedItem?.index == it.index;
                    final isChecked = selectedIndexes.contains(it.index);

                    return Container(
                      margin: const EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: AppSpace.xs),
                      decoration: BoxDecoration(
                        color: isSelected ? c.surfaceRaised : c.inset,
                        borderRadius: BorderRadius.circular(AppRadius.control),
                        border: Border.all(
                          color: isSelected
                              ? c.accent
                              : (isChecked ? c.accent.tint(0.5) : c.border),
                          width: 1,
                        ),
                      ),
                      child: ListTile(
                        dense: true,
                        leading: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AppCheckbox(
                              value: isChecked,
                              onChanged: (_) => onToggleSelect(it.index),
                            ),
                            const SizedBox(width: AppSpace.xs),
                            Text(
                              '#${it.index.toString().padLeft(2, '0')}',
                              style: t.mono(size: 11, weight: FontWeight.w600, color: c.textMuted),
                            ),
                          ],
                        ),
                        title: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
                              decoration: BoxDecoration(
                                color: c.accent.tint(),
                                borderRadius: BorderRadius.circular(AppRadius.chip),
                              ),
                              child: Text(
                                it.resolution,
                                style: t.caption.copyWith(color: c.accentText, fontWeight: FontWeight.w600),
                              ),
                            ),
                            const SizedBox(width: AppSpace.sm),
                            Expanded(
                              child: Text(
                                (it.title != null && it.title!.isNotEmpty) ? it.title! : it.filename,
                                overflow: TextOverflow.ellipsis,
                                style: t.bodyStrong,
                              ),
                            ),
                          ],
                        ),
                        subtitle: Row(
                          children: [
                            if (it.isDownloaded)
                              Container(
                                margin: const EdgeInsets.only(top: AppSpace.xs, right: AppSpace.sm),
                                padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
                                decoration: BoxDecoration(
                                  color: c.success.tint(),
                                  borderRadius: BorderRadius.circular(AppRadius.chip),
                                ),
                                child: Text(
                                  '✓ Đã có trong src/',
                                  style: t.caption.copyWith(color: c.success),
                                ),
                              )
                            else if (it.isProbed)
                              Container(
                                margin: const EdgeInsets.only(top: AppSpace.xs, right: AppSpace.sm),
                                padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
                                decoration: BoxDecoration(
                                  color: c.info.tint(),
                                  borderRadius: BorderRadius.circular(AppRadius.chip),
                                ),
                                child: Text(
                                  '⚡ CDN Stream',
                                  style: t.caption.copyWith(color: c.info, fontWeight: FontWeight.w600),
                                ),
                              ),
                            Expanded(
                              child: Text(
                                it.rawUrl,
                                overflow: TextOverflow.ellipsis,
                                style: t.caption.copyWith(color: c.textMuted),
                              ),
                            ),
                          ],
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AppIconButton(
                              icon: Icons.copy_outlined,
                              size: 14,
                              color: c.textSecondary,
                              tooltip: 'Sao chép link',
                              onPressed: () {
                                Clipboard.setData(ClipboardData(text: it.directUrl));
                                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đã copy link!')));
                              },
                            ),
                            const SizedBox(width: AppSpace.xs),
                            downloadingIndex == it.index
                                ? SizedBox(
                                    width: AppSize.compact,
                                    height: AppSize.compact,
                                    child: Center(
                                      child: SizedBox(
                                        width: 14,
                                        height: 14,
                                        child: CircularProgressIndicator(strokeWidth: 2, color: c.accent),
                                      ),
                                    ),
                                  )
                                : AppIconButton(
                                    icon: Icons.download_outlined,
                                    size: 16,
                                    color: c.success,
                                    tooltip: 'Tải video này',
                                    onPressed: () => onDownloadSingle(it),
                                  ),
                          ],
                        ),
                        onTap: () => onItemSelected(it),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
