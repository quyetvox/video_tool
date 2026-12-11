import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import '../models/job_info.dart';
import '../utils/ansi_strip_utils.dart';
import 'ai_environment_service.dart';
import 'engine_resolver.dart';
import 'runtime_components_service.dart';

class JobResult {
  final String jobId;
  final int exitCode;
  final bool success;
  final String? error;
  final List<String> stdoutLines;
  final List<String> stderrLines;

  const JobResult({
    required this.jobId,
    required this.exitCode,
    required this.success,
    this.error,
    this.stdoutLines = const [],
    this.stderrLines = const [],
  });

  String get output => stdoutLines.join('\n');
  String get message => error ?? (stderrLines.isNotEmpty ? stderrLines.join('\n') : output);
}

class DaemonRpcException implements Exception {
  final int code;
  final String message;
  final dynamic data;
  final bool isTransportError;

  const DaemonRpcException({
    required this.code,
    required this.message,
    this.data,
    this.isTransportError = false,
  });

  bool get isMethodNotFound => code == -32601;

  @override
  String toString() => 'DaemonRpcException($code, transport=$isTransportError): $message';
}

class _DaemonStreamEntry {
  final String requestId;
  final String? jobId;
  late final StreamController<Map<String, dynamic>> _controller;
  bool isCompleted = false;

  _DaemonStreamEntry({
    required this.requestId,
    this.jobId,
  });

  void attachController(StreamController<Map<String, dynamic>> controller) {
    _controller = controller;
  }

  void markCompleted() {
    isCompleted = true;
  }

  void add(Map<String, dynamic> event) {
    if (!isCompleted && !_controller.isClosed) {
      _controller.add(event);
    }
  }

  void addError(Object error) {
    if (!isCompleted && !_controller.isClosed) {
      _controller.addError(error);
    }
  }

  Future<void> close() async {
    isCompleted = true;
    if (!_controller.isClosed) {
      await _controller.close();
    }
  }
}

class PythonBridge {
  static final Map<String, Process> _activeProcesses = {};
  static final Map<String, StreamController<LogEntry>> _jobLogControllers = {};
  static final StreamController<LogEntry> _globalLogController = StreamController<LogEntry>.broadcast();
  static final Map<String, Queue<LogEntry>> _logBuffers = {};
  static const int maxBufferLines = 1000;

  static String? customRootDir;
  static String? customPythonPath;

  // Persistent worker daemon state
  static bool usePersistentDaemon = true;
  static Process? _daemonProcess;
  static bool _daemonReady = false;
  static Completer<bool>? _initCompleter;
  static bool _intentionalShutdown = false;
  static int _consecutiveFailures = 0;
  static DateTime? _lastFailureAt;
  static Timer? _restartTimer;
  static int _requestCounter = 0;
  static String? _handshakePingId;
  static Future<void> _stdinWriteChain = Future.value();

  static final Map<String, Completer<Map<String, dynamic>>> _pendingRequests = {};
  static final Map<String, _DaemonStreamEntry> _activeStreams = {};
  static final Map<String, String> _activeDaemonJobs = {};

  static bool get isDaemonEnabled =>
      usePersistentDaemon && Platform.environment['SUBVIDEO_DISABLE_DAEMON'] != '1';

  static bool get isDaemonRunning => _daemonProcess != null && _daemonReady;

  /// Global log broadcast stream
  static Stream<LogEntry> get globalLogStream => _globalLogController.stream;

  /// Job specific log broadcast stream
  static Stream<LogEntry> streamLogs(String jobId) {
    if (!_jobLogControllers.containsKey(jobId)) {
      _jobLogControllers[jobId] = StreamController<LogEntry>.broadcast();
    }
    return _jobLogControllers[jobId]!.stream;
  }

  /// Get cached buffered logs for a jobId or 'global'
  static List<LogEntry> getBufferedLogs(String jobId) {
    return _logBuffers[jobId]?.toList() ?? [];
  }

