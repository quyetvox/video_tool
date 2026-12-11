import 'package:flutter/material.dart';
import '../../../theme/app_palette.dart';
import '../../../theme/tokens.dart';

class ConfigCategoryItem {
  final String id;
  final String title;
  final IconData icon;

  const ConfigCategoryItem({required this.id, required this.title, required this.icon});
}

/// Left category navigation sidebar for ConfigEditorScreen.
class ConfigCategorySidebar extends StatelessWidget {
  final String selectedCategory;
  final ValueChanged<String> onCategorySelected;

  static const categories = [
    ConfigCategoryItem(id: 'all', title: 'Tất Cả Cấu Hình', icon: Icons.grid_view_rounded),
    ConfigCategoryItem(id: 'app', title: 'Thiết Bị & Ngôn Ngữ', icon: Icons.devices_outlined),
    ConfigCategoryItem(id: 'ai', title: 'Dịch Thuật AI', icon: Icons.translate_rounded),
    ConfigCategoryItem(id: 'inpaint', title: 'Xóa Sub Cũ & Hộp Nền', icon: Icons.brush_outlined),
    ConfigCategoryItem(id: 'subtitles', title: 'Phụ Đề & Font Chữ', icon: Icons.subtitles_outlined),
    ConfigCategoryItem(id: 'voice', title: 'Giọng Đọc TTS & Âm Lượng', icon: Icons.record_voice_over_outlined),
    ConfigCategoryItem(id: 'watermark', title: 'Watermark & Logo', icon: Icons.branding_watermark_outlined),
    ConfigCategoryItem(id: 'hardware', title: 'Đa Luồng & Phần Cứng', icon: Icons.memory_outlined),
    ConfigCategoryItem(id: 'storage', title: 'Cloud Storage (GCS)', icon: Icons.cloud_outlined),
  ];

  const ConfigCategorySidebar({
    super.key,
    required this.selectedCategory,
    required this.onCategorySelected,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(right: BorderSide(color: c.border, width: 1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: AppSpace.md),
            child: Text(
              'DANH MỤC CẤU HÌNH',
              style: t.caption.copyWith(
                color: c.textMuted,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.6,
              ),
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
              itemCount: categories.length,
              separatorBuilder: (_, __) => const SizedBox(height: AppSpace.xxs),
              itemBuilder: (context, idx) {
                final cat = categories[idx];
                final isSelected = selectedCategory == cat.id;

                return InkWell(
                  onTap: () => onCategorySelected(cat.id),
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: AppSpace.sm),
                    decoration: BoxDecoration(
                      color: isSelected ? c.surfaceRaised : Colors.transparent,
                      borderRadius: BorderRadius.circular(AppRadius.control),
                      border: Border.all(
                        color: isSelected ? c.accent.tint(0.28) : Colors.transparent,
                        width: 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          cat.icon,
                          size: 16,
                          color: isSelected ? c.accentText : c.textSecondary,
                        ),
                        const SizedBox(width: AppSpace.sm),
                        Expanded(
                          child: Text(
                            cat.title,
                            style: (isSelected ? t.bodyStrong : t.body).copyWith(
                              color: isSelected ? c.text : c.textSecondary,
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
        ],
      ),
    );
  }
}
