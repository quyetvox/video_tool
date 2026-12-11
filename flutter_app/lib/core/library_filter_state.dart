import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/video_file.dart';
import 'providers.dart';

/// Phân loại bộ lọc video trong mục LIBRARY của Sidebar
enum LibraryFilter {
  all,
  src,
  cut,
  merge,
  output,
}

extension LibraryFilterX on LibraryFilter {
  /// Mã định danh chuỗi chuẩn hóa dùng cho router / persistence
  String get id {
    switch (this) {
      case LibraryFilter.src:
        return 'src';
      case LibraryFilter.cut:
        return 'cut';
      case LibraryFilter.merge:
        return 'merge';
      case LibraryFilter.output:
        return 'output';
      case LibraryFilter.all:
      default:
        return 'all';
    }
  }

  /// Tên hiển thị người dùng (Tiếng Việt)
  String get label {
    switch (this) {
      case LibraryFilter.src:
        return 'Gốc (Src)';
      case LibraryFilter.cut:
        return 'Đã Cắt (Cut)';
      case LibraryFilter.merge:
        return 'Đã Ghép (Merge)';
      case LibraryFilter.output:
        return 'Đã Dịch (Output)';
      case LibraryFilter.all:
      default:
        return 'Tất cả (All)';
    }
  }

  /// Parse an toàn từ chuỗi id sang LibraryFilter enum
  static LibraryFilter fromId(String? id) {
    switch (id?.toLowerCase()) {
      case 'src':
        return LibraryFilter.src;
      case 'cut':
        return LibraryFilter.cut;
      case 'merge':
        return LibraryFilter.merge;
      case 'output':
        return LibraryFilter.output;
      case 'all':
      default:
        return LibraryFilter.all;
    }
  }

  /// Hàm thuần túy lọc danh sách video từ map projectVideos (srcFiles, cutFiles, mergeFiles, outputFiles)
  List<VideoFile> filterVideos(Map<String, List<VideoFile>>? videosMap) {
    if (videosMap == null) return const [];
    switch (this) {
      case LibraryFilter.src:
        return List.unmodifiable(videosMap['srcFiles'] ?? const []);
      case LibraryFilter.cut:
        return List.unmodifiable(videosMap['cutFiles'] ?? const []);
      case LibraryFilter.merge:
        return List.unmodifiable(videosMap['mergeFiles'] ?? const []);
      case LibraryFilter.output:
        return List.unmodifiable(videosMap['outputFiles'] ?? const []);
      case LibraryFilter.all:
      default:
        return List.unmodifiable([
          ...videosMap['srcFiles'] ?? const [],
          ...videosMap['cutFiles'] ?? const [],
          ...videosMap['mergeFiles'] ?? const [],
          ...videosMap['outputFiles'] ?? const [],
          ...videosMap['customFiles'] ?? const [],
        ]);
    }
  }
}

/// Tập hợp các chỉ số tab Tool có hiển thị danh sách video và khu vực làm việc:
/// - 0: Video Editor Screen
/// - 1: Video Studio (Ghép & Cắt)
/// - 7: AI Review Phim
/// - 8: AI Kể Chuyện Vlog
/// - 9: AI Minh Họa Bài Giảng (Lecture Illustrator)
/// - 10: TTS Studio (Tạo Giọng Đọc)
/// - 11: HTML sang Video Studio
/// - 12: Training Giọng Nói
const Set<int> videoToolNavIndices = {0, 1, 7, 8, 9, 10, 11, 12};

/// Kiểm tra một chỉ số tab có thuộc nhóm Tool video hay không
bool isVideoToolTab(int index) => videoToolNavIndices.contains(index);

/// Bộ lọc tài nguyên theo dự án (Category + Folder + Search Query)
class ProjectResourceFilter {
  final LibraryFilter category;
  final String? folderPath;
  final String searchQuery;
  final bool includeSubfolders;

  const ProjectResourceFilter({
    this.category = LibraryFilter.all,
    this.folderPath,
    this.searchQuery = '',
    this.includeSubfolders = true,
  });

