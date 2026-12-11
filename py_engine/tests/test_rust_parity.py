import hashlib
import http.server
import json
import os
import re
import subprocess
import tempfile
import threading
import unittest
import wave
from pathlib import Path
from unittest.mock import patch

import numpy as np

import engine.features.downloader.download as dl_mod
import engine.features.long_video.smart_splitter as splitter_mod
import engine.features.movie_review.stream_resolver as stream_mod
import engine.pipeline.plugins.ocr.apple_vision as av_mod
import engine.pipeline.plugins.ocr.rapid_ocr as rocr_mod
import engine.pipeline.steps.s03_subtitle_detect as s03_mod
import engine.pipeline.steps.s08c_timing as s08c_mod
import engine.pipeline.steps.s09_subtitle_gen as s09_mod
import engine.shared.audio_vad as vad_mod
from engine.core.job_state import JobState
from engine.features.downloader.download import VideoLink, download_one, load_and_deduplicate, parse_url
from engine.features.long_video.smart_splitter import SmartSplitter
from engine.features.movie_review.stream_resolver import _parse_raw_subtitle_to_timestamped_text
from engine.pipeline.steps.s03_subtitle_detect import StepSubtitleDetect
from engine.pipeline.steps.s08c_timing import StepSubtitleTiming
from engine.pipeline.steps.s09_subtitle_gen import StepSubtitleGen
from engine.shared.audio_vad import AudioVAD

import sub_video_rust


EXPECTED_EXPORTS = [
    "refine_timestamps",
    "find_peak_voice_window",
    "detect_voice_vad_pause_pcm",
    "optimize_subtitle_timing",
    "format_srt_time",
    "format_ass_time",
    "build_srt_content",
    "make_box_path",
    "build_ass_content",
    "compute_frame_diff_mae",
    "compute_frame_diff_mae_array",
    "accumulate_row_activity",
    "detect_subtitle_band",
    "parse_douyin_url",
    "deduplicate_urls",
    "probe_range_support",
    "download_file_parallel",
    "parse_subtitle_to_timestamped_lines",
]


def _write_pcm16_wav(path: Path, samples: np.ndarray, sr: int = 16000) -> None:
    pcm = np.clip(samples * 32767.0, -32768, 32767).astype(np.int16)
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(sr)
        wf.writeframes(pcm.tobytes())


class TestRustModuleAndFallbackToggle(unittest.TestCase):
    def test_all_18_exports_present_and_disable_env_toggle_works(self):
        for name in EXPECTED_EXPORTS:
            self.assertTrue(hasattr(sub_video_rust, name), f"Missing PyO3 export: {name}")

        modules_with_getter = [
            vad_mod,
            splitter_mod,
            s08c_mod,
            s09_mod,
            s03_mod,
            av_mod,
            rocr_mod,
            dl_mod,
            stream_mod,
        ]
        with patch.dict(os.environ, {}, clear=False):
            os.environ.pop("SUBVIDEO_DISABLE_RUST", None)
            for mod in modules_with_getter:
                self.assertIsNotNone(mod._get_rust_core(), f"{mod.__name__} should load sub_video_rust")

        with patch.dict(os.environ, {"SUBVIDEO_DISABLE_RUST": "1"}):
            for mod in modules_with_getter:
                self.assertIsNone(mod._get_rust_core(), f"{mod.__name__} must fall back when SUBVIDEO_DISABLE_RUST=1")


