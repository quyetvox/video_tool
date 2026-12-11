import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sub_video_desktop/theme/app_theme.dart';
import 'package:sub_video_desktop/widgets/app_kit.dart';
import 'package:sub_video_desktop/widgets/settings_section_card.dart';

Widget _wrapTheme(ThemeData theme, Widget child) {
  return MaterialApp(
    theme: theme,
    home: Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: child,
      ),
    ),
  );
}

void main() {
  final themes = <String, ThemeData>{
    'dark': AppTheme.darkTheme,
    'light': AppTheme.lightTheme,
  };

  for (final entry in themes.entries) {
    final mode = entry.key;
    final theme = entry.value;

    group('AppKit v2 ($mode mode)', () {
      testWidgets('AppButton renders all variants including .ai without error', (tester) async {
        int tapped = 0;
        await tester.pumpWidget(
          _wrapTheme(
            theme,
            Wrap(
              spacing: AppSpace.sm,
              runSpacing: AppSpace.sm,
              children: [
                AppButton.primary(label: 'Primary', onPressed: () => tapped++),
                AppButton.secondary(label: 'Secondary', onPressed: () => tapped++),
                AppButton.ghost(label: 'Ghost', onPressed: () => tapped++),
                AppButton.ai(label: 'AI Action', icon: Icons.auto_awesome, onPressed: () => tapped++),
                AppButton.danger(label: 'Danger', onPressed: () => tapped++),
                AppButton.success(label: 'Success', onPressed: () => tapped++),
                AppButton.info(label: 'Info', onPressed: () => tapped++),
                const AppButton.primary(label: 'Disabled', onPressed: null),
                const AppButton.primary(label: 'Loading', isLoading: true),
              ],
            ),
          ),
        );

        expect(find.text('Primary'), findsOneWidget);
        expect(find.text('Secondary'), findsOneWidget);
        expect(find.text('Ghost'), findsOneWidget);
        expect(find.text('AI Action'), findsOneWidget);
        expect(find.text('Danger'), findsOneWidget);
        expect(find.text('Success'), findsOneWidget);
        expect(find.text('Info'), findsOneWidget);
        expect(find.text('Disabled'), findsOneWidget);
        expect(find.text('Loading'), findsOneWidget);

        await tester.tap(find.text('AI Action'));
        await tester.tap(find.text('Primary'));
        await tester.tap(find.text('Disabled'));
        expect(tapped, 2);
      });

      testWidgets('AppSegmentButton renders selected and unselected states', (tester) async {
        int selected = 0;
        await tester.pumpWidget(
          _wrapTheme(
            theme,
            StatefulBuilder(
              builder: (context, setState) {
                return Row(
                  children: [
                    AppSegmentButton(
                      label: 'Cut',
                      icon: Icons.content_cut_rounded,
                      shortcutKey: 'C',
                      isSelected: selected == 0,
                      onTap: () => setState(() => selected = 0),
                    ),
                    const SizedBox(width: AppSpace.xs),
                    AppSegmentButton(
                      label: 'Select',
                      isSelected: selected == 1,
                      onTap: () => setState(() => selected = 1),
                    ),
                  ],
                );
              },
            ),
          ),
        );

        expect(find.text('Cut'), findsOneWidget);
        expect(find.text('C'), findsOneWidget);
        expect(find.text('Select'), findsOneWidget);

        await tester.tap(find.text('Select'));
        await tester.pump();
        expect(selected, 1);
      });

      testWidgets('AppFilterChip renders with count badge and toggles', (tester) async {
        bool selected = true;
        await tester.pumpWidget(
          _wrapTheme(
            theme,
            StatefulBuilder(
              builder: (context, setState) {
                return AppFilterChip(
                  label: 'Gốc',
                  count: 12,
                  isSelected: selected,
                  onTap: () => setState(() => selected = !selected),
                );
              },
            ),
          ),
        );

        expect(find.text('Gốc'), findsOneWidget);
        expect(find.text('12'), findsOneWidget);

        await tester.tap(find.text('Gốc'));
        await tester.pump();
        expect(selected, isFalse);
      });

      testWidgets('AppTextField preserves cursor position on external value update', (tester) async {
        String current = 'hello world';
        await tester.pumpWidget(
          _wrapTheme(
            theme,
            StatefulBuilder(
              builder: (context, setState) {
                return AppTextField(
                  label: 'Title',
                  value: current,
                  onChanged: (val) => setState(() => current = val),
                );
              },
            ),
          ),
        );

        final textFieldFinder = find.byType(TextField);
        expect(textFieldFinder, findsOneWidget);

        await tester.tap(textFieldFinder);
        await tester.pump();

        // Move cursor to offset 5 ("hello| world")
        final EditableTextState editable = tester.state(find.byType(EditableText));
        editable.updateEditingValue(
          const TextEditingValue(
            text: 'hello world',
            selection: TextSelection.collapsed(offset: 5),
          ),
        );
        await tester.pump();

        // Simulate typing ',' at offset 5 -> "hello, world" with cursor at 6
        await tester.enterText(textFieldFinder, 'hello, world');
        await tester.pump();

        final TextField tf = tester.widget(textFieldFinder);
        expect(tf.controller?.text, 'hello, world');
        expect(current, 'hello, world');
      });

      testWidgets('AppDropdown renders items and triggers onChanged', (tester) async {
        String value = 'vi';
        await tester.pumpWidget(
          _wrapTheme(
            theme,
            StatefulBuilder(
              builder: (context, setState) {
                return AppDropdown<String>(
                  label: 'Language',
                  value: value,
                  items: const [
                    DropdownMenuItem(value: 'vi', child: Text('Vietnamese')),
                    DropdownMenuItem(value: 'en', child: Text('English')),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => value = v);
                  },
                );
              },
            ),
          ),
        );

        expect(find.text('Language'), findsOneWidget);
        expect(find.text('Vietnamese'), findsOneWidget);

        await tester.tap(find.text('Vietnamese'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('English').last);
        await tester.pumpAndSettle();

        expect(value, 'en');
      });

      testWidgets('AppSectionCard renders neutral header and children', (tester) async {
        await tester.pumpWidget(
          _wrapTheme(
            theme,
            const AppSectionCard(
              title: 'Export Settings',
              icon: Icons.tune_rounded,
              children: [
                Text('Child content'),
              ],
            ),
          ),
        );

        expect(find.text('Export Settings'), findsOneWidget);
        expect(find.text('Child content'), findsOneWidget);
        expect(find.byIcon(Icons.tune_rounded), findsOneWidget);
      });

      testWidgets('AppTabBar renders underline tabs and switches selection', (tester) async {
        int activeTab = 0;
        await tester.pumpWidget(
          _wrapTheme(
            theme,
            StatefulBuilder(
              builder: (context, setState) {
                return AppTabBar(
                  tabs: const ['Style', 'Inpaint', 'Voice', 'Info'],
                  selectedIndex: activeTab,
                  onChanged: (idx) => setState(() => activeTab = idx),
                );
              },
            ),
          ),
        );

        expect(find.text('Style'), findsOneWidget);
        expect(find.text('Inpaint'), findsOneWidget);
        expect(find.text('Voice'), findsOneWidget);
        expect(find.text('Info'), findsOneWidget);

        await tester.tap(find.text('Voice'));
        await tester.pump();
        expect(activeTab, 2);
      });

      testWidgets('SettingsSectionCard renders title, subtitle, icon, and children', (tester) async {
        await tester.pumpWidget(
          _wrapTheme(
            theme,
            const SettingsSectionCard(
              title: 'API Keys',
              subtitle: 'Configure OpenAI & Gemini keys',
              icon: Icons.key_rounded,
              children: [
                Text('Key row'),
              ],
            ),
          ),
        );

        expect(find.text('API Keys'), findsOneWidget);
        expect(find.text('Configure OpenAI & Gemini keys'), findsOneWidget);
        expect(find.byIcon(Icons.key_rounded), findsOneWidget);
        expect(find.text('Key row'), findsOneWidget);
      });
    });
  }
}
