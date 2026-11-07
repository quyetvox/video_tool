import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../../../core/app_colors.dart';
import '../../../../core/providers.dart';
import '../../../../core/python_bridge.dart';
import '../../../../models/job_info.dart';
import '../../../../utils/app_path_utils.dart';
import '../../../../widgets/app_kit.dart';
import '../models/html_to_video_models.dart';

enum HtmlBatchStatus { pending, running, completed, failed, stopped }

class HtmlBatchItem {
  final String id;
  final String htmlPath;
  String scriptPath;
  String outputPath;
  String resolution;
  bool isShorts9x16;
  HtmlBatchStatus status;
  double progress;
  String statusMessage;
  String? error;

  HtmlBatchItem({
    required this.id,
    required this.htmlPath,
    required this.scriptPath,
    required this.outputPath,
    this.resolution = '1920x1080',
    this.isShorts9x16 = false,
    this.status = HtmlBatchStatus.pending,
    this.progress = 0.0,
    this.statusMessage = 'Đang chờ',
    this.error,
  });

  String get htmlName => p.basename(htmlPath);
  String get scriptName => scriptPath.isNotEmpty ? p.basename(scriptPath) : '';
  String get outputName => p.basename(outputPath);
}

class HtmlBatchConvertDialog extends ConsumerStatefulWidget {
  const HtmlBatchConvertDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const HtmlBatchConvertDialog(),
    );
  }

  @override
  ConsumerState<HtmlBatchConvertDialog> createState() => _HtmlBatchConvertDialogState();
}

class _HtmlBatchConvertDialogState extends ConsumerState<HtmlBatchConvertDialog> {
  final List<HtmlBatchItem> _queue = [];
  bool _isProcessing = false;
  bool _shouldStop = false;
  Process? _activeProcess;
  int _currentIndex = -1;

  // Batch Configuration
  String _voice = 'vi-VN-HoaiMyNeural';
  double _speechSpeed = 1.0;
  String _resolution = '1920x1080';
  final double _fps = 30.0;
  bool _burnSubtitles = true;
  final String _numWorkers = '0';

  @override
  void dispose() {
    _activeProcess?.kill();
    super.dispose();
  }

  String? _autoDetectScript(String htmlPath) {
    final lowerName = p.basename(htmlPath).toLowerCase();
    if (lowerName.contains('9x16')) {
      // Chuẩn 9x16 Shorts không dùng kịch bản TTS
      return null;
    }

    final htmlDir = p.dirname(htmlPath);
    final stem = p.basenameWithoutExtension(htmlPath);
    final candidates = [
      'script -vi.txt',
      'script-vi.txt',
      'script_vi.txt',
      '$stem-vi.txt',
      '${stem}_vi.txt',
      'script.txt',
      '$stem.txt',
      '${stem}_script.txt',
      '${stem}_narration.txt',
      'demo_narration.txt',
      'narration.txt',
      'subtitles.txt',
    ];

    for (final name in candidates) {
      final fPath = p.join(htmlDir, name);
      if (File(fPath).existsSync()) {
        return fPath;
      }
    }

    // Quét tìm bất kỳ file -vi.txt nào trong thư mục
    try {
      final dir = Directory(htmlDir);
      if (dir.existsSync()) {
        final files = dir.listSync().whereType<File>();
        for (final f in files) {
          final fn = p.basename(f.path).toLowerCase();
          if ((fn.endsWith('.txt') || fn.endsWith('.md')) &&
              (fn.contains('-vi') || fn.contains('_vi'))) {
            return f.path;
          }
        }
        // Fallback: tìm bất kỳ file .txt nào khác trong thư mục
        for (final f in files) {
          final fn = p.basename(f.path).toLowerCase();
          if (fn.endsWith('.txt') &&
              !fn.contains('concat') &&
              !fn.contains('log') &&
              !fn.startsWith('.')) {
            return f.path;
          }
        }
      }
    } catch (_) {}

    return null;
  }

