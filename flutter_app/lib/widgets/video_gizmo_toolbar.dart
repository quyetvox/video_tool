import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/providers.dart';
import '../theme/app_palette.dart';
import '../theme/app_typography.dart';
import '../theme/tokens.dart';

/// Thanh công cụ điều khiển Lớp Căn Chỉnh & Khung Gizmo chuẩn hóa dùng chung
/// Cho Video Editor, Kể Chuyện Vlog, AI Review Phim và Canvas Studio.
class VideoGizmoToolbar extends ConsumerWidget {
  /// Widget phụ tùy chọn ở đầu thanh (ví dụ: Bộ chọn tỉ lệ 16:9 / 9:16)
  final Widget? leading;

  /// Khoảng đệm xung quanh thanh công cụ
  final EdgeInsetsGeometry padding;

  /// Cho phép vô hiệu hóa khi không có video
  final bool enabled;

  /// Callback khi chọn lớp căn chỉnh (hữu ích cho Canvas Studio)
  final ValueChanged<FrameLayerType>? onLayerSelected;

  /// Callback khôi phục vị trí lớp hiện tại
  final ValueChanged<FrameLayerType>? onResetLayer;

  /// Widget tùy chọn ở cuối thanh (ví dụ: nút tạo nhanh clip che mờ)
  final Widget? trailing;