class TestRustVADParity(unittest.TestCase):
    def test_refine_timestamps_and_peak_window_parity_within_1ms(self):
        sr = 16000
        dur_sec = 32.0
        rng = np.random.default_rng(42)
        audio = rng.normal(0.0, 0.002, int(sr * dur_sec)).astype(np.float32)

        # Speech bursts: [1.10..2.30], [4.45..5.20], [18.0..26.0] (loudest peak window)
        t_burst1 = np.linspace(0, 1.2, int(sr * 1.2), endpoint=False)
        audio[int(1.10 * sr) : int(2.30 * sr)] += 0.25 * np.sin(2 * np.pi * 220 * t_burst1)

        t_burst2 = np.linspace(0, 0.75, int(sr * 0.75), endpoint=False)
        audio[int(4.45 * sr) : int(5.20 * sr)] += 0.22 * np.sin(2 * np.pi * 260 * t_burst2)

        t_peak = np.linspace(0, 6.0, int(sr * 6.0), endpoint=False)
        audio[int(18.0 * sr) : int(24.0 * sr)] += 0.65 * np.sin(2 * np.pi * 310 * t_peak)

        with tempfile.TemporaryDirectory() as tmpdir:
            wav_path = Path(tmpdir) / "vad_test.wav"
            _write_pcm16_wav(wav_path, audio, sr=sr)

            segments = [
                {"id": 1, "speaker": "A", "start": 1.30, "end": 2.80, "text": "Hello one"},
                {"id": 2, "speaker": "B", "start": 4.20, "end": 5.30, "text": "Hello two"},
                {"id": 3, "speaker": "A", "start": 18.20, "end": 20.10, "text": "Peak burst"},
            ]

            with patch.dict(os.environ, {}, clear=False):
                os.environ.pop("SUBVIDEO_DISABLE_RUST", None)
                rust_refined = AudioVAD.refine_timestamps(wav_path, segments)
                rust_peak = AudioVAD.find_peak_voice_window(wav_path, window_sec=6.0, hop_sec=1.0)

            with patch.dict(os.environ, {"SUBVIDEO_DISABLE_RUST": "1"}):
                py_refined = AudioVAD.refine_timestamps(wav_path, segments)
                py_peak = AudioVAD.find_peak_voice_window(wav_path, window_sec=6.0, hop_sec=1.0)

        self.assertEqual(len(rust_refined), len(py_refined))
        for r_seg, p_seg in zip(rust_refined, py_refined):
            self.assertEqual(r_seg["id"], p_seg["id"])
            self.assertEqual(r_seg["speaker"], p_seg["speaker"])
            self.assertEqual(r_seg["text"], p_seg["text"])
            self.assertLessEqual(abs(r_seg["start"] - p_seg["start"]), 0.001)
            self.assertLessEqual(abs(r_seg["end"] - p_seg["end"]), 0.001)

        self.assertLessEqual(abs(rust_peak[0] - py_peak[0]), 0.001)
        self.assertLessEqual(abs(rust_peak[1] - py_peak[1]), 0.001)
        self.assertLessEqual(abs(rust_peak[2] - py_peak[2]), 0.2)

    def test_smart_splitter_vad_pause_parity_within_1ms(self):
        sr = 16000
        dur_sec = 25.0
        rng = np.random.default_rng(7)
        audio = rng.normal(0.0, 0.001, int(sr * dur_sec)).astype(np.float32)

        # Speech everywhere except a clear valley around [11.5s, 13.0s]
        t_all = np.linspace(0, dur_sec, int(sr * dur_sec), endpoint=False)
        speech = (0.30 * np.sin(2 * np.pi * 240 * t_all)).astype(np.float32)
        speech[int(11.5 * sr) : int(13.0 * sr)] = 0.0
        audio += speech

        with tempfile.TemporaryDirectory() as tmpdir:
            wav_path = Path(tmpdir) / "splitter_vad.wav"
            _write_pcm16_wav(wav_path, audio, sr=sr)

            with patch.dict(os.environ, {}, clear=False):
                os.environ.pop("SUBVIDEO_DISABLE_RUST", None)
                rust_pause = SmartSplitter.detect_voice_vad_pause(wav_path, 0.0, 25.0, 12.0)

            with patch.dict(os.environ, {"SUBVIDEO_DISABLE_RUST": "1"}):
                py_pause = SmartSplitter.detect_voice_vad_pause(wav_path, 0.0, 25.0, 12.0)

        self.assertIsNotNone(rust_pause)
        self.assertIsNotNone(py_pause)
        self.assertLessEqual(abs(rust_pause - py_pause), 0.001)


