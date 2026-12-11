import 'dart:io';
import 'package:flutter/material.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/app_kit.dart';
import '../../../widgets/douyin_raw_modal.dart';
import '../../../widgets/tool_header_toolbar.dart';

/// Top Header 40px cho màn hình Douyin Downloader.
class DouyinHeaderBar extends StatelessWidget {
  final String? activeProject;
  final String? currentFilePath;
  final VoidCallback onReload;

  const DouyinHeaderBar({
    super.key,
    required this.activeProject,
    required this.currentFilePath,
    required this.onReload,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    return ToolHeaderToolbar(
      icon: Icon(Icons.cloud_download_outlined, color: c.accentText, size: 16),
      title: 'Tải Video Hàng Loạt',
      breadcrumb: 'assets/${activeProject ?? 'default'}/',
      actions: [
        AppButton.secondary(
          label: 'Sửa File Raw',
          icon: Icons.edit_note_outlined,
          onPressed: () {
            if (currentFilePath != null && File(currentFilePath!).existsSync()) {
              showDialog(
                context: context,
                builder: (ctx) => DouyinRawModal(filePath: currentFilePath!, onSaved: onReload),
              );
            } else {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('⚠️ Vui lòng nạp một file .txt hợp lệ trước khi sửa!')),
              );
            }
          },
        ),
        const SizedBox(width: AppSpace.sm),
        AppIconButton(
          icon: Icons.refresh_rounded,
          size: 16,
          color: c.textSecondary,
          tooltip: 'Tải lại danh sách từ file',
          onPressed: onReload,
        ),
      ],
    );
  }
}
