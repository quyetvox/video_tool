import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import '../../../../core/python_bridge.dart';
import '../../../../theme/app_theme.dart';
import '../../../../widgets/app_kit.dart';
import '../models/movie_review_model.dart';

class ScenePickerDialog extends StatelessWidget {
  final List<SceneMeta> availableScenes;
  final String videoName;
  final String projectName;
  final String? workspacePath;
  final ValueChanged<SceneMeta> onSceneSelected;

  const ScenePickerDialog({
    super.key,
    required this.availableScenes,
    required this.videoName,
    required this.projectName,
    this.workspacePath,
    required this.onSceneSelected,
  });

  String get _resolvedWorkspacePath {
    if (workspacePath != null && workspacePath!.isNotEmpty) {
      return workspacePath!;
    }
    final root = PythonBridge.resolveRootDir();
    final safeName = p.withoutExtension(videoName).replaceAll(RegExp(r'[^\w\-]+'), '_');
    return p.join(root, 'resources', projectName, 'workspace', 'movie_review', safeName);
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
      child: Container(
        width: 750,
        height: 520,
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              children: [
                Icon(Icons.collections_outlined, size: 20, color: c.accentText),
                const SizedBox(width: AppSpace.sm),
                Text(
                  'Kho Cảnh Minh Họa Phim (Keyframes)',
                  style: t.title,
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xxs),
                  decoration: BoxDecoration(
                    color: c.surfaceRaised,
                    borderRadius: BorderRadius.circular(AppRadius.control),
                    border: Border.all(color: c.border, width: 1),
                  ),
                  child: Text(
                    'Tổng: ${availableScenes.length} cảnh',
                    style: t.label.copyWith(color: c.textSecondary),
                  ),
                ),
                const SizedBox(width: AppSpace.sm),
                AppIconButton(
                  icon: Icons.close_rounded,
                  size: 16,
                  color: c.textSecondary,
                  onPressed: () => Navigator.of(context).pop(),
                  tooltip: 'Đóng',
                ),
              ],
            ),
            const SizedBox(height: AppSpace.xs),
            Text(
              'Chọn phân cảnh bạn muốn gán làm B-roll minh họa cho câu thoại này:',
              style: t.body.copyWith(color: c.textSecondary),
            ),
            const SizedBox(height: AppSpace.lg),

            // Grid Keyframes
            Expanded(
              child: availableScenes.isEmpty
                  ? Center(
                      child: Text(
                        'Chưa có cảnh nào được quét. Hãy chạy Phân tích video trước.',
                        style: t.body.copyWith(color: c.textMuted),
                      ),
                    )
                  : GridView.builder(
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 4,
                        crossAxisSpacing: AppSpace.sm,
                        mainAxisSpacing: AppSpace.sm,
                        childAspectRatio: 1.35,
                      ),
                      itemCount: availableScenes.length,
                      itemBuilder: (context, index) {
                        final sc = availableScenes[index];
                        final imgFile = sc.resolveKeyframeFile(_resolvedWorkspacePath);

                        return InkWell(
                          onTap: () {
                            onSceneSelected(sc);
                            Navigator.of(context).pop();
                          },
                          borderRadius: BorderRadius.circular(AppRadius.control),
                          child: Container(
                            decoration: BoxDecoration(
                              color: c.surfaceRaised,
                              borderRadius: BorderRadius.circular(AppRadius.control),
                              border: Border.all(color: c.border, width: 1),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                if (imgFile.existsSync())
                                  Image.file(imgFile, fit: BoxFit.cover)
                                else
                                  Container(
                                    color: c.canvasBg,
                                    child: Center(
                                      child: Icon(Icons.image_not_supported_outlined, size: 20, color: c.textMuted),
                                    ),
                                  ),

                                // Timestamp Overlay Bottom
                                Positioned(
                                  left: 0,
                                  right: 0,
                                  bottom: 0,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs, vertical: AppSpace.xxs),
                                    color: c.canvasBg.withOpacity(0.78),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          sc.episode != null
                                              ? 'Tập ${sc.episode} • #${sc.sceneId}'
                                              : 'Scene #${sc.sceneId}',
                                          style: t.caption.copyWith(
                                            fontWeight: FontWeight.w600,
                                            color: Colors.white, // ui-exempt: text over dark video keyframe
                                          ),
                                        ),
                                        Text(
                                          '${sc.startSec.toStringAsFixed(1)}s - ${sc.endSec.toStringAsFixed(1)}s',
                                          style: t.mono(
                                            size: 10,
                                            color: Colors.white70, // ui-exempt: text over dark video keyframe
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
            const SizedBox(height: AppSpace.md),

            // Footer
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                AppButton.ghost(
                  label: 'Hủy bỏ',
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