  /// Resolve project root directory
  static String resolveRootDir() {
    if (customRootDir != null && customRootDir!.isNotEmpty && Directory(customRootDir!).existsSync()) {
      return customRootDir!;
    }

    bool isSubVideoRoot(Directory d) {
      if (p.basename(d.path) == 'flutter_app') return false;
      final hasPyEngine = Directory(p.join(d.path, 'py_engine')).existsSync();
      final hasConfig = File(p.join(d.path, 'config.yaml')).existsSync();
      final hasResources = Directory(p.join(d.path, 'resources')).existsSync();
      final hasMain = File(p.join(d.path, 'py_engine', 'engine', 'cli', 'main.py')).existsSync() ||
          File(p.join(d.path, 'py_engine', 'engine', 'cli', 'main.pyc')).existsSync();
      return hasPyEngine && (hasConfig || hasResources || hasMain);
    }

    // 1. Check Platform.resolvedExecutable parent hierarchy
    try {
      var execDir = File(Platform.resolvedExecutable).parent;
      for (int i = 0; i < 10; i++) {
        if (isSubVideoRoot(execDir)) {
          return execDir.path;
        }
        final parent = execDir.parent;
        if (parent.path == execDir.path) break;
        execDir = parent;
      }
    } catch (_) {}

    // 2. Auto-detect project root by walking up from current directory
    var current = Directory.current.absolute;
    for (int i = 0; i < 10; i++) {
      if (isSubVideoRoot(current)) {
        return current.path;
      }
      final parent = current.parent;
      if (parent.path == current.path) break;
      current = parent;
    }

    // 3. Fallback known standard locations if present
    final standardPaths = [
      '/Users/voquyt/Documents/projects/video/Sub-Video',
      p.join(Platform.environment['HOME'] ?? '', 'Documents', 'projects', 'video', 'Sub-Video'),
    ];
    for (final sp in standardPaths) {
      if (sp.isNotEmpty && Directory(sp).existsSync() && isSubVideoRoot(Directory(sp))) {
        return sp;
      }
    }

    return Directory.current.absolute.path;
  }

  /// Resolve python executable path
  static String resolvePythonBin() {
    if (customPythonPath != null && customPythonPath!.isNotEmpty && File(customPythonPath!).existsSync()) {
      return customPythonPath!;
    }
    return EngineResolver.findPythonBinary();
  }

  /// Build unified cross-platform environment with AI runtime injection
  static Map<String, String> buildEnvironment({required String rootDir, required String pythonBin}) {
    final env = Map<String, String>.from(Platform.environment);
    env['PYTHONUNBUFFERED'] = '1';
    env['PAGER'] = 'cat';
    env['PYTHONIOENCODING'] = 'utf-8';

    final pathSep = Platform.isWindows ? ';' : ':';
    final pyEnginePath = p.join(rootDir, 'py_engine');
    final aiPackagesPath = AiEnvironmentService.sitePackagesDir.path;
    final cloudPackagesPath = RuntimeComponentsService.cloudSitePackagesDir.path;

    var pythonPath = pyEnginePath;
    if (Directory(cloudPackagesPath).existsSync()) {
      pythonPath = '$cloudPackagesPath$pathSep$pythonPath';
    }
    if (Directory(aiPackagesPath).existsSync()) {
      pythonPath = '$aiPackagesPath$pathSep$pythonPath';
    }
    env['PYTHONPATH'] = '$pythonPath$pathSep${env['PYTHONPATH'] ?? ''}';

    final currentPath = env['PATH'] ?? '';
    if (Platform.isWindows) {
      // Component bin (ffmpeg tải lần đầu) ưu tiên cao nhất, rồi đến bin nhúng trong app.
      final componentsBin = RuntimeComponentsService.ffmpegBinDir.path;
      final binDir = p.join(rootDir, 'bin');
      final pyBin = p.dirname(pythonBin);
      final torchLib = p.join(aiPackagesPath, 'torch', 'lib');
      final torchLibPart = Directory(torchLib).existsSync() ? '$torchLib$pathSep' : '';
      final componentsBinPart = Directory(componentsBin).existsSync() ? '$componentsBin$pathSep' : '';
      env['PATH'] = '$componentsBinPart$binDir$pathSep$pyBin$pathSep$torchLibPart$currentPath';
    } else {
      final componentsBin = RuntimeComponentsService.ffmpegBinDir.path;
      final componentsBinPart = Directory(componentsBin).existsSync() ? '$componentsBin:' : '';
      env['PATH'] = '$componentsBinPart/opt/homebrew/bin:/opt/homebrew/sbin:/usr/local/bin:/usr/local/sbin:$currentPath';
      env['DYLD_LIBRARY_PATH'] = EngineResolver.hotPatchDir.path;
    }

    return env;
  }

  /// Add log entry and broadcast to subscribers / buffer
  static void addLog(String jobId, String type, String rawText) {
    final clean = AnsiStripUtils.stripAnsi(rawText).trimRight();
    if (clean.isEmpty) return;

    final now = DateTime.now();
    final timeStr = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
    final entry = LogEntry(
      id: '${now.millisecondsSinceEpoch}_${now.microsecond}',
      jobId: jobId,
      type: type,
      text: clean,
      time: timeStr,
    );

    // 1. Add to buffer
    _logBuffers.putIfAbsent(jobId, () => Queue<LogEntry>());
    final buf = _logBuffers[jobId]!;
    if (buf.length >= maxBufferLines) {
      buf.removeFirst();
    }
    buf.add(entry);

    // Add to global buffer
    _logBuffers.putIfAbsent('global', () => Queue<LogEntry>());
    final globalQueue = _logBuffers['global']!;
    globalQueue.addLast(entry);
    if (globalQueue.length > maxBufferLines) globalQueue.removeFirst();

    // 2. Emit to job stream if active
    if (_jobLogControllers.containsKey(jobId) && !_jobLogControllers[jobId]!.isClosed) {
      _jobLogControllers[jobId]!.add(entry);
    }

    // 3. Emit to global stream
    if (!_globalLogController.isClosed) {
      _globalLogController.add(entry);
    }
  }

