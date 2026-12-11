import 'package:flutter/material.dart';
import '../../../models/media_link_info.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/app_kit.dart';
import '../../../widgets/internet_video_link_bar.dart';

/// URL input bar component: Link file selector and InternetVideoLinkBar (preview & download).
class DouyinUrlInputBar extends StatelessWidget {
  final TextEditingController filePathController;
  final ValueChanged<String> onFilePathSubmitted;
  final VoidCallback onPickLinkFile;
  final String targetDir;
  final void Function(MediaLinkInfo info)? onStreamPreviewReady;
  final void Function(MediaLinkInfo info)? onChannelVideosReady;
  final void Function(String localFilePath, String videoName)? onVideoDownloaded;
  final VoidCallback? onCleared;

  const DouyinUrlInputBar({
    super.key,
    required this.filePathController,
    required this.onFilePathSubmitted,
    required this.onPickLinkFile,
    required this.targetDir,
    this.onStreamPreviewReady,
    this.onChannelVideosReady,
    this.onVideoDownloaded,
    this.onCleared,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;

    return Column(
      children: [
        // 1. Input Link File Selector Bar (Direct Path Input for Batch Download)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: AppSpace.xs),
          decoration: BoxDecoration(
            color: c.inset,
            border: Border(bottom: BorderSide(color: c.border, width: 1)),
          ),
          child: Row(
            children: [
              Icon(Icons.description_outlined, size: 16, color: c.accentText),
              const SizedBox(width: AppSpace.sm),
              Text(
                'Đường dẫn file link (.txt):',
                style: t.body.copyWith(color: c.textSecondary, fontWeight: FontWeight.w500),
              ),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: AppTextField(
                  controller: filePathController,
                  height: AppSize.control,
                  hint: 'Dán hoặc nhập đường dẫn file .txt bất kỳ trong máy (ví dụ: /Users/.../links.txt hoặc C:\\...\\links.txt)',
                  onSubmitted: onFilePathSubmitted,
                  suffixIcon: filePathController.text.isNotEmpty
                      ? AppIconButton(
                          icon: Icons.clear_rounded,
                          size: 14,
                          color: c.textMuted,
                          tooltip: 'Xóa đường dẫn',
                          onPressed: () {
                            filePathController.clear();
                          },
                        )
                      : null,
                ),
              ),
              const SizedBox(width: AppSpace.sm),
              AppButton.primary(
                label: 'Chọn File',
                icon: Icons.folder_open_outlined,
                onPressed: onPickLinkFile,
              ),
            ],
          ),
        ),

        // 2. Internet Video Link Bar: Preview trực tiếp mọi nền tảng và Tải về src/
        InternetVideoLinkBar(
          targetDir: targetDir,
          onStreamPreviewReady: onStreamPreviewReady,
          onChannelVideosReady: onChannelVideosReady,
          onVideoDownloaded: onVideoDownloaded,
          onCleared: onCleared,
        ),
      ],
    );
  }
}
