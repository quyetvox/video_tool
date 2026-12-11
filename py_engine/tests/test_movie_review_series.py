#!/usr/bin/env python3
"""Unit tests cho Movie Review phim bộ nhiều tập (Series Review)."""
import json
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import MagicMock, patch

ENGINE_DIR = Path(__file__).parent.parent.resolve()
sys.path.insert(0, str(ENGINE_DIR))

from engine.features.movie_review import series as sr
from engine.features.movie_review.assembler import MovieReviewAssembler
from engine.features.movie_review import orchestrator as orch_mod


def _bp(score_list, summary="Tóm tắt tập"):
    return {
        "movie_title": "Tên tập",
        "summary": summary,
        "central_thesis": "Luận điểm",
        "blueprint_ranges": [
            {
                "id": i + 1,
                "plot_role": "main_plot",
                "importance_score": sc,
                "recommended_words": 150,
                "start_sec": 100.0 * i,
                "end_sec": 100.0 * i + 60.0,
                "description": f"Biến cố {i + 1}",
            }
            for i, sc in enumerate(score_list)
        ],
    }


class TestSeriesHelpers(unittest.TestCase):
    def test_manifest_formats(self):
        name, eps = sr.load_series_manifest('{"series_name":"X","episodes":["a.mp4",{"source":"https://v/2"},"  "]}')
        self.assertEqual(name, "X")
        self.assertEqual(eps, ["a.mp4", "https://v/2"])
        _, eps2 = sr.load_series_manifest('["a.mp4","b.mp4"]')
        self.assertEqual(eps2, ["a.mp4", "b.mp4"])
        with tempfile.TemporaryDirectory() as d:
            f = Path(d) / "series.json"
            f.write_text(json.dumps({"episodes": ["tập 1.mp4", "tập 2.mp4"]}), encoding="utf-8")
            _, eps3 = sr.load_series_manifest(f)
            self.assertEqual(eps3, ["tập 1.mp4", "tập 2.mp4"])

    def test_roles_and_workspace(self):
        self.assertEqual(sr.episode_role(1, 5), "first")
        self.assertEqual(sr.episode_role(3, 5), "middle")
        self.assertEqual(sr.episode_role(5, 5), "last")
        self.assertEqual(sr.episode_role(1, 1), "only")
        self.assertEqual(sr.episode_workspace(Path("/w"), 7).name, "ep07")

    def test_min_importance_grows_with_episode_count(self):
        self.assertEqual(sr.series_min_importance(2), 6)
        self.assertEqual(sr.series_min_importance(8), 7)
        self.assertEqual(sr.series_min_importance(30), 8)

    def test_acts_config_by_role_respects_user_toggles(self):
        first = sr.build_episode_acts_config("first")
        self.assertTrue(first["hook"])
        self.assertFalse(first["review"] or first["outro"])
        self.assertAlmostEqual(first["story_pct"], 0.92)
        mid = sr.build_episode_acts_config("middle")
        self.assertFalse(mid["hook"] or mid["review"] or mid["outro"])
        self.assertEqual(mid["story_pct"], 1.0)
        last = sr.build_episode_acts_config("last", {"outro": False, "selected_chapters": [1, 2]})
        self.assertTrue(last["review"])
        self.assertFalse(last["outro"])
        self.assertNotIn("selected_chapters", last)
        no_hook = sr.build_episode_acts_config("first", {"hook": {"enabled": False}})
        self.assertFalse(no_hook["hook"])

    def test_prepare_episode_blueprint_filters_and_scales_budget(self):
        bp = _bp([10, 9, 5, 7, 4])
        acts = sr.build_episode_acts_config("middle")
        # 12 tập -> ngưỡng 7: giữ 10, 9, 7
        prepared = sr.prepare_episode_blueprint(bp, 3, 12, "Bộ Phim", "[Tập 1] ...", 1.45, "story_review", acts)
        self.assertEqual([r["importance_score"] for r in prepared["blueprint_ranges"]], [10, 9, 7])
        self.assertEqual(prepared["movie_title"], "Bộ Phim")
        self.assertIn("Tập 3/12", prepared["summary"])
        self.assertIn("[Tập 1]", prepared["summary"])
        self.assertTrue(prepared["word_budget"]["is_content_driven_dynamic"])
        self.assertEqual(prepared["word_budget"]["hook_words"], 0)
        self.assertEqual(prepared["word_budget"]["outro_words"], 0)
        self.assertEqual(prepared["target_duration_sec"], prepared["word_budget"]["target_duration_sec"])
        # bản gốc không bị sửa
        self.assertEqual(len(bp["blueprint_ranges"]), 5)

        # Nhiều biến cố quan trọng hơn -> ngân sách lớn hơn (co giãn theo tình tiết)
        richer = sr.prepare_episode_blueprint(_bp([10] * 9), 3, 12, "B", "s", 1.45, "story_review", acts)
        self.assertGreater(richer["word_budget"]["total_words"], prepared["word_budget"]["total_words"])

    def test_prepare_episode_blueprint_keeps_top_beats_when_none_pass(self):
        prepared = sr.prepare_episode_blueprint(
            _bp([4, 5, 3]), 2, 20, "B", "s", 1.45, "story_review", sr.build_episode_acts_config("middle")
        )
        self.assertEqual([r["importance_score"] for r in prepared["blueprint_ranges"]], [4, 5])

    def test_context_prompt_by_role(self):
        sums = ["a", "b", "c"]
        first = sr.build_series_context_prompt(1, 3, sums, "kịch tính")
        mid = sr.build_series_context_prompt(2, 3, sums)
        last = sr.build_series_context_prompt(3, 3, sums)
        self.assertIn("TẬP 1/3", first)
        self.assertIn("Hook phải gợi mở cả bộ phim", first)
        self.assertIn("kịch tính", first)
        self.assertIn("KHÔNG viết hook", mid)
        self.assertIn("TOÀN BỘ bộ phim", last)
        self.assertEqual(sr.build_series_context_prompt(1, 1, sums, " x "), "x")

    def test_merge_episode_scripts_roles_ids_and_episode_tags(self):
        def _script(secs, title="T"):
            return {
                "title": title,
                "central_thesis": f"thesis-{title}",
                "target_duration_sec": 100,
                "total_word_count": 300,
                "script": [
                    {"section": s, "voiceover_text": f"{s}-text", "scenes_to_use": [{"scene_id": 1, "start_sec": 1.0, "end_sec": 5.0}]}
                    for s in secs
                ],
            }

        merged = sr.merge_episode_scripts(
            [
                (3, 3, _script(["story", "review", "outro"], "E3")),
                (1, 3, _script(["hook", "story", "outro"], "E1")),   # outro lạc bị loại
                (2, 3, _script(["hook", "story", "review"], "E2")),  # hook/review lạc bị loại
            ],
            "Bộ",
        )
        items = merged["script"]
        self.assertEqual(
            [(i["episode"], i["section"]) for i in items],
            [(1, "hook"), (1, "story"), (2, "story"), (3, "story"), (3, "review"), (3, "outro")],
        )
        self.assertEqual([i["id"] for i in items], [1, 2, 3, 4, 5, 6])
        self.assertTrue(all(sc["episode"] == i["episode"] for i in items for sc in i["scenes_to_use"]))
        self.assertEqual(merged["target_duration_sec"], 300)
        self.assertEqual(merged["title"], "E1")
        self.assertEqual(merged["central_thesis"], "thesis-E3")
        self.assertEqual(merged["episode_count"], 3)

    def test_merge_episode_blueprints_tags_episode(self):
        merged = sr.merge_episode_blueprints("Bộ", [(2, _bp([9])), (1, _bp([8, 9]))])
        self.assertEqual([r["episode"] for r in merged["blueprint_ranges"]], [1, 1, 2])
        self.assertEqual([r["id"] for r in merged["blueprint_ranges"]], [1, 2, 3])
        self.assertTrue(merged["summary"].startswith("[Tập 1]"))

    def test_merge_episode_scenes_tags_episode(self):
        merged = sr.merge_episode_scenes([
            (2, [{"scene_id": 1, "start_sec": 10.0, "end_sec": 15.0, "image_path": "scene_0001.jpg"}]),
            (1, [{"scene_id": 1, "start_sec": 0.0, "end_sec": 5.0, "image_path": "scene_0001.jpg"}]),
        ])
        self.assertEqual([(s["episode"], s["scene_id"]) for s in merged], [(1, 1), (2, 1)])


    def test_signature_changes_with_inputs(self):
        self.assertEqual(sr.build_series_signature("a", 1), sr.build_series_signature("a", 1))
        self.assertNotEqual(sr.build_series_signature("a", 1), sr.build_series_signature("a", 2))


