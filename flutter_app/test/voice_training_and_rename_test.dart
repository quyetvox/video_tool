import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sub_video_desktop/core/custom_voice_service.dart';
import 'package:sub_video_desktop/screens/tts_studio/components/tts_inspector_panel.dart';
import 'package:sub_video_desktop/screens/tts_studio/controllers/tts_studio_controller.dart';
import 'package:sub_video_desktop/screens/tts_studio/models/tts_models.dart';
import 'package:sub_video_desktop/screens/voice_training/voice_training_screen.dart';
import 'package:sub_video_desktop/widgets/rename_voice_dialog.dart';
import 'package:sub_video_desktop/widgets/train_voice_dialog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Voice Training & Rename Tests', () {
    late Directory tempVoiceDir;

    setUp(() {
      tempVoiceDir = Directory.systemTemp.createTempSync('subvideo_test_voices_');
      CustomVoiceService.customVoicesDir = tempVoiceDir;

      // Giả lập 1 voice đã train
      final voiceDir = Directory('${tempVoiceDir.path}/test_voice_1')..createSync(recursive: true);
      File('${voiceDir.path}/metadata.json').writeAsStringSync('''
{
  "id": "test_voice_1",
  "name": "Giọng Thử Nghiệm",
  "engine": "vieneu",
  "reference_path": "reference.wav",
  "created_at": "2026-11-01T00:00:00Z"
}
''');
    });

    tearDown(() {
      CustomVoiceService.customVoicesDir = null;
      try {
        if (tempVoiceDir.existsSync()) {
          tempVoiceDir.deleteSync(recursive: true);
        }
      } catch (_) {}
    });

    test('CustomVoiceService.loadVoicesFromDisk reads voice info correctly', () {
      final voices = CustomVoiceService.loadVoicesFromDisk();
      expect(voices.length, 1);
      expect(voices.first.id, 'test_voice_1');
      expect(voices.first.name, 'Giọng Thử Nghiệm');
      expect(voices.first.fullId, 'custom:test_voice_1');
    });

    test('CustomVoiceService.updateVoiceName modifies metadata on disk', () async {
      final success = await CustomVoiceService.updateVoiceName('test_voice_1', 'Giọng Mới Đã Đổi');
      expect(success, true);

      final voicesAfter = CustomVoiceService.loadVoicesFromDisk();
      expect(voicesAfter.first.name, 'Giọng Mới Đã Đổi');
    });

    testWidgets('RenameVoiceDialog renders with initial voice name and buttons', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () {
                    RenameVoiceDialog.show(
                      context,
                      voiceId: 'test_voice_1',
                      currentName: 'Giọng Thử Nghiệm',
                    );
                  },
                  child: const Text('Open Dialog'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Dialog'));
      await tester.pumpAndSettle();

      expect(find.text('Chỉnh Sửa Tên Giọng Đọc'), findsOneWidget);
      expect(find.text('Giọng Thử Nghiệm'), findsOneWidget);
      expect(find.text('Lưu Tên Mới'), findsOneWidget);
      expect(find.text('Hủy'), findsOneWidget);
    });

    testWidgets('TrainVoiceDialog renders with Training Voice UI', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () {
                    TrainVoiceDialog.show(context);
                  },
                  child: const Text('Open Train Dialog'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Train Dialog'));
      await tester.pumpAndSettle();

      expect(find.text('🎙️ Training Giọng Mới (VieNeu-TTS)'), findsOneWidget);
      expect(find.text('🚀 Bắt đầu Training'), findsOneWidget);
    });
    test('CustomVoiceService.toggleVoiceEnabled updates enabled state in metadata.json', () async {
      final success = await CustomVoiceService.toggleVoiceEnabled('test_voice_1', false);
      expect(success, true);

      final voicesAfter = CustomVoiceService.loadVoicesFromDisk();
      expect(voicesAfter.first.isEnabled, false);

      final successReEnable = await CustomVoiceService.toggleVoiceEnabled('test_voice_1', true);
      expect(successReEnable, true);
      expect(CustomVoiceService.loadVoicesFromDisk().first.isEnabled, true);
    });

    testWidgets('VoiceTrainingScreen renders with 2 studio sections and voices library', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: VoiceTrainingScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Training Giọng Nói AI (VieNeu-TTS)'), findsOneWidget);
      expect(find.text('1. Nạp File Ghi Âm & Huấn Luyện'), findsOneWidget);
      expect(find.text('2. Thử Nghiệm Giọng Đọc Vừa Tạo'), findsOneWidget);
      expect(find.textContaining('Thư Viện Giọng Đã Huấn Luyện'), findsOneWidget);
      expect(find.text('Giọng Thử Nghiệm'), findsOneWidget);
      expect(find.text('Kích hoạt và đưa vào danh sách giọng thuyết minh'), findsOneWidget);
      expect(find.byType(Switch), findsOneWidget);
    });

    testWidgets('TtsInspectorPanel has only 2 tabs, reactive auto-syncs enabled custom voices, and has no training/rename buttons', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final ctrl = TtsStudioController();
      final scriptCtrl = TextEditingController();

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 450,
                height: 800,
                child: TtsInspectorPanel(
                  state: const TtsStudioState(
                    availableVoices: [
                      TtsVoice(
                        id: 'vi-VN-HoaiMyNeural',
                        name: 'Hoài My',
                        lang: 'vi',
                        region: 'VN',
                        gender: 'female',
                        desc: 'Nữ miền Bắc truyền cảm',
                        engine: 'edge',
                      ),
                    ],
                  ),
                  controller: ctrl,
                  scriptCtrl: scriptCtrl,
                  onPickTextFile: () {},
                  onClearScript: () {},
                  onSplitScript: () {},
                ),
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Kiểm tra chỉ có 2 Tab, không có Tab 3 "Training Giọng Mới"
      expect(find.text('📖 Kịch Bản'), findsOneWidget);
      expect(find.text('🎙️ Giọng Đọc'), findsOneWidget);
      expect(find.text('🎙️ Training Giọng Mới'), findsNothing);

      // Chuyển sang Tab 2 (Giọng Đọc)
      await tester.tap(find.text('🎙️ Giọng Đọc'));
      await tester.pumpAndSettle();

      // Kiểm tra filter chip cá nhân có 1 giọng (Giọng Thử Nghiệm)
      expect(find.textContaining('✨ Cá nhân (1)'), findsOneWidget);

      // Kiểm tra không có nút "Sửa Tên" hay "Training Giọng Mới"
      expect(find.text('Sửa Tên'), findsNothing);
      expect(find.text('Training Giọng Mới'), findsNothing);
    });
  });
}
