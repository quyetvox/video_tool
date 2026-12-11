import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Thanh công cụ Sub-Header chuẩn mực cao 40px (AppSize.bar) dành cho từng tab tool trong Sub-Video.
/// Cung cấp trải nghiệm đồng nhất:
/// - Bên trái: Icon công cụ + Tên công cụ (Breadcrumb) + Tên tệp/dự án đang thao tác + Badge trạng thái (Co giãn an toàn).
/// - Bên phải: Cụm các nút hành động cốt lõi (Action Command Bar) của riêng công cụ đó.
class ToolHeaderToolbar extends StatelessWidget {
  final Widget? icon;
  final String title;
  final String? breadcrumb;
  final Widget? badge;
  final List<Widget> actions;

  const ToolHeaderToolbar({
    super.key,
    this.icon,
    required this.title,
    this.breadcrumb,
    this.badge,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;

    return Container(
      height: AppSize.bar,
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: AppSpace.xs),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(
          bottom: BorderSide(color: c.border, width: 1),
        ),
      ),
      child: Row(
        children: [
          // ── CỤM TRÁI: ICON + TITLE + BREADCRUMB + BADGE (CO GIÃN AN TOÀN TRÁNH TRÀN PIXEL) ──
          Expanded(
            child: Row(
              children: [
                if (icon != null) ...[
                  Container(
                    width: AppSize.compact,
                    height: AppSize.compact,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: c.surfaceRaised,
                      borderRadius: BorderRadius.circular(AppRadius.control),
                      border: Border.all(color: c.border, width: 1),
                    ),
                    child: icon!,
                  ),
                  const SizedBox(width: AppSpace.sm),
                ],

                // Tiêu đề & Breadcrumb bọc trong Flexible để không làm tràn hàng khi cửa sổ hẹp
                Flexible(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        flex: 2,
                        child: Text(
                          title,
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                          style: t.subtitle,
                        ),
                      ),
                      if (breadcrumb != null && breadcrumb!.isNotEmpty) ...[
                        const SizedBox(width: AppSpace.xs),
                        Icon(Icons.chevron_right_rounded, size: 14, color: c.textMuted),
                        const SizedBox(width: AppSpace.xs),
                        Flexible(
                          flex: 3,
                          child: Tooltip(
                            message: breadcrumb!,
                            child: Text(
                              breadcrumb!,
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                              style: t.label.copyWith(color: c.textSecondary),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                // Badge trạng thái
                if (badge != null) ...[
                  const SizedBox(width: AppSpace.sm),
                  badge!,
                ],
              ],
            ),
          ),

          const SizedBox(width: AppSpace.sm),

          // ── CỤM NÚT HÀNH ĐỘNG BÊN PHẢI (ACTIONS COMMAND BAR) ──
          if (actions.isNotEmpty)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: actions,
            ),
        ],
      ),
    );
  }
}
