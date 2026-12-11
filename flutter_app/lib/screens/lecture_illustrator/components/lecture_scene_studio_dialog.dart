import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../../theme/app_theme.dart';
import '../../../../widgets/app_kit.dart';
import '../../../../widgets/video_player_widget.dart';
import '../controllers/lecture_illustrator_controller.dart';
import '../models/lecture_illustrator_model.dart';

class LectureSceneStudioDialog extends StatefulWidget {
  final LectureBatch batch;
  final LectureIllustratorController controller;
  final String workspacePath;
  final LectureProjectConfig config;

  const LectureSceneStudioDialog({
    super.key,
    required this.batch,
    required this.controller,
    required this.workspacePath,
    required this.config,
  });

  static Future<void> show({
    required BuildContext context,
    required LectureBatch batch,
    required LectureIllustratorController controller,
    required String workspacePath,
    required LectureProjectConfig config,
  }) {
    return showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => LectureSceneStudioDialog(
        batch: batch,
        controller: controller,
        workspacePath: workspacePath,
        config: config,
      ),
    );
  }

  @override
  State<LectureSceneStudioDialog> createState() => _LectureSceneStudioDialogState();
}

class _LectureSceneStudioDialogState extends State<LectureSceneStudioDialog> {
  final TextEditingController _feedbackController = TextEditingController();
  bool _isGenerating = false;
  int _playerRefreshKey = 0;

  @override
  void dispose() {
    _feedbackController.dispose();
    super.dispose();
  }

  String _formatSec(double s) {
    final m = (s ~/ 60).toString().padLeft(2, '0');
    final sec = (s % 60).toInt().toString().padLeft(2, '0');
    return '$m:$sec';
  }

  LectureBatch get _currentBatch {
    try {
      return widget.controller.currentState.batches.firstWhere(
        (b) => b.id == widget.batch.id,
        orElse: () => widget.batch,
      );
    } catch (_) {
      return widget.batch;
    }
  }

  String? _resolvePreviewVideo(LectureBatch b) {
    final combined = p.join(widget.workspacePath, 'scenes', '${b.id}_combined.mp4');
    if (File(combined).existsSync()) return combined;

    final videoOnly = p.join(widget.workspacePath, 'scenes', '${b.id}_video.mp4');
    if (File(videoOnly).existsSync()) return videoOnly;

    if (b.activeAsset != null && b.activeAsset!.filePath.isNotEmpty) {
      final ext = p.extension(b.activeAsset!.filePath).toLowerCase();
      if (['.mp4', '.mov', '.webm', '.mkv'].contains(ext) && File(b.activeAsset!.filePath).existsSync()) {
        return b.activeAsset!.filePath;
      }
    }

    return null;
  }

