import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/providers.dart';
import '../../../../theme/app_theme.dart';
import '../../../../widgets/app_kit.dart';
import '../../../../widgets/settings_section_card.dart';
import '../controllers/movie_review_controller.dart';
import '../models/movie_review_model.dart';

class ReviewVoiceAudioTab extends ConsumerWidget {
  final MovieReviewState state;
  final MovieReviewController controller;

  const ReviewVoiceAudioTab({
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
    final budget = WordBudget.calculate(state.targetDurationSec, state.ttsSpeed);

    final isEnglish = config.targetLang.toLowerCase() == 'en';
    final customVoices = ref.watch(enabledCustomVoicesProvider);
    final customVoiceItems = customVoices.map((cv) => DropdownMenuItem<String>(
      value: cv.fullId,
      child: Text('✨ ${cv.name} (VieNeu)', style: t.label.copyWith(color: c.accentText)),
    )).toList();

    final List<DropdownMenuItem<String>> reviewVoiceItems = isEnglish
        ? [
            DropdownMenuItem(value: 'en-US-JennyNeural', child: Text('🇺🇸 Jenny (Nữ Mỹ — Tự nhiên, truyền cảm)', style: t.label.copyWith(color: c.text))),
            DropdownMenuItem(value: 'en-US-GuyNeural', child: Text('🇺🇸 Guy (Nam Mỹ — Trầm ấm, lôi cuốn)', style: t.label.copyWith(color: c.text))),
            DropdownMenuItem(value: 'en-US-AriaNeural', child: Text('🇺🇸 Aria (Nữ Mỹ — Sôi nổi, cuốn hút)', style: t.label.copyWith(color: c.text))),
            DropdownMenuItem(value: 'en-US-ChristopherNeural', child: Text('🇺🇸 Christopher (Nam Mỹ — Phong cách tài liệu)', style: t.label.copyWith(color: c.text))),
            DropdownMenuItem(value: 'en-GB-RyanNeural', child: Text('🇬🇧 Ryan (Nam Anh — Chuẩn học thuật)', style: t.label.copyWith(color: c.text))),
            DropdownMenuItem(value: 'en-GB-SoniaNeural', child: Text('🇬🇧 Sonia (Nữ Anh — Tinh tế, rõ ràng)', style: t.label.copyWith(color: c.text))),
          ]
        : [
            ...customVoiceItems,
            DropdownMenuItem(value: 'hoai_my', child: Text('🌸 Hoài My (Nữ miền Nam — Truyền cảm, hấp dẫn)', style: t.label.copyWith(color: c.text))),
            DropdownMenuItem(value: 'nam_minh', child: Text('🎙️ Nam Minh (Nam miền Bắc — Trầm ấm, hào hùng)', style: t.label.copyWith(color: c.text))),
            DropdownMenuItem(value: 'ban_mai', child: Text('🌸 Ban Mai (Nữ miền Bắc — Rõ ràng, dứt khoát)', style: t.label.copyWith(color: c.text))),
          ];

    final effectiveVoice = reviewVoiceItems.any((i) => i.value == state.ttsVoice)
        ? state.ttsVoice
        : (reviewVoiceItems.isNotEmpty ? reviewVoiceItems.first.value : null);

    final List<DropdownMenuItem<String>> maleVoiceItems = isEnglish
        ? [
            DropdownMenuItem(value: 'en-US-GuyNeural', child: Text('Guy (Nam Mỹ)', style: t.label.copyWith(color: c.text))),
            DropdownMenuItem(value: 'en-US-ChristopherNeural', child: Text('Christopher (Nam Mỹ)', style: t.label.copyWith(color: c.text))),
            DropdownMenuItem(value: 'en-GB-RyanNeural', child: Text('Ryan (Nam Anh)', style: t.label.copyWith(color: c.text))),
          ]
        : [
            ...customVoiceItems,
            DropdownMenuItem(value: 'vi-VN-NamMinhNeural', child: Text('Nam Minh', style: t.label.copyWith(color: c.text))),
            DropdownMenuItem(value: 'vi-VN-BanMai', child: Text('Ban Mai', style: t.label.copyWith(color: c.text))),
            DropdownMenuItem(value: 'vi-VN-HoaiMyNeural', child: Text('Hoài My', style: t.label.copyWith(color: c.text))),
          ];

    final effectiveMale = maleVoiceItems.any((i) => i.value == config.ttsVoiceMale)
        ? config.ttsVoiceMale
        : (maleVoiceItems.isNotEmpty ? maleVoiceItems.first.value : null);

    final List<DropdownMenuItem<String>> femaleVoiceItems = isEnglish
        ? [
            DropdownMenuItem(value: 'en-US-JennyNeural', child: Text('Jenny (Nữ Mỹ)', style: t.label.copyWith(color: c.text))),
            DropdownMenuItem(value: 'en-US-AriaNeural', child: Text('Aria (Nữ Mỹ)', style: t.label.copyWith(color: c.text))),
            DropdownMenuItem(value: 'en-GB-SoniaNeural', child: Text('Sonia (Nữ Anh)', style: t.label.copyWith(color: c.text))),
          ]
        : [
            ...customVoiceItems,
            DropdownMenuItem(value: 'vi-VN-HoaiMyNeural', child: Text('Hoài My', style: t.label.copyWith(color: c.text))),
            DropdownMenuItem(value: 'vi-VN-BanMai', child: Text('Ban Mai', style: t.label.copyWith(color: c.text))),
            DropdownMenuItem(value: 'vi-VN-NamMinhNeural', child: Text('Nam Minh', style: t.label.copyWith(color: c.text))),
          ];

    final effectiveFemale = femaleVoiceItems.any((i) => i.value == config.ttsVoiceFemale)
        ? config.ttsVoiceFemale
        : (femaleVoiceItems.isNotEmpty ? femaleVoiceItems.first.value : null);

    return ListView(
      padding: const EdgeInsets.all(AppSpace.md),
      children: [
        // ── 1. GIỌNG ĐỌC AI LỒNG TIẾNG ──
        SettingsSectionCard(
          title: isEnglish ? '1. Giọng Đọc Lồng Tiếng AI (Tiếng Anh)' : '1. Giọng Đọc Lồng Tiếng AI',
          icon: Icons.record_voice_over_outlined,
          children: [
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: effectiveVoice,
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
                    items: reviewVoiceItems,
                    onChanged: (v) {
                      if (v != null) controller.setTtsVoice(v);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.sm),

            // Nút nghe thử giọng mẫu
            AppButton.secondary(
              width: double.infinity,
              icon: Icons.volume_up_outlined,
              label: 'Nghe thử giọng đọc mẫu (1-2s)',
              onPressed: () {
                controller.previewTts(0, 'Xin chào các bạn, đây là phần review tóm tắt phim hấp dẫn trên Sub-Video.');
              },
            ),
            const SizedBox(height: AppSpace.sm),

            // Phân biệt giọng Nam/Nữ theo giới tính
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(
                'Phân biệt giọng đọc theo giới tính (enable_gender_tts)',
                style: t.bodyStrong,
              ),
              subtitle: Text(
                'Tự động đổi giọng Nam hoặc Nữ dựa trên nhân vật thoại',
                style: t.caption.copyWith(color: c.textMuted),
              ),
              value: config.enableGenderTts,
              activeColor: c.accent,
              onChanged: (val) {
                configNotifier.setField((cur) => cur.copyWith(enableGenderTts: val ?? false));
              },
            ),

            if (config.enableGenderTts) ...[
              const SizedBox(height: AppSpace.xs),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Giọng Nam:', style: t.label.copyWith(color: c.textSecondary)),
                        const SizedBox(height: AppSpace.xs),
                        DropdownButtonFormField<String>(
                          value: effectiveMale,
                          isDense: true,
                          decoration: InputDecoration(
                            isDense: true,
                            filled: true,
                            fillColor: c.surfaceRaised,
                            contentPadding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.control), borderSide: BorderSide(color: c.border)),
                          ),
                          dropdownColor: c.surface,
                          items: maleVoiceItems,
                          onChanged: (v) {
                            if (v != null) configNotifier.setField((cur) => cur.copyWith(ttsVoiceMale: v));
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
                        Text('Giọng Nữ:', style: t.label.copyWith(color: c.textSecondary)),
                        const SizedBox(height: AppSpace.xs),
                        DropdownButtonFormField<String>(
                          value: effectiveFemale,
                          isDense: true,
                          decoration: InputDecoration(
                            isDense: true,
                            filled: true,
                            fillColor: c.surfaceRaised,
                            contentPadding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.control), borderSide: BorderSide(color: c.border)),
                          ),
                          dropdownColor: c.surface,
                          items: femaleVoiceItems,
                          onChanged: (v) {
                            if (v != null) configNotifier.setField((cur) => cur.copyWith(ttsVoiceFemale: v));
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
        const SizedBox(height: AppSpace.sm),

        // ── 2. TỐC ĐỘ ĐỌC & ĐỘ TRỄ ──
        SettingsSectionCard(
          title: '2. Tốc Độ Đọc & Khớp Thoại',
          icon: Icons.speed_outlined,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Tốc độ đọc (TTS Speed):', style: t.label.copyWith(color: c.textSecondary)),
                Text(
                  '${state.ttsSpeed.toStringAsFixed(2)}x (~${(140 * state.ttsSpeed).round()} từ/phút)',
                  style: t.label.copyWith(fontWeight: FontWeight.w600, color: c.accentText),
                ),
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
            Container(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
              decoration: BoxDecoration(
                color: c.surfaceRaised,
                borderRadius: BorderRadius.circular(AppRadius.control),
                border: Border.all(color: c.border, width: 1),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline, size: 14, color: c.accentText),
                  const SizedBox(width: AppSpace.xs),
                  Expanded(
                    child: Text(
                      'Thời lượng ~${(state.targetDurationSec / 60).toStringAsFixed(1)} phút tương ứng ngân sách: ${budget.totalWords} từ.',
                      style: t.label.copyWith(color: c.textSecondary),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpace.sm),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Độ trễ phát âm (delay):', style: t.label.copyWith(color: c.textSecondary)),
                Text('${config.ttsDelay.toStringAsFixed(2)}s', style: t.label.copyWith(fontWeight: FontWeight.w600, color: c.accentText)),
              ],
            ),
            Slider(
              value: config.ttsDelay.clamp(0.0, 1.0),
              min: 0.0,
              max: 1.0,
              divisions: 20,
              activeColor: c.accent,
              onChanged: (val) {
                configNotifier.setField((cur) => cur.copyWith(ttsDelay: double.parse(val.toStringAsFixed(2))));
              },
            ),
          ],
        ),
        const SizedBox(height: AppSpace.sm),

        // ── 3. HÒA ÂM 3 LUỒNG ĐỘC LẬP & COPYRIGHT SHIELD ──
        SettingsSectionCard(
          title: '3. Hòa Âm 3 Luồng & Chống Bản Quyền',
          icon: Icons.graphic_eq_outlined,
          children: [
            // 3.1 TTS Volume
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    AppIconButton(
                      icon: state.ttsVolume == 0.0 ? Icons.volume_off_outlined : Icons.record_voice_over_outlined,
                      size: 16,
                      color: state.ttsVolume == 0.0 ? c.warning : c.accentText,
                      tooltip: state.ttsVolume == 0.0 ? 'Bật giọng đọc' : 'Tắt tiếng giọng đọc',
                      onPressed: () => controller.setTtsVolume(state.ttsVolume == 0.0 ? 1.0 : 0.0),
                    ),
                    const SizedBox(width: AppSpace.xs),
                    Text('Giọng đọc (TTS Voice):', style: t.label.copyWith(color: c.textSecondary)),
                  ],
                ),
                Text(
                  state.ttsVolume == 0.0 ? 'Tắt tiếng (0%)' : '${(state.ttsVolume * 100).round()}%',
                  style: t.label.copyWith(
                    fontWeight: FontWeight.w600,
                    color: state.ttsVolume == 0.0 ? c.warning : c.accentText,
                  ),
                ),
              ],
            ),
            Slider(
              value: state.ttsVolume,
              min: 0.0,
              max: 1.0,
              divisions: 20,
              activeColor: c.accent,
              onChanged: (val) => controller.setTtsVolume(val),
            ),
            const SizedBox(height: AppSpace.xs),

            // 3.2 Movie Audio Volume
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    AppIconButton(
                      icon: state.originalAudioVolume == 0.0 ? Icons.volume_off_outlined : Icons.movie_outlined,
                      size: 16,
                      color: state.originalAudioVolume == 0.0 ? c.warning : c.success,
                      tooltip: state.originalAudioVolume == 0.0 ? 'Bật tiếng phim' : 'Tắt tiếng phim (Shield)',
                      onPressed: () => controller.setOriginalAudioVolume(state.originalAudioVolume == 0.0 ? 0.15 : 0.0),
                    ),
                    const SizedBox(width: AppSpace.xs),
                    Text('Tiếng phim gốc (Movie Audio):', style: t.label.copyWith(color: c.textSecondary)),
                  ],
                ),
                Text(
                  state.originalAudioVolume == 0.0
                      ? 'Tắt tiếng phim (0%) 🛡️'
                      : '${(state.originalAudioVolume * 100).round()}% (Hạ âm khi đọc)',
                  style: t.label.copyWith(
                    fontWeight: FontWeight.w600,
                    color: state.originalAudioVolume == 0.0 ? c.warning : c.success,
                  ),
                ),
              ],
            ),
            Slider(
              value: state.originalAudioVolume,
              min: 0.0,
              max: 1.0,
              divisions: 20,
              activeColor: c.success,
              onChanged: (val) => controller.setOriginalAudioVolume(val),
            ),
            if (state.originalAudioVolume == 0.0)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpace.xs),
                child: Text(
                  '🛡️ Đã tắt âm thanh phim: Triệt tiêu hoàn toàn bản quyền âm nhạc & thoại từ video gốc.',
                  style: t.caption.copyWith(color: c.warning, height: 1.2),
                ),
              ),
            const SizedBox(height: AppSpace.xs),

            // 3.3 BGM Volume
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    AppIconButton(
                      icon: state.bgmVolume == 0.0 ? Icons.volume_off_outlined : Icons.music_note_outlined,
                      size: 16,
                      color: state.bgmVolume == 0.0 ? c.warning : c.ai,
                      tooltip: state.bgmVolume == 0.0 ? 'Bật nhạc nền' : 'Tắt nhạc nền',
                      onPressed: () => controller.setBgmVolume(state.bgmVolume == 0.0 ? 0.20 : 0.0),
                    ),
                    const SizedBox(width: AppSpace.xs),
                    Text('Nhạc nền (BGM Music):', style: t.label.copyWith(color: c.textSecondary)),
                  ],
                ),
                Text(
                  state.bgmVolume == 0.0 ? 'Tắt nhạc nền (0%)' : '${(state.bgmVolume * 100).round()}%',
                  style: t.label.copyWith(
                    fontWeight: FontWeight.w600,
                    color: state.bgmVolume == 0.0 ? c.warning : c.ai,
                  ),
                ),
              ],
            ),
            Slider(
              value: state.bgmVolume,
              min: 0.0,
              max: 1.0,
              divisions: 20,
              activeColor: c.ai,
              onChanged: (val) => controller.setBgmVolume(val),
            ),
            Text(
              '💡 3 luồng âm lượng được hòa âm tự động: Giọng đọc nổi bật ở trung tâm, âm thanh phim gốc làm nền sống động và nhạc nền tạo nhịp điệu cảm xúc.',
              style: t.caption.copyWith(color: c.textMuted, height: 1.3),
            ),
          ],
        ),
      ],
    );
  }
}
