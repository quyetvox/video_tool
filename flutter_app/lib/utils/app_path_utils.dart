import 'dart:io';
import 'package:path/path.dart' as p;

/// Tiện ích quản lý đường dẫn file và thư mục chuẩn xuyên nền tảng (macOS, Windows, Linux).
class AppPathUtils {
  /// Lấy đường dẫn thư mục Downloads của người dùng hiện tại.
  static String getDownloadsDirectory() {
    if (Platform.isWindows) {
      final userProfile = Platform.environment['USERPROFILE'];
      if (userProfile != null && userProfile.isNotEmpty) {
        final d = p.join(userProfile, 'Downloads');
        if (Directory(d).existsSync()) return d;
        try {
          Directory(d).createSync(recursive: true);
          return d;
        } catch (_) {}
        return d;
      }
    } else {
      final home = Platform.environment['HOME'];
      if (home != null && home.isNotEmpty) {
        final d = p.join(home, 'Downloads');
        if (Directory(d).existsSync()) return d;
        try {
          Directory(d).createSync(recursive: true);
          return d;
        } catch (_) {}
        return d;
      }
    }
    return Directory.current.path;
  }

  /// Mở thư mục local trong Finder (macOS) hoặc File Explorer (Windows).
  /// Mặc định: Nếu path rỗng hoặc không tồn tại, sẽ mở thư mục Downloads!
  static void openLocalFolder(String? targetPath, {bool revealFile = false}) {
    final downloads = getDownloadsDirectory();
    String path = (targetPath != null && targetPath.trim().isNotEmpty) ? targetPath.trim() : downloads;

    // Nếu đường dẫn không tồn tại, chuyển về thư mục Downloads
    if (!File(path).existsSync() && !Directory(path).existsSync()) {
      path = downloads;
      revealFile = false;
    }

    if (Platform.isMacOS) {
      if (revealFile && File(path).existsSync()) {
        Process.run('open', ['-R', path]);
      } else {
        final dirToOpen = Directory(path).existsSync() ? path : p.dirname(path);
        Process.run('open', [dirToOpen]);
      }
    } else if (Platform.isWindows) {
      if (revealFile && File(path).existsSync()) {
        Process.run('explorer', ['/select,', path]);
      } else {
        final dirToOpen = Directory(path).existsSync() ? path : p.dirname(path);
        Process.run('explorer', [dirToOpen]);
      }
    } else {
      final dirToOpen = Directory(path).existsSync() ? path : p.dirname(path);
      Process.run('xdg-open', [dirToOpen]);
    }
  }
}
