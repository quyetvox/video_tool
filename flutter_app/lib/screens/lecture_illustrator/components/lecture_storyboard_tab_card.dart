import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../../../../theme/app_theme.dart';
import '../../../../widgets/app_kit.dart';
import '../controllers/lecture_illustrator_controller.dart';
import '../models/lecture_illustrator_model.dart';
import 'lecture_batch_storyboard_card.dart';

class LectureStoryboardTabCard extends StatelessWidget {
  final LectureIllustratorState state;
  final LectureIllustratorController controller;

  const LectureStoryboardTabCard({
    super.key,
    required this.state,
    required this.controller,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final hasVideo = state.videoPath != null && state.videoPath!.isNotEmpty;
    final isProcessing = state.isAnalyzing || state.isRendering;

    return Container(
      color: c.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── HEADER THANH CÔNG CỤ STORYBOARD ──
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: c.inset,
              border: Border(bottom: BorderSide(color: c.border, width: 1)),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  if (state.batches.isNotEmpty) ...[
                    Tooltip(
                      message: state.selectedBatchIds.length == state.batches.length
                          ? 'Bỏ chọn tất cả'
                          : 'Chọn tất cả phân cảnh',
                      child: InkWell(
                        onTap: () {
                          final isAll = state.selectedBatchIds.length == state.batches.length;
                          controller.selectAllBatches(!isAll);
                        },
                        borderRadius: BorderRadius.circular(4),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                          child: Icon(
                            state.selectedBatchIds.length == state.batches.length
                                ? Icons.check_box_rounded
                                : (state.selectedBatchIds.isNotEmpty
                                    ? Icons.indeterminate_check_box_rounded
                                    : Icons.check_box_outline_blank_rounded),
                            size: 16,
                            color: state.selectedBatchIds.isNotEmpty ? c.accentText : c.textMuted,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  Icon(Icons.dashboard_outlined, size: 15, color: c.accentText),
                  const SizedBox(width: AppSpace.sm),
                  Text(
                    'Kịch Bản Phân Đoạn & Prompt Pack (${state.batches.length})',
                    style: t.bodyStrong.copyWith(color: c.text),
                  ),
                  const SizedBox(width: 14),
                  if (hasVideo) ...[
                    AppButton(
                      label: '+ Thêm Phân Cảnh',
                      icon: Icons.add_rounded,
                      variant: AppButtonVariant.secondary,
                      onPressed: isProcessing ? null : () => _showAddBatchDialog(context),
                    ),
                    const SizedBox(width: 8),
                  ],
                  if (hasVideo && state.batches.isNotEmpty) ...[
                    Tooltip(
                      message: 'Nhập thư mục file HTML và tự động phân bổ theo tên file',
                      child: AppButton(
                        label: 'Import Folder HTML',
                        icon: Icons.folder_open_rounded,
                        variant: AppButtonVariant.secondary,
                        onPressed: isProcessing ? null : () => _handleImportHtmlFolder(context),
                      ),
                    ),
                    const SizedBox(width: 8),
                    AppButton(
                      label: 'Copy kịch bản',
                      icon: Icons.copy_all_rounded,
                      variant: AppButtonVariant.secondary,
                      onPressed: isProcessing ? null : () => _handleCopyAllBatches(context),
                    ),
                    const SizedBox(width: 8),
                  ],
                  if (hasVideo)
                    AppButton(
                      label: isProcessing ? 'Đang chạy...' : 'Phân tích lại',
                      icon: Icons.refresh_rounded,
                      variant: AppButtonVariant.secondary,
                      onPressed: isProcessing ? null : () => showConfirmAndReanalyze(context, controller, hasExistingBatches: state.batches.isNotEmpty),
                    ),
                ],
              ),
            ),
          ),

          // ── ACTION BAR KHI CÓ BATCH ĐƯỢC CHỌN ──
          if (state.selectedBatchIds.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: AppSpace.sm),
              decoration: BoxDecoration(
                color: c.accent.tint(),
                border: Border(bottom: BorderSide(color: c.accent.tint(0.28), width: 1.0)),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xxs),
                    decoration: BoxDecoration(
                      color: c.accent.tint(0.2),
                      borderRadius: BorderRadius.circular(AppRadius.chip),
                    ),
                    child: Text(
                      'Đã chọn: ${state.selectedBatchIds.length}/${state.batches.length}',
                      style: t.label.copyWith(fontWeight: FontWeight.w600, color: c.accentText),
                    ),
                  ),
                  const SizedBox(width: 10),
                  AppButton.primary(
                    label: state.isBatchReauthoring
                        ? 'Đang tái tạo (${(state.batchReauthorProgress * 100).toInt()}%)...'
                        : 'Tái tạo đã chọn (${state.selectedBatchIds.length})',
                    icon: Icons.auto_awesome,
                    isLoading: state.isBatchReauthoring,
                    onPressed: (isProcessing || state.isBatchReauthoring)
                        ? null
                        : () => controller.reauthorSelectedBatches(),
                  ),
                  const SizedBox(width: 8),
                  AppButton(
                    label: 'Xóa đã chọn',
                    icon: Icons.delete_outline_rounded,
                    variant: AppButtonVariant.danger,
                    onPressed: (isProcessing || state.isBatchReauthoring)
                        ? null
                        : () => _confirmDeleteSelected(context),
                  ),
                  const Spacer(),
                  IconButton(
                    iconSize: 16,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    tooltip: 'Bỏ chọn tất cả',
                    icon: Icon(Icons.close_rounded, color: c.textMuted),
                    onPressed: () => controller.selectAllBatches(false),
                  ),
                ],
              ),
            ),

          // ── DANH SÁCH CÁC THẺ PHÂN ĐOÀN HOẶC TRẠNG THÁI RỖNG ──
          Expanded(
            child: state.batches.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.psychology_alt_outlined, size: 48, color: c.textMuted),
                          const SizedBox(height: 12),
                          Text(
                            'Chưa có dữ liệu phân đoạn bài giảng',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: c.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Bấm nút bên dưới để AI tự động trích xuất ý đồ sư phạm, dựng storyboard và tạo prompt animation.',
                            style: TextStyle(fontSize: 11, color: c.textMuted, height: 1.4),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 16),
                          AppButton.primary(
                            label: isProcessing ? 'Đang phân tích...' : 'Phân Tích Bài Giảng (AI)',
                            icon: Icons.auto_awesome,
                            onPressed: (hasVideo && !isProcessing)
                                ? () => controller.startAnalysis()
                                : null,
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: state.batches.length,
                    itemBuilder: (context, idx) {
                      final batch = state.batches[idx];
                      return LectureBatchStoryboardCard(
                        batch: batch,
                        index: idx + 1,
                        totalBatches: state.batches.length,
                        isSelected: state.selectedBatchId == batch.id,
                        onSelect: () => controller.selectBatch(batch.id),
                        controller: controller,
                        targetLang: state.config.targetLang,
                        isLastBatch: idx == state.batches.length - 1,
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  void _handleCopyAllBatches(BuildContext context) {
    if (state.batches.isEmpty) return;
    final text = controller.generateAllBatchesInputData();
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('📋 Đã sao chép kịch bản của ${state.batches.length} phân đoạn vào Clipboard!'),
        backgroundColor: context.colors.success,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  /// Hiển thị Confirm Dialog và thực hiện xóa toàn bộ cache rồi phân tích lại
  static Future<void> showConfirmAndReanalyze(
    BuildContext context,
    LectureIllustratorController controller, {
    required bool hasExistingBatches,
  }) async {
    if (!hasExistingBatches) {
      await controller.startAnalysis();
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) {
        final c = dialogCtx.colors;
        final t = dialogCtx.text;
        return AlertDialog(
          backgroundColor: c.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.card)),
          title: Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: c.warning, size: 22),
              const SizedBox(width: AppSpace.sm),
              Text(
                'Xác nhận phân tích lại',
                style: t.title.copyWith(color: c.text),
              ),
            ],
          ),
          content: Text(
            'Hành động này sẽ xóa toàn bộ cache cũ (ASR, kịch bản, metadata và toàn bộ các scene đã tạo) và phân tích lại từ đầu cũng như sinh lại toàn bộ các scene mới.\n\nBạn có chắc chắn muốn tiếp tục không?',
            style: t.body.copyWith(color: c.textSecondary, height: 1.4),
          ),
          actions: [
            AppButton(
              label: 'Hủy',
              variant: AppButtonVariant.ghost,
              onPressed: () => Navigator.of(dialogCtx).pop(false),
            ),
            AppButton(
              label: 'Xóa Cache & Phân Tích Lại',
              icon: Icons.refresh_rounded,
              variant: AppButtonVariant.primary,
              onPressed: () => Navigator.of(dialogCtx).pop(true),
            ),
          ],
        );
      },
    );

    if (confirmed == true) {
      await controller.reanalyzeWithCleanCache();
    }
  }

  void _showAddBatchDialog(BuildContext context) {
    final textController = TextEditingController();
    int? selectedIndex = state.batches.length;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final c = ctx.colors;
          final t = ctx.text;
          return AlertDialog(
            backgroundColor: c.surface,
            title: Row(
              children: [
                Icon(Icons.add_circle_outline_rounded, color: c.accentText, size: 20),
                const SizedBox(width: AppSpace.sm),
                Text('Thêm Phân Cảnh Bài Giảng Mới', style: t.title.copyWith(color: c.text)),
              ],
            ),
            content: SizedBox(
              width: 540,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Nội dung kịch bản / câu thoại mới:',
                    style: t.label.copyWith(color: c.textSecondary),
                  ),
                  const SizedBox(height: AppSpace.xs),
                  AppTextField(
                    controller: textController,
                    maxLines: 4,
                    autofocus: true,
                    hint: 'Nhập nội dung thoại bài giảng tại đây (hệ thống sẽ tự động gọi giọng đọc TTS và đo thời lượng chuẩn xác)...',
                  ),
                  const SizedBox(height: AppSpace.md),
                  Row(
                    children: [
                      Text('Vị trí chèn:', style: t.label.copyWith(color: c.textSecondary)),
                      const SizedBox(width: AppSpace.md),
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          value: selectedIndex,
                          isDense: true,
                          decoration: InputDecoration(
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.control)),
                            contentPadding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.sm),
                          ),
                          items: [
                            DropdownMenuItem<int>(
                              value: state.batches.length,
                              child: Text('Chèn vào cuối bài giảng', style: t.body),
                            ),
                            for (int i = 0; i < state.batches.length; i++)
                              DropdownMenuItem<int>(
                                value: i,
                                child: Text('Chèn trước Cảnh ${i + 1} (${state.batches[i].id})', style: t.body),
                              ),
                          ],
                          onChanged: (val) => setDlgState(() => selectedIndex = val),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            actions: [
              AppButton.ghost(
                label: 'Hủy',
                onPressed: () => Navigator.pop(ctx),
              ),
              AppButton.primary(
                label: 'Tạo Phân Cảnh (TTS & Timeline)',
                icon: Icons.check_rounded,
                onPressed: () {
                  final text = textController.text.trim();
                  if (text.isEmpty) return;
                  Navigator.pop(ctx);
                  controller.addNewBatch(text: text, insertIndex: selectedIndex);
                },
              ),
            ],
          );
        },
      ),
    );
  }

  void _confirmDeleteSelected(BuildContext context) {
    final count = state.selectedBatchIds.length;
    showDialog(
      context: context,
      builder: (ctx) {
        final c = ctx.colors;
        final t = ctx.text;
        return AlertDialog(
          backgroundColor: c.surface,
          title: Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: c.danger, size: 20),
              const SizedBox(width: AppSpace.sm),
              Text('Xác Nhận Xóa Phân Cảnh', style: t.title.copyWith(color: c.text)),
            ],
          ),
          content: Text(
            'Bạn có chắc chắn muốn xóa $count phân cảnh đã chọn? Toàn bộ mốc thời gian của các phân cảnh kế tiếp sẽ được tự động dồn lại liền mạch.',
            style: t.body.copyWith(color: c.textSecondary),
          ),
          actions: [
            AppButton.ghost(
              label: 'Hủy',
              onPressed: () => Navigator.pop(ctx),
            ),
            AppButton(
              label: 'Xóa $count Phân Cảnh',
              icon: Icons.delete_rounded,
              variant: AppButtonVariant.danger,
              onPressed: () {
                Navigator.pop(ctx);
                controller.deleteSelectedBatches();
              },
            ),
          ],
        );
      },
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

  Future<void> _handleImportHtmlFolder(BuildContext context) async {
    final initialDir = await _resolveDownloadsDirectory();
    final selectedDir = await FilePicker.platform.getDirectoryPath(
      dialogTitle: 'Chọn thư mục chứa các file HTML phân cảnh',
      initialDirectory: initialDir,
    );

    if (selectedDir != null && context.mounted) {
      final res = await controller.importFolderHtml(folderPath: selectedDir);
      if (context.mounted) {
        final bool success = res['success'] == true;
        final int matched = res['totalMatched'] ?? 0;
        final lastErr = res['error']?.toString() ?? controller.currentState.lastError;

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              success
                  ? '✨ Đã nạp thành công $matched file HTML vào các phân cảnh tương ứng!'
                  : (lastErr != null && lastErr.isNotEmpty
                      ? '❌ $lastErr'
                      : '❌ Lỗi khi nạp thư mục HTML.'),
            ),
            backgroundColor: success ? context.colors.success : context.colors.danger,
            duration: Duration(seconds: success ? 4 : 5),
          ),
        );
      }
    }
  }
}
