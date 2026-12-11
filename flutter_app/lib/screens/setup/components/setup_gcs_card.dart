import 'package:flutter/material.dart';
import '../../../core/gcp_connection_tester.dart';
import '../../../theme/app_palette.dart';
import '../../../theme/tokens.dart';
import '../../../widgets/app_kit.dart';
import '../../../widgets/settings_section_card.dart';

class SetupGcsCard extends StatelessWidget {
  final TextEditingController gcsKeyPathController;
  final TextEditingController bucketController;
  final TextEditingController prefixController;
  final List<String> availableBuckets;
  final List<String> availablePrefixes;
  final bool canListBuckets;
  final bool isTestingGcp;
  final bool isDiscoveringGcs;
  final GcpTestResult? gcpTestResult;
  final VoidCallback onPickGcsKeyFile;
  final void Function({bool showFeedback, bool showDialogResult}) onDiscoverGcs;
  final ValueChanged<String> onBucketSelected;
  final ValueChanged<String> onPrefixSelected;
  final VoidCallback onReloadSettings;
  final VoidCallback onSaveSettings;
  final bool isSaving;

  const SetupGcsCard({
    super.key,
    required this.gcsKeyPathController,
    required this.bucketController,
    required this.prefixController,
    required this.availableBuckets,
    required this.availablePrefixes,
    required this.canListBuckets,
    required this.isTestingGcp,
    required this.isDiscoveringGcs,
    required this.gcpTestResult,
    required this.onPickGcsKeyFile,
    required this.onDiscoverGcs,
    required this.onBucketSelected,
    required this.onPrefixSelected,
    required this.onReloadSettings,
    required this.onSaveSettings,
    required this.isSaving,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final isLoadingGcs = isTestingGcp || isDiscoveringGcs;

    return SettingsSectionCard(
      icon: Icons.cloud_sync_outlined,
      title: '3. Cấu hình Google Cloud Storage (gcp-key.json / gcs-key.json)',
      subtitle: 'Khi trỏ đến file Service Account JSON, hệ thống sẽ tự động quét danh sách Bucket và Base Prefix để bạn chọn nhanh.',
      padding: const EdgeInsets.all(AppSpace.lg),
      children: [
        // Key file picker row
            Row(
              children: [
                Expanded(
                  child: AppTextField(
                    controller: gcsKeyPathController,
                    isMonospace: true,
                    hint: 'resources/gcs-key.json',
                    onSubmitted: (val) {
                      if (val.trim().isNotEmpty) {
                        onDiscoverGcs(showFeedback: true);
                      }
                    },
                  ),
                ),
                const SizedBox(width: AppSpace.sm),
                AppButton.secondary(
                  label: 'Chọn file JSON',
                  icon: Icons.folder_open,
                  height: AppSize.form,
                  onPressed: onPickGcsKeyFile,
                ),
                const SizedBox(width: AppSpace.sm),
                AppButton.secondary(
                  label: isLoadingGcs ? 'Đang quét...' : 'Quét & Kiểm Tra GCS',
                  icon: Icons.network_check_rounded,
                  height: AppSize.form,
                  isLoading: isLoadingGcs,
                  onPressed: isLoadingGcs
                      ? null
                      : () => onDiscoverGcs(showFeedback: true, showDialogResult: true),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.md),

            // Row: Bucket Name & Base Prefix
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 3.1 Bucket Name (Editable Combobox)
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            'Tên GCS Bucket:',
                            style: t.label.copyWith(color: c.textSecondary),
                          ),
                          if (availableBuckets.isNotEmpty) ...[
                            const SizedBox(width: AppSpace.sm),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
                              decoration: BoxDecoration(
                                color: c.accent.tint(),
                                borderRadius: BorderRadius.circular(AppRadius.chip),
                              ),
                              child: Text(
                                '${availableBuckets.length} buckets',
                                style: t.caption.copyWith(color: c.accentText, fontWeight: FontWeight.w600),
                              ),
                            ),
                          ] else if (!canListBuckets) ...[
                            const SizedBox(width: AppSpace.sm),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
                              decoration: BoxDecoration(
                                color: c.warning.tint(),
                                borderRadius: BorderRadius.circular(AppRadius.chip),
                              ),
                              child: Text(
                                'Nhập tay bucket',
                                style: t.caption.copyWith(color: c.warning, fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: AppSpace.xs),
                      Row(
                        children: [
                          Expanded(
                            child: AppTextField(
                              controller: bucketController,
                              hint: 'ví dụ: my-video-bucket',
                              isMonospace: true,
                              onSubmitted: (val) {
                                if (val.trim().isNotEmpty && gcsKeyPathController.text.trim().isNotEmpty) {
                                  onDiscoverGcs(showFeedback: true);
                                }
                              },
                            ),
                          ),
                          if (availableBuckets.isNotEmpty) ...[
                            const SizedBox(width: AppSpace.xs),
                            PopupMenuButton<String>(
                              tooltip: 'Chọn từ danh sách Bucket trên GCP',
                              icon: Icon(Icons.arrow_drop_down_circle_outlined, size: 20, color: c.accentText),
                              onSelected: onBucketSelected,
                              itemBuilder: (ctx) => availableBuckets
                                  .map((b) => PopupMenuItem(
                                        value: b,
                                        child: Text(b, style: t.mono()),
                                      ))
                                  .toList(),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpace.md),

                // 3.2 Base Prefix (Editable Combobox)
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            'Prefix Thư Mục Gốc (Base Prefix):',
                            style: t.label.copyWith(color: c.textSecondary),
                          ),
                          if (availablePrefixes.isNotEmpty) ...[
                            const SizedBox(width: AppSpace.sm),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
                              decoration: BoxDecoration(
                                color: c.success.tint(),
                                borderRadius: BorderRadius.circular(AppRadius.chip),
                              ),
                              child: Text(
                                '${availablePrefixes.length} folders',
                                style: t.caption.copyWith(color: c.success, fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: AppSpace.xs),
                      Row(
                        children: [
                          Expanded(
                            child: AppTextField(
                              controller: prefixController,
                              hint: 'ví dụ: videos/ (để trống nếu ở thư mục gốc)',
                              isMonospace: true,
                            ),
                          ),
                          if (availablePrefixes.isNotEmpty) ...[
                            const SizedBox(width: AppSpace.xs),
                            PopupMenuButton<String>(
                              tooltip: 'Chọn từ các thư mục có sẵn trong Bucket',
                              icon: Icon(Icons.folder_shared_outlined, size: 20, color: c.success),
                              onSelected: onPrefixSelected,
                              itemBuilder: (ctx) => availablePrefixes
                                  .map((p) => PopupMenuItem(
                                        value: p,
                                        child: Text(p, style: t.mono()),
                                      ))
                                  .toList(),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (gcpTestResult != null) ...[
              const SizedBox(height: AppSpace.md),
              Container(
                padding: const EdgeInsets.all(AppSpace.md),
                decoration: BoxDecoration(
                  color: gcpTestResult!.success ? c.success.tint() : c.danger.tint(),
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  border: Border.all(
                    color: (gcpTestResult!.success ? c.success : c.danger).tint(0.28),
                    width: 1,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      gcpTestResult!.success ? Icons.check_circle_outline : Icons.error_outline,
                      color: gcpTestResult!.success ? c.success : c.danger,
                      size: 16,
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: Text(
                        gcpTestResult!.success
                            ? '✅ Hợp lệ! Project: ${gcpTestResult!.projectId} | ${gcpTestResult!.clientEmail}'
                            : '❌ ${gcpTestResult!.message}',
                        style: t.bodyStrong.copyWith(
                          color: gcpTestResult!.success ? c.success : c.danger,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: AppSpace.lg),

            // Action Buttons
            Row(
              children: [
                AppButton.secondary(
                  label: 'Quét lại từ đĩa',
                  icon: Icons.refresh,
                  height: AppSize.form,
                  onPressed: onReloadSettings,
                ),
                const Spacer(),
                AppButton.primary(
                  label: isSaving ? 'Đang lưu...' : 'Lưu Cấu Hình & Áp Dụng Toàn Hệ Thống',
                  icon: isSaving ? Icons.sync : Icons.save_outlined,
                  height: AppSize.form,
                  isLoading: isSaving,
                  onPressed: isSaving ? null : onSaveSettings,
                ),
              ],
            ),
      ],
    );
  }
}
