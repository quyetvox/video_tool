import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import 'python_bridge.dart';

/// Quản lý các "Runtime Components" được TÁCH KHỎI bộ cài và tải lần đầu
/// khi chạy app (giảm kích thước installer):
///   - ffmpeg_win64 : bin/ffmpeg.exe + bin/ffprobe.exe (render, blur, thumbnails)
///   - py_cloud_win64: google-genai/gcs/auth + yt-dlp (Movie Review, Vlog Story,
///                     GCS Sync, Media Downloader)
///
/// Nguồn asset: release "components-v1" (rolling) do CI publish, kèm
/// runtime_manifest.json (sha256) để tự kiểm tra tính toàn vẹn.
/// Mô hình giống AiEnvironmentService (Gói AI Nâng Cao).
class RuntimeComponentsService {
  static const String componentsReleaseTag = 'components-v1';
  static const String componentsRepo = 'quyetvox/video_tool';

  static const String manifestUrl =
      'https://github.com/$componentsRepo/releases/download/$componentsReleaseTag/runtime_manifest.json';

  /// Fallback khi chưa đọc được manifest (chưa có release components-v1).
  static const String defaultFfmpegUrl =
      'https://github.com/$componentsRepo/releases/download/$componentsReleaseTag/SubVideo-FFmpeg-Win64.zip';
  static const String defaultCloudUrl =
      'https://github.com/$componentsRepo/releases/download/$componentsReleaseTag/SubVideo-PyCloud-Win64.zip';

  /// Fallback cuối cho FFmpeg: tải trực tiếp từ mirror công khai và tự trích 2 exe.
  static const String ffmpegMirrorUrl =
      'https://github.com/BtbN/FFmpeg-Builds/releases/download/latest/ffmpeg-master-latest-win64-gpl.zip';

  /// Optional override for isolated testing.
  @visibleForTesting
  static String? customComponentsDir;

  static const List<String> _cloudRequiredDirs = [
    'yt_dlp',
    'google/genai',
    'google/cloud/storage',
    'google/oauth2',
  ];

