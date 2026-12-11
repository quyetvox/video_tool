import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sub_video_desktop/models/subtitle_segment.dart';
import 'package:sub_video_desktop/theme/app_theme.dart';
import 'package:sub_video_desktop/widgets/subtitle_inspector_widget.dart';

void main() {
  Widget buildHarness({
    required List<SubtitleSegment> initialSubtitles,
    required ValueChanged<List<SubtitleSegment>> onChanged,
    VoidCallback? onSave,
  }) {
    List<SubtitleSegment> current = initialSubtitles;
    return ProviderScope(
      child: MaterialApp(
        theme: AppTheme.darkTheme,
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return SizedBox(
                width: 800,
                height: 800,
                child: SubtitleInspectorWidget(
                  subtitles: current,
                  currentTime: 0.0,
                  onSubtitleChange: (updated) {
                    setState(() => current = updated);
                    onChanged(updated);
                  },
                  onTranslateAll: () {},
                  onAutoSync: () {},
                  onSaveSubtitles: onSave ?? () {},
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  testWidgets('Search & Replace replaces phrase in primary subtitle and syncs translatedText', (tester) async {
    List<SubtitleSegment> latest = const [
      SubtitleSegment(id: 0, start: 0.0, end: 2.0, textVi: 'Xin chào anh bạn, anh bạn khỏe không?', translatedText: 'Xin chào anh bạn, anh bạn khỏe không?'),
      SubtitleSegment(id: 1, start: 2.5, end: 4.5, textVi: 'Hôm nay trời đẹp quá.', translatedText: 'Hôm nay trời đẹp quá.'),
      SubtitleSegment(id: 2, start: 5.0, end: 7.0, textVi: 'Tạm biệt Anh Bạn nhé.', translatedText: 'Tạm biệt Anh Bạn nhé.'),
    ];

    await tester.pumpWidget(
      buildHarness(
        initialSubtitles: latest,
        onChanged: (updated) => latest = updated,
      ),
    );

    // Open Search & Replace bar
    await tester.tap(find.text('Tìm & Thay'));
    await tester.pumpAndSettle();

    // Enter search query & replacement
    await tester.enterText(find.widgetWithText(TextField, 'Tìm từ / cụm từ...'), 'anh bạn');
    await tester.pumpAndSettle();

    // Case-insensitive by default -> 2 matching segments, 3 total matches
    expect(find.text('1/2 (3)'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, 'Thay thế bằng...'), 'bạn hiền');
    await tester.pumpAndSettle();

    // Tap "Thay" (replaces only the first matching segment #0)
    await tester.tap(find.text('Thay'));
    await tester.pumpAndSettle();

    expect(latest[0].textVi, 'Xin chào bạn hiền, bạn hiền khỏe không?');
    expect(latest[0].translatedText, 'Xin chào bạn hiền, bạn hiền khỏe không?');
    expect(latest[2].textVi, 'Tạm biệt Anh Bạn nhé.');

    // Toggle case-sensitive ON -> 'anh bạn' no longer matches 'Anh Bạn'
    await tester.tap(find.text('Aa'));
    await tester.pumpAndSettle();
    expect(find.text('0/0 (0)'), findsOneWidget);

    // Toggle case-sensitive OFF -> matches segment #2 ('Anh Bạn')
    await tester.tap(find.text('Aa'));
    await tester.pumpAndSettle();
    expect(find.text('1/1 (1)'), findsOneWidget);

    // Tap "Thay tất cả"
    await tester.tap(find.text('Thay tất cả'));
    await tester.pumpAndSettle();

    expect(latest[2].textVi, 'Tạm biệt bạn hiền nhé.');
    expect(latest[2].translatedText, 'Tạm biệt bạn hiền nhé.');
    expect(latest[2].toJson()['text_vi'], 'Tạm biệt bạn hiền nhé.');
    expect(latest[2].toJson()['translated_text'], 'Tạm biệt bạn hiền nhé.');
  });
}
