import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import 'python_bridge.dart';

class CustomVoiceInfo {
  final String id;
  final String name;
  final String fullId;
  final String engine;
  final String? referencePath;
  final DateTime? createdAt;
  final bool isEnabled;

  const CustomVoiceInfo({
    required this.id,
    required this.name,
    required this.fullId,
    required this.engine,
    this.referencePath,
    this.createdAt,
    this.isEnabled = true,
  });

  factory CustomVoiceInfo.fromJson(Map<String, dynamic> json) {
    final id = json['id']?.toString() ?? '';
    final name = json['name']?.toString() ?? id;
    final engine = json['engine']?.toString() ?? 'vieneu';
    final ref = json['reference_path']?.toString() ?? json['reference_file']?.toString();
    final enabled = json['enabled'] != false;
    DateTime? dt;
    if (json['created_at'] != null) {
      dt = DateTime.tryParse(json['created_at'].toString());
    }
    return CustomVoiceInfo(
      id: id,
      name: name,
      fullId: id.startsWith('custom:') ? id : 'custom:$id',
      engine: engine,
      referencePath: ref,
      createdAt: dt,
      isEnabled: enabled,
    );
  }

  File? get referenceAudioFile {
    final dir = CustomVoiceService.getVoicesDirectory();
    final cleanId = id.startsWith('custom:') ? id.substring(7) : id;
    final f = File(p.join(dir.path, cleanId, referencePath ?? 'reference.wav'));
    return f.existsSync() ? f : null;
  }

  CustomVoiceInfo copyWith({
    String? id,
    String? name,
    String? fullId,
    String? engine,
    String? referencePath,
    DateTime? createdAt,
    bool? isEnabled,
  }) {
    return CustomVoiceInfo(
      id: id ?? this.id,
      name: name ?? this.name,
      fullId: fullId ?? this.fullId,
      engine: engine ?? this.engine,
      referencePath: referencePath ?? this.referencePath,
      createdAt: createdAt ?? this.createdAt,
      isEnabled: isEnabled ?? this.isEnabled,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'full_id': fullId,
        'engine': engine,
        'reference_path': referencePath,
        'created_at': createdAt?.toIso8601String(),
        'enabled': isEnabled,
      };
}

class CustomVoiceService {
  static Directory? customVoicesDir;

  static Directory getVoicesDirectory() {
    if (customVoicesDir != null) return customVoicesDir!;
    final customEnv = Platform.environment['SUBVIDEO_VOICES_DIR'];
    if (customEnv != null && customEnv.isNotEmpty) {
      return Directory(customEnv);
    }
    final home = Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'] ?? '';
    if (home.isNotEmpty) {
      return Directory(p.join(home, '.subvideo', 'voices'));
    }
    return Directory(p.join(Directory.current.path, '.subvideo', 'voices'));
  }

  /// Quét nhanh thư mục ~/.subvideo/voices/ để lấy danh sách giọng đã huấn luyện
  static List<CustomVoiceInfo> loadVoicesFromDisk() {
    final dir = getVoicesDirectory();
    if (!dir.existsSync()) return [];

    final list = <CustomVoiceInfo>[];
    try {
      final entries = dir.listSync();
      for (final e in entries) {
        if (e is Directory) {
          final metaFile = File(p.join(e.path, 'metadata.json'));
          if (metaFile.existsSync()) {
            try {
              final raw = metaFile.readAsStringSync();
              final data = json.decode(raw);
              if (data is Map<String, dynamic>) {
                list.add(CustomVoiceInfo.fromJson(data));
              }
            } catch (_) {}
          }
        }
      }
    } catch (_) {}
    return list;
  }

  /// Gọi Python CLI để huấn luyện / nhân bản mẫu giọng nói bằng VieNeu-TTS
  static Future<CustomVoiceInfo?> trainVoice({
    required String name,
    required String audioPath,
    String? id,
    bool isEnabled = true,
    void Function(double pct, String stage, String msg)? onProgress,
  }) async {
    final rootDir = PythonBridge.resolveRootDir();
    final pythonBin = PythonBridge.resolvePythonBin();
    final scriptPath = p.join(rootDir, 'py_engine', 'engine', 'cli', 'voice_train_cli.py');
    final env = PythonBridge.buildEnvironment(rootDir: rootDir, pythonBin: pythonBin);

    final args = [
      scriptPath,
      '--action',
      'train',
      '--name',
      name,
      if (id != null && id.isNotEmpty) ...['--id', id],
      '--audio-files',
      audioPath,
      '--json',
    ];

    try {
      final process = await Process.start(
        pythonBin,
        args,
        environment: env,
        workingDirectory: rootDir,
      );

      CustomVoiceInfo? resultVoice;

      process.stdout.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
        final trimmed = line.trim();
        if (trimmed.isEmpty) return;
        try {
          final obj = json.decode(trimmed);
          if (obj is Map<String, dynamic>) {
            if (obj['type'] == 'progress') {
              final pct = (obj['pct'] as num?)?.toDouble() ?? 0.0;
              final stage = obj['stage']?.toString() ?? '';
              final msg = obj['message']?.toString() ?? '';
              onProgress?.call(pct, stage, msg);
            } else if (obj['success'] == true && obj['voice_id'] != null) {
              resultVoice = CustomVoiceInfo.fromJson(obj);
            }
          }
        } catch (_) {}
      });

