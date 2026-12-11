"""
Remote Stream Resolver & Cloud Transcript Extractor for AI Movie Review Studio.
Enables Zero Full-Video Download workflow:
- Probes direct CDN video & audio stream URLs + HTTP headers from YouTube, Bilibili, Douyin, TikTok, or direct links.
- Automatically refreshes expired CDN URLs (403/410) before FFmpeg operations.
- Extracts cloud subtitles/transcripts (CC / auto-captions) in 1-2s without downloading video/audio.
- Builds cross-platform FFmpeg HTTP input arguments (headers, reconnect flags, fast pre-input -ss seek).
"""

from __future__ import annotations

import json
import os as _os
import re
import subprocess
import time
import urllib.request
import ssl
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

from .common import emit_log


def _get_rust_core():
    if _os.environ.get("SUBVIDEO_DISABLE_RUST") == "1":
        return None
    try:
        import sub_video_rust as _mod
        return _mod
    except ImportError:
        return None


def is_remote_url(path_or_url: Optional[str | Path]) -> bool:
    """Kiểm tra xem đầu vào là URL mạng (http/https) hay file local."""
    if not path_or_url:
        return False
    s = str(path_or_url).strip()
    return s.startswith("http://") or s.startswith("https://")


def is_youtube_url(url: Optional[str]) -> bool:
    """Kiểm tra xem URL có phải là link YouTube công khai không."""
    if not url:
        return False
    u = str(url).lower()
    return "youtube.com/watch" in u or "youtu.be/" in u or "youtube.com/shorts/" in u


