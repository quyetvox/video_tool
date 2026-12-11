import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/providers.dart';
import '../../../../theme/app_theme.dart';
import '../../../../utils/color_parser_utils.dart';
import '../../../../widgets/app_kit.dart';
import '../../../../widgets/layer_region_edit_row.dart';
import '../../../../widgets/settings_section_card.dart';
import '../../../../widgets/smart_color_picker_row.dart';
import '../controllers/movie_review_controller.dart';
import '../models/movie_review_model.dart';

class ReviewInpaintAndLogoTab extends ConsumerWidget {
  final MovieReviewState state;
  final MovieReviewController controller;

  const ReviewInpaintAndLogoTab({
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
        // ── 1. XÓA SUB CŨ (INPAINT ENGINE) ──
        SettingsSectionCard(
          title: '1. Xóa Sub Cũ (Inpaint Engine)',
          icon: Icons.brush_outlined,
          subtitle: 'Làm mờ hoặc che sub cứng gốc trên phim',
          children: [
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(
                'Bật Xóa Sub Cũ / Hộp Nền (inpaint.show_box)',
                style: t.bodyStrong,
              ),
              subtitle: Text(
                'Tự động áp dụng bộ lọc xóa sub khi xuất video',
                style: t.label.copyWith(color: c.textMuted),
              ),
              value: state.enableInpaint,
              activeColor: c.accent,
              onChanged: (val) {
                final enabled = val ?? true;
                controller.setEnableInpaint(enabled);
                configNotifier.setField((cur) => cur.copyWith(inpaintShowBox: enabled));
              },
            ),
            const SizedBox(height: AppSpace.sm),

            // Dropdown Inpaint Engine
            Row(
              children: [
                Text('Công cụ xóa:', style: t.label.copyWith(color: c.textSecondary)),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: config.inpaintEngine,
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
                      DropdownMenuItem(value: 'ffmpeg_blur', child: Text('ffmpeg_blur (Mờ Kính — An Toàn)', style: t.label.copyWith(color: c.text))),
                      DropdownMenuItem(value: 'box_color', child: Text('box_color (Hộp Màu Tối)', style: t.label.copyWith(color: c.text))),
                      if (!Platform.isWindows)
                        DropdownMenuItem(value: 'apple_vision_inpaint', child: Text('apple_vision_inpaint (AI Inpaint)', style: t.label.copyWith(color: c.text))),
                      DropdownMenuItem(value: 'opencv', child: Text('opencv (CV2 Inpaint)', style: t.label.copyWith(color: c.text))),
                    ],
                    onChanged: (v) {
                      if (v != null) configNotifier.setField((cur) => cur.copyWith(inpaintEngine: v));
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.sm),

            // Blur Radius (khi chọn ffmpeg_blur)
            if (config.inpaintEngine == 'ffmpeg_blur') ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Độ mờ kính (blur_radius):', style: t.label.copyWith(color: c.textSecondary)),
                  Text('${config.inpaintBlurRadius} px', style: t.label.copyWith(fontWeight: FontWeight.w600, color: c.accentText)),
                ],
              ),
              Slider(
                value: config.inpaintBlurRadius.toDouble().clamp(5.0, 50.0),
                min: 5.0,
                max: 50.0,
                divisions: 9,
                activeColor: c.accent,
                onChanged: (val) {
                  configNotifier.setField((cur) => cur.copyWith(inpaintBlurRadius: val.round()));
                },
              ),
            ],

            // Method (khi chọn apple_vision_inpaint hoặc opencv)
            if (config.inpaintEngine == 'apple_vision_inpaint' || config.inpaintEngine == 'opencv') ...[
              Row(
                children: [
                  Text('Thuật toán xóa:', style: t.label.copyWith(color: c.textSecondary)),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: config.inpaintMethod,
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
                        DropdownMenuItem(value: 'vertical_gradient', child: Text('vertical_gradient (Khử vệt sọc)', style: t.label.copyWith(color: c.text))),
                        DropdownMenuItem(value: 'navier_stokes', child: Text('navier_stokes (Dòng chảy Fluid)', style: t.label.copyWith(color: c.text))),
                        DropdownMenuItem(value: 'telea', child: Text('telea (Fast Marching)', style: t.label.copyWith(color: c.text))),
                      ],
                      onChanged: (v) {
                        if (v != null) configNotifier.setField((cur) => cur.copyWith(inpaintMethod: v));
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.sm),
            ],

            // Vùng Inpaint Đồng Bộ 2 Chiều
            LayerRegionEditRow(
              label: 'Vùng Xóa Sub Cũ (inpaint.region):',
              region: config.inpaintRegion ?? const [0.58, 0.08, 0.64, 0.94],
              layerType: FrameLayerType.inpaint,
              onReset: () {
                configNotifier.setField(
                  (s) => s.copyWith(inpaintRegion: const [0.58, 0.08, 0.64, 0.94]),
                );
              },
              onRegionChanged: (newRegion) {
                configNotifier.setField(
                  (s) => s.copyWith(inpaintRegion: newRegion),
                );
              },
            ),
          ],
        ),
        const SizedBox(height: AppSpace.sm),

