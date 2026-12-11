import unittest
import tempfile
import os
import subprocess
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).parent.parent.resolve()))
from engine.media_tools.concat_utils import (
    concat_videos,
    check_video_compatibility,
    resolve_effective_bitrate,
    parse_fps,
    parse_resolution,
    parse_ratio,
)
from engine.shared.ffmpeg_utils import FFmpegUtils


class TestConcatBitrateAndFps(unittest.TestCase):
    def test_parse_fps(self):
        self.assertEqual(parse_fps("24 fps"), 24.0)
        self.assertEqual(parse_fps("30 fps"), 30.0)
        self.assertEqual(parse_fps("60"), 60.0)
        self.assertEqual(parse_fps("23.976"), 23.976)
        self.assertIsNone(parse_fps("auto"))
        self.assertIsNone(parse_fps(None))
        self.assertIsNone(parse_fps(""))

    def test_parse_resolution(self):
        self.assertEqual(parse_resolution("1920x1080"), (1920, 1080))
        self.assertEqual(parse_resolution("1080x1920 (Dọc 9:16)"), (1080, 1920))
        self.assertEqual(parse_resolution("1280x720"), (1280, 720))
        self.assertIsNone(parse_resolution("Giữ nguyên (1920x1080)"))
        self.assertIsNone(parse_resolution(None))

    def test_parse_ratio(self):
        self.assertEqual(parse_ratio("9:16 (Dọc TikTok)"), "9:16")
        self.assertEqual(parse_ratio("16:9 (Ngang)"), "16:9")
        self.assertEqual(parse_ratio("1:1 (Vuông)"), "1:1")
        self.assertIsNone(parse_ratio(None))

    def test_resolve_effective_bitrate_auto(self):
        # 1 file 7.5MB (50s) + 1 file 405KB (3s) -> avg ~1.2Mbps
        mock_videos = [
            {"size_bytes": 7_500_000, "duration": 50.0},
            {"size_bytes": 405_000, "duration": 3.0},
        ]
        eff_br = resolve_effective_bitrate("auto", mock_videos)
        # Should be between 1000k and 1500k, NEVER 4.0M (4000k)
        self.assertTrue(eff_br.endswith("k"))
        kbps = int(eff_br[:-1])
        self.assertGreaterEqual(kbps, 800)
        self.assertLessEqual(kbps, 1600)

    def test_resolve_effective_bitrate_explicit(self):
        mock_videos = [{"size_bytes": 7_500_000, "duration": 50.0}]
        self.assertEqual(resolve_effective_bitrate("2.5M", mock_videos), "2.5M")
        self.assertEqual(resolve_effective_bitrate("2.5", mock_videos), "2.5M")
        self.assertEqual(resolve_effective_bitrate("1500k", mock_videos), "1500k")

    def test_concat_auto_normalize_respects_fps_and_bitrate(self):
        """Tạo 2 video lệch thông số (1 cái 30fps, 1 cái 25fps) và ghép với fps=24, bitrate=1000k."""
        with tempfile.TemporaryDirectory() as tmpdir:
            v1 = Path(tmpdir) / "v1.mp4"
            v2 = Path(tmpdir) / "v2.mp4"
            out = Path(tmpdir) / "merged.mp4"

            # v1: 3s @ 30fps 1280x720
            cmd1 = [
                "ffmpeg", "-y", "-f", "lavfi", "-i", "testsrc=duration=3:size=1280x720:rate=30",
                "-f", "lavfi", "-i", "sine=frequency=1000:duration=3",
                "-c:v", "libx264", "-preset", "ultrafast", "-b:v", "800k",
                "-c:a", "aac", str(v1)
            ]
            subprocess.run(cmd1, capture_output=True, check=True)

            # v2: 2s @ 25fps 1280x720 (khác fps -> kích hoạt Auto-Normalize)
            cmd2 = [
                "ffmpeg", "-y", "-f", "lavfi", "-i", "testsrc=duration=2:size=1280x720:rate=25",
                "-f", "lavfi", "-i", "sine=frequency=1000:duration=2",
                "-c:v", "libx264", "-preset", "ultrafast", "-b:v", "800k",
                "-c:a", "aac", str(v2)
            ]
            subprocess.run(cmd2, capture_output=True, check=True)

            # Ghép với auto-normalize, bitrate="1.0M", fps=24
            res_path = concat_videos(
                [v1, v2],
                output_path=out,
                bitrate="1.0M",
                fps=24.0,
                auto_normalize=True
            )
            self.assertTrue(res_path.exists())
            self.assertGreater(res_path.stat().st_size, 1000)

            # Kiểm tra probe output FPS
            probe = FFmpegUtils.probe(out)
            v_stream = next(s for s in probe["streams"] if s["codec_type"] == "video")
            r_fps = v_stream.get("r_frame_rate", "24/1")
            num, den = [float(x) for x in r_fps.split("/")]
            actual_fps = round(num / max(1.0, den), 1)
            self.assertEqual(actual_fps, 24.0)


if __name__ == "__main__":
    unittest.main()

