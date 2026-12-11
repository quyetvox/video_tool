import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../core/app_constants.dart';
import '../core/license_service.dart';
import '../models/license_info.dart';
import '../theme/app_palette.dart';
import '../theme/tokens.dart';
import 'app_kit.dart';

class LicenseDialog extends ConsumerStatefulWidget {
  const LicenseDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => const LicenseDialog(),
    );
  }

  @override
  ConsumerState<LicenseDialog> createState() => _LicenseDialogState();
}

class _LicenseDialogState extends ConsumerState<LicenseDialog> {
  final TextEditingController _keyController = TextEditingController();

  bool _isLoading = false;
  String? _errorMessage;
  String? _successMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(licenseInfoProvider.notifier).refresh();
    });
  }

  @override
  void dispose() {
    _keyController.dispose();
    super.dispose();
  }

  void _openBrowser(String url) {
    try {
      if (Platform.isMacOS) {
        Process.run('open', [url]);
      } else if (Platform.isWindows) {
        Process.run('cmd', ['/c', 'start', '', url]);
      } else if (Platform.isLinux) {
        Process.run('xdg-open', [url]);
      }
    } catch (_) {}
  }

  Future<void> _handleActivateKey() async {
    final key = _keyController.text.trim();
    if (key.isEmpty) {
      setState(() => _errorMessage = 'Vui lòng nhập mã khóa bản quyền');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _successMessage = null;
    });

    try {
      await ref.read(licenseInfoProvider.notifier).activate(key);
      setState(() {
        _successMessage = 'Kích hoạt bản quyền thành công!';
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _errorMessage = e.toString().replaceAll('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  Future<void> _handleDeactivate() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final c = ctx.colors;
        final t = ctx.text;
        return AlertDialog(
          backgroundColor: c.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.card),
            side: BorderSide(color: c.border, width: 1),
          ),
          title: Text('Xác nhận hủy kích hoạt', style: t.title.copyWith(color: c.text)),
          content: Text(
            'Bạn có chắc chắn muốn hủy kích hoạt bản quyền trên máy tính này?\n\n'
            'Slot thiết bị sẽ được giải phóng ngay lập tức trên Portal để bạn có thể kích hoạt trên máy khác.',
            style: t.body.copyWith(color: c.textSecondary),
          ),
          actions: [
            AppButton.ghost(
              label: 'Bỏ qua',
              height: AppSize.form,
              onPressed: () => Navigator.of(ctx).pop(false),
            ),
            const SizedBox(width: AppSpace.sm),
            AppButton.danger(
              label: 'Hủy kích hoạt',
              height: AppSize.form,
              onPressed: () => Navigator.of(ctx).pop(true),
            ),
          ],
        );
      },
    );

    if (confirm == true) {
      setState(() => _isLoading = true);
      await ref.read(licenseInfoProvider.notifier).deactivate();
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final license = ref.watch(licenseInfoProvider);
    final c = context.colors;
    final t = context.text;

    return Dialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: c.border, width: 1),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: AppSpace.xl, vertical: AppSpace.lg),
      child: SizedBox(
        width: 580,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 1. Header Dialog
            Container(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.lg,
                AppSpace.lg,
                AppSpace.md,
                AppSpace.md,
              ),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: c.border, width: 1)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: c.accent.tint(),
                      borderRadius: BorderRadius.circular(AppRadius.control),
                      border: Border.all(color: c.accent.tint(.28), width: 1),
                    ),
                    child: Icon(Icons.workspace_premium_outlined, color: c.accentText, size: 20),
                  ),
                  const SizedBox(width: AppSpace.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          license.isValid ? 'Thông Tin Bản Quyền' : 'Kích Hoạt Sub-Video AI',
                          style: t.heading.copyWith(color: c.text),
                        ),
                        const SizedBox(height: AppSpace.xxs),
                        Text(
                          license.isValid
                              ? 'Bản quyền phần mềm chính hãng đã kích hoạt trên máy này'
                              : 'Nhập Product Key để mở khóa đầy đủ tính năng',
                          style: t.body.copyWith(color: c.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  AppIconButton(
                    icon: Icons.close_rounded,
                    tooltip: 'Đóng',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),

            // 2. Nội dung Body
            Padding(
              padding: const EdgeInsets.all(AppSpace.lg),
              child: license.isValid
                  ? _buildActiveLicenseView(context, license)
                  : _buildUnlicensedView(context),
            ),
          ],
        ),
      ),
    );
  }

  /// Giao diện khi máy tính ĐÃ KÍCH HOẠT bản quyền hợp lệ
  Widget _buildActiveLicenseView(BuildContext context, LicenseInfo license) {
    final c = context.colors;
    final t = context.text;
    final dateFormat = DateFormat('dd/MM/yyyy HH:mm');
    final expireStr = license.expiresAt != null ? dateFormat.format(license.expiresAt!) : 'Không giới hạn';

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Thẻ Bản Quyền
        Container(
          padding: const EdgeInsets.all(AppSpace.lg),
          decoration: BoxDecoration(
            color: c.accent.tint(.08),
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(color: c.accent.tint(.28), width: 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(Icons.verified_outlined, color: c.accentText, size: 20),
                      const SizedBox(width: AppSpace.sm),
                      Text(
                        license.displayPlanName,
                        style: t.heading.copyWith(color: c.accentText),
                      ),
                    ],
                  ),
                  AppStatusBadge(
                    label: license.isTrial
                        ? 'Dùng thử (${license.daysRemaining} ngày)'
                        : 'Đang hoạt động',
                    type: license.isTrial ? AppStatusType.pending : AppStatusType.completed,
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.lg),

              // Thông tin chi tiết
              _buildInfoRow(
                context,
                'Mã khóa (Product Key):',
                license.maskedKey,
                onCopy: () {
                  if (license.licenseKey != null) {
                    Clipboard.setData(ClipboardData(text: license.licenseKey!));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Đã sao chép License Key vào clipboard')),
                    );
                  }
                },
              ),
              const SizedBox(height: AppSpace.sm),
              _buildInfoRow(context, 'Hạn sử dụng:', expireStr),
              const SizedBox(height: AppSpace.sm),
              _buildInfoRow(
                context,
                'Thiết bị kích hoạt:',
                license.machineName ?? LicenseService.getMachineName(),
              ),
              if (license.userEmail != null) ...[
                const SizedBox(height: AppSpace.sm),
                _buildInfoRow(context, 'Tài khoản liên kết:', license.userEmail!),
              ],
            ],
          ),
        ),

        const SizedBox(height: AppSpace.lg),

        // Các nút hành động
        Row(
          children: [
            AppButton.danger(
              icon: Icons.link_off_outlined,
              label: 'Hủy Kích Hoạt Máy Này',
              height: AppSize.form,
              onPressed: _isLoading ? null : _handleDeactivate,
            ),
            const Spacer(),
            AppButton.primary(
              icon: Icons.rocket_launch_outlined,
              label: 'Nâng Cấp Gói',
              height: AppSize.form,
              onPressed: () => _openBrowser(AppConstants.pricingUrl),
            ),
            const SizedBox(width: AppSpace.sm),
            AppButton.ghost(
              label: 'Đóng',
              height: AppSize.form,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ],
    );
  }

  /// Giao diện khi CHƯA KÍCH HOẠT hoặc HẾT HẠN (Chỉ nhập Product Key)
  Widget _buildUnlicensedView(BuildContext context) {
    final c = context.colors;
    final t = context.text;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_errorMessage != null)
          Container(
            padding: const EdgeInsets.all(AppSpace.md),
            margin: const EdgeInsets.only(bottom: AppSpace.md),
            decoration: BoxDecoration(
              color: c.danger.tint(),
              borderRadius: BorderRadius.circular(AppRadius.control),
              border: Border.all(color: c.danger.tint(.28), width: 1),
            ),
            child: Row(
              children: [
                Icon(Icons.error_outline, color: c.danger, size: 18),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: Text(
                    _errorMessage!,
                    style: t.body.copyWith(color: c.danger),
                  ),
                ),
              ],
            ),
          ),

        if (_successMessage != null)
          Container(
            padding: const EdgeInsets.all(AppSpace.md),
            margin: const EdgeInsets.only(bottom: AppSpace.md),
            decoration: BoxDecoration(
              color: c.success.tint(),
              borderRadius: BorderRadius.circular(AppRadius.control),
              border: Border.all(color: c.success.tint(.28), width: 1),
            ),
            child: Row(
              children: [
                Icon(Icons.check_circle_outline, color: c.success, size: 18),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: Text(
                    _successMessage!,
                    style: t.body.copyWith(color: c.success),
                  ),
                ),
              ],
            ),
          ),

        Text(
          'Nhập mã bản quyền gồm 20 ký tự (ví dụ: SUBVID-XXXX-XXXX-XXXX):',
          style: t.body.copyWith(color: c.text),
        ),
        const SizedBox(height: AppSpace.sm),
        AppTextField(
          controller: _keyController,
          isMonospace: true,
          hint: 'SUBVID-ABCD-1234-EF56',
          prefixIcon: Icon(Icons.vpn_key_outlined, color: c.accentText, size: 16),
          suffixIcon: AppIconButton(
            icon: Icons.content_paste_outlined,
            tooltip: 'Dán từ clipboard',
            onPressed: () async {
              final data = await Clipboard.getData('text/plain');
              if (data?.text != null && data!.text!.trim().isNotEmpty) {
                _keyController.text = data.text!.trim();
              }
            },
          ),
          onSubmitted: (_) => _handleActivateKey(),
        ),
        const SizedBox(height: AppSpace.lg),
        AppButton.primary(
          icon: Icons.check_circle_outline,
          label: _isLoading ? 'Đang kích hoạt...' : 'Kích Hoạt Bản Quyền',
          height: AppSize.form,
          isLoading: _isLoading,
          onPressed: _isLoading ? null : _handleActivateKey,
        ),
        const SizedBox(height: AppSpace.md),
        Center(
          child: AppButton.ghost(
            label: 'Chưa có mã bản quyền? Xem bảng giá hoặc đăng ký dùng thử ↗',
            onPressed: () => _openBrowser(AppConstants.pricingUrl),
          ),
        ),
      ],
    );
  }

  Widget _buildInfoRow(
    BuildContext context,
    String label,
    String value, {
    VoidCallback? onCopy,
  }) {
    final c = context.colors;
    final t = context.text;
    return Row(
      children: [
        SizedBox(
          width: 160,
          child: Text(
            label,
            style: t.body.copyWith(color: c.textSecondary),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: t.bodyStrong.copyWith(color: c.text),
          ),
        ),
        if (onCopy != null)
          AppIconButton(
            icon: Icons.copy_outlined,
            color: c.accentText,
            tooltip: 'Sao chép',
            onPressed: onCopy,
          ),
      ],
    );
  }
}
