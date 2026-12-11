#!/usr/bin/env python3
"""
Unit tests verifying strict TTS speed floor enforcement across:
- s12_tts (Single-Track, Multi-Track enable_gender=True, gTTS atempo, nested config, >2.0x config floor)
- PresetTTS (synthesize_segment speed_factor forwarding & EdgeTTS->gTTS fallback atempo)
"""

import asyncio
import json
import sys
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

import numpy as np
import soundfile as sf

PY_ENGINE_DIR = Path(__file__).resolve().parent.parent
if str(PY_ENGINE_DIR) not in sys.path:
    sys.path.insert(0, str(PY_ENGINE_DIR))


class _FakeJobState:
    def __init__(self, workspace: Path, segments_file: Path, gender_file: Path = None):
        self.workspace = workspace
        self._outputs = {
            "s01_probe": {"duration": 10.0},
            "s08_translation": {"translation_file": str(segments_file)},
            "s05b_gender_detect": {"gender_file": str(gender_file)} if gender_file else {},
        }

    def get_step_output(self, step_id: str):
        return self._outputs.get(step_id)


class TestTtsSpeedFloorEnforcement(unittest.TestCase):
    def _write_dummy_audio(self, path: Path, duration_sec: float = 1.0, sr: int = 24000):
        t = np.linspace(0, duration_sec, int(sr * duration_sec), endpoint=False)
        tone = (0.25 * np.sin(2 * np.pi * 440.0 * t)).astype(np.float32)
        sf.write(str(path), tone, sr, subtype="PCM_16")

    def test_single_track_never_drops_below_config_floor_even_above_2x(self):
        from engine.pipeline.steps.s12_tts import StepTTS

        with tempfile.TemporaryDirectory() as tmp:
            ws = Path(tmp)
            seg_file = ws / "s08c_timing.json"
            seg_file.write_text(
                json.dumps([{"id": 0, "start": 0.0, "end": 10.0, "text_vi": "Xin chào."}]),
                encoding="utf-8",
            )
            job = _FakeJobState(ws, seg_file)

            captured_items = []

            class _FakePlugin:
                def synthesize_batch(self, items, default_voice="vi", speed_factor=1.0):
                    captured_items.extend(items)
                    out = []
                    for itm in items:
                        self._write(itm["output_path"])
                        out.append((itm["id"], itm["output_path"], True))
                    return out

                def _write(self, p: Path):
                    t = np.linspace(0, 0.8, int(24000 * 0.8), endpoint=False)
                    sf.write(str(p), (0.2 * np.sin(2 * np.pi * 440 * t)).astype(np.float32), 24000, format="WAV", subtype="PCM_16")

            # Nested plain dict config with 2.2x floor
            cfg = {"tts": {"speed_factor": 2.2}, "tts_voice": "vi-VN-HoaiMyNeural", "enable_gender_tts": False}
            with patch("engine.pipeline.steps.s12_tts.PluginLoader.load_plugin", return_value=_FakePlugin()):
                StepTTS().run(ws, cfg, job)

            self.assertEqual(len(captured_items), 1)
            self.assertAlmostEqual(captured_items[0]["speed_factor"], 2.2, places=2)

    def test_enable_gender_gtts_applies_atempo_floor(self):
        from engine.pipeline.steps.s12_tts import StepTTS

        with tempfile.TemporaryDirectory() as tmp:
            ws = Path(tmp)
            seg_file = ws / "s08c_timing.json"
            seg_file.write_text(
                json.dumps([{"id": 0, "start": 0.0, "end": 5.0, "text_vi": "Chào buổi sáng."}]),
                encoding="utf-8",
            )
            gender_file = ws / "s05b_gender.json"
            gender_file.write_text(json.dumps({"0": {"gender": "female", "speaker": "SPEAKER_00"}}), encoding="utf-8")
            job = _FakeJobState(ws, seg_file, gender_file)

            class _FakePlugin:
                def synthesize_batch(self, items, default_voice="vi", speed_factor=1.0):
                    out = []
                    for itm in items:
                        itm["voice"] = "gtts_vi"
                        t = np.linspace(0, 1.0, 24000, endpoint=False)
                        sf.write(str(itm["output_path"]), (0.2 * np.sin(2 * np.pi * 440 * t)).astype(np.float32), 24000, format="WAV", subtype="PCM_16")
                        out.append((itm["id"], itm["output_path"], True))
                    return out

            ffmpeg_cmds = []

            def _fake_run(cmd, *args, **kwargs):
                ffmpeg_cmds.append(cmd)
                # Write valid output wav at the last arg
                out_wav = Path(cmd[-1])
                t = np.linspace(0, 0.6, int(44100 * 0.6), endpoint=False)
                sf.write(str(out_wav), (0.2 * np.sin(2 * np.pi * 440 * t)).astype(np.float32), 44100, subtype="PCM_16")
                return SimpleNamespace(returncode=0)

            cfg = {
                "tts_speed_factor": 1.5,
                "enable_gender_tts": True,
                "tts_voice_female": "vi-VN-BanMai",
                "tts_voice_male": "vi-VN-NamMinhNeural",
            }
            with patch("engine.pipeline.steps.s12_tts.PluginLoader.load_plugin", return_value=_FakePlugin()), \
                 patch("subprocess.run", side_effect=_fake_run):
                StepTTS().run(ws, cfg, job)

            atempo_cmds = [c for c in ffmpeg_cmds if "-filter:a" in c]
            self.assertTrue(len(atempo_cmds) >= 1, "Expected FFmpeg atempo to be invoked for gTTS in enable_gender mode")
            filter_val = atempo_cmds[0][atempo_cmds[0].index("-filter:a") + 1]
            self.assertIn("atempo=1.500", filter_val)

    def test_preset_tts_synthesize_segment_forwards_speed_factor(self):
        from engine.pipeline.plugins.tts.preset_tts import Plugin as PresetTTSPlugin

        with tempfile.TemporaryDirectory() as tmp:
            plugin = PresetTTSPlugin({"tts_speed_factor": 1.4})
            plugin.cache_dir = Path(tmp) / "cache"
            plugin.cache_dir.mkdir(parents=True, exist_ok=True)
            out_file = Path(tmp) / "seg.mp3"

            captured = {}

            def _fake_batch(items, default_voice="vi", speed_factor=1.0):
                captured["items"] = items
                captured["speed_factor"] = speed_factor
                out_file.write_bytes(b"x" * 600)
                return [(0, out_file, True)]

            with patch.object(plugin, "synthesize_batch", side_effect=_fake_batch):
                plugin.synthesize_segment("Xin chào", out_file, voice="vi-VN-HoaiMyNeural")

            self.assertAlmostEqual(captured["speed_factor"], 1.4, places=2)
            self.assertAlmostEqual(captured["items"][0]["speed_factor"], 1.4, places=2)

    def test_preset_tts_edge_fallback_to_gtts_applies_atempo(self):
        from engine.pipeline.plugins.tts.preset_tts import Plugin as PresetTTSPlugin

        with tempfile.TemporaryDirectory() as tmp:
            plugin = PresetTTSPlugin({})
            plugin.cache_dir = Path(tmp) / "cache"
            plugin.cache_dir.mkdir(parents=True, exist_ok=True)
            out_file = Path(tmp) / "edge_fb.mp3"

            class _FailingEdge:
                def __init__(self, *args, **kwargs):
                    pass

                async def save(self, path):
                    raise RuntimeError("EdgeTTS WSS failed")

            class _FakeGTTS:
                def __init__(self, text, lang="vi"):
                    pass

                def save(self, path):
                    Path(path).write_bytes(b"raw" * 250)

            ffmpeg_cmds = []

            def _fake_run(cmd, *args, **kwargs):
                ffmpeg_cmds.append(cmd)
                Path(cmd[-1]).write_bytes(b"sped" * 250)
                return SimpleNamespace(returncode=0)

            with patch.dict("sys.modules", {"edge_tts": SimpleNamespace(Communicate=_FailingEdge), "gtts": SimpleNamespace(gTTS=_FakeGTTS)}), \
                 patch("subprocess.run", side_effect=_fake_run):
                ok = asyncio.run(
                    plugin._async_synth_edge_single(
                        asyncio.Semaphore(1), "Xin chào các bạn", out_file, "vi-VN-HoaiMyNeural", rate="+35%"
                    )
                )

            self.assertTrue(ok)
            self.assertEqual(len(ffmpeg_cmds), 1)
            filter_val = ffmpeg_cmds[0][ffmpeg_cmds[0].index("-filter:a") + 1]
            self.assertIn("atempo=1.350", filter_val)


if __name__ == "__main__":
    unittest.main()
