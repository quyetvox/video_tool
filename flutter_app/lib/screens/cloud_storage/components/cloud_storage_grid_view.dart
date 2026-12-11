import 'package:flutter/material.dart';
import '../../../core/cloud_storage_state.dart';
import '../../../models/cloud_item.dart';
import '../../../theme/app_theme.dart';
import 'cloud_storage_components.dart';

/// Grid View for Cloud Storage files and folders.
class CloudStorageGridView extends StatelessWidget {
  final List<CloudItem> items;
  final CloudStorageState state;
  final CloudStorageNotifier notifier;

  const CloudStorageGridView({
    super.key,
    required this.items,
    required this.state,
    required this.notifier,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;

    return GridView.builder(
      padding: const EdgeInsets.all(AppSpace.sm),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        childAspectRatio: 1.4,
        crossAxisSpacing: AppSpace.sm,
        mainAxisSpacing: AppSpace.sm,
      ),
      itemCount: items.length,
      itemBuilder: (ctx, idx) {
        final item = items[idx];
        final isSelected = state.selectedItem?.path == item.path;

        return InkWell(
          onTap: () => notifier.selectItem(item),
          onDoubleTap: () => notifier.navigateInto(item),
          borderRadius: BorderRadius.circular(AppRadius.control),
          child: Container(
            padding: const EdgeInsets.all(AppSpace.sm),
            decoration: BoxDecoration(
              color: isSelected ? c.surfaceRaised : c.inset,
              borderRadius: BorderRadius.circular(AppRadius.control),
              border: Border.all(
                color: isSelected ? c.accent : c.border,
                width: 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      item.isFolder
                          ? Icons.folder_outlined
                          : (item.isVideo ? Icons.videocam_outlined : Icons.insert_drive_file_outlined),
                      size: 16,
                      color: item.isFolder
                          ? c.accentText
                          : (item.isVideo ? c.info : c.textSecondary),
                    ),
                    const SizedBox(width: AppSpace.xs),
                    Expanded(
                      child: Text(
                        item.name,
                        style: t.label.copyWith(color: c.text, fontWeight: FontWeight.w600),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      item.sizeStr,
                      style: t.caption.copyWith(color: c.accentText),
                    ),
                    CloudStorageStatusBadge(item: item, mini: true),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
