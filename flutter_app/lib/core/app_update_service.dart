import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'app_constants.dart';
import 'license_service.dart';
import 'platform_capabilities.dart';

String get _platformKey {
  if (!Platform.isMacOS) return 'WINDOWS_X64';
  return isAppleSilicon ? 'MACOS_ARM64' : 'MACOS_X64';
}

class AppUpdateRelease {
  final String tagName;
  final String version;
  final String releaseNotes;
  final String htmlUrl;
  final DateTime publishedAt;
  final String? assetDownloadUrl;
  final String? assetName;
  final int assetSizeBytes;

  const AppUpdateRelease({
    required this.tagName,
    required this.version,
    required this.releaseNotes,
    required this.htmlUrl,
    required this.publishedAt,
    this.assetDownloadUrl,
    this.assetName,
    this.assetSizeBytes = 0,
  });

  factory AppUpdateRelease.fromJson(Map<String, dynamic> json, {String? machineId}) {
    // 1. Định dạng từ Máy chủ Sub-Video Backend (Ưu tiên)
    if (json.containsKey('platform') || json.containsKey('changelogMd')) {
      final ver = json['version']?.toString() ?? '1.0.0';
      final platformKey = json['platform']?.toString() ?? '';
      final notes = json['changelogMd']?.toString() ?? 'Bản cập nhật mới qua máy chủ Sub-Video.';
      final pubAt = DateTime.tryParse(json['releaseDate']?.toString() ?? '') ?? DateTime.now();
      final filename = platformKey == 'WINDOWS_X64' ? 'Sub-Video-v$ver-win.exe' : 'Sub-Video-v$ver-mac.dmg';
      final dlUrl = '${AppConstants.defaultApiBaseUrl}/releases/download?platform=$platformKey&version=$ver&isAppUpdate=true${machineId != null ? '&machine_id=$machineId' : ''}';

      return AppUpdateRelease(
        tagName: 'v$ver',
        version: ver,
        releaseNotes: notes,
        htmlUrl: AppConstants.websiteUrl,
        publishedAt: pubAt,
        assetDownloadUrl: dlUrl,
        assetName: filename,
        assetSizeBytes: (json['fileSizeBytes'] as num?)?.toInt() ?? 0,
      );
    }

    // 2. Định dạng tương thích (Assets)
    final tag = json['tag_name']?.toString() ?? 'v1.0.0';
    final cleanVer = tag.replaceAll(RegExp(r'[^0-9.]'), '');
    final notes = json['body']?.toString() ?? 'Bản cập nhật mới với nhiều cải tiến và vá lỗi.';
    final html = json['html_url']?.toString() ?? '';
    final pubAt = DateTime.tryParse(json['published_at']?.toString() ?? '') ?? DateTime.now();

    String? matchedUrl;
    String? matchedName;
    int matchedSize = 0;

    final assets = json['assets'] as List<dynamic>? ?? [];
    for (final asset in assets) {
      if (asset is Map<String, dynamic>) {
        final name = asset['name']?.toString() ?? '';
        final url = asset['browser_download_url']?.toString() ?? '';
        final size = (asset['size'] as num?)?.toInt() ?? 0;

        if (Platform.isWindows) {
          if (name.endsWith('.exe')) {
            matchedUrl = url;
            matchedName = name;
            matchedSize = size;
            break;
          } else if (name.endsWith('.zip') && matchedUrl == null) {
            matchedUrl = url;
            matchedName = name;
            matchedSize = size;
          }
        } else if (Platform.isMacOS && name.endsWith('.dmg')) {
          final lower = name.toLowerCase();
          final isArmAsset =
              lower.contains('arm64') || lower.contains('aarch64');
          final isX64Asset = lower.contains('x86_64') ||
              lower.contains('x64') ||
              lower.contains('intel');
          // Skip DMGs built for the other architecture; generic names match both.
          final archMatches = isAppleSilicon ? !isX64Asset : !isArmAsset;
          if (archMatches) {
            matchedUrl = url;
            matchedName = name;
            matchedSize = size;
            break;
          }
        }
      }
    }

    return AppUpdateRelease(
      tagName: tag,
      version: cleanVer.isEmpty ? '1.0.0' : cleanVer,
      releaseNotes: notes,
      htmlUrl: html,
      publishedAt: pubAt,
      assetDownloadUrl: matchedUrl,
      assetName: matchedName,
      assetSizeBytes: matchedSize,
    );
  }
}

class AppUpdateService {
  /// Compare SemVer (e.g. 1.0.1 > 1.0.0)
  static int compareSemVer(String v1, String v2) {
    final clean1 = v1.replaceAll(RegExp(r'[^0-9.]'), '');
    final clean2 = v2.replaceAll(RegExp(r'[^0-9.]'), '');
    final p1 = clean1.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final p2 = clean2.split('.').map((e) => int.tryParse(e) ?? 0).toList();

    for (int i = 0; i < 3; i++) {
      final n1 = i < p1.length ? p1[i] : 0;
      final n2 = i < p2.length ? p2[i] : 0;
      if (n1 != n2) return n1.compareTo(n2);
    }
    return 0;
  }

