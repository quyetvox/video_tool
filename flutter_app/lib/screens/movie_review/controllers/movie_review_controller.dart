import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:path/path.dart' as p;
import '../../../core/engine_resolver.dart';
import '../../../core/media_link_service.dart';
import '../../../core/providers.dart';
import '../../../core/python_bridge.dart';
import '../../../utils/yaml_config_parser.dart';
import '../models/movie_review_model.dart';

final movieReviewProvider = StateNotifierProvider<MovieReviewController, MovieReviewState>((ref) {
  return MovieReviewController(ref);
});

class MovieReviewController extends StateNotifier<MovieReviewState> {
  final Ref? _ref;
  Process? _activeProcess;
  Player? _ttsPlayer;

  MovieReviewController([this._ref]) : super(const MovieReviewState());

  MovieReviewState get currentState => state;
  Process? get activeProcess => _activeProcess;

  static String _mapConfigVoiceToReviewVoice(String cfgVoice) {
    final v = cfgVoice.trim();
    final low = v.toLowerCase();
    if (low == 'vi-vn-banmai' || low == 'banmai' || low == 'ban_mai' || low == 'vi') {
      return 'ban_mai';
    }
    if (low == 'vi-vn-hoaimyneural' || low == 'hoai_my' || low == 'hoaimy') {
      return 'hoai_my';
    }
    if (low == 'vi-vn-namminhneural' || low == 'nam_minh' || low == 'namminh') {
      return 'nam_minh';
    }
    return v.isNotEmpty ? v : 'hoai_my';
  }

  static String _mapReviewVoiceToConfigVoice(String reviewVoice) {
    switch (reviewVoice) {
      case 'ban_mai':
        return 'vi-VN-BanMai';
      case 'hoai_my':
        return 'vi-VN-HoaiMyNeural';
      case 'nam_minh':
        return 'vi-VN-NamMinhNeural';
      default:
        return reviewVoice;
    }
  }

  void selectVideoFromProject({
    required String projectName,
    required String videoPath,
    String? videoName,
    double? duration,
    String? apiKey,
    String? aiModel,
    String? translatorType,
    int? numWorkers,
  }) {
    final vName = videoName ?? p.basename(videoPath);
    String resolvedApiKey = (apiKey != null && apiKey.isNotEmpty) ? apiKey : state.apiKey;
    String resolvedModel = (aiModel != null && aiModel.isNotEmpty) ? aiModel : state.aiModel;
    String resolvedTranslatorType = (translatorType != null && translatorType.isNotEmpty) ? translatorType : state.translatorType;
    int resolvedNumWorkers = numWorkers ?? state.numWorkers;
    String resolvedRatio = state.aspectRatio;
    String resolvedLang = state.targetLang;
    String resolvedVoice = state.ttsVoice;
    double resolvedSpeed = state.ttsSpeed;
    double resolvedTtsVol = state.ttsVolume;
    double resolvedOrigVol = state.originalAudioVolume;
    double resolvedBgmVol = state.bgmVolume;
    bool resolvedBurnSubs = state.burnSubtitles;
    bool resolvedInpaint = state.enableInpaint;

    // Đồng bộ activeProjectProvider để configProvider nạp đúng config.yaml của project này
    if (_ref != null) {
      final currentActiveProj = _ref.read(activeProjectProvider);
      if (currentActiveProj != projectName) {
        _ref.read(activeProjectProvider.notifier).state = projectName;
      }
    }

    try {
      final vFile = File(videoPath);
      final projDir = vFile.parent.parent;
      final projConfigFile = File(p.join(projDir.path, 'config.yaml'));
      if (projConfigFile.existsSync()) {
        final yamlStr = projConfigFile.readAsStringSync();
        final parsed = YamlConfigParser.parse(yamlStr);
        if (parsed.translatorApiKey.isNotEmpty) {
          resolvedApiKey = parsed.translatorApiKey;
        }
        if (parsed.translatorModel.isNotEmpty) {
          resolvedModel = parsed.translatorModel;
        }
        if (parsed.translatorType.isNotEmpty) {
          resolvedTranslatorType = parsed.translatorType;
        }
        final parsedWorkers = int.tryParse(parsed.numWorkers);
        if (parsedWorkers != null && parsedWorkers > 0) {
          resolvedNumWorkers = parsedWorkers.clamp(1, 16);
        }
        if (parsed.aspectRatio.isNotEmpty) {
          resolvedRatio = parsed.aspectRatio == '9:16' ? '9:16' : '16:9';
        }
        if (parsed.targetLang.isNotEmpty) {
          resolvedLang = parsed.targetLang;
        }
        if (parsed.ttsVoice.isNotEmpty) {
          resolvedVoice = _mapConfigVoiceToReviewVoice(parsed.ttsVoice);
        }
        resolvedSpeed = parsed.ttsSpeed.clamp(1.0, 1.5);
        resolvedTtsVol = parsed.ttsVol.clamp(0.0, 1.0);
        resolvedOrigVol = parsed.origVoiceVol.clamp(0.0, 1.0);
        resolvedBgmVol = parsed.musicVol.clamp(0.0, 1.0);
        resolvedBurnSubs = parsed.showSubtitle;
        resolvedInpaint = parsed.inpaintShowBox;
      }
    } catch (_) {}

    final vDur = duration ?? 0.0;
    int targetDur = state.targetDurationSec;
    if (vDur > 0 && (targetDur == 360 || targetDur == 0)) {
      targetDur = WordBudget.calculateOptimalDuration(vDur);
    }

    state = state.copyWith(
      projectName: projectName,
      videoPath: videoPath,
      clearStreamInfo: true,
      isProbingUrl: false,
      videoName: vName,
      videoDuration: vDur,
      targetDurationSec: targetDur,
      aspectRatio: resolvedRatio,
      targetLang: resolvedLang,
      ttsVoice: resolvedVoice,
      ttsSpeed: resolvedSpeed,
      ttsVolume: resolvedTtsVol,
      originalAudioVolume: resolvedOrigVol,
      bgmVolume: resolvedBgmVol,
      burnSubtitles: resolvedBurnSubs,
      enableInpaint: resolvedInpaint,
      numWorkers: resolvedNumWorkers,
      translatorType: resolvedTranslatorType,
      apiKey: resolvedApiKey,
      aiModel: resolvedModel,
      statusMessage: 'Đã chọn video: $vName',
      outputVideoPath: null,
      segments: [],
      availableScenes: [],
    );
    checkAndRestoreCache();
  }

