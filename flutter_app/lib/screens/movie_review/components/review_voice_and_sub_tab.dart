import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/providers.dart';
import '../../../../theme/app_theme.dart';
import '../../../../widgets/app_kit.dart';
import '../../../../widgets/region_picker_dialog.dart';
import '../../../../widgets/settings_section_card.dart';
import '../controllers/movie_review_controller.dart';
import '../models/movie_review_model.dart';

class ReviewVoiceAndSubTab extends ConsumerWidget {
  final MovieReviewState state;
  final MovieReviewController controller;

  const ReviewVoiceAndSubTab({
    super.key,
    required this.state,
    required this.controller,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = context.text;
    final config = ref.watch(configProvider);
    final configNotifier = ref.read(configProvider.notifier);

    return ListView(
      padding: const EdgeInsets.all(AppSpace.md),
      children: [
        // 1. GIỌNG ĐỌC & HÒA ÂM DUCKING
        SettingsSectionCard(
          title: 'Giọng Đọc & Hòa Âm Nền',
          icon: Icons.record_voice_over_outlined,
          children: [
            DropdownButtonFormField<String>(
              value: state.ttsVoice,
              isExpanded: true,
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: c.surfaceRaised,
                contentPadding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.sm),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.control), borderSide: BorderSide(color: c.border)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.control), borderSide: BorderSide(color: c.border)),
              ),
              dropdownColor: c.surface,
              items: [
                DropdownMenuItem(value: 'hoai_my', child: Text('Hoài My (Nữ miền Nam - Truyền cảm)', style: t.body)),
                DropdownMenuItem(value: 'nam_minh', child: Text('Nam Minh (Nam miền Bắc - Trầm ấm)', style: t.body)),
                DropdownMenuItem(value: 'ban_mai', child: Text('Ban Mai (Nữ miền Bắc - Rõ ràng)', style: t.body)),
              ],
              onChanged: (v) {
                if (v != null) controller.setTtsVoice(v);
              },
            ),
            const SizedBox(height: AppSpace.sm),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Tốc độ đọc:', style: t.label.copyWith(color: c.textSecondary)),
                Text('${state.ttsSpeed.toStringAsFixed(2)}x', style: t.label.copyWith(fontWeight: FontWeight.w600, color: c.accentText)),
              ],
            ),
            Slider(
              value: state.ttsSpeed,
              min: 1.0,
              max: 1.5,
              divisions: 10,
              activeColor: c.accent,
              onChanged: (val) => controller.setTtsSpeed(val),
            ),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Âm lượng nền (Ducking):', style: t.label.copyWith(color: c.textSecondary)),
                Text(
                  state.bgmVolume == 0.0
                      ? 'Tắt tiếng phim (0%)'
                      : '${(state.bgmVolume * 100).round()}% (Hạ âm khi đọc)',
                  style: t.label.copyWith(
                    fontWeight: FontWeight.w600,
                    color: state.bgmVolume == 0.0 ? c.warning : c.success,
                  ),
                ),
              ],
            ),
            Slider(
              value: state.bgmVolume,
              min: 0.0,
              max: 0.50,
              divisions: 10,
              activeColor: c.accent,
              onChanged: (val) => controller.setBgmVolume(val),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.sm),

        // 2. KIỂU DÁNG PHỤ ĐỀ ASS (SUBTITLE STYLE)
        SettingsSectionCard(
          title: 'Kiểu Dáng Phụ Đề ASS',
          icon: Icons.subtitles_outlined,
          children: [
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text('Ghép phụ đề ASS theo giọng đọc', style: t.bodyStrong),
              subtitle: Text('Đồng bộ từng câu voiceover theo timing TTS', style: t.caption.copyWith(color: c.textMuted)),
              value: state.burnSubtitles,
              activeColor: c.accent,
              onChanged: (val) => controller.setBurnSubtitles(val ?? true),
            ),
            if (state.burnSubtitles) ...[
              const SizedBox(height: AppSpace.xs),
              // Font Name
              Row(
                children: [
                  Text('Phông chữ:', style: t.label.copyWith(color: c.textSecondary)),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: config.fontName.isNotEmpty ? config.fontName : 'Arial',
                      isDense: true,
                      decoration: InputDecoration(
                        isDense: true,
                        filled: true,
                        fillColor: c.surfaceRaised,
                        contentPadding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.control), borderSide: BorderSide(color: c.border)),
                      ),
                      dropdownColor: c.surface,
                      items: [
                        DropdownMenuItem(value: 'Arial', child: Text('Arial (Mặc định)', style: t.label.copyWith(color: c.text))),
                        DropdownMenuItem(value: 'Be Vietnam Pro', child: Text('Be Vietnam Pro', style: t.label.copyWith(color: c.text))),
                        DropdownMenuItem(value: 'Montserrat', child: Text('Montserrat', style: t.label.copyWith(color: c.text))),
                        DropdownMenuItem(value: 'Roboto', child: Text('Roboto', style: t.label.copyWith(color: c.text))),
                        DropdownMenuItem(value: 'Times New Roman', child: Text('Times New Roman', style: t.label.copyWith(color: c.text))),
                      ],
                      onChanged: (f) {
                        if (f != null) configNotifier.setField((cur) => cur.copyWith(fontName: f));
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.sm),

              // Font Size Slider
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Cỡ chữ:', style: t.label.copyWith(color: c.textSecondary)),
                  Text(
                    config.fontSize.isNotEmpty ? '${config.fontSize} pt' : 'Tự động (Auto)',
                    style: t.label.copyWith(fontWeight: FontWeight.w600, color: c.accentText),
                  ),
                ],
              ),
              Slider(
                value: (double.tryParse(config.fontSize) ?? 24.0).clamp(14.0, 48.0),
                min: 14.0,
                max: 48.0,
                divisions: 17,
                activeColor: c.accent,
                onChanged: (val) {
                  configNotifier.setField((cur) => cur.copyWith(fontSize: val.round().toString()));
                },
              ),

              // Colors (Chữ chính & Viền)
              Row(
                children: [
                  Expanded(
                    child: _buildColorPresetTile(
                      c,
                      t,
                      label: 'Màu chữ',
                      currentColor: config.fontColor,
                      options: [
                        {'label': 'Trắng', 'val': '&H00FFFFFF', 'color': Colors.white}, // ui-exempt: color picker preset
                        {'label': 'Vàng', 'val': '&H0000FFFF', 'color': const Color(0xFFFBBF24)}, // ui-exempt: color picker preset
                        {'label': 'Xanh', 'val': '&H00FFFF00', 'color': const Color(0xFF38BDF8)}, // ui-exempt: color picker preset
                      ],
                      onSelect: (val) => configNotifier.setField((cur) => cur.copyWith(fontColor: val)),
                    ),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: _buildColorPresetTile(
                      c,
                      t,
                      label: 'Màu viền',
                      currentColor: config.outlineColor,
                      options: [
                        {'label': 'Đen', 'val': '&H00000000', 'color': Colors.black}, // ui-exempt: color picker preset
                        {'label': 'Đỏ', 'val': '&H000000FF', 'color': const Color(0xFFEF4444)}, // ui-exempt: color picker preset
                        {'label': 'Tối', 'val': '&H00202020', 'color': const Color(0xFF1E293B)}, // ui-exempt: color picker preset
                      ],
                      onSelect: (val) => configNotifier.setField((cur) => cur.copyWith(outlineColor: val)),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
        const SizedBox(height: AppSpace.sm),

        // 3. LÀM MỜ / XÓA SUB CŨ (INPAINT)
        SettingsSectionCard(
          title: 'Làm Mờ / Xóa Sub Cũ (Inpaint)',
          icon: Icons.blur_on_outlined,
          children: [
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text('Làm mờ phụ đề cũ trên phim', style: t.bodyStrong),
              subtitle: Text('Áp dụng filter BoxBlur làm mờ vùng sub cũ', style: t.caption.copyWith(color: c.textMuted)),
              value: state.enableInpaint,
              activeColor: c.accent,
              onChanged: (val) => controller.setEnableInpaint(val ?? true),
            ),
            if (state.enableInpaint) ...[
              const SizedBox(height: AppSpace.xs),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Vùng sub mờ [Top, Left, Bottom, Right]:', style: t.label.copyWith(color: c.textSecondary)),
                  InkWell(
                    onTap: () {
                      configNotifier.setField((cur) => cur.copyWith(inpaintRegion: [0.58, 0.08, 0.64, 0.94]));
                    },
                    child: Text('Gán mẫu [0.58, 0.08, 0.64, 0.94]', style: t.caption.copyWith(color: c.accentText, fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.xs),
              Row(
                children: [
                  _buildRegionField(c, t, 'Top', config.inpaintRegion != null && config.inpaintRegion!.isNotEmpty ? config.inpaintRegion![0] : 0.58, (v) {
                    final cur = List<double>.from(config.inpaintRegion ?? [0.58, 0.08, 0.64, 0.94]);
                    cur[0] = v;
                    configNotifier.setField((s) => s.copyWith(inpaintRegion: cur));
                  }),
                  const SizedBox(width: AppSpace.xs),
                  _buildRegionField(c, t, 'Left', config.inpaintRegion != null && config.inpaintRegion!.length > 1 ? config.inpaintRegion![1] : 0.08, (v) {
                    final cur = List<double>.from(config.inpaintRegion ?? [0.58, 0.08, 0.64, 0.94]);
                    cur[1] = v;
                    configNotifier.setField((s) => s.copyWith(inpaintRegion: cur));
                  }),
                  const SizedBox(width: AppSpace.xs),
                  _buildRegionField(c, t, 'Bottom', config.inpaintRegion != null && config.inpaintRegion!.length > 2 ? config.inpaintRegion![2] : 0.64, (v) {
                    final cur = List<double>.from(config.inpaintRegion ?? [0.58, 0.08, 0.64, 0.94]);
                    cur[2] = v;
                    configNotifier.setField((s) => s.copyWith(inpaintRegion: cur));
                  }),
                  const SizedBox(width: AppSpace.xs),
                  _buildRegionField(c, t, 'Right', config.inpaintRegion != null && config.inpaintRegion!.length > 3 ? config.inpaintRegion![3] : 0.94, (v) {
                    final cur = List<double>.from(config.inpaintRegion ?? [0.58, 0.08, 0.64, 0.94]);
                    cur[3] = v;
                    configNotifier.setField((s) => s.copyWith(inpaintRegion: cur));
                  }),
                ],
              ),
              const SizedBox(height: AppSpace.sm),
              AppButton.secondary(
                width: double.infinity,
                icon: Icons.crop_rounded,
                label: '📐 Căn Chỉnh Vùng Trên Video (Interactive)',
                onPressed: () async {
                  final res = await RegionPickerDialog.show(
                    context,
                    title: 'Căn Chỉnh Vùng Inpaint Xóa Sub',
                    initialRegion: config.inpaintRegion,
                  );
                  if (res != null) {
                    configNotifier.setField((s) => s.copyWith(inpaintRegion: res));
                  }
                },
              ),
              const SizedBox(height: AppSpace.sm),

              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Độ mờ (Blur Radius):', style: t.label.copyWith(color: c.textSecondary)),
                  Text('${config.inpaintBlurRadius} px', style: t.label.copyWith(fontWeight: FontWeight.w600, color: c.accentText)),
                ],
              ),
              Slider(
                value: config.inpaintBlurRadius.toDouble().clamp(5.0, 30.0),
                min: 5.0,
                max: 30.0,
                divisions: 25,
                activeColor: c.accent,
                onChanged: (val) {
                  configNotifier.setField((cur) => cur.copyWith(inpaintBlurRadius: val.round()));
                },
              ),
            ],
          ],
        ),
        const SizedBox(height: AppSpace.sm),

        // 4. BẢO VỆ BẢN QUYỀN (COPYRIGHT SHIELD)
        SettingsSectionCard(
          title: 'Bảo Vệ Bản Quyền (Copyright Shield)',
          icon: Icons.shield_outlined,
          children: [
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text('Lật gương khung hình (Horizontal Flip)', style: t.bodyStrong),
              subtitle: Text('Đảo ngược trục ngang để tránh bot quét khuôn hình bản quyền', style: t.caption.copyWith(color: c.textMuted)),
              value: state.flipHorizontal,
              activeColor: c.accent,
              onChanged: (_) => controller.toggleFlipHorizontal(),
            ),
            const AppDivider(),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text('Thu phóng vi mô 3% (Crop Zoom)', style: t.bodyStrong),
              subtitle: Text('Phóng to nhẹ và cắt viền để thay đổi thông số pixel gốc', style: t.caption.copyWith(color: c.textMuted)),
              value: state.cropZoom,
              activeColor: c.accent,
              onChanged: (_) => controller.toggleCropZoom(),
            ),
            const AppDivider(),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text('Tắt hoàn toàn âm thanh gốc của phim', style: t.bodyStrong),
              subtitle: Text('Chỉ phát giọng đọc lồng tiếng (TTS), triệt tiêu hoàn toàn bản quyền âm thanh', style: t.caption.copyWith(color: c.textMuted)),
              value: state.muteMovieAudio,
              activeColor: c.accent,
              onChanged: (_) => controller.toggleMuteMovieAudio(),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildRegionField(AppThemeColors c, AppText t, String label, double val, ValueChanged<double> onChanged) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: t.caption.copyWith(color: c.textMuted)),
          const SizedBox(height: AppSpace.xxs),
          Container(
            height: AppSize.control,
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
            decoration: BoxDecoration(
              color: c.surfaceRaised,
              borderRadius: BorderRadius.circular(AppRadius.chip),
              border: Border.all(color: c.border, width: 1),
            ),
            child: TextFormField(
              initialValue: val.toStringAsFixed(2),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: t.mono(size: 11, color: c.text),
              decoration: const InputDecoration(
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.symmetric(vertical: 6),
              ),
              onFieldSubmitted: (text) {
                final d = double.tryParse(text);
                if (d != null) onChanged(d);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildColorPresetTile(
    AppThemeColors c,
    AppText t, {
    required String label,
    required String currentColor,
    required List<Map<String, dynamic>> options,
    required ValueChanged<String> onSelect,
  }) {
    return Container(
      padding: const EdgeInsets.all(AppSpace.xs),
      decoration: BoxDecoration(
        color: c.surfaceRaised,
        borderRadius: BorderRadius.circular(AppRadius.control),
        border: Border.all(color: c.border, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: t.caption.copyWith(color: c.textSecondary)),
          const SizedBox(height: AppSpace.xs),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: options.map((opt) {
              final val = opt['val'] as String;
              final color = opt['color'] as Color;
              final isSelected = currentColor.toLowerCase() == val.toLowerCase();
              return InkWell(
                onTap: () => onSelect(val),
                borderRadius: BorderRadius.circular(AppRadius.chip),
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isSelected ? c.accent : c.borderStrong,
                      width: isSelected ? 2 : 1,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}