class TestSeriesAssembly(unittest.TestCase):
    def test_render_full_review_uses_episode_source_and_separate_playheads(self):
        calls = []

        def fake_assemble(video_path, scenes_to_use, audio_duration, out_segment_video, **kwargs):
            calls.append((str(video_path), kwargs.get("playhead_state")))
            Path(out_segment_video).write_bytes(b"video")
            return out_segment_video

        def fake_run(cmd, *a, **k):
            for item in cmd:
                if isinstance(item, str) and item.endswith((".mp4", ".wav")):
                    Path(item).write_bytes(b"x")
            return MagicMock(returncode=0)

        with tempfile.TemporaryDirectory() as d:
            tmp = Path(d)
            ep1, ep2 = tmp / "ep1.mp4", tmp / "ep2.mp4"
            ep1.write_bytes(b"d")
            ep2.write_bytes(b"d")
            ws = tmp / "ws"
            (ws / "audio_segments").mkdir(parents=True)
            for n in (1, 2):
                (ws / "audio_segments" / f"tts_{n:03d}.wav").write_bytes(b"a")
            script = {
                "script": [
                    {"id": n, "episode": n, "voiceover_text": "x", "audio_file": f"tts_{n:03d}.wav",
                     "audio_duration": 3.0,
                     "scenes_to_use": [{"scene_id": 1, "start_sec": 0.0, "end_sec": 4.0, "episode": n}]}
                    for n in (1, 2)
                ]
            }
            sources = {
                1: {"video_path": ep1, "stream_ctx": None},
                2: {"video_path": ep2, "stream_ctx": None},
            }
            with patch.object(MovieReviewAssembler, "assemble_segment", side_effect=fake_assemble), \
                 patch("subprocess.run", side_effect=fake_run), \
                 patch.object(orch_mod.FFmpegUtils, "probe",
                              return_value={"format": {"duration": "600"},
                                            "streams": [{"codec_type": "video", "width": 1920, "height": 1080}]}):
                MovieReviewAssembler.render_full_review(
                    video_path=ep1, script_data=script, workspace_dir=ws,
                    output_mp4=tmp / "out.mp4", burn_subtitles=False, enable_inpaint=False,
                    sources=sources,
                )

        self.assertEqual([c[0] for c in calls], [str(ep1), str(ep2)])
        self.assertIsNot(calls[0][1], calls[1][1])
        self.assertEqual(calls[1][1]["movie_duration_sec"], 600.0)


