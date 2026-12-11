import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import '../../../theme/app_palette.dart';
import '../../../theme/app_typography.dart';
import '../../../theme/tokens.dart';
import '../../../widgets/app_kit.dart';
import '../controllers/tts_studio_controller.dart';
import '../models/tts_models.dart';

class TtsSegmentWorkspace extends StatelessWidget {
  final TtsStudioState state;
  final TtsStudioController controller;
  final VoidCallback onRenderFull;
  final VoidCallback onSaveAudioFile;
  final VoidCallback onSendToHtmlToMp4;
  final VoidCallback onSendToVideoStudio;

  const TtsSegmentWorkspace({
    super.key,
    required this.state,
    required this.controller,
    required this.onRenderFull,
    required this.onSaveAudioFile,
    required this.onSendToHtmlToMp4,
    required this.onSendToVideoStudio,
  });

  String _formatSec(double sec) {
    final m = (sec ~/ 60).toString().padLeft(2, '0');
    final s = (sec % 60).toStringAsFixed(1).padLeft(4, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final hasMaster = state.fullAudioPath != null &&
        state.fullAudioPath!.isNotEmpty &&
        File(state.fullAudioPath!).existsSync();
    final totalWords = state.segments.fold<int>(0, (sum, item) => sum + item.wordCount);

    return Container(
      decoration: BoxDecoration(
        color: c.inset,
        border: Border(right: BorderSide(color: c.border)),
      ),
      child: Column(
        children: [
          // ── 1. HEADER TOOLBAR ──
          Container(
            height: AppSize.form,
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
            decoration: BoxDecoration(
              color: c.surface,
              border: Border(bottom: BorderSide(color: c.border)),
            ),
            child: Row(
              children: [
                Icon(Icons.format_list_numbered_outlined, size: 16, color: c.textSecondary),
                const SizedBox(width: AppSpace.xs),
                Text(
                  'DANH SÁCH CÂU THOẠI (${state.segments.length} câu • $totalWords từ)',
                  style: t.label.copyWith(
                    fontWeight: FontWeight.w600,
                    color: c.text,
                    letterSpacing: 0.4,
                  ),
                ),
                const Spacer(),
                AppButton.ghost(
                  icon: state.isTimelineLocked ? Icons.lock_outlined : Icons.lock_open_outlined,
                  label: state.isTimelineLocked ? 'Khóa Timeline (Bật)' : 'Khóa Timeline (Tắt)',
                  height: AppSize.compact,
                  onPressed: () => controller.toggleLockTimeline(),
                ),
                const SizedBox(width: AppSpace.xs),
                AppButton.ghost(
                  icon: Icons.add,
                  label: 'Thêm câu',
                  height: AppSize.compact,
                  onPressed: () {
                    if (state.segments.isNotEmpty) {
                      controller.addSegmentBelow(state.segments.last.id);
                    }
                  },
                ),
                const SizedBox(width: AppSpace.xs),
                AppButton.ghost(
                  icon: Icons.delete_sweep_outlined,
                  label: 'Làm mới',
                  height: AppSize.compact,
                  onPressed: state.segments.isNotEmpty ? controller.clearAll : null,
                ),
              ],
            ),
          ),

          // ── 2. MASTER AUDIO PREVIEW BANNER (NẾU ĐÃ GHÉP XONG) ──
          if (hasMaster)
            Container(
              margin: const EdgeInsets.fromLTRB(AppSpace.md, AppSpace.sm, AppSpace.md, AppSpace.xxs),
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: AppSpace.sm),
              decoration: BoxDecoration(
                color: c.success.tint(),
                borderRadius: BorderRadius.circular(AppRadius.card),
                border: Border.all(color: c.success.tint(0.28)),
              ),
              child: Row(
                children: [
                  Icon(Icons.spatial_audio_off_outlined, size: 16, color: c.success),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Master Audio: ${p.basename(state.fullAudioPath!)}',
                          style: t.bodyStrong.copyWith(color: c.text),
                        ),
                        Text(
                          'Tổng thời lượng: ${state.totalDuration.toStringAsFixed(1)}s • Đã tạo kèm phụ đề .SRT/.VTT',
                          style: t.caption.copyWith(color: c.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  AppButton.secondary(
                    icon: state.isPlayingFull ? Icons.stop_outlined : Icons.play_arrow_outlined,
                    label: state.isPlayingFull ? 'Dừng' : 'Nghe Toàn Bài',
                    height: AppSize.compact,
                    onPressed: controller.togglePlayFullAudio,
                  ),
                  const SizedBox(width: AppSpace.xs),
                  AppButton.secondary(
                    icon: Icons.download_outlined,
                    label: 'Lưu File',
                    height: AppSize.compact,
                    onPressed: onSaveAudioFile,
                  ),
                  const SizedBox(width: AppSpace.xs),
                  AppButton.ai(
                    icon: Icons.html_rounded,
                    label: 'Gửi sang HTML to MP4',
                    height: AppSize.compact,
                    onPressed: onSendToHtmlToMp4,
                  ),
                ],
              ),
            ),

          // ── 3. SEGMENT CARDS LIST ──
          Expanded(
            child: state.segments.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.record_voice_over_outlined,
                          size: 20,
                          color: c.textMuted,
                        ),
                        const SizedBox(height: AppSpace.sm),
                        Text(
                          'Chưa có phân đoạn câu thoại nào',
                          style: t.subtitle.copyWith(color: c.textSecondary),
                        ),
                        const SizedBox(height: AppSpace.xs),
                        Text(
                          'Nhập văn bản ở tab "📖 Kịch Bản Nguồn" bên phải rồi bấm "⚡ Phân Tách Kịch Bản Thành Câu".',
                          style: t.label.copyWith(color: c.textMuted),
                        ),
                      ],
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(AppSpace.md),
                    itemCount: state.segments.length,
                    separatorBuilder: (_, __) => const SizedBox(height: AppSpace.sm),
                    itemBuilder: (context, idx) {
                      final seg = state.segments[idx];
                      return _buildSegmentCard(context, c, t, seg, idx);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildSegmentCard(
    BuildContext context,
    AppThemeColors c,
    AppText t,
    TtsSegmentItem seg,
    int index,
  ) {
    final isPlaying = state.currentlyPlayingSegmentId == seg.id;
    final hasAudio = seg.audioPath != null && File(seg.audioPath!).existsSync();
    final hasTiming = seg.startSec > 0 || seg.endSec > 0;
    final effectiveVoiceId = seg.voice ?? state.defaultVoice;
    final effectiveSpd = seg.effectiveSpeed ?? seg.speed ?? state.defaultSpeed;

    return Container(
      key: ValueKey('tts_card_${seg.id}'),
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(
          color: isPlaying
              ? c.accent
              : hasAudio
                  ? c.success.tint(0.28)
                  : c.border,
          width: isPlaying ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
                decoration: BoxDecoration(
                  color: c.accent.tint(),
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                ),
                child: Text(
                  '#${(index + 1).toString().padLeft(2, '0')}',
                  style: t.mono(
                    size: 11,
                    weight: FontWeight.w600,
                    color: c.accentText,
                  ),
                ),
              ),
              if (hasTiming) ...[
                const SizedBox(width: AppSpace.xs),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
                  decoration: BoxDecoration(
                    color: c.inset,
                    borderRadius: BorderRadius.circular(AppRadius.chip),
                    border: Border.all(color: c.border),
                  ),
                  child: Text(
                    '${_formatSec(seg.startSec)} → ${_formatSec(seg.endSec)}',
                    style: t.mono(
                      size: 10,
                      color: c.textSecondary,
                    ),
                  ),
                ),
              ],
              const SizedBox(width: AppSpace.sm),
              // Voice selector per segment
              _buildInlineVoiceDropdown(c, t, seg, effectiveVoiceId),
              const SizedBox(width: AppSpace.sm),
              Text(
                seg.duration > 0
                    ? '⏱ ${seg.duration.toStringAsFixed(1)}s • ${effectiveSpd.toStringAsFixed(2)}x'
                    : '${seg.wordCount} từ • ${effectiveSpd.toStringAsFixed(2)}x',
                style: t.label.copyWith(
                  color: hasAudio ? c.success : c.textMuted,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              AppButton.secondary(
                icon: isPlaying ? Icons.stop_outlined : Icons.play_arrow_outlined,
                label: isPlaying ? 'Dừng' : (hasAudio ? 'Nghe lại' : 'Nghe thử'),
                isLoading: seg.isSynthesizing,
                height: AppSize.compact,
                fontSize: 10,
                onPressed: () => controller.previewSegment(seg.id),
              ),
              const SizedBox(width: AppSpace.xs),
              AppIconButton(
                icon: Icons.add,
                size: 14,
                buttonSize: AppSize.compact,
                tooltip: 'Chèn thêm câu bên dưới',
                onPressed: () => controller.addSegmentBelow(seg.id),
              ),
              if (state.segments.length > 1)
                AppIconButton(
                  icon: Icons.close,
                  size: 14,
                  buttonSize: AppSize.compact,
                  tooltip: 'Xóa câu này',
                  onPressed: () => controller.deleteSegment(seg.id),
                ),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          AppTextField(
            key: ValueKey('tts_seg_${seg.id}'),
            value: seg.text,
            maxLines: 2,
            height: 44,
            hint: 'Nhập nội dung câu thoại...',
            onChanged: (val) => controller.updateSegmentText(seg.id, val),
          ),
        ],
      ),
    );
  }

  Widget _buildInlineVoiceDropdown(
    AppThemeColors c,
    AppText t,
    TtsSegmentItem seg,
    String effectiveVoiceId,
  ) {
    return Container(
      height: AppSize.compact,
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
      decoration: BoxDecoration(
        color: c.inset,
        borderRadius: BorderRadius.circular(AppRadius.chip),
        border: Border.all(
          color: seg.voice != null ? c.accent.tint(0.6) : c.border,
          width: 1,
        ),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String?>(
          value: seg.voice,
          isDense: true,
          dropdownColor: c.surface,
          icon: Icon(Icons.arrow_drop_down, size: 14, color: c.textSecondary),
          style: t.caption.copyWith(color: c.text),
          hint: Text(
            'Giọng mặc định',
            style: t.caption.copyWith(color: c.textSecondary),
          ),
          items: [
            DropdownMenuItem<String?>(
              value: null,
              child: Text(
                'Mặc định (${state.defaultVoice.split("-").last.replaceAll("Neural", "")})',
                style: t.caption.copyWith(color: c.textSecondary),
              ),
            ),
            ...state.availableVoices.map(
              (v) => DropdownMenuItem<String?>(
                value: v.id,
                child: Text(
                  '${v.flagEmoji} ${v.name} (${v.genderLabel})',
                  style: t.caption.copyWith(color: c.text),
                ),
              ),
            ),
          ],
          onChanged: (v) => controller.updateSegmentVoice(seg.id, v),
        ),
      ),
    );
  }
}

