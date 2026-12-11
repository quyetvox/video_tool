import 'dart:io';
import 'package:flutter/material.dart';
import '../../../core/ai_environment_service.dart';
import '../../../models/models_status.dart';
import '../../../theme/app_palette.dart';
import '../../../theme/tokens.dart';
import '../../../widgets/ai_setup_dialog.dart';
import '../../../widgets/app_kit.dart';
import '../../../widgets/settings_section_card.dart';

class SetupChecklistCard extends StatelessWidget {
  final ModelsStatus status;
  final bool isAiReady;
  final ValueChanged<bool> onAiReadyChanged;

  const SetupChecklistCard({
    super.key,
    required this.status,
    required this.isAiReady,
    required this.onAiReadyChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SettingsSectionCard(
      icon: Icons.fact_check_outlined,
      title: 'Kiểm Tra Trạng Thái Models Offline & Môi Trường',
      padding: const EdgeInsets.all(AppSpace.lg),
      children: [
        _buildCheckItem(context, 'Whisper ASR Model Weights', status.whisperFound),
        _buildCheckItem(context, 'Demucs Music / Voice Separator', status.demucsFound),
        _buildCheckItem(
          context,
          Platform.isMacOS
              ? 'Apple Vision OCR (macOS Native)'
              : 'RapidOCR Engine (ONNX Runtime)',
          status.paddleOcrFound,
        ),
        _buildCheckItem(context, 'Python Runtime (Base Engine)', status.pythonFound),
        const SizedBox(height: AppSpace.xs),
        const AppDivider(),
        const SizedBox(height: AppSpace.xs),
        _buildAiRuntimeCheckItem(context),
      ],
    );
  }

  Widget _buildCheckItem(BuildContext context, String title, bool isAvailable) {
    final c = context.colors;
    final t = context.text;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
      child: Row(
        children: [
          Icon(
            isAvailable ? Icons.check_circle_outline : Icons.cancel_outlined,
            color: isAvailable ? c.success : c.danger,
            size: 16,
          ),
          const SizedBox(width: AppSpace.sm),
          Expanded(child: Text(title, style: t.body.copyWith(color: c.text))),
          Text(
            isAvailable ? 'Sẵn sàng' : 'Chưa có',
            style: t.bodyStrong.copyWith(
              color: isAvailable ? c.success : c.danger,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAiRuntimeCheckItem(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
      child: Row(
        children: [
          Icon(
            isAiReady ? Icons.check_circle_outline : Icons.warning_amber_rounded,
            color: isAiReady ? c.success : c.warning,
            size: 16,
          ),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Gói AI Nâng Cao (Torch CPU, Demucs, Whisper)',
                  style: t.body.copyWith(fontWeight: FontWeight.w500, color: c.text),
                ),
                Text(
                  'Tải theo yêu cầu để giảm kích thước cài đặt ban đầu',
                  style: t.label.copyWith(color: c.textMuted),
                ),
              ],
            ),
          ),
          if (!isAiReady)
            AppButton.ai(
              icon: Icons.cloud_download_outlined,
              label: 'Cài đặt ngay',
              onPressed: () async {
                final ok = await AiSetupDialog.show(context);
                if (ok) {
                  final ready = await AiEnvironmentService.isAiReady();
                  onAiReadyChanged(ready);
                }
              },
            )
          else
            Text(
              'Sẵn sàng',
              style: t.bodyStrong.copyWith(color: c.success),
            ),
        ],
      ),
    );
  }
}