  Future<bool> selectVideoFromUrl(
    String rawInput, {
    String? projectName,
  }) async {
    final match = RegExp(r'https?://[^\s]+').firstMatch(rawInput.trim());
    final cleanUrl = match?.group(0) ?? rawInput.trim();
    if (cleanUrl.isEmpty || !cleanUrl.startsWith('http')) {
      state = state.copyWith(
        statusMessage: 'Link không hợp lệ (cần bắt đầu bằng http:// hoặc https://)',
      );
      return false;
    }

    final resolvedProj = projectName ??
        state.projectName ??
        _ref?.read(activeProjectProvider) ??
        'default';

    state = state.copyWith(
      projectName: resolvedProj,
      isProbingUrl: true,
      statusMessage: '🌐 Đang kết nối luồng video trực tuyến (Zero-Download)...',
    );
    _addLog('🌐 [STREAM] Đang phân giải luồng trực tiếp: $cleanUrl');

    final info = await MediaLinkService.probeUrl(cleanUrl);
    if (!info.success) {
      final errMsg = info.error ?? 'Không thể phân giải link video';
      state = state.copyWith(
        isProbingUrl: false,
        statusMessage: 'Lỗi phân giải link: $errMsg',
      );
      _addLog('❌ [STREAM] Lỗi probe URL: $errMsg');
      return false;
    }

    String resolvedApiKey = state.apiKey;
    String resolvedModel = state.aiModel;
    String resolvedTranslatorType = state.translatorType;
    int resolvedNumWorkers = state.numWorkers;
    String resolvedRatio = state.aspectRatio;
    String resolvedLang = state.targetLang;
    String resolvedVoice = state.ttsVoice;
    double resolvedSpeed = state.ttsSpeed;
    double resolvedTtsVol = state.ttsVolume;
    double resolvedOrigVol = state.originalAudioVolume;
    double resolvedBgmVol = state.bgmVolume;
    bool resolvedBurnSubs = state.burnSubtitles;
    bool resolvedInpaint = state.enableInpaint;
    try {
      final root = PythonBridge.resolveRootDir();
      final projConfigFile = File(p.join(root, 'resources', resolvedProj, 'config.yaml'));
      if (projConfigFile.existsSync()) {
        final yamlStr = projConfigFile.readAsStringSync();
        final parsed = YamlConfigParser.parse(yamlStr);
        if (resolvedApiKey.isEmpty && parsed.translatorApiKey.isNotEmpty) {
          resolvedApiKey = parsed.translatorApiKey;
        }
        if (resolvedModel.isEmpty && parsed.translatorModel.isNotEmpty) {
          resolvedModel = parsed.translatorModel;
        }
        if (parsed.translatorType.isNotEmpty) {
          resolvedTranslatorType = parsed.translatorType;
        }
        final parsedWorkers = int.tryParse(parsed.numWorkers);
        if (parsedWorkers != null && parsedWorkers > 0) {
          resolvedNumWorkers = parsedWorkers.clamp(1, 16);
        }
        if (parsed.aspectRatio.isNotEmpty) {
          resolvedRatio = parsed.aspectRatio == '9:16' ? '9:16' : '16:9';
        }
        if (parsed.targetLang.isNotEmpty) {
          resolvedLang = parsed.targetLang;
        }
        if (parsed.ttsVoice.isNotEmpty) {
          resolvedVoice = _mapConfigVoiceToReviewVoice(parsed.ttsVoice);
        }
        resolvedSpeed = parsed.ttsSpeed.clamp(1.0, 1.5);
        resolvedTtsVol = parsed.ttsVol.clamp(0.0, 1.0);
        resolvedOrigVol = parsed.origVoiceVol.clamp(0.0, 1.0);
        resolvedBgmVol = parsed.musicVol.clamp(0.0, 1.0);
        resolvedBurnSubs = parsed.showSubtitle;
        resolvedInpaint = parsed.inpaintShowBox;
      }
    } catch (_) {}

    final vDur = info.duration;
    int targetDur = state.targetDurationSec;
    if (vDur > 0 && (targetDur == 360 || targetDur == 0)) {
      targetDur = WordBudget.calculateOptimalDuration(vDur);
    }

    final vName = info.title.trim().isNotEmpty ? info.title.trim() : 'stream_video';
    final playableUrl = info.streamUrl.isNotEmpty ? info.streamUrl : cleanUrl;

    state = state.copyWith(
      projectName: resolvedProj,
      videoUrl: cleanUrl,
      videoPath: playableUrl,
      streamUrl: playableUrl,
      audioUrl: info.audioUrl,
      thumbnailUrl: info.thumbnailUrl,
      httpHeaders: info.httpHeaders,
      isProbingUrl: false,
      videoName: vName,
      videoDuration: vDur,
      targetDurationSec: targetDur,
      aspectRatio: resolvedRatio,
      targetLang: resolvedLang,
      ttsVoice: resolvedVoice,
      ttsSpeed: resolvedSpeed,
      ttsVolume: resolvedTtsVol,
      originalAudioVolume: resolvedOrigVol,
      bgmVolume: resolvedBgmVol,
      burnSubtitles: resolvedBurnSubs,
      enableInpaint: resolvedInpaint,
      numWorkers: resolvedNumWorkers,
      translatorType: resolvedTranslatorType,
      apiKey: resolvedApiKey,
      aiModel: resolvedModel,
      statusMessage: '🌐 Đã kết nối Stream: $vName',
      outputVideoPath: null,
      segments: [],
      availableScenes: [],
    );

    // Ghi sẵn stream_context.json vào workspace để Python Engine tái sử dụng ngay lập tức
    try {
      final wsDir = Directory(_workspacePath);
      if (!wsDir.existsSync()) {
        wsDir.createSync(recursive: true);
      }
      final ctxFile = File(p.join(_workspacePath, 'stream_context.json'));
      final ctxPayload = {
        'raw_url': cleanUrl,
        'stream_url': playableUrl,
        'audio_url': info.audioUrl,
        'title': vName,
        'duration': vDur,
        'thumbnail': info.thumbnailUrl,
        'http_headers': info.httpHeaders ?? <String, String>{},
        'probed_at': DateTime.now().millisecondsSinceEpoch / 1000.0,
      };
      ctxFile.writeAsStringSync(jsonEncode(ctxPayload));
    } catch (_) {}

    _addLog('✅ [STREAM] Kết nối thành công: "$vName" (${vDur.toStringAsFixed(1)}s) — Không cần tải toàn bộ video.');
    checkAndRestoreCache();
    return true;
  }

  void checkAndRestoreCache() {
    final scriptFile = File(p.join(_workspacePath, 'review_script.json'));
    final scenesFile = File(p.join(_workspacePath, 'scenes_meta.json'));
    if (scriptFile.existsSync() && scenesFile.existsSync()) {
      _loadGeneratedData();
      state = state.copyWith(
        hasCachedData: true,
        statusMessage: 'Đã nạp lại kịch bản từ bản lưu trước đó',
      );
      _addLog('[CACHE] Đã nạp thành công kịch bản đã lưu tại: $_workspacePath');
    } else {
      state = state.copyWith(hasCachedData: false);
    }
  }

  void setGenre(MovieGenre genre) {
    state = state.copyWith(
      genre: genre,
      targetDurationSec: genre.defaultDurationSec,
    );
  }

