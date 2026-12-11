import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sub_video_desktop/core/file_service.dart';
import 'package:sub_video_desktop/core/library_filter_state.dart';
import 'package:sub_video_desktop/core/providers.dart';
import 'package:sub_video_desktop/models/video_file.dart';

void main() {
  group('VideoFile folderRelPath & displayFolder', () {
    test('defaults folderRelPath to empty and displayFolder to root', () {
      const vf = VideoFile(
        name: 'clip.mp4',
        basename: 'clip.mp4',
        relPath: 'clip.mp4',
        fullPath: '/tmp/clip.mp4',
        sizeBytes: 100,
        mtime: 1.0,
        category: VideoCategory.src,
      );
      expect(vf.folderRelPath, equals(''));
      expect(vf.displayFolder, equals('root'));

      const rootDot = VideoFile(
        name: 'clip.mp4',
        basename: 'clip.mp4',
        relPath: 'clip.mp4',
        folderRelPath: '.',
        fullPath: '/tmp/clip.mp4',
        sizeBytes: 100,
        mtime: 1.0,
        category: VideoCategory.src,
      );
      expect(rootDot.displayFolder, equals('root'));
    });

    test('fromJson reads or derives POSIX folderRelPath', () {
      final explicit = VideoFile.fromJson({
        'name': 'clip.mp4',
        'relPath': 'src\\campaign_a\\clip.mp4',
        'folderRelPath': 'src\\campaign_a',
      });
      expect(explicit.folderRelPath, equals('src/campaign_a'));
      expect(explicit.displayFolder, equals('src/campaign_a'));

      final derived = VideoFile.fromJson({
        'name': 'intro.mp4',
        'relPath': 'phase_1\\sub\\intro.mp4',
      });
      expect(derived.folderRelPath, equals('phase_1/sub'));
    });
  });

  group('FileService.listProjectVideos & writeProjectConfig', () {
    late Directory tempRoot;
    late Directory projectsDir;

    setUp(() {
      tempRoot = Directory.systemTemp.createTempSync('sub_video_phase_c_');
      projectsDir = Directory(p.join(tempRoot.path, 'resources'))..createSync();
    });

    tearDown(() {
      if (tempRoot.existsSync()) {
        tempRoot.deleteSync(recursive: true);
      }
    });

    test('discovers nested subfolders and custom folders with POSIX paths', () {
      const projName = 'demo_proj';
      final projDir = Directory(p.join(projectsDir.path, projName))..createSync();

      final srcRootFile = File(p.join(projDir.path, 'src', 'root_clip.mp4'))
        ..createSync(recursive: true)
        ..writeAsBytesSync([1, 2, 3]);
      final srcNestedFile =
          File(p.join(projDir.path, 'src', 'campaign_a', 'clip.mp4'))
            ..createSync(recursive: true)
            ..writeAsBytesSync([1, 2, 3]);
      final customPhaseFile =
          File(p.join(projDir.path, 'phase_1', 'intro.mp4'))
            ..createSync(recursive: true)
            ..writeAsBytesSync([1, 2, 3]);
      final outFile = File(p.join(projDir.path, 'output', 'final.mp4'))
        ..createSync(recursive: true)
        ..writeAsBytesSync([1, 2, 3]);

      // Ignored internal/hidden directories
      File(p.join(projDir.path, '.hidden_dir', 'secret.mp4'))
        ..createSync(recursive: true)
        ..writeAsBytesSync([1, 2, 3]);
      File(p.join(projDir.path, '__pycache__', 'cache.mp4'))
        ..createSync(recursive: true)
        ..writeAsBytesSync([1, 2, 3]);

      // Ensure deterministic mtime order for srcFiles
      srcRootFile.setLastModifiedSync(DateTime(2026, 1, 1, 10, 0));
      srcNestedFile.setLastModifiedSync(DateTime(2026, 1, 2, 10, 0));
      customPhaseFile.setLastModifiedSync(DateTime(2026, 1, 3, 10, 0));
      outFile.setLastModifiedSync(DateTime(2026, 1, 4, 10, 0));

      final map = FileService.listProjectVideos(projectsDir.path, projName);

      expect(map.keys, containsAll([
        'srcFiles',
        'cutFiles',
        'mergeFiles',
        'outputFiles',
        'workspaceJobs',
        'customFiles',
      ]));

      final srcFiles = map['srcFiles']!;
      expect(srcFiles.length, equals(2));
      expect(srcFiles.first.basename, equals('clip.mp4'));
      expect(srcFiles.first.folderRelPath, equals('src/campaign_a'));
      expect(srcFiles.last.basename, equals('root_clip.mp4'));
      expect(srcFiles.last.folderRelPath, equals('src'));

      final customFiles = map['customFiles']!;
      expect(customFiles.length, equals(1));
      expect(customFiles.first.basename, equals('intro.mp4'));
      expect(customFiles.first.folderRelPath, equals('phase_1'));

      final outputFiles = map['outputFiles']!;
      expect(outputFiles.length, equals(1));
      expect(outputFiles.first.folderRelPath, equals('output'));
    });

    test('writeProjectConfig does NOT overwrite root config.yaml when projectName is provided', () {
      final rootConfig = File(p.join(tempRoot.path, 'config.yaml'))
        ..writeAsStringSync('root_sentinel: true\n');

      FileService.writeProjectConfig(
        projectsDir.path,
        'proj_alpha',
        'project: proj_alpha\n',
        rootDir: tempRoot.path,
      );

      final projConfig =
          File(p.join(projectsDir.path, 'proj_alpha', 'config.yaml'));
      expect(projConfig.existsSync(), isTrue);
      expect(projConfig.readAsStringSync(), equals('project: proj_alpha\n'));

      // Root config must remain untouched
      expect(rootConfig.readAsStringSync(), equals('root_sentinel: true\n'));
    });

    test('writeProjectConfig writes root config.yaml only when projectName is empty', () {
      final rootConfig = File(p.join(tempRoot.path, 'config.yaml'))
        ..writeAsStringSync('old_root: true\n');

      FileService.writeProjectConfig(
        projectsDir.path,
        '   ',
        'updated_root: true\n',
        rootDir: tempRoot.path,
      );

      expect(rootConfig.readAsStringSync(), equals('updated_root: true\n'));
    });
  });

  group('ProjectResourceFilter & Per-Project Isolation', () {
    VideoFile makeFile(
      String name,
      VideoCategory cat,
      String folderRelPath, {
      double mtime = 100.0,
    }) {
      return VideoFile(
        name: name,
        basename: name,
        relPath: '$folderRelPath/$name',
        folderRelPath: folderRelPath,
        fullPath: '/proj/$folderRelPath/$name',
        sizeBytes: 1024,
        mtime: mtime,
        category: cat,
      );
    }

    final sampleMap = <String, List<VideoFile>>{
      'srcFiles': [
        makeFile('root_a.mp4', VideoCategory.src, 'src'),
        makeFile('camp_1.mp4', VideoCategory.src, 'src/campaign_a'),
        makeFile('camp_sub.mp4', VideoCategory.src, 'src/campaign_a/sub'),
      ],
      'cutFiles': [
        makeFile('cut_1.mp4', VideoCategory.cut, 'cut'),
      ],
      'mergeFiles': [],
      'outputFiles': [
        makeFile('final_vi.mp4', VideoCategory.output, 'output'),
      ],
      'customFiles': [
        makeFile('intro.mp4', VideoCategory.src, 'phase_1'),
      ],
    };

    test('apply filters by category, folderPath, includeSubfolders, and searchQuery', () {
      // All includes customFiles
      const allFilter = ProjectResourceFilter();
      expect(allFilter.apply(sampleMap).length, equals(6));

      // Folder with subfolders
      const folderWithSubs = ProjectResourceFilter(
        folderPath: 'src/campaign_a',
        includeSubfolders: true,
      );
      expect(
        folderWithSubs.apply(sampleMap).map((f) => f.basename),
        containsAll(['camp_1.mp4', 'camp_sub.mp4']),
      );
      expect(folderWithSubs.apply(sampleMap).length, equals(2));

      // Folder without subfolders
      const folderExact = ProjectResourceFilter(
        folderPath: 'src/campaign_a',
        includeSubfolders: false,
      );
      expect(
        folderExact.apply(sampleMap).map((f) => f.basename),
        equals(['camp_1.mp4']),
      );

      // Category + searchQuery matching basename or folderRelPath
      const queryByName = ProjectResourceFilter(
        category: LibraryFilter.src,
        searchQuery: 'CAMP_SUB',
      );
      expect(
        queryByName.apply(sampleMap).map((f) => f.basename),
        equals(['camp_sub.mp4']),
      );

      const queryByFolder = ProjectResourceFilter(
        searchQuery: 'phase_1',
      );
      expect(
        queryByFolder.apply(sampleMap).map((f) => f.basename),
        equals(['intro.mp4']),
      );
    });

    test('computeProjectFolderOptions returns sorted parent/child folder counts', () {
      final options = computeProjectFolderOptions(sampleMap);
      final byPath = {for (final o in options) o.path: o.count};

      expect(byPath['src'], equals(3));
      expect(byPath['src/campaign_a'], equals(2));
      expect(byPath['src/campaign_a/sub'], equals(1));
      expect(byPath['cut'], equals(1));
      expect(byPath['output'], equals(1));
      expect(byPath['phase_1'], equals(1));

      final paths = options.map((o) => o.path).toList();
      final sortedPaths = List<String>.from(paths)..sort();
      expect(paths, equals(sortedPaths));
    });

    test('toJson and fromJson roundtrip preserves all fields', () {
      const original = ProjectResourceFilter(
        category: LibraryFilter.output,
        folderPath: 'output/2026',
        searchQuery: 'trailer',
        includeSubfolders: false,
      );
      final restored = ProjectResourceFilter.fromJson(original.toJson());
      expect(restored, equals(original));
    });

    test('isolates filter state per project across Project A and Project B', () {
      final container = ProviderContainer(
        overrides: [
          projectVideosProvider.overrideWith((ref) async => sampleMap),
        ],
      );
      addTearDown(container.dispose);

      // Trigger async load of projectVideosProvider
      container.read(projectVideosProvider);

      // Select Project A and configure filter
      container.read(activeProjectProvider.notifier).state = 'Project_A';
      final notifier = container.read(projectResourceFilterMapProvider.notifier);
      notifier.setCategory('Project_A', LibraryFilter.src);
      notifier.setFolderPath('Project_A', 'src/campaign_a');
      notifier.setSearchQuery('Project_A', 'camp_1');

      expect(
        container.read(activeProjectFilterProvider),
        equals(const ProjectResourceFilter(
          category: LibraryFilter.src,
          folderPath: 'src/campaign_a',
          searchQuery: 'camp_1',
        )),
      );

      // Switch to Project B: must start with default filter
      container.read(activeProjectProvider.notifier).state = 'Project_B';
      expect(
        container.read(activeProjectFilterProvider),
        equals(const ProjectResourceFilter()),
      );

      notifier.setFolderPath('Project_B', 'phase_1');
      expect(
        container.read(activeProjectFilterProvider).folderPath,
        equals('phase_1'),
      );

      // Switch back to Project A: its filter is preserved
      container.read(activeProjectProvider.notifier).state = 'Project_A';
      expect(
        container.read(activeProjectFilterProvider),
        equals(const ProjectResourceFilter(
          category: LibraryFilter.src,
          folderPath: 'src/campaign_a',
          searchQuery: 'camp_1',
        )),
      );
    });
  });
}
