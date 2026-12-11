import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'platform_capabilities.dart';
import 'python_bridge.dart';

class AiEnvironmentService {
  static const String manifestUrl =
      'https://raw.githubusercontent.com/quyetvox/Sub-Video/v-flutter/releases/ai/ai_runtime_manifest.json';

  static const String defaultWinUrl =
      'https://github.com/quyetvox/Sub-Video/releases/download/v1.0.1/SubVideo-AI-Runtime-Win64.zip';

  static const String defaultMacUrl =
      'https://github.com/quyetvox/Sub-Video/releases/download/v1.0.1/SubVideo-AI-Runtime-macOS-arm64.zip';

  static const String defaultMacX64Url =
      'https://github.com/quyetvox/Sub-Video/releases/download/v1.0.1/SubVideo-AI-Runtime-macOS-x64.zip';

  /// Optional override for isolated testing.
  @visibleForTesting
  static String? customAiRuntimeDir;

  static const Map<String, String> _pipToModuleMap = {
    'mlx-whisper': 'mlx_whisper',
    'openai-whisper': 'whisper',
    'opencv-python': 'cv2',
    'opencv-python-headless': 'cv2',
    'pillow': 'PIL',
    'rapidocr-onnxruntime': 'rapidocr_onnxruntime',
    'torch': 'torch',
    'torchaudio': 'torchaudio',
    'demucs': 'demucs',
    'numpy': 'numpy',
    'soundfile': 'soundfile',
    'scipy': 'scipy',
    'playwright': 'playwright',
  };

  /// Directory where the On-Demand AI runtime packages reside
  static Directory get aiRuntimeDir {
    final override = customAiRuntimeDir;
    if (override != null && override.isNotEmpty) {
      return Directory(override);
    }

    final home = Platform.isWindows
        ? (Platform.environment['LOCALAPPDATA'] ??
            Platform.environment['USERPROFILE'] ??
            Platform.environment['HOME'] ??
            '')
        : (Platform.environment['HOME'] ?? '');

    if (Platform.isMacOS) {
      return Directory(p.join(home, 'Library', 'Application Support', 'SubVideo', 'ai_runtime'));
    }
    return Directory(p.join(home, '.subvideo', 'ai_runtime'));
  }

  /// Site-packages directory for imported Python AI libraries
  static Directory get sitePackagesDir {
    return Directory(p.join(aiRuntimeDir.path, 'site-packages'));
  }

  static List<String> _requiredModulesForPlatform({
    bool? isMacOS,
    bool? isWindows,
    bool? isSilicon,
  }) {
    final mac = isMacOS ?? Platform.isMacOS;
    final win = isWindows ?? Platform.isWindows;
    if (mac) {
      final silicon = isSilicon ?? isAppleSilicon;
      return silicon
          ? const ['torch', 'demucs', 'mlx_whisper']
          : const ['torch', 'demucs', 'whisper'];
    }
    if (win) {
      return const ['torch', 'demucs', 'whisper'];
    }
    return const ['torch', 'demucs', 'whisper'];
  }

  static bool _hasPythonModule(Directory sitePackages, String moduleName) {
    final clean = moduleName.trim();
    if (clean.isEmpty) return false;
    return Directory(p.join(sitePackages.path, clean)).existsSync() ||
        File(p.join(sitePackages.path, '$clean.py')).existsSync();
  }

  static bool _platformMatchesManifest(
    String manifestPlatform, {
    bool? isMacOS,
    bool? isWindows,
    bool? isSilicon,
  }) {
    final normalized = manifestPlatform.trim().toLowerCase();
    if (normalized.isEmpty) return true;
    final mac = isMacOS ?? Platform.isMacOS;
    final win = isWindows ?? Platform.isWindows;
    if (mac) {
      if (!(normalized.contains('macos') || normalized.contains('darwin'))) {
        return false;
      }
      final silicon = isSilicon ?? isAppleSilicon;
      final isArm =
          normalized.contains('arm64') || normalized.contains('aarch64');
      final isIntel = normalized.contains('x64') ||
          normalized.contains('x86') ||
          normalized.contains('intel');
      if (isArm && isIntel) return true;
      if (isArm) return silicon;
      if (isIntel) return !silicon;
      return true;
    }
    if (win) {
      return normalized.contains('win');
    }
    return normalized.contains('linux');
  }