  void setReviewStyle(ReviewStyle style) {
    state = state.copyWith(
      reviewStyle: style,
      actConfig: state.actConfig.resetToDefault(style),
    );
  }

  void setTargetDuration(int durationSec) {
    state = state.copyWith(targetDurationSec: durationSec);
  }

  void setTtsSpeed(double speed, {bool syncToConfig = true}) {
    state = state.copyWith(ttsSpeed: speed);
    if (syncToConfig && _ref != null) {
      final cfg = _ref.read(configProvider);
      if (cfg.ttsSpeed != speed) {
        _ref.read(configProvider.notifier).setField((c) => c.copyWith(ttsSpeed: double.parse(speed.toStringAsFixed(2))));
      }
    }
  }

  void setTtsVoice(String voice, {bool syncToConfig = true}) {
    state = state.copyWith(ttsVoice: voice);
    if (syncToConfig && _ref != null) {
      final cfgVoice = _mapReviewVoiceToConfigVoice(voice);
      final cfg = _ref.read(configProvider);
      if (cfg.ttsVoice != cfgVoice) {
        _ref.read(configProvider.notifier).setField((c) => c.copyWith(ttsVoice: cfgVoice));
      }
    }
  }

  void setAspectRatio(String ratio, {bool syncToConfig = true}) {
    final norm = ratio == '9:16' ? '9:16' : '16:9';
    state = state.copyWith(aspectRatio: norm);
    if (syncToConfig && _ref != null) {
      final cfg = _ref.read(configProvider);
      if (cfg.aspectRatio != norm) {
        _ref.read(configProvider.notifier).setField((c) => c.copyWith(aspectRatio: norm));
      }
    }
  }

  void setNumWorkers(int workers, {bool syncToConfig = true}) {
    final clamped = workers.clamp(1, 16);
    state = state.copyWith(numWorkers: clamped);
    if (syncToConfig && _ref != null) {
      final cfg = _ref.read(configProvider);
      if (cfg.numWorkers != clamped.toString()) {
        _ref.read(configProvider.notifier).setField((c) => c.copyWith(numWorkers: clamped.toString()));
      }
    }
  }

  void setTranslatorType(String type, {bool syncToConfig = true}) {
    final norm = type.trim().toLowerCase();
    String nextModel = state.aiModel;
    if (norm == 'ollama' && (nextModel.isEmpty || nextModel.startsWith('gemini'))) {
      nextModel = 'gemma4:31b-cloud';
    } else if (norm == 'gemini' && (nextModel.isEmpty || nextModel.contains('gemma') || nextModel.contains('qwen'))) {
      nextModel = 'gemini-3.5-flash-lite';
    }
    state = state.copyWith(translatorType: norm, aiModel: nextModel);
    if (syncToConfig && _ref != null) {
      final cfg = _ref.read(configProvider);
      if (cfg.translatorType != norm || cfg.translatorModel != nextModel) {
        _ref.read(configProvider.notifier).setField(
              (c) => c.copyWith(
                translatorType: norm,
                translatorModel: nextModel,
              ),
            );
      }
    }
  }

  void setApiKey(String key, {bool syncToConfig = true}) {
    state = state.copyWith(apiKey: key);
    if (syncToConfig && _ref != null) {
      final cfg = _ref.read(configProvider);
      if (cfg.translatorApiKey != key) {
        _ref.read(configProvider.notifier).setField((c) => c.copyWith(translatorApiKey: key));
      }
    }
  }

  void setAiModel(String model, {bool syncToConfig = true}) {
    state = state.copyWith(aiModel: model);
    if (syncToConfig && _ref != null) {
      final cfg = _ref.read(configProvider);
      if (cfg.translatorModel != model) {
        _ref.read(configProvider.notifier).setField((c) => c.copyWith(translatorModel: model));
      }
    }
  }

  void setCustomPrompt(String prompt) {
    state = state.copyWith(customPrompt: prompt);
  }

  void setTtsVolume(double vol, {bool syncToConfig = true}) {
    final clamped = vol.clamp(0.0, 1.0);
    state = state.copyWith(ttsVolume: clamped);
    if (syncToConfig && _ref != null) {
      final cfg = _ref.read(configProvider);
      if (cfg.ttsVol != clamped) {
        _ref.read(configProvider.notifier).setField((c) => c.copyWith(ttsVol: double.parse(clamped.toStringAsFixed(2))));
      }
    }
  }

  void setOriginalAudioVolume(double vol, {bool syncToConfig = true}) {
    final clamped = vol.clamp(0.0, 1.0);
    state = state.copyWith(originalAudioVolume: clamped);
    if (syncToConfig && _ref != null) {
      final cfg = _ref.read(configProvider);
      if (cfg.origVoiceVol != clamped) {
        _ref.read(configProvider.notifier).setField((c) => c.copyWith(origVoiceVol: double.parse(clamped.toStringAsFixed(2))));
      }
    }
  }

  void setBgmVolume(double vol, {bool syncToConfig = true}) {
    final clamped = vol.clamp(0.0, 1.0);
    state = state.copyWith(bgmVolume: clamped);
    if (syncToConfig && _ref != null) {
      final cfg = _ref.read(configProvider);
      if (cfg.musicVol != clamped) {
        _ref.read(configProvider.notifier).setField((c) => c.copyWith(musicVol: double.parse(clamped.toStringAsFixed(2))));
      }
    }
  }

  void setActConfig(ActStructureConfig config) {
    state = state.copyWith(actConfig: config);
  }

  void updateActPct(String act, double newPct) {
    state = state.copyWith(actConfig: state.actConfig.updateActPct(act, newPct));
  }

  void toggleAct(String act, bool enabled) {
    state = state.copyWith(actConfig: state.actConfig.toggleAct(act, enabled, state.reviewStyle));
  }

  void toggleChapter(int chapterId) {
    state = state.copyWith(actConfig: state.actConfig.toggleChapter(chapterId));
  }

  void selectAllChapters(bool selectAll) {
    state = state.copyWith(actConfig: state.actConfig.selectAllChapters(selectAll));
  }

  void resetActRatios() {
    state = state.copyWith(actConfig: state.actConfig.resetToDefault(state.reviewStyle));
  }

  void setTargetLang(String lang, {bool syncToConfig = true}) {
    state = state.copyWith(targetLang: lang);
    if (syncToConfig && _ref != null) {
      final cfg = _ref.read(configProvider);
      if (cfg.targetLang != lang) {
        _ref.read(configProvider.notifier).setField((c) => c.copyWith(targetLang: lang));
      }
    }
  }

  void setBurnSubtitles(bool val, {bool syncToConfig = true}) {
    state = state.copyWith(burnSubtitles: val);
    if (syncToConfig && _ref != null) {
      final cfg = _ref.read(configProvider);
      if (cfg.showSubtitle != val) {
        _ref.read(configProvider.notifier).setField((c) => c.copyWith(showSubtitle: val));
      }
    }
  }

