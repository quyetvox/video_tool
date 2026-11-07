"""Video Auditor module: inspects, benchmarks, and classifies video assets for viral growth."""
from __future__ import annotations

import json
import shutil
import subprocess
from dataclasses import asdict, dataclass, field
from pathlib import Path
from typing import List, Optional

SUPPORTED_EXTENSIONS = {".mp4", ".mov", ".mkv", ".webm", ".avi", ".m4v"}


@dataclass
class VideoMetadata:
    path: str
    filename: str
    duration_sec: float
    width: int
    height: int
    aspect_ratio: str
    fps: float
    bitrate_kbps: int
    has_audio: bool
    format_category: str  # "shorts_reels", "needs_reformat", "long_form"
    viral_score: int  # 0 to 100
    recommendations: List[str] = field(default_factory=list)

    def to_dict(self) -> dict:
        return asdict(self)


class VideoAuditor:
    """Audits video files to assess technical viral readiness for YouTube & Facebook."""

    def __init__(self, ffprobe_path: Optional[str] = None):
        self.ffprobe_bin = ffprobe_path or shutil.which("ffprobe") or "ffprobe"

    def probe_file(self, path: Path) -> dict:
        cmd = [
            self.ffprobe_bin,
            "-v",
            "quiet",
            "-print_format",
            "json",
            "-show_format",
            "-show_streams",
            str(path),
        ]
        res = subprocess.run(cmd, capture_output=True, text=True, check=False)
        if res.returncode != 0:
            raise RuntimeError(f"ffprobe failed for {path.name}: {res.stderr.strip()}")
        return json.loads(res.stdout)

    def audit_file(self, file_path: Path | str) -> VideoMetadata:
        path = Path(file_path).resolve()
        if not path.is_file():
            raise FileNotFoundError(f"Video file not found: {path}")

        info = self.probe_file(path)
        format_info = info.get("format", {})
        streams = info.get("streams", [])

        # Extract video stream
        video_stream = next((s for s in streams if s.get("codec_type") == "video"), {})
        audio_stream = next((s for s in streams if s.get("codec_type") == "audio"), None)

        duration = float(format_info.get("duration", video_stream.get("duration", 0.0)))
        width = int(video_stream.get("width", 0))
        height = int(video_stream.get("height", 0))

        # Determine FPS
        fps_str = video_stream.get("r_frame_rate", "30/1")
        try:
            if "/" in fps_str:
                num, den = fps_str.split("/")
                fps = round(float(num) / float(den), 2) if float(den) > 0 else 30.0
            else:
                fps = round(float(fps_str), 2)
        except Exception:
            fps = 30.0

        # Bitrate
        bitrate = int(format_info.get("bit_rate", video_stream.get("bit_rate", 0))) // 1000

        # Aspect ratio
        if width > 0 and height > 0:
            ratio_val = width / height
            if 0.52 <= ratio_val <= 0.60:
                aspect_ratio = "9:16"
            elif 1.70 <= ratio_val <= 1.85:
                aspect_ratio = "16:9"
            elif 0.95 <= ratio_val <= 1.05:
                aspect_ratio = "1:1"
            else:
                aspect_ratio = f"{width}:{height}"
        else:
            aspect_ratio = "unknown"

        has_audio = audio_stream is not None

        # Category and Viral Scoring
        recs: List[str] = []
        score = 70

        if duration <= 60.0:
            if aspect_ratio == "9:16":
                category = "shorts_reels"
                score += 15
                if 25.0 <= duration <= 45.0:
                    score += 10
                    recs.append("Thời lượng 25s–45s tối ưu thuật toán giữ chân người xem (Retention).")
                elif duration < 15.0:
                    score -= 5
                    recs.append("Thời lượng quá ngắn (<15s), khó truyền tải đủ thông điệp bán hàng/CTA.")
            else:
                category = "needs_reformat"
                recs.append("Cần đổi tỷ lệ sang 9:16 bằng Sub-Video Canvas Studio để tối ưu Shorts/Reels.")
                score -= 5
        else:
            category = "long_form"
            if aspect_ratio == "16:9":
                score += 10
                recs.append("Video ngang chuẩn YouTube Long-form để cày 4.000 giờ xem đạt YPP.")
            else:
                recs.append("Video dài định dạng dọc, phù hợp cắt thành chuỗi 3–5 Shorts/Reels.")

        if not has_audio:
            score -= 20
            recs.append("Thiếu âm thanh: Cần dùng Sub-Video lồng tiếng AI (Ban Mai/Hoài My) và thêm nhạc nền BGM.")
        else:
            recs.append("Có audio gốc: Nên áp dụng phụ đề nhịp điệu (Rhythmic Subtitles) để tăng 40% retention.")

        score = max(10, min(98, score))

        return VideoMetadata(
            path=str(path),
            filename=path.name,
            duration_sec=round(duration, 2),
            width=width,
            height=height,
            aspect_ratio=aspect_ratio,
            fps=fps,
            bitrate_kbps=bitrate,
            has_audio=has_audio,
            format_category=category,
            viral_score=score,
            recommendations=recs,
        )

    def audit_folder(self, folder_path: Path | str, recursive: bool = False) -> List[VideoMetadata]:
        path = Path(folder_path).resolve()
        if not path.is_dir():
            raise NotADirectoryError(f"Folder not found: {path}")

        files = path.rglob("*") if recursive else path.glob("*")
        video_files = [f for f in sorted(files) if f.suffix.lower() in SUPPORTED_EXTENSIONS]

        results: List[VideoMetadata] = []
        for v in video_files:
            try:
                results.append(self.audit_file(v))
            except Exception as e:
                # Log and continue without halting entire audit
                print(f"[VideoAuditor] Bỏ qua file lỗi {v.name}: {e}")

        # Sắp xếp theo viral_score giảm dần
        results.sort(key=lambda x: x.viral_score, reverse=True)
        return results