  ProjectResourceFilter copyWith({
    LibraryFilter? category,
    String? folderPath,
    bool clearFolderPath = false,
    String? searchQuery,
    bool? includeSubfolders,
  }) {
    return ProjectResourceFilter(
      category: category ?? this.category,
      folderPath: clearFolderPath ? null : (folderPath ?? this.folderPath),
      searchQuery: searchQuery ?? this.searchQuery,
      includeSubfolders: includeSubfolders ?? this.includeSubfolders,
    );
  }

  Map<String, dynamic> toJson() => {
        'category': category.id,
        'folderPath': folderPath,
        'searchQuery': searchQuery,
        'includeSubfolders': includeSubfolders,
      };

  factory ProjectResourceFilter.fromJson(Map<String, dynamic> json) {
    final rawFolder = json['folderPath'] as String?;
    return ProjectResourceFilter(
      category: LibraryFilterX.fromId(json['category'] as String?),
      folderPath: (rawFolder != null && rawFolder.isNotEmpty)
          ? rawFolder.replaceAll('\\', '/')
          : null,
      searchQuery: json['searchQuery'] as String? ?? '',
      includeSubfolders: json['includeSubfolders'] as bool? ?? true,
    );
  }

  List<VideoFile> apply(Map<String, List<VideoFile>>? videosMap) {
    if (videosMap == null) return const [];

    List<VideoFile> list = category.filterVideos(videosMap);

    final rawFolder = folderPath?.trim();
    if (rawFolder != null && rawFolder.isNotEmpty) {
      final targetFolder = rawFolder.replaceAll('\\', '/');
      list = list.where((f) {
        if (f.folderRelPath == targetFolder) return true;
        if (includeSubfolders && f.folderRelPath.startsWith('$targetFolder/')) {
          return true;
        }
        return false;
      }).toList();
    }

    final q = searchQuery.trim().toLowerCase();
    if (q.isNotEmpty) {
      list = list.where((f) {
        return f.basename.toLowerCase().contains(q) ||
            f.folderRelPath.toLowerCase().contains(q);
      }).toList();
    }

    return List.unmodifiable(list);
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ProjectResourceFilter &&
        other.category == category &&
        other.folderPath == folderPath &&
        other.searchQuery == searchQuery &&
        other.includeSubfolders == includeSubfolders;
  }

  @override
  int get hashCode =>
      Object.hash(category, folderPath, searchQuery, includeSubfolders);
}

/// Tùy chọn thư mục trong dự án kèm số lượng file
class ProjectFolderOption {
  final String path;
  final int count;

  const ProjectFolderOption({
    required this.path,
    required this.count,
  });

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ProjectFolderOption &&
        other.path == path &&
        other.count == count;
  }

  @override
  int get hashCode => Object.hash(path, count);
}

/// Tính danh sách thư mục (bao gồm thư mục cha/con) từ map projectVideos
List<ProjectFolderOption> computeProjectFolderOptions(
    Map<String, List<VideoFile>>? videosMap) {
  if (videosMap == null) return const [];
  final allFiles = <VideoFile>[
    ...videosMap['srcFiles'] ?? const [],
    ...videosMap['cutFiles'] ?? const [],
    ...videosMap['mergeFiles'] ?? const [],
    ...videosMap['outputFiles'] ?? const [],
    ...videosMap['customFiles'] ?? const [],
  ];
  if (allFiles.isEmpty) return const [];

  final counts = <String, int>{};
  for (final file in allFiles) {
    final folder = file.folderRelPath.replaceAll('\\', '/').trim();
    if (folder.isEmpty) continue;
    if (folder == '.') {
      counts['.'] = (counts['.'] ?? 0) + 1;
      continue;
    }
    final parts = folder.split('/').where((p) => p.isNotEmpty).toList();
    var prefix = '';
    for (final part in parts) {
      prefix = prefix.isEmpty ? part : '$prefix/$part';
      counts[prefix] = (counts[prefix] ?? 0) + 1;
    }
  }

  final options = counts.entries
      .map((e) => ProjectFolderOption(path: e.key, count: e.value))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  return List.unmodifiable(options);
}

