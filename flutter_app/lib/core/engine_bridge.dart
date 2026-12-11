import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import 'engine_resolver.dart';
import 'license_service.dart';
import 'project_manager.dart';
import 'python_bridge.dart';

class EngineBridge {
  static final Map<String, Process> _runningProcesses = {};
  static final Map<String, String> _activeRpcRequests = {};
  static final StreamController<Map<String, dynamic>> _longVideoEvents =
      StreamController<Map<String, dynamic>>.broadcast();
  static final StreamController<Map<String, dynamic>> _stepEvents =
      StreamController<Map<String, dynamic>>.broadcast();

  /// Stream to listen for Long Video orchestration events (initialized, progress, completed)
  static Stream<Map<String, dynamic>> get longVideoEvents => _longVideoEvents.stream;

  /// Stream to listen for pipeline step events (step_id, status, job_completed)
  static Stream<Map<String, dynamic>> get stepEvents => _stepEvents.stream;

  /// Runs the video translation pipeline dynamically using the Sidecar Engine (Hot-Patch capable).
  static Future<JobResult> runNativePipeline(
    String videoPath, {
    String? jobId,
    String? projectId,
    Map<String, dynamic>? configOverride,
    bool? isOcrOnly,
    bool? isVoice,
    bool? forceRetranslate,
    bool? longVideo,
    double? chunkDurationMin,
  }) async {
    PythonBridge.onStopExternalJob = cancelJob;
    final rootDirStr = PythonBridge.resolveRootDir();
    final projectPaths = ProjectManager.resolveProjectPaths(
      videoPath,
      rootDirOverride: Directory(rootDirStr),
    );
    final resolvedVideo = ProjectManager.resolveSourceVideo(
      videoPath,
      projectDir: projectPaths.projectDir,
    );
    final actualJobId = jobId ?? ProjectManager.getJobId(resolvedVideo.path);

    final target = EngineResolver.resolveEngine();
    _logToFlutterBridge(actualJobId, 'system-info', '🚀 [Sidecar Engine] Nguồn: ${target.source} (${target.executable})');
    _logToFlutterBridge(actualJobId, 'system-info', '📁 Video: ${resolvedVideo.absolute.path}');
    _logToFlutterBridge(actualJobId, 'system-info', '📂 Dự án: ${projectPaths.projectDir.path}');

    bool useLongVideoChunking = false;
    if (longVideo == true) {
      final currentLicense = await LicenseService.loadSavedLicense();
      if (currentLicense.canUseLongVideoChunking) {
        useLongVideoChunking = true;
      } else {
        _logToFlutterBridge(
          actualJobId,
          'warning',
          '⚠️ [License Gating] Gói Creator không hỗ trợ phân đoạn video siêu dài. Chuyển sang chế độ dịch đơn khối thông thường.',
        );
      }
    }

    if (PythonBridge.isDaemonEnabled) {
      final rpcMethod = useLongVideoChunking ? 'translate_long' : 'translate';
      final rpcParams = <String, dynamic>{
        'project_dir': projectPaths.projectDir.path,
        'video_path': resolvedVideo.absolute.path,
        'job_id': actualJobId,
        if (projectId != null) 'project_id': projectId,
        if (isVoice != null) 'voice': isVoice,
        if (isOcrOnly != null) 'ocr_only': isOcrOnly,
        if (forceRetranslate == true) 'force_translate': true,
        if (configOverride != null) 'config_override': configOverride,
        if (useLongVideoChunking) 'force_chunk': true,
        if (useLongVideoChunking && chunkDurationMin != null && chunkDurationMin > 0)
          'chunk_mins': double.parse(chunkDurationMin.toStringAsFixed(1)),
      };

      final rpcResult = await _runDaemonRpc(
        method: rpcMethod,
        params: rpcParams,
        actualJobId: actualJobId,
      );
      if (rpcResult != null) {
        return rpcResult;
      }
    }

    if (target.isProcess &&
        target.executable.isNotEmpty &&
        (target.source == 'dev_source' || File(target.executable).existsSync())) {
      final args = <String>[
        ...target.defaultPrefixArgs,
        'translate',
        projectPaths.projectDir.path,
        resolvedVideo.absolute.path,
        '--json',
      ];

      if (isVoice == true) {
        args.add('--voice');
      } else if (isOcrOnly == true) {
        args.add('--ocr-only');
      }

      if (forceRetranslate == true) {
        args.add('--force-translate');
      }

      if (useLongVideoChunking) {
        args.add('--force-chunk');
        if (chunkDurationMin != null && chunkDurationMin > 0) {
          args.addAll(['--chunk-mins', chunkDurationMin.toStringAsFixed(1)]);
        }
      }

      return _runFallbackCliProcess(
        target: target,
        args: args,
        actualJobId: actualJobId,
        rootDirStr: rootDirStr,
      );
    }

    final errorMsg = 'Không tìm thấy Engine thực thi (${target.executable})';
    _logToFlutterBridge(actualJobId, 'system-error', errorMsg);
    return JobResult(
      jobId: actualJobId,
      exitCode: -1,
      success: false,
      error: errorMsg,
    );
  }

