import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/ai_connection_tester.dart';
import '../../core/providers.dart';
import '../../models/app_config.dart';
import '../../theme/app_palette.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_kit.dart';
import '../../widgets/config_save_button.dart';
import '../../widgets/resizable_collapsible_panel.dart';
import '../../widgets/tool_header_toolbar.dart';
import 'components/config_category_sidebar.dart';
import 'components/sections/config_app_device_section.dart';
import 'components/sections/config_audio_volumes_section.dart';
import 'components/sections/config_hardware_section.dart';
import 'components/sections/config_inpaint_section.dart';
import 'components/sections/config_storage_section.dart';
import 'components/sections/config_subtitles_section.dart';
import 'components/sections/config_translator_section.dart';
import 'components/sections/config_voice_tts_section.dart';
import 'components/sections/config_watermark_section.dart';

class ConfigEditorScreen extends ConsumerStatefulWidget {
  const ConfigEditorScreen({super.key});

  @override
  ConsumerState<ConfigEditorScreen> createState() => _ConfigEditorScreenState();
}

class _ConfigEditorScreenState extends ConsumerState<ConfigEditorScreen> {
  bool _isTestingAi = false;
  String _selectedCategory = 'all';

  Future<void> _testAiConnection(AppConfig cfg) async {
    setState(() => _isTestingAi = true);
    final res = await AiConnectionTester.testConnection(
      providerType: cfg.translatorType,
      baseUrl: cfg.translatorBaseUrl,
      model: cfg.translatorModel,
      apiKey: cfg.translatorApiKey,
    );
    setState(() => _isTestingAi = false);

    if (mounted) {
      final c = context.colors;
      final t = context.text;
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: c.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.card),
            side: BorderSide(color: c.border),
          ),
          title: Row(
            children: [
              Icon(
                res.success ? Icons.check_circle_outline : Icons.error_outline,
                color: res.success ? c.success : c.danger,
                size: 20,
              ),
              const SizedBox(width: AppSpace.sm),
              Text(
                res.success ? 'Kết Nối AI Thành Công' : 'Kết Nối AI Thất Bại',
                style: t.heading.copyWith(color: c.text),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                res.message,
                style: t.subtitle.copyWith(
                  fontWeight: FontWeight.w400,
                  color: res.success ? c.success : c.danger,
                ),
              ),
              if (res.latencyMs != null) ...[
                const SizedBox(height: AppSpace.sm),
                Text('Độ trễ phản hồi: ${res.latencyMs} ms', style: t.body.copyWith(color: c.textSecondary)),
              ],
              if (res.translatedSample != null && res.translatedSample!.isNotEmpty) ...[
                Divider(color: c.border, height: AppSpace.lg),
                Text(
                  'Kết quả dịch mẫu ("Hello World"):',
                  style: t.label.copyWith(color: c.textSecondary, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: AppSpace.xs),
                Container(
                  padding: const EdgeInsets.all(AppSpace.sm),
                  decoration: BoxDecoration(
                    color: c.inset,
                    borderRadius: BorderRadius.circular(AppRadius.control),
                    border: Border.all(color: c.border),
                  ),
                  child: Text(
                    res.translatedSample!,
                    style: t.subtitle.copyWith(color: c.info),
                  ),
                ),
              ],
            ],
          ),
          actions: [
            AppButton.ghost(
              label: 'Đóng',
              onPressed: () => Navigator.of(ctx).pop(),
            ),
          ],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(configProvider);
    final activeProject = ref.watch(activeProjectProvider);
    final availableFonts = ref.watch(availableFontsProvider).map((f) => f.name).toList();
    final notifier = ref.read(configProvider.notifier);
    final c = context.colors;

    return Container(
      color: c.bg,
      child: Column(
        children: [
          // ── TOP HEADER ACTION BAR ────────────────────────────────────
          ToolHeaderToolbar(
            icon: Icon(Icons.tune_outlined, color: c.accentText, size: 16),
            title: 'Cấu Hình Hệ Thống',
            breadcrumb: activeProject ?? 'Mặc định (Root)',
            actions: [
              // 🔌 Test Kết Nối AI (Xanh biển Sky Blue)
              AppButton.info(
                icon: Icons.bolt,
                label: 'Test AI',
                isLoading: _isTestingAi,
                onPressed: _isTestingAi ? null : () => _testAiConnection(config),
              ),
              const SizedBox(width: AppSpace.sm),

              // 💾 Lưu Cấu Hình (ConfigSaveButton)
              const ConfigSaveButton(),
            ],
          ),

          // ── MAIN CONTENT (Resizable Side Category + Sections Editor) ──
          Expanded(
            child: ResizableCollapsiblePanel(
              side: PanelSide.left,
              initialWidth: 230,
              minWidth: 170,
              maxWidth: 320,
              collapseTooltip: 'Thu gọn danh mục cấu hình',
              expandTooltip: 'Mở danh mục cấu hình',
              panel: ConfigCategorySidebar(
                selectedCategory: _selectedCategory,
                onCategorySelected: (cat) => setState(() => _selectedCategory = cat),
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpace.lg),
                child: Align(
                  alignment: Alignment.topLeft,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_selectedCategory == 'all' || _selectedCategory == 'app') ...[
                          ConfigAppDeviceSection(
                            cfg: config,
                            onUpdate: notifier.setField,
                          ),
                          const SizedBox(height: AppSpace.lg),
                        ],
                        if (_selectedCategory == 'all' || _selectedCategory == 'ai') ...[
                          ConfigTranslatorSection(
                            cfg: config,
                            onUpdate: notifier.setField,
                            isTestingAi: _isTestingAi,
                            onTestAiConnection: () => _testAiConnection(config),
                          ),
                          const SizedBox(height: AppSpace.lg),
                        ],
                        if (_selectedCategory == 'all' || _selectedCategory == 'inpaint') ...[
                          ConfigInpaintSection(
                            cfg: config,
                            onUpdate: notifier.setField,
                          ),
                          const SizedBox(height: AppSpace.lg),
                        ],
                        if (_selectedCategory == 'all' || _selectedCategory == 'subtitles') ...[
                          ConfigSubtitlesSection(
                            cfg: config,
                            onUpdate: notifier.setField,
                            availableFonts: availableFonts,
                          ),
                          const SizedBox(height: AppSpace.lg),
                        ],
                        if (_selectedCategory == 'all' || _selectedCategory == 'voice') ...[
                          ConfigVoiceTtsSection(
                            cfg: config,
                            onUpdate: notifier.setField,
                          ),
                          const SizedBox(height: AppSpace.lg),
                          ConfigAudioVolumesSection(
                            cfg: config,
                            onUpdate: notifier.setField,
                          ),
                          const SizedBox(height: AppSpace.lg),
                        ],
                        if (_selectedCategory == 'all' || _selectedCategory == 'watermark') ...[
                          ConfigWatermarkSection(
                            cfg: config,
                            onUpdate: notifier.setField,
                            availableFonts: availableFonts,
                          ),
                          const SizedBox(height: AppSpace.lg),
                        ],
                        if (_selectedCategory == 'all' || _selectedCategory == 'hardware') ...[
                          ConfigHardwareSection(
                            cfg: config,
                            onUpdate: notifier.setField,
                          ),
                          const SizedBox(height: AppSpace.lg),
                        ],
                        if (_selectedCategory == 'all' || _selectedCategory == 'storage') ...[
                          ConfigStorageSection(
                            cfg: config,
                            onUpdate: notifier.setField,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
