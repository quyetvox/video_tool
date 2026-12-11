import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;

class EngineExecutionTarget {
  final String executable;
  final List<String> defaultPrefixArgs;
  final String source; // 'hot_patch', 'bundled', 'dev_source', or 'fallback'
  final bool isProcess;
  final String version;

  const EngineExecutionTarget({
    required this.executable,
    this.defaultPrefixArgs = const [],
    required this.source,
    this.isProcess = true,
    this.version = '1.0.0',
  });
}

class EngineResolver {
  static String? customPythonPath;

  static Directory get hotPatchDir {
    final home = Platform.isWindows
        ? (Platform.environment['LOCALAPPDATA'] ?? Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'] ?? '')
        : (Platform.environment['HOME'] ?? '');
    if (Platform.isMacOS) {
      return Directory(p.join(home, 'Library', 'Application Support', 'SubVideo', 'engine'));
    }
    return Directory(p.join(home, '.subvideo', 'engine'));
  }

  static int compareSemVer(String v1, String v2) {
    final clean1 = v1.replaceAll(RegExp(r'[^0-9.]'), '');
    final clean2 = v2.replaceAll(RegExp(r'[^0-9.]'), '');
    final parts1 = clean1.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final parts2 = clean2.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    for (int i = 0; i < 3; i++) {
      final p1 = i < parts1.length ? parts1[i] : 0;
      final p2 = i < parts2.length ? parts2[i] : 0;
      if (p1 != p2) return p1.compareTo(p2);
    }
    return 0;
  }

  static String readEngineVersion(Directory dir) {
    try {
      final verFile = File(p.join(dir.path, 'VERSION'));
      if (verFile.existsSync()) return verFile.readAsStringSync().trim();
      final verFile2 = File(p.join(dir.path, 'py_engine', 'VERSION'));
      if (verFile2.existsSync()) return verFile2.readAsStringSync().trim();
      final manifest = File(p.join(dir.path, 'engine_manifest.json'));
      if (manifest.existsSync()) {
        final json = jsonDecode(manifest.readAsStringSync());
        if (json is Map && json['version'] != null) return json['version'].toString().trim();
      }
    } catch (_) {}
    return '0.0.0';
  }

  static const Map<String, String> _engineModulePaths = {
    'main': 'engine/cli/main',
    'worker_daemon': 'engine/cli/worker_daemon',
    'batch_translate': 'engine/cli/batch_translate',
    'ocr_translator': 'engine/cli/ocr_translator',
    'ocr_cli': 'engine/cli/ocr_cli',
    'long_video_orchestrator': 'engine/features/long_video/orchestrator',
    'movie_review_orchestrator': 'engine/features/movie_review/orchestrator',
    'vlog_story_orchestrator': 'engine/features/vlog_story/orchestrator',
    'lecture_illustrator_orchestrator': 'engine/features/lecture_illustrator/orchestrator',
    'tts_studio_tool': 'engine/features/tts_studio/tts_studio_tool',
    'narration_voice_generator': 'engine/features/tts_studio/narration_voice_generator',
    'narrate': 'engine/features/tts_studio/narrate',
    'download': 'engine/features/downloader/download',
    'media_link_tool': 'engine/features/downloader/media_link_tool',
    'storage': 'engine/features/cloud_storage/storage',
    'composite_render': 'engine/features/render/composite_render',
    'html_to_mp4': 'engine/features/render/html_to_mp4',
    'trim': 'engine/media_tools/trim',
    'concat': 'engine/media_tools/concat',
    'compress_video': 'engine/media_tools/compress_video',
    'analyze_video': 'engine/media_tools/analyze_video',
    'extract_frames': 'engine/media_tools/extract_frames',
    'detect_text_boxes': 'engine/media_tools/detect_text_boxes',
    'blur_text_boxes': 'engine/media_tools/blur_text_boxes',
    'remove_text': 'engine/media_tools/remove_text',
    'copyright_scan': 'engine/media_tools/copyright_scan',
    'process_video_segment': 'engine/media_tools/process_video_segment',
  };

  static File? _findMainFile(String basePath) {
    // compileall -b places .pyc next to .py (flat), not in __pycache__.
    final candidates = [
      p.join(basePath, 'py_engine', 'engine', 'cli', 'main.pyc'),
      p.join(basePath, 'py_engine', 'engine', 'cli', 'main.py'),
      p.join(basePath, 'engine', 'cli', 'main.pyc'),
      p.join(basePath, 'engine', 'cli', 'main.py'),
    ];
    for (final path in candidates) {
      final f = File(path);
      if (f.existsSync()) return f;
    }
    return null;
  }

  /// Checks whether a .pyc bytecode file has a magic number compatible with pythonBin.
  /// Returns true if valid or if not a .pyc file. Returns false if magic number mismatch
  /// or corrupt, allowing EngineResolver to safely fallback and avoid 'Bad magic number' crashes.
  static bool isPycCompatible(File pycFile, String pythonBin) {
    if (!pycFile.path.endsWith('.pyc')) return true;
    try {
      if (!pycFile.existsSync() || pycFile.lengthSync() < 16) return false;
      final raf = pycFile.openSync(mode: FileMode.read);
      try {
        final header = raf.readSync(4);
        if (header.length < 4) return false;

        // Fast zero-overhead check for Python 3.11 bytecode magic: 0xa7, 0x0d, 0x0d, 0x0a
        if (header[0] == 0xa7 && header[1] == 0x0d && header[2] == 0x0d && header[3] == 0x0a) {
          return true;
        }
      } finally {
        raf.closeSync();
      }

      // Dynamic probe: escape backslashes for Windows paths passed into Python inline script
      final escapedPath = pycFile.path.replaceAll(r'\', r'\\');
      final probe = Process.runSync(pythonBin, [
        '-c',
        'import sys, importlib.util as u; f=open("$escapedPath", "rb"); m=f.read(4); sys.exit(0 if m==u.MAGIC_NUMBER else 1)',
      ]);
      return probe.exitCode == 0;
    } catch (_) {
      return false;
    }
  }

  /// Resolves any script file (e.g. 'composite_render.py', 'trim.py', 'download.py')
  /// with automatic fallback between .py and .pyc across Hot-Patch, Bundled, and Dev Source.
  static File? resolveScript(String scriptName) {
    if (p.isAbsolute(scriptName)) {
      final f = File(scriptName);
      if (f.existsSync()) return f;
      if (scriptName.endsWith('.py')) {
        final pyc = File('${scriptName}c');
        if (pyc.existsSync()) return pyc;
      } else if (scriptName.endsWith('.pyc')) {
        final py = File(scriptName.substring(0, scriptName.length - 1));
        if (py.existsSync()) return py;
      }
    }

    final bareName = p.basenameWithoutExtension(scriptName);
    final engineRel = _engineModulePaths[bareName];
    final scriptCandidates = <String>[
      if (engineRel != null) ...[
        p.joinAll('$engineRel.py'.split('/')),
        p.joinAll('$engineRel.pyc'.split('/')),
      ],
      if (scriptName.contains('/') || scriptName.contains(r'\')) scriptName,
    ];

    final baseDirs = <String>[];

    // 1. Dev Source Project Root (Ưu tiên trong môi trường dev để mã nguồn đang code có hiệu lực ngay)
    final projectRoot = _findProjectRoot();
    if (projectRoot != null) {
      baseDirs.add(p.join(projectRoot.path, 'py_engine'));
      baseDirs.add(projectRoot.path);
    }

    // 2. Known fallback dev root
    const knownDev = '/Users/voquyt/Documents/projects/video/Sub-Video';
    if (Directory(knownDev).existsSync()) {
      baseDirs.add(p.join(knownDev, 'py_engine'));
      baseDirs.add(knownDev);
    }

    // 3. Hot-Patch directory
    baseDirs.add(p.join(hotPatchDir.path, 'py_engine'));
    baseDirs.add(hotPatchDir.path);

    // 4. App Bundle directory
    try {
      final execFile = File(Platform.resolvedExecutable);
      final appDir = execFile.parent;
      final resourcesDir = Platform.isMacOS ? appDir.parent.uri.resolve('Resources').toFilePath() : appDir.path;
      baseDirs.add(p.join(resourcesDir, 'py_engine'));
      baseDirs.add(resourcesDir);
      baseDirs.add(p.join(appDir.path, 'py_engine'));
      baseDirs.add(appDir.path);
    } catch (_) {}

    for (final dir in baseDirs) {
      for (final sc in scriptCandidates) {
        final candidate = File(p.join(dir, sc));
        if (candidate.existsSync()) {
          return candidate;
        }
      }
    }

    return null;
  }

  /// Resolves the Python Engine execution target with SemVer priority:
  /// - If Hot-Patch version > (Bundled or Dev version): uses hot_patch.
  /// - Otherwise: uses dev_source (in development) or bundled (in release).
  static EngineExecutionTarget resolveEngine() {
    final pythonBin = findPythonBinary();

    // 1. Probe Dev Source
    final projectRoot = _findProjectRoot();
    File? devMain;
    String devVer = '0.0.0';
    if (projectRoot != null) {
      final candidate = _findMainFile(projectRoot.path);
      if (candidate != null) {
        devMain = candidate;
        devVer = readEngineVersion(Directory(p.join(projectRoot.path, 'py_engine')));
      }
    }

    // 2. Probe App Bundle Directory
    File? bundledMain;
    String bundledVer = '0.0.0';
    try {
      final execFile = File(Platform.resolvedExecutable);
      final appDir = execFile.parent;
      final resourcesDir = Platform.isMacOS ? appDir.parent.uri.resolve('Resources').toFilePath() : appDir.path;

      final bMain = _findMainFile(resourcesDir) ?? _findMainFile(appDir.path);
      if (bMain != null) {
        bundledMain = bMain;
        bundledVer = readEngineVersion(Directory(bMain.parent.path));
      }
    } catch (_) {}

    // 3. Probe Hot-Patch Directory
    File? patchMain;
    String patchVer = '0.0.0';
    final pMain = _findMainFile(hotPatchDir.path);
    if (pMain != null) {
      if (pMain.path.endsWith('.pyc') && !isPycCompatible(pMain, pythonBin)) {
        // Bad magic number detected: Auto-purge incompatible patch to protect runtime
        try {
          hotPatchDir.deleteSync(recursive: true);
        } catch (_) {}
      } else {
        patchMain = pMain;
        patchVer = readEngineVersion(hotPatchDir);
      }
    }

    // ── SEMVER-AWARE RESOLUTION ──
    // In Dev Mode: Dev source is authoritative unless HotPatch is strictly newer
    if (devMain != null) {
      if (patchMain != null && compareSemVer(patchVer, devVer) > 0) {
        return EngineExecutionTarget(
          executable: pythonBin,
          defaultPrefixArgs: [patchMain.path],
          source: 'hot_patch',
          version: patchVer,
        );
      }
      return EngineExecutionTarget(
        executable: pythonBin,
        defaultPrefixArgs: [devMain.path],
        source: 'dev_source',
        version: devVer,
      );
    }

    // In Bundled App Mode: Bundled resources authoritative unless HotPatch is strictly newer
    if (bundledMain != null) {
      if (patchMain != null && compareSemVer(patchVer, bundledVer) > 0) {
        return EngineExecutionTarget(
          executable: pythonBin,
          defaultPrefixArgs: [patchMain.path],
          source: 'hot_patch',
          version: patchVer,
        );
      }
      return EngineExecutionTarget(
        executable: pythonBin,
        defaultPrefixArgs: [bundledMain.path],
        source: 'bundled',
        version: bundledVer,
      );
    }

    // Fallback to Hot-Patch if available
    if (patchMain != null) {
      return EngineExecutionTarget(
        executable: pythonBin,
        defaultPrefixArgs: [patchMain.path],
        source: 'hot_patch',
        version: patchVer,
      );
    }

    // Default fallback
    final fallbackScript = File('py_engine/engine/cli/main.pyc').existsSync()
        ? 'py_engine/engine/cli/main.pyc'
        : 'py_engine/engine/cli/main.py';
    return EngineExecutionTarget(
      executable: pythonBin,
      defaultPrefixArgs: [fallbackScript],
      source: 'fallback',
      isProcess: true,
      version: '1.0.0',
    );
  }

  /// Resolves the authoritative main CLI target across hot_patch, bundled, and dev_source.
  static EngineExecutionTarget resolveMainCli() => resolveEngine();

  /// Resolves arguments for launching the persistent JSON-RPC worker daemon
  /// consistently across hot_patch, bundled, and dev_source on macOS and Windows.
  static List<String> resolveWorkerDaemonArgs({EngineExecutionTarget? target}) {
    final resolved = target ?? resolveMainCli();
    if (resolved.defaultPrefixArgs.isNotEmpty) {
      final mainFile = File(resolved.defaultPrefixArgs.first);
      final cliDir = mainFile.parent;
      final pyFile = File(p.join(cliDir.path, 'worker_daemon.py'));
      final pycFile = File(p.join(cliDir.path, 'worker_daemon.pyc'));

      if (resolved.source == 'dev_source') {
        if (pyFile.existsSync()) return [pyFile.path];
        if (pycFile.existsSync() && isPycCompatible(pycFile, resolved.executable)) {
          return [pycFile.path];
        }
      } else {
        if (pycFile.existsSync() && isPycCompatible(pycFile, resolved.executable)) {
          return [pycFile.path];
        }
        if (pyFile.existsSync()) return [pyFile.path];
      }

      return [...resolved.defaultPrefixArgs, 'daemon'];
    }

    final script = resolveScript('worker_daemon');
    if (script != null && (!script.path.endsWith('.pyc') || isPycCompatible(script, resolved.executable))) {
      return [script.path];
    }

    return [p.join('py_engine', 'engine', 'cli', 'worker_daemon.py')];
  }

  /// Resolves the full EngineExecutionTarget for the persistent worker daemon.
  static EngineExecutionTarget resolveWorkerDaemon() {
    final base = resolveMainCli();
    return EngineExecutionTarget(
      executable: base.executable,
      defaultPrefixArgs: resolveWorkerDaemonArgs(target: base),
      source: base.source,
      isProcess: base.isProcess,
      version: base.version,
    );
  }

  /// Finds Python binary with priority:
  /// 1. Custom configured path
  /// 2. Hot-Patch standalone python (`~/Library/Application Support/SubVideo/engine/python/bin/python3`)
  /// 3. App Bundle embedded standalone python (`Contents/Frameworks/python/bin/python3`)
  /// 4. Dev environment venv (`<ProjectRoot>/.venv/bin/python`)
  /// 5. System python3
  static String findPythonBinary() {
    if (customPythonPath != null && customPythonPath!.isNotEmpty && File(customPythonPath!).existsSync()) {
      return customPythonPath!;
    }

    final isWindows = Platform.isWindows;

    // 1. Hot-Patch Python
    final patchPy = File(p.join(
      hotPatchDir.path,
      'python',
      isWindows ? 'python.exe' : 'bin/python3',
    ));
    if (patchPy.existsSync()) {
      _ensureExecutable(patchPy.path);
      return patchPy.path;
    }

    // 2. App Bundle Embedded Python
    try {
      final execFile = File(Platform.resolvedExecutable);
      final appDir = execFile.parent;

      // macOS Frameworks layout: <App.app>/Contents/Frameworks/python/bin/python3
      if (Platform.isMacOS) {
        final fwPy = File(p.join(appDir.parent.path, 'Frameworks', 'python', 'bin', 'python3'));
        if (fwPy.existsSync()) {
          _ensureExecutable(fwPy.path);
          return fwPy.path;
        }
      }

      // Windows / Linux direct layout: <AppDir>/python/python.exe
      final directPy = File(p.join(appDir.path, 'python', isWindows ? 'python.exe' : 'bin/python3'));
      if (directPy.existsSync()) {
        _ensureExecutable(directPy.path);
        return directPy.path;
      }
    } catch (_) {}

    // 3. Dev Environment .venv
    final projectRoot = _findProjectRoot();
    if (projectRoot != null) {
      final venvPy = File(p.join(
        projectRoot.path,
        '.venv',
        isWindows ? 'Scripts/python.exe' : 'bin/python',
      ));
      if (venvPy.existsSync()) {
        return venvPy.path;
      }
    }

    // 4. System Python candidates
    final systemCandidates = isWindows
        ? ['python.exe', 'python3.exe']
        : [
            '/opt/homebrew/bin/python3',
            '/usr/local/bin/python3',
            '/usr/bin/python3',
            'python3',
            'python',
          ];

    for (final c in systemCandidates) {
      if (c.startsWith('/') && File(c).existsSync()) {
        return c;
      }
      try {
        final whichCmd = isWindows ? 'where' : 'which';
        final res = Process.runSync(whichCmd, [c]);
        if (res.exitCode == 0 && res.stdout.toString().trim().isNotEmpty) {
          final firstLine = res.stdout.toString().trim().split('\n').first.trim();
          if (File(firstLine).existsSync()) {
            return firstLine;
          }
        }
      } catch (_) {}
    }

    return isWindows ? 'python.exe' : 'python3';
  }

  static void _ensureExecutable(String filePath) {
    if (Platform.isMacOS || Platform.isLinux) {
      try {
        Process.runSync('chmod', ['+x', filePath]);
      } catch (_) {}
      if (Platform.isMacOS) {
        try {
          Process.runSync('xattr', ['-d', 'com.apple.quarantine', filePath]);
        } catch (_) {}
      }
    }
  }

  static Directory? _findProjectRoot() {
    Directory curr = Directory.current.absolute;
    for (int i = 0; i < 10; i++) {
      if ((File(p.join(curr.path, 'config.yaml')).existsSync() ||
              Directory(p.join(curr.path, 'resources')).existsSync() ||
              Directory(p.join(curr.path, 'assets')).existsSync()) &&
          Directory(p.join(curr.path, 'py_engine')).existsSync()) {
        return curr;
      }
      final parent = curr.parent;
      if (parent.path == curr.path) break;
      curr = parent;
    }

    final knownDevRoot = Directory('/Users/voquyt/Documents/projects/video/Sub-Video');
    if (knownDevRoot.existsSync()) {
      return knownDevRoot;
    }

    return null;
  }
}