class TestSeriesOrchestrator(unittest.TestCase):
    def _script(self, secs):
        return {
            "title": "T", "central_thesis": "th", "target_duration_sec": 60, "total_word_count": 100,
            "script": [{"section": s, "voiceover_text": s, "scenes_to_use": []} for s in secs],
        }

    def test_run_series_analyze_merges_and_caches(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d) / "series"
            videos = []
            for n in (1, 2, 3):
                v = Path(d) / f"e{n}.mp4"
                v.write_bytes(b"d")
                videos.append(str(v))

            bp_calls, s2_calls = [], []

            def fake_s1(self_, video_path, **kw):
                bp_calls.append(str(video_path))
                return _bp([9, 8])

            def fake_s2(self_, video_path, blueprint, acts_config=None, custom_prompt=None, **kw):
                s2_calls.append((str(video_path), acts_config, custom_prompt, blueprint["movie_title"]))
                data = self._script(["hook", "story", "review", "outro"])
                (self_.workspace_root / "review_script.json").write_text(json.dumps(data), encoding="utf-8")
                (self_.workspace_root / "scenes_meta.json").write_text("[]", encoding="utf-8")
                return data

            o = orch_mod.MovieReviewOrchestrator(root)
            with patch.object(orch_mod.MovieReviewOrchestrator, "run_stage1_blueprint", fake_s1), \
                 patch.object(orch_mod.MovieReviewOrchestrator, "run_stage2_scenes_and_script", fake_s2):
                merged = o.run_series_analyze(videos, "Bộ Phim Hay")
                self.assertEqual(len(bp_calls), 3)
                self.assertEqual(len(s2_calls), 3)
                # vai trò: đầu có hook, giữa chỉ story, cuối có review+outro
                self.assertTrue(s2_calls[0][1]["hook"] and not s2_calls[0][1]["outro"])
                self.assertFalse(s2_calls[1][1]["hook"] or s2_calls[1][1]["outro"])
                self.assertTrue(s2_calls[2][1]["outro"] and not s2_calls[2][1]["hook"])
                self.assertIn("TẬP 2/3", s2_calls[1][2])
                self.assertEqual(s2_calls[0][3], "Bộ Phim Hay")

                self.assertEqual(
                    [(i["episode"], i["section"]) for i in merged["script"]],
                    [(1, "hook"), (1, "story"), (2, "story"), (3, "story"), (3, "review"), (3, "outro")],
                )
                self.assertTrue((root / "ep01" / "blueprint.json").is_file())
                self.assertTrue((root / "ep03" / "series_meta.json").is_file())
                self.assertTrue((root / "review_script.json").is_file())
                self.assertTrue((root / "scenes_meta.json").is_file())
                root_bp = json.loads((root / "blueprint.json").read_text(encoding="utf-8"))
                self.assertEqual(root_bp["episode_count"], 3)
                meta = json.loads((root / "metadata.json").read_text(encoding="utf-8"))
                self.assertIn("3 Tập", meta["title"])

                # Chạy lại cùng tham số: tái sử dụng cache từng tập (0 lần gọi AI mới)
                o.run_series_analyze(videos, "Bộ Phim Hay")
                self.assertEqual(len(bp_calls), 3)
                self.assertEqual(len(s2_calls), 3)

                # Đổi prompt người dùng -> invalidate cache blueprint + kịch bản
                o.run_series_analyze(videos, "Bộ Phim Hay", custom_prompt="hài hước")
                self.assertEqual(len(bp_calls), 6)
                self.assertEqual(len(s2_calls), 6)

                # from_step mr03: giữ blueprint, viết lại kịch bản
                o.run_series_analyze(videos, "Bộ Phim Hay", custom_prompt="hài hước", from_step="mr03_script_gen")
                self.assertEqual(len(bp_calls), 6)
                self.assertEqual(len(s2_calls), 9)

    def test_run_series_analyze_missing_episode_raises(self):
        with tempfile.TemporaryDirectory() as d:
            o = orch_mod.MovieReviewOrchestrator(Path(d) / "s")
            with self.assertRaises(FileNotFoundError):
                o.run_series_analyze([str(Path(d) / "nope.mp4")], "B")

    def test_run_series_render_passes_sources(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d) / "s"
            v1, v2 = Path(d) / "a.mp4", Path(d) / "b.mp4"
            v1.write_bytes(b"d")
            v2.write_bytes(b"d")
            o = orch_mod.MovieReviewOrchestrator(root)
            with patch.object(orch_mod.MovieReviewOrchestrator, "run_stage3_and_4_render", return_value=Path("o.mp4")) as m:
                o.run_series_render([str(v1), str(v2)], {"script": []}, Path(d) / "o.mp4")
            kw = m.call_args.kwargs
            self.assertEqual(set(kw["sources"].keys()), {1, 2})
            self.assertEqual(kw["sources"][2]["video_path"], v2.resolve())
            self.assertEqual(kw["video_path"], v1.resolve())