  void _addHtmlFiles(List<String> paths) {
    final Set<String> existing = _queue.map((e) => e.htmlPath).toSet();
    int addedCount = 0;

    setState(() {
      for (final pth in paths) {
        if (existing.contains(pth) || !File(pth).existsSync()) continue;
        final htmlDir = p.dirname(pth);
        final stem = p.basenameWithoutExtension(pth);
        final isShorts = stem.toLowerCase().contains('9x16');
        final detectedScript = isShorts ? '' : (_autoDetectScript(pth) ?? '');
        final outPath = p.join(htmlDir, '${stem}_rendered.mp4');

        _queue.add(HtmlBatchItem(
          id: '${DateTime.now().microsecondsSinceEpoch}_$addedCount',
          htmlPath: pth,
          scriptPath: detectedScript,
          outputPath: outPath,
          resolution: isShorts ? '1080x1920' : _resolution,
          isShorts9x16: isShorts,
        ));
        addedCount++;
      }
    });

    if (addedCount > 0) {
      _pushLog('➕ Đã thêm $addedCount tệp HTML vào hàng đợi batch.');
    }
  }

  Future<void> _pickHtmlFiles() async {
    final res = await FilePicker.platform.pickFiles(
      dialogTitle: 'Chọn danh sách file HTML cần chuyển đổi',
      type: FileType.custom,
      allowedExtensions: ['html', 'htm'],
      allowMultiple: true,
      initialDirectory: AppPathUtils.getDownloadsDirectory(),
    );

    if (res != null && res.paths.isNotEmpty) {
      final validPaths = res.paths.whereType<String>().toList();
      _addHtmlFiles(validPaths);
    }
  }

