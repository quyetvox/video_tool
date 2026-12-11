import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

from engine.core.job_state import JobState
from engine.features.render import composite_render
from engine.pipeline.steps.s10_inpaint import StepInpaint
from engine.pipeline.steps.s11_subtitle_render import StepSubtitleRender
from engine.pipeline.steps.s14_encode import StepEncode
from engine.shared.ffmpeg_utils import FFmpegUtils


def _make_synthetic_av(mp4_path: Path, wav_path: Path, duration: float = 1.5, freq: int = 440) -> None:
    subprocess.run(
        [
            "ffmpeg", "-y",
            "-f", "lavfi", "-i", f"testsrc=size=640x360:rate=30:duration={duration}",
            "-f", "lavfi", "-i", f"sine=frequency={freq}:duration={duration}",
            "-c:v", "libx264", "-preset", "ultrafast", "-pix_fmt", "yuv420p",
            "-c:a", "aac", "-b:a", "128k",
            "-shortest",
            str(mp4_path),
        ],
        capture_output=True,
        check=True,
    )
    subprocess.run(
        [
            "ffmpeg", "-y",
            "-f", "lavfi", "-i", f"sine=frequency={freq}:duration={duration}",
            "-ar", "44100", "-ac", "2", "-c:a", "pcm_s16le",
            str(wav_path),
        ],
        capture_output=True,
        check=True,
    )


def _write_sample_ass(ass_path: Path) -> None:
    ass_path.write_text(
        "[Script Info]\n"
        "Title: Test\n"
        "ScriptType: v4.00+\n"
        "PlayResX: 640\n"
        "PlayResY: 360\n\n"
        "[V4+ Styles]\n"
        "Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding\n"
        "Style: Default,Arial,24,&H00FFFFFF,&H000000FF,&H00000000,&H80000000,0,0,0,0,100,100,0,0,1,2,0,2,20,20,20,1\n\n"
        "[Events]\n"
        "Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\n"
        "Dialogue: 0,0:00:00.00,0:00:01.20,Default,,0,0,0,,Xin chao Sub-Video\n",
        encoding="utf-8",
    )


class TestHardwareEncoderDetection(unittest.TestCase):
    def setUp(self):
        FFmpegUtils._hw_encoder_cache.clear()

    def tearDown(self):
        FFmpegUtils._hw_encoder_cache.clear()

    def test_get_hardware_h264_encoder_darwin(self):
        with patch.object(sys, "platform", "darwin"):
            self.assertEqual(FFmpegUtils.get_hardware_h264_encoder(), "h264_videotoolbox")

    def test_get_hardware_h264_encoder_win32_nvenc_present_and_absent(self):
        with patch.object(sys, "platform", "win32"):
            FFmpegUtils._hw_encoder_cache.clear()
            with patch(
                "engine.shared.ffmpeg_utils.subprocess.run",
                return_value=SimpleNamespace(returncode=0, stdout=" V..... h264_nvenc           NVIDIA NVENC H.264 encoder\n"),
            ):
                self.assertEqual(FFmpegUtils.get_hardware_h264_encoder(), "h264_nvenc")

            FFmpegUtils._hw_encoder_cache.clear()
            with patch(
                "engine.shared.ffmpeg_utils.subprocess.run",
                return_value=SimpleNamespace(returncode=0, stdout=" V..... libx264              libx264 H.264\n"),
            ):
                self.assertEqual(FFmpegUtils.get_hardware_h264_encoder(), "libx264")

    def test_get_hardware_h264_encoder_linux_nvenc_and_fallback(self):
        with patch.object(sys, "platform", "linux"):
            FFmpegUtils._hw_encoder_cache.clear()
            with patch(
                "engine.shared.ffmpeg_utils.subprocess.run",
                return_value=SimpleNamespace(returncode=0, stdout=" V..... h264_nvenc           NVIDIA NVENC\n"),
            ):
                self.assertEqual(FFmpegUtils.get_hardware_h264_encoder(), "h264_nvenc")

            FFmpegUtils._hw_encoder_cache.clear()
            with patch("engine.shared.ffmpeg_utils.subprocess.run", side_effect=OSError("ffmpeg missing")):
                self.assertEqual(FFmpegUtils.get_hardware_h264_encoder(), "libx264")