  const VideoGizmoToolbar({
    super.key,
    this.leading,
    this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    this.enabled = true,
    this.onLayerSelected,
    this.onResetLayer,
    this.trailing,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = context.text;
    final isGizmoActive = ref.watch(isGizmoActiveProvider);
    final activeLayer = ref.watch(activeGizmoLayerProvider);

    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: c.surfaceRaised.tint(0.4),
        border: Border(bottom: BorderSide(color: c.border)),
      ),
      child: Row(
        children: [
          // ── Nhóm bên trái: Leading, Nhãn, và 4 Lớp Căn Chỉnh (Có thể cuộn ngang an toàn) ──
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (leading != null) ...[
                    leading!,
                    const SizedBox(width: AppSpace.sm),
                    Container(width: 1, height: 18, color: c.border),
                    const SizedBox(width: AppSpace.sm),
                  ],

                  // Nhãn tiêu đề
                  Text(
                    'Lớp Căn Chỉnh:',
                    style: t.label.copyWith(
                      color: enabled ? c.textSecondary : c.textMuted.tint(0.45),
                    ),
                  ),
                  const SizedBox(width: AppSpace.sm),

                  // 1. Layer Inpaint (Xóa Sub Cũ)
                  _buildLayerPill(
                    c: c,
                    t: t,
                    label: '🟦 Inpaint Sub Cũ',
                    isActive: enabled && isGizmoActive && activeLayer == FrameLayerType.inpaint,
                    activeColor: c.info,
                    enabled: enabled,
                    onTap: () {
                      ref.read(isGizmoActiveProvider.notifier).state = true;
                      ref.read(activeGizmoLayerProvider.notifier).state = FrameLayerType.inpaint;
                      onLayerSelected?.call(FrameLayerType.inpaint);
                    },
                  ),
                  const SizedBox(width: AppSpace.xs),

                  // 2. Layer Primary Sub (Sub Chính)
                  _buildLayerPill(
                    c: c,
                    t: t,
                    label: '🟨 Sub Chính',
                    isActive: enabled && isGizmoActive && activeLayer == FrameLayerType.primarySub,
                    activeColor: c.accent,
                    enabled: enabled,
                    onTap: () {
                      ref.read(isGizmoActiveProvider.notifier).state = true;
                      ref.read(activeGizmoLayerProvider.notifier).state = FrameLayerType.primarySub;
                      onLayerSelected?.call(FrameLayerType.primarySub);
                    },
                  ),
                  const SizedBox(width: AppSpace.xs),

                  // 3. Layer Secondary Sub (Sub Phụ)
                  _buildLayerPill(
                    c: c,
                    t: t,
                    label: '🔷 Sub Phụ',
                    isActive: enabled && isGizmoActive && activeLayer == FrameLayerType.secondarySub,
                    activeColor: c.ai,
                    enabled: enabled,
                    onTap: () {
                      ref.read(isGizmoActiveProvider.notifier).state = true;
                      ref.read(activeGizmoLayerProvider.notifier).state = FrameLayerType.secondarySub;
                      onLayerSelected?.call(FrameLayerType.secondarySub);
                    },
                  ),
                  const SizedBox(width: AppSpace.xs),

                  // 4. Layer Watermark (Logo Thương Hiệu)
                  _buildLayerPill(
                    c: c,
                    t: t,
                    label: '🟩 Watermark',
                    isActive: enabled && isGizmoActive && activeLayer == FrameLayerType.watermark,
                    activeColor: c.success,
                    enabled: enabled,
                    onTap: () {
                      ref.read(isGizmoActiveProvider.notifier).state = true;
                      ref.read(activeGizmoLayerProvider.notifier).state = FrameLayerType.watermark;
                      onLayerSelected?.call(FrameLayerType.watermark);
                    },
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(width: AppSpace.sm),

          // ── Nhóm bên phải: Bật/Tắt Khung Gizmo & Nút Khôi Phục Vị Trí ──
          InkWell(
            onTap: enabled
                ? () {
                    ref.read(isGizmoActiveProvider.notifier).state = !isGizmoActive;
                  }
                : null,
            borderRadius: BorderRadius.circular(AppRadius.control),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
              decoration: BoxDecoration(
                color: (enabled && isGizmoActive)
                    ? c.accent.tint()
                    : c.surfaceRaised,
                borderRadius: BorderRadius.circular(AppRadius.control),
                border: Border.all(
                  color: (enabled && isGizmoActive)
                      ? c.accent
                      : c.border,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.crop_free,
                    size: 14,
                    color: (enabled && isGizmoActive)
                        ? c.accentText
                        : (enabled ? c.textSecondary : c.textMuted.tint(0.45)),
                  ),
                  const SizedBox(width: AppSpace.xs),
                  Text(
                    (enabled && isGizmoActive) ? 'Ẩn Khung Gizmo' : 'Hiện Khung Gizmo',
                    style: t.label.copyWith(
                      fontWeight: FontWeight.w600,
                      color: (enabled && isGizmoActive)
                          ? c.accentText
                          : (enabled ? c.textSecondary : c.textMuted.tint(0.45)),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: AppSpace.xs),

          IconButton(
            tooltip: 'Khôi phục vị trí lớp hiện tại về mặc định',
            icon: const Icon(Icons.refresh, size: 16),
            color: enabled ? c.textMuted : c.textMuted.tint(0.45),
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: AppSize.control, minHeight: AppSize.control),
            onPressed: enabled
                ? () {
                    if (onResetLayer != null) {
                      onResetLayer!(activeLayer);
                    } else {
                      final notifier = ref.read(configProvider.notifier);
                      switch (activeLayer) {
                        case FrameLayerType.inpaint:
                          notifier.setField((s) => s.copyWith(inpaintRegion: const [0.58, 0.08, 0.64, 0.94]));
                          break;
                        case FrameLayerType.primarySub:
                          notifier.setField((s) => s.copyWith(subtitleRegion: null));
                          break;
                        case FrameLayerType.secondarySub:
                          notifier.setField((s) => s.copyWith(subtitleSecondaryRegion: null));
                          break;
                        case FrameLayerType.watermark:
                          notifier.setField((s) => s.copyWith(watermarkRegion: const [0.02, 0.85, 0.05, 0.95]));
                          break;
                      }
                    }
                  }
                : null,
          ),
          if (trailing != null) ...[
            const SizedBox(width: AppSpace.xs),
            trailing!,
          ],
        ],
      ),
    );
  }

  Widget _buildLayerPill({
    required AppThemeColors c,
    required AppText t,
    required String label,
    required bool isActive,
    required Color activeColor,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(AppRadius.control),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
        decoration: BoxDecoration(
          color: isActive ? activeColor.tint() : Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadius.control),
          border: Border.all(
            color: isActive
                ? activeColor
                : (enabled ? c.border : c.border.tint(0.45)),
            width: 1,
          ),
        ),
        child: Text(
          label,
          style: t.label.copyWith(
            fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
            color: isActive
                ? activeColor
                : (enabled ? c.textSecondary : c.textMuted.tint(0.45)),
          ),
        ),
      ),
    );
  }
}
