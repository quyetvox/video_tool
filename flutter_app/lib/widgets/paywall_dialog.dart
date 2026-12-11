import 'dart:io';
import 'package:flutter/material.dart';
import '../core/app_constants.dart';
import '../theme/app_palette.dart';
import '../theme/tokens.dart';
import 'app_kit.dart';

class PaywallDialog extends StatelessWidget {
  final String featureName;
  final String? featureDescription;

  const PaywallDialog({
    super.key,
    required this.featureName,
    this.featureDescription,
  });

  static Future<void> show(
    BuildContext context, {
    required String featureName,
    String? featureDescription,
  }) {
    return showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => PaywallDialog(
        featureName: featureName,
        featureDescription: featureDescription,
      ),
    );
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

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;

    return Dialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: c.border, width: 1),
      ),
      insetPadding: const EdgeInsets.all(AppSpace.lg),
      child: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 1. Header Banner
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.lg,
                vertical: AppSpace.lg,
              ),
              decoration: BoxDecoration(
                color: c.surfaceRaised,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(AppRadius.card),
                ),
                border: Border(
                  bottom: BorderSide(color: c.border, width: 1),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: c.accent.tint(),
                      borderRadius: BorderRadius.circular(AppRadius.control),
                      border: Border.all(color: c.accent.tint(.28), width: 1),
                    ),
                    child: Icon(
                      Icons.workspace_premium_outlined,
                      color: c.accentText,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: AppSpace.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              'Tính Năng Pro Studio',
                              style: t.title.copyWith(color: c.accentText),
                            ),
                            const SizedBox(width: AppSpace.sm),
                            const AppStatusBadge(
                              label: '299.000đ/năm',
                              type: AppStatusType.pending,
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpace.xs),
                        Text(
                          featureDescription ?? 'Nâng cấp để mở khóa toàn bộ sức mạnh xử lý video AI',
                          style: t.label.copyWith(color: c.textSecondary),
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

            // 2. Feature Box
            Padding(
              padding: const EdgeInsets.all(AppSpace.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(AppSpace.md),
                    decoration: BoxDecoration(
                      color: c.inset,
                      borderRadius: BorderRadius.circular(AppRadius.control),
                      border: Border.all(color: c.border, width: 1),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.lock_outline, color: c.accentText, size: 18),
                        const SizedBox(width: AppSpace.md),
                        Expanded(
                          child: RichText(
                            text: TextSpan(
                              style: t.body.copyWith(color: c.textSecondary),
                              children: [
                                const TextSpan(text: 'Tính năng '),
                                TextSpan(
                                  text: featureName,
                                  style: t.bodyStrong.copyWith(color: c.accentText),
                                ),
                                const TextSpan(
                                  text: ' chỉ áp dụng cho tài khoản ',
                                ),
                                TextSpan(
                                  text: 'Gói Pro Studio',
                                  style: t.bodyStrong.copyWith(color: c.text),
                                ),
                                const TextSpan(text: ' trở lên.'),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: AppSpace.lg),
                  Text(
                    'ĐẶC QUYỀN GÓI PRO STUDIO:',
                    style: t.caption.copyWith(
                      color: c.textMuted,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const SizedBox(height: AppSpace.md),

                  _buildBenefitRow(context, Icons.auto_awesome_outlined, 'Xử lý chuyên sâu video siêu dài 2 - 3 giờ (tự động phân đoạn)'),
                  const SizedBox(height: AppSpace.sm),
                  _buildBenefitRow(context, Icons.replay_circle_filled_outlined, 'Cơ chế Resume thông minh khôi phục tiến trình khi gián đoạn'),
                  const SizedBox(height: AppSpace.sm),
                  _buildBenefitRow(context, Icons.playlist_play_outlined, 'Tải & xử lý hàng loạt video tuần tự theo danh sách'),
                  const SizedBox(height: AppSpace.sm),
                  _buildBenefitRow(context, Icons.devices_outlined, 'Kích hoạt đồng thời 2 thiết bị độc lập (1 Mac + 1 PC)'),
                  const SizedBox(height: AppSpace.sm),
                  _buildBenefitRow(context, Icons.support_agent_outlined, 'Hỗ trợ kỹ thuật cấu hình trực tiếp qua Ultraview / AnyDesk'),

                  const SizedBox(height: AppSpace.xl),

                  // 3. Action Buttons
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      AppButton.ghost(
                        label: 'Để sau',
                        height: AppSize.form,
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                      const SizedBox(width: AppSpace.sm),
                      AppButton.primary(
                        icon: Icons.rocket_launch_outlined,
                        label: 'Nâng Cấp Pro Studio Ngay',
                        height: AppSize.form,
                        onPressed: () {
                          Navigator.of(context).pop();
                          _openBrowser(AppConstants.pricingUrl);
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBenefitRow(BuildContext context, IconData icon, String text) {
    final c = context.colors;
    final t = context.text;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: c.accentText, size: 14),
        const SizedBox(width: AppSpace.sm),
        Expanded(
          child: Text(
            text,
            style: t.body.copyWith(color: c.textSecondary),
          ),
        ),
      ],
    );
  }
}