class TestOnePassPipelineAndComposite(unittest.TestCase):
    def test_one_pass_s10_s11_s14_and_selective_audio_copy_cache(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            src_video = tmp / "input_clip.mp4"
            audio_wav_1 = tmp / "mix_1.wav"
            audio_wav_2 = tmp / "mix_2.wav"
            _make_synthetic_av(src_video, audio_wav_1, duration=1.5, freq=440)
            subprocess.run(
                [
                    "ffmpeg", "-y",
                    "-f", "lavfi", "-i", "sine=frequency=880:duration=1.5",
                    "-ar", "44100", "-ac", "2", "-c:a", "pcm_s16le",
                    str(audio_wav_2),
                ],
                capture_output=True,
                check=True,
            )

            ws_root = tmp / "proj" / "workspace"
            out_dir = tmp / "proj" / "output"
            job = JobState(workspace=ws_root, job_id="job_1pass", input_video=str(src_video))

            demux_dir = job.job_dir / "demux"
            demux_dir.mkdir(parents=True, exist_ok=True)
            demux_video = demux_dir / "video_stream.mp4"
            subprocess.run(
                ["ffmpeg", "-y", "-i", str(src_video), "-an", "-c:v", "copy", str(demux_video)],
                capture_output=True,
                check=True,
            )

            ass_file = job.job_dir / "subtitles_vi.ass"
            _write_sample_ass(ass_file)
            seg_file = job.job_dir / "s08c_timing.json"
            seg_file.write_text(
                json.dumps([{"start": 0.0, "end": 1.2, "text": "Xin chao"}]),
                encoding="utf-8",
            )

            job.set_step_status("s01_probe", "done", output={"width": 640, "height": 360, "duration": 1.5, "fps": 30.0})
            job.set_step_status("s02_demux", "done", output={"video_stream": str(demux_video), "audio_stream": str(audio_wav_1)})
            job.set_step_status("s03_subtitle_detect", "done", output={"mode": "burnin", "burnin_region": [0.78, 0.10, 0.92, 0.90]})
            job.set_step_status("s09_subtitle_gen", "done", output={"ass_file": str(ass_file), "srt_file": str(ass_file)})
            job.set_step_status("s13_audio_mix", "done", output={"mixed_audio": str(audio_wav_1)})

            config = {
                "enable_one_pass_encode": True,
                "show_subtitle": True,
                "inpaint": {"show_box": True, "engine": "ffmpeg_blur", "region": [0.78, 0.10, 0.92, 0.90]},
                "watermark": {"enabled": True, "text": "@SubVideo", "opacity": 0.8, "blur_bg": False, "region": [0.02, 0.65, 0.08, 0.95]},
                "video_bitrate": "1.5M",
                "output_dir": str(out_dir),
                "output_suffix": "_vi",
            }

            # Ensure run-step standalone guard does not trigger under pytest argv
            with patch.object(sys, "argv", ["pytest"]):
                s10 = StepInpaint()
                s10_out = s10.run(job.job_dir, config, job)
                s10.mark_done(job.job_dir)
                job.set_step_status("s10_inpaint", "done", output=s10_out)

                self.assertTrue(s10_out["deferred_inpaint"])
                self.assertFalse((job.job_dir / "clean_video.mp4").exists())
                self.assertTrue((job.job_dir / "s10_inpaint_plan.json").exists())
                self.assertTrue(s10.can_skip(job.job_dir))

                s11 = StepSubtitleRender()
                s11_out = s11.run(job.job_dir, config, job)
                s11.mark_done(job.job_dir)
                job.set_step_status("s11_subtitle_render", "done", output=s11_out)

                self.assertTrue(s11_out["deferred_burn"])
                self.assertFalse((job.job_dir / "video_with_subtitles.mp4").exists())
                self.assertTrue((job.job_dir / "s11_render_plan.json").exists())
                self.assertTrue(s11.can_skip(job.job_dir))

                s14 = StepEncode()
                with patch.object(
                    FFmpegUtils,
                    "fused_render_and_encode",
                    wraps=FFmpegUtils.fused_render_and_encode,
                ) as spy_fused:
                    s14_out_1 = s14.run(job.job_dir, config, job)
                    s14.mark_done(job.job_dir)
                    job.set_step_status("s14_encode", "done", output=s14_out_1)
                    self.assertEqual(spy_fused.call_count, 1)

            final_1 = Path(s14_out_1["output_file"])
            self.assertTrue(FFmpegUtils.is_valid_video(final_1))
            probe_1 = FFmpegUtils.probe(final_1)
            stream_types_1 = {s.get("codec_type") for s in probe_1.get("streams", [])}
            self.assertEqual(stream_types_1, {"video", "audio"})
            self.assertTrue(s14_out_1.get("visual_fingerprint"))

            # Selective Step Caching: change only audio -> s14 must use -c:v copy (encode_final) and skip fused_render_and_encode
            job.set_step_status("s13_audio_mix", "done", output={"mixed_audio": str(audio_wav_2)})
            config_pass2 = dict(config)
            config_pass2["output_suffix"] = "_vi2"
            with patch.object(
                FFmpegUtils,
                "fused_render_and_encode",
                wraps=FFmpegUtils.fused_render_and_encode,
            ) as spy_fused_2, patch.object(
                FFmpegUtils,
                "encode_final",
                wraps=FFmpegUtils.encode_final,
            ) as spy_copy:
                s14_out_2 = s14.run(job.job_dir, config_pass2, job)
                self.assertEqual(spy_fused_2.call_count, 0)
                self.assertEqual(spy_copy.call_count, 1)

            final_2 = Path(s14_out_2["output_file"])
            self.assertTrue(FFmpegUtils.is_valid_video(final_2))
            self.assertEqual(s14_out_2["visual_fingerprint"], s14_out_1["visual_fingerprint"])

    def test_composite_render_one_pass_parity(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            src_video = tmp / "comp_src.mp4"
            dummy_wav = tmp / "comp_audio.wav"
            out_video = tmp / "comp_out.mp4"
            cfg_json = tmp / "comp_cfg.json"
            _make_synthetic_av(src_video, dummy_wav, duration=1.2, freq=523)

            comp_cfg = {
                "videoPath": str(src_video),
                "outputPath": str(out_video),
                "canvas": {"width": 640, "height": 360},
                "inpaint": {"enabled": True, "mode": "blur", "region": [0.78, 0.1, 0.92, 0.9], "blurRadius": 12},
                "subtitles": [{"start": 0.1, "end": 1.0, "text": "Composite parity"}],
                "subStyle": {"fontSize": 20, "fontColor": "#facc15", "posX": 50, "posY": 85},
                "audioClips": [],
                "mixState": {"origMuted": False, "origVolume": 100},
            }
            cfg_json.write_text(json.dumps(comp_cfg), encoding="utf-8")

            ok = composite_render.render_composite(str(cfg_json))
            self.assertTrue(ok)
            self.assertTrue(FFmpegUtils.is_valid_video(out_video))
            probe = FFmpegUtils.probe(out_video)
            stream_types = {s.get("codec_type") for s in probe.get("streams", [])}
            self.assertEqual(stream_types, {"video", "audio"})

    def test_standalone_run_step_flag_forces_materialized_s10_and_s11_without_cli_argv(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            src_video = tmp / "input_clip.mp4"
            audio_wav = tmp / "mix.wav"
            _make_synthetic_av(src_video, audio_wav, duration=1.5, freq=440)

            ws_root = tmp / "proj" / "workspace"
            job = JobState(workspace=ws_root, job_id="job_standalone", input_video=str(src_video))

            demux_dir = job.job_dir / "demux"
            demux_dir.mkdir(parents=True, exist_ok=True)
            demux_video = demux_dir / "video_stream.mp4"
            subprocess.run(
                ["ffmpeg", "-y", "-i", str(src_video), "-an", "-c:v", "copy", str(demux_video)],
                capture_output=True,
                check=True,
            )

            ass_file = job.job_dir / "subtitles_vi.ass"
            _write_sample_ass(ass_file)

            job.set_step_status("s01_probe", "done", output={"width": 640, "height": 360, "duration": 1.5, "fps": 30.0})
            job.set_step_status("s02_demux", "done", output={"video_stream": str(demux_video), "audio_stream": str(audio_wav)})
            job.set_step_status("s03_subtitle_detect", "done", output={"mode": "burnin", "burnin_region": [0.78, 0.10, 0.92, 0.90]})
            job.set_step_status("s09_subtitle_gen", "done", output={"ass_file": str(ass_file), "srt_file": str(ass_file)})

            config = {
                "enable_one_pass_encode": True,
                "_standalone_run_step": True,
                "show_subtitle": True,
                "inpaint": {"show_box": True, "engine": "ffmpeg_blur", "region": [0.78, 0.10, 0.92, 0.90]},
                "video_bitrate": "1.5M",
            }

            with patch.object(sys, "argv", ["pytest"]):
                s10 = StepInpaint()
                s10_out = s10.run(job.job_dir, config, job)
                s10.mark_done(job.job_dir)
                job.set_step_status("s10_inpaint", "done", output=s10_out)

                self.assertFalse(s10_out.get("deferred_inpaint"))
                self.assertTrue((job.job_dir / "clean_video.mp4").exists())
                self.assertTrue(FFmpegUtils.is_valid_video(job.job_dir / "clean_video.mp4"))
                self.assertFalse((job.job_dir / "s10_inpaint_plan.json").exists())

                s11 = StepSubtitleRender()
                s11_out = s11.run(job.job_dir, config, job)
                s11.mark_done(job.job_dir)
                job.set_step_status("s11_subtitle_render", "done", output=s11_out)

                self.assertFalse(s11_out.get("deferred_burn"))
                self.assertTrue((job.job_dir / "video_with_subtitles.mp4").exists())
                self.assertTrue(FFmpegUtils.is_valid_video(job.job_dir / "video_with_subtitles.mp4"))
                self.assertFalse((job.job_dir / "s11_render_plan.json").exists())

    def test_dual_track_foreground_failure_waits_for_background_before_exiting_active_scope(self):
        import threading
        import time
        from engine.core.job_state import is_job_active
        from engine.core.pipeline_runner import PipelineRunner
        from engine.core.step_base import StepBase
        from engine.shared.process_guardian import get_active_cancel_token

        with tempfile.TemporaryDirectory() as tmpdir:
            ws_root = Path(tmpdir) / "workspace"
            job = JobState(workspace=ws_root, job_id="job_dt_fail", input_video="v.mp4")

            bg_started = threading.Event()
            bg_finished = threading.Event()
            active_observations = []

            class _FastStep(StepBase):
                def __init__(self, sid, deps):
                    self.step_id = sid
                    self.depends_on = deps

                def run(self, workspace, config, job_state):
                    return {"ok": True}

            class _FailFgStep(StepBase):
                step_id = "s04_audio_separate"
                depends_on = ["s02_demux"]

                def run(self, workspace, config, job_state):
                    bg_started.wait(timeout=3.0)
                    time.sleep(0.05)
                    raise RuntimeError("Simulated foreground failure")

            class _SlowBgInpaintStep(StepBase):
                step_id = "s10_inpaint"
                depends_on = ["s02_demux", "s03_subtitle_detect"]

                def run(self, workspace, config, job_state):
                    bg_started.set()
                    try:
                        # Wait until foreground failure cancels bg_cancel_token, then perform cleanup
                        tok = get_active_cancel_token()
                        deadline = time.monotonic() + 3.0
                        while time.monotonic() < deadline:
                            active_observations.append(is_job_active(job_id=job.job_id, job_dir=job.job_dir))
                            if tok is not None and tok.is_cancelled():
                                break
                            time.sleep(0.02)
                        time.sleep(0.15)
                        active_observations.append(is_job_active(job_id=job.job_id, job_dir=job.job_dir))
                        return {"ok": True}
                    finally:
                        bg_finished.set()

            steps = [
                _FastStep("s02_demux", []),
                _FastStep("s03_subtitle_detect", ["s02_demux"]),
                _FailFgStep(),
                _SlowBgInpaintStep(),
            ]
            runner = PipelineRunner(steps, emit_json=True)
            ok = runner.run(job, {"enable_dual_track": True})

            self.assertFalse(ok)
            self.assertTrue(bg_finished.is_set(), "PipelineRunner must wait for s10_inpaint to finish before returning")
            self.assertTrue(len(active_observations) >= 2)
            self.assertTrue(all(active_observations), f"is_job_active dropped during bg cleanup: {active_observations}")
            self.assertFalse(is_job_active(job_id=job.job_id, job_dir=job.job_dir))


class TestSmartVideoEncoding(unittest.TestCase):
    def test_resolve_smart_video_bitrate_low_bitrate_source(self):
        with patch.object(
            FFmpegUtils,
            "probe_video_stream_info",
            return_value={"codec_name": "hevc", "video_bitrate_bps": 176_000},
        ):
            h264_br = FFmpegUtils.resolve_smart_video_bitrate(Path("/tmp/dummy.mp4"), "auto", codec="h264")
            hevc_br = FFmpegUtils.resolve_smart_video_bitrate(Path("/tmp/dummy.mp4"), "auto", codec="hevc")
            self.assertTrue(h264_br.endswith("k"))
            self.assertTrue(hevc_br.endswith("k"))
            h264_kbps = int(h264_br[:-1])
            hevc_kbps = int(hevc_br[:-1])
            self.assertGreaterEqual(h264_kbps, 350)
            self.assertLessEqual(h264_kbps, 750)
            self.assertLess(hevc_kbps, h264_kbps)

    def test_resolve_smart_video_bitrate_explicit_normalization(self):
        self.assertEqual(FFmpegUtils.resolve_smart_video_bitrate(None, "4.0M"), "4000k")
        self.assertEqual(FFmpegUtils.resolve_smart_video_bitrate(None, "2.5"), "2500k")
        self.assertEqual(FFmpegUtils.resolve_smart_video_bitrate(None, "crf"), "crf")

    def test_resolve_video_codec_auto_mirrors_hevc(self):
        with patch.object(
            FFmpegUtils,
            "probe_video_stream_info",
            return_value={"codec_name": "hevc", "video_bitrate_bps": 180_000},
        ):
            self.assertEqual(FFmpegUtils.resolve_video_codec(Path("/tmp/a.mp4"), "auto"), "hevc")
        with patch.object(
            FFmpegUtils,
            "probe_video_stream_info",
            return_value={"codec_name": "h264", "video_bitrate_bps": 1_200_000},
        ):
            self.assertEqual(FFmpegUtils.resolve_video_codec(Path("/tmp/b.mp4"), "auto"), "h264")

    def test_get_video_encode_args_crf_and_hevc_tag(self):
        vt_args = FFmpegUtils.get_video_encode_args("hevc_videotoolbox", bitrate="crf", pix_fmt=None)
        self.assertIn("-q:v", vt_args)
        self.assertIn("hvc1", vt_args)

        x265_args = FFmpegUtils.get_video_encode_args("libx265", bitrate="crf", preset="fast")
        self.assertIn("-crf", x265_args)
        self.assertIn("hvc1", x265_args)

        nv_args = FFmpegUtils.get_video_encode_args("hevc_nvenc", bitrate="crf", preset="fast")
        self.assertIn("-cq", nv_args)
        self.assertIn("hvc1", nv_args)

    def test_get_hardware_video_encoder_hevc_cross_platform(self):
        with patch("engine.shared.ffmpeg_utils.sys.platform", "darwin"):
            self.assertEqual(FFmpegUtils.get_hardware_video_encoder("hevc"), "hevc_videotoolbox")
        FFmpegUtils._hw_encoder_cache.clear()
        with patch("engine.shared.ffmpeg_utils.sys.platform", "win32"):
            with patch(
                "engine.shared.ffmpeg_utils.subprocess.run",
                return_value=SimpleNamespace(returncode=0, stdout=" V..... libx265\n"),
            ):
                self.assertEqual(FFmpegUtils.get_hardware_video_encoder("hevc"), "libx265")


    def test_get_video_encode_args_never_emits_literal_auto(self):
        for enc in ("libx264", "libx265", "h264_videotoolbox", "hevc_videotoolbox", "h264_nvenc"):
            args = FFmpegUtils.get_video_encode_args(enc, bitrate="auto")
            self.assertNotIn("auto", args, f"Encoder {enc} must never pass literal 'auto' to FFmpeg: {args}")

    def test_apply_watermark_with_auto_bitrate_succeeds(self):
        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            src = root / "in.mp4"
            out = root / "out.mp4"
            subprocess.run(
                [
                    "ffmpeg", "-y", "-f", "lavfi", "-i", "color=c=black:s=320x240:d=0.5:r=30",
                    "-c:v", "libx264", "-pix_fmt", "yuv420p", str(src),
                ],
                capture_output=True,
                check=True,
            )
            ok = FFmpegUtils.apply_watermark(
                input_video=src,
                output_video=out,
                config={
                    "video_bitrate": "auto",
                    "video_codec": "auto",
                    "watermark_enable": True,
                    "watermark_text": "@test",
                    "watermark_region": [0.02, 0.50, 0.08, 0.95],
                },
                width=320,
                height=240,
            )
            self.assertTrue(ok)
            self.assertTrue(out.exists() and out.stat().st_size > 0)

    def test_fused_render_uses_reference_video_for_codec_and_bitrate(self):
        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            clean_vid = root / "clean_video.mp4"
            ref_vid = root / "orig_hevc.mp4"
            sub_file = root / "sub.srt"
            out_vid = root / "out.mp4"
            clean_vid.write_bytes(b"fake_h264_clean")
            ref_vid.write_bytes(b"fake_hevc_orig")
            sub_file.write_text("1\n00:00:00,000 --> 00:00:01,000\nHi\n", encoding="utf-8")

            captured_cmds = []

            def fake_probe(path):
                if Path(path) == ref_vid:
                    return {"codec_name": "hevc", "video_bitrate_bps": 220_000}
                return {"codec_name": "h264", "video_bitrate_bps": 4_200_000}

            def fake_run(cmd, **kwargs):
                captured_cmds.append(cmd)
                out_vid.write_bytes(b"encoded")
                return SimpleNamespace(returncode=0, stderr="", stdout="")

            with patch.object(FFmpegUtils, "probe_video_stream_info", side_effect=fake_probe), \
                 patch.object(FFmpegUtils, "get_hardware_video_encoder", return_value="hevc_videotoolbox"), \
                 patch.object(FFmpegUtils, "_run_ffmpeg", side_effect=fake_run):
                FFmpegUtils.fused_render_and_encode(
                    clean_video=clean_vid,
                    sub_file=sub_file,
                    audio_file=None,
                    output_file=out_vid,
                    bitrate="auto",
                    video_codec="auto",
                    reference_video=ref_vid,
                )

            self.assertTrue(captured_cmds)
            cmd = captured_cmds[0]
            self.assertIn("hevc_videotoolbox", cmd)
            b_idx = cmd.index("-b:v")
            self.assertEqual(cmd[b_idx + 1], "314k")
            fc_idx = cmd.index("-filter_complex")
            self.assertIn("hqdn3d", cmd[fc_idx + 1])

    def test_apply_watermark_uses_reference_video_for_codec_and_bitrate(self):
        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            inp = root / "temp_inpainted.mp4"
            ref = root / "orig_hevc.mp4"
            out = root / "clean.mp4"
            inp.write_bytes(b"fake_inpainted")
            ref.write_bytes(b"fake_orig")

            captured_cmds = []

            def fake_probe(path):
                if Path(path) == ref:
                    return {"codec_name": "hevc", "video_bitrate_bps": 220_000}
                return {"codec_name": "h264", "video_bitrate_bps": 4_200_000}

            def fake_run(cmd, **kwargs):
                captured_cmds.append(cmd)
                out.write_bytes(b"watermarked")
                return SimpleNamespace(returncode=0, stderr="", stdout="")

            with patch.object(FFmpegUtils, "probe_video_stream_info", side_effect=fake_probe), \
                 patch.object(FFmpegUtils, "get_hardware_video_encoder", return_value="hevc_videotoolbox"), \
                 patch.object(FFmpegUtils, "_run_ffmpeg", side_effect=fake_run):
                ok = FFmpegUtils.apply_watermark(
                    input_video=inp,
                    output_video=out,
                    config={
                        "video_bitrate": "auto",
                        "video_codec": "auto",
                        "watermark_enable": True,
                        "watermark_text": "@test",
                        "watermark_region": [0.02, 0.50, 0.08, 0.95],
                    },
                    width=720,
                    height=1280,
                    reference_video=ref,
                )

            self.assertTrue(ok)
            self.assertTrue(captured_cmds)
            cmd = captured_cmds[0]
            self.assertIn("hevc_videotoolbox", cmd)
            b_idx = cmd.index("-b:v")
            self.assertEqual(cmd[b_idx + 1], "314k")


if __name__ == "__main__":
    unittest.main()
