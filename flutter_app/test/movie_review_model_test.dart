import 'package:flutter_test/flutter_test.dart';
import 'package:sub_video_desktop/screens/movie_review/models/movie_review_model.dart';

void main() {
  group('MovieReviewModel Tests', () {
    test('WordBudget SOP calculation matches Golden Ratio for storyReview and critique', () {
      // 6 minutes at 1.15x speed -> 6 * 161 = 966 words
      final storyBudget = WordBudget.calculate(360, 1.15, ReviewStyle.storyReview);
      expect(storyBudget.totalWords, 966);
      expect(storyBudget.wordsPerMin, 161);
      expect(storyBudget.hookWords, 97); // 10%
      expect(storyBudget.reviewWords, 97); // 10%
      expect(storyBudget.outroWords, 48); // 5%
      expect(storyBudget.hookWords + storyBudget.storyWords + storyBudget.reviewWords + storyBudget.outroWords, storyBudget.totalWords);

      final critiqueBudget = WordBudget.calculate(360, 1.15, ReviewStyle.critique);
      expect(critiqueBudget.totalWords, 966);
      expect(critiqueBudget.hookWords, 145); // 15%
      expect(critiqueBudget.reviewWords, 290); // 30%
      expect(critiqueBudget.outroWords, 97); // 10%
      expect(critiqueBudget.hookWords + critiqueBudget.storyWords + critiqueBudget.reviewWords + critiqueBudget.outroWords, critiqueBudget.totalWords);
    });

    test('WordBudget calculateOptimalDuration and dynamic chapters sizing', () {
      // Short film <= 20m -> 180s (3m)
      expect(WordBudget.calculateOptimalDuration(600), 180);
      expect(WordBudget.calculateOptimalDuration(1200), 180);

      // Episode 45m (2700s) -> ~300-480s
      final dur45m = WordBudget.calculateOptimalDuration(2700);
      expect(dur45m >= 300 && dur45m <= 480, isTrue);

      // Feature film 120m (7200s) -> 600s (10m)
      expect(WordBudget.calculateOptimalDuration(7200), 600);

      // Very long movie 180m (10800s) -> capped at 900s (15m)
      expect(WordBudget.calculateOptimalDuration(10800), 900);

      // Dynamic chapters: 720s -> 6 chapters, 900s -> 8 chapters
      final budget720 = WordBudget.calculate(720, 1.45);
      expect(budget720.numChapters, 6);
      expect(budget720.chapterWords > 200, isTrue);

      final budget900 = WordBudget.calculate(900, 1.45);
      expect(budget900.numChapters, 8);
      expect(budget900.chapterWords > 250, isTrue);
    });

    test('ScriptSegment serialization roundtrip preserves data', () {
      const scene = SceneMeta(
        sceneId: 45,
        startSec: 125.5,
        endSec: 128.0,
        duration: 2.5,
        imagePath: 'scene_0045.jpg',
        act: 'hook',
      );

      const seg = ScriptSegment(
        id: 1,
        section: 'hook',
        voiceoverText: 'Bị dồn vào đường cùng trong gang tấc...',
        scenesToUse: [scene],
        audioFile: 'voice_001.mp3',
        audioDuration: 6.4,
      );

      final json = seg.toJson();
      expect(json['id'], 1);
      expect(json['section'], 'hook');
      expect(json['audio_duration'], 6.4);

      final parsed = ScriptSegment.fromJson(json, [scene]);
      expect(parsed.id, seg.id);
      expect(parsed.voiceoverText, seg.voiceoverText);
      expect(parsed.scenesToUse.length, 1);
      expect(parsed.scenesToUse.first.sceneId, 45);
    });

    test('MovieReviewState estimated duration and word count operate properly', () {
      const seg1 = ScriptSegment(
        id: 1,
        section: 'hook',
        voiceoverText: 'Một hai ba bốn năm sáu bảy tám chín mười', // 10 words
        scenesToUse: [],
      );

      const state = MovieReviewState(
        ttsSpeed: 1.0,
        segments: [seg1],
      );

      expect(state.currentWordCount, 10);
      // 10 words at 140 wpm -> (10 / 140) * 60 = 4.285 seconds
      expect(state.estimatedDurationSec, closeTo(4.28, 0.05));
    });

    test('MovieReviewState new properties and MovieGenreExt tests', () {
      expect(MovieGenre.linearAction.recommendedRange, '5 - 8 phút');
      expect(MovieGenre.complexPsychological.recommendedRange, '10 - 15 phút');
      expect(MovieGenre.shorts.recommendedRange, '1 - 3 phút');
      expect(MovieGenre.custom.recommendedRange, 'Tùy chỉnh');

      const state = MovieReviewState(
        projectName: 'chu-truc-tu',
        aiModel: 'gemini-3.5-flash-lite',
        bgmVolume: 0.20,
        hasCachedData: true,
        targetLang: 'vi',
        burnSubtitles: true,
        enableInpaint: false,
        flipHorizontal: false,
        cropZoom: false,
        muteMovieAudio: false,
        customPrompt: 'Kịch tính và bất ngờ',
      );

      expect(state.projectName, 'chu-truc-tu');
      expect(state.aiModel, 'gemini-3.5-flash-lite');
      expect(state.bgmVolume, 0.20);
      expect(state.hasCachedData, isTrue);
      expect(state.targetLang, 'vi');
      expect(state.burnSubtitles, isTrue);
      expect(state.enableInpaint, isFalse);
      expect(state.flipHorizontal, isFalse);
      expect(state.cropZoom, isFalse);
      expect(state.muteMovieAudio, isFalse);
      expect(state.customPrompt, 'Kịch tính và bất ngờ');

      final copy = state.copyWith(
        bgmVolume: 0.35,
        hasCachedData: false,
        targetLang: 'en',
        burnSubtitles: false,
        enableInpaint: true,
        flipHorizontal: true,
        cropZoom: true,
        muteMovieAudio: true,
        customPrompt: 'Phân tích plot twist',
      );
      expect(copy.bgmVolume, 0.35);
      expect(copy.hasCachedData, isFalse);
      expect(copy.projectName, 'chu-truc-tu');
      expect(copy.targetLang, 'en');
      expect(copy.burnSubtitles, isFalse);
      expect(copy.enableInpaint, isTrue);
      expect(copy.flipHorizontal, isTrue);
      expect(copy.cropZoom, isTrue);
      expect(copy.muteMovieAudio, isTrue);
      expect(copy.customPrompt, 'Phân tích plot twist');
    });

    test('ActStructureConfig Story-Anchor Auto-Balancing and Toggle tests', () {
      final defaultConfig = ActStructureConfig.defaultFor(ReviewStyle.storyReview);
      expect(defaultConfig.hookPct, 0.10);
      expect(defaultConfig.storyPct, 0.75);
      expect(defaultConfig.reviewPct, 0.10);
      expect(defaultConfig.outroPct, 0.05);
      expect(defaultConfig.hookPct + defaultConfig.storyPct + defaultConfig.reviewPct + defaultConfig.outroPct, closeTo(1.0, 0.01));

      // Update hookPct to 20% -> storyPct should balance to 65%
      final updatedHook = defaultConfig.updateActPct('hook', 0.20);
      expect(updatedHook.hookPct, 0.20);
      expect(updatedHook.storyPct, 0.65);
      expect(updatedHook.hookPct + updatedHook.storyPct + updatedHook.reviewPct + updatedHook.outroPct, closeTo(1.0, 0.01));

      // Toggle hook OFF -> hookPct becomes 0%, storyPct absorbs it to 75% + 10% = 85%
      final toggledOff = defaultConfig.toggleAct('hook', false);
      expect(toggledOff.enableHook, isFalse);
      expect(toggledOff.hookPct, 0.0);
      expect(toggledOff.storyPct, 0.85);
      expect(toggledOff.hookPct + toggledOff.storyPct + toggledOff.reviewPct + toggledOff.outroPct, closeTo(1.0, 0.01));

      // Toggle hook back ON -> restores default hookPct (10%) and storyPct returns to 75%
      final toggledOn = toggledOff.toggleAct('hook', true);
      expect(toggledOn.enableHook, isTrue);
      expect(toggledOn.hookPct, 0.10);
      expect(toggledOn.storyPct, 0.75);

      // Chapter selection
      final chConfig = defaultConfig.copyWith(
        availableChapters: [
          {'chapter_id': 1, 'title': 'Chương 1'},
          {'chapter_id': 2, 'title': 'Chương 2'},
        ],
      );
      final withCh1 = chConfig.toggleChapter(1);
      expect(withCh1.selectedChapterIds, [1]);
      final withBoth = withCh1.toggleChapter(2);
      expect(withBoth.selectedChapterIds, [1, 2]);
      final withoutCh1 = withBoth.toggleChapter(1);
      expect(withoutCh1.selectedChapterIds, [2]);

      final allSelected = chConfig.selectAllChapters(true);
      expect(allSelected.selectedChapterIds, [1, 2]);
      final noneSelected = chConfig.selectAllChapters(false);
      expect(noneSelected.selectedChapterIds, isEmpty);

      // JSON serialization
      final json = chConfig.toJson();
      expect(json['hook'], isTrue);
      expect(json['hook_pct'], 0.10);
      expect(json['story_pct'], 0.75);
    });

    test('WordBudget with custom ActStructureConfig', () {
      const actCfg = ActStructureConfig(
        enableHook: true,
        enableStory: true,
        enableReview: false,
        enableOutro: true,
        hookPct: 0.20,
        storyPct: 0.70,
        reviewPct: 0.0,
        outroPct: 0.10,
        selectedChapterIds: [1, 2],
      );

      final budget = WordBudget.calculate(360, 1.45, ReviewStyle.storyReview, actCfg);
      expect(budget.hookWords > 0, isTrue);
      expect(budget.storyWords > 0, isTrue);
      expect(budget.reviewWords, 0);
      expect(budget.outroWords > 0, isTrue);
      expect(budget.numChapters, 2);
    });

    test('MovieReviewState supports 3 independent volume streams', () {
      const state = MovieReviewState(
        ttsVolume: 0.85,
        originalAudioVolume: 0.10,
        bgmVolume: 0.25,
      );

      expect(state.ttsVolume, 0.85);
      expect(state.originalAudioVolume, 0.10);
      expect(state.bgmVolume, 0.25);

      final copy = state.copyWith(
        ttsVolume: 1.0,
        originalAudioVolume: 0.0,
        bgmVolume: 0.15,
      );

      expect(copy.ttsVolume, 1.0);
      expect(copy.originalAudioVolume, 0.0);
      expect(copy.bgmVolume, 0.15);
    });

    test('MovieReviewState remote stream fields and plot-aware segment metadata roundtrip', () {
      const streamState = MovieReviewState(
        videoUrl: 'https://www.youtube.com/watch?v=abc123',
        streamUrl: 'https://cdn.example.com/video.mp4',
        audioUrl: 'https://cdn.example.com/audio.m4a',
        thumbnailUrl: 'https://cdn.example.com/thumb.jpg',
        httpHeaders: {'Referer': 'https://www.youtube.com/'},
      );
      expect(streamState.isRemoteStream, isTrue);

      final localReset = streamState.copyWith(
        videoPath: '/local/movie.mp4',
        clearStreamInfo: true,
      );
      expect(localReset.isRemoteStream, isFalse);
      expect(localReset.videoUrl, isNull);
      expect(localReset.streamUrl, isNull);
      expect(localReset.audioUrl, isNull);
      expect(localReset.httpHeaders, isNull);

      const scene = SceneMeta(
        sceneId: 7,
        startSec: 120.0,
        endSec: 126.0,
        duration: 6.0,
        imagePath: 'scene_0007.jpg',
        act: 'storytelling',
        plotRole: 'main_plot',
        importanceScore: 10,
      );
      const seg = ScriptSegment(
        id: 2,
        section: 'storytelling',
        voiceoverText: 'Nhân vật chính phát hiện sự thật.',
        scenesToUse: [scene],
        sourceTimeRange: '100-200',
        anchoredSceneIds: [7, 8],
      );
      final json = seg.toJson();
      final restored = ScriptSegment.fromJson(json, [scene]);
      expect(restored.sourceTimeRange, '100-200');
      expect(restored.anchoredSceneIds, [7, 8]);
      expect(restored.scenesToUse.first.plotRole, 'main_plot');
      expect(restored.scenesToUse.first.importanceScore, 10);
    });

    test('Multi-Episode Series Mode state, episode scene matching, and keyframe path resolution', () {
      const ep1Scene = SceneMeta(
        sceneId: 1,
        startSec: 10.0,
        endSec: 15.0,
        duration: 5.0,
        imagePath: 'scene_0001.jpg',
        act: 'hook',
        episode: 1,
      );
      const ep2Scene = SceneMeta(
        sceneId: 1,
        startSec: 20.0,
        endSec: 26.0,
        duration: 6.0,
        imagePath: 'scene_0001.jpg',
        act: 'storytelling',
        episode: 2,
      );

      expect(
        ep1Scene.resolveKeyframeFile('/ws/series_root').path,
        endsWith('ep01/keyframes/scene_0001.jpg'),
      );
      expect(
        ep2Scene.resolveKeyframeFile('/ws/series_root').path,
        endsWith('ep02/keyframes/scene_0001.jpg'),
      );

      final segEp2 = ScriptSegment.fromJson({
        'id': 5,
        'section': 'story',
        'episode': 2,
        'voiceover_text': 'Sang tập 2, nhân vật đối mặt thử thách mới.',
        'scenes_to_use': [
          {'scene_id': 1, 'episode': 2, 'start_sec': 20.0, 'end_sec': 25.0}
        ],
      }, [ep1Scene, ep2Scene]);

      expect(segEp2.section, 'storytelling');
      expect(segEp2.episode, 2);
      expect(segEp2.scenesToUse.length, 1);
      expect(segEp2.scenesToUse.first.episode, 2);
      expect(segEp2.scenesToUse.first.imagePath, 'scene_0001.jpg');

      final serialized = segEp2.toJson();
      expect(serialized['episode'], 2);
      expect((serialized['scenes_to_use'] as List).first['episode'], 2);

      const seriesState = MovieReviewState(
        isSeriesMode: true,
        seriesName: 'Harry Potter Series',
        episodes: [
          '/tmp/ep1.mp4',
          'https://example.com/ep2',
        ],
      );
      expect(seriesState.hasValidSource, isTrue);
      expect(seriesState.seriesName, 'Harry Potter Series');
      expect(seriesState.episodes.length, 2);
      expect(seriesState.numWorkers, 6);
      expect(seriesState.translatorType, 'ollama');

      final updatedPerf = seriesState.copyWith(
        numWorkers: 8,
        translatorType: 'gemini',
        aiModel: 'gemini-3.5-flash-lite',
      );
      expect(updatedPerf.numWorkers, 8);
      expect(updatedPerf.translatorType, 'gemini');
      expect(updatedPerf.aiModel, 'gemini-3.5-flash-lite');
    });
  });
}

