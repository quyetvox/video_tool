import 'package:flutter/material.dart';
import '../../../../theme/app_theme.dart';
import '../../../../models/video_file.dart';
import '../../../../widgets/app_kit.dart';
import '../controllers/movie_review_controller.dart';
import '../models/movie_review_model.dart';
import 'review_acts_structure_tab.dart';
import 'review_inpaint_and_logo_tab.dart';
import 'review_script_and_ai_tab.dart';
import 'review_subtitle_style_tab.dart';
import 'review_voice_audio_tab.dart';

class ReviewSidebarPanel extends StatefulWidget {
  final MovieReviewState state;
  final MovieReviewController controller;
  final String? activeProject;
  final List<VideoFile> videoFiles;
  final ValueChanged<int>? onTabChanged;

  const ReviewSidebarPanel({
    super.key,
    required this.state,
    required this.controller,
    this.activeProject,
    this.videoFiles = const [],
    this.onTabChanged,
  });

  @override
  State<ReviewSidebarPanel> createState() => _ReviewSidebarPanelState();
}

class _ReviewSidebarPanelState extends State<ReviewSidebarPanel> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  late TextEditingController _apiKeyController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) {
        widget.onTabChanged?.call(_tabController.index);
      }
    });
    _apiKeyController = TextEditingController(text: widget.state.apiKey);
  }

  @override
  void didUpdateWidget(covariant ReviewSidebarPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.state.apiKey != oldWidget.state.apiKey && widget.state.apiKey != _apiKeyController.text) {
      _apiKeyController.text = widget.state.apiKey;
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _apiKeyController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final state = widget.state;
    final controller = widget.controller;

    return Container(
      color: c.surface,
      child: Column(
        children: [
          // ── 1. SIDEBAR HEADER WITH PROJECT CHIP ──
          Container(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: AppSpace.sm),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: c.border, width: 1)),
            ),
            child: Row(
              children: [
                Icon(Icons.auto_stories_outlined, size: 16, color: c.accentText),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: Text(
                    'Cấu Hình Review Phim',
                    style: t.subtitle,
                  ),
                ),
                if (widget.activeProject != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xxs),
                    decoration: BoxDecoration(
                      color: c.accent.tint(),
                      borderRadius: BorderRadius.circular(AppRadius.chip),
                      border: Border.all(color: c.accent.tint(0.28), width: 1),
                    ),
                    child: Text(
                      widget.activeProject!,
                      style: t.caption.copyWith(fontWeight: FontWeight.w600, color: c.accentText),
                    ),
                  ),
              ],
            ),
          ),

          // ── 2. TABBAR HEADER (5 TABS) ──
          Container(
            height: AppSize.form,
            decoration: BoxDecoration(
              color: c.surfaceRaised,
              border: Border(bottom: BorderSide(color: c.border, width: 1)),
            ),
            child: TabBar(
              controller: _tabController,
              indicatorColor: c.accent,
              indicatorWeight: 2,
              labelColor: c.text,
              unselectedLabelColor: c.textSecondary,
              labelStyle: t.caption.copyWith(fontWeight: FontWeight.w600),
              unselectedLabelStyle: t.caption,
              labelPadding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
              onTap: (index) => widget.onTabChanged?.call(index),
              tabs: const [
                Tab(
                  iconMargin: EdgeInsets.zero,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.movie_creation_outlined, size: 12),
                      SizedBox(width: 3),
                      Text('Kịch Bản'),
                    ],
                  ),
                ),
                Tab(
                  iconMargin: EdgeInsets.zero,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.view_timeline_outlined, size: 12),
                      SizedBox(width: 3),
                      Text('Bố Cục'),
                    ],
                  ),
                ),
                Tab(
                  iconMargin: EdgeInsets.zero,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.subtitles_outlined, size: 12),
                      SizedBox(width: 3),
                      Text('Kiểu Sub'),
                    ],
                  ),
                ),
                Tab(
                  iconMargin: EdgeInsets.zero,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.brush_outlined, size: 12),
                      SizedBox(width: 3),
                      Text('Xóa Sub'),
                    ],
                  ),
                ),
                Tab(
                  iconMargin: EdgeInsets.zero,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.record_voice_over_outlined, size: 12),
                      SizedBox(width: 3),
                      Text('Âm Thanh'),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // ── 3. TABBARVIEW BODY (5 TABS) ──
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                // Tab 1: Kịch bản, Phim nguồn & AI
                ReviewScriptAndAiTab(
                  state: state,
                  controller: controller,
                  activeProject: widget.activeProject,
                  videoFiles: widget.videoFiles,
                  apiKeyController: _apiKeyController,
                ),

                // Tab 2: Bố cục hồi & Tỷ lệ % (Hook, Story, Review, Outro)
                ReviewActsStructureTab(
                  state: state,
                  controller: controller,
                ),

                // Tab 3: Kiểu dáng phụ đề ASS (Sub Chính & Sub Phụ & SubBox)
                ReviewSubtitleStyleTab(
                  state: state,
                  controller: controller,
                ),

                // Tab 4: Xóa sub cũ (Inpaint Engine, Box Color) & Logo Watermark
                ReviewInpaintAndLogoTab(
                  state: state,
                  controller: controller,
                ),

                // Tab 5: Giọng đọc AI, Tốc độ, Ducking & 3 Luồng Âm Lượng
                ReviewVoiceAudioTab(
                  state: state,
                  controller: controller,
                ),
              ],
            ),
          ),

          // ── 4. BOTTOM ACTION BUTTONS (CỐ ĐỊNH Ở CHÂN) ──
          Container(
            padding: const EdgeInsets.all(AppSpace.md),
            decoration: BoxDecoration(
              color: c.surfaceRaised,
              border: Border(top: BorderSide(color: c.border, width: 1)),
            ),
            child: Column(
              children: [
                if (state.hasCachedData) ...[
                  AppButton.primary(
                    width: double.infinity,
                    height: AppSize.form,
                    icon: Icons.movie_filter_outlined,
                    label: '🎬 DỰNG & XUẤT VIDEO NGAY',
                    isLoading: state.isRendering,
                    onPressed: state.isRendering ? null : () => controller.startRender(),
                  ),
                  const SizedBox(height: AppSpace.sm),
                  AppButton.secondary(
                    width: double.infinity,
                    height: AppSize.control,
                    icon: Icons.refresh_rounded,
                    label: 'Phân tích lại từ đầu (Gọi lại AI)',
                    isLoading: state.isAnalyzing,
                    onPressed: state.isAnalyzing ? null : () => controller.startAnalysis(),
                  ),
                ] else ...[
                  AppButton.primary(
                    width: double.infinity,
                    height: AppSize.form,
                    icon: Icons.rocket_launch_outlined,
                    label: '🚀 PHÂN TÍCH & TẠO KỊCH BẢN',
                    isLoading: state.isAnalyzing,
                    onPressed: state.videoPath == null || state.isAnalyzing
                        ? null
                        : () => controller.startAnalysis(),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
