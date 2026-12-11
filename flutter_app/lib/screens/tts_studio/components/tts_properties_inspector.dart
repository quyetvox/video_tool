import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import '../../../theme/app_palette.dart';
import '../../../theme/app_typography.dart';
import '../../../theme/tokens.dart';
import '../../../widgets/app_kit.dart';
import '../controllers/tts_studio_controller.dart';
import '../models/tts_models.dart';

class TtsPropertiesInspector extends StatelessWidget {
  final TtsStudioState state;
  final TtsStudioController controller;
  final VoidCallback onRenderFull;
  final VoidCallback onSendToHtmlToMp4;
  final VoidCallback onSendToVideoStudio;
  final VoidCallback onSaveAudioFile;

  const TtsPropertiesInspector({
    super.key,
    required this.state,
    required this.controller,
    required this.onRenderFull,
    required this.onSendToHtmlToMp4,
    required this.onSendToVideoStudio,
    required this.onSaveAudioFile,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final total = state.segments.length;
    final doneCount = state.segments.where((s) => s.audioPath != null).length;
    final totalWords = state.segments.fold<int>(0, (sum, s) => sum + s.wordCount);
    final hasMaster = state.fullAudioPath != null &&
        state.fullAudioPath!.isNotEmpty &&
        File(state.fullAudioPath!).existsSync();
    final activeVoice = state.availableVoices.firstWhere(
      (v) => v.id == state.defaultVoice,
      orElse: () => TtsVoice.defaultVoices.first,
    );

    return Container(
      color: c.surface,
      child: Column(
        children: [
          // ── HEADER ──
          Container(
            height: AppSize.form,
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
            decoration: BoxDecoration(
              color: c.inset,
              border: Border(bottom: BorderSide(color: c.border)),
            ),
            child: Row(
              children: [
                Icon(Icons.analytics_outlined, size: 14, color: c.textSecondary),
                const SizedBox(width: AppSpace.xs),
                Text(
                  'THUỘC TÍNH & XUẤT BẢN',
                  style: t.label.copyWith(
                    fontWeight: FontWeight.w600,
                    color: c.text,
                    letterSpacing: 0.4,
                  ),
                ),
              ],
            ),
          ),

          // ── BODY ──
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(AppSpace.md),
              children: [
                Text(
                  'THỐNG KÊ KỊCH BẢN (SCRIPT STATS)',
                  style: t.caption.copyWith(
                    color: c.textSecondary,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: AppSpace.sm),
                _buildInfoRow(c, t, 'Tổng Số Câu', '$total câu'),
                _buildInfoRow(c, t, 'Tổng Số Từ', '$totalWords từ'),
                _buildInfoRow(c, t, 'Đã Nghe Thử', '$doneCount / $total câu'),
                _buildInfoRow(
                  c,
                  t,
                  'Tổng Thời Lượng',
                  state.totalDuration > 0
                      ? '${state.totalDuration.toStringAsFixed(1)}s'
                      : '~${state.segments.fold<double>(0.0, (s, i) => s + i.duration).toStringAsFixed(1)}s',
                ),
                Divider(color: c.border, height: AppSpace.lg),
                Text(
                  'CẤU HÌNH GIỌNG ĐỌC',
                  style: t.caption.copyWith(
                    color: c.textSecondary,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: AppSpace.sm),
                _buildInfoRow(c, t, 'Giọng Mặc Định', '${activeVoice.flagEmoji} ${activeVoice.name}'),
                _buildInfoRow(c, t, 'Tốc Độ Đọc', '${state.defaultSpeed.toStringAsFixed(2)}x'),
                _buildInfoRow(c, t, 'Cao Độ (Pitch)', '${state.defaultPitch >= 0 ? "+" : ""}${state.defaultPitch} Hz'),
                _buildInfoRow(c, t, 'Khoảng Nghỉ', '${state.pauseSec.toStringAsFixed(2)}s'),
                _buildInfoRow(
                  c,
                  t,
                  'Khóa Timeline',
                  state.isTimelineLocked ? 'Đang bật (Auto-Speed)' : 'Tự do',
                ),
                Divider(color: c.border, height: AppSpace.lg),
                Text(
                  'XUẤT BẢN & CHUYỂN TIẾP',
                  style: t.caption.copyWith(
                    color: c.textSecondary,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: AppSpace.sm),
                _buildInfoRow(
                  c,
                  t,
                  'Master Audio',
                  hasMaster ? p.basename(state.fullAudioPath!) : 'Chưa ghép',
                ),
                const SizedBox(height: AppSpace.md),
                AppButton.primary(
                  icon: Icons.auto_awesome_outlined,
                  label: state.isRenderingFull ? 'Đang Xuất Audio...' : 'Tạo & Ghép Master Audio',
                  isLoading: state.isRenderingFull,
                  height: AppSize.form,
                  onPressed: (total > 0 && !state.isRenderingFull) ? onRenderFull : null,
                ),
                const SizedBox(height: AppSpace.sm),
                AppButton.ai(
                  icon: Icons.html_rounded,
                  label: '🎬 Gửi sang HTML to MP4',
                  height: AppSize.control,
                  onPressed: onSendToHtmlToMp4,
                ),
                const SizedBox(height: AppSpace.sm),
                AppButton.secondary(
                  icon: Icons.video_library_outlined,
                  label: '🎞️ Đưa vào Video Studio',
                  height: AppSize.control,
                  onPressed: total > 0 ? onSendToVideoStudio : null,
                ),
                if (hasMaster) ...[
                  const SizedBox(height: AppSpace.xs),
                  AppButton.secondary(
                    icon: Icons.download_outlined,
                    label: 'Lưu File MP3 & SRT Ra Máy',
                    height: AppSize.control,
                    onPressed: onSaveAudioFile,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(AppThemeColors c, AppText t, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 88,
            child: Text(
              label,
              style: t.label.copyWith(color: c.textSecondary),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: t.label.copyWith(
                color: c.text,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