  static void _addLog(String jobId, String type, String rawLine) => addLog(jobId, type, rawLine);

  static String _nextRequestId() {
    _requestCounter += 1;
    return 'rpc_${DateTime.now().microsecondsSinceEpoch}_$_requestCounter';
  }

  static Future<bool> _ensureDaemonStarted() {
    if (!isDaemonEnabled) return Future.value(false);
    if (_daemonProcess != null && _daemonReady) return Future.value(true);
    if (_initCompleter != null) return _initCompleter!.future;

    // Bounded cooldown after repeated consecutive failures
    if (_consecutiveFailures >= 5 &&
        _lastFailureAt != null &&
        DateTime.now().difference(_lastFailureAt!) < const Duration(seconds: 30)) {
      return Future.value(false);
    }

    // Run global daemon lifecycle & timers on Zone.root so widget-test FakeAsync
    // zones never trap background OS handshake/restart timers.
    return Zone.root.run(_ensureDaemonStartedInRootZone);
  }

  static Future<bool> _ensureDaemonStartedInRootZone() async {
    if (!isDaemonEnabled) return false;
    if (_daemonProcess != null && _daemonReady) return true;
    if (_initCompleter != null) return _initCompleter!.future;

    final completer = Completer<bool>();
    _initCompleter = completer;

    try {
      final target = EngineResolver.resolveWorkerDaemon();
      if (target.executable.isEmpty ||
          (target.source != 'dev_source' && target.source != 'fallback' && !File(target.executable).existsSync())) {
        _recordDaemonFailure();
        completer.complete(false);
        return false;
      }

      if (target.defaultPrefixArgs.isNotEmpty) {
        final entryScript = target.defaultPrefixArgs.first;
        if (!File(entryScript).existsSync()) {
          _recordDaemonFailure();
          completer.complete(false);
          return false;
        }
      }

      final rootDir = resolveRootDir();
      final env = buildEnvironment(rootDir: rootDir, pythonBin: target.executable);
      env['PYTHONIOENCODING'] = 'utf-8';
      env['PYTHONUNBUFFERED'] = '1';

      _restartTimer?.cancel();
      _restartTimer = null;
      _intentionalShutdown = false;

      final proc = await Process.start(
        target.executable,
        target.defaultPrefixArgs,
        workingDirectory: rootDir,
        environment: env,
      );

      _daemonProcess = proc;
      _daemonReady = false;

      proc.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(
            _handleDaemonStdoutLine,
            onError: (_) {},
          );

      bool inHarmlessTraceback = false;
      proc.stderr
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(
            (line) {
              final (isHarmless, nextState) = _classifyStderrLine(line, inHarmlessTraceback);
              inHarmlessTraceback = nextState;
              _addLog('daemon', isHarmless ? 'system-info' : 'stderr', line);
            },
            onError: (_) {},
          );

      proc.exitCode.then((code) => _onDaemonExit(proc, code));

      final pingId = _nextRequestId();
      _handshakePingId = pingId;
      final pingCompleter = Completer<Map<String, dynamic>>();
      _pendingRequests[pingId] = pingCompleter;

      try {
        await _sendJsonLine({
          'jsonrpc': '2.0',
          'id': pingId,
          'method': 'ping',
          'params': <String, dynamic>{},
        });
        await pingCompleter.future.timeout(const Duration(seconds: 6));
        if (_daemonProcess == proc) {
          _daemonReady = true;
          _consecutiveFailures = 0;
          _lastFailureAt = null;
          completer.complete(true);
          return true;
        }
      } catch (_) {
        _pendingRequests.remove(pingId);
      } finally {
        if (_handshakePingId == pingId) {
          _handshakePingId = null;
        }
      }

      // Startup handshake failed — kill dangling process cleanly
      if (_daemonProcess == proc) {
        _intentionalShutdown = true;
        _daemonProcess = null;
        _daemonReady = false;
        _killProcessTree(proc);
      }
      _recordDaemonFailure();
      completer.complete(false);
      return false;
    } catch (_) {
      _recordDaemonFailure();
      if (!completer.isCompleted) {
        completer.complete(false);
      }
      return false;
    } finally {
      _initCompleter = null;
    }
  }