  /// Checks if a newer App release is available from the Sub-Video server
  static Future<AppUpdateRelease?> checkAppUpdate() async {
    const currentVer = AppConstants.appVersion;
    final platformKey = _platformKey;

    try {
      final machineId = await LicenseService.getMachineId();
      final backendUri = Uri.parse('${AppConstants.defaultApiBaseUrl}/releases/latest?platform=$platformKey');
      final resp = await http.get(backendUri).timeout(const Duration(seconds: 6));

      if (resp.statusCode == 200) {
        final data = jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;

        // 1. Ưu tiên đọc trực tiếp node release chỉ định cho platform nếu backend trả về
        if (data['release'] is Map<String, dynamic>) {
          final relItem = data['release'] as Map<String, dynamic>;
          final ver = relItem['version']?.toString() ?? '';
          if (compareSemVer(ver, currentVer) > 0) {
            return AppUpdateRelease.fromJson(relItem, machineId: machineId);
          }
        }

        // 2. Fallback duyệt mảng releases
        final releasesList = data['releases'] as List<dynamic>? ?? [];
        for (final item in releasesList) {
          if (item is Map<String, dynamic> && item['platform'] == platformKey) {
            final ver = item['version']?.toString() ?? '';
            if (compareSemVer(ver, currentVer) > 0) {
              return AppUpdateRelease.fromJson(item, machineId: machineId);
            }
          }
        }
      }
    } catch (_) {
      // Bỏ qua lỗi kết nối khi kiểm tra cập nhật ngầm
    }
    return null;
  }

  /// Downloads the release installer (.exe on Windows, .dmg on macOS) and launches installer
  static Future<bool> downloadAndInstallUpdate(
    AppUpdateRelease release, {
    Function(double progress, String status)? onProgress,
  }) async {
    if (release.assetDownloadUrl == null || release.assetDownloadUrl!.isEmpty) {
      throw Exception('Không tìm thấy tệp cài đặt phù hợp cho hệ điều hành hiện tại.');
    }

    final downloadUrl = release.assetDownloadUrl!;
    final fileName = release.assetName ?? (Platform.isWindows ? 'SubVideo_Setup.exe' : 'SubVideo.dmg');

    onProgress?.call(0.05, 'Đang chuẩn bị thư mục tải xuống...');
    final tempDir = await getTemporaryDirectory();
    final targetFile = File(p.join(tempDir.path, fileName));

    if (targetFile.existsSync()) {
      targetFile.deleteSync();
    }

    onProgress?.call(0.1, 'Đang kết nối tới máy chủ Sub-Video...');
    final client = http.Client();
    final request = http.Request('GET', Uri.parse(downloadUrl));
    final response = await client.send(request);

    if (response.statusCode != 200) {
      throw Exception('Tải bản cập nhật thất bại (HTTP ${response.statusCode})');
    }

    final contentLength = response.contentLength ?? release.assetSizeBytes;
    final sink = targetFile.openWrite();
    int received = 0;

    await for (final chunk in response.stream) {
      sink.add(chunk);
      received += chunk.length;
      if (contentLength > 0) {
        final pct = received / contentLength;
        onProgress?.call(0.1 + pct * 0.85, 'Đang tải bản cập nhật: ${(pct * 100).toStringAsFixed(0)}%');
      }
    }
    await sink.flush();
    await sink.close();

    onProgress?.call(1.0, 'Đã tải xong! Đang khởi động trình cài đặt...');

    // Gửi telemetry ghi nhận lượt cập nhật thành công lên server
    try {
      final machineId = await LicenseService.getMachineId();
      final telemetryUri = Uri.parse('${AppConstants.defaultApiBaseUrl}/telemetry/update_success');
      http.post(
        telemetryUri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'machineId': machineId,
          'fromVersion': AppConstants.appVersion,
          'toVersion': release.version,
          'platform': _platformKey,
          'updateType': 'APP_RELEASE',
        }),
      ).timeout(const Duration(seconds: 4)).then((_) {}).catchError((_) {});
    } catch (_) {}

    // Launch Installer based on Platform
    if (Platform.isWindows) {
      // Inno Setup supports /SILENT /CLOSEAPPLICATIONS
      await Process.start(
        targetFile.path,
        ['/SILENT', '/CLOSEAPPLICATIONS', '/RESTARTAPPLICATIONS'],
        mode: ProcessStartMode.detached,
      );
    } else if (Platform.isMacOS) {
      // Open DMG for user
      await Process.run('open', [targetFile.path]);
    }

    return true;
  }
}
