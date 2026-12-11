import 'dart:io';
import 'package:flutter/material.dart';
import '../../../../theme/app_theme.dart';
import '../../../../core/studio_state_notifier.dart';
import '../../../../models/studio_state.dart';
import '../../../../utils/color_parser_utils.dart';
import '../../../../utils/time_format_utils.dart';
import '../../../../widgets/app_kit.dart';
import '../../../../widgets/settings_section_card.dart';
import '../../../../widgets/smart_color_picker_row.dart';
import 'studio_property_rows.dart';

/// Contextual Inspector Card shown at the top of the Properties Panel
/// when an AudioClip or OverlayClip is selected on the Timeline or Canvas.
class StudioClipInspectorCard extends StatelessWidget {
  final StudioSnapshot state;
  final StudioStateNotifier notifier;

  const StudioClipInspectorCard({
    super.key,
    required this.state,
    required this.notifier,
  });

  @override
  Widget build(BuildContext context) {
    final selId = state.selectedClipId;
    if (selId == null) return const SizedBox.shrink();

    // 1. Check if an AudioClip is selected
    final audioClip = state.audioClips.cast<AudioClip?>().firstWhere(
          (a) => a?.id == selId,
          orElse: () => null,
        );
    if (audioClip != null) {
      return _buildAudioClipInspector(context, audioClip);
    }

    // 2. Check if an OverlayClip is selected
    final overlayClip = state.overlayClips.cast<OverlayClip?>().firstWhere(
          (c) => c?.id == selId,
          orElse: () => null,
        );
    if (overlayClip != null) {
      if (overlayClip.isInpaint) {
        return _buildInpaintClipInspector(context, overlayClip);
      }
      return _buildOverlayClipInspector(context, overlayClip);
    }

    return const SizedBox.shrink();
  }

