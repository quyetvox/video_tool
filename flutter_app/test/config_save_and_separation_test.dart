import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sub_video_desktop/core/config_notifier.dart';
import 'package:sub_video_desktop/core/providers.dart';
import 'package:sub_video_desktop/core/studio_state_notifier.dart';
import 'package:sub_video_desktop/models/studio_state.dart';
import 'package:sub_video_desktop/theme/app_theme.dart';
import 'package:sub_video_desktop/widgets/config_save_button.dart';

class _TestConfigNotifier extends ConfigNotifier {
  int saveCalls = 0;

  _TestConfigNotifier({required super.rootDir});

  @override
  Future<void> save() async {
    saveCalls++;
    await super.save();
  }
}

void main() {
  group('ConfigSaveButton', () {
    late Directory tempDir;
    late _TestConfigNotifier notifier;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('config_save_btn_test_');
      notifier = _TestConfigNotifier(rootDir: tempDir.path);
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    testWidgets('shows clean, dirty (Lưu*), and justSaved (Đã lưu file) states', (tester) async {
      var beforeSaveCalled = false;
      var savedCalled = false;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            configProvider.overrideWith((ref) => notifier),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(
              body: ConfigSaveButton(
                onBeforeSave: () async {
                  beforeSaveCalled = true;
                },
                onSaved: () {
                  savedCalled = true;
                },
              ),
            ),
          ),
        ),
      );

      // 1. Clean state
      expect(find.text('Lưu cấu hình'), findsOneWidget);
      expect(notifier.hasUnsavedChanges, isFalse);

      // 2. Dirty state after in-memory setField
      notifier.setField((c) => c.copyWith(ttsSpeed: 1.25));
      await tester.pump();
      expect(find.text('Lưu*'), findsOneWidget);
      expect(notifier.hasUnsavedChanges, isTrue);
      expect(notifier.saveCalls, 0);

      // 3. Tap save -> triggers callbacks, saves, shows 'Đã lưu file' & SnackBar
      await tester.tap(find.text('Lưu*'));
      await tester.pump();

      expect(beforeSaveCalled, isTrue);
      expect(savedCalled, isTrue);
      expect(notifier.saveCalls, 1);
      expect(notifier.hasUnsavedChanges, isFalse);
      expect(notifier.isJustSaved, isTrue);
      expect(find.text('Đã lưu file'), findsOneWidget);
      expect(find.text('✓ Đã lưu cấu hình dự án vào config.yaml!'), findsOneWidget);

      // 4. After 2s timer expires, reverts back to clean state
      await tester.pump(const Duration(seconds: 2));
      expect(notifier.isJustSaved, isFalse);
      expect(find.text('Lưu cấu hình'), findsOneWidget);
    });
  });

  group('StudioSnapshot.pronounMode separation', () {
    test('serializes and deserializes pronounMode with dynamic default', () {
      const initial = StudioSnapshot(
        id: 's1',
        label: 'Test',
        time: '12:00:00',
      );
      expect(initial.pronounMode, 'dynamic');

      final updated = initial.copyWith(pronounMode: 'couple');
      final json = updated.toJson();
      expect(json['pronounMode'], 'couple');

      final restored = StudioSnapshot.fromJson(json);
      expect(restored.pronounMode, 'couple');

      // Missing key in legacy JSON falls back to 'dynamic'
      final legacy = StudioSnapshot.fromJson(const {
        'id': 's0',
        'label': 'Legacy',
        'time': '10:00:00',
      });
      expect(legacy.pronounMode, 'dynamic');
    });

    test('StudioStateNotifier.setPronounMode updates StudioSnapshot without mutating configProvider', () {
      final tempDir = Directory.systemTemp.createTempSync('studio_pronoun_test_');
      addTearDown(() {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      });

      final configNotifier = _TestConfigNotifier(rootDir: tempDir.path);
      final studioNotifier = StudioStateNotifier();

      expect(studioNotifier.state.pronounMode, 'dynamic');
      expect(configNotifier.state.pronounMode, 'dynamic');
      expect(configNotifier.hasUnsavedChanges, isFalse);

      studioNotifier.setPronounMode('formal');

      expect(studioNotifier.state.pronounMode, 'formal');
      expect(configNotifier.state.pronounMode, 'dynamic');
      expect(configNotifier.hasUnsavedChanges, isFalse);
      expect(configNotifier.saveCalls, 0);
    });
  });
}
