#!/usr/bin/env python3
"""
Regression tests for Video Editor "Lưu & Render" subtitle-edit cascade:
1. StepTTS (s12_tts) must prefer edited s08c_timing.json over stale s08_translation.json.
2. PipelineRunner must invalidate s12_tts and s13_audio_mix (plus s09/s11/s14) when
   s08c_timing.json is modified manually, without invalidating s08c_timing itself.
"""

import json
import os
import sys
import tempfile
import time
import unittest
from pathlib import Path
from unittest.mock import patch

import numpy as np
import soundfile as sf

PY_ENGINE_DIR = Path(__file__).resolve().parent.parent
if str(PY_ENGINE_DIR) not in sys.path:
    sys.path.insert(0, str(PY_ENGINE_DIR))


class TestSubtitleEditTtsCascade(unittest.TestCase):
    def test_s12_tts_prefers_s08c_timing_over_stale_s08_translation(self):
        from engine.core.job_state import JobState
        from engine.pipeline.steps.s12_tts import StepTTS

        with tempfile.TemporaryDirectory() as tmp:
            ws = Path(tmp)
            job_state = JobState(workspace=ws, job_id="job_test")
            job_dir = job_state.job_dir

            stale_trans = job_dir / "s08_translation.json"
            stale_trans.write_text(
                json.dumps([{"id": 0, "start": 0.0, "end": 2.0, "text_vi": "Câu cũ chưa sửa"}]),
                encoding="utf-8",
            )
            edited_timing = job_dir / "s08c_timing.json"
            edited_timing.write_text(
                json.dumps([{"id": 0, "start": 0.0, "end": 2.5, "text_vi": "Câu mới đã sửa"}]),
                encoding="utf-8",
            )

            job_state.set_step_status("s01_probe", "done", output={"duration": 5.0})
            job_state.set_step_status("s08_translation", "done", output={"translation_file": str(stale_trans)})
            job_state.set_step_status("s08c_timing", "done", output={"timing_file": str(edited_timing)})

            captured_items = []

            class _FakePlugin:
                def synthesize_batch(self, items, default_voice="vi", speed_factor=1.0):
                    captured_items.extend(items)
                    out = []
                    for itm in items:
                        t = np.linspace(0, 0.5, int(24000 * 0.5), endpoint=False)
                        sf.write(
                            str(itm["output_path"]),
                            (0.2 * np.sin(2 * np.pi * 440 * t)).astype(np.float32),
                            24000,
                            format="WAV",
                            subtype="PCM_16",
                        )
                        out.append((itm["id"], itm["output_path"], True))
                    return out

            cfg = {"tts_voice": "vi-VN-HoaiMyNeural", "tts_speed_factor": 1.2}
            with patch("engine.pipeline.steps.s12_tts.PluginLoader.load_plugin", return_value=_FakePlugin()):
                StepTTS().run(job_dir, cfg, job_state)

            self.assertEqual(len(captured_items), 1)
            self.assertEqual(captured_items[0]["text"], "Câu mới đã sửa")

    def test_pipeline_runner_invalidates_tts_and_mix_when_s08c_timing_modified(self):
        from engine.core.job_state import JobState
        from engine.core.pipeline_runner import PipelineRunner
        from engine.core.step_base import StepBase

        class _DummyStep(StepBase):
            def __init__(self, step_id, depends_on):
                self.step_id = step_id
                self.depends_on = depends_on
                self.ran = False

            def can_skip(self, workspace: Path) -> bool:
                return (workspace / f"{self.step_id}.done").exists()

            def run(self, workspace: Path, config: dict, job_state) -> dict:
                self.ran = True
                return {}

        with tempfile.TemporaryDirectory() as tmp:
            ws = Path(tmp)
            job_state = JobState(workspace=ws, job_id="job_cascade")
            job_dir = job_state.job_dir

            trans_file = job_dir / "s08_translation.json"
            trans_file.write_text("[]", encoding="utf-8")
            timing_file = job_dir / "s08c_timing.json"
            timing_file.write_text("[]", encoding="utf-8")

            steps = [
                _DummyStep("s08_translation", []),
                _DummyStep("s08c_timing", ["s08_translation"]),
                _DummyStep("s09_subtitle_gen", ["s08_translation", "s08c_timing"]),
                _DummyStep("s11_subtitle_render", ["s09_subtitle_gen"]),
                _DummyStep("s12_tts", ["s08_translation"]),
                _DummyStep("s13_audio_mix", ["s12_tts"]),
                _DummyStep("s14_encode", ["s11_subtitle_render", "s13_audio_mix"]),
            ]

            for s in steps:
                out = {"translation_file": str(trans_file)} if s.step_id == "s08_translation" else (
                    {"timing_file": str(timing_file)} if s.step_id == "s08c_timing" else {}
                )
                job_state.set_step_status(s.step_id, "done", output=out)
                (job_dir / f"{s.step_id}.done").write_text("ok", encoding="utf-8")

            # Simulate user editing s08c_timing.json AFTER all steps finished
            future_ts = time.time() + 5.0
            os.utime(timing_file, (future_ts, future_ts))

            runner = PipelineRunner(steps, emit_json=True)
            ok = runner.run(job_state, {"ocr_only": False, "enable_dual_track": False})

            self.assertTrue(ok)
            ran_map = {s.step_id: s.ran for s in steps}
            self.assertFalse(ran_map["s08_translation"])
            self.assertFalse(ran_map["s08c_timing"])
            self.assertTrue(ran_map["s09_subtitle_gen"])
            self.assertTrue(ran_map["s11_subtitle_render"])
            self.assertTrue(ran_map["s12_tts"])
            self.assertTrue(ran_map["s13_audio_mix"])
            self.assertTrue(ran_map["s14_encode"])


if __name__ == "__main__":
    unittest.main()