  Widget _buildAudioClipInspector(BuildContext context, AudioClip clip) {
    final c = context.colors;
    final t = context.text;
    final track = state.audioTracks.cast<StudioAudioTrack?>().firstWhere(
          (t) => t?.id == clip.trackId,
          orElse: () => null,
        );
    final trackName = track?.name ?? 'Âm thanh';
    final dur = (clip.end - clip.start).clamp(0.0, 9999.0);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: SettingsSectionCard(
        title: 'THUỘC TÍNH CLIP ÂM THANH',
        icon: Icons.music_note,
        subtitle: clip.name,
        trailing: AppIconButton(
          icon: Icons.close,
          size: 14,
          color: c.textMuted,
          tooltip: 'Bỏ chọn clip',
          onPressed: () => notifier.selectClip(null),
        ),
        children: [
          // 1. Track Badge & Time Range
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
                decoration: BoxDecoration(
                  color: c.trackAudio.tint(),
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                  border: Border.all(color: c.trackAudio.tint(0.28)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.music_note_outlined, size: 11, color: c.trackAudio),
                    const SizedBox(width: AppSpace.xs),
                    Text(
                      trackName,
                      style: t.label.copyWith(color: c.trackAudio, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: Text(
                  '⏱️ ${TimeFormatUtils.formatDuration(clip.start)} – ${TimeFormatUtils.formatDuration(clip.end)} (${dur.toStringAsFixed(1)}s)',
                  style: t.mono(size: 11, color: c.textSecondary),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.md),

          // 2. Volume Slider & Mute Toggle
          Container(
            padding: const EdgeInsets.all(AppSpace.sm),
            decoration: BoxDecoration(
              color: c.inset,
              borderRadius: BorderRadius.circular(AppRadius.control),
              border: Border.all(color: c.border, width: 1),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        AppIconButton(
                          icon: clip.muted ? Icons.volume_off : Icons.volume_up,
                          size: 16,
                          color: clip.muted ? c.danger : c.trackAudio,
                          tooltip: clip.muted ? 'Bật âm thanh clip' : 'Tắt tiếng clip',
                          onPressed: () => notifier.toggleAudioClipMute(clip.id),
                        ),
                        const SizedBox(width: AppSpace.xs),
                        Text(
                          clip.muted ? 'ĐÃ TẮT TIẾNG' : 'Âm lượng clip: ${clip.volume}%',
                          style: t.bodyStrong.copyWith(
                            color: clip.muted ? c.danger : c.text,
                          ),
                        ),
                      ],
                    ),
                    if (clip.volume != 100)
                      AppButton(
                        label: '100%',
                        height: AppSize.compact,
                        fontSize: 10,
                        variant: AppButtonVariant.secondary,
                        onPressed: () => notifier.setAudioClipVolume(clip.id, 100),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpace.xs),
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    activeTrackColor: c.trackAudio,
                    inactiveTrackColor: c.surfaceRaised,
                    thumbColor: c.trackAudio,
                    overlayColor: c.trackAudio.tint(0.16),
                    trackHeight: 3.5,
                    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                  ),
                  child: Slider(
                    value: clip.volume.toDouble().clamp(0.0, 200.0),
                    min: 0.0,
                    max: 200.0,
                    divisions: 200,
                    onChanged: (val) => notifier.setAudioClipVolume(clip.id, val.round()),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('0%', style: t.caption.copyWith(color: c.textMuted)),
                    Text('100% (Gốc)', style: t.caption.copyWith(color: c.textMuted)),
                    Text('200% (Gấp đôi)', style: t.caption.copyWith(color: c.textMuted)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // 3. Delete Clip Button
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              AppButton(
                icon: Icons.delete_outline,
                label: 'Xoá clip này',
                height: 26,
                fontSize: 11,
                variant: AppButtonVariant.danger,
                onPressed: () => notifier.removeAudioClip(clip.id),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildOverlayClipInspector(BuildContext context, OverlayClip clip) {
    final c = context.colors;
    final t = context.text;
    final track = state.overlayTracks.cast<OverlayTrack?>().firstWhere(
          (t) => t?.id == clip.trackId,
          orElse: () => null,
        );
    final trackName = track?.name ?? 'Lớp phủ';
    final dur = (clip.end - clip.start).clamp(0.0, 9999.0);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: SettingsSectionCard(
        title: 'THUỘC TÍNH LỚP PHỦ',
        icon: Icons.image_outlined,
        subtitle: clip.name,
        trailing: AppIconButton(
          icon: Icons.close,
          size: 14,
          color: c.textMuted,
          tooltip: 'Bỏ chọn lớp phủ',
          onPressed: () => notifier.selectClip(null),
        ),
        children: [
          // 1. Track Badge & Time Range
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
                decoration: BoxDecoration(
                  color: c.info.tint(),
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                  border: Border.all(color: c.info.tint(0.28)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.image_outlined, size: 11, color: c.info),
                    const SizedBox(width: AppSpace.xs),
                    Text(
                      trackName,
                      style: t.label.copyWith(color: c.info, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: Text(
                  '⏱️ ${TimeFormatUtils.formatDuration(clip.start)} – ${TimeFormatUtils.formatDuration(clip.end)} (${dur.toStringAsFixed(1)}s)',
                  style: t.mono(size: 11, color: c.textSecondary),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.sm),

          // 2. Opacity Slider
          Container(
            padding: const EdgeInsets.all(AppSpace.sm),
            decoration: BoxDecoration(
              color: c.inset,
              borderRadius: BorderRadius.circular(AppRadius.control),
              border: Border.all(color: c.border, width: 1),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Độ mờ (Opacity): ${(clip.opacity * 100).round()}%',
                      style: t.label.copyWith(color: c.text, fontWeight: FontWeight.w600),
                    ),
                    if (clip.opacity != 1.0)
                      AppButton(
                        label: '100%',
                        height: AppSize.compact,
                        fontSize: 10,
                        variant: AppButtonVariant.secondary,
                        onPressed: () => notifier.updateOverlayClipGeometry(clip.id, opacity: 1.0),
                      ),
                  ],
                ),
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    activeTrackColor: c.info,
                    inactiveTrackColor: c.surfaceRaised,
                    thumbColor: c.info,
                    trackHeight: 3.5,
                    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
                  ),
                  child: Slider(
                    value: clip.opacity.clamp(0.0, 1.0),
                    min: 0.0,
                    max: 1.0,
                    onChanged: (v) => notifier.updateOverlayClipGeometry(clip.id, opacity: v),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.sm),

          // 3. Geometry (X, Y, W, H) - Realtime synchronized with Canvas
          Container(
            padding: const EdgeInsets.all(AppSpace.sm),
            decoration: BoxDecoration(
              color: c.inset,
              borderRadius: BorderRadius.circular(AppRadius.control),
              border: Border.all(color: c.border, width: 1),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Vị trí & Kích thước (Đồng bộ Canvas):',
                  style: t.label.copyWith(color: c.textSecondary, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: AppSpace.xs),
                Row(
                  children: [
                    Expanded(
                      child: _buildMiniParamSlider(
                        context: context,
                        label: 'X (${clip.x.toStringAsFixed(1)}%)',
                        value: clip.x.clamp(0.0, 95.0),
                        min: 0.0,
                        max: 95.0,
                        color: c.info,
                        onChanged: (v) => notifier.updateOverlayClipGeometry(clip.id, x: v),
                      ),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: _buildMiniParamSlider(
                        context: context,
                        label: 'Y (${clip.y.toStringAsFixed(1)}%)',
                        value: clip.y.clamp(0.0, 95.0),
                        min: 0.0,
                        max: 95.0,
                        color: c.info,
                        onChanged: (v) => notifier.updateOverlayClipGeometry(clip.id, y: v),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.xs),
                Row(
                  children: [
                    Expanded(
                      child: _buildMiniParamSlider(
                        context: context,
                        label: 'Rộng (${clip.width.toStringAsFixed(1)}%)',
                        value: clip.width.clamp(5.0, 100.0),
                        min: 5.0,
                        max: 100.0,
                        color: c.accentText,
                        onChanged: (v) => notifier.updateOverlayClipGeometry(clip.id, width: v),
                      ),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: _buildMiniParamSlider(
                        context: context,
                        label: 'Cao (${clip.height.toStringAsFixed(1)}%)',
                        value: clip.height.clamp(5.0, 100.0),
                        min: 5.0,
                        max: 100.0,
                        color: c.accentText,
                        onChanged: (v) => notifier.updateOverlayClipGeometry(clip.id, height: v),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                _buildMiniParamSlider(
                  context: context,
                  label: 'Bo góc (${clip.borderRadius.toStringAsFixed(0)}px)',
                  value: clip.borderRadius.clamp(0.0, 32.0),
                  min: 0.0,
                  max: 32.0,
                  color: c.textMuted,
                  onChanged: (v) => notifier.updateOverlayClipGeometry(clip.id, borderRadius: v),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // 4. Delete Overlay Button
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              AppButton(
                icon: Icons.delete_outline,
                label: 'Xoá lớp phủ này',
                height: 26,
                fontSize: 11,
                variant: AppButtonVariant.danger,
                onPressed: () => notifier.removeOverlayClip(clip.id),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInpaintClipInspector(BuildContext context, OverlayClip clip) {
    final c = context.colors;
    final t = context.text;
    final track = state.overlayTracks.cast<OverlayTrack?>().firstWhere(
          (t) => t?.id == clip.trackId,
          orElse: () => null,
        );
    final trackName = track?.name ?? 'Lớp phủ';
    final dur = (clip.end - clip.start).clamp(0.0, 9999.0);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: SettingsSectionCard(
        title: 'THUỘC TÍNH VÙNG CHE MỜ (INPAINT)',
        icon: Icons.blur_on,
        subtitle: clip.name,
        trailing: AppIconButton(
          icon: Icons.close,
          size: 14,
          color: c.textMuted,
          tooltip: 'Bỏ chọn vùng che mờ',
          onPressed: () => notifier.selectClip(null),
        ),
        children: [
          // 1. Track Badge & Time Range
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
                decoration: BoxDecoration(
                  color: c.danger.tint(),
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                  border: Border.all(color: c.danger.tint(0.28)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.blur_on, size: 11, color: c.danger),
                    const SizedBox(width: AppSpace.xs),
                    Text(
                      trackName,
                      style: t.label.copyWith(color: c.danger, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: Text(
                  '⏱️ ${TimeFormatUtils.formatDuration(clip.start)} – ${TimeFormatUtils.formatDuration(clip.end)} (${dur.toStringAsFixed(1)}s)',
                  style: t.mono(size: 11, color: c.textSecondary),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.sm),

          // 2. Inpaint Engine Dropdown & Parameters
          Container(
            padding: const EdgeInsets.all(AppSpace.sm),
            decoration: BoxDecoration(
              color: c.inset,
              borderRadius: BorderRadius.circular(AppRadius.control),
              border: Border.all(color: c.border, width: 1),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                StudioDropdownRow<String>(
                  label: 'Chế độ Che Mờ (Engine):',
                  value: clip.inpaintEngine,
                  items: [
                    const DropdownMenuItem(value: 'box_color', child: Text('Hộp Màu Tối (Solid Box)')),
                    const DropdownMenuItem(value: 'ffmpeg_blur', child: Text('Mờ Kính (FFmpeg Blur)')),
                    if (!Platform.isWindows)
                      const DropdownMenuItem(value: 'apple_vision_inpaint', child: Text('Apple Vision AI Inpaint')),
                    const DropdownMenuItem(value: 'opencv', child: Text('OpenCV Inpaint')),
                  ],
                  onChanged: (v) {
                    if (v != null) notifier.updateOverlayClipProperties(clip.id, inpaintEngine: v);
                  },
                ),

                if (clip.inpaintEngine != 'box_color') ...[
                  const SizedBox(height: 6),
                  StudioSliderRow(
                    label: 'Độ Mờ Kính (blur_radius):',
                    value: clip.blurRadius.toDouble(),
                    min: 5.0,
                    max: 80.0,
                    onChanged: (v) => notifier.updateOverlayClipProperties(clip.id, blurRadius: v.toInt()),
                    format: (v) => '${v.toInt()} px',
                  ),
                ],

                if (clip.inpaintEngine == 'box_color') ...[
                  const SizedBox(height: 6),
                  SmartColorPickerRow(
                    label: 'Màu Nền Hộp:',
                    currentColor: clip.boxColor,
                    presets: const [
                      ColorPreset(label: '⚫ Đen (black)', code: '#000000', previewColor: Colors.black), // ui-exempt: user-selected inpaint clip color preset
                      ColorPreset(label: '🌑 Đen Slate (#0f172a)', code: '#0f172a', previewColor: Color(0xFF0F172A)), // ui-exempt: user-selected inpaint clip color preset
                      ColorPreset(label: '🔘 Xám Đậm (#1e1e1e)', code: '#1e1e1e', previewColor: Color(0xFF1E1E1E)), // ui-exempt: user-selected inpaint clip color preset
                      ColorPreset(label: '⚪ Trắng (white)', code: '#ffffff', previewColor: Colors.white), // ui-exempt: user-selected inpaint clip color preset
                    ],
                    onChanged: (hex) => notifier.updateOverlayClipProperties(clip.id, boxColor: hex),
                  ),
                  const SizedBox(height: 6),
                  StudioSliderRow(
                    label: 'Độ Đậm Nền (Opacity):',
                    value: clip.boxOpacity,
                    min: 0.1,
                    max: 1.0,
                    onChanged: (v) => notifier.updateOverlayClipProperties(clip.id, boxOpacity: v),
                    format: (v) => '${(v * 100).round()}%',
                  ),
                  const SizedBox(height: 6),
                  SmartColorPickerRow(
                    label: 'Màu Viền Hộp:',
                    currentColor: clip.borderColor,
                    presets: const [
                      ColorPreset(label: '🔴 Đỏ (#EF4444)', code: '#EF4444', previewColor: Color(0xFFEF4444)), // ui-exempt: user-selected inpaint clip border preset
                      ColorPreset(label: '⚪ Trắng (#FFFFFF)', code: '#FFFFFF', previewColor: Colors.white), // ui-exempt: user-selected inpaint clip border preset
                      ColorPreset(label: '🟡 Vàng (#FACC15)', code: '#FACC15', previewColor: Color(0xFFFACC15)), // ui-exempt: user-selected inpaint clip border preset
                      ColorPreset(label: '🚫 Không Viền (none)', code: '#00000000', previewColor: Colors.transparent),
                    ],
                    onChanged: (hex) => notifier.updateOverlayClipProperties(clip.id, borderColor: hex),
                  ),
                  const SizedBox(height: 6),
                  StudioSliderRow(
                    label: 'Độ Dày Viền:',
                    value: clip.borderWidth.toDouble(),
                    min: 0.0,
                    max: 5.0,
                    onChanged: (v) => notifier.updateOverlayClipProperties(clip.id, borderWidth: v.toInt()),
                    format: (v) => '${v.toInt()} px',
                  ),
                ],

                if (clip.inpaintEngine == 'apple_vision_inpaint' || clip.inpaintEngine == 'opencv') ...[
                  const SizedBox(height: 6),
                  StudioDropdownRow<String>(
                    label: 'Thuật Toán Inpaint:',
                    value: clip.method,
                    items: const [
                      DropdownMenuItem(value: 'vertical_gradient', child: Text('vertical_gradient (Khử Vệt Sọc)')),
                      DropdownMenuItem(value: 'navier_stokes', child: Text('navier_stokes (Dòng Chảy Fluid)')),
                      DropdownMenuItem(value: 'telea', child: Text('telea (Fast Marching)')),
                    ],
                    onChanged: (v) {
                      if (v != null) notifier.updateOverlayClipProperties(clip.id, method: v);
                    },
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),

          // 3. Geometry (X, Y, W, H) - Realtime synchronized with Canvas
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: c.surfaceDark,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: c.border, width: 0.6),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Vị trí & Kích thước (Đồng bộ Canvas):',
                  style: t.label.copyWith(color: c.textSecondary, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: _buildMiniParamSlider(
                        context: context,
                        label: 'X (${clip.x.toStringAsFixed(1)}%)',
                        value: clip.x.clamp(0.0, 95.0),
                        min: 0.0,
                        max: 95.0,
                        color: c.danger,
                        onChanged: (v) => notifier.updateOverlayClipGeometry(clip.id, x: v),
                      ),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: _buildMiniParamSlider(
                        context: context,
                        label: 'Y (${clip.y.toStringAsFixed(1)}%)',
                        value: clip.y.clamp(0.0, 95.0),
                        min: 0.0,
                        max: 95.0,
                        color: c.danger,
                        onChanged: (v) => notifier.updateOverlayClipGeometry(clip.id, y: v),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.xs),
                Row(
                  children: [
                    Expanded(
                      child: _buildMiniParamSlider(
                        context: context,
                        label: 'Rộng (${clip.width.toStringAsFixed(1)}%)',
                        value: clip.width.clamp(5.0, 100.0),
                        min: 5.0,
                        max: 100.0,
                        color: c.danger,
                        onChanged: (v) => notifier.updateOverlayClipGeometry(clip.id, width: v),
                      ),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: _buildMiniParamSlider(
                        context: context,
                        label: 'Cao (${clip.height.toStringAsFixed(1)}%)',
                        value: clip.height.clamp(5.0, 100.0),
                        min: 5.0,
                        max: 100.0,
                        color: c.danger,
                        onChanged: (v) => notifier.updateOverlayClipGeometry(clip.id, height: v),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                _buildMiniParamSlider(
                  context: context,
                  label: 'Bo góc viền (${clip.borderRadius.toInt()}px)',
                  value: clip.borderRadius.clamp(0.0, 32.0),
                  min: 0.0,
                  max: 32.0,
                  color: c.textMuted,
                  onChanged: (v) => notifier.updateOverlayClipGeometry(clip.id, borderRadius: v),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // 4. Delete Button
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              AppButton(
                icon: Icons.delete_outline,
                label: 'Xoá vùng che mờ này',
                height: 26,
                fontSize: 11,
                variant: AppButtonVariant.danger,
                onPressed: () => notifier.removeOverlayClip(clip.id),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMiniParamSlider({
    required BuildContext context,
    required String label,
    required double value,
    required double min,
    required double max,
    required Color color,
    required ValueChanged<double> onChanged,
  }) {
    final c = context.colors;
    final t = context.text;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: t.caption.copyWith(color: c.textMuted)),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            activeTrackColor: color,
            inactiveTrackColor: c.surfaceRaised,
            thumbColor: color,
            trackHeight: 2.5,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 4),
          ),
          child: Slider(
            value: value,
            min: min,
            max: max,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}