      final exitCode = await process.exitCode;
      if (exitCode == 0) {
        final resV = resultVoice;
        if (!isEnabled && resV != null) {
          await toggleVoiceEnabled(resV.id, false);
        }
        // Cập nhật lại từ đĩa để lấy đầy đủ metadata
        final all = loadVoicesFromDisk();
        final match = all.firstWhere(
          (v) => v.id == (resultVoice?.id ?? id ?? name),
          orElse: () => resultVoice ?? CustomVoiceInfo(
            id: id ?? name,
            name: name,
            fullId: 'custom:${id ?? name}',
            engine: 'vieneu',
            isEnabled: isEnabled,
          ),
        );
        return match;
      }
    } catch (_) {}
    return null;
  }

  /// Đổi tên hiển thị của giọng cá nhân đã huấn luyện
  static Future<bool> updateVoiceName(String voiceId, String newName) async {
    final cleanId = voiceId.startsWith('custom:') ? voiceId.substring(7) : voiceId;
    final dir = getVoicesDirectory();
    final metaFile = File(p.join(dir.path, cleanId, 'metadata.json'));
    if (!metaFile.existsSync()) return false;

    try {
      final raw = metaFile.readAsStringSync();
      final data = json.decode(raw);
      if (data is Map<String, dynamic>) {
        data['name'] = newName.trim();
        data['updated_at'] = DateTime.now().toIso8601String();
        metaFile.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(data));
        return true;
      }
    } catch (_) {}

    // Fallback qua Python CLI
    try {
      final rootDir = PythonBridge.resolveRootDir();
      final pythonBin = PythonBridge.resolvePythonBin();
      final scriptPath = p.join(rootDir, 'py_engine', 'engine', 'cli', 'voice_train_cli.py');
      final env = PythonBridge.buildEnvironment(rootDir: rootDir, pythonBin: pythonBin);
      final res = await Process.run(
        pythonBin,
        [scriptPath, '--action', 'rename', '--id', cleanId, '--name', newName.trim(), '--json'],
        environment: env,
        workingDirectory: rootDir,
      );
      if (res.exitCode == 0) return true;
    } catch (_) {}

    return false;
  }

  /// Bật / Tắt trạng thái kích hoạt hiển thị trong danh sách thuyết minh của giọng
  static Future<bool> toggleVoiceEnabled(String voiceId, bool isEnabled) async {
    final cleanId = voiceId.startsWith('custom:') ? voiceId.substring(7) : voiceId;
    final dir = getVoicesDirectory();
    final metaFile = File(p.join(dir.path, cleanId, 'metadata.json'));
    if (!metaFile.existsSync()) return false;

    try {
      final raw = metaFile.readAsStringSync();
      final data = json.decode(raw);
      if (data is Map<String, dynamic>) {
        data['enabled'] = isEnabled;
        data['updated_at'] = DateTime.now().toIso8601String();
        metaFile.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(data));
        return true;
      }
    } catch (_) {}
    return false;
  }

  /// Xóa giọng tùy chỉnh khỏi hệ thống
  static Future<bool> deleteVoice(String voiceId) async {
    final rootDir = PythonBridge.resolveRootDir();
    final pythonBin = PythonBridge.resolvePythonBin();
    final scriptPath = p.join(rootDir, 'py_engine', 'engine', 'cli', 'voice_train_cli.py');
    final env = PythonBridge.buildEnvironment(rootDir: rootDir, pythonBin: pythonBin);

    final cleanId = voiceId.startsWith('custom:') ? voiceId.substring(7) : voiceId;

    try {
      final res = await Process.run(
        pythonBin,
        [scriptPath, '--action', 'delete', '--id', cleanId, '--json'],
        environment: env,
        workingDirectory: rootDir,
      );
      if (res.exitCode == 0) {
        final parsed = json.decode(res.stdout);
        return parsed['success'] == true;
      }
    } catch (_) {}

    // Fallback xóa thư mục trực tiếp nếu tiến trình python có lỗi
    try {
      final dir = Directory(p.join(getVoicesDirectory().path, cleanId));
      if (dir.existsSync()) {
        dir.deleteSync(recursive: true);
        return true;
      }
    } catch (_) {}

    return false;
  }
}

