import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../theme/app_theme.dart';
import '../../../../core/providers.dart';
import '../../../../core/studio_state_notifier.dart';
import '../../../../widgets/app_kit.dart';

/// Compact region display row + Gizmo activator button for Studio Properties.
/// Replicates the proven design from Video Editor's Subtitle Inspector
/// with full 2-way realtime synchronization between canvas gizmo and numerical inputs.
class StudioRegionEditRow extends ConsumerWidget {
  final String label;
  final List<double>? region;
  final StudioGizmoLayer layerType;
  final VoidCallback? onReset;
  final ValueChanged<List<double>>? onRegionChanged;
  final String nullLabel;

  const StudioRegionEditRow({
    super.key,
    required this.label,
    required this.region,
    required this.layerType,
    this.onReset,
    this.onRegionChanged,
    this.nullLabel = 'Tự động (Auto)',
  });

  FrameLayerType? _toFrameLayer(StudioGizmoLayer layer) {
    switch (layer) {
      case StudioGizmoLayer.inpaint:
        return FrameLayerType.inpaint;
      case StudioGizmoLayer.primarySub:
        return FrameLayerType.primarySub;
      case StudioGizmoLayer.secondarySub:
        return FrameLayerType.secondarySub;
      case StudioGizmoLayer.watermark:
        return FrameLayerType.watermark;
      case StudioGizmoLayer.none:
        return null;
    }
  }

  void _handleCoordChange(int index, double pctVal) {
    if (region == null || region!.length != 4 || onRegionChanged == null) return;
    final norm = (pctVal / 100.0).clamp(0.0, 1.0);
    final updated = List<double>.from(region!);
    updated[index] = double.parse(norm.toStringAsFixed(3));

    // Ensure valid bounding box constraints: top < bottom, left < right
    if (index == 0 && updated[0] >= updated[2]) {
      updated[0] = (updated[2] - 0.02).clamp(0.0, 1.0);
    } else if (index == 1 && updated[1] >= updated[3]) {
      updated[1] = (updated[3] - 0.02).clamp(0.0, 1.0);
    } else if (index == 2 && updated[2] <= updated[0]) {
      updated[2] = (updated[0] + 0.02).clamp(0.0, 1.0);
    } else if (index == 3 && updated[3] <= updated[1]) {
      updated[3] = (updated[1] + 0.02).clamp(0.0, 1.0);
    }

    onRegionChanged!(updated);
  }

  Widget _buildMiniCoordInput(
    BuildContext context,
    AppThemeColors c,
    AppText t,
    String tag,
    double valNorm,
    ValueChanged<double> onSubmitted,
  ) {
    final pctText = (valNorm * 100.0).toStringAsFixed(1);
    return Expanded(
      child: Container(
        height: AppSize.compact,
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
        decoration: BoxDecoration(
          color: c.inset,
          borderRadius: BorderRadius.circular(AppRadius.chip),
          border: Border.all(color: c.border.withOpacity(0.7), width: 1),
        ),
        child: Row(
          children: [
            Text(
              tag,
              style: t.caption.copyWith(
                fontWeight: FontWeight.w600,
                color: c.textMuted,
              ),
            ),
            const SizedBox(width: AppSpace.xs),
            Expanded(
              child: TextFormField(
                key: ValueKey('$tag-$pctText'),
                initialValue: pctText,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                textAlign: TextAlign.right,
                style: t.mono(
                  size: 11,
                  weight: FontWeight.w600,
                  color: c.text,
                  height: 1.1,
                ),
                decoration: InputDecoration(
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                  suffixText: '%',
                  suffixStyle: t.caption.copyWith(color: c.textMuted),
                ),
                onFieldSubmitted: (text) {
                  final parsed = double.tryParse(text.replaceAll('%', '').trim());
                  if (parsed != null) {
                    onSubmitted(parsed);
                  }
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = context.text;
    final isGizmoActive = ref.watch(isGizmoActiveProvider);
    final activeLayer = ref.watch(activeStudioGizmoLayerProvider);
    final isActive = isGizmoActive && activeLayer == layerType;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: t.label.copyWith(color: c.textSecondary),
          ),
          const SizedBox(height: AppSpace.xs),
          Row(
            children: [
              // Coordinate display box (monospace)
              Expanded(
                child: Container(
                  height: AppSize.form,
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
                  alignment: Alignment.centerLeft,
                  decoration: BoxDecoration(
                    color: c.inset,
                    borderRadius: BorderRadius.circular(AppRadius.control),
                    border: Border.all(
                      color: isActive ? c.accent : c.border,
                      width: isActive ? 1.5 : 1,
                    ),
                  ),
                  child: Text(
                    region != null && region!.length == 4
                        ? '${region!.map((e) => (e * 100).toStringAsFixed(1)).join('%, ')}%'
                        : nullLabel,
                    style: t.mono(
                      size: 11,
                      color: region != null ? c.accentText : c.textMuted,
                      height: 1.0,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpace.xs),

              // 🎯 Chỉnh Trên Video (32px) - Bidirectional Header & Gizmo Activator
              AppButton(
                variant: isActive ? AppButtonVariant.primary : AppButtonVariant.secondary,
                height: AppSize.form,
                icon: Icons.crop_free,
                label: isActive ? '✓ Đang Chỉnh' : '🎯 Chỉnh',
                onPressed: () {
                  if (isActive) {
                    // Turn off gizmo
                    ref.read(activeStudioGizmoLayerProvider.notifier).state =
                        StudioGizmoLayer.none;
                    ref.read(isGizmoActiveProvider.notifier).state = false;
                  } else {
                    // Turn on gizmo and sync both Studio & Global Toolbar providers
                    ref.read(isGizmoActiveProvider.notifier).state = true;
                    ref.read(activeStudioGizmoLayerProvider.notifier).state =
                        layerType;
                    final frameLayer = _toFrameLayer(layerType);
                    if (frameLayer != null) {
                      ref.read(activeGizmoLayerProvider.notifier).state =
                          frameLayer;
                    }
                  }
                },
              ),

              // Reset / Auto Button
              if (onReset != null) ...[
                const SizedBox(width: AppSpace.xs),
                AppButton.secondary(
                  height: AppSize.form,
                  label: 'Auto',
                  onPressed: onReset,
                ),
              ],
            ],
          ),

          // 4 Mini Numerical Inputs (Top, Left, Bottom, Right) for granular editing
          if (region != null && region!.length == 4 && onRegionChanged != null) ...[
            const SizedBox(height: AppSpace.xs),
            Row(
              children: [
                _buildMiniCoordInput(context, c, t, 'Y1', region![0], (v) => _handleCoordChange(0, v)),
                const SizedBox(width: AppSpace.xs),
                _buildMiniCoordInput(context, c, t, 'X1', region![1], (v) => _handleCoordChange(1, v)),
                const SizedBox(width: AppSpace.xs),
                _buildMiniCoordInput(context, c, t, 'Y2', region![2], (v) => _handleCoordChange(2, v)),
                const SizedBox(width: AppSpace.xs),
                _buildMiniCoordInput(context, c, t, 'X2', region![3], (v) => _handleCoordChange(3, v)),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