        // ── 2. CẤU HÌNH HỘP NỀN BOX COLOR (Khi chọn box_color) ──
        if (config.inpaintEngine == 'box_color') ...[
          SettingsSectionCard(
            title: '2. Cấu Hình Hộp Nền Box Color',
            icon: Icons.rectangle_outlined,
            subtitle: 'Màu sắc và độ mờ hộp che sub',
            children: [
              SmartColorPickerRow(
                label: 'Màu nền hộp che (bg_color):',
                currentColor: config.boxBgColor.isNotEmpty ? config.boxBgColor : 'black',
                presets: const [
                  ColorPreset(label: '⚫ Đen (#000000)', code: '#000000', previewColor: Colors.black), // ui-exempt: color picker preset
                  ColorPreset(label: '🌑 Đen Slate (#0f172a)', code: '#0f172a', previewColor: Color(0xFF0F172A)), // ui-exempt: color picker preset
                  ColorPreset(label: '🔘 Xám Đậm (#1e1e1e)', code: '#1e1e1e', previewColor: Color(0xFF1E1E1E)), // ui-exempt: color picker preset
                  ColorPreset(label: '⚪ Trắng (#ffffff)', code: '#ffffff', previewColor: Colors.white), // ui-exempt: color picker preset
                ],
                onChanged: (val) => configNotifier.setField((c) => c.copyWith(boxBgColor: val)),
              ),
              const SizedBox(height: AppSpace.sm),

              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Độ đậm nền (bg_opacity):', style: t.label.copyWith(color: c.textSecondary)),
                  Text('${(config.boxBgOpacity * 100).round()}%', style: t.label.copyWith(fontWeight: FontWeight.w600, color: c.accentText)),
                ],
              ),
              Slider(
                value: config.boxBgOpacity.clamp(0.1, 1.0),
                min: 0.1,
                max: 1.0,
                divisions: 18,
                activeColor: c.accent,
                onChanged: (val) {
                  configNotifier.setField((cur) => cur.copyWith(boxBgOpacity: double.parse(val.toStringAsFixed(2))));
                },
              ),
              const SizedBox(height: AppSpace.sm),

              SmartColorPickerRow(
                label: 'Màu viền hộp (border_color):',
                currentColor: config.boxBorderColor.isNotEmpty ? config.boxBorderColor : '#40FFFFFF',
                presets: const [
                  ColorPreset(label: '⚪ Trắng Mờ (#40FFFFFF)', code: '#40FFFFFF', previewColor: Color(0x66FFFFFF)), // ui-exempt: color picker preset
                  ColorPreset(label: '🟡 Vàng (#FACC15)', code: '#FACC15', previewColor: Color(0xFFFACC15)), // ui-exempt: color picker preset
                  ColorPreset(label: '🔵 Cyan (#00FFFF)', code: '#00FFFF', previewColor: Color(0xFF00FFFF)), // ui-exempt: color picker preset
                  ColorPreset(label: '🚫 Không Viền (none)', code: '#00000000', previewColor: Colors.transparent),
                ],
                onChanged: (val) => configNotifier.setField((c) => c.copyWith(boxBorderColor: val)),
              ),
              const SizedBox(height: AppSpace.sm),

              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Độ dày viền:', style: t.label.copyWith(color: c.textSecondary)),
                        const SizedBox(height: AppSpace.xs),
                        DropdownButtonFormField<int>(
                          value: config.boxBorderWidth,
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
                            DropdownMenuItem(value: 0, child: Text('0 px (Không viền)', style: t.label.copyWith(color: c.text))),
                            DropdownMenuItem(value: 1, child: Text('1 px (Mảnh)', style: t.label.copyWith(color: c.text))),
                            DropdownMenuItem(value: 2, child: Text('2 px (Vừa)', style: t.label.copyWith(color: c.text))),
                            DropdownMenuItem(value: 3, child: Text('3 px (Đậm)', style: t.label.copyWith(color: c.text))),
                          ],
                          onChanged: (v) {
                            if (v != null) configNotifier.setField((cur) => cur.copyWith(boxBorderWidth: v));
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Bo góc viền:', style: t.label.copyWith(color: c.textSecondary)),
                        const SizedBox(height: AppSpace.xs),
                        DropdownButtonFormField<int>(
                          value: config.boxBorderRadius,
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
                            DropdownMenuItem(value: 0, child: Text('0 px (Vuông)', style: t.label.copyWith(color: c.text))),
                            DropdownMenuItem(value: 4, child: Text('4 px', style: t.label.copyWith(color: c.text))),
                            DropdownMenuItem(value: 8, child: Text('8 px (Mặc định)', style: t.label.copyWith(color: c.text))),
                            DropdownMenuItem(value: 12, child: Text('12 px (Tròn)', style: t.label.copyWith(color: c.text))),
                          ],
                          onChanged: (v) {
                            if (v != null) configNotifier.setField((cur) => cur.copyWith(boxBorderRadius: v));
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
        ],

        // ── 3. WATERMARK & THƯƠNG HIỆU (LOGO BRANDING) ──
        SettingsSectionCard(
          title: '3. Watermark & Logo Bản Quyền',
          icon: Icons.branding_watermark_outlined,
          subtitle: 'Đóng dấu logo PNG hoặc chữ bản quyền',
          children: [
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(
                'Bật Watermark trên video',
                style: t.bodyStrong,
              ),
              subtitle: Text(
                'Hiển thị logo hoặc chữ thương hiệu ở góc video',
                style: t.label.copyWith(color: c.textMuted),
              ),
              value: config.watermarkEnabled,
              activeColor: c.accent,
              onChanged: (val) {
                configNotifier.setField((cur) => cur.copyWith(watermarkEnabled: val ?? false));
              },
            ),

            if (config.watermarkEnabled) ...[
              const SizedBox(height: AppSpace.sm),

              // File ảnh Logo PNG
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Đường dẫn ảnh Logo PNG:', style: t.label.copyWith(color: c.textSecondary)),
                        const SizedBox(height: AppSpace.xs),
                        TextFormField(
                          initialValue: config.watermarkImage,
                          style: t.label.copyWith(color: c.text),
                          decoration: InputDecoration(
                            isDense: true,
                            hintText: 'assets/.../logo.png',
                            hintStyle: t.label.copyWith(color: c.textMuted),
                            filled: true,
                            fillColor: c.surfaceRaised,
                            contentPadding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.sm),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.control), borderSide: BorderSide(color: c.border)),
                          ),
                          onChanged: (val) => configNotifier.setField((cur) => cur.copyWith(watermarkImage: val)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  AppButton.secondary(
                    icon: Icons.folder_open_outlined,
                    label: 'Chọn Ảnh...',
                    onPressed: () async {
                      final result = await FilePicker.platform.pickFiles(type: FileType.image);
                      if (result != null && result.files.single.path != null) {
                        configNotifier.setField((cur) => cur.copyWith(watermarkImage: result.files.single.path!));
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.sm),

              // Chữ Watermark fallback
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Hoặc chữ Watermark nếu không có ảnh:', style: t.label.copyWith(color: c.textSecondary)),
                  const SizedBox(height: AppSpace.xs),
                  TextFormField(
                    initialValue: config.watermarkText,
                    style: t.label.copyWith(color: c.text),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: 'Ví dụ: @SubVideoAI',
                      hintStyle: t.label.copyWith(color: c.textMuted),
                      filled: true,
                      fillColor: c.surfaceRaised,
                      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.sm),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.control), borderSide: BorderSide(color: c.border)),
                    ),
                    onChanged: (val) => configNotifier.setField((cur) => cur.copyWith(watermarkText: val)),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.sm),

              // Độ mờ Watermark Opacity
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Độ mờ logo (opacity):', style: t.label.copyWith(color: c.textSecondary)),
                  Text('${(config.watermarkOpacity * 100).round()}%', style: t.label.copyWith(fontWeight: FontWeight.w600, color: c.accentText)),
                ],
              ),
              Slider(
                value: config.watermarkOpacity.clamp(0.1, 1.0),
                min: 0.1,
                max: 1.0,
                divisions: 18,
                activeColor: c.accent,
                onChanged: (val) {
                  configNotifier.setField((cur) => cur.copyWith(watermarkOpacity: double.parse(val.toStringAsFixed(2))));
                },
              ),
              const SizedBox(height: AppSpace.sm),

              // Vùng Watermark Đồng Bộ 2 Chiều
              LayerRegionEditRow(
                label: 'Vùng Đặt Watermark (watermark.region):',
                region: config.watermarkRegion,
                layerType: FrameLayerType.watermark,
                onReset: () {
                  configNotifier.setField(
                    (s) => s.copyWith(watermarkRegion: const [0.02, 0.85, 0.05, 0.95]),
                  );
                },
                onRegionChanged: (newRegion) {
                  configNotifier.setField(
                    (s) => s.copyWith(watermarkRegion: newRegion),
                  );
                },
              ),
            ],
          ],
        ),
      ],
    );
  }
}