  /// Convenience alias for translateVideo matching GUI calling conventions
  static Future<JobResult> translateVideo(
    String videoPath, {
    bool? ocrOnly,
    bool? voice,
    String? jobId,
    String? projectId,
    Map<String, dynamic>? configOverride,
    bool? longVideo,
    double? chunkDurationMin,
  }) =>
      runNativePipeline(
        videoPath,
        jobId: jobId,
        projectId: projectId,
        configOverride: configOverride,
        isOcrOnly: ocrOnly,
        isVoice: voice,
        longVideo: longVideo,
        chunkDurationMin: chunkDurationMin,
      );

  /// Resumes a failed or interrupted job from its last completed step.
  static Future<JobResult> resumeJob(
    String videoPathOrJobId, {
    String? jobId,
    String? projectId,
    Map<String, dynamic>? configOverride,
    bool? forceRetranslate,
  }) async {
    PythonBridge.onStopExternalJob = cancelJob;
    final rootDirStr = PythonBridge.resolveRootDir();

    final looksLikePath = videoPathOrJobId.contains('/') ||
        videoPathOrJobId.contains(r'\') ||
        File(videoPathOrJobId).existsSync() ||
        p.extension(videoPathOrJobId).isNotEmpty;

    final ProjectPaths projectPaths;
    final String workspaceJobId;
    String? resolvedVideoPath;

    if (looksLikePath) {
      projectPaths = ProjectManager.resolveProjectPaths(
        videoPathOrJobId,
        rootDirOverride: Directory(rootDirStr),
      );
      final resolvedVideo = ProjectManager.resolveSourceVideo(
        videoPathOrJobId,
        projectDir: projectPaths.projectDir,
      );
      resolvedVideoPath = resolvedVideo.absolute.path;
      workspaceJobId = ProjectManager.getJobId(resolvedVideo.path);
    } else {
      final projectBase = projectId != null && projectId.isNotEmpty
          ? p.join(rootDirStr, 'resources', projectId)
          : rootDirStr;
      projectPaths = ProjectManager.resolveProjectPaths(
        projectBase,
        rootDirOverride: Directory(rootDirStr),
      );
      workspaceJobId = videoPathOrJobId.startsWith('job_')
          ? videoPathOrJobId
          : 'job_$videoPathOrJobId';
    }

    final actualJobId = jobId ?? workspaceJobId;
    final target = EngineResolver.resolveEngine();

    _logToFlutterBridge(
      actualJobId,
      'system-info',
      '🔄 [Resume Job] Khôi phục tiến trình: $workspaceJobId (${projectPaths.projectDir.path})',
    );

    if (PythonBridge.isDaemonEnabled) {
      final rpcParams = <String, dynamic>{
        'project_dir': projectPaths.projectDir.path,
        'job_id': workspaceJobId,
        'target': videoPathOrJobId,
        if (resolvedVideoPath != null) 'video_path': resolvedVideoPath,
        if (projectId != null) 'project_id': projectId,
        if (forceRetranslate == true) 'force_translate': true,
        if (configOverride != null) 'config_override': configOverride,
      };

      final rpcResult = await _runDaemonRpc(
        method: 'resume',
        params: rpcParams,
        actualJobId: actualJobId,
      );
      if (rpcResult != null) {
        return rpcResult;
      }
    }

    if (target.isProcess &&
        target.executable.isNotEmpty &&
        (target.source == 'dev_source' || File(target.executable).existsSync())) {
      final args = <String>[
        ...target.defaultPrefixArgs,
        'resume',
        projectPaths.projectDir.path,
        workspaceJobId,
        '--json',
      ];

      return _runFallbackCliProcess(
        target: target,
        args: args,
        actualJobId: actualJobId,
        rootDirStr: rootDirStr,
      );
    }

    final errorMsg = 'Không tìm thấy Engine thực thi (${target.executable})';
    _logToFlutterBridge(actualJobId, 'system-error', errorMsg);
    return JobResult(
      jobId: actualJobId,
      exitCode: -1,
      success: false,
      error: errorMsg,
    );
  }

  /// Merges long video chunks and master subtitles from manifest
  static Future<JobResult> mergeLongVideo(
    String videoPath, {
    String? projectId,
  }) async {
    PythonBridge.onStopExternalJob = cancelJob;
    final rootDirStr = PythonBridge.resolveRootDir();
    final projectPaths = ProjectManager.resolveProjectPaths(
      videoPath,
      rootDirOverride: Directory(rootDirStr),
    );
    final resolvedVideo = ProjectManager.resolveSourceVideo(
      videoPath,
      projectDir: projectPaths.projectDir,
    );
    final target = EngineResolver.resolveEngine();
    final jobId = 'merge_${ProjectManager.getJobId(resolvedVideo.path)}';

    _logToFlutterBridge(jobId, 'system-info', '🔗 Đang ghép nối các đoạn video dài: ${resolvedVideo.path}');

    if (PythonBridge.isDaemonEnabled) {
      final rpcResult = await _runDaemonRpc(
        method: 'merge_long',
        params: {
          'project_dir': projectPaths.projectDir.path,
          'input_video': resolvedVideo.absolute.path,
          'video_path': resolvedVideo.absolute.path,
          'job_id': jobId,
          if (projectId != null) 'project_id': projectId,
        },
        actualJobId: jobId,
      );
      if (rpcResult != null) {
        return rpcResult;
      }
    }

    if (target.isProcess &&
        target.executable.isNotEmpty &&
        (target.source == 'dev_source' || File(target.executable).existsSync())) {
      final args = <String>[
        ...target.defaultPrefixArgs,
        'merge-long',
        projectPaths.projectDir.path,
        resolvedVideo.absolute.path,
        '--json',
      ];

      try {
        final env = PythonBridge.buildEnvironment(
          rootDir: rootDirStr,
          pythonBin: target.executable,
        );
        final process = await Process.start(
          target.executable,
          args,
          workingDirectory: rootDirStr,
          environment: env,
        );
        _runningProcesses[jobId] = process;

        final stdoutLines = <String>[];
        final stderrLines = <String>[];

        process.stdout.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
          if (line.trim().isEmpty) return;
          stdoutLines.add(line);
          try {
            final json = jsonDecode(line) as Map<String, dynamic>;
            _handleEngineJsonEvent(jobId, json, fallbackLine: line);
          } catch (_) {
            _logToFlutterBridge(jobId, 'stdout', line);
          }
        });

        process.stderr.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
          if (line.trim().isEmpty) return;
          stderrLines.add(line);
          _logToFlutterBridge(jobId, 'stderr', line);
        });