  static void _recordDaemonFailure() {
    _consecutiveFailures += 1;
    _lastFailureAt = DateTime.now();
  }

  static void _onDaemonExit(Process proc, int exitCode) {
    if (_daemonProcess != proc) return;
    _daemonProcess = null;
    _daemonReady = false;

    final err = DaemonRpcException(
      code: -32099,
      message: 'Worker daemon exited unexpectedly (exitCode: $exitCode)',
      isTransportError: true,
    );

    final pending = Map<String, Completer<Map<String, dynamic>>>.from(_pendingRequests);
    _pendingRequests.clear();
    for (final c in pending.values) {
      if (!c.isCompleted) {
        c.completeError(err);
      }
    }

    final streams = Map<String, _DaemonStreamEntry>.from(_activeStreams);
    _activeStreams.clear();
    _activeDaemonJobs.clear();
    for (final s in streams.values) {
      s.addError(err);
      s.close();
    }

    if (!_intentionalShutdown && isDaemonEnabled) {
      _recordDaemonFailure();
      if (_consecutiveFailures <= 4) {
        final backoffMs = math.min(500 * (1 << (_consecutiveFailures - 1)), 8000);
        _restartTimer?.cancel();
        _restartTimer = Zone.root.run(() => Timer(Duration(milliseconds: backoffMs), () {
              if (!_intentionalShutdown && isDaemonEnabled && _daemonProcess == null) {
                _ensureDaemonStarted();
              }
            }));
      }
    }
  }

