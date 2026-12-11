import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import '../../../../theme/app_theme.dart';
import '../../../../models/video_file.dart';
import '../../../../utils/app_path_utils.dart';
import '../../../../utils/time_format_utils.dart';
import '../../../../widgets/app_kit.dart';
import '../controllers/movie_review_controller.dart';
import '../models/movie_review_model.dart';
import 'review_step_progress_widget.dart';

/// Bảng Inspector 2 Tab Hiện Đại Dành Cho Movie Review (Tương tự Vlog Story)
class ReviewPropertiesInspector extends StatefulWidget {
  final MovieReviewState state;
  final MovieReviewController controller;
  final VideoFile? videoFile;
  final VoidCallback? onGenerateScript;
  final VoidCallback? onStartRender;

  const ReviewPropertiesInspector({
    super.key,
    required this.state,
    required this.controller,
    this.videoFile,
    this.onGenerateScript,
    this.onStartRender,
  });

  @override
  State<ReviewPropertiesInspector> createState() => _ReviewPropertiesInspectorState();
}

class _ReviewPropertiesInspectorState extends State<ReviewPropertiesInspector> {
  int _activeTab = 1; // Mặc định mở tab Tiến Trình & Run để người dùng dễ thao tác workflow

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(left: BorderSide(color: c.border, width: 1)),
      ),
      child: Column(
        children: [
          // Header Subtabs
          AppTabBar(
            tabs: const ['Properties', 'Tiến Trình & Run', 'Metadata'],
            selectedIndex: _activeTab,
            onChanged: (idx) => setState(() => _activeTab = idx),
          ),

          // Content
          Expanded(
            child: _activeTab == 0
                ? _buildPropertiesTab(c, t)
                : _activeTab == 1
                    ? _buildRunTab(c, t)
                    : _buildMetadataTab(c, t),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // ── SUBTAB 0: PROPERTIES TAB ───────────────────────────────────────────────
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildPropertiesTab(AppThemeColors c, AppText t) {
    final file = widget.videoFile;
    final state = widget.state;

    return ListView(
      padding: const EdgeInsets.all(AppSpace.md),
      children: [
        _buildInfoGroup(c, t, 'Thông Tin Phim', [
          if (state.isSeriesMode) ...[
            _buildInfoRow(c, t, 'Chế độ', 'Phim bộ (${state.episodes.length} tập)'),
            _buildInfoRow(c, t, 'Tên bộ phim', state.seriesName.isNotEmpty ? state.seriesName : 'Chưa đặt tên'),
          ] else ...[
            _buildInfoRow(c, t, 'Tên file', state.videoName ?? (file != null ? file.name : 'Chưa nạp')),
            _buildInfoRow(c, t, 'Dung lượng', file != null ? '${(file.sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB' : '--'),
            _buildInfoRow(c, t, 'Thời lượng gốc', TimeFormatUtils.formatDuration(state.videoDuration)),
          ],
          _buildInfoRow(c, t, 'Thể loại phim', state.genre.label),
          _buildInfoRow(c, t, 'Phong cách', state.reviewStyle.label.split(' / ').first),
          _buildInfoRow(c, t, 'Thời lượng review', '~${(state.targetDurationSec / 60).toStringAsFixed(1)} phút'),
        ]),
        const SizedBox(height: AppSpace.md),
        _buildInfoGroup(c, t, 'Thống Kê Kịch Bản', [
          _buildInfoRow(c, t, 'Số câu thoại', '${state.segments.length} phân đoạn'),
          _buildInfoRow(c, t, 'Kho cảnh phim', '${state.availableScenes.length} scenes'),
          _buildInfoRow(c, t, 'Tổng số từ', '${state.segments.fold<int>(0, (sum, s) => sum + s.voiceoverText.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length)} từ'),
          _buildInfoRow(c, t, 'Tỷ lệ khung hình', state.aspectRatio == '9:16' ? '9:16 Dọc' : '16:9 Ngang'),
          _buildInfoRow(c, t, 'Giọng đọc', state.ttsVoice == 'hoai_my' ? 'Hoài My' : (state.ttsVoice == 'ban_mai' ? 'Ban Mai' : 'Nam Minh')),
        ]),
        const SizedBox(height: AppSpace.md),
        if (state.videoPath != null)
          Container(
            padding: const EdgeInsets.all(AppSpace.sm),
            decoration: BoxDecoration(
              color: c.surfaceRaised,
              borderRadius: BorderRadius.circular(AppRadius.control),
              border: Border.all(color: c.border, width: 1),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Đường dẫn file gốc:', style: t.caption.copyWith(color: c.textMuted)),
                const SizedBox(height: AppSpace.xxs),
                SelectableText(
                  state.videoPath!,
                  style: t.mono(size: 10, color: c.textSecondary),
                ),
              ],
            ),
          ),
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // ── SUBTAB 1: TIẾN TRÌNH & RUN WORKFLOW ────────────────────────────────────
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildRunTab(AppThemeColors c, AppText t) {
    final state = widget.state;
    final controller = widget.controller;
    final hasOutput = state.outputVideoPath != null && File(state.outputVideoPath!).existsSync();

    return ListView(
      padding: const EdgeInsets.all(AppSpace.md),
      children: [
        // 1. KẾT QUẢ VIDEO NẾU ĐÃ CÓ OUTPUT
        if (hasOutput) ...[
          Container(
            padding: const EdgeInsets.all(AppSpace.sm),
            decoration: BoxDecoration(
              color: c.success.tint(),
              borderRadius: BorderRadius.circular(AppRadius.control),
              border: Border.all(color: c.success.tint(0.28), width: 1),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.check_circle_outline, color: c.success, size: 16),
                    const SizedBox(width: AppSpace.xs),
                    Expanded(
                      child: Text(
                        'Video Review Đã Hoàn Tất!',
                        style: t.label.copyWith(fontWeight: FontWeight.w600, color: c.success),
                      ),
                    ),
                    AppIconButton(
                      icon: Icons.folder_open_rounded,
                      size: 16,
                      color: c.accentText,
                      tooltip: 'Mở thư mục chứa video',
                      onPressed: () {
                        AppPathUtils.openLocalFolder(state.outputVideoPath);
                      },
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.xs),
                SelectableText(
                  p.basename(state.outputVideoPath!),
                  style: t.caption.copyWith(fontWeight: FontWeight.w600, color: c.text),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.md),
        ],

        // 2. WIDGET TIẾN TRÌNH 6-7 BƯỚC VỚI SELECTIVE RERUN
        ReviewStepProgressWidget(
          state: state,
          workspacePath: controller.workspacePath,
          outputVideoPath: state.outputVideoPath,
          onRerunStep: (stepId) => controller.rerunFromStep(stepId),
          onDeleteStepCache: (stepId) => controller.deleteStepCache(stepId),
        ),
        const SizedBox(height: AppSpace.md),

        // 3. THẺ TRẠNG THÁI RENDERING NẾU ĐANG CHẠY
        if (state.isRendering || state.isAnalyzing) ...[
          Container(
            padding: const EdgeInsets.all(AppSpace.sm),
            decoration: BoxDecoration(
              color: c.surfaceRaised,
              borderRadius: BorderRadius.circular(AppRadius.control),
              border: Border.all(color: c.accent.tint(0.28), width: 1),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2, color: c.accent),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: Text(
                        state.isAnalyzing ? 'Đang phân tích phim & tạo kịch bản...' : 'Đang dựng video review...',
                        style: t.label.copyWith(fontWeight: FontWeight.w600, color: c.accentText),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.xs),
                LinearProgressIndicator(
                  value: state.progress > 0 ? state.progress : null,
                  backgroundColor: c.border,
                  valueColor: AlwaysStoppedAnimation<Color>(c.accent),
                  minHeight: 2,
                ),
                const SizedBox(height: AppSpace.xs),
                Text(
                  state.statusMessage,
                  style: t.caption.copyWith(color: c.textMuted),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.md),
        ],

        // 4. CÁC NÚT THỰC THI CHỦ LỰC
        // Nút Chặng 1: Phân tích & Tạo kịch bản
        AppButton(
          width: double.infinity,
          height: AppSize.form,
          variant: AppButtonVariant.ai,
          icon: Icons.auto_awesome_outlined,
          isLoading: state.isAnalyzing,
          label: state.isAnalyzing
              ? 'Đang phân tích (${(state.progress * 100).toInt()}%)...'
              : '✨ Tạo Kịch Bản Review',
          onPressed: (state.isAnalyzing || state.isRendering || !state.hasValidSource)
              ? null
              : () => widget.onGenerateScript?.call(),
        ),
        const SizedBox(height: AppSpace.sm),

        // Nút Chặng 2: Dựng & Xuất Video Review
        AppButton.primary(
          width: double.infinity,
          height: AppSize.form,
          icon: Icons.movie_creation_outlined,
          label: state.isRendering
              ? '🎬 ĐANG XUẤT (${(state.progress * 100).toInt()}%)'
              : '🎬 DỰNG & XUẤT VIDEO',
          isLoading: state.isRendering,
          progress: state.isRendering ? state.progress : null,
          onPressed: (state.isAnalyzing || state.isRendering || state.segments.isEmpty)
              ? null
              : () => widget.onStartRender?.call(),
        ),
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // ── SUBTAB 2: AI METADATA TAB ──────────────────────────────────────────────
  // ═══════════════════════════════════════════════════════════════════════════
  Widget _buildMetadataTab(AppThemeColors c, AppText t) {
    final state = widget.state;
    final hookTitle = state.metaTitle.isNotEmpty
        ? state.metaTitle
        : (state.videoName != null
            ? 'Tóm Tắt Phim: ${p.withoutExtension(state.videoName!)} | Cú Twist Nghẹt Thở'
            : 'Tóm Tắt Phim Điện Ảnh');

    final metaDesc = state.metaDesc.isNotEmpty
        ? state.metaDesc
        : (state.segments.isNotEmpty
            ? state.segments.map((s) => s.voiceoverText).take(3).join(' ')
            : 'Video review tóm tắt nội dung tác phẩm điện ảnh kịch tính và hấp dẫn. Đăng ký kênh để đón xem nhiều siêu phẩm hơn!');

    final hashtags = state.metaHashtags.isNotEmpty
        ? state.metaHashtags.join(' ')
        : '#reviewphim #tomtatphim #phimhay #${state.genre.id} #cinema';

    return ListView(
      padding: const EdgeInsets.all(AppSpace.md),
      children: [
        _buildMetaCard(
          c,
          t,
          title: 'Tiêu Đề Hook Video (YouTube / TikTok)',
          content: hookTitle,
          tooltip: 'Sao chép tiêu đề',
        ),
        const SizedBox(height: AppSpace.md),
        _buildMetaCard(
          c,
          t,
          title: 'Mô Tả Video Tóm Tắt',
          content: metaDesc,
          tooltip: 'Sao chép mô tả',
        ),
        const SizedBox(height: AppSpace.md),
        _buildMetaCard(
          c,
          t,
          title: 'Hashtags Thịnh Hành',
          content: hashtags,
          tooltip: 'Sao chép hashtags',
        ),
        const SizedBox(height: AppSpace.lg),
        AppButton.primary(
          width: double.infinity,
          icon: Icons.copy_rounded,
          label: '📋 Sao Chép Toàn Bộ Metadata',
          onPressed: () {
            final all = '$hookTitle\n\n$metaDesc\n\n$hashtags';
            Clipboard.setData(ClipboardData(text: all));
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đã sao chép toàn bộ metadata vào clipboard!')));
          },
        ),
      ],
    );
  }

  Widget _buildMetaCard(AppThemeColors c, AppText t, {required String title, required String content, required String tooltip}) {
    return Container(
      padding: const EdgeInsets.all(AppSpace.sm),
      decoration: BoxDecoration(
        color: c.surfaceRaised,
        borderRadius: BorderRadius.circular(AppRadius.control),
        border: Border.all(color: c.border, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(title, style: t.label.copyWith(fontWeight: FontWeight.w600, color: c.textSecondary)),
              AppIconButton(
                icon: Icons.copy_rounded,
                size: 14,
                color: c.accentText,
                tooltip: tooltip,
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: content));
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Đã sao chép: $title'), duration: const Duration(seconds: 1)),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: AppSpace.xs),
          SelectableText(
            content,
            style: t.label.copyWith(color: c.text, height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoGroup(AppThemeColors c, AppText t, String title, List<Widget> children) {
    return Container(
      padding: const EdgeInsets.all(AppSpace.sm),
      decoration: BoxDecoration(
        color: c.surfaceRaised,
        borderRadius: BorderRadius.circular(AppRadius.control),
        border: Border.all(color: c.border, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: t.label.copyWith(fontWeight: FontWeight.w600, color: c.text),
          ),
          const SizedBox(height: AppSpace.sm),
          ...children,
        ],
      ),
    );
  }

  Widget _buildInfoRow(AppThemeColors c, AppText t, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xxs),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: t.label.copyWith(color: c.textMuted)),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: t.label.copyWith(color: c.text),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