class RemoteStreamContext:
    """
    Quản lý vòng đời luồng Stream từ xa (Zero Full-Video Download):
    - Lưu trữ raw_url, stream_url (video), audio_url (audio), http_headers, duration, title.
    - Hỗ trợ tự động làm mới (refresh) khi link CDN hết hạn.
    - Trích xuất nhanh phụ đề/transcript Cloud để tiết kiệm thời gian tải audio.
    """

    CACHE_TTL_SEC = 1800  # 30 phút

    def __init__(
        self,
        raw_url: str,
        workspace: Path,
        stream_url: str = "",
        audio_url: str = "",
        http_headers: Optional[Dict[str, str]] = None,
        title: str = "",
        duration: float = 0.0,
        thumbnail: str = "",
        probed_at: float = 0.0,
    ):
        self.raw_url = raw_url.strip()
        self.workspace = Path(workspace)
        self.stream_url = stream_url
        self.audio_url = audio_url
        self.http_headers = http_headers or {}
        self.title = title or "Remote Movie"
        self.duration = float(duration or 0.0)
        self.thumbnail = thumbnail
        self.probed_at = probed_at or time.time()

    @property
    def context_file(self) -> Path:
        return self.workspace / "stream_context.json"

    def save(self) -> None:
        self.workspace.mkdir(parents=True, exist_ok=True)
        data = {
            "raw_url": self.raw_url,
            "stream_url": self.stream_url,
            "audio_url": self.audio_url,
            "http_headers": self.http_headers,
            "title": self.title,
            "duration": self.duration,
            "thumbnail": self.thumbnail,
            "probed_at": self.probed_at,
        }
        self.context_file.write_text(json.dumps(data, indent=2, ensure_ascii=False), encoding="utf-8")

    @classmethod
    def load_or_probe(cls, url_or_path: str | Path, workspace: Path, force_refresh: bool = False) -> Optional["RemoteStreamContext"]:
        """Nạp từ cache trong workspace hoặc gọi probe_url nếu là link mới / đã hết hạn."""
        s = str(url_or_path).strip()
        ctx_file = Path(workspace) / "stream_context.json"

        if not is_remote_url(s):
            # Kiểm tra xem có phải đang resume từ workspace có lưu stream_context.json không
            if ctx_file.is_file() and not Path(s).is_file():
                try:
                    cached = json.loads(ctx_file.read_text(encoding="utf-8"))
                    if cached.get("raw_url"):
                        s = cached["raw_url"]
                    else:
                        return None
                except Exception:
                    return None
            else:
                return None

        if not force_refresh and ctx_file.is_file():
            try:
                cached = json.loads(ctx_file.read_text(encoding="utf-8"))
                if cached.get("raw_url") == s and cached.get("stream_url"):
                    age = time.time() - float(cached.get("probed_at", 0.0))
                    if age < cls.CACHE_TTL_SEC:
                        return cls(
                            raw_url=s,
                            workspace=workspace,
                            stream_url=cached.get("stream_url", ""),
                            audio_url=cached.get("audio_url", ""),
                            http_headers=cached.get("http_headers") or {},
                            title=cached.get("title", ""),
                            duration=float(cached.get("duration", 0.0)),
                            thumbnail=cached.get("thumbnail", ""),
                            probed_at=float(cached.get("probed_at", time.time())),
                        )
            except Exception:
                pass

        # Probe mới qua media_link_tool
        from engine.features.downloader.media_link_tool import probe_url
        emit_log("info", f"🌐 Đang phân giải luồng trực tuyến (Zero-Download Stream): {s}")
        info = probe_url(s)
        if not info.get("success"):
            err = info.get("error", "Không thể phân giải link video")
            raise RuntimeError(f"Lỗi phân giải link video: {err}")

        inst = cls(
            raw_url=s,
            workspace=workspace,
            stream_url=info.get("stream_url", s),
            audio_url=info.get("audio_url", ""),
            http_headers=info.get("http_headers") or {},
            title=info.get("title", "Remote Video"),
            duration=float(info.get("duration", 0.0)),
            thumbnail=info.get("thumbnail", ""),
            probed_at=time.time(),
        )
        inst.save()
        return inst

    def ensure_fresh_stream(self) -> None:
        """Kiểm tra TTL và làm mới link CDN nếu cần thiết."""
        if not self.stream_url or (time.time() - self.probed_at) >= self.CACHE_TTL_SEC:
            refreshed = self.load_or_probe(self.raw_url, self.workspace, force_refresh=True)
            if refreshed:
                self.stream_url = refreshed.stream_url
                self.audio_url = refreshed.audio_url
                self.http_headers = refreshed.http_headers
                self.duration = refreshed.duration or self.duration
                self.probed_at = refreshed.probed_at

    def build_ffmpeg_input_args(
        self,
        use_audio_stream: bool = False,
        seek_sec: Optional[float] = None,
    ) -> List[str]:
        """
        Tạo danh sách cờ đầu vào cho FFmpeg để đọc trực tiếp từ luồng HTTP/HTTPS:
        - Tự động gắn -headers (Referer, User-Agent...) tương thích cả macOS & Windows.
        - Tự động gắn cờ -reconnect để không bị đứt kết nối giữa chừng.
        - Đặt -ss TRƯỚC -i để thực hiện HTTP Range Seek tức thì mà không tải từ đầu.
        """
        self.ensure_fresh_stream()
        target_url = (self.audio_url if (use_audio_stream and self.audio_url) else self.stream_url) or self.raw_url

        args: List[str] = []
        if is_remote_url(target_url):
            args.extend([
                "-reconnect", "1",
                "-reconnect_streamed", "1",
                "-reconnect_delay_max", "5",
            ])
            if self.http_headers:
                header_lines = "".join(f"{k}: {v}\r\n" for k, v in self.http_headers.items() if k and v)
                if header_lines:
                    args.extend(["-headers", header_lines])

        if seek_sec is not None and seek_sec > 0:
            args.extend(["-ss", f"{seek_sec:.3f}"])

        args.extend(["-i", str(target_url)])
        return args

    def extract_cloud_transcript(self, preferred_langs: Tuple[str, ...] = ("vi", "en", "zh-Hans", "zh", "zh-CN", "ko", "ja")) -> Optional[str]:
        """
        Tận dụng Cloud Free: Thử tải phụ đề/CC có sẵn trên YouTube/Bilibili/Douyin bằng yt-dlp.
        Nếu có, chuyển thành văn bản kèm mốc thời gian [MM:SS] chỉ trong 1-2 giây mà không cần tải audio!
        """
        transcript_cache = self.workspace / "cloud_transcript.txt"
        if transcript_cache.is_file() and transcript_cache.stat().st_size > 200:
            return transcript_cache.read_text(encoding="utf-8")

        try:
            import yt_dlp
        except ImportError:
            return None

        ydl_opts = {
            "quiet": True,
            "no_warnings": True,
            "skip_download": True,
            "extract_flat": False,
            "noplaylist": True,
            "nocheckcertificate": True,
            "socket_timeout": 10,
        }

        try:
            with yt_dlp.YoutubeDL(ydl_opts) as ydl:
                info = ydl.extract_info(self.raw_url, download=False)
                if not info:
                    return None

                subtitles = info.get("subtitles") or {}
                auto_captions = info.get("automatic_captions") or {}

                chosen_sub_list = None
                # Ưu tiên phụ đề chính thức trước, sau đó tới auto-captions
                for lang in preferred_langs:
                    if lang in subtitles and subtitles[lang]:
                        chosen_sub_list = subtitles[lang]
                        break
                if not chosen_sub_list:
                    for lang in preferred_langs:
                        if lang in auto_captions and auto_captions[lang]:
                            chosen_sub_list = auto_captions[lang]
                            break
                if not chosen_sub_list and subtitles:
                    first_k = next(iter(subtitles.keys()))
                    chosen_sub_list = subtitles[first_k]

                if not chosen_sub_list:
                    return None

                # Tìm định dạng json3 hoặc vtt/srt dễ parse
                sub_url = None
                sub_ext = ""
                for fmt in chosen_sub_list:
                    ext = fmt.get("ext", "")
                    if ext in ("json3", "srv3", "vtt", "srt") and fmt.get("url"):
                        sub_url = fmt["url"]
                        sub_ext = ext
                        if ext == "json3":
                            break

                if not sub_url:
                    return None

                ctx = ssl.create_default_context()
                ctx.check_hostname = False
                ctx.verify_mode = ssl.CERT_NONE
                req = urllib.request.Request(sub_url, headers={"User-Agent": "Mozilla/5.0"})
                with urllib.request.urlopen(req, timeout=10, context=ctx) as resp:
                    raw_sub = resp.read().decode("utf-8", errors="ignore")

                parsed_lines = _parse_raw_subtitle_to_timestamped_text(raw_sub, sub_ext)
                if parsed_lines and len(parsed_lines) >= 5:
                    full_text = "\n".join(parsed_lines)
                    self.workspace.mkdir(parents=True, exist_ok=True)
                    transcript_cache.write_text(full_text, encoding="utf-8")
                    emit_log("info", f"☁️ [CLOUD FREE] Đã trích xuất tức thì {len(parsed_lines)} dòng phụ đề gốc có sẵn từ link!")
                    return full_text
        except Exception as e:
            emit_log("info", f"Video không có sẵn phụ đề Cloud ({e}), sẽ sử dụng luồng Audio.")
        return None


