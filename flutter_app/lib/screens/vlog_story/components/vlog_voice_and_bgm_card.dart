import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/providers.dart';
import '../../../../theme/app_palette.dart';
import '../../../../theme/tokens.dart';
import '../../../../widgets/app_kit.dart';
import '../../../../widgets/settings_section_card.dart';
import '../controllers/vlog_story_controller.dart';

class VlogVoiceAndBgmCard extends ConsumerWidget {
  final VlogStoryState state;
  final VlogStoryController controller;

  const VlogVoiceAndBgmCard({
    super.key,
    required this.state,
    required this.controller,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final t = context.text;
    final customVoices = ref.watch(enabledCustomVoicesProvider);

    return SettingsSectionCard(
      icon: Icons.record_voice_over_outlined,
      title: '2. Âm Thanh, Nhạc Nền & Xuất Bản',
      padding: const EdgeInsets.all(AppSpace.lg),
      children: [
        // 1. Chọn Giọng Đọc & Tốc Độ
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              flex: 3,
              child: AppDropdown<String>(
                label: 'Giọng Đọc TTS',
                value: state.voice,
                items: [
                  ...customVoices.map((cv) => DropdownMenuItem(
                    value: cv.fullId,
                    child: Text('✨ ${cv.name} (VieNeu)', style: t.body.copyWith(color: c.accentText)),
                  )),
                  DropdownMenuItem(value: 'hoai_my', child: Text('🌸 Hoài My (Nữ Microsoft)', style: t.body)),
                  DropdownMenuItem(value: 'ban_mai', child: Text('🎙️ Ban Mai (Nữ Google)', style: t.body)),
                  DropdownMenuItem(value: 'nam_minh', child: Text('👔 Nam Minh (Nam Microsoft)', style: t.body)),
                ],
                onChanged: (val) {
                  if (val != null) controller.setVoice(val);
                },
              ),
            ),
            const SizedBox(width: AppSpace.sm),
            Expanded(
              flex: 2,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Tốc độ: ${state.ttsSpeed.toStringAsFixed(2)}x', style: t.label.copyWith(color: c.textSecondary)),
                  Slider(
                    value: state.ttsSpeed,
                    min: 0.9,
                    max: 1.5,
                    divisions: 6,
                    activeColor: c.accent,
                    onChanged: (val) => controller.setTtsSpeed(val),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.sm),

        // 2. Nhạc Nền (BGM) & Smart Ducking
        Row(
          children: [
            Expanded(
              child: AppButton.secondary(
                icon: state.bgmPath != null ? Icons.music_note_outlined : Icons.music_off_outlined,
                label: state.bgmPath != null ? 'BGM: ${_getFileName(state.bgmPath!)}' : 'Dùng âm thanh gốc',
                height: AppSize.form,
                onPressed: () async {
                  if (state.bgmPath != null) {
                    controller.setBgmPath(null);
                  } else {
                    final res = await FilePicker.platform.pickFiles(
                      type: FileType.custom,
                      allowedExtensions: ['mp3', 'wav', 'm4a', 'aac'],
                    );
                    if (res != null && res.files.single.path != null) {
                      controller.setBgmPath(res.files.single.path);
                    }
                  }
                },
              ),
            ),
            const SizedBox(width: AppSpace.sm),
            GestureDetector(
              onTap: () => controller.setEnableInpaint(!state.enableInpaint),
              behavior: HitTestBehavior.opaque,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppCheckbox(
                    value: state.enableInpaint,
                    onChanged: (val) => controller.setEnableInpaint(val ?? false),
                  ),
                  const SizedBox(width: AppSpace.xs),
                  Text('Xóa Sub Cũ', style: t.label.copyWith(color: c.textSecondary)),
                ],
              ),
            ),
            const SizedBox(width: AppSpace.sm),
            GestureDetector(
              onTap: () => controller.setBurnSubtitles(!state.burnSubtitles),
              behavior: HitTestBehavior.opaque,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppCheckbox(
                    value: state.burnSubtitles,
                    onChanged: (val) => controller.setBurnSubtitles(val ?? true),
                  ),
                  const SizedBox(width: AppSpace.xs),
                  Text('In Sub', style: t.label.copyWith(color: c.textSecondary)),
                ],
              ),
            ),
          ],
        ),

        if (state.isProcessing && state.progress > 0 && state.progress < 1.0) ...[
          const SizedBox(height: AppSpace.sm),
          LinearProgressIndicator(
            value: state.progress,
            backgroundColor: c.border,
            color: c.accent,
            minHeight: 2,
          ),
          const SizedBox(height: AppSpace.xs),
          Text(
            state.statusMessage,
            style: t.label.copyWith(color: c.textMuted),
            textAlign: TextAlign.center,
          ),
        ],

        const SizedBox(height: AppSpace.md),

        // 3. Nút Render Xuất Video
        AppButton.primary(
          icon: Icons.movie_creation_outlined,
          label: state.isRenderingVideo ? 'Đang Xuất Bản...' : 'Xuất Video Hoàn Chỉnh (1:1)',
          isLoading: state.isRenderingVideo,
          height: AppSize.form,
          width: double.infinity,
          onPressed: (state.isProcessing || state.segments.isEmpty)
              ? null
              : () => controller.renderFinalVideo(),
        ),
      ],
    );
  }

  String _getFileName(String path) {
    return path.split('/').last.split('\\').last;
  }
}
