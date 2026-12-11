import 'package:flutter/material.dart';
import '../../../theme/app_palette.dart';
import '../../../widgets/app_kit.dart';
import '../../../widgets/settings_section_card.dart';

class SetupEngineStatusCard extends StatelessWidget {
  const SetupEngineStatusCard({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    return SettingsSectionCard(
      icon: Icons.psychology_outlined,
      title: 'AI Core Engine (Whisper / Demucs / EdgeTTS)',
      trailing: const AppStatusBadge(
        label: 'Đang Kích Hoạt',
        type: AppStatusType.completed,
      ),
      children: [
        Text(
          'Sử dụng Sidecar Python Daemon hiệu năng cao nhúng sẵn (Local offline, không cần cài đặt thêm).',
          style: t.label.copyWith(color: c.textSecondary),
        ),
      ],
    );
  }
}
