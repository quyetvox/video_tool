import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/library_filter_state.dart';
import '../core/providers.dart';
import '../screens/cloud_storage/cloud_storage_screen.dart';
import '../screens/config_editor/config_editor_screen.dart';
import '../screens/douyin_downloader/douyin_downloader_screen.dart';
import '../screens/html_to_video/html_to_video_screen.dart';
import '../screens/lecture_illustrator/lecture_illustrator_screen.dart';
import '../screens/movie_review/movie_review_screen.dart';
import '../screens/setup/setup_screen.dart';
import '../screens/tts_studio/tts_studio_screen.dart';
import '../screens/video_editor/video_editor_screen.dart';
import '../screens/video_studio/video_studio_screen.dart';
import '../screens/vlog_story/vlog_story_screen.dart';
import '../screens/voice_training/voice_training_screen.dart';
import '../theme/app_palette.dart';
import '../theme/tokens.dart';
import '../widgets/log_console_widget.dart';
import 'app_rail.dart';
import 'nav_panel.dart';
import 'top_header.dart';

class MainLayout extends ConsumerStatefulWidget {
  const MainLayout({super.key});

  @override
  ConsumerState<MainLayout> createState() => _MainLayoutState();
}

class _MainLayoutState extends ConsumerState<MainLayout> {
  int _selectedNavIndex = 0;
  bool _isNavExpanded = false;

  Future<void> _handleGlobalSave() async {
    await ref.read(configProvider.notifier).save();
    if (!mounted) return;
    final c = context.colors;
    final t = context.text;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '✓ Đã lưu cấu hình (config.yaml)',
          style: t.bodyStrong.copyWith(color: c.onAccent),
        ),
        backgroundColor: c.success,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final activeFilter = ref.watch(libraryFilterProvider);
    final isFocusMode = ref.watch(appFocusModeProvider);

    final double navWidth =
        isFocusMode ? 0 : (_isNavExpanded ? AppSize.nav : AppSize.rail);

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyS, meta: true): _handleGlobalSave,
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): _handleGlobalSave,
      },
      child: Scaffold(
      backgroundColor: c.bg,
      body: Focus(
        autofocus: true,
        onKeyEvent: (node, event) {
          if (event is KeyDownEvent &&
              event.logicalKey == LogicalKeyboardKey.escape) {
            if (ref.read(appFocusModeProvider)) {
              ref.read(appFocusModeProvider.notifier).state = false;
              return KeyEventResult.handled;
            }
          }
          return KeyEventResult.ignored;
        },
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AnimatedContainer(
              duration: AppMotion.panel,
              curve: Curves.easeOutCubic,
              width: navWidth,
              child: isFocusMode
                  ? const SizedBox.shrink()
                  : ClipRect(
                      child: _isNavExpanded
                          ? NavPanel(
                              selectedNavIndex: _selectedNavIndex,
                              onSelectNav: (idx) =>
                                  setState(() => _selectedNavIndex = idx),
                            )
                          : AppRail(
                              selectedNavIndex: _selectedNavIndex,
                              onSelectNav: (idx) =>
                                  setState(() => _selectedNavIndex = idx),
                            ),
                    ),
            ),
            Expanded(
              child: Column(
                children: [
                  TopHeader(
                    selectedNavIndex: _selectedNavIndex,
                    onSelectNav: (idx) =>
                        setState(() => _selectedNavIndex = idx),
                    onToggleSidebar: () =>
                        setState(() => _isNavExpanded = !_isNavExpanded),
                    isSidebarCollapsed: isFocusMode || !_isNavExpanded,
                  ),
                  Expanded(
                    child: IndexedStack(
                      index: _selectedNavIndex,
                      children: [
                        // 0: Video Editor Screen
                        VideoEditorScreen(libraryFilter: activeFilter.id),
                        // 1: Ghép & Cắt Studio Screen
                        const VideoStudioScreen(),
                        // 2: Tải Video Screen
                        const DouyinDownloaderScreen(),
                        // 3: Cloud GCS Screen
                        const CloudStorageScreen(),
                        // 4: Cấu hình YAML Screen
                        const ConfigEditorScreen(),
                        // 5: Process Logs Screen
                        Scaffold(
                          backgroundColor: c.bg,
                          body: const LogConsoleWidget(),
                        ),
                        // 6: Cài Đặt (Setup & Paths) Screen
                        const SetupScreen(),
                        // 7: AI Review Phim Screen
                        const MovieReviewScreen(),
                        // 8: AI Kể Chuyện Vlog Screen
                        const VlogStoryScreen(),
                        // 9: AI Minh Họa Bài Giảng Screen
                        const LectureIllustratorScreen(),
                        // 10: TTS Studio (Tạo Giọng Đọc) Screen
                        TtsStudioScreen(
                          onNavigateTab: (idx) =>
                              setState(() => _selectedNavIndex = idx),
                        ),
                        // 11: HTML sang Video Studio Screen
                        HtmlToVideoScreen(
                          onNavigateTab: (idx) =>
                              setState(() => _selectedNavIndex = idx),
                        ),
                        // 12: Training Giọng Nói Screen
                        VoiceTrainingScreen(
                          onNavigateTab: (idx) =>
                              setState(() => _selectedNavIndex = idx),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}