  Future<void> _scanFolderForHtml() async {
    final folderPath = await FilePicker.platform.getDirectoryPath(
      dialogTitle: 'Chọn thư mục chứa các file HTML & script',
      initialDirectory: AppPathUtils.getDownloadsDirectory(),
    );

    if (folderPath == null || folderPath.isEmpty) return;

    final dir = Directory(folderPath);
    if (!dir.existsSync()) return;

    final List<String> htmlFiles = [];
    try {
      final entities = dir.listSync(recursive: true, followLinks: false);
      for (final entity in entities) {
        if (entity is File) {
          final ext = p.extension(entity.path).toLowerCase();
          if (ext == '.html' || ext == '.htm') {
            final lowerPath = entity.path.toLowerCase();
            // Skip hidden, git, cache, node_modules dirs
            if (lowerPath.contains('/.') ||
                lowerPath.contains(r'\.') ||
                lowerPath.contains('node_modules') ||
                lowerPath.contains('__pycache__')) {
              continue;
            }
            htmlFiles.add(entity.path);
          }
        }
      }
    } catch (e) {
      _pushLog('❌ Lỗi khi quét thư mục: $e', type: 'system-error');
      return;
    }

    if (htmlFiles.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Không tìm thấy file .html nào trong thư mục đã chọn!')),
        );
      }
      return;
    }

    _addHtmlFiles(htmlFiles);
  }

  Future<void> _pickScriptForItem(HtmlBatchItem item) async {
    final initialDir = item.scriptPath.isNotEmpty && File(item.scriptPath).existsSync()
        ? p.dirname(item.scriptPath)
        : p.dirname(item.htmlPath);

    final res = await FilePicker.platform.pickFiles(
      dialogTitle: 'Chọn kịch bản cho ${item.htmlName}',
      type: FileType.custom,
      allowedExtensions: ['txt', 'md'],
      initialDirectory: initialDir,
    );

    if (res != null && res.files.single.path != null) {
      setState(() {
        item.scriptPath = res.files.single.path!;
      });
    }
  }

  void _pushLog(String text, {String type = 'stdout'}) {
    final now = DateTime.now();
    final timeStr =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
    ref.read(logBufferProvider.notifier).add(
      LogEntry(
        id: '${now.microsecondsSinceEpoch}',
        type: type,
        text: text,
        time: timeStr,
        jobId: 'html_batch',
      ),
    );
  }

  Future<void> _startBatchProcessing() async {
    if (_queue.isEmpty || _isProcessing) return;

    setState(() {
      _isProcessing = true;
      _shouldStop = false;
    });

    final rootDir = PythonBridge.resolveRootDir();
    final pythonBin = PythonBridge.resolvePythonBin();
    final scriptFile = p.join(rootDir, 'py_engine', 'engine', 'features', 'render', 'html_to_mp4.py');

    int completedCount = 0;
    int failedCount = 0;

    for (int i = 0; i < _queue.length; i++) {
      if (_shouldStop) break;

      final item = _queue[i];
      if (item.status == HtmlBatchStatus.completed) continue;

      final effectiveRes = item.isShorts9x16 ? '1080x1920' : _resolution;
      final resParts = effectiveRes.split('x');
      final widthStr = resParts.isNotEmpty ? resParts[0].trim() : '1920';
      final heightStr = resParts.length > 1 ? resParts[1].trim() : '1080';

      setState(() {
        _currentIndex = i;
        item.status = HtmlBatchStatus.running;
        item.progress = 0.05;
        item.statusMessage = 'Đang khởi chạy...';
        item.error = null;
      });

      _pushLog(
        '🎬 [Batch ${i + 1}/${_queue.length}] Bắt đầu kết xuất: ${item.htmlName} ($effectiveRes) → ${item.outputName}',
        type: 'system-info',
      );

      final args = <String>[
        scriptFile,
        item.htmlPath,
        '-o',
        item.outputPath,
        '--res',
        '${widthStr}x$heightStr',
        '--fps',
        '${_fps.toInt()}',
        '--num-workers',
        _numWorkers == '0' ? 'auto' : _numWorkers,
      ];

      if (_burnSubtitles && !item.isShorts9x16 && item.scriptPath.isNotEmpty) {
        args.add('--burn-subtitles');
      } else {
        args.add('--no-subtitles');
      }

      if (!item.isShorts9x16 && item.scriptPath.isNotEmpty && File(item.scriptPath).existsSync()) {
        final isViVoice = _voice.startsWith('vi') ||
            _voice == 'gtts_vi' ||
            _voice.startsWith('custom:') ||
            _voice.startsWith('vieneu:') ||
            _voice.startsWith('rvc:') ||
            _voice.contains('ban_ghi');
        args.addAll([
          '--script',
          item.scriptPath,
          '--voice',
          _voice,
          '--speed',
          _speechSpeed.toStringAsFixed(2),
          '--lang',
          isViVoice ? 'vi' : 'en',
        ]);
      }

      try {
        final env = PythonBridge.buildEnvironment(rootDir: rootDir, pythonBin: pythonBin);

        final proc = await Process.start(pythonBin, args, workingDirectory: rootDir, environment: env);
        _activeProcess = proc;

        proc.stdout.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
          if (!mounted) return;
          final pctMatch = RegExp(r'\((\d+(?:\.\d+)?)%\)').firstMatch(line);
          setState(() {
            if (pctMatch != null) {
              final pct = double.tryParse(pctMatch.group(1)!) ?? 0.0;
              item.progress = (pct / 100.0).clamp(0.05, 0.99);
              item.statusMessage = 'Đang kết xuất: ${pct.toStringAsFixed(1)}%';
            } else if (line.contains('Đang tạo giọng đọc') ||
                line.contains('Bắt đầu chụp') ||
                line.contains('Phân chia')) {
              item.statusMessage = line.trim();
            }
          });
          _pushLog('[${item.htmlName}] $line');
        });

        proc.stderr.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
          if (!mounted) return;
          _pushLog('[${item.htmlName}] ⚠️ $line', type: 'stderr');
        });

        final exitCode = await proc.exitCode;
        _activeProcess = null;

        if (_shouldStop) {
          setState(() {
            item.status = HtmlBatchStatus.stopped;
            item.statusMessage = 'Đã dừng theo yêu cầu';
          });
          break;
        }

        if (exitCode == 0 && File(item.outputPath).existsSync()) {
          setState(() {
            item.status = HtmlBatchStatus.completed;
            item.progress = 1.0;
            item.statusMessage = 'Hoàn tất';
          });
          completedCount++;
          _pushLog('🎉 [Batch ${i + 1}/${_queue.length}] Hoàn tất: ${item.outputName}', type: 'system-success');
        } else {
          setState(() {
            item.status = HtmlBatchStatus.failed;
            item.statusMessage = 'Lỗi kết xuất (Mã: $exitCode)';
            item.error = 'Mã thoát $exitCode';
          });
          failedCount++;
          _pushLog('❌ [Batch ${i + 1}/${_queue.length}] Thất bại: ${item.htmlName}', type: 'system-error');
        }
      } catch (e) {
        _activeProcess = null;
        setState(() {
          item.status = HtmlBatchStatus.failed;
          item.statusMessage = 'Ngoại lệ: $e';
          item.error = '$e';
        });
        failedCount++;
        _pushLog('❌ Ngoại lệ khi xử lý ${item.htmlName}: $e', type: 'system-error');
      }
    }

    ref.invalidate(projectVideosProvider);

    if (mounted) {
      setState(() {
        _isProcessing = false;
        _currentIndex = -1;
      });
      _pushLog(
        '🏁 Kết thúc chuyển đổi batch. Hoàn thành: $completedCount | Lỗi: $failedCount',
        type: 'system-info',
      );
    }
  }

  void _stopBatchProcessing() {
    setState(() => _shouldStop = true);
    _activeProcess?.kill();
    _activeProcess = null;
    _pushLog('🛑 Đang yêu cầu dừng tiến trình batch...', type: 'system-info');
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final customVoices = ref.watch(enabledCustomVoicesProvider);

    final completedItems = _queue.where((e) => e.status == HtmlBatchStatus.completed).length;
    final totalItems = _queue.length;
    final overallProgress = totalItems > 0 ? (completedItems / totalItems) : 0.0;

    return Dialog(
      backgroundColor: c.background,
      insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: c.border),
      ),
      child: Container(
        width: 1060,
        height: 680,
        decoration: BoxDecoration(
          color: c.background,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            // Header Bar
            _buildDialogHeader(c),
            const Divider(height: 1),

            // Top Action & Global Settings Bar
            _buildBatchToolbar(c, customVoices),
            const Divider(height: 1),

            // Table Body
            Expanded(
              child: _queue.isEmpty ? _buildEmptyState(c) : _buildQueueList(c),
            ),
            const Divider(height: 1),

            // Footer Bar
            _buildFooterBar(c, completedItems, totalItems, overallProgress),
          ],
        ),
      ),
    );
  }

  Widget _buildDialogHeader(AppFallbackPalette c) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      decoration: BoxDecoration(
        color: c.surfaceDark,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: c.primary.withOpacity(0.12),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Icon(Icons.playlist_play_rounded, size: 20, color: c.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Chuyển Đổi Hàng Loạt HTML & Script sang MP4',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.bold,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Tự động nhận diện file script -vi.txt trong cùng thư mục với file HTML để kết xuất video có thuyết minh & phụ đề.',
                  style: TextStyle(
                    fontSize: 11,
                    color: c.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          AppIconButton(
            icon: Icons.close_rounded,
            tooltip: 'Đóng',
            onPressed: () {
              if (_isProcessing) {
                _stopBatchProcessing();
              }
              Navigator.of(context).pop();
            },
          ),
        ],
      ),
    );
  }

  Widget _buildBatchToolbar(AppFallbackPalette c, List<dynamic> customVoices) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: c.surface,
      child: Row(
        children: [
          AppButton.primary(
            icon: Icons.add_circle_outline_rounded,
            label: 'Thêm Tệp HTML',
            height: 32,
            onPressed: _isProcessing ? null : _pickHtmlFiles,
          ),
          const SizedBox(width: 8),
          AppButton.outlined(
            icon: Icons.folder_copy_outlined,
            label: 'Quét Thư Mục',
            height: 32,
            onPressed: _isProcessing ? null : _scanFolderForHtml,
          ),
          if (_queue.isNotEmpty) ...[
            const SizedBox(width: 8),
            AppButton.ghost(
              icon: Icons.clear_all_rounded,
              label: 'Xóa Danh Sách',
              height: 32,
              onPressed: _isProcessing ? null : () => setState(() => _queue.clear()),
            ),
          ],
          const Spacer(),

          // Batch Voice Selection
          SizedBox(
            width: 210,
            child: AppDropdown<String>(
              label: 'Giọng Đọc TTS',
              value: _voice,
              items: [
                ...customVoices.map((cv) => DropdownMenuItem(
                      value: cv.fullId as String,
                      child: Text('✨ ${cv.name} (VieNeu)', overflow: TextOverflow.ellipsis),
                    )),
                ...kHtmlVoicePresets.entries.map((e) => DropdownMenuItem(
                      value: e.value,
                      child: Text(e.key, overflow: TextOverflow.ellipsis),
                    )),
              ],
              onChanged: (v) {
                if (!_isProcessing && v != null) setState(() => _voice = v);
              },
            ),
          ),
          const SizedBox(width: 8),

          // Speed
          SizedBox(
            width: 90,
            child: AppDropdown<double>(
              label: 'Tốc Độ',
              value: _speechSpeed,
              items: const [0.8, 0.9, 1.0, 1.1, 1.2, 1.25, 1.5]
                  .map((s) => DropdownMenuItem(value: s, child: Text('${s}x')))
                  .toList(),
              onChanged: (v) {
                if (!_isProcessing && v != null) setState(() => _speechSpeed = v);
              },
            ),
          ),
          const SizedBox(width: 8),

          // Resolution
          SizedBox(
            width: 140,
            child: AppDropdown<String>(
              label: 'Khung Hình',
              value: _resolution,
              items: const [
                DropdownMenuItem(value: '1920x1080', child: Text('1080p (16:9)')),
                DropdownMenuItem(value: '1080x1920', child: Text('Shorts (9:16)')),
                DropdownMenuItem(value: '1080x1080', child: Text('Vuông (1:1)')),
                DropdownMenuItem(value: '1280x720', child: Text('720p (16:9)')),
                DropdownMenuItem(value: '3840x2160', child: Text('4K (16:9)')),
              ],
              onChanged: (v) {
                if (!_isProcessing && v != null) setState(() => _resolution = v);
              },
            ),
          ),
          const SizedBox(width: 8),

          // Burn Subtitles Checkbox
          InkWell(
            onTap: _isProcessing ? null : () => setState(() => _burnSubtitles = !_burnSubtitles),
            borderRadius: BorderRadius.circular(6),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: _burnSubtitles ? c.primary.withOpacity(0.12) : c.surfaceDark,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: _burnSubtitles ? c.primary.withOpacity(0.4) : c.border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _burnSubtitles ? Icons.subtitles_rounded : Icons.subtitles_off_rounded,
                    size: 15,
                    color: _burnSubtitles ? c.primary : c.textSecondary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Phụ đề',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: _burnSubtitles ? c.primary : c.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(AppFallbackPalette c) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: c.surfaceDark,
              shape: BoxShape.circle,
              border: Border.all(color: c.border),
            ),
            child: Icon(Icons.queue_play_next_rounded, size: 40, color: c.textMuted),
          ),
          const SizedBox(height: 16),
          Text(
            'Chưa có file HTML nào trong danh sách chuyển đổi',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: c.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Nhấn "Thêm Tệp HTML" hoặc "Quét Thư Mục" để tự động nhận diện file script -vi.txt đi kèm.',
            style: TextStyle(fontSize: 12, color: c.textSecondary),
          ),
          const SizedBox(height: 18),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppButton.primary(
                icon: Icons.add_rounded,
                label: 'Chọn Tệp HTML',
                height: 34,
                onPressed: _pickHtmlFiles,
              ),
              const SizedBox(width: 10),
              AppButton.outlined(
                icon: Icons.folder_open_rounded,
                label: 'Quét Thư Mục',
                height: 34,
                onPressed: _scanFolderForHtml,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQueueList(AppFallbackPalette c) {
    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      itemCount: _queue.length,
      separatorBuilder: (_, __) => const SizedBox(height: 6),
      itemBuilder: (context, index) {
        final item = _queue[index];
        final isCurrentItem = _currentIndex == index;
        final isItemRunning = item.status == HtmlBatchStatus.running || isCurrentItem;
        final hasScript = item.scriptPath.isNotEmpty;

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: isItemRunning ? c.primary.withOpacity(0.06) : c.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isItemRunning
                  ? c.primary.withOpacity(0.4)
                  : (item.status == HtmlBatchStatus.completed ? c.statusCompleted.withOpacity(0.3) : c.border),
            ),
          ),
          child: Row(
            children: [
              // Index
              SizedBox(
                width: 28,
                child: Text(
                  '${index + 1}.',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: c.textMuted,
                  ),
                ),
              ),

              // Status Icon / Spinner
              _buildStatusIndicator(c, item),
              const SizedBox(width: 10),

              // HTML Info
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.html_rounded, size: 14, color: c.primary),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            item.htmlName,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: c.textPrimary,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                          decoration: BoxDecoration(
                            color: item.isShorts9x16
                                ? Colors.cyan.withOpacity(0.15)
                                : c.primary.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(3),
                          ),
                          child: Text(
                            item.isShorts9x16 ? '9:16' : '16:9',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                              color: item.isShorts9x16 ? Colors.cyanAccent : c.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      p.dirname(item.htmlPath),
                      style: TextStyle(fontSize: 10, color: c.textMuted),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),

              // Script Info
              Expanded(
                flex: 3,
                child: Row(
                  children: [
                    if (item.isShorts9x16) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.cyan.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: Colors.cyan.withOpacity(0.3), width: 0.8),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.flash_on_rounded, size: 12, color: Colors.cyanAccent),
                            SizedBox(width: 4),
                            Text(
                              'Không cần kịch bản (9x16)',
                              style: TextStyle(fontSize: 10, color: Colors.cyanAccent),
                            ),
                          ],
                        ),
                      ),
                    ] else if (hasScript) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: c.statusCompletedBg,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: c.statusCompleted.withOpacity(0.4), width: 0.8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.check_circle_outline_rounded, size: 12, color: c.statusCompleted),
                            const SizedBox(width: 4),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 160),
                              child: Text(
                                item.scriptName,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: c.statusCompleted,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 4),
                      AppIconButton(
                        icon: Icons.edit_note_rounded,
                        tooltip: 'Đổi kịch bản',
                        size: 13,
                        buttonSize: 22,
                        onPressed: _isProcessing ? null : () => _pickScriptForItem(item),
                      ),
                    ] else ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: c.surfaceDark,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: c.border, width: 0.8),
                        ),
                        child: Text(
                          'Không có script',
                          style: TextStyle(fontSize: 10, color: c.textMuted),
                        ),
                      ),
                      const SizedBox(width: 4),
                      AppButton.ghost(
                        icon: Icons.add_rounded,
                        label: 'Gán Script',
                        height: 22,
                        onPressed: _isProcessing ? null : () => _pickScriptForItem(item),
                      ),
                    ],
                  ],
                ),
              ),

              // Output / Progress Status
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (isItemRunning) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: LinearProgressIndicator(
                          value: item.progress,
                          minHeight: 4,
                          backgroundColor: c.surfaceDark,
                          valueColor: AlwaysStoppedAnimation<Color>(c.primary),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        item.statusMessage,
                        style: TextStyle(fontSize: 10, color: c.primary, fontWeight: FontWeight.w500),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ] else ...[
                      Text(
                        item.statusMessage,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: item.status == HtmlBatchStatus.completed
                              ? c.statusCompleted
                              : (item.status == HtmlBatchStatus.failed ? c.statusFailed : c.textSecondary),
                        ),
                      ),
                      if (item.error != null)
                        Text(
                          item.error!,
                          style: TextStyle(fontSize: 9.5, color: c.statusFailed),
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ],
                ),
              ),

              // Actions
              if (item.status == HtmlBatchStatus.completed) ...[
                AppIconButton(
                  icon: Icons.play_circle_outline_rounded,
                  tooltip: 'Xem video',
                  size: 14,
                  buttonSize: 26,
                  color: c.primary,
                  onPressed: () {
                    if (Platform.isMacOS) {
                      Process.run('open', [item.outputPath]);
                    } else if (Platform.isWindows) {
                      Process.run('explorer', [item.outputPath]);
                    }
                  },
                ),
                const SizedBox(width: 4),
                AppIconButton(
                  icon: Icons.folder_open_rounded,
                  tooltip: 'Mở thư mục video',
                  size: 14,
                  buttonSize: 26,
                  onPressed: () => AppPathUtils.openLocalFolder(item.outputPath, revealFile: true),
                ),
                const SizedBox(width: 4),
              ],
              AppIconButton(
                icon: Icons.delete_outline_rounded,
                tooltip: 'Xóa khỏi danh sách',
                size: 14,
                buttonSize: 26,
                onPressed: isItemRunning ? null : () => setState(() => _queue.removeAt(index)),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildStatusIndicator(AppFallbackPalette c, HtmlBatchItem item) {
    switch (item.status) {
      case HtmlBatchStatus.running:
        return SizedBox(
          width: 14,
          height: 14,
          child: CircularProgressIndicator(strokeWidth: 2, valueColor: AlwaysStoppedAnimation<Color>(c.primary)),
        );
      case HtmlBatchStatus.completed:
        return Icon(Icons.check_circle_rounded, size: 16, color: c.statusCompleted);
      case HtmlBatchStatus.failed:
        return Icon(Icons.error_outline_rounded, size: 16, color: c.statusFailed);
      case HtmlBatchStatus.stopped:
        return Icon(Icons.pause_circle_outline_rounded, size: 16, color: c.textMuted);
      case HtmlBatchStatus.pending:
      default:
        return Icon(Icons.schedule_rounded, size: 16, color: c.textMuted);
    }
  }

  Widget _buildFooterBar(
    AppFallbackPalette c,
    int completed,
    int total,
    double progress,
  ) {
    final firstCompletedOrTarget = _queue.firstWhere(
      (e) => e.status == HtmlBatchStatus.completed,
      orElse: () => _queue.isNotEmpty ? _queue.first : HtmlBatchItem(id: '', htmlPath: '', scriptPath: '', outputPath: ''),
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      decoration: BoxDecoration(
        color: c.surfaceDark,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(12)),
      ),
      child: Row(
        children: [
          // Summary
          Text(
            'Tổng cộng: $total mục  •  Đã xong: $completed  •  Chờ: ${total - completed}',
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: c.textSecondary),
          ),
          const SizedBox(width: 16),

          // Overall progress
          if (_isProcessing) ...[
            Expanded(
              child: Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 6,
                        backgroundColor: c.surface,
                        valueColor: AlwaysStoppedAnimation<Color>(c.primary),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '${(progress * 100).toStringAsFixed(0)}%',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: c.primary),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
          ] else
            const Spacer(),

          // Open Output Folder (Default to Downloads if empty)
          AppButton.secondary(
            icon: Icons.folder_special_outlined,
            label: 'Mở Thư Mục Xuất',
            height: 34,
            onPressed: () {
              final target = firstCompletedOrTarget.outputPath.isNotEmpty
                  ? firstCompletedOrTarget.outputPath
                  : AppPathUtils.getDownloadsDirectory();
              AppPathUtils.openLocalFolder(target, revealFile: false);
            },
          ),
          const SizedBox(width: 8),

          // Start / Stop Button
          if (_isProcessing)
            AppButton.danger(
              icon: Icons.stop_rounded,
              label: 'Dừng Chuyển Đổi',
              height: 34,
              onPressed: _stopBatchProcessing,
            )
          else
            AppButton.primary(
              icon: Icons.play_arrow_rounded,
              label: 'Bắt Đầu Chuyển Đổi (${_queue.length})',
              height: 34,
              onPressed: _queue.isNotEmpty ? _startBatchProcessing : null,
            ),
        ],
      ),
    );
  }
}
