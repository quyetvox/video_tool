import 'package:flutter/material.dart';
import '../../../../models/video_file.dart';
import '../../../../theme/app_theme.dart';
import '../../../../widgets/app_kit.dart';
import '../../../../widgets/settings_section_card.dart';
import '../controllers/movie_review_controller.dart';
import '../models/movie_review_model.dart';
import 'review_source_video_card.dart';

class ReviewScriptAndAiTab extends StatelessWidget {
  final MovieReviewState state;
  final MovieReviewController controller;
  final String? activeProject;
  final List<VideoFile> videoFiles;
  final TextEditingController apiKeyController;

  const ReviewScriptAndAiTab({
    super.key,
    required this.state,
    required this.controller,
    required this.apiKeyController,
    this.activeProject,
    this.videoFiles = const [],
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final projectName = state.projectName ?? activeProject ?? 'default';

    return ListView(
      padding: const EdgeInsets.all(AppSpace.md),
      children: [
        // 1. CHỌN VIDEO NGUỒN (LINK STREAM TRỰC TIẾP HOẶC FILE LOCAL)
        ReviewSourceVideoCard(
          state: state,
          controller: controller,
          projectName: projectName,
          videoFiles: videoFiles,
        ),
        const SizedBox(height: AppSpace.sm),

        // 2. THỂ LOẠI & THỜI LƯỢNG MỤC TIÊU (SOP)
        SettingsSectionCard(
          title: 'Thể Loại & Thời Lượng SOP',
          icon: Icons.movie_outlined,
          children: [
            DropdownButtonFormField<MovieGenre>(
              value: state.genre,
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
              items: MovieGenre.values.map((g) {
                return DropdownMenuItem(
                  value: g,
                  child: Text('${g.label} (${g.recommendedRange})', style: t.body),
                );
              }).toList(),
              onChanged: (g) {
                if (g != null) controller.setGenre(g);
              },
            ),
            const SizedBox(height: AppSpace.xs),
            Text(
              state.genre.description,
              style: t.caption.copyWith(color: c.textMuted, fontStyle: FontStyle.italic),
            ),
            const SizedBox(height: AppSpace.sm),

            Row(
              children: [
                Icon(Icons.style_outlined, size: 14, color: c.textSecondary),
                const SizedBox(width: AppSpace.xs),
                Text('Phong cách kịch bản:', style: t.label.copyWith(color: c.textSecondary, fontWeight: FontWeight.w600)),
              ],
            ),
            const SizedBox(height: AppSpace.xs),
            DropdownButtonFormField<ReviewStyle>(
              value: state.reviewStyle,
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
              items: ReviewStyle.values.map((s) {
                return DropdownMenuItem(
                  value: s,
                  child: Text(s.label, style: t.body),
                );
              }).toList(),
              onChanged: (s) {
                if (s != null) controller.setReviewStyle(s);
              },
            ),
            const SizedBox(height: AppSpace.xs),
            Text(
              state.reviewStyle.description,
              style: t.caption.copyWith(color: c.textMuted, fontStyle: FontStyle.italic),
            ),
            const SizedBox(height: AppSpace.sm),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(Icons.auto_stories_outlined, size: 14, color: c.accentText),
                    const SizedBox(width: AppSpace.xs),
                    Text('Khai thác theo nội dung:', style: t.label.copyWith(color: c.textSecondary, fontWeight: FontWeight.w600)),
                  ],
                ),
                Switch(
                  value: state.isContentDriven,
                  activeColor: c.accent,
                  onChanged: (val) => controller.setContentDriven(val),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.xs),
            if (state.isContentDriven) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.sm),
                decoration: BoxDecoration(
                  color: c.accent.tint(0.08),
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  border: Border.all(color: c.accent.tint(0.28), width: 1),
                ),
                child: Row(
                  children: [
                    Icon(Icons.auto_awesome_outlined, size: 14, color: c.accentText),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: Text(
                        'AI tự động phân tách Tuyến chính (Main Plot) / Tuyến phụ (Subplot), loại bỏ cảnh thừa (Filler) và tự tính toán thời lượng động theo mật độ tình tiết thật của phim.',
                        style: t.label.copyWith(color: c.accentText, height: 1.3),
                      ),
                    ),
                  ],
                ),
              ),
            ] else ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Thời lượng mục tiêu:', style: t.label.copyWith(color: c.textSecondary)),
                  Text(
                    '${(state.targetDurationSec / 60).toStringAsFixed(1)} phút (${state.targetDurationSec}s)',
                    style: t.label.copyWith(fontWeight: FontWeight.w600, color: c.accentText),
                  ),
                ],
              ),
              if (state.videoDuration > 0) ...[
                const SizedBox(height: AppSpace.xs),
                Row(
                  children: [
                    Icon(Icons.auto_awesome_outlined, size: 12, color: c.accentText),
                    const SizedBox(width: AppSpace.xs),
                    Text(
                      'Khuyên dùng cho phim ${(state.videoDuration / 60).round()}p: ${(WordBudget.calculateOptimalDuration(state.videoDuration) / 60).round()} phút (${WordBudget.calculateOptimalDuration(state.videoDuration)}s)',
                      style: t.caption.copyWith(color: c.accentText),
                    ),
                  ],
                ),
              ],
              Slider(
                value: state.targetDurationSec.toDouble().clamp(60.0, 900.0),
                min: 60,
                max: 900,
                divisions: 14,
                activeColor: c.accent,
                onChanged: (val) => controller.setTargetDuration(val.toInt()),
              ),
            ],
          ],
        ),
        const SizedBox(height: AppSpace.sm),

        // ── THÔNG ĐIỆP KỊCH BẢN (TÙY CHỌN) ──
        SettingsSectionCard(
          title: 'Thông Điệp Kịch Bản (Tùy Chọn)',
          icon: Icons.edit_note_rounded,
          subtitle: 'Gợi ý cốt truyện, góc nhìn hoặc plot twist cho AI',
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildPromptChip('🎬 Kịch tính & gay cấn', c, t),
                  const SizedBox(width: AppSpace.xs),
                  _buildPromptChip('🔍 Phân tích plot twist sâu', c, t),
                  const SizedBox(width: AppSpace.xs),
                  _buildPromptChip('😂 Hài hước & châm biếm duyên', c, t),
                  const SizedBox(width: AppSpace.xs),
                  _buildPromptChip('🎭 Đi sâu tâm lý nhân vật', c, t),
                ],
              ),
            ),
            const SizedBox(height: AppSpace.sm),
            TextFormField(
              key: ValueKey(state.customPrompt),
              initialValue: state.customPrompt,
              maxLines: 3,
              style: t.body,
              decoration: InputDecoration(
                hintText: 'Nhập gợi ý nội dung (VD: Nhấn mạnh vào bí mật gia đình của nhân vật chính, giọng điệu sâu lắng và kịch tính...)',
                hintStyle: t.label.copyWith(color: c.textMuted),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.control), borderSide: BorderSide(color: c.border)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.control), borderSide: BorderSide(color: c.border)),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.control), borderSide: BorderSide(color: c.accent, width: 1.5)),
                contentPadding: const EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: AppSpace.sm),
                filled: true,
                fillColor: c.surfaceRaised,
                suffixIcon: state.customPrompt.isNotEmpty
                    ? AppIconButton(
                        icon: Icons.clear_rounded,
                        size: 16,
                        tooltip: 'Xóa gợi ý',
                        onPressed: () => controller.setCustomPrompt(''),
                      )
                    : null,
              ),
              onChanged: (val) => controller.setCustomPrompt(val),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.sm),

        // 3. NGÔN NGỮ REVIEW & TỶ LỆ KHUNG HÌNH
        SettingsSectionCard(
          title: 'Ngôn Ngữ & Định Dạng Khung Hình',
          icon: Icons.aspect_ratio_outlined,
          children: [
            Row(
              children: [
                Text('Ngôn ngữ:', style: t.label.copyWith(color: c.textSecondary)),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: state.targetLang,
                    isDense: true,
                    decoration: InputDecoration(
                      isDense: true,
                      filled: true,
                      fillColor: c.surfaceRaised,
                      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.control), borderSide: BorderSide(color: c.border)),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.control), borderSide: BorderSide(color: c.border)),
                    ),
                    dropdownColor: c.surface,
                    items: [
                      DropdownMenuItem(value: 'vi', child: Text('Tiếng Việt', style: t.label.copyWith(color: c.text))),
                      DropdownMenuItem(value: 'en', child: Text('English', style: t.label.copyWith(color: c.text))),
                      DropdownMenuItem(value: 'zh', child: Text('中文 (Trung)', style: t.label.copyWith(color: c.text))),
                    ],
                    onChanged: (val) {
                      if (val != null) controller.setTargetLang(val);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.sm),
            Row(
              children: [
                Expanded(
                  child: _buildRatioOption(context, '16:9', '16:9 Ngang', Icons.crop_16_9_outlined, state.aspectRatio == '16:9'),
                ),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: _buildRatioOption(context, '9:16', '9:16 Dọc', Icons.crop_portrait_outlined, state.aspectRatio == '9:16'),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: AppSpace.sm),

        // 4. CẤU HÌNH ĐA LUỒNG (NUM_WORKERS) & BỘ DỊCH AI
        SettingsSectionCard(
          title: 'Tăng Tốc Đa Luồng & Bộ Dịch AI',
          icon: Icons.bolt_outlined,
          subtitle: 'Đồng bộ trực tiếp với app.num_workers & translator trong config.yaml',
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(Icons.memory_outlined, size: 14, color: c.accentText),
                    const SizedBox(width: AppSpace.xs),
                    Text(
                      'Số luồng xử lý (num_workers):',
                      style: t.label.copyWith(color: c.textSecondary, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xxs),
                  decoration: BoxDecoration(
                    color: c.accent.tint(),
                    borderRadius: BorderRadius.circular(AppRadius.chip),
                    border: Border.all(color: c.accent.tint(0.28), width: 1),
                  ),
                  child: Text(
                    '${state.numWorkers} luồng',
                    style: t.label.copyWith(fontWeight: FontWeight.w600, color: c.accentText),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.xs),
            Wrap(
              spacing: AppSpace.xs,
              runSpacing: AppSpace.xs,
              children: [2, 4, 6, 8, 12].map((w) {
                final isSelected = state.numWorkers == w;
                return InkWell(
                  onTap: () => controller.setNumWorkers(w),
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
                    decoration: BoxDecoration(
                      color: isSelected ? c.accent.tint() : c.surfaceRaised,
                      borderRadius: BorderRadius.circular(AppRadius.control),
                      border: Border.all(
                        color: isSelected ? c.accent : c.border,
                        width: 1,
                      ),
                    ),
                    child: Text(
                      '${w}x',
                      style: t.label.copyWith(
                        fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                        color: isSelected ? c.accentText : c.textSecondary,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            Slider(
              value: state.numWorkers.toDouble().clamp(1.0, 16.0),
              min: 1,
              max: 16,
              divisions: 15,
              activeColor: c.accent,
              onChanged: (val) => controller.setNumWorkers(val.round()),
            ),
            Text(
              'Tăng tốc song song trích xuất Keyframe, tổng hợp giọng đọc TTS và cắt ghép phân cảnh FFmpeg.',
              style: t.caption.copyWith(color: c.textMuted, fontStyle: FontStyle.italic),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpace.sm),
              child: AppDivider(),
            ),

            // Bộ dịch AI (translator.type)
            Row(
              children: [
                Icon(Icons.hub_outlined, size: 14, color: c.textSecondary),
                const SizedBox(width: AppSpace.xs),
                Text(
                  'Engine AI (translator.type):',
                  style: t.label.copyWith(color: c.textSecondary, fontWeight: FontWeight.w600),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.xs),
            DropdownButtonFormField<String>(
              value: (state.translatorType == 'gemini') ? 'gemini' : 'ollama',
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
                DropdownMenuItem(
                  value: 'ollama',
                  child: Text('Ollama Cloud Free (gemma4:31b-cloud — Tối ưu 0đ chi phí)', style: t.label.copyWith(color: c.text)),
                ),
                DropdownMenuItem(
                  value: 'gemini',
                  child: Text('Google Gemini API (gemini-3.5-flash-lite / 2.5-flash)', style: t.label.copyWith(color: c.text)),
                ),
              ],
              onChanged: (val) {
                if (val != null) controller.setTranslatorType(val);
              },
            ),
            const SizedBox(height: AppSpace.sm),

            // Model AI (translator.model)
            Row(
              children: [
                Icon(Icons.smart_toy_outlined, size: 14, color: c.textSecondary),
                const SizedBox(width: AppSpace.xs),
                Text('Model AI (translator.model):', style: t.label.copyWith(color: c.textSecondary, fontWeight: FontWeight.w600)),
              ],
            ),
            const SizedBox(height: AppSpace.xs),
            Wrap(
              spacing: AppSpace.xs,
              runSpacing: AppSpace.xs,
              children: [
                'gemma4:31b-cloud',
                'gemini-3.5-flash-lite',
                'gemini-2.5-flash',
              ].map((m) {
                final isSelected = state.aiModel == m;
                return InkWell(
                  onTap: () => controller.setAiModel(m),
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
                    decoration: BoxDecoration(
                      color: isSelected ? c.accent.tint() : c.surfaceRaised,
                      borderRadius: BorderRadius.circular(AppRadius.control),
                      border: Border.all(
                        color: isSelected ? c.accent : c.border,
                        width: 1,
                      ),
                    ),
                    child: Text(
                      m,
                      style: t.label.copyWith(
                        fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                        color: isSelected ? c.accentText : c.textSecondary,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: AppSpace.xs),
            TextFormField(
              key: ValueKey('ai_model_${state.aiModel}'),
              initialValue: state.aiModel,
              style: t.body,
              decoration: InputDecoration(
                hintText: 'VD: gemma4:31b-cloud hoặc gemini-3.5-flash-lite',
                hintStyle: t.label.copyWith(color: c.textMuted),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.sm),
                filled: true,
                fillColor: c.surfaceRaised,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.control), borderSide: BorderSide(color: c.border)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.control), borderSide: BorderSide(color: c.border)),
              ),
              onChanged: (val) => controller.setAiModel(val.trim()),
            ),
            const SizedBox(height: AppSpace.sm),

            TextFormField(
              controller: apiKeyController,
              obscureText: true,
              style: t.body,
              decoration: InputDecoration(
                hintText: 'API Key (Tự động đọc từ config.yaml, để trống nếu dùng Ollama Cloud Free)...',
                hintStyle: t.label.copyWith(color: c.textMuted),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.sm),
                filled: true,
                fillColor: c.surfaceRaised,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.control), borderSide: BorderSide(color: c.border)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.control), borderSide: BorderSide(color: c.border)),
              ),
              onChanged: (val) => controller.setApiKey(val),
            ),
            const SizedBox(height: AppSpace.xs),
            Text(
              'Đồng bộ 2 chiều với app.num_workers & translator.* trong config.yaml của dự án.',
              style: t.caption.copyWith(color: c.textMuted),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildRatioOption(BuildContext context, String ratio, String label, IconData icon, bool isSelected) {
    final c = context.colors;
    final t = context.text;

    return InkWell(
      onTap: () => controller.setAspectRatio(ratio),
      borderRadius: BorderRadius.circular(AppRadius.control),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
        decoration: BoxDecoration(
          color: isSelected ? c.accent.tint() : c.surfaceRaised,
          borderRadius: BorderRadius.circular(AppRadius.control),
          border: Border.all(
            color: isSelected ? c.accent : c.border,
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 14, color: isSelected ? c.accentText : c.textSecondary),
            const SizedBox(width: AppSpace.xs),
            Text(
              label,
              style: t.label.copyWith(
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                color: isSelected ? c.accentText : c.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPromptChip(String text, AppThemeColors c, AppText t) {
    final isSelected = state.customPrompt == text;
    return InkWell(
      onTap: () {
        if (isSelected) {
          controller.setCustomPrompt('');
        } else {
          controller.setCustomPrompt(text);
        }
      },
      borderRadius: BorderRadius.circular(AppRadius.control),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
        decoration: BoxDecoration(
          color: isSelected ? c.accent.tint() : c.surfaceRaised,
          borderRadius: BorderRadius.circular(AppRadius.control),
          border: Border.all(
            color: isSelected ? c.accent : c.border,
            width: 1,
          ),
        ),
        child: Text(
          text,
          style: t.label.copyWith(
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
            color: isSelected ? c.accentText : c.textSecondary,
          ),
        ),
      ),
    );
  }
}
