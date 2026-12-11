import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from engine.core.job_state import JobState
from engine.pipeline.steps.s10_inpaint import StepInpaint
from engine.pipeline.steps.s11_subtitle_render import StepSubtitleRender
from engine.shared.ffmpeg_utils import FFmpegUtils


class TestS11SubtitleRenderValidation(unittest.TestCase):
    def test_is_valid_video_rejects_corrupted_file(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            bad_mp4 = Path(tmpdir) / "clean_video.mp4"
            # Minimal MP4 header without moov atom (> 1024 bytes)
            bad_mp4.write_bytes(b"\x00\x00\x00\x20ftypisom" + b"\x00" * 2048)
            self.assertFalse(FFmpegUtils.is_valid_video(bad_mp4))
            self.assertFalse(FFmpegUtils.is_valid_video(Path(tmpdir) / "missing.mp4"))

    def test_s10_can_skip_false_when_clean_video_corrupted(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            ws = Path(tmpdir)
            (ws / "s10_inpaint.done").touch()
            (ws / "clean_video.mp4").write_bytes(b"\x00\x00\x00\x20ftypisom" + b"\x00" * 2048)

            step = StepInpaint()
            self.assertFalse(step.can_skip(ws))

    def test_s11_invalidates_s10_marker_on_corrupted_clean_video(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            ws = Path(tmpdir)
            job = JobState(ws, "job_test", str(ws / "input.mp4"))
            done_marker = job.job_dir / "s10_inpaint.done"
            done_marker.touch()
            clean_video = job.job_dir / "clean_video.mp4"
            clean_video.write_bytes(b"\x00\x00\x00\x20ftypisom" + b"\x00" * 2048)
            ass_file = job.job_dir / "subtitles_vi.ass"
            ass_file.write_text("[Script Info]\n", encoding="utf-8")

            job.set_step_status("s10_inpaint", "done", output={"clean_video": str(clean_video)})
            job.set_step_status("s09_subtitle_gen", "done", output={"ass_file": str(ass_file)})

            step = StepSubtitleRender()
            with self.assertRaises(RuntimeError) as ctx:
                step.run(job.job_dir, {"show_subtitle": True}, job)

            self.assertIn("corrupted", str(ctx.exception).lower())
            self.assertFalse(done_marker.exists())

    def test_burn_subtitles_surfaces_ffmpeg_stderr_on_failure(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            ws = Path(tmpdir)
            bad_mp4 = ws / "bad.mp4"
            bad_mp4.write_bytes(b"\x00\x00\x00\x20ftypisom" + b"\x00" * 2048)
            ass_file = ws / "sub.ass"
            ass_file.write_text("[Script Info]\n", encoding="utf-8")
            out_mp4 = ws / "out.mp4"

            with self.assertRaises(RuntimeError) as ctx:
                FFmpegUtils.burn_subtitles(bad_mp4, ass_file, out_mp4, bitrate="2.5M")

            self.assertIn("FFmpeg burn_subtitles failed", str(ctx.exception))
            self.assertIn("moov atom not found", str(ctx.exception))

    def test_s10_can_skip_true_when_valid_video_mocked(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            ws = Path(tmpdir)
            (ws / "s10_inpaint.done").touch()
            (ws / "clean_video.mp4").write_bytes(b"valid")
            step = StepInpaint()
            with patch("engine.shared.ffmpeg_utils.FFmpegUtils.is_valid_video", return_value=True):
                self.assertTrue(step.can_skip(ws))


if __name__ == "__main__":
    unittest.main()
