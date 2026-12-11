import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sub_video_desktop/core/app_constants.dart';
import 'package:sub_video_desktop/core/engine_update_service.dart';
import 'package:sub_video_desktop/core/library_filter_state.dart';
import 'package:sub_video_desktop/core/providers.dart';
import 'package:sub_video_desktop/layouts/app_rail.dart';
import 'package:sub_video_desktop/layouts/nav_panel.dart';
import 'package:sub_video_desktop/layouts/top_header.dart';
import 'package:sub_video_desktop/models/project_info.dart';
import 'package:sub_video_desktop/models/video_file.dart';
import 'package:sub_video_desktop/theme/app_theme.dart';
import 'package:sub_video_desktop/widgets/library_filter_bar.dart';

VideoFile _mockVideo(String name, VideoCategory cat) {
  return VideoFile(
    name: name,
    basename: name,
    relPath: name,
    fullPath: '/tmp/$name',
    sizeBytes: 2048,
    mtime: 1000.0,
    category: cat,
  );
}

List<Override> _shellOverrides() {
  return [
    projectsProvider.overrideWith((ref) async => const [
          ProjectInfo(name: 'demo_project', hasConfig: true, srcCount: 2),
          ProjectInfo(name: 'review_movie', hasConfig: true, outputCount: 1),
        ]),
    activeProjectProvider.overrideWith((ref) => 'demo_project'),
    activeEngineInfoProvider.overrideWith(
      (ref) async => const ActiveEngineInfo(
        source: 'bundled',
        executablePath: '/tmp/engine',
        version: '1.2.3',
        rawVersion: '1.2.3',
        sizeBytes: 1024,
      ),
    ),
    projectVideosProvider.overrideWith((ref) async => {
          'srcFiles': [
            _mockVideo('src1.mp4', VideoCategory.src),
            _mockVideo('src2.mp4', VideoCategory.src),
          ],
          'cutFiles': [
            _mockVideo('cut1.mp4', VideoCategory.cut),
          ],
          'mergeFiles': const <VideoFile>[],
          'outputFiles': [
            _mockVideo('out1.mp4', VideoCategory.output),
          ],
        }),
  ];
}

