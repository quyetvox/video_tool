import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sub_video_desktop/core/library_filter_state.dart';
import 'package:sub_video_desktop/core/providers.dart';
import 'package:sub_video_desktop/models/video_file.dart';
import 'package:sub_video_desktop/theme/app_theme.dart';
import 'package:sub_video_desktop/widgets/asset_table_widget.dart';
import 'package:sub_video_desktop/widgets/library_filter_bar.dart';

VideoFile _makeVideo({
  required String name,
  required String relPath,
  required String folderRelPath,
  VideoCategory category = VideoCategory.src,
}) {
  return VideoFile(
    name: name,
    basename: name,
    relPath: relPath,
    folderRelPath: folderRelPath,
    fullPath: '/tmp/test_project/$relPath',
    sizeBytes: 1024 * 1024,
    mtime: 1000,
    category: category,
  );
}

Map<String, List<VideoFile>> _sampleProjectVideos() {
  return {
    'srcFiles': [
      _makeVideo(
        name: 'intro_a.mp4',
        relPath: 'src/campaign_a/intro_a.mp4',
        folderRelPath: 'src/campaign_a',
        category: VideoCategory.src,
      ),
      _makeVideo(
        name: 'clip_b.mp4',
        relPath: 'src/campaign_b/clip_b.mp4',
        folderRelPath: 'src/campaign_b',
        category: VideoCategory.src,
      ),
    ],
    'cutFiles': [
      _makeVideo(
        name: 'cut_01.mp4',
        relPath: 'cut/cut_01.mp4',
        folderRelPath: 'cut',
        category: VideoCategory.cut,
      ),
    ],
    'mergeFiles': const [],
    'outputFiles': [
      _makeVideo(
        name: 'final_vi.mp4',
        relPath: 'output/final_vi.mp4',
        folderRelPath: 'output',
        category: VideoCategory.output,
      ),
    ],
    'customFiles': [
      _makeVideo(
        name: 'extra.mp4',
        relPath: 'phase_1/extra.mp4',
        folderRelPath: 'phase_1',
        category: VideoCategory.workspace,
      ),
    ],
  };
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('LibraryFilterBar', () {
    testWidgets('renders counts including customFiles and updates both filter providers',
        (tester) async {
      late WidgetRef capturedRef;
      final videos = _sampleProjectVideos();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeProjectProvider.overrideWith((ref) => 'proj_alpha'),
            projectVideosProvider.overrideWith((ref) async => videos),
          ],
          child: Consumer(
            builder: (context, ref, _) {
              capturedRef = ref;
              return MaterialApp(
                theme: AppTheme.darkTheme,
                home: const Scaffold(
                  body: Padding(
                    padding: EdgeInsets.all(12),
                    child: LibraryFilterBar(),
                  ),
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // All = 2 src + 1 cut + 0 merge + 1 output + 1 custom = 5
      expect(find.text('All'), findsOneWidget);
      expect(find.text('5'), findsOneWidget);
      expect(find.text('Gốc'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.byIcon(Icons.filter_alt_off_outlined), findsNothing);

      // Select Gốc chip
      await tester.tap(find.text('Gốc'));
      await tester.pumpAndSettle();

      expect(capturedRef.read(libraryFilterProvider), LibraryFilter.src);
      expect(
        capturedRef.read(activeProjectFilterProvider).category,
        LibraryFilter.src,
      );
      // Reset button appears
      expect(find.byIcon(Icons.filter_alt_off_outlined), findsOneWidget);
    });

    testWidgets('folder dropdown updates folderPath and reset button clears all filters',
        (tester) async {
      late WidgetRef capturedRef;
      final videos = _sampleProjectVideos();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeProjectProvider.overrideWith((ref) => 'proj_alpha'),
            projectVideosProvider.overrideWith((ref) async => videos),
          ],
          child: Consumer(
            builder: (context, ref, _) {
              capturedRef = ref;
              return MaterialApp(
                theme: AppTheme.darkTheme,
                home: const Scaffold(
                  body: Padding(
                    padding: EdgeInsets.all(12),
                    child: LibraryFilterBar(),
                  ),
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open folder popup menu
      await tester.tap(find.text('Thư mục'));
      await tester.pumpAndSettle();

      expect(find.text('Tất cả thư mục'), findsOneWidget);
      expect(find.text('src/campaign_a (1)'), findsOneWidget);

      await tester.tap(find.text('src/campaign_a (1)'));
      await tester.pumpAndSettle();

      expect(
        capturedRef.read(activeProjectFilterProvider).folderPath,
        'src/campaign_a',
      );
      expect(find.text('src/campaign_a'), findsOneWidget);
      expect(find.byIcon(Icons.filter_alt_off_outlined), findsOneWidget);

      // Tap reset button
      await tester.tap(find.byIcon(Icons.filter_alt_off_outlined));
      await tester.pumpAndSettle();

      final resetFilter = capturedRef.read(activeProjectFilterProvider);
      expect(resetFilter.category, LibraryFilter.all);
      expect(resetFilter.folderPath, isNull);
      expect(resetFilter.searchQuery, isEmpty);
      expect(find.byIcon(Icons.filter_alt_off_outlined), findsNothing);
    });

    testWidgets('search query is isolated per project when activeProjectProvider changes',
        (tester) async {
      late WidgetRef capturedRef;
      final videos = _sampleProjectVideos();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            projectVideosProvider.overrideWith((ref) async => videos),
          ],
          child: Consumer(
            builder: (context, ref, _) {
              capturedRef = ref;
              return MaterialApp(
                theme: AppTheme.darkTheme,
                home: const Scaffold(
                  body: Padding(
                    padding: EdgeInsets.all(12),
                    child: LibraryFilterBar(),
                  ),
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      capturedRef.read(activeProjectProvider.notifier).state = 'proj_a';
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'intro');
      await tester.pumpAndSettle();

      expect(
        capturedRef.read(activeProjectFilterProvider).searchQuery,
        'intro',
      );

      // Switch to proj_b -> search should be empty
      capturedRef.read(activeProjectProvider.notifier).state = 'proj_b';
      await tester.pumpAndSettle();

      expect(
        capturedRef.read(activeProjectFilterProvider).searchQuery,
        isEmpty,
      );
      final fieldB = tester.widget<TextField>(find.byType(TextField));
      expect(fieldB.controller?.text ?? '', isEmpty);

      // Switch back to proj_a -> search 'intro' is restored
      capturedRef.read(activeProjectProvider.notifier).state = 'proj_a';
      await tester.pumpAndSettle();

      expect(
        capturedRef.read(activeProjectFilterProvider).searchQuery,
        'intro',
      );
      final fieldA = tester.widget<TextField>(find.byType(TextField));
      expect(fieldA.controller?.text, 'intro');
    });
  });

  group('AssetTableWidget with LibraryFilterBar', () {
    testWidgets('renders LibraryFilterBar, displays displayFolder, and filters by folder & search',
        (tester) async {
      final videos = _sampleProjectVideos();
      final allFiles = [
        ...videos['srcFiles']!,
        ...videos['customFiles']!,
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeProjectProvider.overrideWith((ref) => 'proj_asset'),
            projectVideosProvider.overrideWith((ref) async => videos),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: SizedBox(
                width: 900,
                height: 600,
                child: AssetTableWidget(
                  files: allFiles,
                  selectedFile: null,
                  onSelectFile: (_) {},
                  runningRelPaths: const {},
                  onRefresh: () {},
                  onOpenTrimmer: (_) {},
                  onDeleteFile: (_) {},
                  onRenameFile: (_) {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(LibraryFilterBar), findsOneWidget);
      expect(find.text('intro_a.mp4'), findsOneWidget);
      expect(find.text('clip_b.mp4'), findsOneWidget);
      expect(find.text('extra.mp4'), findsOneWidget);
      expect(find.textContaining('src/campaign_a'), findsOneWidget);
      expect(find.textContaining('phase_1'), findsOneWidget);

      // Filter by search query
      await tester.enterText(find.byType(TextField), 'extra');
      await tester.pumpAndSettle();

      expect(find.text('extra.mp4'), findsOneWidget);
      expect(find.text('intro_a.mp4'), findsNothing);
      expect(find.text('clip_b.mp4'), findsNothing);
    });
  });
}
