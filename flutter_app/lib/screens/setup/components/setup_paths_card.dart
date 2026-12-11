import 'package:flutter/material.dart';
import '../../../theme/tokens.dart';
import '../../../widgets/app_kit.dart';
import '../../../widgets/settings_section_card.dart';

class SetupPathsCard extends StatelessWidget {
  final TextEditingController projectsDirController;
  final TextEditingController fontsDirController;
  final VoidCallback onPickProjectsDir;
  final VoidCallback onPickFontsDir;

  const SetupPathsCard({
    super.key,
    required this.projectsDirController,
    required this.fontsDirController,
    required this.onPickProjectsDir,
    required this.onPickFontsDir,
  });

  @override
  Widget build(BuildContext context) {
    return SettingsSectionCard(
      icon: Icons.folder_special_outlined,
      title: 'Đường Dẫn Tài Nguyên & Thư Mục Dự Án',
      padding: const EdgeInsets.all(AppSpace.lg),
      children: [
        // 1. Projects Directory
        AppInputGroup(
          label: '1. Thư mục Dự án Mặc định (projects_dir):',
          field: AppTextField(
            controller: projectsDirController,
            isMonospace: true,
            hint: '/path/to/Sub-Video/resources',
          ),
          button: AppButton.secondary(
            label: 'Chọn thư mục',
            icon: Icons.folder_open,
            height: AppSize.form,
            onPressed: onPickProjectsDir,
          ),
        ),
        const SizedBox(height: AppSpace.lg),

        // 2. Fonts Directory
        AppInputGroup(
          label: '2. Thư mục Chứa Font Chữ (.ttf, .otf):',
          field: AppTextField(
            controller: fontsDirController,
            isMonospace: true,
            hint: '/path/to/assets/fonts',
          ),
          button: AppButton.secondary(
            label: 'Chọn thư mục',
            icon: Icons.folder_open,
            height: AppSize.form,
            onPressed: onPickFontsDir,
          ),
        ),
      ],
    );
  }
}
