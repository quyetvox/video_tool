import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/ai_environment_service.dart';
import '../../core/gcp_connection_tester.dart';
import '../../core/providers.dart';
import '../../core/python_bridge.dart';
import '../../core/setup_service.dart';
import '../../theme/app_palette.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_kit.dart';
import '../../widgets/config_save_button.dart';
import '../../widgets/hot_patch_manager_card.dart';
import '../../widgets/tool_header_toolbar.dart';
import 'components/setup_components.dart';

class SetupScreen extends ConsumerStatefulWidget {
  const SetupScreen({super.key});

  @override
  ConsumerState<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends ConsumerState<SetupScreen> {
  final TextEditingController _projectsDirController = TextEditingController();
  final TextEditingController _fontsDirController = TextEditingController();
  final TextEditingController _gcsKeyPathController = TextEditingController();
  final TextEditingController _bucketController = TextEditingController();
  final TextEditingController _prefixController = TextEditingController();

  List<String> _availableBuckets = [];
  List<String> _availablePrefixes = [];
  bool _isSaving = false;
  bool _isTestingGcp = false;
  bool _isDiscoveringGcs = false;
  bool _canListBuckets = true;
  GcpTestResult? _gcpTestResult;
  bool _isAiReady = false;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final pDir = await SetupService.getProjectsDir();
    final fDir = await SetupService.getFontsDir();
    final gcsKey = await SetupService.getGcsKeyPath();
    final isAi = await AiEnvironmentService.isAiReady();
    final config = ref.read(configProvider);
    if (mounted) {
      setState(() {
        _isAiReady = isAi;
        _projectsDirController.text = pDir;
        _fontsDirController.text = fDir;
        _gcsKeyPathController.text = gcsKey;
        _bucketController.text = config.storageBucketName;
        _prefixController.text = config.storageBasePrefix;
      });

      if (gcsKey.isNotEmpty && File(gcsKey).existsSync()) {
        _discoverGcs(gcsKey, targetBucket: _bucketController.text.trim());
      }
    }
  }

  @override
  void dispose() {
    _projectsDirController.dispose();
    _fontsDirController.dispose();
    _gcsKeyPathController.dispose();
    _bucketController.dispose();
    _prefixController.dispose();
    super.dispose();
  }

  Future<void> _pickProjectsDir() async {
    final result = await FilePicker.platform.getDirectoryPath(
      dialogTitle: 'Chọn Thư Mục Cha Chứa Các Dự Án (assets/ hoặc Folder ngoài)',
    );
    if (result != null && result.isNotEmpty) {
      setState(() => _projectsDirController.text = result);
    }
  }

  Future<void> _pickFontsDir() async {
    final result = await FilePicker.platform.getDirectoryPath(
      dialogTitle: 'Chọn Thư Mục Chứa Font Chữ (.ttf, .otf, .ttc)',
    );
    if (result != null && result.isNotEmpty) {
      setState(() => _fontsDirController.text = result);
    }
  }