  void setEnableInpaint(bool val, {bool syncToConfig = true}) {
    state = state.copyWith(enableInpaint: val);
    if (syncToConfig && _ref != null) {
      final cfg = _ref.read(configProvider);
      if (cfg.inpaintShowBox != val) {
        _ref.read(configProvider.notifier).setField((c) => c.copyWith(inpaintShowBox: val));
      }
    }
  }

  void setActiveTab(String tab) {
    state = state.copyWith(activeSectionTab: tab);
  }

  void setContentDriven(bool value) {
    state = state.copyWith(isContentDriven: value);
  }

  void setSeriesMode(bool enabled) {
    if (state.isSeriesMode == enabled) return;
    var nextEpisodes = List<String>.from(state.episodes);
    var nextSeriesName = state.seriesName;
    if (enabled && nextEpisodes.isEmpty) {
      final currentSrc = state.isRemoteStream ? state.videoUrl : state.videoPath;
      if (currentSrc != null && currentSrc.trim().isNotEmpty) {
        nextEpisodes.add(currentSrc.trim());
      }
      if (nextSeriesName.trim().isEmpty && state.videoName != null && state.videoName!.isNotEmpty) {
        nextSeriesName = p.withoutExtension(state.videoName!);
      }
    }
    state = state.copyWith(
      isSeriesMode: enabled,
      episodes: nextEpisodes,
      seriesName: nextSeriesName,
      statusMessage: enabled
          ? 'Chế độ Phim bộ (${nextEpisodes.length} tập)'
          : 'Chế độ Phim lẻ 1 tập',
    );
    checkAndRestoreCache();
  }

  void setSeriesName(String name) {
    state = state.copyWith(seriesName: name);
    checkAndRestoreCache();
  }

  void addEpisodesFromSources(
    List<String> rawSources, {
    String? projectName,
  }) {
    final cleaned = rawSources
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (cleaned.isEmpty) return;

    final resolvedProj = projectName ??
        state.projectName ??
        _ref?.read(activeProjectProvider) ??
        'default';

    final nextEpisodes = List<String>.from(state.episodes);
    for (final src in cleaned) {
      if (!nextEpisodes.contains(src)) {
        nextEpisodes.add(src);
      }
    }

    var nextSeriesName = state.seriesName;
    if (nextSeriesName.trim().isEmpty && nextEpisodes.isNotEmpty) {
      final first = nextEpisodes.first;
      if (!first.startsWith('http')) {
        nextSeriesName = p.basenameWithoutExtension(first);
      } else {
        nextSeriesName = 'phim_bo_series';
      }
    }

    String? nextVideoPath = state.videoPath;
    String? nextVideoName = state.videoName;
    if ((nextVideoPath == null || nextVideoPath.isEmpty) && nextEpisodes.isNotEmpty) {
      final first = nextEpisodes.first;
      if (!first.startsWith('http')) {
        nextVideoPath = first;
        nextVideoName = p.basename(first);
      }
    }

    state = state.copyWith(
      projectName: resolvedProj,
      isSeriesMode: true,
      episodes: nextEpisodes,
      seriesName: nextSeriesName,
      videoPath: nextVideoPath,
      videoName: nextVideoName,
      statusMessage: 'Đã cập nhật danh sách: ${nextEpisodes.length} tập phim',
    );
    checkAndRestoreCache();
  }

  void removeEpisodeAt(int index) {
    if (index < 0 || index >= state.episodes.length) return;
    final next = List<String>.from(state.episodes)..removeAt(index);
    state = state.copyWith(
      episodes: next,
      statusMessage: 'Còn lại ${next.length} tập phim',
    );
    checkAndRestoreCache();
  }