class TestMovieReviewCLI(unittest.TestCase):
    def test_discover_episodes_natural_sorting(self):
        with tempfile.TemporaryDirectory() as d:
            dir_path = Path(d)
            # Create files out of order
            (dir_path / "ep10.mp4").write_bytes(b"10")
            (dir_path / "ep1.mp4").write_bytes(b"1")
            (dir_path / "ep2.mp4").write_bytes(b"2")
            (dir_path / ".hidden.mp4").write_bytes(b"hidden")
            (dir_path / "ep2_review_16x9.mp4").write_bytes(b"review")
            (dir_path / "notes.txt").write_text("text")

            found = sr.discover_episodes_in_dir(dir_path)
            self.assertEqual(len(found), 3)
            self.assertTrue(found[0].endswith("ep1.mp4"))
            self.assertTrue(found[1].endswith("ep2.mp4"))
            self.assertTrue(found[2].endswith("ep10.mp4"))

    def test_cli_parser_aliases_and_flags(self):
        parser = orch_mod.build_arg_parser()

        # Test single movie with aliases
        args1 = parser.parse_args([
            "-p", "film-robot",
            "-i", "movie.mp4",
            "--aspect-ratio", "9:16",
            "--target-duration", "420",
            "--workers", "8",
            "--translator-type", "ollama",
            "--target-lang", "en",
        ])
        self.assertEqual(args1.project, "film-robot")
        self.assertEqual(args1.video, "movie.mp4")
        self.assertEqual(args1.ratio, "9:16")
        self.assertEqual(args1.duration, 420)
        self.assertEqual(args1.num_workers, 8)
        self.assertEqual(args1.translator_type, "ollama")
        self.assertEqual(args1.lang, "en")

        # Test multi-episode series with --episodes
        args2 = parser.parse_args([
            "--episodes", "ep1.mp4", "ep2.mp4", "ep3.mp4",
            "--series-name", "Hội Pháp Sư",
            "--num-workers", "6",
            "--translator", "gemini",
            "-m", "gemini-2.5-flash",
            "--ratio", "16:9",
        ])
        self.assertEqual(args2.episodes, ["ep1.mp4", "ep2.mp4", "ep3.mp4"])
        self.assertEqual(args2.series_name, "Hội Pháp Sư")
        self.assertEqual(args2.num_workers, 6)
        self.assertEqual(args2.translator_type, "gemini")
        self.assertEqual(args2.model, "gemini-2.5-flash")
        self.assertEqual(args2.ratio, "16:9")

        # Test series with --series-dir
        args3 = parser.parse_args([
            "--series-dir", "/path/to/episodes",
            "--action", "analyze",
            "--from-step", "mr03_script_gen",
        ])
        self.assertEqual(args3.series_dir, "/path/to/episodes")
        self.assertEqual(args3.action, "analyze")
        self.assertEqual(args3.from_step, "mr03_script_gen")


if __name__ == "__main__":
    unittest.main()