  void _handleCopyPrompt() {
    final prompt = widget.controller.generatePromptForBatch(_currentBatch);
    Clipboard.setData(ClipboardData(text: prompt));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('📋 Đã sao chép Master Prompt của Scene ${_currentBatch.id}! Bạn có thể dán vào ChatGPT / Gemini.'),
        backgroundColor: context.colors.success,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Future<String?> _resolveDownloadsDirectory() async {
    try {
      final dir = await getDownloadsDirectory();
      if (dir != null && dir.existsSync()) {
        return dir.path;
      }
    } catch (_) {}

    final home = Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'];
    if (home != null && home.isNotEmpty) {
      final d = Directory('$home/Downloads');
      if (d.existsSync()) {
        return d.path;
      }
    }
    return null;
  }

  Future<void> _handlePickHtml() async {
    final initialDir = await _resolveDownloadsDirectory();
    final res = await FilePicker.platform.pickFiles(
      dialogTitle: 'Chọn file HTML phân cảnh ${widget.batch.id}',
      type: FileType.custom,
      allowedExtensions: ['html', 'htm'],
      initialDirectory: initialDir,
    );
    if (res != null && res.files.single.path != null && mounted) {
      final pickedPath = res.files.single.path!;
      setState(() => _isGenerating = true);
      final success = await widget.controller.importBatchHtml(
        batchId: widget.batch.id,
        htmlFilePath: pickedPath,
      );
      if (mounted) {
        setState(() {
          _isGenerating = false;
          _playerRefreshKey++;
        });
        final err = widget.controller.currentState.lastError;
        final failMsg = err != null && err.isNotEmpty
            ? '❌ Import HTML thất bại: $err'
            : '❌ Import HTML thất bại, vui lòng kiểm tra console.';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              success
                  ? '🌐 Đã nạp mã HTML thô & tạo video clip Scene ${widget.batch.id} thành công!'
                  : failMsg,
            ),
            backgroundColor: success ? context.colors.success : context.colors.danger,
            duration: Duration(seconds: success ? 3 : 5),
          ),
        );
      }
    }
  }

  Future<void> _handlePasteHtmlCode() async {
    final codeController = TextEditingController();
    final htmlCode = await showDialog<String>(
      context: context,
      builder: (ctx) {
        final c = ctx.colors;
        final t = ctx.text;
        return AlertDialog(
          backgroundColor: c.surface,
          title: Row(
            children: [
              Icon(Icons.code_rounded, color: c.accentText, size: 20),
              const SizedBox(width: AppSpace.sm),
              Text('Dán Mã HTML cho Scene ${widget.batch.id}', style: t.title.copyWith(color: c.text)),
            ],
          ),
          content: SizedBox(
            width: 650,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Dán mã HTML (<!DOCTYPE html>... hoặc SVG):', style: t.body.copyWith(color: c.textSecondary)),
                    AppButton.ghost(
                      icon: Icons.content_paste_rounded,
                      label: 'Dán từ Clipboard',
                      onPressed: () async {
                        final data = await Clipboard.getData(Clipboard.kTextPlain);
                        if (data?.text != null && data!.text!.isNotEmpty) {
                          codeController.text = data.text!;
                        }
                      },
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.xs),
                AppTextField(
                  controller: codeController,
                  maxLines: 14,
                  isMonospace: true,
                  hint:
                      '<!DOCTYPE html>\n<html>\n<head>...\n<body>\n  <svg id="svg" viewBox="0 0 1920 1080">...\n  <script>\n    window.__renderAt = function(t, stepStarts) { ... }\n  </script>\n</body>\n</html>',
                ),
              ],
            ),
          ),
          actions: [
            AppButton.ghost(
              label: 'Hủy',
              onPressed: () => Navigator.pop(ctx, null),
            ),
            AppButton.primary(
              label: 'Xác Nhận Import Code',
              icon: Icons.check_circle_outline_rounded,
              onPressed: () {
                final text = codeController.text.trim();
                if (text.isNotEmpty) {
                  Navigator.pop(ctx, text);
                }
              },
            ),
          ],
        );
      },
    );

    if (htmlCode != null && htmlCode.isNotEmpty && mounted) {
      setState(() => _isGenerating = true);
      final success = await widget.controller.importBatchHtmlCode(
        batchId: widget.batch.id,
        htmlContent: htmlCode,
      );

      if (mounted) {
        setState(() {
          _isGenerating = false;
          _playerRefreshKey++;
        });
        final err = widget.controller.currentState.lastError;
        final failMsg = err != null && err.isNotEmpty
            ? '❌ Import mã HTML thất bại: $err'
            : '❌ Import mã HTML thất bại, vui lòng kiểm tra console.';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              success
                  ? '✨ Đã nạp mã HTML thô & tạo video clip Scene ${widget.batch.id} thành công!'
                  : failMsg,
            ),
            backgroundColor: success ? context.colors.success : context.colors.danger,
            duration: Duration(seconds: success ? 3 : 5),
          ),
        );
      }
    }
  }

  Future<void> _handleReauthor() async {
    final feedback = _feedbackController.text.trim();
    setState(() => _isGenerating = true);

    final success = await widget.controller.reauthorBatchWithAi(
      batchId: widget.batch.id,
      feedback: feedback,
    );

    if (mounted) {
      setState(() {
        _isGenerating = false;
        _playerRefreshKey++;
      });
      final err = widget.controller.currentState.lastError;
      final failMsg = err != null && err.isNotEmpty ? '❌ Tái tạo Scene thất bại: $err' : '❌ Tái tạo Scene thất bại, vui lòng kiểm tra console.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            success ? '✨ Đã tái tạo Scene ${widget.batch.id} thành công!' : failMsg,
          ),
          backgroundColor: success ? context.colors.success : context.colors.danger,
          duration: Duration(seconds: success ? 3 : 5),
        ),
      );
    }
  }

  Future<void> _handleRefineHtml() async {
    final feedback = _feedbackController.text.trim();
    if (feedback.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Vui lòng nhập yêu cầu tinh chỉnh (feedback) để AI chỉnh sửa mã HTML hiện tại.'),
          backgroundColor: context.colors.danger,
        ),
      );
      return;
    }
    setState(() => _isGenerating = true);

    final success = await widget.controller.refineBatchHtmlWithAi(
      batchId: widget.batch.id,
      feedback: feedback,
    );

    if (mounted) {
      setState(() {
        _isGenerating = false;
        _playerRefreshKey++;
      });
      final err = widget.controller.currentState.lastError;
      final failMsg = err != null && err.isNotEmpty
          ? '❌ Tinh chỉnh HTML thất bại: $err'
          : '❌ Tinh chỉnh HTML thất bại, vui lòng kiểm tra console.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            success ? '✨ Đã tinh chỉnh HTML Scene ${widget.batch.id} thành công!' : failMsg,
          ),
          backgroundColor: success ? context.colors.success : context.colors.danger,
          duration: Duration(seconds: success ? 3 : 5),
        ),
      );
    }
  }

  Future<void> _handleRestoreBackup() async {
    final bakPath = p.join(widget.workspacePath, 'scenes', '${widget.batch.id}.html.bak');
    final bakFile = File(bakPath);
    if (!bakFile.existsSync()) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final c = ctx.colors;
        final t = ctx.text;
        return AlertDialog(
          backgroundColor: c.surface,
          title: Row(
            children: [
              Icon(Icons.history_rounded, color: c.accentText, size: 20),
              const SizedBox(width: AppSpace.sm),
              Text('Khôi phục bản sao lưu (.bak)?', style: t.title.copyWith(color: c.text)),
            ],
          ),
          content: Text(
            'Hệ thống sẽ nạp lại mã HTML từ bản sao lưu trước lần tinh chỉnh gần nhất và render lại video.',
            style: t.body.copyWith(color: c.textSecondary),
          ),
          actions: [
            AppButton.ghost(
              label: 'Hủy',
              onPressed: () => Navigator.pop(ctx, false),
            ),
            AppButton.primary(
              label: 'Khôi phục ngay',
              icon: Icons.check_circle_outline_rounded,
              onPressed: () => Navigator.pop(ctx, true),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    setState(() => _isGenerating = true);
    final success = await widget.controller.importBatchHtml(
      batchId: widget.batch.id,
      htmlFilePath: bakPath,
    );
    if (mounted) {
      setState(() {
        _isGenerating = false;
        _playerRefreshKey++;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            success
                ? '↺ Đã khôi phục mã HTML từ bản sao lưu (.bak) thành công!'
                : '❌ Khôi phục bản sao thất bại.',
          ),
          backgroundColor: success ? context.colors.success : context.colors.danger,
        ),
      );
    }
  }

  Future<void> _handlePickAsset() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['png', 'jpg', 'jpeg', 'webp', 'mp4', 'mov', 'svg'],
    );
    if (res != null && res.files.single.path != null && mounted) {
      final pickedPath = res.files.single.path!;
      final isVideo = ['.mp4', '.mov', '.webm'].contains(p.extension(pickedPath).toLowerCase());
      widget.controller.assignAssetToBatch(
        widget.batch.id,
        filePath: pickedPath,
        type: isVideo ? 'video' : 'image',
      );
      setState(() => _playerRefreshKey++);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('📁 Đã gán tài sản ngoài: ${p.basename(pickedPath)}'),
          backgroundColor: context.colors.success,
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  void _handleClearAsset() {
    widget.controller.clearBatchAsset(widget.batch.id);
    setState(() => _playerRefreshKey++);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('↺ Đã khôi phục về Scene tự động.'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final b = _currentBatch;
    final previewVideo = _resolvePreviewVideo(b);
    final hasAsset = b.activeAsset != null && b.activeAsset!.filePath.isNotEmpty;
    final isCustomImage = hasAsset &&
        ['.png', '.jpg', '.jpeg', '.webp'].contains(p.extension(b.activeAsset!.filePath).toLowerCase()) &&
        File(b.activeAsset!.filePath).existsSync();
    final htmlPath = p.join(widget.workspacePath, 'scenes', '${b.id}.html');
    final bakPath = p.join(widget.workspacePath, 'scenes', '${b.id}.html.bak');
    final hasHtml = File(htmlPath).existsSync();
    final hasBak = File(bakPath).existsSync();

    return Dialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: c.border, width: 1),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: AppSpace.xl),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960, maxHeight: 660),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── 1. HEADER DIALOG ──
            Container(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg, vertical: AppSpace.md),
              decoration: BoxDecoration(
                color: c.inset,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.card)),
                border: Border(bottom: BorderSide(color: c.border, width: 1)),
              ),
              child: Row(
                children: [
                  Icon(Icons.movie_creation_outlined, size: 18, color: c.accentText),
                  const SizedBox(width: AppSpace.sm),
                  Text(
                    'Scene Studio — ${b.id}',
                    style: t.title.copyWith(color: c.text),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
                    decoration: BoxDecoration(
                      color: c.surfaceRaised,
                      borderRadius: BorderRadius.circular(AppRadius.chip),
                      border: Border.all(color: c.border.withOpacity(0.5)),
                    ),
                    child: Text(
                      '${_formatSec(b.startSec)} → ${_formatSec(b.endSec)} (${(b.endSec - b.startSec).toStringAsFixed(1)}s)',
                      style: t.mono(size: 11, weight: FontWeight.w600, color: c.textSecondary),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 18),
                    tooltip: 'Đóng',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),

            // ── 2. BODY 2 CỘT: PREVIEW TRÁI & CONTROLS PHẢI ──
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // ── CỘT TRÁI: PREVIEW KHUNG HÌNH (58%) ──
                  Expanded(
                    flex: 58,
                    child: Container(
                      color: c.canvasBg,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: isCustomImage
                                ? Center(
                                    child: Image.file(
                                      File(b.activeAsset!.filePath),
                                      fit: BoxFit.contain,
                                    ),
                                  )
                                : (previewVideo != null
                                    ? VideoPlayerWidget(
                                        key: ValueKey('$previewVideo-$_playerRefreshKey'),
                                        videoPath: previewVideo,
                                        autoPlay: true,
                                      )
                                    : Center(
                                        child: Column(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            Icon(Icons.video_library_outlined, size: 44, color: c.textMuted),
                                            const SizedBox(height: AppSpace.sm),
                                            Text(
                                              'Chưa có video clip xem trước',
                                              style: t.body.copyWith(color: c.textSecondary),
                                            ),
                                            const SizedBox(height: AppSpace.xs),
                                            Text(
                                              'Bấm nút "Gửi AI Thiết Kế Lại" bên phải để tạo clip độc lập',
                                              style: t.label.copyWith(color: c.textMuted),
                                            ),
                                          ],
                                        ),
                                      )),
                          ),
                          // Dải thông tin kịch bản dưới chân video
                          Container(
                            padding: const EdgeInsets.all(AppSpace.sm),
                            decoration: BoxDecoration(
                              color: c.inset,
                              border: Border(top: BorderSide(color: c.border, width: 1)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  b.transcriptOriginal,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: t.label.copyWith(color: c.textMuted),
                                ),
                                const SizedBox(height: AppSpace.xs),
                                Text(
                                  b.transcriptTranslated.isNotEmpty ? b.transcriptTranslated : '--',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: t.bodyStrong.copyWith(color: c.text),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // ── CỘT PHẢI: BẢNG TINH CHỈNH AI & NGUỒN TƯ LIỆU (42%) ──
                  Expanded(
                    flex: 42,
                    child: Container(
                      decoration: BoxDecoration(
                        color: c.surface,
                        border: Border(left: BorderSide(color: c.border, width: 1)),
                      ),
                      padding: const EdgeInsets.all(AppSpace.lg),
                      child: ListView(
                        children: [
                          // ── THÔNG TIN CHẾ ĐỘ HIỆN TẠI ──
                          Row(
                            children: [
                              Icon(Icons.tune_rounded, size: 14, color: c.accentText),
                              const SizedBox(width: AppSpace.xs),
                              Text('THIẾT LẬP CẢNH MINH HỌA', style: t.caption.copyWith(fontWeight: FontWeight.w600, color: c.textSecondary, letterSpacing: 0.6)),
                              const Spacer(),
                              if (hasAsset)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
                                  decoration: BoxDecoration(color: c.warning.tint(), borderRadius: BorderRadius.circular(AppRadius.chip), border: Border.all(color: c.warning.tint(0.28))),
                                  child: Text('Asset Thủ Công', style: t.caption.copyWith(fontWeight: FontWeight.w600, color: c.warning)),
                                )
                              else if (b.scene['mode'] == 'authored')
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
                                  decoration: BoxDecoration(color: c.success.tint(), borderRadius: BorderRadius.circular(AppRadius.chip), border: Border.all(color: c.success.tint(0.28))),
                                  child: Text('AI-Authored', style: t.caption.copyWith(fontWeight: FontWeight.w600, color: c.success)),
                                )
                              else
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
                                  decoration: BoxDecoration(color: c.surfaceRaised, borderRadius: BorderRadius.circular(AppRadius.chip), border: Border.all(color: c.border)),
                                  child: Text('AI Native SVG (${b.scene['template'] ?? 'authored'})', style: t.caption.copyWith(color: c.textSecondary)),
                                ),
                            ],
                          ),
                          const SizedBox(height: AppSpace.md),

                          // ── CÔNG CỤ NHANH: SAO CHÉP MASTER PROMPT BATCH ──
                          Row(
                            children: [
                              Expanded(
                                child: AppButton(
                                  label: 'Sao Chép Master Prompt (${b.id})',
                                  icon: Icons.content_copy_rounded,
                                  variant: AppButtonVariant.secondary,
                                  onPressed: _handleCopyPrompt,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpace.xs),
                          Text(
                            'Sao chép prompt đầy đủ kèm danh sách câu thoại và mốc thời gian để dán vào ChatGPT / Gemini.',
                            style: t.caption.copyWith(color: c.textMuted, height: 1.2),
                          ),
                          const SizedBox(height: AppSpace.lg),

                          // ── KHỐI 1: YÊU CẦU AI VẼ LẠI HTML ──
                          Text(
                            'Yêu cầu AI Tinh chỉnh / Sinh lại HTML:',
                            style: t.bodyStrong.copyWith(color: c.text),
                          ),
                          const SizedBox(height: AppSpace.xs),
                          AppTextField(
                            controller: _feedbackController,
                            maxLines: 4,
                            hint: 'Ví dụ: Thiết kế dạng sơ đồ luồng 3 nhánh, tinh giản chữ ngắn gọn 2-3 từ, dùng màu nhấn đỏ gạch...',
                          ),
                          const SizedBox(height: AppSpace.sm),
                          Row(
                            children: [
                              Expanded(
                                child: AppButton.primary(
                                  label: _isGenerating ? 'AI đang thiết kế...' : 'Sinh Lại Mới (HTML)',
                                  icon: Icons.auto_awesome,
                                  onPressed: _isGenerating ? null : _handleReauthor,
                                ),
                              ),
                              if (hasHtml) ...[
                                const SizedBox(width: AppSpace.sm),
                                Expanded(
                                  child: AppButton(
                                    label: _isGenerating ? 'AI đang tinh chỉnh...' : 'AI Tinh Chỉnh HTML',
                                    icon: Icons.edit_note_rounded,
                                    variant: AppButtonVariant.secondary,
                                    onPressed: _isGenerating ? null : _handleRefineHtml,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          if (hasBak) ...[
                            const SizedBox(height: AppSpace.sm),
                            AppButton(
                              label: 'Khôi phục bản sao trước tinh chỉnh (.bak)',
                              icon: Icons.history_rounded,
                              variant: AppButtonVariant.ghost,
                              onPressed: _isGenerating ? null : _handleRestoreBackup,
                            ),
                          ],
                          const SizedBox(height: AppSpace.lg),
                          Text(
                            'Mã HTML sinh ra tự chứa 100% thuần native SVG vẽ tay, khớp khung thời gian và bảo vệ vùng phụ đề đáy.',
                            style: t.caption.copyWith(color: c.textMuted, height: 1.3),
                          ),

                          Divider(height: 32, color: c.border),

                          // ── KHỐI 2: IMPORT HTML HOẶC TƯ LIỆU NGOÀI (THỦ CÔNG) ──
                          Text(
                            'Import Tài Sản Ngoài (HTML / Media):',
                            style: t.bodyStrong.copyWith(color: c.text),
                          ),
                          const SizedBox(height: AppSpace.xs),
                          Text(
                            'Dán code HTML hoặc import file sinh từ ChatGPT/Claude/Gemini, hoặc gán ảnh/video minh họa có sẵn.',
                            style: t.label.copyWith(color: c.textMuted),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              AppButton(
                                label: _isGenerating ? 'Đang xử lý...' : 'Dán Code HTML',
                                icon: Icons.integration_instructions_outlined,
                                variant: AppButtonVariant.primary,
                                onPressed: _isGenerating ? null : _handlePasteHtmlCode,
                              ),
                              AppButton(
                                label: 'Chọn File HTML (.html)',
                                icon: Icons.file_open_outlined,
                                variant: AppButtonVariant.secondary,
                                onPressed: _isGenerating ? null : _handlePickHtml,
                              ),
                              AppButton(
                                label: 'Import Media',
                                icon: Icons.file_upload_outlined,
                                variant: AppButtonVariant.secondary,
                                onPressed: _isGenerating ? null : _handlePickAsset,
                              ),
                              if (hasAsset || b.scene['mode'] == 'authored')
                                AppButton(
                                  label: 'Khôi Phục Mặc Định',
                                  icon: Icons.undo_rounded,
                                  variant: AppButtonVariant.ghost,
                                  onPressed: _isGenerating ? null : _handleClearAsset,
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