  void reorderEpisodes(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= state.episodes.length) return;
    if (newIndex > oldIndex) {
      newIndex -= 1;
    }
    if (newIndex < 0 || newIndex >= state.episodes.length) return;
    final next = List<String>.from(state.episodes);
    final item = next.removeAt(oldIndex);
    next.insert(newIndex, item);
    state = state.copyWith(
      episodes: next,
      statusMessage: 'Đã sắp xếp lại thứ tự ${next.length} tập phim',
    );
  }

  void updateSegmentText(int id, String text) {
    final updated = state.segments.map((seg) {
      if (seg.id == id) {
        return seg.copyWith(voiceoverText: text);
      }
      return seg;
    }).toList();
    state = state.copyWith(segments: updated);
  }

  void addSceneToSegment(int segmentId, SceneMeta scene) {
    final updated = state.segments.map((seg) {
      if (seg.id == segmentId) {
        final current = List<SceneMeta>.from(seg.scenesToUse);
        current.add(scene);
        return seg.copyWith(scenesToUse: current);
      }
      return seg;
    }).toList();
    state = state.copyWith(segments: updated);
  }

  void removeSceneFromSegment(int segmentId, int sceneId) {
    final updated = state.segments.map((seg) {
      if (seg.id == segmentId) {
        final current = seg.scenesToUse.where((s) => s.sceneId != sceneId).toList();
        return seg.copyWith(scenesToUse: current);
      }
      return seg;
    }).toList();
    state = state.copyWith(segments: updated);
  }

  void swapSceneInSegment(int segmentId, int oldSceneId, SceneMeta newScene) {
    final updated = state.segments.map((seg) {
      if (seg.id == segmentId) {
        final current = seg.scenesToUse.map((s) {
          return s.sceneId == oldSceneId ? newScene : s;
        }).toList();
        return seg.copyWith(scenesToUse: current);
      }
      return seg;
    }).toList();
    state = state.copyWith(segments: updated);
  }

  void deleteSegment(int segmentId) {
    final updated = state.segments.where((seg) => seg.id != segmentId).toList();
    state = state.copyWith(segments: updated);
  }

  void addSegment(String section) {
    final maxId = state.segments.isEmpty
        ? 0
        : state.segments.map((s) => s.id).reduce((a, b) => a > b ? a : b);
    final newSeg = ScriptSegment(
      id: maxId + 1,
      section: section,
      voiceoverText: '',
      scenesToUse: state.availableScenes.isNotEmpty ? [state.availableScenes.first] : [],
    );
    state = state.copyWith(segments: [...state.segments, newSeg]);
  }

  void toggleFlipHorizontal() {
    state = state.copyWith(flipHorizontal: !state.flipHorizontal);
  }

  void toggleCropZoom() {
    state = state.copyWith(cropZoom: !state.cropZoom);
  }

  void toggleMuteMovieAudio() {
    state = state.copyWith(muteMovieAudio: !state.muteMovieAudio);
  }

  void splitSegment(int segmentId) {
    final idx = state.segments.indexWhere((s) => s.id == segmentId);
    if (idx == -1) return;
    final seg = state.segments[idx];
    final text = seg.voiceoverText.trim();
    if (text.isEmpty) return;

    final sentences = text.split(RegExp(r'(?<=[.?!])\s+'));
    String part1 = '';
    String part2 = '';
    if (sentences.length >= 2) {
      final mid = (sentences.length / 2).ceil();
      part1 = sentences.sublist(0, mid).join(' ');
      part2 = sentences.sublist(mid).join(' ');
    } else {
      final words = text.split(RegExp(r'\s+'));
      final mid = (words.length / 2).ceil();
      part1 = words.sublist(0, mid).join(' ');
      part2 = words.sublist(mid).join(' ');
    }

    final scenes = seg.scenesToUse;
    final scenesPart1 = scenes.isNotEmpty ? [scenes.first] : <SceneMeta>[];
    final scenesPart2 = scenes.length > 1 ? scenes.sublist(1) : scenesPart1;

    final seg1 = seg.copyWith(voiceoverText: part1, scenesToUse: scenesPart1);
    final maxId = state.segments.map((s) => s.id).reduce((a, b) => a > b ? a : b);
    final seg2 = ScriptSegment(
      id: maxId + 1,
      section: seg.section,
      voiceoverText: part2,
      scenesToUse: scenesPart2,
      episode: seg.episode,
    );

    final updated = List<ScriptSegment>.from(state.segments);
    updated[idx] = seg1;
    updated.insert(idx + 1, seg2);
    state = state.copyWith(segments: updated);
    _addLog('[STORYBOARD] Đã tách phân cảnh #${seg.id} thành 2 phân cảnh.');
  }

  void mergeWithNextSegment(int segmentId) {
    final idx = state.segments.indexWhere((s) => s.id == segmentId);
    if (idx == -1 || idx >= state.segments.length - 1) return;
    final seg1 = state.segments[idx];
    final seg2 = state.segments[idx + 1];

    final mergedScenes = [...seg1.scenesToUse];
    for (final s in seg2.scenesToUse) {
      if (!mergedScenes.any((m) => m.sceneId == s.sceneId && m.episode == s.episode)) {
        mergedScenes.add(s);
      }
    }

    final mergedSeg = seg1.copyWith(
      voiceoverText: '${seg1.voiceoverText.trim()} ${seg2.voiceoverText.trim()}'.trim(),
      scenesToUse: mergedScenes,
    );

    final updated = List<ScriptSegment>.from(state.segments);
    updated[idx] = mergedSeg;
    updated.removeAt(idx + 1);
    state = state.copyWith(segments: updated);
    _addLog('[STORYBOARD] Đã gộp phân cảnh #${seg1.id} và #${seg2.id}.');
  }

  String _resolveOrchestratorScript() {
    final resolved = EngineResolver.resolveScript('movie_review_orchestrator.py');
    if (resolved != null && resolved.existsSync()) {
      return resolved.path;
    }
    final rootDir = PythonBridge.resolveRootDir();
    final candidates = [
      p.join(rootDir, 'py_engine', 'engine', 'features', 'movie_review', 'orchestrator.py'),
      p.join(rootDir, 'py_engine', 'engine', 'features', 'movie_review', 'orchestrator.pyc'),
    ];
    for (final c in candidates) {
      if (File(c).existsSync()) return c;
    }
    return p.join(rootDir, 'py_engine', 'engine', 'features', 'movie_review', 'orchestrator.py');
  }

  Future<void> previewTts(int segmentId, String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;

    if (state.currentlyPlayingSegmentId == segmentId) {
      await _ttsPlayer?.stop();
      state = state.copyWith(clearPlayingId: true);
      return;
    }

    state = state.copyWith(
      currentlyPlayingSegmentId: segmentId,
      statusMessage: 'Đang tạo giọng đọc thử câu #$segmentId...',
    );

    final rootDir = PythonBridge.resolveRootDir();
    final pythonBin = PythonBridge.resolvePythonBin();
    final scriptPath = _resolveOrchestratorScript();
    final tempAudioPath = p.join(_workspacePath, 'preview_tts_$segmentId.mp3');

    final args = [
      scriptPath,
      '--action', 'test_tts',
      '--text', trimmed,
      '--voice', state.ttsVoice,
      '--speed', state.ttsSpeed.toStringAsFixed(2),
      '--output', tempAudioPath,
    ];

    try {
      final env = PythonBridge.buildEnvironment(rootDir: rootDir, pythonBin: pythonBin);
      final res = await Process.run(pythonBin, args, environment: env);
      if (res.exitCode == 0 && File(tempAudioPath).existsSync()) {
        _ttsPlayer ??= Player();
        _ttsPlayer!.stream.completed.listen((completed) {
          if (completed && state.currentlyPlayingSegmentId == segmentId) {
            state = state.copyWith(clearPlayingId: true);
          }
        });
        await _ttsPlayer!.open(Media(tempAudioPath));
        state = state.copyWith(statusMessage: 'Đang phát thử câu #$segmentId');
      } else {
        state = state.copyWith(
          clearPlayingId: true,
          statusMessage: 'Không thể tạo giọng đọc thử: ${res.stderr}',
        );
      }
    } catch (e) {
      state = state.copyWith(
        clearPlayingId: true,
        statusMessage: 'Lỗi phát thử TTS: $e',
      );
    }
  }

  String _resolveSafeVideoKey() {
    if (state.isSeriesMode) {
      final rawSeries = state.seriesName.trim().isNotEmpty
          ? state.seriesName.trim()
          : (state.episodes.isNotEmpty
              ? p.basenameWithoutExtension(state.episodes.first)
              : 'series_review');
      var safeSeries = rawSeries.replaceAll(RegExp(r'[^\w\-]+'), '_');
      final stripped = safeSeries.replaceAll('_', '');
      if (stripped.isEmpty) {
        final hash = state.episodes.join('|').hashCode.abs().toRadixString(16);
        safeSeries = 'series_$hash';
      } else if (safeSeries.length > 64) {
        safeSeries = safeSeries.substring(0, 64);
      }
      return safeSeries;
    }

    final vName = state.videoName ?? 'project';
    var safeName = p.withoutExtension(vName).replaceAll(RegExp(r'[^\w\-]+'), '_');
    if (state.isRemoteStream) {
      final stripped = safeName.replaceAll('_', '');
      if (stripped.isEmpty) {
        final hash = state.videoUrl!.hashCode.abs().toRadixString(16);
        safeName = 'stream_$hash';
      } else if (safeName.length > 64) {
        safeName = safeName.substring(0, 64);
      }
    }
    return safeName;
  }

  String _writeSeriesManifestFile() {
    final wsDir = Directory(_workspacePath);
    if (!wsDir.existsSync()) {
      wsDir.createSync(recursive: true);
    }
    final manifestPath = p.join(_workspacePath, 'series.json');
    final effectiveSeriesName = state.seriesName.trim().isNotEmpty
        ? state.seriesName.trim()
        : _resolveSafeVideoKey();
    final payload = {
      'series_name': effectiveSeriesName,
      'episodes': state.episodes,
    };
    File(manifestPath).writeAsStringSync(const JsonEncoder.withIndent('  ').convert(payload));
    return manifestPath;
  }

  String get _workspacePath {
    final root = PythonBridge.resolveRootDir();
    final pName = state.projectName ?? 'default';
    final safeName = _resolveSafeVideoKey();
    return p.join(root, 'resources', pName, 'workspace', 'movie_review', safeName);
  }

  String get workspacePath => _workspacePath;

  String get _outputMp4Path {
    final root = PythonBridge.resolveRootDir();
    final pName = state.projectName ?? 'default';
    final safeName = _resolveSafeVideoKey();
    final ratioSuffix = state.aspectRatio == '9:16' ? 'vertical' : 'landscape';
    return p.join(root, 'resources', pName, 'output', '${safeName}_review_$ratioSuffix.mp4');
  }

  String get outputMp4Path => _outputMp4Path;

  String? _resolveConfigPath() {
    final root = PythonBridge.resolveRootDir();
    final pName = state.projectName ?? 'default';
    final projectConfigFile = File(p.join(root, 'resources', pName, 'config.yaml'));
    if (projectConfigFile.existsSync()) {
      return projectConfigFile.path;
    }
    final rootConfigFile = File(p.join(root, 'config.yaml'));
    if (rootConfigFile.existsSync()) {
      return rootConfigFile.path;
    }
    return null;
  }

  static const List<String> stepOrder = [
    'mr01_blueprint',
    'mr02_scene_detect',
    'mr03_script_gen',
    'mr04_tts',
    'mr05_assembly',
    'mr06_subtitle',
    'mr07_encode',
  ];

  static const Map<String, List<String>> stepArtifactFiles = {
    'mr01_blueprint': ['blueprint.json'],
    'mr02_scene_detect': ['scenes_meta.json', 'keyframes', 'scenes'],
    'mr03_script_gen': ['review_script.json', 'review_script_synced.json'],
    'mr04_tts': ['audio_segments', 'audio_tts'],
    'mr05_assembly': ['rendered_segments', 'segments', 'concat_review.txt', 'temp_concat_review.mp4'],
    'mr06_subtitle': ['subtitles_review.ass'],
    'mr07_encode': [],
  };

  Future<void> deleteStepCache(String stepId) async {
    final idx = stepOrder.indexOf(stepId);
    if (idx == -1) return;

    final wsDir = Directory(_workspacePath);
    if (wsDir.existsSync()) {
      final targetDirs = <Directory>[wsDir];
      for (final entity in wsDir.listSync()) {
        if (entity is Directory && RegExp(r'^ep\d+$').hasMatch(p.basename(entity.path))) {
          targetDirs.add(entity);
        }
      }

      for (int i = idx; i < stepOrder.length; i++) {
        final currentStep = stepOrder[i];
        final artifacts = stepArtifactFiles[currentStep] ?? [];
        for (final dir in targetDirs) {
          for (final art in artifacts) {
            final f = File(p.join(dir.path, art));
            if (f.existsSync()) {
              try { f.deleteSync(); } catch (_) {}
            }
            final d = Directory(p.join(dir.path, art));
            if (d.existsSync()) {
              try { d.deleteSync(recursive: true); } catch (_) {}
            }
          }
          if (currentStep == 'mr01_blueprint' || currentStep == 'mr02_scene_detect') {
            final seriesMeta = File(p.join(dir.path, 'series_meta.json'));
            if (seriesMeta.existsSync()) {
              try { seriesMeta.deleteSync(); } catch (_) {}
            }
          }
        }
      }
    }

    final outVideo = File(_outputMp4Path);
    if (outVideo.existsSync()) {
      try { outVideo.deleteSync(); } catch (_) {}
    }

    _addLog('🧹 [CACHE] Đã dọn sạch cache từ bước $stepId đến bước cuối cùng.');

    if (idx <= stepOrder.indexOf('mr02_scene_detect')) {
      state = state.copyWith(availableScenes: []);
    }
    if (idx <= stepOrder.indexOf('mr03_script_gen')) {
      state = state.copyWith(segments: [], hasCachedData: false);
    }
    if (idx <= stepOrder.indexOf('mr07_encode')) {
      state = state.copyWith(outputVideoPath: null);
    }

    checkAndRestoreCache();
  }

  Future<bool> rerunFromStep(String stepId) async {
    if (!state.hasValidSource || state.isAnalyzing || state.isRendering) return false;

    final wsDir = Directory(_workspacePath);
    if (!wsDir.existsSync()) {
      _addLog('⚠️ [RERUN] Thư mục workspace chưa được khởi tạo.');
      return false;
    }

    final bpFile = File(p.join(_workspacePath, 'blueprint.json'));
    final scenesFile = File(p.join(_workspacePath, 'scenes_meta.json'));
    final scriptFile = File(p.join(_workspacePath, 'review_script.json'));

    if (stepId == 'mr02_scene_detect' && !bpFile.existsSync()) {
      _addLog('⚠️ [RERUN] Thiếu blueprint.json để chạy lại từ Bước 2. Hãy chạy từ Bước 1.');
      return false;
    }
    if (stepId == 'mr03_script_gen' && (!bpFile.existsSync() || !scenesFile.existsSync())) {
      _addLog('⚠️ [RERUN] Thiếu blueprint.json hoặc scenes_meta.json để sinh kịch bản. Hãy chạy từ Bước 1 hoặc 2.');
      return false;
    }
    if ((stepId == 'mr04_tts' || stepId == 'mr05_assembly' || stepId == 'mr06_subtitle' || stepId == 'mr07_encode') && !scriptFile.existsSync()) {
      _addLog('⚠️ [RERUN] Thiếu review_script.json để tiếp tục. Hãy chạy từ Bước 3 (Sinh kịch bản).');
      return false;
    }

    // 1. Dọn dẹp cache từ stepId đến cuối
    await deleteStepCache(stepId);

    // 2. Kích hoạt luồng chạy tương ứng
    final idx = stepOrder.indexOf(stepId);
    if (idx <= stepOrder.indexOf('mr03_script_gen')) {
      await startAnalysis(fromStep: stepId);
    } else {
      await startRender(fromStep: stepId);
    }
    return true;
  }

  Future<void> startAnalysis({String? fromStep}) async {
    if (!state.hasValidSource || state.isAnalyzing) return;

    state = state.copyWith(
      isAnalyzing: true,
      progress: 0.05,
      statusMessage: state.isSeriesMode
          ? 'Bắt đầu phân tích AI Phim bộ (${state.episodes.length} tập)...'
          : 'Bắt đầu phân tích AI Two-Stage...',
      consoleLogs: ['[AI Review] Khởi động bộ điều phối phân tích...'],
    );

    final rootDir = PythonBridge.resolveRootDir();
    final pythonBin = PythonBridge.resolvePythonBin();
    final scriptPath = _resolveOrchestratorScript();
    final configPath = _resolveConfigPath();

    _addLog('🚀 [ENGINE] Khởi chạy phân tích video với: ${p.basename(scriptPath)}');
    _addLog('🔍 [PATH] Script path: $scriptPath');
    if (configPath != null) {
      _addLog('⚙️ [CONFIG] Sử dụng cấu hình: $configPath');
    }
    _addLog('🐍 [PYTHON] $pythonBin');

    if (!File(scriptPath).existsSync()) {
      state = state.copyWith(
        isAnalyzing: false,
        statusMessage: 'Không tìm thấy file script phân tích: $scriptPath',
      );
      _addLog('❌ [ERROR] File script $scriptPath không tồn tại trên hệ thống!');
      return;
    }

    final actsJson = jsonEncode(state.actConfig.toJson());
    final args = <String>[
      scriptPath,
      '--action', 'analyze',
    ];
    if (state.isSeriesMode) {
      final manifestPath = _writeSeriesManifestFile();
      args.addAll(['--series-manifest', manifestPath]);
    } else {
      final videoInput = state.isRemoteStream ? state.videoUrl! : state.videoPath!;
      args.addAll([
        '--video', videoInput,
        if (state.isRemoteStream) ...['--video-url', state.videoUrl!],
      ]);
    }
    args.addAll([
      '--workspace', _workspacePath,
      '--genre', state.genre.id,
      if (!state.isContentDriven && !state.isSeriesMode) ...['--duration', state.targetDurationSec.toString()],
      '--speed', state.ttsSpeed.toStringAsFixed(2),
      '--voice', state.ttsVoice,
      '--style', state.reviewStyle.id,
      '--ratio', state.aspectRatio,
      '--lang', state.targetLang,
      '--num-workers', state.numWorkers.toString(),
      '--acts-config', actsJson,
      if (configPath != null) ...['--config', configPath],
      if (state.customPrompt.trim().isNotEmpty) ...['--prompt', state.customPrompt.trim()],
      if (fromStep != null) ...['--from-step', fromStep],
    ]);

    if (state.apiKey.isNotEmpty) {
      args.addAll(['--api-key', state.apiKey]);
    }
    if (state.aiModel.isNotEmpty) {
      args.addAll(['--model', state.aiModel]);
    }

    try {
      final env = PythonBridge.buildEnvironment(rootDir: rootDir, pythonBin: pythonBin);
      _activeProcess = await Process.start(pythonBin, args, environment: env);

      _activeProcess!.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen((line) {
        _handleProcessLine(line);
      });

      _activeProcess!.stderr
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen((line) {
        if (line.trim().isNotEmpty) {
          _addLog('[STDERR] $line');
        }
      });

      final exitCode = await _activeProcess!.exitCode;
      _activeProcess = null;

      if (exitCode == 0) {
        _loadGeneratedData();
        state = state.copyWith(
          isAnalyzing: false,
          hasCachedData: true,
          progress: 1.0,
          statusMessage: 'Đã sinh kịch bản thành công! Hãy kiểm tra & chỉnh sửa.',
        );
      } else {
        state = state.copyWith(
          isAnalyzing: false,
          statusMessage: 'Lỗi khi phân tích video (Mã lỗi: $exitCode).',
        );
      }
    } catch (e) {
      _activeProcess = null;
      state = state.copyWith(
        isAnalyzing: false,
        statusMessage: 'Ngoại lệ: $e',
      );
      _addLog('[ERROR] $e');
    }
  }

  Future<void> startRender({String? fromStep}) async {
    if (!state.hasValidSource || state.isRendering || state.segments.isEmpty) return;

    state = state.copyWith(
      isRendering: true,
      progress: 0.0,
      statusMessage: 'Bắt đầu dựng & xuất video review...',
    );

    // Lưu lại review_script.json đã chỉnh sửa vào workspace
    final scriptFile = File(p.join(_workspacePath, 'review_script.json'));
    final scriptJson = {
      'title': state.isSeriesMode && state.seriesName.trim().isNotEmpty
          ? state.seriesName.trim()
          : (state.videoName ?? 'Movie Review'),
      'genre': state.genre.id,
      'style': state.reviewStyle.id,
      'target_duration_sec': state.targetDurationSec,
      'total_word_count': state.currentWordCount,
      if (state.isSeriesMode) ...{
        'series_name': state.seriesName.trim().isNotEmpty ? state.seriesName.trim() : _resolveSafeVideoKey(),
        'episode_count': state.episodes.length,
      },
      'script': state.segments.map((s) => s.toJson()).toList(),
    };
    await scriptFile.parent.create(recursive: true);
    await scriptFile.writeAsString(jsonEncode(scriptJson));

    final rootDir = PythonBridge.resolveRootDir();
    final pythonBin = PythonBridge.resolvePythonBin();
    final scriptPath = _resolveOrchestratorScript();
    final configPath = _resolveConfigPath();
    final outMp4 = _outputMp4Path;

    _addLog('🚀 [ENGINE] Bắt đầu dựng video review với: ${p.basename(scriptPath)}');
    _addLog('📁 [OUTPUT] File đích: $outMp4');
    _addLog('🔍 [PATH] Script path: $scriptPath');
    if (configPath != null) {
      _addLog('⚙️ [CONFIG] Sử dụng cấu hình: $configPath');
    }
    _addLog('🐍 [PYTHON] $pythonBin');

    if (!File(scriptPath).existsSync()) {
      state = state.copyWith(
        isRendering: false,
        statusMessage: 'Không tìm thấy file script dựng video: $scriptPath',
      );
      _addLog('❌ [ERROR] File script $scriptPath không tồn tại trên hệ thống!');
      return;
    }

    // Đảm bảo thư mục output tồn tại
    final outParent = File(outMp4).parent;
    if (!outParent.existsSync()) {
      await outParent.create(recursive: true);
    }

    final args = <String>[
      scriptPath,
      '--action', 'render',
    ];
    if (state.isSeriesMode) {
      final manifestPath = _writeSeriesManifestFile();
      args.addAll(['--series-manifest', manifestPath]);
    } else {
      final videoInput = state.isRemoteStream ? state.videoUrl! : state.videoPath!;
      args.addAll([
        '--video', videoInput,
        if (state.isRemoteStream) ...['--video-url', state.videoUrl!],
      ]);
    }
    args.addAll([
      '--workspace', _workspacePath,
      '--output', outMp4,
      '--voice', state.ttsVoice,
      '--speed', state.ttsSpeed.toStringAsFixed(2),
      '--ratio', state.aspectRatio,
      '--tts-volume', state.ttsVolume.toStringAsFixed(2),
      '--original-audio-volume', state.originalAudioVolume.toStringAsFixed(2),
      '--bgm-volume', state.bgmVolume.toStringAsFixed(2),
      '--num-workers', state.numWorkers.toString(),
      if (configPath != null) ...['--config', configPath],
      if (state.burnSubtitles) '--burn-subtitles' else '--no-subtitles',
      if (state.enableInpaint) '--enable-inpaint' else '--no-inpaint',
      if (state.flipHorizontal) '--flip-horizontal',
      if (state.cropZoom) '--crop-zoom',
      if (state.muteMovieAudio) '--mute-movie-audio',
      if (fromStep != null) ...['--from-step', fromStep],
    ]);

    if (state.apiKey.isNotEmpty) {
      args.addAll(['--api-key', state.apiKey]);
    }
    if (state.aiModel.isNotEmpty) {
      args.addAll(['--model', state.aiModel]);
    }

    try {
      final env = PythonBridge.buildEnvironment(rootDir: rootDir, pythonBin: pythonBin);
      _activeProcess = await Process.start(pythonBin, args, environment: env);

      _activeProcess!.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen((line) {
        _handleProcessLine(line);
      });

      _activeProcess!.stderr
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen((line) {
        if (line.trim().isNotEmpty) {
          _addLog('[STDERR] $line');
        }
      });

      final exitCode = await _activeProcess!.exitCode;
      _activeProcess = null;

      if (exitCode == 0 && File(outMp4).existsSync()) {
        state = state.copyWith(
          isRendering: false,
          progress: 1.0,
          outputVideoPath: outMp4,
          statusMessage: 'Xuất video review thành công!',
        );
      } else {
        state = state.copyWith(
          isRendering: false,
          statusMessage: 'Lỗi khi dựng video (Mã lỗi: $exitCode).',
        );
      }
    } catch (e) {
      _activeProcess = null;
      state = state.copyWith(
        isRendering: false,
        statusMessage: 'Ngoại lệ: $e',
      );
      _addLog('❌ [ERROR] Lỗi ngoại lệ khi dựng video: $e');
    }
  }

  void cancelProcess() {
    _activeProcess?.kill();
    _activeProcess = null;
    state = state.copyWith(
      isAnalyzing: false,
      isRendering: false,
      statusMessage: 'Đã hủy tiến trình.',
    );
  }

  void _handleProcessLine(String line) {
    if (line.trim().isEmpty) return;
    try {
      final json = jsonDecode(line) as Map<String, dynamic>;
      final type = json['type'] as String?;

      if (type == 'progress') {
        final prog = (json['progress'] as num?)?.toDouble() ?? state.progress;
        final status = json['status'] as String? ?? state.statusMessage;
        state = state.copyWith(progress: prog, statusMessage: status);
      } else if (type == 'log') {
        final msg = json['message'] as String? ?? '';
        final level = json['level'] as String? ?? 'info';
        _addLog('[$level] $msg');
      } else if (type == 'blueprint_ready') {
        final bpData = json['data'] as Map<String, dynamic>?;
        final rawCh = bpData?['chapters'] as List? ?? [];
        final chapters = rawCh.whereType<Map<String, dynamic>>().toList();
        if (chapters.isNotEmpty) {
          state = state.copyWith(
            statusMessage: 'Đã xong dàn ý 5 hồi, đang quét cảnh...',
            actConfig: state.actConfig.copyWith(availableChapters: chapters),
          );
        } else {
          state = state.copyWith(statusMessage: 'Đã xong dàn ý 5 hồi, đang quét cảnh...');
        }
      } else if (type == 'script_ready') {
        state = state.copyWith(statusMessage: 'Đã nhận kịch bản từ Gemini!');
      }
    } catch (_) {
      _addLog(line);
    }
  }

  void _addLog(String message) {
    final updatedLogs = List<String>.from(state.consoleLogs)..add(message);
    if (updatedLogs.length > 500) {
      updatedLogs.removeAt(0);
    }
    final isErr = message.contains('[ERROR]') || message.contains('[STDERR]');
    state = state.copyWith(consoleLogs: updatedLogs);
    PythonBridge.addLog('movie_review', isErr ? 'stderr' : 'stdout', message);
  }

  void _loadGeneratedData() {
    try {
      final scenesFile = File(p.join(_workspacePath, 'scenes_meta.json'));
      final scriptFile = File(p.join(_workspacePath, 'review_script.json'));
      //final bpFile = File(p.join(_workspacePath, 'blueprint.json'));

      List<SceneMeta> scenes = [];
      if (scenesFile.existsSync()) {
        final raw = jsonDecode(scenesFile.readAsStringSync()) as List;
        scenes = raw.map((s) => SceneMeta.fromJson(s as Map<String, dynamic>)).toList();
      }

      List<ScriptSegment> segments = [];
      int? updatedDurationSec;
      if (scriptFile.existsSync()) {
        final raw = jsonDecode(scriptFile.readAsStringSync()) as Map<String, dynamic>;
        final scriptList = raw['script'] as List? ?? [];
        segments = scriptList
            .map((s) => ScriptSegment.fromJson(s as Map<String, dynamic>, scenes))
            .toList();
        final rawDur = raw['target_duration_sec'] as num?;
        if (rawDur != null && rawDur > 0) {
          updatedDurationSec = rawDur.toInt();
        }
      }

      List<Map<String, dynamic>> chapters = [];
      final bpFile = File(p.join(_workspacePath, 'blueprint.json'));
      if (bpFile.existsSync()) {
        try {
          final bpRaw = jsonDecode(bpFile.readAsStringSync()) as Map<String, dynamic>;
          final rawCh = bpRaw['chapters'] as List? ?? [];
          chapters = rawCh.whereType<Map<String, dynamic>>().toList();
        } catch (_) {}
      }
      final metaFile = File(p.join(_workspacePath, 'metadata.json'));
      String loadedTitle = '';
      String loadedDesc = '';
      List<String> loadedHashtags = [];
      if (metaFile.existsSync()) {
        try {
          final metaRaw = jsonDecode(metaFile.readAsStringSync()) as Map<String, dynamic>;
          loadedTitle = metaRaw['title']?.toString() ?? '';
          loadedDesc = metaRaw['description']?.toString() ?? '';
          final rawTags = metaRaw['hashtags'] as List? ?? [];
          loadedHashtags = rawTags.map((e) => e.toString()).toList();
        } catch (_) {}
      }

      final newActConfig = chapters.isNotEmpty
          ? state.actConfig.copyWith(availableChapters: chapters)
          : state.actConfig;

      state = state.copyWith(
        availableScenes: scenes,
        segments: segments,
        targetDurationSec: updatedDurationSec ?? state.targetDurationSec,
        actConfig: newActConfig,
        metaTitle: loadedTitle.isNotEmpty ? loadedTitle : state.metaTitle,
        metaDesc: loadedDesc.isNotEmpty ? loadedDesc : state.metaDesc,
        metaHashtags: loadedHashtags.isNotEmpty ? loadedHashtags : state.metaHashtags,
      );
    } catch (e) {
      _addLog('[ERROR] Không thể đọc dữ liệu workspace: $e');
    }
  }
}