  /// Verify that an AI runtime root directory contains a valid site-packages folder,
  /// all required platform modules, and (if present) a consistent runtime_info.json manifest.
  @visibleForTesting
  static bool verifyRuntimeDir(
    Directory runtimeDir, {
    bool? isMacOS,
    bool? isWindows,
  }) {
    final sitePackages = Directory(p.join(runtimeDir.path, 'site-packages'));
    if (!sitePackages.existsSync()) {
      return false;
    }

    final required = _requiredModulesForPlatform(
      isMacOS: isMacOS,
      isWindows: isWindows,
    );
    for (final mod in required) {
      if (!_hasPythonModule(sitePackages, mod)) {
        return false;
      }
    }

    final manifestFile = File(p.join(runtimeDir.path, 'runtime_info.json'));
    if (manifestFile.existsSync()) {
      try {
        final decoded = jsonDecode(manifestFile.readAsStringSync());
        if (decoded is! Map<String, dynamic>) {
          return false;
        }
        final type = decoded['type'];
        if (type != null && type.toString() != 'ai_runtime') {
          return false;
        }
        final platform = decoded['platform']?.toString();
        if (platform != null &&
            !_platformMatchesManifest(platform, isMacOS: isMacOS, isWindows: isWindows)) {
          return false;
        }

        final requiredImports = decoded['required_imports'];
        if (requiredImports is List) {
          for (final item in requiredImports) {
            final mod = item.toString().trim();
            if (mod.isNotEmpty && !_hasPythonModule(sitePackages, mod)) {
              return false;
            }
          }
        } else {
          final packages = decoded['packages'];
          if (packages is List) {
            for (final item in packages) {
              final rawPkg = item.toString().trim().toLowerCase();
              if (rawPkg.isEmpty) continue;
              final mod = _pipToModuleMap[rawPkg] ?? rawPkg.replaceAll('-', '_');
              if (!_hasPythonModule(sitePackages, mod)) {
                return false;
              }
            }
          }
        }
      } catch (_) {
        return false;
      }
    }

    return true;
  }

  /// Check if AI runtime libraries (PyTorch, Demucs, Whisper/MLX-Whisper) are available
  static Future<bool> isAiReady() async {
    // 1. Check local on-demand folder (required platform packages + runtime_info.json)
    if (verifyRuntimeDir(aiRuntimeDir)) {
      return true;
    }

    // 2. Fallback check: test if active python currently has all required AI modules (e.g. dev venv)
    try {
      final required = _requiredModulesForPlatform().join(', ');
      final res = await PythonBridge.runCode('import $required; print("AI_OK")');
      if (res.exitCode == 0 && res.stdout.toString().contains('AI_OK')) {
        return true;
      }
    } catch (_) {}

    return false;
  }

  /// Get download URL appropriate for current operating system
  static String getDownloadUrl() {
    if (Platform.isWindows) {
      return defaultWinUrl;
    }
    return isAppleSilicon ? defaultMacUrl : defaultMacX64Url;
  }

  /// Download and install AI Runtime from GitHub Releases
  static Future<bool> downloadAndInstall({
    required void Function(double progress, String message) onProgress,
  }) async {
    final client = http.Client();
    try {
      var url = getDownloadUrl();

      // Attempt to read latest manifest if available
      try {
        final manifestRes = await client.get(Uri.parse(manifestUrl)).timeout(const Duration(seconds: 4));
        if (manifestRes.statusCode == 200) {
          final data = jsonDecode(manifestRes.body);
          if (Platform.isWindows && data['win64']?['url'] != null) {
            url = data['win64']['url'];
          } else if (Platform.isMacOS) {
            final manifestKey =
                isAppleSilicon ? 'macos_arm64' : 'macos_x64';
            if (data[manifestKey]?['url'] != null) {
              url = data[manifestKey]['url'];
            }
          }
        }
      } catch (_) {
        // Fall back to default URL
      }

      onProgress(0.05, 'Đang kết nối đến máy chủ tải gói AI...');
      final request = http.Request('GET', Uri.parse(url));
      final response = await client.send(request);

      if (response.statusCode != 200) {
        throw Exception('Máy chủ phản hồi mã lỗi HTTP ${response.statusCode}');
      }

      final contentLength = response.contentLength ?? 0;
      final bytes = <int>[];
      int received = 0;

      await for (final chunk in response.stream) {
        bytes.addAll(chunk);
        received += chunk.length;
        if (contentLength > 0) {
          final progressOffset = (received / contentLength) * 0.7; // 0.05 -> 0.75
          final mb = (received / (1024 * 1024)).toStringAsFixed(1);
          final totalMb = (contentLength / (1024 * 1024)).toStringAsFixed(1);
          onProgress(
            0.05 + progressOffset,
            'Đang tải gói AI: $mb MB / $totalMb MB (${((received / contentLength) * 100).toInt()}%)',
          );
        } else {
          final mb = (received / (1024 * 1024)).toStringAsFixed(1);
          onProgress(0.4, 'Đang tải gói AI: $mb MB...');
        }
      }

      onProgress(0.80, 'Đang giải nén và thiết lập thư viện AI...');
      return await _extractAndInstallBytes(bytes, onProgress: onProgress);
    } catch (e) {
      onProgress(0.0, 'Lỗi cài đặt: $e');
      return false;
    } finally {
      client.close();
    }
  }

