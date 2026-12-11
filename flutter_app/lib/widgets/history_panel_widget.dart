import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/studio_state_notifier.dart';
import '../theme/app_palette.dart';
import '../theme/tokens.dart';

class HistoryPanelWidget extends ConsumerWidget {
  const HistoryPanelWidget({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.watch(studioStateProvider.notifier);
    final history = notifier.history;
    final activeIndex = notifier.historyIndex;
    final c = context.colors;
    final t = context.text;

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(bottom: BorderSide(color: c.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
            decoration: BoxDecoration(
              color: c.inset,
              border: Border(bottom: BorderSide(color: c.border)),
            ),
            child: Row(
              children: [
                Icon(Icons.history_outlined, size: 14, color: c.textSecondary),
                const SizedBox(width: AppSpace.xs),
                Text(
                  'Lịch sử thao tác',
                  style: t.label.copyWith(color: c.text, fontWeight: FontWeight.w600),
                ),
                const Spacer(),
                Text(
                  '${history.length} bước',
                  style: t.caption.copyWith(color: c.textMuted),
                ),
              ],
            ),
          ),

          // Scrollable History List
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: AppSpace.xxs),
              itemCount: history.length,
              itemBuilder: (ctx, idx) {
                final item = history[idx];
                final isActive = idx == activeIndex;

                return InkWell(
                  onTap: () => notifier.restoreAt(idx),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
                    decoration: BoxDecoration(
                      color: isActive ? c.accent.tint() : Colors.transparent,
                      border: Border(
                        left: BorderSide(
                          color: isActive ? c.accent : Colors.transparent,
                          width: 2,
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 5,
                          height: 5,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isActive ? c.accent : c.textMuted,
                          ),
                        ),
                        const SizedBox(width: AppSpace.xs),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: t.caption.copyWith(
                                  color: isActive ? c.text : c.textSecondary,
                                  fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
                                ),
                              ),
                              Text(
                                item.time,
                                style: t.caption.copyWith(color: c.textMuted),
                              ),
                            ],
                          ),
                        ),
                        if (isActive)
                          Icon(Icons.check_outlined, size: 14, color: c.success),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