class TestRustSubtitleParity(unittest.TestCase):
    def test_timing_formatters_and_box_path_parity(self):
        step_timing = StepSubtitleTiming()
        step_gen = StepSubtitleGen()

        segments = [
            {"id": 0, "start": 0.50, "end": 1.20, "text": "Ngan", "translated_text": "Cau mot rat ngan", "text_secondary": "Short one"},
            {"id": 1, "start": 3.00, "end": 3.40, "text": "Hai", "translated_text": "Cau hai dai hon mot chut de kiem tra", "text_secondary": "A bit longer line"},
            {"id": 2, "start": 5.20, "end": 5.90, "text": "Ba", "translated_text": "Cau cuoi cung", "text_secondary": "Final line"},
        ]

        with patch.dict(os.environ, {}, clear=False):
            os.environ.pop("SUBVIDEO_DISABLE_RUST", None)
            rust_opt = step_timing._optimize(segments, char_rate=0.07, safety_margin=0.15, fill_gap=True, max_gap_fill=0.8)
            rust_srt_t = [step_gen._format_srt_time(t) for t in (0.0, 1.234, 65.999, 3661.5)]
            rust_ass_t = [step_gen._format_ass_time(t) for t in (0.0, 1.234, 65.999, 3661.5)]
            rust_box = [sub_video_rust.make_box_path(w, h, r) for w, h, r in [(200, 60, 0), (200, 60, 8), (30, 12, 20)]]

        with patch.dict(os.environ, {"SUBVIDEO_DISABLE_RUST": "1"}):
            py_opt = step_timing._optimize(segments, char_rate=0.07, safety_margin=0.15, fill_gap=True, max_gap_fill=0.8)
            py_srt_t = [step_gen._format_srt_time(t) for t in (0.0, 1.234, 65.999, 3661.5)]
            py_ass_t = [step_gen._format_ass_time(t) for t in (0.0, 1.234, 65.999, 3661.5)]
            py_box = [StepSubtitleGen._make_box_path(w, h, r) for w, h, r in [(200, 60, 0), (200, 60, 8), (30, 12, 20)]]

        for r_s, p_s in zip(rust_opt, py_opt):
            self.assertEqual(r_s["id"], p_s["id"])
            self.assertLessEqual(abs(r_s["start"] - p_s["start"]), 0.001)
            self.assertLessEqual(abs(r_s["end"] - p_s["end"]), 0.001)

        self.assertEqual(rust_srt_t, py_srt_t)
        self.assertEqual(rust_ass_t, py_ass_t)
        self.assertEqual(rust_box, py_box)

    def test_srt_and_ass_generation_cases_a_b1_b2_b3_c_parity(self):
        segments = [
            {"start": 0.5, "end": 2.0, "text_vi": "Xin chao cac ban", "text_secondary": "Hello everyone"},
            {"start": 2.4, "end": 4.2, "text_vi": "Dong thu hai\nCo xuong dong", "text_secondary": "Second line"},
        ]

        cases = [
            (
                "Case A independent secondary",
                {
                    "show_subtitle": True,
                    "subtitle_show_primary": True,
                    "subtitle_secondary_show": True,
                    "subtitle_order": "primary_top",
                    "subtitle_secondary_region": [0.05, 0.05, 0.15, 0.95],
                    "inpaint": "box_color",
                    "inpaint_show_box": True,
                    "inpaint_region": [0.78, 0.05, 0.92, 0.95],
                },
            ),
            (
                "Case B1 manual box bilingual split",
                {
                    "show_subtitle": True,
                    "subtitle_show_primary": True,
                    "subtitle_secondary_show": True,
                    "subtitle_order": "secondary_top",
                    "subtitle_box_split": True,
                    "inpaint": "box_color",
                    "inpaint_show_box": True,
                    "inpaint_region": [0.76, 0.05, 0.92, 0.95],
                },
            ),
            (
                "Case B1 manual box bilingual merged",
                {
                    "show_subtitle": True,
                    "subtitle_show_primary": True,
                    "subtitle_secondary_show": True,
                    "subtitle_order": "primary_top",
                    "subtitle_box_split": False,
                    "inpaint": "box_color",
                    "inpaint_show_box": True,
                    "inpaint_region": [0.76, 0.05, 0.92, 0.95],
                },
            ),
            (
                "Case B2 manual box single language",
                {
                    "show_subtitle": True,
                    "subtitle_show_primary": True,
                    "subtitle_secondary_show": False,
                    "inpaint": "box_color",
                    "inpaint_show_box": True,
                    "inpaint_region": [0.78, 0.05, 0.92, 0.95],
                },
            ),
            (
                "Case B3 auto-detect dynamic box",
                {
                    "show_subtitle": True,
                    "subtitle_show_primary": True,
                    "subtitle_secondary_show": True,
                    "subtitle_box_split": True,
                    "inpaint": "box_color",
                    "inpaint_show_box": True,
                },
            ),
            (
                "Case C non-box outline ASS",
                {
                    "show_subtitle": True,
                    "subtitle_show_primary": True,
                    "subtitle_secondary_show": True,
                    "inpaint": "ffmpeg_blur",
                    "inpaint_show_box": True,
                    "inpaint_region": [0.78, 0.05, 0.92, 0.95],
                },
            ),
        ]

        with tempfile.TemporaryDirectory() as tmpdir:
            for idx, (label, cfg) in enumerate(cases):
                ws_r = Path(tmpdir) / f"case_{idx}_rust"
                ws_p = Path(tmpdir) / f"case_{idx}_py"
                for ws in (ws_r, ws_p):
                    ws.mkdir(parents=True, exist_ok=True)
                    (ws / "s08c_timing.json").write_text(json.dumps(segments), encoding="utf-8")

                job_r = JobState(workspace=ws_r, job_id="job_r", input_video="v.mp4")
                job_p = JobState(workspace=ws_p, job_id="job_p", input_video="v.mp4")
                for jb, ws in ((job_r, ws_r), (job_p, ws_p)):
                    jb.set_step_status("s01_probe", "done", output={"width": 1280, "height": 720, "duration": 5.0})
                    jb.set_step_status("s03_subtitle_detect", "done", output={"mode": "burnin", "burnin_region": [0.78, 0.05, 0.92, 0.95]})
                    jb.set_step_status("s08_translation", "done", output={"translation_file": str(ws / "s08c_timing.json")})
                    jb.set_step_status("s08c_timing", "done", output={"timing_file": str(ws / "s08c_timing.json")})

                with patch.dict(os.environ, {}, clear=False):
                    os.environ.pop("SUBVIDEO_DISABLE_RUST", None)
                    out_r = StepSubtitleGen().run(job_r.job_dir, cfg, job_r)

                with patch.dict(os.environ, {"SUBVIDEO_DISABLE_RUST": "1"}):
                    out_p = StepSubtitleGen().run(job_p.job_dir, cfg, job_p)

                self.assertEqual(
                    Path(out_r["srt_file"]).read_text(encoding="utf-8"),
                    Path(out_p["srt_file"]).read_text(encoding="utf-8"),
                    msg=f"SRT mismatch on {label}",
                )
                self.assertEqual(
                    Path(out_r["ass_file"]).read_text(encoding="utf-8"),
                    Path(out_p["ass_file"]).read_text(encoding="utf-8"),
                    msg=f"ASS mismatch on {label}",
                )