  static void _handleDaemonStdoutLine(String rawLine) {
    final trimmed = rawLine.trim();
    if (trimmed.isEmpty) return;

    Map<String, dynamic> msg;
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is! Map<String, dynamic>) {
        if (decoded is Map) {
          msg = Map<String, dynamic>.from(decoded);
        } else {
          return;
        }
      } else {
        msg = decoded;
      }
    } catch (_) {
      // Defensively ignore stray non-JSON stdout lines
      _addLog('daemon', 'stdout', trimmed);
      return;
    }

    final rawId = msg['id'];
    if (rawId != null) {
      final id = rawId.toString();

      if (_handshakePingId == id) {
        final pingCompleter = _pendingRequests.remove(id);
        pingCompleter?.complete(const {'status': 'ok'});
        return;
      }

      DaemonRpcException? rpcErr;
      if (msg['error'] != null) {
        final errObj = msg['error'];
        if (errObj is Map) {
          rpcErr = DaemonRpcException(
            code: (errObj['code'] as num?)?.toInt() ?? -32000,
            message: errObj['message']?.toString() ?? 'Unknown RPC error',
            data: errObj['data'],
            isTransportError: false,
          );
        } else {
          rpcErr = DaemonRpcException(
            code: -32000,
            message: errObj.toString(),
            isTransportError: false,
          );
        }
      }

      final rawResult = msg['result'];
      final resultMap = rawResult is Map<String, dynamic>
          ? rawResult
          : (rawResult is Map
              ? Map<String, dynamic>.from(rawResult)
              : <String, dynamic>{if (rawResult != null) 'result': rawResult});

      final pending = _pendingRequests.remove(id);
      if (pending != null) {
        if (rpcErr != null) {
          pending.completeError(rpcErr);
        } else {
          pending.complete(resultMap);
        }
        return;
      }

      final activeStream = _activeStreams.remove(id);
      if (activeStream != null) {
        if (rpcErr != null) {
          activeStream.addError(rpcErr);
        } else {
          activeStream.add({
            'event': 'rpc.result',
            'request_id': id,
            'result': resultMap,
          });
        }
        activeStream.close();
      }
      return;
    }

    // JSON-RPC Notification
    final method = msg['method']?.toString() ?? '';
    if (method.isEmpty) return;

    final rawParams = msg['params'];
    final params = rawParams is Map<String, dynamic>
        ? rawParams
        : (rawParams is Map ? Map<String, dynamic>.from(rawParams) : <String, dynamic>{});

    final reqId = params['request_id']?.toString() ?? params['id']?.toString();
    final jobId = params['job_id']?.toString();

    _DaemonStreamEntry? targetStream;
    if (reqId != null && _activeStreams.containsKey(reqId)) {
      targetStream = _activeStreams[reqId];
    } else if (jobId != null) {
      for (final entry in _activeStreams.values) {
        if (entry.jobId == jobId) {
          targetStream = entry;
          break;
        }
      }
    }

    if (targetStream != null) {
      targetStream.add({
        'event': method,
        'method': method,
        'params': params,
        if (reqId != null) 'request_id': reqId,
      });
    } else if (method == 'event.log') {
      final logJobId = jobId ?? 'daemon';
      final level = params['level']?.toString() ?? 'info';
      final text = params['message']?.toString() ?? '';
      final logType = level == 'error'
          ? 'stderr'
          : (level == 'success' ? 'system-success' : 'system-info');
      _addLog(logJobId, logType, text);
    }
  }

  static Future<void> _sendJsonLine(Map<String, dynamic> payload) {
    final line = jsonEncode(payload);
    final next = _stdinWriteChain.catchError((_) {}).then((_) {
      final proc = _daemonProcess;
      if (proc == null) {
        throw const DaemonRpcException(
          code: -32099,
          message: 'Worker daemon is not running',
          isTransportError: true,
        );
      }
      proc.stdin.writeln(line);
    });
    _stdinWriteChain = next.catchError((_) {});
    return next;
  }

  /// Execute a unary JSON-RPC 2.0 call on the persistent Python worker daemon.
  static Future<Map<String, dynamic>> callRpc(
    String method, [
    Map<String, dynamic> params = const {},
    Duration? timeout,
  ]) async {
    final started = await _ensureDaemonStarted();
    if (!started) {
      throw const DaemonRpcException(
        code: -32099,
        message: 'Failed to start persistent Python worker daemon',
        isTransportError: true,
      );
    }

    final reqId = _nextRequestId();
    final completer = Completer<Map<String, dynamic>>();
    _pendingRequests[reqId] = completer;

    try {
      await _sendJsonLine({
        'jsonrpc': '2.0',
        'id': reqId,
        'method': method,
        'params': params,
      });
    } catch (e) {
      _pendingRequests.remove(reqId);
      if (e is DaemonRpcException) rethrow;
      throw DaemonRpcException(code: -32099, message: '$e', isTransportError: true);
    }

    if (timeout != null) {
      return completer.future.timeout(
        timeout,
        onTimeout: () {
          _pendingRequests.remove(reqId);
          cancelRpc(requestId: reqId, jobId: params['job_id']?.toString());
          throw TimeoutException('RPC call "$method" timed out after ${timeout.inMilliseconds}ms');
        },
      );
    }

    return completer.future;
  }

  /// Execute a streaming JSON-RPC 2.0 call on the persistent Python worker daemon.
  /// Emits notification maps (`event: 'event.progress' | 'event.log' | ...`) followed by
  /// `{'event': 'rpc.result', 'request_id': ..., 'result': ...}` before closing.
  static Stream<Map<String, dynamic>> streamRpc(
    String method,
    Map<String, dynamic> params, {
    void Function(String requestId)? onRequestId,
  }) {
    final reqId = _nextRequestId();
    final jobId = params['job_id']?.toString();
    final entry = _DaemonStreamEntry(requestId: reqId, jobId: jobId);
    late final StreamController<Map<String, dynamic>> controller;

    controller = StreamController<Map<String, dynamic>>(
      onListen: () async {
        onRequestId?.call(reqId);

        final started = await _ensureDaemonStarted();
        if (entry.isCompleted || controller.isClosed) return;

        if (!started) {
          entry.markCompleted();
          controller.addError(const DaemonRpcException(
            code: -32099,
            message: 'Failed to start persistent Python worker daemon',
            isTransportError: true,
          ));
          await controller.close();
          return;
        }

        _activeStreams[reqId] = entry;
        try {
          await _sendJsonLine({
            'jsonrpc': '2.0',
            'id': reqId,
            'method': method,
            'params': params,
          });
        } catch (e) {
          _activeStreams.remove(reqId);
          entry.markCompleted();
          if (!controller.isClosed) {
            controller.addError(
              e is DaemonRpcException
                  ? e
                  : DaemonRpcException(code: -32099, message: '$e', isTransportError: true),
            );
            await controller.close();
          }
        }
      },
      onCancel: () {
        _activeStreams.remove(reqId);
        if (!entry.isCompleted) {
          entry.markCompleted();
          cancelRpc(requestId: reqId, jobId: jobId);
        }
      },
    );

    entry.attachController(controller);
    return controller.stream;
  }

  /// Cancel an in-flight RPC call or job on the persistent Python worker daemon.
  static Future<bool> cancelRpc({String? requestId, String? jobId, bool all = false}) async {
    if (_daemonProcess == null || !_daemonReady) {
      return false;
    }
    try {
      final res = await callRpc(
        'cancel',
        {
          if (requestId != null) 'request_id': requestId,
          if (jobId != null) 'job_id': jobId,
          if (all) 'all': true,
        },
        const Duration(seconds: 5),
      );
      return res['cancelled'] == true || res['success'] == true || res.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Restart the persistent worker daemon cleanly (e.g. after hot-patch or AI runtime install).
  static Future<void> restartDaemon() async {
    final wasRunning = _daemonProcess != null;
    await shutdownDaemon();
    _consecutiveFailures = 0;
    _lastFailureAt = null;
    if (wasRunning && isDaemonEnabled) {
      await _ensureDaemonStarted();
    }
  }

  /// Shut down the persistent worker daemon cleanly.
  static Future<void> shutdownDaemon() async {
    _restartTimer?.cancel();
    _restartTimer = null;
    _intentionalShutdown = true;

    final proc = _daemonProcess;
    _daemonProcess = null;
    _daemonReady = false;

    const err = DaemonRpcException(
      code: -32099,
      message: 'Worker daemon shut down',
      isTransportError: true,
    );

    final pending = Map<String, Completer<Map<String, dynamic>>>.from(_pendingRequests);
    _pendingRequests.clear();
    for (final c in pending.values) {
      if (!c.isCompleted) {
        c.completeError(err);
      }
    }

    final streams = Map<String, _DaemonStreamEntry>.from(_activeStreams);
    _activeStreams.clear();
    _activeDaemonJobs.clear();
    for (final s in streams.values) {
      s.addError(err);
      await s.close();
    }

    if (proc != null) {
      try {
        proc.stdin.writeln(jsonEncode({
          'jsonrpc': '2.0',
          'id': _nextRequestId(),
          'method': 'shutdown',
          'params': <String, dynamic>{},
        }));
        await proc.stdin.close();
      } catch (_) {}

      try {
        await proc.exitCode.timeout(const Duration(milliseconds: 500));
      } catch (_) {
        _killProcessTree(proc);
      }
    }
  }

  static (bool isHarmless, bool nextInHarmlessTraceback) _classifyStderrLine(
    String line,
    bool wasInHarmlessTraceback,
  ) {
    var isInsideHarmlessTraceback = wasInHarmlessTraceback;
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

    return (isHarmless, isInsideHarmlessTraceback);
  }

  /// Execute a Python script with real-time log streaming
  static Future<JobResult> runScript(
    String script,
    List<String> args, {
    String? jobId,
    String? rootDirOverride,
    void Function(int percent)? onProgress,
  }) async {
    final actualJobId = jobId ?? 'job_${DateTime.now().millisecondsSinceEpoch}';
    final rootDir = rootDirOverride ?? resolveRootDir();
    final pythonBin = resolvePythonBin();

    final resolvedFile = EngineResolver.resolveScript(script);
    String scriptPath;
    if (resolvedFile != null) {
      scriptPath = resolvedFile.path;
    } else if (p.isAbsolute(script)) {
      scriptPath = script;
    } else {
      final inPyEngine = p.join(rootDir, 'py_engine', script);
      if (File(inPyEngine).existsSync()) {
        scriptPath = inPyEngine;
      } else {
        scriptPath = p.join(rootDir, script);
      }
    }

    _addLog(actualJobId, 'system-info', '🚀 Khởi chạy: $script ${args.join(" ")}');

    if (isDaemonEnabled && rootDirOverride == null) {
      final daemonResult = await _runScriptViaDaemon(
        script: script,
        scriptPath: scriptPath,
        args: args,
        actualJobId: actualJobId,
        rootDir: rootDir,
        onProgress: onProgress,
      );
      if (daemonResult != null) {
        return daemonResult;
      }
    }

    return _runScriptFallbackProcess(
      scriptPath: scriptPath,
      args: args,
      actualJobId: actualJobId,
      rootDir: rootDir,
      pythonBin: pythonBin,
      onProgress: onProgress,
    );
  }

  static Future<JobResult?> _runScriptViaDaemon({
    required String script,
    required String scriptPath,
    required List<String> args,
    required String actualJobId,
    required String rootDir,
    void Function(int percent)? onProgress,
  }) async {
    final stdoutLines = <String>[];
    final stderrLines = <String>[];
    bool inHarmlessTraceback = false;

    void handleStdoutLine(String line) {
      stdoutLines.add(line);
      if (line.startsWith('PROGRESS:')) {
        final pct = int.tryParse(line.substring(9).trim()) ??
            double.tryParse(line.substring(9).trim().replaceAll('%', ''))?.round();
        if (pct != null) {
          onProgress?.call(pct);
          if (pct % 10 == 0 || pct == 1 || pct == 100) {
            _addLog(actualJobId, 'system-info', '⏳ Tiến trình: $pct%');
          }
        }
      } else {
        _addLog(actualJobId, 'stdout', line);
      }
    }

    try {
      final stream = streamRpc(
        'run_script',
        {
          'script': script,
          'script_path': scriptPath,
          'args': args,
          'job_id': actualJobId,
          'cwd': rootDir,
        },
        onRequestId: (reqId) => _activeDaemonJobs[actualJobId] = reqId,
      );

      Map<String, dynamic>? finalResult;

      await for (final evt in stream) {
        final eventName = evt['event']?.toString() ?? '';
        if (eventName == 'event.progress') {
          final params = evt['params'] as Map<String, dynamic>? ?? {};
          final line = params['line']?.toString();
          if (line != null && line.isNotEmpty) {
            handleStdoutLine(line);
          } else {
            final pctVal = params['progress'] ?? params['percent'] ?? params['pct'];
            final pct = pctVal is num ? pctVal.round() : int.tryParse(pctVal?.toString() ?? '');
            if (pct != null) {
              onProgress?.call(pct);
              stdoutLines.add('PROGRESS:$pct');
              if (pct % 10 == 0 || pct == 1 || pct == 100) {
                _addLog(actualJobId, 'system-info', '⏳ Tiến trình: $pct%');
              }
            }
          }
        } else if (eventName == 'event.log' || eventName == 'event.stdout' || eventName == 'event.stderr') {
          final params = evt['params'] as Map<String, dynamic>? ?? {};
          final line = params['line']?.toString() ?? params['message']?.toString() ?? '';
          final streamName = params['stream']?.toString() ??
              (eventName == 'event.stderr' || params['level'] == 'error' ? 'stderr' : 'stdout');
          if (streamName == 'stderr') {
            stderrLines.add(line);
            final (isHarmless, nextState) = _classifyStderrLine(line, inHarmlessTraceback);
            inHarmlessTraceback = nextState;
            _addLog(actualJobId, isHarmless ? 'system-info' : 'stderr', line);
          } else if (line.isNotEmpty) {
            handleStdoutLine(line);
          }
        } else if (eventName == 'rpc.result') {
          finalResult = evt['result'] as Map<String, dynamic>? ?? {};
        }
      }

      _activeDaemonJobs.remove(actualJobId);

      final result = finalResult ?? const <String, dynamic>{};
      final rawOut = result['stdout_lines'];
      if (stdoutLines.isEmpty && rawOut is List) {
        for (final item in rawOut) {
          handleStdoutLine(item.toString());
        }
      } else if (stdoutLines.isEmpty && result['stdout'] is String) {
        for (final line in LineSplitter.split(result['stdout'] as String)) {
          handleStdoutLine(line);
        }
      }

      final rawErr = result['stderr_lines'];
      if (stderrLines.isEmpty && rawErr is List) {
        for (final item in rawErr) {
          stderrLines.add(item.toString());
        }
      } else if (stderrLines.isEmpty && result['stderr'] is String && (result['stderr'] as String).isNotEmpty) {
        stderrLines.addAll(LineSplitter.split(result['stderr'] as String));
      }

      final exitCode = (result['exit_code'] as num?)?.toInt() ??
          (result['success'] == false ? 1 : 0);
      final success = (result['success'] as bool?) ?? (exitCode == 0);

      if (success) {
        _addLog(actualJobId, 'system-success', '🎉 Tiến trình hoàn thành thành công!');
      } else {
        _addLog(actualJobId, 'system-error', '❌ Tiến trình kết thúc với mã lỗi: $exitCode');
      }

      return JobResult(
        jobId: actualJobId,
        exitCode: exitCode,
        success: success,
        error: success
            ? null
            : (result['error']?.toString() ??
                (stderrLines.isNotEmpty ? stderrLines.join('\n') : 'Exit code $exitCode')),
        stdoutLines: stdoutLines,
        stderrLines: stderrLines,
      );
    } on DaemonRpcException catch (e) {
      _activeDaemonJobs.remove(actualJobId);
      if (e.isTransportError || e.isMethodNotFound) {
        // Seamless fallback to direct Process.start()
        return null;
      }
      _addLog(actualJobId, 'system-error', '❌ Tiến trình kết thúc với lỗi RPC: ${e.message}');
      return JobResult(
        jobId: actualJobId,
        exitCode: -1,
        success: false,
        error: e.message,
        stdoutLines: stdoutLines,
        stderrLines: stderrLines,
      );
    } catch (_) {
      _activeDaemonJobs.remove(actualJobId);
      return null;
    }
  }

  static Future<JobResult> _runScriptFallbackProcess({
    required String scriptPath,
    required List<String> args,
    required String actualJobId,
    required String rootDir,
    required String pythonBin,
    void Function(int percent)? onProgress,
  }) async {
    final stdoutLines = <String>[];
    final stderrLines = <String>[];

    try {
      final env = buildEnvironment(rootDir: rootDir, pythonBin: pythonBin);

      final process = await Process.start(
        pythonBin,
        [scriptPath, ...args],
        workingDirectory: rootDir,
        environment: env,
      );

      _activeProcesses[actualJobId] = process;

      // Handle stdout line by line — intercept PROGRESS:N for callback
      process.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen((line) {
        if (line.startsWith('PROGRESS:')) {
          final pct = int.tryParse(line.substring(9).trim());
          if (pct != null) {
            if (onProgress != null) onProgress(pct);
            if (pct % 10 == 0 || pct == 1 || pct == 100) {
              _addLog(actualJobId, 'system-info', '⏳ Tiến trình: $pct%');
            }
          }
        } else {
          stdoutLines.add(line);
          _addLog(actualJobId, 'stdout', line);
        }
      });

      bool isInsideHarmlessTraceback = false;
      process.stderr
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen((line) {
        stderrLines.add(line);
        final (isHarmless, nextState) = _classifyStderrLine(line, isInsideHarmlessTraceback);
        isInsideHarmlessTraceback = nextState;
        _addLog(actualJobId, isHarmless ? 'system-info' : 'stderr', line);
      });

      final exitCode = await process.exitCode;
      _activeProcesses.remove(actualJobId);

      final success = exitCode == 0;
      if (success) {
        _addLog(actualJobId, 'system-success', '🎉 Tiến trình hoàn thành thành công!');
      } else {
        _addLog(actualJobId, 'system-error', '❌ Tiến trình kết thúc với mã lỗi: $exitCode');
      }

      return JobResult(
        jobId: actualJobId,
        exitCode: exitCode,
        success: success,
        error: success ? null : (stderrLines.isNotEmpty ? stderrLines.join('\n') : 'Exit code $exitCode'),
        stdoutLines: stdoutLines,
        stderrLines: stderrLines,
      );
    } catch (e, st) {
      _activeProcesses.remove(actualJobId);
      final errorMsg = 'Lỗi không thể khởi chạy tiến trình: $e';
      _addLog(actualJobId, 'system-error', errorMsg);
      if (kDebugMode) {
        print('PythonBridge error: $e\n$st');
      }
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

  /// Run a quick Python code snippet synchronously/asynchronously and return output
  static Future<ProcessResult> runCode(String pythonCode, {List<String>? extraArgs}) async {
    final rootDir = resolveRootDir();
    final pythonBin = resolvePythonBin();
    final args = ['-c', pythonCode, ...?extraArgs];

    final env = buildEnvironment(rootDir: rootDir, pythonBin: pythonBin);

    return Process.run(
      pythonBin,
      args,
      workingDirectory: rootDir,
      environment: env,
    );
  }

  static void Function(String jobId)? onStopExternalJob;

  /// Check if a job is currently running
  static bool isJobRunning(String jobId) {
    return _activeProcesses.containsKey(jobId) || _activeDaemonJobs.containsKey(jobId);
  }

  /// Stop a running process by jobId
  static Future<bool> stopJob(String jobId) => stopProcess(jobId);

  /// Stop a running process (graceful SIGINT followed by SIGKILL)
  static Future<bool> stopProcess(String jobId) async {
    // Also cancel from external registered engines (e.g. EngineBridge)
    onStopExternalJob?.call(jobId);

    bool stopped = true;
    final daemonReqId = _activeDaemonJobs.remove(jobId);
    if (daemonReqId != null) {
      _addLog(jobId, 'system-info', '⚠️ Đang gửi tín hiệu dừng tiến trình $jobId...');
      stopped = await cancelRpc(requestId: daemonReqId, jobId: jobId);
    }

    final process = _activeProcesses.remove(jobId);
    if (process == null) return stopped;

    _addLog(jobId, 'system-info', '⚠️ Đang gửi tín hiệu dừng tiến trình $jobId...');

    try {
      _killProcessTree(process);
      return true;
    } catch (e) {
      try {
        process.kill(ProcessSignal.sigkill);
      } catch (_) {}
      return false;
    }
  }

  static void _killProcessTree(Process process) {
    if (Platform.isWindows) {
      Process.runSync('taskkill', ['/F', '/T', '/PID', '${process.pid}']);
    } else {
      try {
        Process.runSync('pkill', ['-TERM', '-P', '${process.pid}']);
      } catch (_) {}
      process.kill(ProcessSignal.sigterm);

      Zone.root.run(() {
        Future.delayed(const Duration(milliseconds: 600), () {
          try {
            Process.runSync('pkill', ['-KILL', '-P', '${process.pid}']);
          } catch (_) {}
          try {
            process.kill(ProcessSignal.sigkill);
          } catch (_) {}
        });
      });
    }
  }

  /// Kill all active subprocesses on app termination
  static Future<void> killAll() async {
    if (_activeDaemonJobs.isNotEmpty) {
      await cancelRpc(all: true);
      _activeDaemonJobs.clear();
    }
    await shutdownDaemon();

    for (final entry in _activeProcesses.entries) {
      try {
        entry.value.kill(ProcessSignal.sigkill);
      } catch (_) {}
    }
    _activeProcesses.clear();
  }
}
