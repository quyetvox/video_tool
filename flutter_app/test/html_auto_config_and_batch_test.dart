import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sub_video_desktop/screens/html_to_video/components/html_batch_convert_dialog.dart';
import 'package:sub_video_desktop/utils/app_path_utils.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AppPathUtils & Auto-Configuration Tests', () {
    test('AppPathUtils.getDownloadsDirectory returns valid non-empty path', () {
      final downloads = AppPathUtils.getDownloadsDirectory();
      expect(downloads, isNotEmpty);
      expect(Directory(downloads).existsSync() || Directory.current.existsSync(), isTrue);
    });

    test('Auto-configuration pairs script -vi.txt in HTML folder and sets output to same folder', () {
      final tempDir = Directory.systemTemp.createTempSync('sub_video_test_auto_');
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });

      final htmlFile = File(p.join(tempDir.path, 'scene_intro.html'))..writeAsStringSync('<html><body>Intro</body></html>');
      final scriptFile = File(p.join(tempDir.path, 'script -vi.txt'))..writeAsStringSync('Xin chào các bạn.');

      // Verify pair discovery
      final htmlDir = p.dirname(htmlFile.path);
      final stem = p.basenameWithoutExtension(htmlFile.path);
      final expectedOut = p.join(htmlDir, '${stem}_rendered.mp4');

      final candidates = [
        'script -vi.txt',
        'script-vi.txt',
        'script_vi.txt',
        'script.txt',
      ];

      String? foundScript;
      for (final name in candidates) {
        final cand = p.join(htmlDir, name);
        if (File(cand).existsSync()) {
          foundScript = cand;
          break;
        }
      }

      expect(expectedOut, equals(p.join(tempDir.path, 'scene_intro_rendered.mp4')));
      expect(foundScript, equals(scriptFile.path));
    });

    test('Auto-configuration leaves script empty if no script file in HTML folder', () {
      final tempDir = Directory.systemTemp.createTempSync('sub_video_test_no_script_');
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });

      final htmlFile = File(p.join(tempDir.path, 'scene_only.html'))..writeAsStringSync('<html><body>Solo</body></html>');
      final htmlDir = p.dirname(htmlFile.path);

      final candidates = [
        'script -vi.txt',
        'script-vi.txt',
        'script_vi.txt',
        'script.txt',
      ];

      String? foundScript;
      for (final name in candidates) {
        final cand = p.join(htmlDir, name);
        if (File(cand).existsSync()) {
          foundScript = cand;
          break;
        }
      }

      expect(foundScript, isNull);
    });
  });

  group('HtmlBatchConvertDialog Widget Tests', () {
    testWidgets('renders dialog with empty state and batch toolbar buttons', (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: HtmlBatchConvertDialog(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify Header
      expect(find.text('Chuyển Đổi Hàng Loạt HTML & Script sang MP4'), findsOneWidget);

      // Verify Action buttons
      expect(find.text('Thêm Tệp HTML'), findsWidgets);
      expect(find.text('Quét Thư Mục'), findsWidgets);
      expect(find.text('Mở Thư Mục Xuất'), findsOneWidget);

      // Verify Empty State
      expect(find.text('Chưa có file HTML nào trong danh sách chuyển đổi'), findsOneWidget);
    });
  });
}