  Future<void> _pickGcsKeyFile() async {
    final result = await FilePicker.platform.pickFiles(
      dialogTitle: 'Chọn file Service Account Key JSON của Google Cloud Storage (gcp-key.json / gcs-key.json)',
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (result != null && result.files.single.path != null) {
      final path = result.files.single.path!;
      setState(() {
        _gcsKeyPathController.text = path;
        _gcpTestResult = null;
      });
      _discoverGcs(path, showFeedback: true);
    }
  }

  Future<void> _discoverGcs(
    String keyPath, {
    String? targetBucket,
    bool showFeedback = false,
    bool showDialogResult = false,
  }) async {
    final cleanKey = keyPath.trim();
    if (cleanKey.isEmpty) {
      if (showFeedback && mounted) {
        final c = context.colors;
        final t = context.text;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '⚠️ Vui lòng chọn hoặc nhập đường dẫn file Service Account Key JSON trước.',
              style: t.body.copyWith(color: c.text),
            ),
            backgroundColor: c.danger,
            duration: const Duration(seconds: 2),
          ),
        );
      }
      return;
    }

    setState(() {
      _isTestingGcp = true;
      _isDiscoveringGcs = true;
    });

    final args = ['discover', '--key', cleanKey];
    final bucketToQuery = (targetBucket != null && targetBucket.isNotEmpty)
        ? targetBucket
        : _bucketController.text.trim();
    if (bucketToQuery.isNotEmpty) {
      args.addAll(['--bucket', bucketToQuery]);
    }

    try {
      final res = await PythonBridge.runScript(
        'storage.py',
        args,
        jobId: 'gcs_discover_${DateTime.now().millisecondsSinceEpoch}',
      );

      String? jsonStr;
      for (final line in res.stdoutLines) {
        final t = line.trim();
        if (t.startsWith('{') && t.endsWith('}')) {
          jsonStr = t;
          break;
        }
      }

      if (jsonStr != null) {
        final data = jsonDecode(jsonStr) as Map<String, dynamic>;
        final success = data['success'] == true;
        if (success) {
          final buckets = (data['buckets'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [];
          final prefixes = (data['prefixes'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [];
          final currentBucket = data['current_bucket']?.toString() ?? '';
          final canList = data['can_list_buckets'] == true;
          final projectId = data['project_id']?.toString() ?? '';
          final clientEmail = data['client_email']?.toString() ?? '';

          if (mounted) {
            setState(() {
              _availableBuckets = buckets;
              _availablePrefixes = prefixes;
              _canListBuckets = canList;

              if (_bucketController.text.trim().isEmpty && currentBucket.isNotEmpty) {
                _bucketController.text = currentBucket;
              } else if (_bucketController.text.trim().isEmpty && projectId.isNotEmpty) {
                _bucketController.text = projectId;
              }

              if (_prefixController.text.trim().isEmpty && prefixes.isNotEmpty) {
                _prefixController.text = prefixes.first;
              }

              _gcpTestResult = GcpTestResult(
                success: true,
                message: canList
                    ? 'Kết nối GCS thành công! Đã tìm thấy ${buckets.length} buckets & ${prefixes.length} thư mục.'
                    : 'Kết nối GCS thành công! Đã tải ${prefixes.length} thư mục trong bucket.',
                projectId: projectId,
                clientEmail: clientEmail,
              );
            });

            if (showFeedback && mounted) {
              final c = context.colors;
              final t = context.text;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    '🟢 Đã quét thành công GCS! Bucket: ${_bucketController.text} (${prefixes.length} thư mục)',
                    style: t.bodyStrong.copyWith(color: c.onAccent),
                  ),
                  backgroundColor: c.success,
                  duration: const Duration(seconds: 2),
                ),
              );
            }

            if (showDialogResult && mounted) {
              _showGcpResultDialog(_gcpTestResult!);
            }
          }
        } else {
          final errorMsg = data['error']?.toString() ?? 'Không thể kết nối đến GCS.';
          final errResult = GcpTestResult(
            success: false,
            message: errorMsg,
          );
          if (mounted) {
            setState(() => _gcpTestResult = errResult);
            if (showFeedback) {
              final c = context.colors;
              final t = context.text;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('❌ Lỗi GCS: $errorMsg', style: t.body.copyWith(color: c.text)),
                  backgroundColor: c.danger,
                  duration: const Duration(seconds: 3),
                ),
              );
            }
            if (showDialogResult) {
              _showGcpResultDialog(errResult);
            }
          }
        }
      } else {
        final fallback = await GcpConnectionTester.testKeyFile(cleanKey);
        if (mounted) {
          setState(() => _gcpTestResult = fallback);
          if (showDialogResult) {
            _showGcpResultDialog(fallback);
          }
        }
      }
    } catch (e) {
      final errResult = GcpTestResult(
        success: false,
        message: 'Lỗi thực thi kiểm tra GCS: $e',
      );
      if (mounted) {
        setState(() => _gcpTestResult = errResult);
        if (showDialogResult) {
          _showGcpResultDialog(errResult);
        }
      }
    } finally {
      if (mounted) {
        setState(() {
          _isTestingGcp = false;
          _isDiscoveringGcs = false;
        });
      }
    }
  }

  void _showGcpResultDialog(GcpTestResult res) {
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
              res.success ? 'Kết Nối GCP Hợp Lệ' : 'Kiểm Tra GCP Thất Bại',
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
            if (res.success) ...[
              Divider(color: c.border, height: AppSpace.xl),
              _buildGcpInfoLine('Project ID:', res.projectId ?? ''),
              const SizedBox(height: AppSpace.xs),
              _buildGcpInfoLine('Service Account:', res.clientEmail ?? ''),
              const SizedBox(height: AppSpace.xs),
              _buildGcpInfoLine('GCS Bucket:', _bucketController.text),
              const SizedBox(height: AppSpace.xs),
              _buildGcpInfoLine('Base Prefix:', _prefixController.text),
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

  Widget _buildGcpInfoLine(String label, String value) {
    final c = context.colors;
    final t = context.text;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 120,
          child: Text(label, style: t.label.copyWith(color: c.textSecondary, fontWeight: FontWeight.w600)),
        ),
        Expanded(
          child: SelectableText(
            value,
            style: t.mono(size: 11, color: c.text),
          ),
        ),
      ],
    );
  }

  Future<void> _saveSetupPathsOnly() async {
    final pDir = _projectsDirController.text.trim();
    final fDir = _fontsDirController.text.trim();
    final gcsKey = _gcsKeyPathController.text.trim();
    final bucket = _bucketController.text.trim();
    final prefix = _prefixController.text.trim();

    if (pDir.isNotEmpty) {
      await ref.read(projectsDirProvider.notifier).setDir(pDir);
    }
    if (fDir.isNotEmpty) {
      await SetupService.setFontsDir(fDir);
      ref.invalidate(availableFontsProvider);
    }
    if (gcsKey.isNotEmpty) {
      await SetupService.setGcsKeyPath(gcsKey);
    }

    final configNotifier = ref.read(configProvider.notifier);
    configNotifier.setField((c) => c.copyWith(
      storageKeyFile: gcsKey.isNotEmpty ? gcsKey : c.storageKeyFile,
      storageBucketName: bucket.isNotEmpty ? bucket : c.storageBucketName,
      storageBasePrefix: prefix.isNotEmpty ? prefix : c.storageBasePrefix,
    ));
  }

  void _invalidateSetupProviders() {
    ref.read(cloudStorageProvider.notifier).invalidateAll();
    ref.invalidate(projectsProvider);
    ref.invalidate(modelsStatusProvider);
    ref.invalidate(availableFontsProvider);
  }

  Future<void> _saveAllSettings() async {
    setState(() => _isSaving = true);
    await _saveSetupPathsOnly();
    await ref.read(configProvider.notifier).save();
    _invalidateSetupProviders();

    setState(() => _isSaving = false);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('💾 Đã lưu cấu hình đường dẫn và cập nhật toàn hệ thống thành công!'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final modelsStatusAsync = ref.watch(modelsStatusProvider);

    return Container(
      color: c.bg,
      child: Column(
        children: [
          ToolHeaderToolbar(
            icon: Icon(Icons.settings_outlined, size: 14, color: c.textSecondary),
            title: 'Cài Đặt Hệ Thống',
            breadcrumb: 'Đường dẫn, Models AI & Cloud Storage',
            actions: [
              ConfigSaveButton(
                onBeforeSave: _saveSetupPathsOnly,
                onSaved: _invalidateSetupProviders,
              ),
            ],
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpace.lg),
              child: Align(
                alignment: Alignment.topLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // ── SECTION 0: Engine Selection Dual Mode ──
                      const SetupEngineStatusCard(),
                      const SizedBox(height: AppSpace.md),

                      // ── SECTION 1: Status Checklist ──
                      modelsStatusAsync.when(
                        data: (status) => SetupChecklistCard(
                          status: status,
                          isAiReady: _isAiReady,
                          onAiReadyChanged: (ready) {
                            setState(() => _isAiReady = ready);
                            ref.invalidate(modelsStatusProvider);
                          },
                        ),
                        loading: () => const Center(child: Padding(padding: EdgeInsets.all(AppSpace.xl), child: CircularProgressIndicator())),
                        error: (e, _) => Center(child: Text('Lỗi: $e', style: t.body.copyWith(color: c.danger))),
                      ),
                      const SizedBox(height: AppSpace.lg),

                      // ── SECTION: Hot-Patch Sidecar Engine Manager ──
                      const HotPatchManagerCard(),
                      const SizedBox(height: AppSpace.lg),

                      // ── SECTION 2: Path Settings Form ──
                      SetupPathsCard(
                        projectsDirController: _projectsDirController,
                        fontsDirController: _fontsDirController,
                        onPickProjectsDir: _pickProjectsDir,
                        onPickFontsDir: _pickFontsDir,
                      ),
                      const SizedBox(height: AppSpace.lg),

                      // ── SECTION 3: GCS Settings Form ──
                      SetupGcsCard(
                        gcsKeyPathController: _gcsKeyPathController,
                        bucketController: _bucketController,
                        prefixController: _prefixController,
                        availableBuckets: _availableBuckets,
                        availablePrefixes: _availablePrefixes,
                        canListBuckets: _canListBuckets,
                        isTestingGcp: _isTestingGcp,
                        isDiscoveringGcs: _isDiscoveringGcs,
                        gcpTestResult: _gcpTestResult,
                        onPickGcsKeyFile: _pickGcsKeyFile,
                        onDiscoverGcs: ({bool showFeedback = false, bool showDialogResult = false}) {
                          _discoverGcs(
                            _gcsKeyPathController.text.trim(),
                            targetBucket: _bucketController.text.trim(),
                            showFeedback: showFeedback,
                            showDialogResult: showDialogResult,
                          );
                        },
                        onBucketSelected: (val) {
                          _bucketController.text = val;
                          _discoverGcs(_gcsKeyPathController.text.trim(), targetBucket: val, showFeedback: true);
                        },
                        onPrefixSelected: (val) {
                          setState(() => _prefixController.text = val);
                        },
                        onReloadSettings: () {
                          _loadSettings();
                          ref.invalidate(modelsStatusProvider);
                          ref.invalidate(projectsProvider);
                        },
                        onSaveSettings: _saveAllSettings,
                        isSaving: _isSaving,
                      ),
                    ],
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
