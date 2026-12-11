import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/providers.dart';
import '../../../../theme/app_theme.dart';
import '../../../../utils/color_parser_utils.dart';
import '../../../../widgets/layer_region_edit_row.dart';
import '../../../../widgets/settings_section_card.dart';
import '../../../../widgets/smart_color_picker_row.dart';
import '../controllers/movie_review_controller.dart';
import '../models/movie_review_model.dart';

class ReviewSubtitleStyleTab extends ConsumerWidget {
  final MovieReviewState state;
  final MovieReviewController controller;

  const ReviewSubtitleStyleTab({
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
    final availableFonts = ref.watch(availableFontsProvider);

    final currentFontSize = double.tryParse(config.fontSize) ?? 34.0;

    return ListView(
      padding: const EdgeInsets.all(AppSpace.md),
      children: [
        // ── 🅰️ PHỤ ĐỀ CHÍNH (PRIMARY SUBTITLE) ──
        SettingsSectionCard(
          title: '🅰️ Phụ Đề Chính (Primary Subtitle)',
          icon: Icons.subtitles_outlined,
          subtitle: 'Kiểu dáng, cỡ chữ và màu sắc phụ đề dòng 1',
          children: [
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(
                'Bật Hiển Thị Sub Chính (show_primary)',
                style: t.bodyStrong,
              ),
              subtitle: Text(
                'Tự động ghép phụ đề ASS theo nhịp đọc TTS',
                style: t.label.copyWith(color: c.textMuted),
              ),
              value: config.subtitleShowPrimary,
              activeColor: c.accent,
              onChanged: (val) {
                final enabled = val ?? true;
                final shouldBurn = enabled || config.subtitleSecondaryShow;
                controller.setBurnSubtitles(shouldBurn);
                configNotifier.setField((cur) => cur.copyWith(
                  subtitleShowPrimary: enabled,
                  showSubtitle: shouldBurn,
                ));
              },
            ),

            if (config.subtitleShowPrimary) ...[
              const SizedBox(height: AppSpace.sm),

              // Dropdown Font Chữ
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
                      items: availableFonts.isNotEmpty
                          ? availableFonts.map((f) {
                              return DropdownMenuItem(
                                value: f.name,
                                child: Text(f.name, style: t.label.copyWith(color: c.text), overflow: TextOverflow.ellipsis),
                              );
                            }).toList()
                          : [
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

              // Cỡ chữ Sub Chính Slider
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Cỡ chữ Sub Chính (px):', style: t.label.copyWith(color: c.textSecondary)),
                  Text(
                    '${currentFontSize.round()} px',
                    style: t.label.copyWith(fontWeight: FontWeight.w600, color: c.accentText),
                  ),
                ],
              ),
              Slider(
                value: currentFontSize.clamp(12.0, 56.0),
                min: 12.0,
                max: 56.0,
                divisions: 22,
                activeColor: c.accent,
                onChanged: (val) {
                  configNotifier.setField((cur) => cur.copyWith(fontSize: val.round().toString()));
                },
              ),
              const SizedBox(height: AppSpace.xs),

              // Màu chữ chính
              SmartColorPickerRow(
                label: 'Màu chữ chính (font_color):',
                currentColor: config.fontColor.isNotEmpty ? config.fontColor : 'white',
                presets: const [
                  ColorPreset(label: '⚪ Trắng (#FFFFFF)', code: '#FFFFFF', previewColor: Colors.white), // ui-exempt: color picker preset
                  ColorPreset(label: '🟡 Vàng (#FACC15)', code: '#FACC15', previewColor: Color(0xFFFACC15)), // ui-exempt: color picker preset
                  ColorPreset(label: '🔵 Cyan (#00FFFF)', code: '#00FFFF', previewColor: Color(0xFF00FFFF)), // ui-exempt: color picker preset
                  ColorPreset(label: '🔴 Đỏ (#EF4444)', code: '#EF4444', previewColor: Color(0xFFEF4444)), // ui-exempt: color picker preset
                  ColorPreset(label: '⚫ Đen (#000000)', code: '#000000', previewColor: Colors.black), // ui-exempt: color picker preset
                ],
                onChanged: (val) => configNotifier.setField((c) => c.copyWith(fontColor: val)),
              ),
              const SizedBox(height: AppSpace.sm),

              // Màu viền chữ
              SmartColorPickerRow(
                label: 'Màu viền chữ (outline_color):',
                currentColor: config.outlineColor.isNotEmpty ? config.outlineColor : 'black',
                presets: const [
                  ColorPreset(label: '⚫ Đen (black)', code: 'black', previewColor: Colors.black), // ui-exempt: color picker preset
                  ColorPreset(label: '⚪ Trắng (white)', code: 'white', previewColor: Colors.white), // ui-exempt: color picker preset
                  ColorPreset(label: '🔴 Đỏ Đậm (#991b1b)', code: '#991b1b', previewColor: Color(0xFF991B1B)), // ui-exempt: color picker preset
                ],
                onChanged: (val) => configNotifier.setField((c) => c.copyWith(outlineColor: val)),
              ),
              const SizedBox(height: AppSpace.sm),

              // Vị Trí Sub Chính Đồng Bộ 2 Chiều
              LayerRegionEditRow(
                label: 'Vị Trí Sub Chính (subtitle.region):',
                region: config.subtitleRegion ?? const [0.76, 0.05, 0.86, 0.95],
                layerType: FrameLayerType.primarySub,
                onReset: () {
                  configNotifier.setField((s) => s.copyWith(setSubtitleRegionNull: true));
                },
                onRegionChanged: (newRegion) {
                  configNotifier.setField((s) => s.copyWith(subtitleRegion: newRegion));
                },
                nullLabel: 'Tự động (Auto)',
              ),
            ],
          ],
        ),
        const SizedBox(height: AppSpace.sm),

        // ── 🅱️ PHỤ ĐỀ PHỤ SONG NGỮ (SECONDARY SUBTITLE) ──
        SettingsSectionCard(
          title: '🅱️ Phụ Đề Phụ Song Ngữ (Secondary Subtitle)',
          icon: Icons.translate_outlined,
          subtitle: 'Dòng phụ đề thứ 2 cho video song ngữ',
          children: [
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(
                'Bật Hiển Thị Sub Phụ (subtitle_secondary.show)',
                style: t.bodyStrong,
              ),
              subtitle: Text(
                'Hiển thị dòng phụ đề dịch / song ngữ thứ hai',
                style: t.label.copyWith(color: c.textMuted),
              ),
              value: config.subtitleSecondaryShow,
              activeColor: c.accent,
              onChanged: (val) {
                final enabled = val ?? false;
                final shouldBurn = enabled || config.subtitleShowPrimary;
                controller.setBurnSubtitles(shouldBurn);
                configNotifier.setField((cur) => cur.copyWith(
                  subtitleSecondaryShow: enabled,
                  showSubtitle: shouldBurn,
                ));
              },
            ),

            if (config.subtitleSecondaryShow) ...[
              const SizedBox(height: AppSpace.sm),

              // Ngôn ngữ phụ (secondary_lang)
              Row(
                children: [
                  Text('Ngôn ngữ phụ:', style: t.label.copyWith(color: c.textSecondary)),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: const ['', 'vi', 'en', 'zh', 'ja', 'ko', 'fr', 'es'].contains(config.secondaryLang) ? config.secondaryLang : '',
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
                        DropdownMenuItem(value: '', child: Text('(Không - Chỉ Đơn Ngữ)', style: t.label.copyWith(color: c.text))),
                        DropdownMenuItem(value: 'vi', child: Text('🇻🇳 vi (Tiếng Việt)', style: t.label.copyWith(color: c.text))),
                        DropdownMenuItem(value: 'en', child: Text('🇬🇧 en (Tiếng Anh)', style: t.label.copyWith(color: c.text))),
                        DropdownMenuItem(value: 'zh', child: Text('🇨🇳 zh (Tiếng Trung)', style: t.label.copyWith(color: c.text))),
                        DropdownMenuItem(value: 'ja', child: Text('🇯🇵 ja (Tiếng Nhật)', style: t.label.copyWith(color: c.text))),
                        DropdownMenuItem(value: 'ko', child: Text('🇰🇷 ko (Tiếng Hàn)', style: t.label.copyWith(color: c.text))),
                        DropdownMenuItem(value: 'fr', child: Text('🇫🇷 fr (Tiếng Pháp)', style: t.label.copyWith(color: c.text))),
                        DropdownMenuItem(value: 'es', child: Text('🇪🇸 es (Tiếng Tây Ban Nha)', style: t.label.copyWith(color: c.text))),
                      ],
                      onChanged: (v) {
                        if (v != null) configNotifier.setField((cur) => cur.copyWith(secondaryLang: v));
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.sm),

              // Thứ tự hiển thị Sub
              Row(
                children: [
                  Text('Thứ tự dòng sub:', style: t.label.copyWith(color: c.textSecondary)),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: config.subtitleOrder,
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
                        DropdownMenuItem(value: 'primary_top', child: Text('Sub Chính ở Trên (Primary Top)', style: t.label.copyWith(color: c.text))),
                        DropdownMenuItem(value: 'secondary_top', child: Text('Sub Phụ ở Trên (Secondary Top)', style: t.label.copyWith(color: c.text))),
                      ],
                      onChanged: (v) {
                        if (v != null) configNotifier.setField((cur) => cur.copyWith(subtitleOrder: v));
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.sm),

              // Font Chữ Sub Phụ
              Row(
                children: [
                  Text('Phông chữ phụ:', style: t.label.copyWith(color: c.textSecondary)),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: config.subtitleSecondaryFontName.isNotEmpty ? config.subtitleSecondaryFontName : 'Arial',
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
                        DropdownMenuItem(value: 'Arial', child: Text('Arial', style: t.label.copyWith(color: c.text))),
                        DropdownMenuItem(value: 'Be Vietnam Pro', child: Text('Be Vietnam Pro', style: t.label.copyWith(color: c.text))),
                        DropdownMenuItem(value: 'Montserrat', child: Text('Montserrat', style: t.label.copyWith(color: c.text))),
                        DropdownMenuItem(value: 'Roboto', child: Text('Roboto', style: t.label.copyWith(color: c.text))),
                        DropdownMenuItem(value: 'Times New Roman', child: Text('Times New Roman', style: t.label.copyWith(color: c.text))),
                      ],
                      onChanged: (f) {
                        if (f != null) configNotifier.setField((cur) => cur.copyWith(subtitleSecondaryFontName: f));
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.sm),

              // Tỷ lệ cỡ chữ Sub Phụ
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Tỷ lệ cỡ chữ phụ (% so với chính):', style: t.label.copyWith(color: c.textSecondary)),
                  Text('${(config.subtitleSecondaryFontScale * 100).round()}%', style: t.label.copyWith(fontWeight: FontWeight.w600, color: c.accentText)),
                ],
              ),
              Slider(
                value: config.subtitleSecondaryFontScale.clamp(0.5, 1.2),
                min: 0.5,
                max: 1.2,
                divisions: 14,
                activeColor: c.accent,
                onChanged: (val) {
                  configNotifier.setField((cur) => cur.copyWith(subtitleSecondaryFontScale: double.parse(val.toStringAsFixed(2))));
                },
              ),
              const SizedBox(height: AppSpace.xs),

              // Màu chữ phụ
              SmartColorPickerRow(
                label: 'Màu chữ phụ (secondary.color):',
                currentColor: config.subtitleSecondaryFontColor.isNotEmpty ? config.subtitleSecondaryFontColor : '#D0D0D0',
                presets: const [
                  ColorPreset(label: '⚪ Trắng Xám (#D0D0D0)', code: '#D0D0D0', previewColor: Color(0xFFD0D0D0)), // ui-exempt: color picker preset
                  ColorPreset(label: '⚪ Trắng (#FFFFFF)', code: '#FFFFFF', previewColor: Colors.white), // ui-exempt: color picker preset
                  ColorPreset(label: '🟡 Vàng (#FACC15)', code: '#FACC15', previewColor: Color(0xFFFACC15)), // ui-exempt: color picker preset
                  ColorPreset(label: '🔵 Cyan (#00FFFF)', code: '#00FFFF', previewColor: Color(0xFF00FFFF)), // ui-exempt: color picker preset
                ],
                onChanged: (val) => configNotifier.setField((c) => c.copyWith(subtitleSecondaryFontColor: val)),
              ),
              const SizedBox(height: AppSpace.sm),

              // Vị Trí Sub Phụ Đồng Bộ 2 Chiều
              LayerRegionEditRow(
                label: 'Vị Trí Sub Phụ (subtitle_secondary.region):',
                region: config.subtitleSecondaryRegion ?? const [0.87, 0.05, 0.95, 0.95],
                layerType: FrameLayerType.secondarySub,
                onReset: () {
                  configNotifier.setField((s) => s.copyWith(setSubtitleSecondaryRegionNull: true));
                },
                onRegionChanged: (newRegion) {
                  configNotifier.setField((s) => s.copyWith(subtitleSecondaryRegion: newRegion));
                },
                nullLabel: 'Tự động (Auto)',
              ),
            ],
          ],
        ),
        const SizedBox(height: AppSpace.sm),

        // ── 🔀 BỐ CỤC SONG NGỮ & KÍCH THƯỚC (SUBBOX) ──
        SettingsSectionCard(
          title: '🔀 Bố Cục Song Ngữ & SubBox',
          icon: Icons.view_agenda_outlined,
          subtitle: 'Khoảng cách và cơ chế tách hộp nền 2 dòng sub',
          children: [
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(
                'Tách 2 hộp nền riêng biệt (box_split)',
                style: t.bodyStrong,
              ),
              subtitle: Text(
                'Mỗi dòng sub nằm trong một hộp riêng thay vì gộp chung',
                style: t.caption.copyWith(color: c.textMuted),
              ),
              value: config.boxSplit,
              activeColor: c.accent,
              onChanged: (val) => configNotifier.setField((c) => c.copyWith(boxSplit: val ?? false)),
            ),
            const SizedBox(height: AppSpace.sm),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Khoảng cách 2 hộp (box_gap):', style: t.label.copyWith(color: c.textSecondary)),
                Text('${config.boxGap} px', style: t.label.copyWith(fontWeight: FontWeight.w600, color: c.accentText)),
              ],
            ),
            Slider(
              value: config.boxGap.toDouble().clamp(0.0, 40.0),
              min: 0.0,
              max: 40.0,
              divisions: 20,
              activeColor: c.accent,
              onChanged: (val) {
                configNotifier.setField((cur) => cur.copyWith(boxGap: val.round()));
              },
            ),
          ],
        ),
      ],
    );
  }
}
