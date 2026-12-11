import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sub_video_desktop/core/engine_bridge.dart';
import 'package:sub_video_desktop/core/engine_resolver.dart';
import 'package:sub_video_desktop/core/license_service.dart';
import 'package:sub_video_desktop/core/python_bridge.dart';
import 'package:sub_video_desktop/models/license_info.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('EngineResolver Worker Daemon & Main CLI Resolution', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('engine_resolver_daemon_test_');
    });

    tearDown(() async {
      EngineResolver.customPythonPath = null;
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('resolveMainCli and resolveWorkerDaemon resolve coherent dev_source targets', () {
      final mainTarget = EngineResolver.resolveMainCli();
      final daemonTarget = EngineResolver.resolveWorkerDaemon();

      expect(mainTarget.executable, isNotEmpty);
      expect(mainTarget.defaultPrefixArgs, isNotEmpty);
      expect(mainTarget.defaultPrefixArgs.first, endsWith('main.py'));

      expect(daemonTarget.executable, equals(mainTarget.executable));
      expect(daemonTarget.source, equals(mainTarget.source));
      expect(daemonTarget.version, equals(mainTarget.version));
      expect(daemonTarget.defaultPrefixArgs, isNotEmpty);
      expect(daemonTarget.defaultPrefixArgs.first, endsWith('worker_daemon.py'));
    });

    test('resolveWorkerDaemonArgs respects dev_source vs bundled PyC priority and fallback', () {
      final cliDir = Directory(p.join(tempDir.path, 'engine', 'cli'))..createSync(recursive: true);
      final mainPy = File(p.join(cliDir.path, 'main.py'))..writeAsStringSync('# main\n');
      final daemonPy = File(p.join(cliDir.path, 'worker_daemon.py'))..writeAsStringSync('# daemon\n');
      final daemonPyc = File(p.join(cliDir.path, 'worker_daemon.pyc'));
      // Valid Python 3.11 magic header (0xa7, 0x0d, 0x0d, 0x0a) + padding >= 16 bytes
      daemonPyc.writeAsBytesSync([0xa7, 0x0d, 0x0d, 0x0a, ...List<int>.filled(16, 0)]);

      final devTarget = EngineExecutionTarget(
        executable: 'python3',
        defaultPrefixArgs: [mainPy.path],
        source: 'dev_source',
        version: '1.1.0',
      );
      expect(EngineResolver.resolveWorkerDaemonArgs(target: devTarget), equals([daemonPy.path]));

      final bundledTarget = EngineExecutionTarget(
        executable: 'python3',
        defaultPrefixArgs: [mainPy.path],
        source: 'bundled',
        version: '1.1.0',
      );
      expect(EngineResolver.resolveWorkerDaemonArgs(target: bundledTarget), equals([daemonPyc.path]));

      // Corrupt PyC header must fail compatibility check and fall back to .py
      daemonPyc.writeAsBytesSync(List<int>.filled(20, 0x00));
      expect(EngineResolver.isPycCompatible(daemonPyc, 'python3'), isFalse);
      expect(EngineResolver.resolveWorkerDaemonArgs(target: bundledTarget), equals([daemonPy.path]));

      // When neither .py nor .pyc exists, falls back to [main, 'daemon']
      daemonPy.deleteSync();
      daemonPyc.deleteSync();
      expect(
        EngineResolver.resolveWorkerDaemonArgs(target: bundledTarget),
        equals([mainPy.path, 'daemon']),
      );
    });
  });

  group('PythonBridge & EngineBridge Daemon RPC + Fallback Tests', () {
    late Directory tempDir;
    late File mockRunner;
    late File rpcLogFile;
    late File cliLogFile;
    late String realPythonBin;

    Future<File> writeMockPythonScript({bool failDaemonHandshake = false}) async {
      final script = File(p.join(tempDir.path, 'mock_python.py'));
      await script.writeAsString('''#!/usr/bin/env python3
import json
import os
import sys
import time

entry = sys.argv[1] if len(sys.argv) > 1 else ""
rpc_log = ${jsonEncode(rpcLogFile.path)}
cli_log = ${jsonEncode(cliLogFile.path)}
fail_handshake = ${failDaemonHandshake ? 'True' : 'False'}

if entry.endswith("worker_daemon.py"):
    if fail_handshake:
        sys.stderr.write("Simulated daemon startup failure\\n")
        sys.stderr.flush()
        sys.exit(2)

    active_sleep_req = None
    for raw in sys.stdin:
        line = raw.strip()
        if not line:
            continue
        req = json.loads(line)
        with open(rpc_log, "a", encoding="utf-8") as lf:
            lf.write(json.dumps(req) + "\\n")

        req_id = req.get("id")
        method = req.get("method")
        params = req.get("params") or {}

        if method == "ping":
            print(json.dumps({"jsonrpc": "2.0", "id": req_id, "result": {"status": "ok", "pid": os.getpid()}}), flush=True)
        elif method == "shutdown":
            print(json.dumps({"jsonrpc": "2.0", "id": req_id, "result": {"status": "shutting_down", "ok": True}}), flush=True)
            break
        elif method == "cancel":
            print(json.dumps({"jsonrpc": "2.0", "id": req_id, "result": {"cancelled": True, "request_id": params.get("request_id")}}), flush=True)
        elif method == "echo_stream":
            print(json.dumps({"jsonrpc": "2.0", "method": "event.log", "params": {"request_id": req_id, "level": "info", "message": "stream log hello"}}), flush=True)
            print(json.dumps({"jsonrpc": "2.0", "method": "event.progress", "params": {"request_id": req_id, "step_id": "s01_probe", "progress": 0.5}}), flush=True)
            print(json.dumps({"jsonrpc": "2.0", "id": req_id, "result": {"success": True, "exit_code": 0, "echo": params}}), flush=True)
        elif method in ("translate", "translate_long", "resume"):
            job_id = params.get("job_id", "job_mock")
            print(json.dumps({"jsonrpc": "2.0", "method": "event.progress", "params": {"request_id": req_id, "job_id": job_id, "type": "job_started"}}), flush=True)
            print(json.dumps({"jsonrpc": "2.0", "method": "event.log", "params": {"request_id": req_id, "job_id": job_id, "step_id": "s01_probe", "level": "info", "message": f"handled {method}"}}), flush=True)
            print(json.dumps({"jsonrpc": "2.0", "id": req_id, "result": {"success": True, "exit_code": 0, "job_id": job_id, "method": method}}), flush=True)
        elif method == "merge_long":
            input_video = params.get("input_video")
            if not isinstance(input_video, str) or not input_video.strip():
                print(json.dumps({"jsonrpc": "2.0", "id": req_id, "error": {"code": -32602, "message": "Missing required string parameter: 'input_video'"}}), flush=True)
            else:
                print(json.dumps({"jsonrpc": "2.0", "method": "event.log", "params": {"request_id": req_id, "job_id": params.get("job_id", "merge_mock"), "level": "info", "message": "merged chunks"}}), flush=True)
                print(json.dumps({"jsonrpc": "2.0", "id": req_id, "result": {"type": "merge_completed", "success": True}}), flush=True)
        else:
            print(json.dumps({"jsonrpc": "2.0", "id": req_id, "error": {"code": -32601, "message": f"Method not found: {method}"}}), flush=True)
else:
    with open(cli_log, "a", encoding="utf-8") as lf:
        lf.write(json.dumps({"argv": sys.argv[1:]}) + "\\n")
    print(json.dumps({"type": "job_completed", "success": True}), flush=True)
    sys.exit(0)
''');
      await Process.run('chmod', ['+x', script.path]);
      return script;
    }

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await PythonBridge.shutdownDaemon();
      PythonBridge.usePersistentDaemon = true;
      PythonBridge.customRootDir = null;
      PythonBridge.customPythonPath = null;
      EngineResolver.customPythonPath = null;
      realPythonBin = EngineResolver.findPythonBinary();

      tempDir = await Directory.systemTemp.createTemp('engine_bridge_daemon_test_');
      rpcLogFile = File(p.join(tempDir.path, 'rpc_log.jsonl'));
      cliLogFile = File(p.join(tempDir.path, 'cli_log.jsonl'));
      mockRunner = await writeMockPythonScript(failDaemonHandshake: false);
    });

    tearDown(() async {
      await PythonBridge.shutdownDaemon();
      PythonBridge.usePersistentDaemon = true;
      PythonBridge.customRootDir = null;
      PythonBridge.customPythonPath = null;
      EngineResolver.customPythonPath = null;
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('PythonBridge callRpc, streamRpc, cancelRpc, and restartDaemon work over persistent daemon', () async {
      EngineResolver.customPythonPath = mockRunner.path;
      PythonBridge.customPythonPath = mockRunner.path;

      final ping1 = await PythonBridge.callRpc('ping', {}, const Duration(seconds: 5));
      expect(ping1['status'], equals('ok'));
      final pid1 = ping1['pid'];
      expect(PythonBridge.isDaemonRunning, isTrue);

      final events = await PythonBridge.streamRpc('echo_stream', {'hello': 'world'}).toList();
      expect(events.any((e) => e['event'] == 'event.log'), isTrue);
      expect(events.any((e) => e['event'] == 'event.progress'), isTrue);
      final finalEvt = events.lastWhere((e) => e['event'] == 'rpc.result');
      expect(finalEvt['result']['echo'], equals({'hello': 'world'}));

      final cancelled = await PythonBridge.cancelRpc(requestId: 'req_123', jobId: 'job_abc');
      expect(cancelled, isTrue);

      await PythonBridge.restartDaemon();
      expect(PythonBridge.isDaemonRunning, isTrue);
      final ping2 = await PythonBridge.callRpc('ping', {}, const Duration(seconds: 5));
      expect(ping2['status'], equals('ok'));
      expect(ping2['pid'], isNot(equals(pid1)));
    });

    test('EngineBridge routes runNativePipeline (translate & translate_long) and resumeJob via daemon', () async {
      EngineResolver.customPythonPath = mockRunner.path;
      PythonBridge.customPythonPath = mockRunner.path;

      // Save valid Pro license so longVideo chunking is enabled
      await LicenseService.saveLicense(LicenseInfo(
        licenseKey: 'PRO-TEST-KEY',
        planType: 'pro',
        status: LicenseStatus.active,
        expiresAt: DateTime.now().add(const Duration(days: 30)),
        lastOnlineCheck: DateTime.now(),
      ));

      final projDir = Directory(p.join(tempDir.path, 'proj_test'))..createSync(recursive: true);
      final srcDir = Directory(p.join(projDir.path, 'src'))..createSync(recursive: true);
      final videoFile = File(p.join(srcDir.path, 'demo.mp4'))..writeAsBytesSync([0, 1, 2, 3]);

      // 1. runNativePipeline -> translate with force_translate + config_override
      final resTranslate = await EngineBridge.runNativePipeline(
        videoFile.path,
        jobId: 'job_demo',
        isVoice: true,
        forceRetranslate: true,
        configOverride: {'target_lang': 'vi', 'video_bitrate': '3.0M'},
      );
      expect(resTranslate.success, isTrue);

      // 2. runNativePipeline(longVideo: true) -> translate_long
      final resLong = await EngineBridge.runNativePipeline(
        videoFile.path,
        jobId: 'job_demo_long',
        longVideo: true,
        chunkDurationMin: 5.0,
        isOcrOnly: true,
      );
      expect(resLong.success, isTrue);

      // 3. resumeJob -> resume with force_translate + config_override
      final resResume = await EngineBridge.resumeJob(
        videoFile.path,
        jobId: 'job_demo',
        forceRetranslate: true,
        configOverride: {'tts_speed_factor': 1.3},
      );
      expect(resResume.success, isTrue);

      final rpcEntries = rpcLogFile
          .readAsLinesSync()
          .map((l) => jsonDecode(l) as Map<String, dynamic>)
          .where((m) => m['method'] != 'ping' && m['method'] != 'shutdown')
          .toList();

      final translateReq = rpcEntries.firstWhere((m) => m['method'] == 'translate');
      expect(translateReq['params']['voice'], isTrue);
      expect(translateReq['params']['force_translate'], isTrue);
      expect(translateReq['params']['config_override'], equals({'target_lang': 'vi', 'video_bitrate': '3.0M'}));

      final longReq = rpcEntries.firstWhere((m) => m['method'] == 'translate_long');
      expect(longReq['params']['force_chunk'], isTrue);
      expect(longReq['params']['chunk_mins'], equals(5.0));
      expect(longReq['params']['ocr_only'], isTrue);

      final resumeReq = rpcEntries.firstWhere((m) => m['method'] == 'resume');
      expect(resumeReq['params']['job_id'], equals('job_demo'));
      expect(resumeReq['params']['force_translate'], isTrue);
      expect(resumeReq['params']['config_override'], equals({'tts_speed_factor': 1.3}));
    });

    test('EngineBridge.mergeLongVideo sends input_video and project_dir via merge_long RPC and parses response', () async {
      EngineResolver.customPythonPath = mockRunner.path;
      PythonBridge.customPythonPath = mockRunner.path;

      final projDir = Directory(p.join(tempDir.path, 'proj_merge'))..createSync(recursive: true);
      final srcDir = Directory(p.join(projDir.path, 'src'))..createSync(recursive: true);
      final videoFile = File(p.join(srcDir.path, 'long_demo.mp4'))..writeAsBytesSync([0, 1, 2, 3]);

      final resMerge = await EngineBridge.mergeLongVideo(
        videoFile.path,
        projectId: 'proj_merge',
      );
      expect(resMerge.success, isTrue);
      expect(resMerge.exitCode, equals(0));
      expect(resMerge.error, isNull);
      expect(resMerge.jobId, startsWith('merge_'));

      final rpcEntries = rpcLogFile
          .readAsLinesSync()
          .map((l) => jsonDecode(l) as Map<String, dynamic>)
          .where((m) => m['method'] == 'merge_long')
          .toList();
      expect(rpcEntries.length, equals(1));

      final mergeParams = rpcEntries.first['params'] as Map<String, dynamic>;
      expect(mergeParams['input_video'], equals(videoFile.absolute.path));
      expect(mergeParams['video_path'], equals(videoFile.absolute.path));
      expect(mergeParams['project_dir'], equals(projDir.path));
      expect(mergeParams['project_id'], equals('proj_merge'));
    });

    test('EngineBridge and PythonBridge automatically fall back to Process.start() when daemon fails or is disabled', () async {
      final failingRunner = await writeMockPythonScript(failDaemonHandshake: true);
      EngineResolver.customPythonPath = failingRunner.path;
      PythonBridge.customPythonPath = failingRunner.path;

      final projDir = Directory(p.join(tempDir.path, 'proj_fallback'))..createSync(recursive: true);
      final srcDir = Directory(p.join(projDir.path, 'src'))..createSync(recursive: true);
      final videoFile = File(p.join(srcDir.path, 'fb.mp4'))..writeAsBytesSync([0, 1, 2, 3]);

      // Daemon fails handshake -> EngineBridge transparently falls back to Process.start() main.py CLI
      final resFallback = await EngineBridge.runNativePipeline(
        videoFile.path,
        jobId: 'job_fb',
        isVoice: true,
        forceRetranslate: true,
      );
      expect(resFallback.success, isTrue);
      expect(PythonBridge.isDaemonRunning, isFalse);

      // Disable daemon explicitly -> PythonBridge.runScript falls back to Process.start()
      PythonBridge.usePersistentDaemon = false;
      final scriptRes = await PythonBridge.runScript(
        'analyze_video.py',
        ['--help'],
        jobId: 'job_script_fb',
      );
      expect(scriptRes.success, isTrue);

      final cliCalls = cliLogFile
          .readAsLinesSync()
          .map((l) => jsonDecode(l) as Map<String, dynamic>)
          .toList();
      expect(cliCalls.length, greaterThanOrEqualTo(2));
      expect((cliCalls.first['argv'] as List), containsAll(['translate', '--voice', '--force-translate', '--json']));
      expect((cliCalls.last['argv'] as List), contains('--help'));
    });

    test('Real Python worker_daemon.py responds to ping and tts_preview over stdio', () async {
      EngineResolver.customPythonPath = realPythonBin;
      PythonBridge.customPythonPath = realPythonBin;

      final pingRes = await PythonBridge.callRpc('ping', {}, const Duration(seconds: 15));
      expect(pingRes['status'], equals('ok'));
      expect(PythonBridge.isDaemonRunning, isTrue);

      final voicesRes = await PythonBridge.callRpc(
        'tts_preview',
        {'action': 'get_voices'},
        const Duration(seconds: 10),
      );
      expect(voicesRes['success'], isTrue);
      expect(voicesRes['voices'], isA<List>());
      expect((voicesRes['voices'] as List).isNotEmpty, isTrue);
    });
  });
}