void main() {
  group('App Shell v2 ("Hairline") Tests', () {
    for (final size in [const Size(1024, 700), const Size(1366, 860)]) {
      for (final mode in [ThemeMode.dark, ThemeMode.light]) {
        testWidgets(
          'Shell renders without overflow at ${size.width.toInt()}x${size.height.toInt()} in $mode',
          (tester) async {
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1.0;
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);

            bool expanded = false;
            int navIndex = 0;

            await tester.pumpWidget(
              ProviderScope(
                overrides: _shellOverrides(),
                child: StatefulBuilder(
                  builder: (context, setState) {
                    return MaterialApp(
                      theme: AppTheme.lightTheme,
                      darkTheme: AppTheme.darkTheme,
                      themeMode: mode,
                      home: Scaffold(
                        body: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (expanded)
                              NavPanel(
                                selectedNavIndex: navIndex,
                                onSelectNav: (i) =>
                                    setState(() => navIndex = i),
                              )
                            else
                              AppRail(
                                selectedNavIndex: navIndex,
                                onSelectNav: (i) =>
                                    setState(() => navIndex = i),
                              ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  TopHeader(
                                    selectedNavIndex: navIndex,
                                    onSelectNav: (i) =>
                                        setState(() => navIndex = i),
                                    onToggleSidebar: () =>
                                        setState(() => expanded = !expanded),
                                    isSidebarCollapsed: !expanded,
                                  ),
                                  const Padding(
                                    padding: EdgeInsets.all(AppSpace.sm),
                                    child: LibraryFilterBar(),
                                  ),
                                  Expanded(
                                    child: Center(
                                      child: Text('Tab $navIndex'),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            );
            await tester.pumpAndSettle();

            expect(tester.takeException(), isNull);
            expect(find.text(AppConstants.appName), findsOneWidget);
            expect(find.text('demo_project'), findsOneWidget);
            expect(
              find.text('${AppConstants.appVersion} · p1.2.3'),
              findsOneWidget,
            );
            expect(find.byType(AppRail), findsOneWidget);
            expect(find.byType(NavPanel), findsNothing);

            // Toggle to expanded NavPanel
            await tester.tap(find.byIcon(Icons.menu));
            await tester.pumpAndSettle();

            expect(tester.takeException(), isNull);
            expect(find.byType(NavPanel), findsOneWidget);
            expect(find.text('LÀM VIỆC'), findsOneWidget);
            expect(find.text('AI TOOLS'), findsOneWidget);
            expect(find.text('HỆ THỐNG'), findsOneWidget);

            // Removed mock/dead items must not appear
            expect(find.text('Storage Usage'), findsNothing);
            expect(find.text('128 GB / 500 GB'), findsNothing);
            expect(find.text('admin'), findsNothing);
            expect(find.text('R2 Storage'), findsNothing);
            expect(find.text('OneDrive'), findsNothing);
          },
        );
      }
    }

    testWidgets('TopHeader 3-state theme switcher updates appThemeModeProvider',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      late WidgetRef capturedRef;

      await tester.pumpWidget(
        ProviderScope(
          overrides: _shellOverrides(),
          child: Consumer(
            builder: (context, ref, _) {
              capturedRef = ref;
              final themeMode = ref.watch(appThemeModeProvider);
              return MaterialApp(
                theme: AppTheme.lightTheme,
                darkTheme: AppTheme.darkTheme,
                themeMode: themeMode,
                home: Scaffold(
                  body: TopHeader(
                    selectedNavIndex: 0,
                    onSelectNav: (_) {},
                    onToggleSidebar: () {},
                  ),
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(capturedRef.read(appThemeModeProvider), ThemeMode.system);

      // Open theme menu and switch to Light
      await tester.tap(find.byIcon(Icons.brightness_auto_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sáng (Light)'));
      await tester.pumpAndSettle();

      expect(capturedRef.read(appThemeModeProvider), ThemeMode.light);
      expect(find.byIcon(Icons.light_mode_outlined), findsOneWidget);

      // Switch to Dark
      await tester.tap(find.byIcon(Icons.light_mode_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tối (Dark)'));
      await tester.pumpAndSettle();

      expect(capturedRef.read(appThemeModeProvider), ThemeMode.dark);
      expect(find.byIcon(Icons.dark_mode_outlined), findsOneWidget);
    });

    testWidgets('LibraryFilterBar renders counts and updates libraryFilterProvider',
        (tester) async {
      late WidgetRef capturedRef;

      await tester.pumpWidget(
        ProviderScope(
          overrides: _shellOverrides(),
          child: Consumer(
            builder: (context, ref, _) {
              capturedRef = ref;
              return MaterialApp(
                theme: AppTheme.darkTheme,
                home: const Scaffold(
                  body: LibraryFilterBar(),
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('All'), findsOneWidget);
      expect(find.text('Gốc'), findsOneWidget);
      expect(find.text('Cắt'), findsOneWidget);
      expect(find.text('Ghép'), findsOneWidget);
      expect(find.text('Dịch'), findsOneWidget);
      expect(find.text('4'), findsOneWidget); // All = 2 + 1 + 0 + 1
      expect(find.text('2'), findsOneWidget); // Gốc = 2

      await tester.tap(find.text('Gốc'));
      await tester.pumpAndSettle();

      expect(capturedRef.read(libraryFilterProvider), LibraryFilter.src);
    });

    testWidgets('NavPanel selects all 13 tab indices (0..12)', (tester) async {
      final selectedIndices = <int>[];

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: SizedBox(
              height: 800,
              child: NavPanel(
                selectedNavIndex: 0,
                onSelectNav: selectedIndices.add,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      for (final group in [...appTopNavGroups, appSystemNavGroup]) {
        for (final item in group.items) {
          await tester.tap(find.text(item.label));
          await tester.pump();
        }
      }

      expect(
        selectedIndices,
        containsAll([0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]),
      );
      expect(selectedIndices.length, 13);
    });
  });
}