/// Quản lý state bộ lọc tài nguyên riêng biệt cho từng dự án (kèm lưu SharedPreferences an toàn)
class ProjectResourceFilterNotifier
    extends StateNotifier<Map<String, ProjectResourceFilter>> {
  static const String _prefsKey = 'project_resource_filters_v1';

  ProjectResourceFilterNotifier() : super(const {}) {
    _load();
  }

  String _normalizeKey(String? projectName) {
    final trimmed = (projectName ?? '').trim();
    return trimmed.isEmpty ? '__default__' : trimmed;
  }

  ProjectResourceFilter filterFor(String? projectName) {
    return state[_normalizeKey(projectName)] ?? const ProjectResourceFilter();
  }

  void setFilter(String? projectName, ProjectResourceFilter filter) {
    final key = _normalizeKey(projectName);
    state = {
      ...state,
      key: filter,
    };
    _save();
  }

  void setCategory(String? projectName, LibraryFilter category) {
    final current = filterFor(projectName);
    setFilter(projectName, current.copyWith(category: category));
  }

  void setFolderPath(String? projectName, String? folderPath) {
    final current = filterFor(projectName);
    if (folderPath == null || folderPath.trim().isEmpty) {
      setFilter(projectName, current.copyWith(clearFolderPath: true));
    } else {
      setFilter(
        projectName,
        current.copyWith(folderPath: folderPath.replaceAll('\\', '/')),
      );
    }
  }

  void setSearchQuery(String? projectName, String query) {
    final current = filterFor(projectName);
    setFilter(projectName, current.copyWith(searchQuery: query));
  }

  void setIncludeSubfolders(String? projectName, bool includeSubfolders) {
    final current = filterFor(projectName);
    setFilter(
      projectName,
      current.copyWith(includeSubfolders: includeSubfolders),
    );
  }

  void resetProject(String? projectName) {
    final key = _normalizeKey(projectName);
    if (!state.containsKey(key)) return;
    final next = Map<String, ProjectResourceFilter>.from(state)..remove(key);
    state = next;
    _save();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        final loaded = <String, ProjectResourceFilter>{};
        decoded.forEach((key, value) {
          if (value is Map<String, dynamic>) {
            loaded[key] = ProjectResourceFilter.fromJson(value);
          }
        });
        if (mounted && loaded.isNotEmpty) {
          state = loaded;
        }
      }
    } catch (_) {}
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final payload = state.map((k, v) => MapEntry(k, v.toJson()));
      await prefs.setString(_prefsKey, jsonEncode(payload));
    } catch (_) {}
  }
}

/// Provider lưu trữ map bộ lọc theo từng dự án
final projectResourceFilterMapProvider = StateNotifierProvider<
    ProjectResourceFilterNotifier, Map<String, ProjectResourceFilter>>((ref) {
  return ProjectResourceFilterNotifier();
});

/// Provider trả về bộ lọc hiện hành của activeProjectProvider
final activeProjectFilterProvider = Provider<ProjectResourceFilter>((ref) {
  final activeProject = ref.watch(activeProjectProvider);
  final map = ref.watch(projectResourceFilterMapProvider);
  final key = (activeProject ?? '').trim().isEmpty
      ? '__default__'
      : activeProject!.trim();
  return map[key] ?? const ProjectResourceFilter();
});

/// Provider trả về danh sách thư mục có trong projectVideosProvider kèm số lượng file
final projectFolderOptionsProvider = Provider<List<ProjectFolderOption>>((ref) {
  final videosMap = ref.watch(projectVideosProvider).value;
  return computeProjectFolderOptions(videosMap);
});

/// Provider lưu trữ bộ lọc Library hiện hành (giữ tương thích ngược)
final libraryFilterProvider = StateProvider<LibraryFilter>((ref) => LibraryFilter.all);

/// Derived Provider tự động phản ứng và trả về danh sách video đã được lọc tương ứng
final filteredProjectVideosProvider = Provider<List<VideoFile>>((ref) {
  final videosMap = ref.watch(projectVideosProvider).value;
  final activeFilter = ref.watch(activeProjectFilterProvider);
  final legacyFilter = ref.watch(libraryFilterProvider);
  final effectiveFilter = (activeFilter.category == LibraryFilter.all &&
          legacyFilter != LibraryFilter.all)
      ? activeFilter.copyWith(category: legacyFilter)
      : activeFilter;
  return effectiveFilter.apply(videosMap);
});
