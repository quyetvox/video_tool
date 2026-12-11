import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import '../../../../theme/app_palette.dart';
import '../../../../theme/app_typography.dart';
import '../../../../theme/tokens.dart';
import '../../../../widgets/app_kit.dart';
import '../../../../widgets/compact_switch.dart';
import '../../../../widgets/settings_section_card.dart';
import '../controllers/vlog_story_controller.dart';
import '../models/vlog_segment_model.dart';

class VlogPromptConfigCard extends StatelessWidget {
  final VlogStoryState state;
  final VlogStoryController controller;

  const VlogPromptConfigCard({
    super.key,
    required this.state,
    required this.controller,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.all(AppSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── SECTION 1: PHONG CÁCH KỂ CHUYỆN ──
          SettingsSectionCard(
            icon: Icons.psychology_outlined,
            title: '1. Định Hướng & Phong Cách Kể',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Tự động 100%', style: t.label.copyWith(color: c.textMuted)),
                const SizedBox(width: AppSpace.sm),
                CompactSwitch(
                  value: state.isAutoMode,
                  onChanged: (val) => controller.setAutoMode(val),
                ),
              ],
            ),
            children: [
              if (!state.isAutoMode) ...[
                Text(
                  'Chọn tone giọng câu chuyện phù hợp với nhịp hình ảnh:',
                  style: t.label.copyWith(color: c.textSecondary),
                ),
                const SizedBox(height: AppSpace.sm),
                Row(
                  children: [
                    _buildStyleCard(VlogStoryStyle.dailyChill, c, t),
                    const SizedBox(width: AppSpace.sm),
                    _buildStyleCard(VlogStoryStyle.cinematic, c, t),
                    const SizedBox(width: AppSpace.sm),
                    _buildStyleCard(VlogStoryStyle.humorous, c, t),
                  ],
                ),
              ] else ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.sm),
                  decoration: BoxDecoration(
                    color: c.accent.tint(0.08),
                    borderRadius: BorderRadius.circular(AppRadius.control),
                    border: Border.all(color: c.accent.tint(0.24)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.auto_awesome_outlined, size: 14, color: c.accentText),
                      const SizedBox(width: AppSpace.sm),
                      Expanded(
                        child: Text(
                          'Chế độ tự động: AI sẽ tự cảm nhận góc quay, ánh sáng & màu sắc để chọn nhịp kể tối ưu nhất.',
                          style: t.label.copyWith(color: c.textSecondary),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: AppSpace.md),

          // ── SECTION 2: GỢI Ý CỐT TRUYỆN / PROMPT TÙY BIẾN ──
          SettingsSectionCard(
            icon: Icons.edit_note_outlined,
            title: '2. Thông Điệp Kịch Bản (Tùy Chọn)',
            children: [
              // Quick Suggestion Chips
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _buildPromptChip('🏕️ Du lịch dã ngoại chill', c, t),
                    const SizedBox(width: AppSpace.xs),
                    _buildPromptChip('🍳 Nấu ăn gia đình ấm cúng', c, t),
                    const SizedBox(width: AppSpace.xs),
                    _buildPromptChip('☕ Cà phê một mình hoài niệm', c, t),
                    const SizedBox(width: AppSpace.xs),
                    _buildPromptChip('🏙️ Dạo phố hoàng hôn', c, t),
                  ],
                ),
              ),
              const SizedBox(height: AppSpace.sm),
              AppTextField(
                value: state.customPrompt,
                maxLines: 3,
                height: 72,
                hint: 'Nhập gợi ý nội dung (VD: Kể về cảm giác bình yên của một buổi sớm tự pha cà phê, giọng điệu sâu lắng...)',
                onChanged: (val) => controller.setCustomPrompt(val),
                suffixIcon: state.customPrompt.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 16),
                        tooltip: 'Xóa gợi ý',
                        onPressed: () => controller.setCustomPrompt(''),
                      )
                    : null,
              ),
            ],
          ),
          const SizedBox(height: AppSpace.md),

          // ── SECTION 3: LÕI AI THỊ GIÁC (ENGINE) ──
          SettingsSectionCard(
            icon: Icons.memory_outlined,
            title: '3. Lõi AI Thị Giác (Vision Engine)',
            children: [
              Row(
                children: [
                  Expanded(
                    child: _buildEngineOption(
                      engine: VlogStoryEngine.gemini,
                      title: 'Google Gemini Files API',
                      desc: '1-Pass siêu tốc ~20s, nhận diện video toàn cảnh mượt mà.',
                      c: c,
                      t: t,
                    ),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: _buildEngineOption(
                      engine: VlogStoryEngine.ollama,
                      title: 'Ollama Vision Local',
                      desc: 'Chạy offline bảo mật cao qua mô hình cục bộ.',
                      c: c,
                      t: t,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: AppSpace.md),

          // ── SECTION 4: HÒA ÂM NHẠC NỀN BGM & DUCKING ──
          SettingsSectionCard(
            icon: Icons.music_note_outlined,
            title: '4. Nhạc Nền BGM & Smart Ducking',
            children: [
              Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.sm),
                      decoration: BoxDecoration(
                        color: c.surfaceRaised,
                        borderRadius: BorderRadius.circular(AppRadius.control),
                        border: Border.all(color: c.border),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.audio_file_outlined, size: 16, color: state.bgmPath != null ? c.accentText : c.textMuted),
                          const SizedBox(width: AppSpace.sm),
                          Expanded(
                            child: Text(
                              state.bgmPath != null ? p.basename(state.bgmPath!) : 'Chưa chọn nhạc nền (Sử dụng audio gốc)',
                              style: t.label.copyWith(
                                color: state.bgmPath != null ? c.text : c.textMuted,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          if (state.bgmPath != null)
                            InkWell(
                              onTap: () => controller.setBgmPath(null),
                              child: Icon(Icons.close, size: 14, color: c.textMuted),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  AppButton.secondary(
                    icon: Icons.folder_open_outlined,
                    label: 'Chọn BGM',
                    height: AppSize.form,
                    onPressed: () async {
                      final res = await FilePicker.platform.pickFiles(type: FileType.audio);
                      if (res != null && res.files.single.path != null) {
                        controller.setBgmPath(res.files.single.path!);
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.sm),
              Row(
                children: [
                  Text('Âm lượng BGM: ${(state.bgmVolume * 100).round()}%', style: t.label.copyWith(color: c.textSecondary)),
                  Expanded(
                    child: Slider(
                      value: state.bgmVolume,
                      min: 0.05,
                      max: 0.60,
                      divisions: 11,
                      activeColor: c.accent,
                      onChanged: (val) => controller.setBgmVolume(val),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: AppSpace.lg),

          // ── SECTION 5: NÚT HÀNH ĐỘNG CHỦ LỰC ──
          AppButton.primary(
            icon: Icons.auto_awesome_outlined,
            label: state.isGeneratingScript ? 'Đang Phân Tích Video & Tạo Kịch Bản...' : '✨ Tạo Kịch Bản AI Phân Cảnh',
            isLoading: state.isGeneratingScript,
            height: AppSize.form,
            width: double.infinity,
            onPressed: (state.isProcessing || state.videoPath.isEmpty)
                ? null
                : () => controller.generateScript(),
          ),
        ],
      ),
    );
  }


  Widget _buildPromptChip(String text, AppThemeColors c, AppText t) {
    return InkWell(
      onTap: () => controller.setCustomPrompt(text),
      borderRadius: BorderRadius.circular(AppRadius.chip),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
        decoration: BoxDecoration(
          color: c.surfaceRaised,
          borderRadius: BorderRadius.circular(AppRadius.chip),
          border: Border.all(color: c.border),
        ),
        child: Text(
          text,
          style: t.caption.copyWith(color: c.textSecondary),
        ),
      ),
    );
  }

  Widget _buildStyleCard(VlogStoryStyle style, AppThemeColors c, AppText t) {
    final isSelected = state.style == style;
    return Expanded(
      child: InkWell(
        onTap: () => controller.setStyle(style),
        borderRadius: BorderRadius.circular(AppRadius.control),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: AppSpace.sm, horizontal: AppSpace.xs),
          decoration: BoxDecoration(
            color: isSelected ? c.accent.tint() : c.surfaceRaised,
            borderRadius: BorderRadius.circular(AppRadius.control),
            border: Border.all(
              color: isSelected ? c.accent : c.border,
              width: isSelected ? 1.5 : 1.0,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(style.icon, size: 16, color: isSelected ? c.accentText : c.textMuted),
              const SizedBox(height: AppSpace.xs),
              Text(
                style.label.split(' / ').first,
                textAlign: TextAlign.center,
                style: t.label.copyWith(
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                  color: isSelected ? c.accentText : c.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEngineOption({
    required VlogStoryEngine engine,
    required String title,
    required String desc,
    required AppThemeColors c,
    required AppText t,
  }) {
    final isSelected = state.engine == engine;
    return InkWell(
      onTap: () => controller.setEngine(engine),
      borderRadius: BorderRadius.circular(AppRadius.control),
      child: Container(
        padding: const EdgeInsets.all(AppSpace.sm),
        decoration: BoxDecoration(
          color: isSelected ? c.accent.tint(0.1) : c.surfaceRaised,
          borderRadius: BorderRadius.circular(AppRadius.control),
          border: Border.all(
            color: isSelected ? c.accent : c.border,
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  isSelected ? Icons.radio_button_checked : Icons.radio_button_off,
                  size: 14,
                  color: isSelected ? c.accentText : c.textMuted,
                ),
                const SizedBox(width: AppSpace.xs),
                Expanded(
                  child: Text(
                    title,
                    style: t.label.copyWith(
                      fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                      color: isSelected ? c.accentText : c.text,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.xs),
            Text(
              desc,
              style: t.caption.copyWith(color: c.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}