class TestRustFrameDiffParity(unittest.TestCase):
    def test_mae_contiguous_strided_and_ocr_helpers_parity(self):
        rng = np.random.default_rng(123)
        full_a = rng.integers(0, 256, size=(120, 160), dtype=np.uint8)
        full_b = rng.integers(0, 256, size=(120, 160), dtype=np.uint8)

        # Strided slices (non-contiguous memory layout)
        strided_a = full_a[10:110:2, 10:150:2]
        strided_b = full_b[10:110:2, 10:150:2]
        self.assertFalse(strided_a.flags["C_CONTIGUOUS"])

        py_contig = float(np.mean(np.abs(full_a.astype(np.float32) - full_b.astype(np.float32))))
        rust_bytes = sub_video_rust.compute_frame_diff_mae(full_a.tobytes(), full_b.tobytes(), 160, 120)
        rust_arr = sub_video_rust.compute_frame_diff_mae_array(full_a, full_b)
        self.assertLessEqual(abs(rust_bytes - py_contig), 1e-4)
        self.assertLessEqual(abs(rust_arr - py_contig), 1e-4)

        py_strided = float(np.mean(np.abs(strided_a.astype(np.float32) - strided_b.astype(np.float32))))
        rust_strided = sub_video_rust.compute_frame_diff_mae_array(strided_a, strided_b)
        self.assertLessEqual(abs(rust_strided - py_strided), 1e-4)

        for helper in (av_mod._compute_frame_diff_mae, rocr_mod._compute_frame_diff_mae):
            with patch.dict(os.environ, {}, clear=False):
                os.environ.pop("SUBVIDEO_DISABLE_RUST", None)
                val_r = helper(full_a, full_b)
            with patch.dict(os.environ, {"SUBVIDEO_DISABLE_RUST": "1"}):
                val_p = helper(full_a, full_b)
            self.assertLessEqual(abs(val_r - val_p), 1e-4)

    def test_ocr_helpers_fallback_to_4arg_compute_frame_diff_mae_when_array_hidden(self):
        from types import SimpleNamespace
        from unittest.mock import MagicMock

        rng = np.random.default_rng(77)
        a = rng.integers(0, 256, size=(90, 120), dtype=np.uint8)
        b = rng.integers(0, 256, size=(90, 120), dtype=np.uint8)
        expected = float(np.mean(np.abs(a.astype(np.float32) - b.astype(np.float32))))

        for mod in (av_mod, rocr_mod):
            spy_bytes = MagicMock(wraps=sub_video_rust.compute_frame_diff_mae)
            proxy_rust = SimpleNamespace(compute_frame_diff_mae=spy_bytes)
            with patch.object(mod, "_get_rust_core", return_value=proxy_rust):
                val = mod._compute_frame_diff_mae(a, b)
            self.assertEqual(spy_bytes.call_count, 1)
            call_args = spy_bytes.call_args[0]
            self.assertEqual(len(call_args), 4)
            self.assertEqual(call_args[2], 120)
            self.assertEqual(call_args[3], 90)
            self.assertLessEqual(abs(val - expected), 1e-4)

    def test_accumulate_row_activity_and_detect_subtitle_band_parity(self):
        w, h = 160, 120
        frames = []
        for i in range(15):
            f = np.full((h, w), 20, dtype=np.uint8)
            # Alternating subtitle band in y=[92..106] (~0.77..0.88)
            if i % 2 == 0:
                f[92:106, 20:140] = 240
            frames.append(f)

        heat_py = np.zeros((h, w), dtype=np.float32)
        for i in range(1, len(frames)):
            heat_py += np.abs(frames[i].astype(np.float32) - frames[i - 1].astype(np.float32))
        row_py = heat_py.sum(axis=1)

        row_rust = np.asarray(sub_video_rust.accumulate_row_activity(frames, w, h), dtype=np.float32)
        self.assertLessEqual(float(np.max(np.abs(row_rust - row_py))), 1e-3)

        band_rust = sub_video_rust.detect_subtitle_band(row_rust.tolist(), h, 0.02)
        self.assertIsNotNone(band_rust)
        self.assertGreaterEqual(band_rust[0], 0.70)
        self.assertLessEqual(band_rust[2], 0.95)

    def test_s03_framediff_step_parity_on_synthetic_video(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            mp4 = Path(tmpdir) / "sub_band.mp4"
            # Alternating white bar in bottom region so framediff isolates the subtitle band
            subprocess.run(
                [
                    "ffmpeg", "-y",
                    "-f", "lavfi", "-i", "color=c=black:s=320x240:r=15:d=6",
                    "-vf", "drawbox=x=32:y=185:w=256:h=26:color=white:t=fill:enable='lt(mod(n\\,2),1)'",
                    "-c:v", "libx264", "-preset", "ultrafast", "-pix_fmt", "yuv420p",
                    str(mp4),
                ],
                capture_output=True,
                check=True,
            )

            detector = StepSubtitleDetect()
            with patch.dict(os.environ, {}, clear=False):
                os.environ.pop("SUBVIDEO_DISABLE_RUST", None)
                band_r = detector._detect_burnin_framediff_multi_window(mp4, 6.0, 6.0, 240, 320)
            with patch.dict(os.environ, {"SUBVIDEO_DISABLE_RUST": "1"}):
                band_p = detector._detect_burnin_framediff_multi_window(mp4, 6.0, 6.0, 240, 320)

            self.assertIsNotNone(band_r)
            self.assertIsNotNone(band_p)
            for rv, pv in zip(band_r, band_p):
                self.assertLessEqual(abs(rv - pv), 0.001)


class TestRustDownloaderAndSubtitleParserParity(unittest.TestCase):
    def test_parse_douyin_url_and_deduplicate_urls_parity(self):
        urls = [
            "https://v5-dy.example.com/abcdef1234567890abcdef1234567890/6a8158b3/video/tos/?br=1200",
            "https://v5-dy.example.com/abcdef1234567890abcdef1234567890/6a8158b3/video/tos/?br=2500",
            "https://www.douyin.com/video/7390000000000000000?br=1800",
            "https://cdn.example.com/11112222333344445555666677778888/file.mp4?l=202608161125130001&br=900",
            "https://cdn.example.com/99998888777766665555444433332222/file.mp4?dy_q=1750000000&br=1500",
            "not-a-valid-url",
        ]

        with tempfile.TemporaryDirectory() as tmpdir:
            txt = Path(tmpdir) / "links.txt"
            txt.write_text("\n".join(urls) + "\n", encoding="utf-8")

            with patch.dict(os.environ, {}, clear=False):
                os.environ.pop("SUBVIDEO_DISABLE_RUST", None)
                parsed_r = [parse_url(u) for u in urls]
                uniq_r, rep_r = load_and_deduplicate(txt)

            with patch.dict(os.environ, {"SUBVIDEO_DISABLE_RUST": "1"}):
                parsed_p = [parse_url(u) for u in urls]
                uniq_p, rep_p = load_and_deduplicate(txt)

        self.assertEqual(parsed_r, parsed_p)
        self.assertEqual(uniq_r, uniq_p)
        self.assertEqual(rep_r["total_raw"], rep_p["total_raw"])
        self.assertEqual(rep_r["skipped_parse"], rep_p["skipped_parse"])
        self.assertEqual(rep_r["duplicates_removed"], rep_p["duplicates_removed"])
        self.assertEqual(rep_r["unique_to_download"], rep_p["unique_to_download"])

    def test_parse_subtitle_to_timestamped_lines_parity(self):
        json3_raw = json.dumps({
            "events": [
                {"tStartMs": 1200, "dDurationMs": 2300, "segs": [{"utf8": "Hello "}, {"utf8": "world\n"}]},
                {"tStartMs": 4000, "dDurationMs": 1500, "segs": [{"utf8": "Second line"}]},
            ]
        })
        vtt_raw = (
            "WEBVTT\n\n"
            "00:00:01.200 --> 00:00:03.500\n"
            "<c>Hello</c> world\n\n"
            "00:00:04.000 --> 00:00:05.500\n"
            "Second line\n"
        )
        srt_raw = (
            "1\n"
            "00:00:01,200 --> 00:00:03,500\n"
            "<i>Hello</i> world\n\n"
            "2\n"
            "00:00:04,000 --> 00:00:05,500\n"
            "Second line\n"
        )

        for raw, ext in ((json3_raw, "json3"), (vtt_raw, "vtt"), (srt_raw, "srt")):
            with patch.dict(os.environ, {}, clear=False):
                os.environ.pop("SUBVIDEO_DISABLE_RUST", None)
                lines_r = _parse_raw_subtitle_to_timestamped_text(raw, ext)
            with patch.dict(os.environ, {"SUBVIDEO_DISABLE_RUST": "1"}):
                lines_p = _parse_raw_subtitle_to_timestamped_text(raw, ext)
            self.assertEqual(lines_r, lines_p, msg=f"Subtitle parse mismatch for ext={ext}")

    def test_range_probe_parallel_download_206_200_and_html_expiry(self):
        payload = (b"SubVideoRangePayload-" * 130000)[: 2 * 1024 * 1024 + 12345]  # >2 MiB

        class RangeHandler(http.server.BaseHTTPRequestHandler):
            def log_message(self, format, *args):
                pass

            def do_HEAD(self):
                if self.path == "/range.mp4":
                    self.send_response(200)
                    self.send_header("Content-Type", "video/mp4")
                    self.send_header("Accept-Ranges", "bytes")
                    self.send_header("Content-Length", str(len(payload)))
                    self.end_headers()
                elif self.path == "/no_range.mp4":
                    self.send_response(200)
                    self.send_header("Content-Type", "video/mp4")
                    self.send_header("Content-Length", str(len(payload)))
                    self.end_headers()
                elif self.path == "/expired.mp4":
                    self.send_response(200)
                    self.send_header("Content-Type", "text/html; charset=utf-8")
                    self.send_header("Content-Length", "42")
                    self.end_headers()
                else:
                    self.send_response(404)
                    self.end_headers()

            def do_GET(self):
                if self.path == "/range.mp4":
                    rng_hdr = self.headers.get("Range")
                    if rng_hdr and rng_hdr.startswith("bytes="):
                        spec = rng_hdr[len("bytes=") :].strip()
                        start_s, end_s = spec.split("-", 1)
                        start = int(start_s) if start_s else 0
                        end = int(end_s) if end_s else len(payload) - 1
                        end = min(end, len(payload) - 1)
                        chunk = payload[start : end + 1]
                        self.send_response(206)
                        self.send_header("Content-Type", "video/mp4")
                        self.send_header("Accept-Ranges", "bytes")
                        self.send_header("Content-Range", f"bytes {start}-{end}/{len(payload)}")
                        self.send_header("Content-Length", str(len(chunk)))
                        self.end_headers()
                        self.wfile.write(chunk)
                        return
                    self.send_response(200)
                    self.send_header("Content-Type", "video/mp4")
                    self.send_header("Accept-Ranges", "bytes")
                    self.send_header("Content-Length", str(len(payload)))
                    self.end_headers()
                    self.wfile.write(payload)
                elif self.path == "/no_range.mp4":
                    self.send_response(200)
                    self.send_header("Content-Type", "video/mp4")
                    self.send_header("Content-Length", str(len(payload)))
                    self.end_headers()
                    self.wfile.write(payload)
                elif self.path == "/expired.mp4":
                    body = b"<html><body>Link expired</body></html>"
                    self.send_response(200)
                    self.send_header("Content-Type", "text/html; charset=utf-8")
                    self.send_header("Content-Length", str(len(body)))
                    self.end_headers()
                    self.wfile.write(body)
                else:
                    self.send_response(404)
                    self.end_headers()

        httpd = http.server.ThreadingHTTPServer(("127.0.0.1", 0), RangeHandler)
        port = httpd.server_address[1]
        t = threading.Thread(target=httpd.serve_forever, daemon=True)
        t.start()
        try:
            url_206 = f"http://127.0.0.1:{port}/range.mp4"
            url_200 = f"http://127.0.0.1:{port}/no_range.mp4"
            url_html = f"http://127.0.0.1:{port}/expired.mp4"

            probe_206 = sub_video_rust.probe_range_support(url_206)
            self.assertTrue(probe_206["success"])
            self.assertTrue(probe_206["accept_ranges"])
            self.assertEqual(probe_206["content_length"], len(payload))

            probe_200 = sub_video_rust.probe_range_support(url_200)
            self.assertTrue(probe_200["success"])
            self.assertFalse(probe_200["accept_ranges"])

            with tempfile.TemporaryDirectory() as tmpdir:
                tmp = Path(tmpdir)
                out_206_rust = tmp / "out_206_rust.mp4"
                out_206_py = tmp / "out_206_py.mp4"
                out_200_rust = tmp / "out_200_rust.mp4"
                out_html_rust = tmp / "out_html_rust.mp4"
                out_html_py = tmp / "out_html_py.mp4"

                dl_206_r = sub_video_rust.download_file_parallel(url_206, str(out_206_rust), concurrency=4, chunk_size=512 * 1024)
                self.assertTrue(dl_206_r["success"])
                self.assertGreater(dl_206_r["chunks_used"], 1)

                dl_200_r = sub_video_rust.download_file_parallel(url_200, str(out_200_rust), concurrency=4, chunk_size=512 * 1024)
                self.assertTrue(dl_200_r["success"])
                self.assertEqual(dl_200_r["chunks_used"], 1)

                link_206 = VideoLink(url_206, "h1", 1000, "20260816_120000", 1750000000, "r.mp4")
                link_html = VideoLink(url_html, "h2", 1000, "20260816_120000", 1750000000, "e.mp4")

                with patch.dict(os.environ, {"SUBVIDEO_DISABLE_RUST": "1"}):
                    ok_py, _ = download_one(link_206, out_206_py)
                    ok_html_py, msg_html_py = download_one(link_html, out_html_py)

                with patch.dict(os.environ, {}, clear=False):
                    os.environ.pop("SUBVIDEO_DISABLE_RUST", None)
                    ok_html_r, msg_html_r = download_one(link_html, out_html_rust)

                self.assertTrue(ok_py)
                expected_sha = hashlib.sha256(payload).hexdigest()
                self.assertEqual(hashlib.sha256(out_206_rust.read_bytes()).hexdigest(), expected_sha)
                self.assertEqual(hashlib.sha256(out_200_rust.read_bytes()).hexdigest(), expected_sha)
                self.assertEqual(hashlib.sha256(out_206_py.read_bytes()).hexdigest(), expected_sha)

                self.assertFalse(ok_html_py)
                self.assertFalse(ok_html_r)
                self.assertIn("HTML", msg_html_py)
                self.assertIn("HTML", msg_html_r)

                # Regression: download_one with sub_video_rust active must succeed WITHOUT calling Python requests.get
                out_206_dl_one = tmp / "out_206_dl_one.mp4"
                with patch.dict(os.environ, {}, clear=False):
                    os.environ.pop("SUBVIDEO_DISABLE_RUST", None)
                    with patch(
                        "requests.sessions.Session.request",
                        side_effect=AssertionError("Python requests must not be called when sub_video_rust is active"),
                    ):
                        ok_dl1, _ = download_one(link_206, out_206_dl_one)
                self.assertTrue(ok_dl1)
                self.assertEqual(hashlib.sha256(out_206_dl_one.read_bytes()).hexdigest(), expected_sha)
        finally:
            httpd.shutdown()


if __name__ == "__main__":
    unittest.main()