        final exitCode = await process.exitCode;
        _runningProcesses.remove(jobId);
        final success = exitCode == 0;
        return JobResult(
          jobId: jobId,
          exitCode: exitCode,
          success: success,
          error: success ? null : (stderrLines.isNotEmpty ? stderrLines.join('\n') : 'Merge exited with code $exitCode'),
          stdoutLines: stdoutLines,
          stderrLines: stderrLines,
        );
      } catch (e) {
        _runningProcesses.remove(jobId);
        return JobResult(jobId: jobId, exitCode: 1, success: false, error: e.toString());
      }
    }
    return JobResult(jobId: jobId, exitCode: 1, success: false, error: 'Sidecar engine not available');
  }

  static Future<JobResult?> _runDaemonRpc({
    required String method,
    required Map<String, dynamic> params,
    required String actualJobId,
  }) async {
    final stdoutLines = <String>[];
    final stderrLines = <String>[];
    bool emittedJobCompleted = false;

    try {
      final stream = PythonBridge.streamRpc(
        method,
        params,
        onRequestId: (reqId) => _activeRpcRequests[actualJobId] = reqId,
      );

      Map<String, dynamic>? finalResult;

      await for (final evt in stream) {
        final eventName = evt['event']?.toString() ?? '';
        if (eventName == 'event.log') {
          final pMap = evt['params'] as Map<String, dynamic>? ?? {};
          final level = pMap['level']?.toString() ?? 'info';
          final stepId = pMap['step_id']?.toString();
          final message = pMap['message']?.toString() ?? pMap['line']?.toString() ?? '';
          final logType = level == 'error'
              ? 'stderr'
              : (level == 'success'
                  ? 'system-success'
                  : (level == 'warning' ? 'warning' : 'system-info'));
          if (stepId != null && stepId.isNotEmpty) {
            _stepEvents.add({
              'job_id': actualJobId,
              'step_id': stepId,
              'type': 'step_log',
            });
            _logToFlutterBridge(actualJobId, logType, '[$stepId] $message');
          } else if (message.isNotEmpty) {
            _logToFlutterBridge(actualJobId, logType, message);
          }
          if (level == 'error' && message.isNotEmpty) {
            stderrLines.add(message);
          } else if (message.isNotEmpty) {
            stdoutLines.add(message);
          }
        } else if (eventName == 'event.progress') {
          final pMap = evt['params'] as Map<String, dynamic>? ?? {};
          final normalized = Map<String, dynamic>.from(pMap);
          if (!normalized.containsKey('type')) {
            if (normalized.containsKey('chunk_id')) {
              normalized['type'] = 'long_video_progress';
            } else if (normalized.containsKey('step_id')) {
              normalized['type'] = 'progress';
            }
          }
          if (normalized['type'] == 'job_completed' || normalized['type'] == 'long_video_completed') {
            emittedJobCompleted = true;
          }
          if (normalized.containsKey('type')) {
            _handleEngineJsonEvent(actualJobId, normalized);
          } else if (normalized['message'] != null) {
            _logToFlutterBridge(actualJobId, 'system-info', normalized['message'].toString());
          }
        } else if (eventName == 'rpc.result') {
          finalResult = evt['result'] as Map<String, dynamic>? ?? {};
        }
      }

      _activeRpcRequests.remove(actualJobId);

      final result = finalResult ?? const <String, dynamic>{};
      final exitCode = (result['exit_code'] as num?)?.toInt() ??
          (result['success'] == false ? 1 : 0);
      final success = (result['success'] as bool?) ?? (exitCode == 0);

      if (result['stdout_lines'] is List) {
        stdoutLines.addAll((result['stdout_lines'] as List).map((e) => e.toString()));
      }
      if (result['stderr_lines'] is List) {
        stderrLines.addAll((result['stderr_lines'] as List).map((e) => e.toString()));
      }

      if (success && !emittedJobCompleted && (method == 'translate' || method == 'translate_long' || method == 'resume')) {
        _stepEvents.add({'job_id': actualJobId, 'type': 'job_completed'});
        _logToFlutterBridge(actualJobId, 'system-success', '🎉 Hoàn tất Job: ${result['job_id'] ?? actualJobId}');
      }

      return JobResult(
        jobId: actualJobId,
        exitCode: exitCode,
        success: success,
        error: success
            ? null
            : (result['error']?.toString() ??
                (stderrLines.isNotEmpty ? stderrLines.join('\n') : 'Engine RPC failed')),
        stdoutLines: stdoutLines,
        stderrLines: stderrLines,
      );
    } on DaemonRpcException catch (e) {
      _activeRpcRequests.remove(actualJobId);
      if (e.isTransportError || e.isMethodNotFound) {
        return null;
      }
      _logToFlutterBridge(actualJobId, 'system-error', '❌ Lỗi RPC Engine: ${e.message}');
      return JobResult(
        jobId: actualJobId,
        exitCode: -1,
        success: false,
        error: e.message,
        stdoutLines: stdoutLines,
        stderrLines: stderrLines,
      );
    } catch (_) {
      _activeRpcRequests.remove(actualJobId);
      return null;
    }
  }

  static Future<JobResult> _runFallbackCliProcess({
    required EngineExecutionTarget target,
    required List<String> args,
    required String actualJobId,
    required String rootDirStr,
  }) async {
    final stdoutLines = <String>[];
    final stderrLines = <String>[];

    try {
      final env = PythonBridge.buildEnvironment(
        rootDir: rootDirStr,
        pythonBin: target.executable,
      );
      final process = await Process.start(
        target.executable,
        args,
        workingDirectory: rootDirStr,
        environment: env,
      );

      _runningProcesses[actualJobId] = process;

      final completer = Completer<int>();

      process.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen((line) {
        stdoutLines.add(line);
        try {
          final json = jsonDecode(line) as Map<String, dynamic>;
          _handleEngineJsonEvent(actualJobId, json, fallbackLine: line);
        } catch (_) {
          _logToFlutterBridge(actualJobId, 'stdout', line);
        }
      });

      bool isInsideHarmlessTraceback = false;
      process.stderr
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen((line) {
        stderrLines.add(line);
        final trimmed = line.trim();
        final lower = trimmed.toLowerCase();

        if (lower.contains('resource_tracker') ||
            lower.contains('loky-') ||
            lower.contains('cache[rtype].remove') ||
            lower.contains('userwarning: resource_tracker') ||
            lower.contains('warnings.warn') ||
            lower.contains('unclosed file') ||
            lower.contains('keyerror: \'/loky-')) {
          isInsideHarmlessTraceback = true;
        }

        final isHarmless = isInsideHarmlessTraceback ||
            lower.contains('resource_tracker') ||
            lower.contains('userwarning') ||
            lower.contains('futurewarning') ||
            lower.contains('deprecationwarning') ||
            lower.contains('http request') ||
            lower.contains('loky-') ||
            lower.contains('ffmpeg version') ||
            lower.contains('cache[rtype]') ||
            trimmed.startsWith('Warning:') ||
            trimmed.startsWith('WARNING:') ||
            (trimmed.startsWith('Traceback (most recent call last):') && isInsideHarmlessTraceback);

        if (trimmed.isEmpty ||
            (!lower.contains('resource_tracker') &&
                !lower.contains('loky') &&
                !lower.contains('traceback') &&
                !lower.contains('cache[') &&
                !lower.contains('keyerror') &&
                !lower.contains('line '))) {
          isInsideHarmlessTraceback = false;
        }

        _logToFlutterBridge(actualJobId, isHarmless ? 'system-info' : 'stderr', line);
      });

      process.exitCode.then((code) {
        _runningProcesses.remove(actualJobId);
        if (!completer.isCompleted) completer.complete(code);
      });

      final exitCode = await completer.future;
      final success = exitCode == 0;

      return JobResult(
        jobId: actualJobId,
        exitCode: exitCode,
        success: success,
        error: success
            ? null
            : (stderrLines.isNotEmpty ? stderrLines.join('\n') : 'Engine CLI exited with code $exitCode'),
        stdoutLines: stdoutLines,
        stderrLines: stderrLines,
      );
    } catch (e) {
      _runningProcesses.remove(actualJobId);
      final errorMsg = 'Lỗi khởi chạy Engine: $e';
      _logToFlutterBridge(actualJobId, 'system-error', errorMsg);
      return JobResult(
        jobId: actualJobId,
        exitCode: -1,
        success: false,
        error: errorMsg,
        stdoutLines: stdoutLines,
        stderrLines: stderrLines,
      );
    }
  }

  static void _handleEngineJsonEvent(
    String actualJobId,
    Map<String, dynamic> json, {
    String? fallbackLine,
  }) {
    final type = json['type']?.toString();
    if (type == 'log') {
      final level = json['level'] ?? 'info';
      final logType = level == 'error'
          ? 'stderr'
          : (level == 'success' ? 'system-success' : 'system-info');
      if (json['step_id'] != null) {
        _stepEvents.add({
          'job_id': actualJobId,
          'step_id': json['step_id'].toString(),
          'type': 'step_log',
        });
      }
      _logToFlutterBridge(actualJobId, logType, '[${json['step_id']}] ${json['message']}');
    } else if (type == 'progress' || type == 'step_status') {
      if (json['step_id'] != null) {
        _stepEvents.add({
          'job_id': actualJobId,
          'step_id': json['step_id'].toString(),
          'type': type,
          'status': json['status'] ?? json['progress'],
        });
      }
      _logToFlutterBridge(
        actualJobId,
        'system-info',
        '→ [${json['step_id']}] Tiến độ: ${json['status'] ?? json['progress']}',
      );
    } else if (type == 'job_started') {
      _stepEvents.add({'job_id': actualJobId, 'type': 'job_started'});
      _logToFlutterBridge(actualJobId, 'system-info', '🎬 Bắt đầu Job: ${json['job_id']}');
    } else if (type == 'long_video_initialized') {
      _longVideoEvents.add(json);
      _logToFlutterBridge(
        actualJobId,
        'system-info',
        '🧩 [Chế Độ Phân Đoạn Thông Minh] Video dài (${json['total_duration_sec']}s) được chia thành ${json['total_chunks']} đoạn để chống tràn RAM & bảo toàn tiến trình.',
      );
    } else if (type == 'long_video_progress' || (type == 'progress' && json.containsKey('chunk_id'))) {
      _longVideoEvents.add(json);
      _logToFlutterBridge(
        actualJobId,
        'system-info',
        '⚡ [Đoạn ${json['chunk_id']}/${json['total_chunks']}] ${json['current_step']} (${json['chunk_progress']}%) • Tiến độ tổng: ${json['overall_progress']}%',
      );
    } else if (type == 'long_video_completed') {
      _longVideoEvents.add(json);
      _stepEvents.add({'job_id': actualJobId, 'type': 'job_completed'});
      _logToFlutterBridge(
        actualJobId,
        'system-success',
        '🎉 [Hoàn Tất Video Dài] Toàn bộ ${json['total_chunks']} đoạn đã được dịch và ghép nối thành công!',
      );
    } else if (type == 'job_completed') {
      _stepEvents.add({'job_id': actualJobId, 'type': 'job_completed'});
      _logToFlutterBridge(actualJobId, 'system-success', '🎉 Hoàn tất Job: ${json['job_id']}');
    } else if (type == 'error') {
      _logToFlutterBridge(actualJobId, 'system-error', '❌ Lỗi: ${json['message']}');
    } else if (json['message'] != null) {
      _logToFlutterBridge(actualJobId, type ?? 'info', json['message'].toString());
    } else if (fallbackLine != null) {
      _logToFlutterBridge(actualJobId, 'stdout', fallbackLine);
    }
  }

  /// Cancels an active running job process and all its subprocess tree
  static void cancelJob(String jobId) {
    final reqId = _activeRpcRequests.remove(jobId);
    if (reqId != null) {
      _logToFlutterBridge(jobId, 'system-error', '🛑 Đang gửi tín hiệu dừng RPC job $jobId...');
      PythonBridge.cancelRpc(requestId: reqId, jobId: jobId);
    }

    final proc = _runningProcesses.remove(jobId);
    if (proc != null) {
      _logToFlutterBridge(jobId, 'system-error', '🛑 Đang gửi tín hiệu dừng tiến trình $jobId...');
      try {
        if (Platform.isWindows) {
          Process.runSync('taskkill', ['/F', '/T', '/PID', '${proc.pid}']);
        } else {
          try {
            Process.runSync('pkill', ['-TERM', '-P', '${proc.pid}']);
          } catch (_) {}
          proc.kill(ProcessSignal.sigterm);

          Future.delayed(const Duration(milliseconds: 600), () {
            try {
              Process.runSync('pkill', ['-KILL', '-P', '${proc.pid}']);
            } catch (_) {}
            try {
              proc.kill(ProcessSignal.sigkill);
            } catch (_) {}
          });
        }
      } catch (e) {
        try {
          proc.kill(ProcessSignal.sigkill);
        } catch (_) {}
      }
      _logToFlutterBridge(jobId, 'system-error', '🛑 Đã dừng tiến trình $jobId thành công.');
    }
  }

  /// Cancels all currently running engine processes
  static void cancelAll() {
    if (_activeRpcRequests.isNotEmpty) {
      final rpcIds = _activeRpcRequests.keys.toList();
      for (final id in rpcIds) {
        cancelJob(id);
      }
    }

    final ids = _runningProcesses.keys.toList();
    for (final id in ids) {
      cancelJob(id);
    }
  }

  static void _logToFlutterBridge(String jobId, String type, String message) {
    PythonBridge.addLog(jobId, type, message);
  }
}