def _parse_raw_subtitle_to_timestamped_text(raw_sub: str, ext: str) -> List[str]:
    """Chuyển đổi nội dung json3 / vtt / srt thành danh sách dòng '[MM:SS - MM:SS] Nội dung'."""
    rust_core = _get_rust_core()
    if rust_core is not None and hasattr(rust_core, "parse_subtitle_to_timestamped_lines"):
        try:
            res = rust_core.parse_subtitle_to_timestamped_lines(raw_sub, ext)
            if isinstance(res, list):
                return [str(x) for x in res]
        except Exception:
            pass

    lines: List[str] = []
    if ext == "json3" or raw_sub.strip().startswith("{"):
        try:
            data = json.loads(raw_sub)
            events = data.get("events", [])
            for ev in events:
                segs = ev.get("segs")
                if not segs:
                    continue
                txt = "".join(s.get("utf8", "") for s in segs).replace("\n", " ").strip()
                if not txt or txt == "\n":
                    continue
                start_ms = int(ev.get("tStartMs", 0))
                dur_ms = int(ev.get("dDurationMs", 2000))
                s_sec = start_ms / 1000.0
                e_sec = (start_ms + dur_ms) / 1000.0
                lines.append(f"[{s_sec:.1f}s - {e_sec:.1f}s] {txt}")
            return lines
        except Exception:
            pass

    # Fallback parse VTT / SRT
    blocks = re.split(r"\n\s*\n", raw_sub.strip())
    time_pat = re.compile(r"(\d+:)?(\d{2}):(\d{2})[.,](\d{3})\s*-->\s*(\d+:)?(\d{2}):(\d{2})[.,](\d{3})")

    def _to_sec(h: Optional[str], m: str, s: str, ms: str) -> float:
        hours = int(h.rstrip(":")) if h else 0
        return hours * 3600 + int(m) * 60 + int(s) + int(ms) / 1000.0

    for b in blocks:
        b_lines = [l.strip() for l in b.splitlines() if l.strip()]
        if not b_lines:
            continue
        m = None
        text_start_idx = 0
        for idx, l in enumerate(b_lines):
            m = time_pat.search(l)
            if m:
                text_start_idx = idx + 1
                break
        if m and text_start_idx < len(b_lines):
            s_sec = _to_sec(m.group(1), m.group(2), m.group(3), m.group(4))
            e_sec = _to_sec(m.group(5), m.group(6), m.group(7), m.group(8))
            txt = " ".join(b_lines[text_start_idx:])
            txt = re.sub(r"<[^>]+>", "", txt).strip()
            if txt:
                lines.append(f"[{s_sec:.1f}s - {e_sec:.1f}s] {txt}")

    return lines

