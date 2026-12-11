import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/video_file.dart';
import '../theme/app_palette.dart';
import '../theme/tokens.dart';
import '../utils/time_format_utils.dart';
import 'app_kit.dart';
import 'step_progress_indicator.dart';

class PropertiesInspectorWidget extends StatefulWidget {
  final VideoFile? videoFile;
  final double duration;
  final double startTime;
  final double endTime;
  final String cutMode;
  final VoidCallback onCutTrim;
  final String? activeProject;
  final String projectsDir;
  final String metaTitle;
  final String metaDesc;
  final List<String> metaHashtags;
  final String? currentRunningStep;
  final bool isProcessing;

  const PropertiesInspectorWidget({
    super.key,
    required this.videoFile,
    required this.duration,
    required this.startTime,
    required this.endTime,
    required this.cutMode,
    required this.onCutTrim,
    this.activeProject,
    required this.projectsDir,
    this.metaTitle = '',
    this.metaDesc = '',
    this.metaHashtags = const [],
    this.currentRunningStep,
    this.isProcessing = false,
  });

  @override
  State<PropertiesInspectorWidget> createState() => _PropertiesInspectorWidgetState();
}

class _PropertiesInspectorWidgetState extends State<PropertiesInspectorWidget> {
  int _activeTab = 0; // 0: Properties, 1: Steps, 2: AI Metadata

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
      ),
      child: Column(
        children: [
          // Header Subtabs
          Container(
            height: AppSize.form,
            decoration: BoxDecoration(
              color: c.surface,
              border: Border(bottom: BorderSide(color: c.border)),
            ),
            child: Row(
              children: [
                _buildTabBtn(title: 'Properties', index: 0),
                _buildTabBtn(title: 'Steps (17)', index: 1),
                _buildTabBtn(title: 'AI Metadata', index: 2),
              ],
            ),
          ),

          // Content
          Expanded(
            child: _activeTab == 0
                ? _buildPropertiesTab()
                : _activeTab == 1
                    ? _buildStepsTab()
                    : _buildMetadataTab(),
          ),
        ],
      ),
    );
  }

  Widget _buildTabBtn({required String title, required int index}) {
    final c = context.colors;
    final t = context.text;
    final isActive = _activeTab == index;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _activeTab = index),
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: isActive ? c.accent : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          child: Center(
            child: Text(
              title,
              style: (isActive ? t.bodyStrong : t.body).copyWith(
                color: isActive ? c.text : c.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPropertiesTab() {
    final c = context.colors;
    final t = context.text;
    if (widget.videoFile == null) {
      return Center(
        child: Text('Chưa chọn video nào', style: t.label.copyWith(color: c.textMuted)),
      );
    }

    final video = widget.videoFile!;

    return ListView(
      padding: const EdgeInsets.all(AppSpace.md),
      children: [
        Text('THÔNG TIN VIDEO (BASIC INFO)', style: t.label.copyWith(color: c.text, fontWeight: FontWeight.w600)),
        const SizedBox(height: AppSpace.sm),

        _buildInfoRow('Tên File', video.basename),
        _buildInfoRow('Độ Phân Giải', '1920x1080 (HD 1080p)'),
        _buildInfoRow('Tốc Độ Khung Hình', '30 fps'),
        _buildInfoRow('Thời Lượng', TimeFormatUtils.formatDuration(widget.duration)),
        _buildInfoRow('Dung Lượng', TimeFormatUtils.formatFileSize(video.sizeBytes)),

        Divider(color: c.border, height: AppSpace.lg),
      ],
    );
  }

  Widget _buildStepsTab() {
    final c = context.colors;
    final t = context.text;
    if (widget.activeProject == null || widget.videoFile == null) {
      return Center(child: Text('Chọn video để xem steps', style: t.label.copyWith(color: c.textMuted)));
    }

    return StepProgressIndicator(
      key: ValueKey('${widget.activeProject}_${widget.videoFile!.jobId}_${widget.isProcessing}_${widget.currentRunningStep}'),
      project: widget.activeProject,
      jobId: widget.videoFile!.jobId,
      projectsDir: widget.projectsDir,
      currentRunningStep: widget.currentRunningStep,
    );
  }

  Widget _buildMetadataTab() {
    final c = context.colors;
    final t = context.text;
    return ListView(
      padding: const EdgeInsets.all(AppSpace.md),
      children: [
        Text('AI GENERATED METADATA', style: t.label.copyWith(color: c.text, fontWeight: FontWeight.w600)),
        const SizedBox(height: AppSpace.sm),

        // Title
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Tiêu Đề Video (Title):', style: t.label.copyWith(color: c.textSecondary)),
            if (widget.metaTitle.isNotEmpty)
              InkWell(
                onTap: () {
                  Clipboard.setData(ClipboardData(text: widget.metaTitle));
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đã sao chép tiêu đề!')));
                },
                child: Text('Sao chép', style: t.caption.copyWith(color: c.accentText)),
              ),
          ],
        ),
        const SizedBox(height: AppSpace.xs),
        Container(
          padding: const EdgeInsets.all(AppSpace.sm),
          decoration: BoxDecoration(
            color: c.inset,
            borderRadius: BorderRadius.circular(AppRadius.chip),
            border: Border.all(color: c.border, width: 1),
          ),
          child: Text(widget.metaTitle.isNotEmpty ? widget.metaTitle : 'Chưa sinh metadata', style: t.label.copyWith(color: c.text)),
        ),

        const SizedBox(height: AppSpace.sm),

        // Description
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Mô Tả Video (Description):', style: t.label.copyWith(color: c.textSecondary)),
            if (widget.metaDesc.isNotEmpty)
              InkWell(
                onTap: () {
                  Clipboard.setData(ClipboardData(text: widget.metaDesc));
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đã sao chép mô tả!')));
                },
                child: Text('Sao chép', style: t.caption.copyWith(color: c.accentText)),
              ),
          ],
        ),
        const SizedBox(height: AppSpace.xs),
        Container(
          padding: const EdgeInsets.all(AppSpace.sm),
          decoration: BoxDecoration(
            color: c.inset,
            borderRadius: BorderRadius.circular(AppRadius.chip),
            border: Border.all(color: c.border, width: 1),
          ),
          child: Text(widget.metaDesc.isNotEmpty ? widget.metaDesc : 'Chưa có mô tả', style: t.label.copyWith(color: c.text)),
        ),

        const SizedBox(height: AppSpace.sm),

        // Hashtags
        Text('Hashtags Xu Hướng:', style: t.label.copyWith(color: c.textSecondary)),
        const SizedBox(height: AppSpace.xs),
        Wrap(
          spacing: AppSpace.xs,
          children: widget.metaHashtags.map((tag) => Chip(
            label: Text(tag, style: t.caption.copyWith(color: c.accentText)),
            backgroundColor: c.surfaceRaised,
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          )).toList(),
        ),

        const SizedBox(height: AppSpace.md),
        AppButton.primary(
          icon: Icons.copy_outlined,
          label: '📋 Sao Chép Toàn Bộ Metadata',
          height: AppSize.control,
          fontSize: 11,
          onPressed: () {
            final all = '${widget.metaTitle}\n\n${widget.metaDesc}\n\n${widget.metaHashtags.join(" ")}';
            Clipboard.setData(ClipboardData(text: all));
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đã sao chép toàn bộ metadata vào clipboard!')));
          },
        ),
      ],
    );
  }

  Widget _buildInfoRow(String label, String value) {
    final c = context.colors;
    final t = context.text;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xxs),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: t.label.copyWith(color: c.textSecondary)),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: t.label.copyWith(color: c.text, fontWeight: FontWeight.w600),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