  /// Thư mục gốc chứa các component (user-writable, không nằm trong Program Files).
  static Directory get componentsDir {
    final override = customComponentsDir;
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
      return Directory(
          p.join(home, 'Library', 'Application Support', 'SubVideo', 'components'));
    }
    return Directory(p.join(home, '.subvideo', 'components'));
  }

  static Directory get ffmpegDir => Directory(p.join(componentsDir.path, 'ffmpeg'));
  static Directory get cloudDir => Directory(p.join(componentsDir.path, 'py_cloud'));

  /// Bin dir chứa ffmpeg/ffprobe — được PythonBridge đưa lên đầu PATH.
  static Directory get ffmpegBinDir => Directory(p.join(ffmpegDir.path, 'bin'));

  /// Site-packages của cloud pack — được PythonBridge đưa vào PYTHONPATH.
  static Directory get cloudSitePackagesDir =>
      Directory(p.join(cloudDir.path, 'site-packages'));

  // ───────────────────────────────────────────────────────────────────────────
  // Readiness checks
  // ───────────────────────────────────────────────────────────────────────────

  static String _binaryName(String base) => Platform.isWindows ? '$base.exe' : base;

  /// FFmpeg sẵn sàng nếu có trong component dir HOẶC được nhúng trong app
  /// (bản offline bundle_ffmpeg=true) HOẶC có sẵn trong PATH hệ thống.
  static bool isFfmpegReady() {
    final exe = _binaryName('ffmpeg');
    if (File(p.join(ffmpegBinDir.path, exe)).existsSync()) return true;
    try {
      final appDir = File(Platform.resolvedExecutable).parent;
      if (File(p.join(appDir.path, 'bin', exe)).existsSync()) return true;
    } catch (_) {}
    return false;
  }

  /// Cloud deps sẵn sàng khi đầy đủ các thư mục module bắt buộc.
  static bool isCloudDepsReady() {
    final sp = cloudSitePackagesDir;
    if (!sp.existsSync()) return false;
    for (final dir in _cloudRequiredDirs) {
      if (!Directory(p.join(sp.path, dir)).existsSync()) return false;
    }
    return true;
  }

  // ───────────────────────────────────────────────────────────────────────────
  // Installers
  // ───────────────────────────────────────────────────────────────────────────

  /// Tải + cài FFmpeg component pack. Trả về true nếu FFmpeg sẵn sàng.
  static Future<bool> downloadAndInstallFfmpeg({
    required void Function(double progress, String message) onProgress,
  }) async {
    if (isFfmpegReady()) return true;
    final manifest = await _fetchManifest();
    final entry = manifest?['ffmpeg_win64'];
    final manifestUrlForPack = entry?['url'] as String?;
    final expectedSha = entry?['sha256'] as String?;
    final ok = await _downloadExtractVerify(
      // Thử lần lượt: pack từ release components-v1 -> fallback mirror công khai
      // (khi release chưa được CI bootstrap lần đầu).
      urls: [
        if (manifestUrlForPack != null) manifestUrlForPack,
        defaultFfmpegUrl,
        ffmpegMirrorUrl,
      ],
      expectedSha256: expectedSha,
      expectedSha256OnlyForFirstUrl: true,
      targetDir: ffmpegDir,
      infoType: 'ffmpeg',
      requiredPaths: ['bin/${_binaryName('ffmpeg')}', 'bin/${_binaryName('ffprobe')}'],
      requiredPathsAreFiles: true,
      onProgress: onProgress,
      labels: ('FFmpeg & FFprobe', 'gói FFmpeg'),
    );
    if (ok) await PythonBridge.restartDaemon();
    return ok || isFfmpegReady();
  }

  /// Tải + cài Python cloud deps pack. Trả về true nếu deps sẵn sàng.
  static Future<bool> downloadAndInstallCloudDeps({
    required void Function(double progress, String message) onProgress,
  }) async {
    if (isCloudDepsReady()) return true;
    final manifest = await _fetchManifest();
    final entry = manifest?['py_cloud_win64'];
    final ok = await _downloadExtractVerify(
      urls: [
        if (entry?['url'] != null) entry!['url'] as String,
        defaultCloudUrl,
      ],
      expectedSha256: entry?['sha256'] as String?,
      expectedSha256OnlyForFirstUrl: false,
      targetDir: cloudDir,
      infoType: 'py_cloud',
      requiredPaths: _cloudRequiredDirs,
      requiredPathsAreFiles: false,
      onProgress: onProgress,
      labels: ('Gói Cloud Python', 'gói Cloud'),
    );
    if (ok) await PythonBridge.restartDaemon();
    return ok || isCloudDepsReady();
  }

  /// Xoá component để giải phóng dung lượng.
  static Future<void> deleteComponent(String subdir) async {
    final dir = Directory(p.join(componentsDir.path, subdir));
    if (dir.existsSync()) {
      dir.deleteSync(recursive: true);
    }
  }

  // ───────────────────────────────────────────────────────────────────────────
  // Internals
  // ───────────────────────────────────────────────────────────────────────────

  /// Đọc runtime_manifest.json từ release components-v1 (không bắt buộc phải có).
  static Future<Map<String, dynamic>?> _fetchManifest() async {
    final client = http.Client();
    try {
      final res = await client
          .get(Uri.parse(manifestUrl))
          .timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map<String, dynamic> && decoded['components'] is Map) {
          return decoded['components'] as Map<String, dynamic>;
        }
      }
    } catch (_) {
      // Không có manifest -> dùng URL mặc định.
    } finally {
      client.close();
    }
    return null;
  }

  static Future<bool> _downloadExtractVerify({
    required List<String> urls,
    required String? expectedSha256,
    bool expectedSha256OnlyForFirstUrl = false,
    required Directory targetDir,
    required String infoType,
    required List<String> requiredPaths,
    required bool requiredPathsAreFiles,
    required void Function(double progress, String message) onProgress,
    required (String, String) labels,
  }) async {
    final (title, packName) = labels;
    final client = http.Client();
    try {
      List<int>? bytes;
      for (int i = 0; i < urls.length && bytes == null; i++) {
        final url = urls[i];
        final isFirstUrl = i == 0;
        // Checksum chỉ áp dụng cho pack từ manifest/release components-v1
        // (mirror fallback là bản build khác nên không khớp sha).
        final shouldVerifySha = expectedSha256 != null &&
            expectedSha256.isNotEmpty &&
            (!expectedSha256OnlyForFirstUrl || isFirstUrl);
        bytes = await _downloadPackBytes(
          url: url,
          shouldVerifySha: shouldVerifySha,
          expectedSha256: expectedSha256,
          packName: packName,
          onProgress: onProgress,
          client: client,
        );
      }
      if (bytes == null) {
        throw Exception('Không tải được $packName từ mọi nguồn.');
      }

      onProgress(0.82, 'Đang giải nén và thiết lập $title...');
      final parentDir = targetDir.parent;
      if (!parentDir.existsSync()) parentDir.createSync(recursive: true);

      final stagingDir = Directory(p.join(parentDir.path, '${p.basename(targetDir.path)}_staging'));
      if (stagingDir.existsSync()) stagingDir.deleteSync(recursive: true);
      stagingDir.createSync(recursive: true);

      final archive = ZipDecoder().decodeBytes(bytes);
      if (archive.isEmpty) {
        throw Exception('$packName rỗng hoặc không hợp lệ.');
      }
      final stagingRoot = p.normalize(stagingDir.absolute.path);
      int processed = 0;
      for (final file in archive) {
        final filename = file.name;
        if (filename.startsWith('__MACOSX') || filename.contains('/.')) continue;
        final outPath = p.normalize(p.join(stagingRoot, filename));
        if (!p.isWithin(stagingRoot, outPath) && outPath != stagingRoot) continue;
        if (file.isFile) {
          final outFile = File(outPath);
          outFile.parent.createSync(recursive: true);
          outFile.writeAsBytesSync(file.content as List<int>, flush: true);
        } else {
          Directory(outPath).createSync(recursive: true);
        }
        processed++;
        if (processed % 50 == 0) {
          onProgress(0.82 + (processed / archive.length) * 0.12,
              'Đang giải nén: $processed / ${archive.length} tệp...');
        }
      }

      onProgress(0.96, 'Đang kiểm tra tính toàn vẹn $packName...');
      if (!_verifyComponentDir(stagingDir,
          infoType: infoType,
          requiredPaths: requiredPaths,
          requiredPathsAreFiles: requiredPathsAreFiles)) {
        throw Exception('$packName thiếu tệp bắt buộc (${requiredPaths.join(", ")}).');
      }

      if (targetDir.existsSync()) targetDir.deleteSync(recursive: true);
      stagingDir.renameSync(targetDir.path);

      onProgress(1.0, 'Hoàn tất cài đặt $title!');
      return true;
    } catch (e) {
      onProgress(0.0, 'Lỗi cài đặt: $e');
      return false;
    } finally {
      client.close();
    }
  }

  /// Tải pack từ một nguồn; trả về null nếu nguồn lỗi (để thử nguồn tiếp theo).
  static Future<List<int>?> _downloadPackBytes({
    required String url,
    required bool shouldVerifySha,
    required String? expectedSha256,
    required String packName,
    required void Function(double progress, String message) onProgress,
    required http.Client client,
  }) async {
    try {
      onProgress(0.05, 'Đang kết nối tải $packName...');
      final response = await client.send(http.Request('GET', Uri.parse(url)));
      if (response.statusCode != 200) {
        onProgress(0.05, 'Nguồn tải phản hồi HTTP ${response.statusCode}, thử nguồn khác...');
        return null;
      }

      final contentLength = response.contentLength ?? 0;
      final builder = BytesBuilder(copy: false);
      int received = 0;
      await for (final chunk in response.stream) {
        builder.add(chunk);
        received += chunk.length;
        if (contentLength > 0) {
          final mb = (received / (1024 * 1024)).toStringAsFixed(1);
          final totalMb = (contentLength / (1024 * 1024)).toStringAsFixed(1);
          onProgress(
            0.05 + (received / contentLength) * 0.70,
            'Đang tải $packName: $mb MB / $totalMb MB (${((received / contentLength) * 100).toInt()}%)',
          );
        } else {
          final mb = (received / (1024 * 1024)).toStringAsFixed(1);
          onProgress(0.4, 'Đang tải $packName: $mb MB...');
        }
      }
      final bytes = builder.takeBytes();

      if (shouldVerifySha) {
        onProgress(0.78, 'Đang kiểm tra checksum SHA-256...');
        final actual = crypto.sha256.convert(bytes).toString();
        if (actual != expectedSha256!.toLowerCase()) {
          onProgress(0.78, 'Checksum không khớp từ nguồn này; thử nguồn khác...');
          return null;
        }
      }
      return bytes;
    } catch (e) {
      onProgress(0.05, 'Tải từ nguồn này lỗi ($e); thử nguồn khác...');
      return null;
    }
  }

  static bool _verifyComponentDir(
    Directory dir, {
    required String infoType,
    required List<String> requiredPaths,
    required bool requiredPathsAreFiles,
  }) {
    if (!dir.existsSync()) return false;
    final infoFile = File(p.join(dir.path, 'runtime_info.json'));
    if (infoFile.existsSync()) {
      try {
        final decoded = jsonDecode(infoFile.readAsStringSync());
        if (decoded is! Map<String, dynamic>) return false;
        final type = decoded['type']?.toString();
        if (type != null && type != infoType) return false;
      } catch (_) {
        return false;
      }
    }
    for (final rel in requiredPaths) {
      final path = p.join(dir.path, rel);
      final ok = requiredPathsAreFiles ? File(path).existsSync() : Directory(path).existsSync();
      if (!ok) return false;
    }
    return true;
  }
}