  /// Install AI runtime directly from a local zip file (Offline mode)
  static Future<bool> installFromLocalZip(
    File zipFile, {
    required void Function(double progress, String message) onProgress,
  }) async {
    try {
      if (!zipFile.existsSync()) {
        throw Exception('File zip không tồn tại: ${zipFile.path}');
      }
      onProgress(0.1, 'Đang đọc file zip ngoại tuyến...');
      final bytes = await zipFile.readAsBytes();
      onProgress(0.4, 'Đang giải nén và tích hợp gói AI...');
      return await _extractAndInstallBytes(bytes, onProgress: onProgress);
    } catch (e) {
      onProgress(0.0, 'Lỗi cài đặt từ file: $e');
      return false;
    }
  }

  static Future<bool> _extractAndInstallBytes(
    List<int> bytes, {
    required void Function(double progress, String message) onProgress,
  }) async {
    final targetDir = aiRuntimeDir;
    final parentDir = targetDir.parent;
    if (!parentDir.existsSync()) {
      parentDir.createSync(recursive: true);
    }

    final stagingDir = Directory(p.join(parentDir.path, 'ai_runtime_staging'));
    final backupDir = Directory(p.join(parentDir.path, 'ai_runtime_backup'));

    if (stagingDir.existsSync()) {
      stagingDir.deleteSync(recursive: true);
    }
    stagingDir.createSync(recursive: true);

    try {
      final archive = ZipDecoder().decodeBytes(bytes);
      final totalFiles = archive.length;
      if (totalFiles == 0) {
        throw Exception('Gói AI zip rỗng hoặc không hợp lệ.');
      }

      final stagingRoot = p.normalize(stagingDir.absolute.path);
      int processed = 0;

      for (final file in archive) {
        final filename = file.name;
        if (filename.startsWith('__MACOSX') || filename.contains('/.')) {
          processed++;
          continue;
        }

        final outPath = p.normalize(p.join(stagingRoot, filename));
        if (!p.isWithin(stagingRoot, outPath) && outPath != stagingRoot) {
          processed++;
          continue;
        }

        if (file.isFile) {
          final data = file.content as List<int>;
          final outFile = File(outPath);
          outFile.parent.createSync(recursive: true);
          outFile.writeAsBytesSync(data, flush: true);
        } else {
          Directory(outPath).createSync(recursive: true);
        }

        processed++;
        if (processed % 50 == 0 || processed == totalFiles) {
          final pct = 0.80 + (processed / totalFiles) * 0.15;
          onProgress(pct, 'Đang giải nén: $processed / $totalFiles tệp...');
        }
      }

      onProgress(0.96, 'Đang kiểm tra tính toàn vẹn gói AI...');
      if (!verifyRuntimeDir(stagingDir)) {
        throw Exception(
          'Gói AI thiếu thư viện bắt buộc (${_requiredModulesForPlatform().join(", ")}) hoặc runtime_info.json không khớp nền tảng.',
        );
      }

      if (backupDir.existsSync()) {
        backupDir.deleteSync(recursive: true);
      }

      bool movedOldToBackup = false;
      try {
        if (targetDir.existsSync()) {
          try {
            targetDir.renameSync(backupDir.path);
            movedOldToBackup = true;
          } on FileSystemException {
            // On Windows, a running daemon may hold open DLL handles inside ai_runtime.
            if (PythonBridge.isDaemonRunning) {
              await PythonBridge.shutdownDaemon();
              targetDir.renameSync(backupDir.path);
              movedOldToBackup = true;
            } else {
              rethrow;
            }
          }
        }

        stagingDir.renameSync(targetDir.path);

        if (!verifyRuntimeDir(targetDir)) {
          throw Exception('Xác minh sau khi chuyển đổi ai_runtime thất bại.');
        }

        if (movedOldToBackup && backupDir.existsSync()) {
          try {
            backupDir.deleteSync(recursive: true);
          } catch (_) {
            // Non-fatal: old backup cleanup failed
          }
        }
      } catch (e) {
        if (movedOldToBackup && backupDir.existsSync() && !targetDir.existsSync()) {
          try {
            backupDir.renameSync(targetDir.path);
          } catch (_) {}
        }
        rethrow;
      }
    } catch (_) {
      if (stagingDir.existsSync()) {
        try {
          stagingDir.deleteSync(recursive: true);
        } catch (_) {}
      }
      rethrow;
    }

    await PythonBridge.restartDaemon();
    onProgress(1.0, 'Hoàn tất cài đặt Gói AI Nâng Cao!');
    return true;
  }

  /// Remove AI runtime to free space
  static Future<void> deleteAiRuntime() async {
    final dir = aiRuntimeDir;
    if (dir.existsSync()) {
      dir.deleteSync(recursive: true);
    }
  }
}
