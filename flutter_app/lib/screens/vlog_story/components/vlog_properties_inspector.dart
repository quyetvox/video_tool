import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import '../../../../core/python_bridge.dart';
import '../../../../models/video_file.dart';
import '../../../../theme/app_palette.dart';
import '../../../../theme/app_typography.dart';
import '../../../../theme/tokens.dart';
import '../../../../utils/time_format_utils.dart';
import '../../../../widgets/app_kit.dart';
import '../controllers/vlog_story_controller.dart';
import '../models/vlog_segment_model.dart';
import 'vlog_step_progress_widget.dart';

class VlogPropertiesInspector extends StatefulWidget {
  final VlogStoryState state;
  final VlogStoryController controller;
  final VideoFile? videoFile;
  final VoidCallback? onGenerateScript;
  final VoidCallback? onResumeRender;

  const VlogPropertiesInspector({
    super.key,
    required this.state,
    required this.controller,
    this.videoFile,
    this.onGenerateScript,
    this.onResumeRender,
  });

  @override
  State<VlogPropertiesInspector> createState() => _VlogPropertiesInspectorState();
}

class _VlogPropertiesInspectorState extends State<VlogPropertiesInspector> {
  int _activeTab = 0; // 0: Properties, 1: Tiến Trình & Resume, 2: AI Metadata

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(left: BorderSide(color: c.border)),
      ),
      child: Column(
        children: [
          // Header Subtabs
          AppTabBar(
            tabs: const ['Properties', 'Resume & Run', 'Metadata'],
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

  // ── SUBTAB 0: PROPERTIES ──
  Widget _buildPropertiesTab(AppThemeColors c, AppText t) {
    final state = widget.state;
    final file = widget.videoFile;

    return ListView(
      padding: const EdgeInsets.all(AppSpace.md),
      children: [
        Text(
          'THÔNG TIN VIDEO GỐC',
          style: t.caption.copyWith(fontWeight: FontWeight.w600, color: c.textMuted, letterSpacing: 0.6),
        ),
        const SizedBox(height: AppSpace.sm),

        _buildPropertyItem('Tên File', state.videoName.isNotEmpty ? state.videoName : '--', c, t, copyable: true),
        const SizedBox(height: AppSpace.sm),
        _buildPropertyItem(
          'Thời Lượng',
          state.duration > 0 ? TimeFormatUtils.formatDuration(state.duration) : '--:--',
          c,
          t,
        ),
        const SizedBox(height: AppSpace.sm),
        _buildPropertyItem(
          'Kích Thước',
          file != null ? TimeFormatUtils.formatFileSize(file.sizeBytes) : '--',
          c,
          t,
        ),
        const SizedBox(height: AppSpace.sm),
        _buildPropertyItem(
          'Đường Dẫn',
          state.videoPath.isNotEmpty ? state.videoPath : '--',
          c,
          t,
          copyable: true,
          maxLines: 2,
        ),

        const Divider(height: AppSpace.xl),

        Text(
          'TRẠNG THÁI KỊCH BẢN VLOG',
          style: t.caption.copyWith(fontWeight: FontWeight.w600, color: c.textMuted, letterSpacing: 0.6),
        ),
        const SizedBox(height: AppSpace.sm),
        _buildPropertyItem(
          'Số Phân Cảnh',
          '${state.segments.length} câu thoại',
          c,
          t,
          highlight: state.segments.isNotEmpty,
        ),
        const SizedBox(height: AppSpace.sm),
        _buildPropertyItem(
          'Phong Cách',
          state.style.label.split(' / ').first,
          c,
          t,
        ),
        const SizedBox(height: AppSpace.sm),
        _buildPropertyItem(
          'Giọng Đọc TTS',
          state.voice.toUpperCase(),
          c,
          t,
        ),

        if (state.outputVideoPath != null) ...[
          const Divider(height: AppSpace.xl),
          Text(
            'VIDEO THÀNH PHẨM',
            style: t.caption.copyWith(fontWeight: FontWeight.w600, color: c.success, letterSpacing: 0.6),
          ),
          const SizedBox(height: AppSpace.xs),
          _buildPropertyItem('File Output', p.basename(state.outputVideoPath!), c, t, highlight: true, copyable: true),
        ],
      ],
    );
  }

  // ── SUBTAB 1: TIẾN TRÌNH & RESUME ──
  Widget _buildRunTab(AppThemeColors c, AppText t) {
    final state = widget.state;
    final isProcessing = state.isProcessing;

    final root = PythonBridge.resolveRootDir();
    final pName = state.projectName.isNotEmpty ? state.projectName : 'default';
    final vName = state.videoName.isNotEmpty ? state.videoName : p.basename(state.videoPath);
    final safeName = p.withoutExtension(vName).replaceAll(RegExp(r'[^\w\-]+'), '_');
    final wsPath = p.join(root, 'resources', pName, 'workspace', 'vlog_story', safeName);

    return ListView(
      padding: const EdgeInsets.all(AppSpace.md),
      children: [
        // ── 1. Visual 6-Step Progress Indicator ──
        VlogStepProgressWidget(
          state: state,
          workspacePath: wsPath,
          outputVideoPath: state.outputVideoPath,
        ),
        const SizedBox(height: AppSpace.md),

        Text(
          'TRẠNG THÁI TIẾN TRÌNH',
          style: t.caption.copyWith(fontWeight: FontWeight.w600, color: c.textMuted, letterSpacing: 0.6),
        ),
        const SizedBox(height: AppSpace.sm),

        Container(
          padding: const EdgeInsets.all(AppSpace.md),
          decoration: BoxDecoration(
            color: c.surfaceRaised,
            borderRadius: BorderRadius.circular(AppRadius.control),
            border: Border.all(color: c.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    isProcessing
                        ? Icons.sync_outlined
                        : (state.segments.isNotEmpty ? Icons.check_circle_outline : Icons.info_outline),
                    size: 16,
                    color: isProcessing ? c.accentText : (state.segments.isNotEmpty ? c.success : c.textMuted),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: Text(
                      state.statusMessage.isNotEmpty ? state.statusMessage : 'Sẵn sàng xử lý',
                      style: t.label.copyWith(color: c.text),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              if (isProcessing) ...[
                const SizedBox(height: AppSpace.sm),
                LinearProgressIndicator(
                  value: state.progress > 0 ? state.progress : null,
                  backgroundColor: c.border,
                  color: c.accent,
                  minHeight: 2,
                ),
                const SizedBox(height: AppSpace.xs),
                Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    '${(state.progress * 100).toInt()}%',
                    style: t.mono(size: 10, weight: FontWeight.w600, color: c.accentText),
                  ),
                ),
              ],
            ],
          ),
        ),

        const SizedBox(height: AppSpace.lg),

        // Nút hành động 1: Tạo Kịch Bản AI
        AppButton.ai(
          icon: Icons.auto_awesome_outlined,
          label: state.isGeneratingScript
              ? 'Đang Phân Tích (${(state.progress * 100).toInt()}%)...'
              : (state.segments.isEmpty ? 'Tạo Kịch Bản AI' : 'Tạo Lại Kịch Bản AI'),
          height: AppSize.form,
          width: double.infinity,
          onPressed: isProcessing
              ? null
              : (widget.onGenerateScript ?? () => widget.controller.generateScript()),
        ),

        const SizedBox(height: AppSpace.sm),

        // Nút hành động 2: Tiếp Tục Render / Resume
        AppButton.primary(
          icon: Icons.movie_creation_outlined,
          label: state.isRenderingVideo
              ? 'Đang Render (${(state.progress * 100).toInt()}%)...'
              : 'Tiếp Tục Render (Resume)',
          height: AppSize.form,
          width: double.infinity,
          onPressed: (isProcessing || state.segments.isEmpty)
              ? null
              : (widget.onResumeRender ?? () => widget.controller.renderFinalVideo()),
        ),

        if (isProcessing) ...[
          const SizedBox(height: AppSpace.sm),
          AppButton.danger(
            icon: Icons.cancel_outlined,
            label: 'Hủy Tác Vụ',
            height: AppSize.form,
            width: double.infinity,
            onPressed: () => widget.controller.cancelActiveTask(),
          ),
        ],

        const SizedBox(height: AppSpace.lg),
        Container(
          padding: const EdgeInsets.all(AppSpace.sm),
          decoration: BoxDecoration(
            color: c.surfaceRaised,
            borderRadius: BorderRadius.circular(AppRadius.control),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.tips_and_updates_outlined, size: 14, color: c.accentText),
              const SizedBox(width: AppSpace.xs),
              Expanded(
                child: Text(
                  'Cơ chế Resume: Bạn có thể sửa câu từ ở tab "Subtitles", sau đó bấm Resume để render mà không tốn thêm token AI.',
                  style: t.caption.copyWith(color: c.textMuted),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ── SUBTAB 2: AI METADATA ──
  Widget _buildMetadataTab(AppThemeColors c, AppText t) {
    final state = widget.state;

    final hookTitle = state.metaTitle.isNotEmpty
        ? state.metaTitle
        : (state.videoName.isNotEmpty
            ? 'Vlog: ${p.withoutExtension(state.videoName)} | Câu Chuyện Thường Nhật'
            : 'Vlog Kể Chuyện Thường Nhật');

    final metaDesc = state.metaDesc.isNotEmpty
        ? state.metaDesc
        : (state.segments.isNotEmpty
            ? state.segments.map((s) => s.text).take(3).join(' ')
            : 'Video Vlog kể chuyện cảm xúc, ghi lại những khoảnh khắc đời thường ý nghĩa.');

    final hashtags = state.metaHashtags.isNotEmpty
        ? state.metaHashtags.join(' ')
        : '#vlog #storytelling #${state.style.id} #dailyvlog #subvideo';

    return ListView(
      padding: const EdgeInsets.all(AppSpace.md),
      children: [
        _buildMetaCard(
          c,
          t,
          title: 'Tiêu Đề Vlog (Title)',
          content: hookTitle,
          tooltip: 'Sao chép tiêu đề',
        ),
        const SizedBox(height: AppSpace.md),
        _buildMetaCard(
          c,
          t,
          title: 'Mô Tả Video Kể Chuyện',
          content: metaDesc,
          tooltip: 'Sao chép mô tả',
        ),
        const SizedBox(height: AppSpace.md),
        _buildMetaCard(
          c,
          t,
          title: 'Hashtags Xu Hướng',
          content: hashtags,
          tooltip: 'Sao chép hashtags',
        ),
        const SizedBox(height: AppSpace.lg),
        AppButton.primary(
          icon: Icons.copy_outlined,
          label: '📋 Sao Chép Toàn Bộ Metadata',
          height: AppSize.form,
          width: double.infinity,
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
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: c.surfaceRaised,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(title, style: t.label.copyWith(fontWeight: FontWeight.w600, color: c.textSecondary)),
              IconButton(
                icon: Icon(Icons.copy_outlined, size: 14, color: c.accentText),
                tooltip: tooltip,
                constraints: const BoxConstraints(),
                padding: EdgeInsets.zero,
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: content));
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Đã sao chép: $title')));
                },
              ),
            ],
          ),
          const SizedBox(height: AppSpace.xs),
          SelectableText(
            content,
            style: t.label.copyWith(color: c.text),
          ),
        ],
      ),
    );
  }

  Widget _buildPropertyItem(String label, String value, AppThemeColors c, AppText t, {bool highlight = false, bool copyable = false, int maxLines = 1}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: t.caption.copyWith(color: c.textMuted)),
        const SizedBox(height: AppSpace.xxs),
        Row(
          children: [
            Expanded(
              child: Text(
                value,
                maxLines: maxLines,
                overflow: TextOverflow.ellipsis,
                style: (highlight ? t.bodyStrong : t.body).copyWith(
                  color: highlight ? c.accentText : c.text,
                ),
              ),
            ),
            if (copyable && value != '--') ...[
              const SizedBox(width: AppSpace.xs),
              InkWell(
                onTap: () {
                  Clipboard.setData(ClipboardData(text: value));
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Đã sao chép: $value'), duration: const Duration(seconds: 1)),
                  );
                },
                child: Icon(Icons.copy, size: 14, color: c.textMuted),
              ),
            ],
          ],
        ),
      ],
    );
  }
}
