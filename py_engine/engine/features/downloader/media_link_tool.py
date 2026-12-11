#!/usr/bin/env python3
"""
Media Link Tool
===============
Universal Video URL Prober & Downloader for Sub-Video.
Supports YouTube, TikTok, Douyin, Facebook, Bilibili, and direct CDN/MP4 URLs.

Usage:
    python media_link_tool.py probe <url>
    python media_link_tool.py download <url> --out-dir <dir> [--filename <custom_name>]
"""

from __future__ import annotations

try:
    from engine.paths import ENGINE_DIR as _ENGINE_DIR
except ModuleNotFoundError:
    import sys as _sys
    from pathlib import Path as _P
    _sys.path.insert(0, str(next(p.parent for p in _P(__file__).resolve().parents if p.name == "engine")))
    from engine.paths import ENGINE_DIR as _ENGINE_DIR
import argparse
import json
import os
import re
import sys
import time
from pathlib import Path
from typing import Any
import urllib.parse
import urllib.request
import ssl
import shutil

try:
    import yt_dlp
    HAS_YT_DLP = True
except ImportError:
    HAS_YT_DLP = False

try:
    import requests
    HAS_REQUESTS = True
    _ORIG_REQUESTS_HEAD = requests.head
except ImportError:
    HAS_REQUESTS = False
    _ORIG_REQUESTS_HEAD = None


def _get_rust_core():
    if os.environ.get("SUBVIDEO_DISABLE_RUST") == "1":
        return None
    try:
        import sub_video_rust as _mod
        return _mod
    except ImportError:
        return None


def find_ffmpeg() -> str | None:
    """Find ffmpeg binary location across macOS, Windows and portable paths."""
    candidates = [
        "/opt/homebrew/bin/ffmpeg",
        "/usr/local/bin/ffmpeg",
        os.path.expanduser("~/.local/bin/ffmpeg"),
    ]
    # Check project/app bundled bin directory
    engine_dir = _ENGINE_DIR  # py_engine
    project_root = engine_dir.parent
    candidates.extend([
        str(project_root / "bin" / "ffmpeg"),
        str(project_root / "bin" / "ffmpeg.exe"),
        str(engine_dir / "bin" / "ffmpeg"),
        str(engine_dir / "bin" / "ffmpeg.exe"),
    ])
    which_ffmpeg = shutil.which("ffmpeg")
    if which_ffmpeg:
        candidates.append(which_ffmpeg)

    for c in candidates:
        if c and Path(c).is_file() and os.access(c, os.X_OK):
            # Prepend directory to PATH so subprocesses inherit it
            p_dir = str(Path(c).parent)
            current_path = os.environ.get("PATH", "")
            if p_dir not in current_path.split(os.pathsep):
                os.environ["PATH"] = f"{p_dir}{os.pathsep}{current_path}"
            return c
    return None


def sanitize_filename(name: str, max_len: int = 80) -> str:
    """Sanitize title to a safe file name across Windows and macOS."""
    name = name.strip()
    # Remove control characters and illegal filename characters
    name = re.sub(r'[\\/*?:"<>|]', '_', name)
    # Remove newlines / tabs
    name = re.sub(r'[\r\n\t]+', ' ', name).strip()
    if not name:
        name = f"video_{int(time.time())}"
    if len(name) > max_len:
        name = name[:max_len].strip()
    return name


def format_bytes(n: float | int | None) -> str:
    if not n or n <= 0:
        return "0 KB"
    for unit in ("B", "KB", "MB", "GB"):
        if n < 1024:
            return f"{n:.1f} {unit}"
        n /= 1024
    return f"{n:.1f} TB"


def format_speed(speed: float | None) -> str:
    if not speed or speed <= 0:
        return "-- MB/s"
    return f"{speed / (1024 * 1024):.1f} MB/s"


def format_eta(eta: int | float | None) -> str:
    if eta is None or eta < 0:
        return "--:--"
    m, s = divmod(int(eta), 60)
    h, m = divmod(m, 60)
    if h > 0:
        return f"{h:02d}:{m:02d}:{s:02d}"
    return f"{m:02d}:{s:02d}"


def is_direct_media_url(url: str) -> bool:
    """Check if URL points directly to a video file."""
    clean_url = url.split('?')[0].lower()
    return clean_url.endswith(('.mp4', '.mov', '.mkv', '.webm', '.m4v', '.flv', '.ts'))


def normalize_douyin_url(url: str) -> str:
    """Normalize Douyin user/modal/share URLs into canonical /video/<id> URLs for yt-dlp."""
    try:
        parsed = urllib.parse.urlparse(url)
        host = (parsed.netloc or "").lower()
    except Exception:
        return url

    if "douyin.com" not in host and "iesdouyin.com" not in host:
        return url

    target_url = url
    if "v.douyin.com" in host:
        try:
            ctx = ssl.create_default_context()
            ctx.check_hostname = False
            ctx.verify_mode = ssl.CERT_NONE
            req = urllib.request.Request(
                url,
                headers={"User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36"},
            )
            with urllib.request.urlopen(req, timeout=6, context=ctx) as resp:
                if resp.geturl():
                    target_url = resp.geturl()
        except Exception:
            pass

    match = re.search(r'(?:video/|share/video/|note/|modal_id=|aweme_id=|vid=)(\d{18,20})', target_url)
    if match:
        return f"https://www.douyin.com/video/{match.group(1)}"
    return target_url


def _is_cookie_error(err_msg: str) -> bool:
    lower = err_msg.lower()
    return "fresh cookies" in lower or "sign in" in lower or "cookies" in lower


def _format_probe_error(err_msg: str, url: str) -> str:
    lower = err_msg.lower()
    if "douyin.com" in url.lower() and _is_cookie_error(err_msg):
        return (
            "Douyin yêu cầu cookie trình duyệt mới để xác thực. "
            "Vui lòng mở douyin.com trên Chrome/Edge/Firefox (không cần đăng nhập) rồi thử lại."
        )
    if "Private video" in err_msg:
        return "Video ở chế độ riêng tư, không thể truy cập"
    if "Video unavailable" in err_msg:
        return "Video không tồn tại hoặc đã bị gỡ bỏ"
    if "Sign in" in err_msg:
        return "Video yêu cầu đăng nhập tài khoản để xem"
    if "timed out" in lower:
        return "Kết nối quá hạn khi kiểm tra video"
    return err_msg


def extract_douyin_channel_id(url: str) -> str | None:
    """Return sec_user_id if URL is a Douyin channel/user profile link without a specific video ID."""
    try:
        parsed = urllib.parse.urlparse(url)
        host = (parsed.netloc or "").lower()
    except Exception:
        return None
    if "douyin.com" not in host:
        return None
    if re.search(r'(?:video/|share/video/|note/|modal_id=|aweme_id=|vid=)(\d{18,20})', url):
        return None
    m = re.search(r'/user/([^/?#]+)', parsed.path or "")
    return m.group(1) if m else None


def _collect_douyin_cookie_headers() -> list[str]:
    """Build Cookie header strings from local cookiefile or browser cookies with Douyin entries."""
    headers: list[str] = []
    for opt in _iter_douyin_cookie_opts():
        if "cookiesfrombrowser" in opt and HAS_YT_DLP and hasattr(yt_dlp, "cookies"):
            browser = opt["cookiesfrombrowser"][0]
            try:
                jar = yt_dlp.cookies.extract_cookies_from_browser(browser)
                pairs = [f"{ck.name}={ck.value}" for ck in jar if "douyin" in (ck.domain or "")]
                if pairs:
                    headers.append("; ".join(pairs))
            except Exception:
                continue
        elif "cookiefile" in opt:
            try:
                import http.cookiejar as cj
                jar = cj.MozillaCookieJar(opt["cookiefile"])
                jar.load(ignore_discard=True, ignore_expires=True)
                pairs = [f"{ck.name}={ck.value}" for ck in jar if "douyin" in (ck.domain or "")]
                if pairs:
                    headers.append("; ".join(pairs))
            except Exception:
                continue
    return headers


def _extract_aweme_video_item(aweme: dict[str, Any]) -> dict[str, Any] | None:
    """Extract normalized video metadata & highest-bitrate stream URL from an aweme_list item."""
    v = aweme.get("video") or {}
    stream_url = ""
    bit_rates = v.get("bit_rate") or []
    if isinstance(bit_rates, list) and bit_rates:
        sorted_br = sorted(bit_rates, key=lambda b: b.get("bit_rate") or 0, reverse=True)
        for br in sorted_br:
            urls = (br.get("play_addr") or {}).get("url_list") or []
            if urls and urls[0]:
                stream_url = str(urls[0])
                break
    if not stream_url:
        for key in ("play_addr", "download_addr"):
            urls = (v.get(key) or {}).get("url_list") or []
            if urls and urls[0]:
                stream_url = str(urls[0])
                break
    if not stream_url:
        return None
    if stream_url.startswith("//"):
        stream_url = f"https:{stream_url}"
    else:
        stream_url = re.sub(r'^http://', 'https://', stream_url, flags=re.IGNORECASE)

    aweme_id = str(aweme.get("aweme_id") or "")
    title = (aweme.get("desc") or "").strip() or (f"douyin_{aweme_id}" if aweme_id else "Douyin Video")
    duration_ms = v.get("duration") or aweme.get("duration") or 0
    duration = float(duration_ms) / 1000.0 if float(duration_ms) > 1000 else float(duration_ms)
    cover_urls = (v.get("cover") or {}).get("url_list") or []
    thumbnail = str(cover_urls[0]) if cover_urls else ""

    return {
        "aweme_id": aweme_id,
        "title": title,
        "duration": duration,
        "thumbnail": thumbnail,
        "stream_url": stream_url,
        "raw_url": stream_url,
    }


def probe_douyin_channel(url: str, sec_user_id: str, max_count: int = 100) -> dict[str, Any]:
    """Fetch video list from a Douyin user/channel profile URL using browser/file cookies."""
    cookie_headers = _collect_douyin_cookie_headers()
    if not cookie_headers:
        return {
            "success": False,
            "error": (
                "Kênh Douyin yêu cầu cookie trình duyệt để lấy danh sách video. "
                "Vui lòng mở douyin.com trên Chrome/Edge/Firefox rồi thử lại, "
                "hoặc chạy scripts/download-douyin.js trong Console để xuất file .txt."
            ),
            "raw_url": url,
        }

    ctx = ssl.create_default_context()
    ctx.check_hostname = False
    ctx.verify_mode = ssl.CERT_NONE

    videos: list[dict[str, Any]] = []
    last_err = ""

    for cookie_hdr in cookie_headers:
        videos = []
        max_cursor = 0
        has_more = True
        page_errors = 0

        while has_more and len(videos) < max_count and page_errors < 3:
            api_url = (
                "https://www.douyin.com/aweme/v1/web/aweme/post/"
                f"?device_platform=webapp&aid=6383&channel=channel_pc_web"
                f"&sec_user_id={urllib.parse.quote(sec_user_id)}"
                f"&max_cursor={max_cursor}&count=20&version_code=170400&version_name=17.4.0"
            )
            req = urllib.request.Request(
                api_url,
                headers={
                    "Accept": "application/json, text/plain, */*",
                    "Referer": f"https://www.douyin.com/user/{sec_user_id}",
                    "Cookie": cookie_hdr,
                    "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36",
                },
            )
            try:
                with urllib.request.urlopen(req, timeout=10, context=ctx) as resp:
                    payload = json.loads(resp.read().decode("utf-8", errors="replace"))
            except Exception as e:
                last_err = str(e)
                page_errors += 1
                if "403" in last_err or "401" in last_err:
                    break
                time.sleep(1.0)
                continue

            aweme_list = payload.get("aweme_list")
            if not isinstance(aweme_list, list):
                break

            for aweme in aweme_list:
                item = _extract_aweme_video_item(aweme)
                if item:
                    videos.append(item)
                    if len(videos) >= max_count:
                        break

            has_more = bool(payload.get("has_more"))
            next_cursor = payload.get("max_cursor") or 0
            if not next_cursor or next_cursor == max_cursor:
                break
            max_cursor = next_cursor
            if has_more and len(videos) < max_count:
                time.sleep(0.5)

        if videos:
            break

    if not videos:
        return {
            "success": False,
            "error": (
                "Không thể lấy danh sách video từ kênh Douyin (cookie hết hạn hoặc bị chặn). "
                "Vui lòng mở lại trang kênh trên Chrome/Edge/Firefox rồi thử lại, "
                "hoặc dùng scripts/download-douyin.js trong Console để xuất file .txt."
            ),
            "raw_url": url,
        }

    return {
        "success": True,
        "is_channel": True,
        "sec_user_id": sec_user_id,
        "title": f"Kênh Douyin ({len(videos)} video)",
        "duration": 0.0,
        "thumbnail": videos[0].get("thumbnail", ""),
        "stream_url": videos[0].get("stream_url", ""),
        "videos": videos,
        "raw_url": url,
    }


def _iter_douyin_cookie_opts() -> list[dict[str, Any]]:
    """Return candidate yt-dlp cookie options from local cookie files or browsers with Douyin cookies."""
    opts_list: list[dict[str, Any]] = []
    cookie_candidates = [
        os.environ.get("SUBVIDEO_DOUYIN_COOKIES", ""),
        str(_ENGINE_DIR.parent / "resources" / "douyin_cookies.txt"),
        str(Path.home() / ".sub-video" / "douyin_cookies.txt"),
    ]
    for path_str in cookie_candidates:
        if path_str and Path(path_str).is_file():
            opts_list.append({"cookiefile": path_str})

    if HAS_YT_DLP and hasattr(yt_dlp, "cookies") and hasattr(yt_dlp.cookies, "extract_cookies_from_browser"):
        for browser in ("chrome", "edge", "firefox", "brave", "chromium"):
            try:
                jar = yt_dlp.cookies.extract_cookies_from_browser(browser)
                if any("douyin" in (ck.domain or "") for ck in jar):
                    opts_list.append({"cookiesfrombrowser": (browser,)})
            except Exception:
                continue
    return opts_list


def probe_direct_url(url: str) -> dict[str, Any]:
    """Fallback probe for direct media link using HTTP HEAD."""
    try:
        parsed = urllib.parse.urlparse(url)
        path = parsed.path
        filename = Path(path).name if path else f"video_{int(time.time())}.mp4"
        title = Path(filename).stem or "Direct Video"

        duration = 0.0
        content_length = 0

        rust_core = _get_rust_core()
        if (
            rust_core is not None
            and hasattr(rust_core, "probe_range_support")
            and (not HAS_REQUESTS or requests.head is _ORIG_REQUESTS_HEAD)
        ):
            try:
                probe_res = rust_core.probe_range_support(url)
                if isinstance(probe_res, dict):
                    if probe_res.get("success") is False:
                        raise RuntimeError(probe_res.get("error") or "probe_range_support failed")
                    content_length = int(probe_res.get("content_length") or probe_res.get("size_bytes") or 0)
                    supports_range = bool(probe_res.get("supports_range", probe_res.get("accept_ranges", False)))
                elif isinstance(probe_res, (tuple, list)) and len(probe_res) == 2:
                    supports_range = bool(probe_res[0])
                    content_length = int(probe_res[1] or 0)
                elif isinstance(probe_res, (tuple, list)) and len(probe_res) >= 3:
                    if not probe_res[0]:
                        raise RuntimeError("probe_range_support returned failure")
                    supports_range = bool(probe_res[1])
                    content_length = int(probe_res[2] or 0)
                else:
                    raise ValueError("Unexpected probe_range_support result")

                return {
                    "success": True,
                    "title": title,
                    "duration": duration,
                    "thumbnail": "",
                    "stream_url": url,
                    "raw_url": url,
                    "size_bytes": content_length,
                    "supports_range": supports_range,
                }
            except Exception:
                pass

        if HAS_REQUESTS:
            resp = requests.head(url, timeout=10, allow_redirects=True)
            content_length = int(resp.headers.get("content-length", 0))
        else:
            ctx = ssl.create_default_context()
            ctx.check_hostname = False
            ctx.verify_mode = ssl.CERT_NONE
            req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
            with urllib.request.urlopen(req, timeout=10, context=ctx) as response:
                content_length = int(response.headers.get("content-length", 0))

        return {
            "success": True,
            "title": title,
            "duration": duration,
            "thumbnail": "",
            "stream_url": url,
            "raw_url": url,
            "size_bytes": content_length,
        }
    except Exception as e:
        return {
            "success": False,
            "error": f"Không thể kiểm tra link trực tiếp: {str(e)}",
            "raw_url": url,
        }


def _launch_douyin_browser(p):
    """Launch headless Chromium cross-platform (bundled Playwright or system Chrome/Edge)."""
    launch_args = ["--disable-blink-features=AutomationControlled"]
    try:
        return p.chromium.launch(headless=True, args=launch_args)
    except Exception:
        for channel in ("chrome", "msedge"):
            try:
                return p.chromium.launch(headless=True, channel=channel, args=launch_args)
            except Exception:
                continue
        raise


def _probe_douyin_with_playwright(orig_url: str, target_url: str) -> dict[str, Any] | None:
    """Fallback Douyin prober using Playwright when yt-dlp lacks fresh signed cookies."""
    try:
        from playwright.sync_api import sync_playwright
    except ImportError:
        return None

    ua = (
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) "
        "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36"
    )
    video_urls: list[str] = []
    audio_urls: list[str] = []
    progressive_urls: list[str] = []
    title = ""
    duration = 0.0

    try:
        with sync_playwright() as p:
            browser = _launch_douyin_browser(p)
            try:
                ctx = browser.new_context(
                    user_agent=ua,
                    locale="zh-CN",
                    viewport={"width": 1280, "height": 800},
                )
                ctx.add_init_script(
                    'Object.defineProperty(navigator, "webdriver", {get: () => undefined})'
                )
                page = ctx.new_page()

                def on_req(req):
                    u = req.url
                    if "douyinvod.com" not in u or "uuu_265" in u:
                        return
                    if "media-audio-" in u:
                        if u not in audio_urls:
                            audio_urls.append(u)
                    elif "media-video-" in u or "tos-cn-vd-" in u:
                        if u not in video_urls:
                            video_urls.append(u)
                    elif u not in progressive_urls:
                        progressive_urls.append(u)

                page.on("request", on_req)
                urls_to_try = [orig_url] if orig_url == target_url else [orig_url, target_url]
                for nav_url in urls_to_try:
                    page.goto(nav_url, wait_until="domcontentloaded", timeout=25000)
                    deadline = time.time() + 8.0
                    while time.time() < deadline:
                        if (video_urls and audio_urls) or progressive_urls:
                            page.wait_for_timeout(800)
                            break
                        page.wait_for_timeout(300)
                    if video_urls or progressive_urls:
                        break

                try:
                    dur_val = page.evaluate(
                        '() => { const v = document.querySelector("video"); return (v && Number.isFinite(v.duration)) ? v.duration : 0; }'
                    )
                    if dur_val and dur_val > 0:
                        duration = float(dur_val)
                except Exception:
                    pass

                try:
                    raw_desc = page.evaluate(
                        '() => { const el = document.querySelector(\'[data-e2e="video-desc"]\') || document.querySelector("h1"); return el ? el.innerText : ""; }'
                    )
                    title = (raw_desc or "").strip().splitlines()[0] if raw_desc else ""
                except Exception:
                    title = ""
                if not title:
                    try:
                        pt = (page.title() or "").strip()
                        title = re.sub(r"\s*-\s*抖音\s*$", "", pt).strip()
                    except Exception:
                        title = ""
            finally:
                browser.close()
    except Exception:
        return None

    stream_url = ""
    audio_url = ""
    if video_urls and audio_urls:
        stream_url = video_urls[0]
        audio_url = audio_urls[0]
    elif progressive_urls:
        stream_url = progressive_urls[0]
    elif video_urls:
        stream_url = video_urls[0]

    if not stream_url:
        return None

    return {
        "success": True,
        "title": title or "Douyin Video",
        "duration": duration,
        "thumbnail": "",
        "stream_url": stream_url,
        "audio_url": audio_url,
        "http_headers": {
            "Referer": "https://www.douyin.com/",
            "User-Agent": ua,
        },
        "raw_url": orig_url,
        "source": "playwright_douyin",
    }


def _run_ytdlp_with_douyin_cookies(url: str, base_opts: dict[str, Any], action):
    """Run a yt-dlp action, retrying with Douyin browser/file cookies if needed."""
    try:
        with yt_dlp.YoutubeDL(base_opts) as ydl:
            return action(ydl)
    except Exception as first_err:
        if "douyin.com" not in url.lower() or not _is_cookie_error(str(first_err)):
            raise
        last_err = first_err
        for extra_opts in _iter_douyin_cookie_opts():
            merged_opts = {**base_opts, **extra_opts}
            try:
                with yt_dlp.YoutubeDL(merged_opts) as ydl:
                    return action(ydl)
            except Exception as retry_err:
                last_err = retry_err
        raise last_err


def probe_url(url: str) -> dict[str, Any]:
    """Probe video URL metadata and playable CDN stream URL."""
    orig_url = url.strip()
    if not orig_url or not orig_url.startswith("http"):
        return {"success": False, "error": "URL không hợp lệ (phải bắt đầu bằng http:// hoặc https://)"}

    channel_id = extract_douyin_channel_id(orig_url)
    if channel_id:
        return probe_douyin_channel(orig_url, channel_id)

    url = normalize_douyin_url(orig_url)

    # Fast path for direct video links
    if is_direct_media_url(url):
        res = probe_direct_url(url)
        if res.get("success"):
            return res

    if not HAS_YT_DLP:
        # Fallback to direct probe if yt_dlp is missing
        return probe_direct_url(url)

    ydl_opts = {
        "quiet": True,
        "no_warnings": True,
        "skip_download": True,
        "extract_flat": False,
        "noplaylist": True,
        "nocheckcertificate": True,
        "prefer_insecure": False,
        "socket_timeout": 12,
    }

    try:
        info = _run_ytdlp_with_douyin_cookies(
            url, ydl_opts, lambda ydl: ydl.extract_info(url, download=False)
        )
        if not info:
            return {"success": False, "error": "Không thể trích xuất thông tin video từ link này", "raw_url": orig_url}

        title = info.get("title") or "Video"
        duration = float(info.get("duration") or 0.0)
        thumbnail = info.get("thumbnail") or ""

        # Resolve direct stream URL and optional audio URL for in-app preview
        stream_url = ""
        audio_url = ""
        formats = info.get("formats", [])

        # 1. Look for progressive MP4 (audio + video together)
        progressive = [
            f for f in formats
            if f.get("ext") == "mp4"
            and f.get("vcodec") != "none"
            and f.get("acodec") != "none"
            and f.get("url")
        ]
        if progressive:
            # Prefer ~720p or highest available resolution
            progressive.sort(key=lambda x: x.get("height") or 0, reverse=True)
            reasonable = [f for f in progressive if (f.get("height") or 0) <= 1080]
            stream_url = (reasonable[0] if reasonable else progressive[0]).get("url", "")

        # 2. Look for HLS / m3u8 if no progressive mp4 found
        if not stream_url:
            hls_formats = [
                f for f in formats
                if (f.get("protocol") or "").startswith("m3u8")
                and f.get("url")
            ]
            if hls_formats:
                hls_formats.sort(key=lambda x: x.get("height") or 0, reverse=True)
                stream_url = hls_formats[0].get("url", "")

        # 3. Look for separated DASH video + audio (e.g. Bilibili, YouTube DASH)
        if not stream_url:
            video_only = [
                f for f in formats
                if f.get("vcodec") != "none"
                and f.get("url")
            ]
            audio_only = [
                f for f in formats
                if f.get("acodec") != "none"
                and f.get("url")
            ]
            if video_only:
                video_only.sort(key=lambda x: x.get("height") or 0, reverse=True)
                # Filter preferred around <= 1080p for smooth streaming preview
                reasonable_v = [f for f in video_only if (f.get("height") or 0) <= 1080]
                stream_url = (reasonable_v[0] if reasonable_v else video_only[0]).get("url", "")

            if audio_only:
                audio_only.sort(key=lambda x: x.get("tbr") or x.get("abr") or 0, reverse=True)
                audio_url = audio_only[0].get("url", "")

        # 4. Fallback: check info['url'] only if it's an actual media URL
        if not stream_url:
            cand = info.get("url", "")
            if cand and cand != url and not cand.endswith(('.html', '.htm', '/')):
                stream_url = cand

        if not stream_url:
            return {"success": False, "error": "Không tìm thấy luồng video trực tiếp để phát", "raw_url": orig_url}

        http_headers = info.get("http_headers", {})
        if "Referer" not in http_headers and "referer" not in http_headers:
            if "bilibili.com" in url:
                http_headers["Referer"] = "https://www.bilibili.com/"

        return {
            "success": True,
            "title": title,
            "duration": duration,
            "thumbnail": thumbnail,
            "stream_url": stream_url,
            "audio_url": audio_url,
            "http_headers": http_headers,
            "raw_url": orig_url,
        }
    except Exception as e:
        if "douyin.com" in url.lower() or "iesdouyin.com" in url.lower():
            pw_res = _probe_douyin_with_playwright(orig_url, url)
            if pw_res and pw_res.get("success"):
                return pw_res
        return {"success": False, "error": _format_probe_error(str(e), url), "raw_url": orig_url}


def download_url(url: str, out_dir: str, custom_filename: str | None = None) -> dict[str, Any]:
    """Download video with realtime progress reporting on stdout."""
    orig_url = url.strip()
    url = normalize_douyin_url(orig_url)
    out_path_dir = Path(out_dir)
    out_path_dir.mkdir(parents=True, exist_ok=True)

    # First probe for title & metadata (pass orig_url so Douyin fallback can open modal/user URL directly)
    probe_info = probe_url(orig_url)
    title = probe_info.get("title") or "video"
    raw_name = custom_filename if custom_filename else title
    safe_name = sanitize_filename(raw_name)

    # Determine unique target filename
    target_file = out_path_dir / f"{safe_name}.mp4"
    if target_file.exists():
        short_hash = f"{int(time.time()) % 10000:04d}"
        target_file = out_path_dir / f"{safe_name}_{short_hash}.mp4"

    if probe_info.get("success") and probe_info.get("source") == "playwright_douyin":
        return _download_playwright_streams(probe_info, target_file)

    if not HAS_YT_DLP and is_direct_media_url(url):
        # Direct download fallback using requests / urllib
        return _download_direct_fallback(url, target_file)

    # Progress hook for yt-dlp
    last_print = 0.0

    def progress_hook(d: dict[str, Any]):
        nonlocal last_print
        status = d.get("status")
        if status == "downloading":
            now = time.time()
            if now - last_print < 0.25:
                return
            last_print = now

            total = d.get("total_bytes") or d.get("total_bytes_estimate") or 0
            downloaded = d.get("downloaded_bytes") or 0
            speed = d.get("speed")
            eta = d.get("eta")

            pct = (downloaded / total * 100.0) if total > 0 else 0.0
            speed_str = format_speed(speed)
            eta_str = format_eta(eta)

            print(f"PROGRESS: {pct:.1f}% | SPEED: {speed_str} | ETA: {eta_str}", flush=True)

        elif status == "finished":
            print(f"PROGRESS: 100.0% | Processing...", flush=True)

    ffmpeg_bin = find_ffmpeg()
    has_ffmpeg = bool(ffmpeg_bin)
    format_spec = "bestvideo[ext=mp4]+bestaudio[ext=m4a]/best[ext=mp4]/best" if has_ffmpeg else "best[ext=mp4]/best"

    ydl_opts = {
        "format": format_spec,
        "outtmpl": str(target_file.with_suffix(".%(ext)s")),
        "merge_output_format": "mp4",
        "quiet": True,
        "no_warnings": True,
        "noplaylist": True,
        "nocheckcertificate": True,
        "prefer_insecure": False,
        "progress_hooks": [progress_hook],
        "socket_timeout": 20,
    }
    if ffmpeg_bin:
        ydl_opts["ffmpeg_location"] = ffmpeg_bin

    try:
        _run_ytdlp_with_douyin_cookies(url, ydl_opts, lambda ydl: ydl.download([url]))

        # Verify output file
        actual_output = target_file
        if not actual_output.exists():
            # Check if ext differed before merge
            candidates = list(out_path_dir.glob(f"{target_file.stem}.*"))
            if candidates:
                actual_output = candidates[0]

        if actual_output.exists() and actual_output.stat().st_size > 0:
            print(f"COMPLETED: {actual_output.resolve()}", flush=True)
            return {
                "success": True,
                "file_path": str(actual_output.resolve()),
                "filename": actual_output.name,
                "title": title,
                "size_bytes": actual_output.stat().st_size,
            }
        else:
            return {"success": False, "error": "File sau khi tải không tồn tại hoặc có dung lượng 0 bytes"}
    except Exception as e:
        err = _format_probe_error(str(e), url)
        print(f"ERROR: {err}", flush=True)
        return {"success": False, "error": f"Lỗi tải video: {err}"}


def _download_playwright_streams(probe_info: dict[str, Any], target_file: Path) -> dict[str, Any]:
    """Download progressive or DASH (video + audio) streams captured via Playwright."""
    stream_url = probe_info.get("stream_url") or ""
    audio_url = probe_info.get("audio_url") or ""
    headers = probe_info.get("http_headers") or {"Referer": "https://www.douyin.com/"}
    title = probe_info.get("title") or target_file.stem

    if not audio_url:
        res = _download_direct_fallback(stream_url, target_file, headers=headers)
        if res.get("success"):
            res["title"] = title
        return res

    ffmpeg_bin = find_ffmpeg()
    if not ffmpeg_bin:
        return {"success": False, "error": "Thiếu ffmpeg để ghép luồng video và âm thanh Douyin"}

    v_tmp = target_file.with_name(f".tmp_{target_file.stem}_v.mp4")
    a_tmp = target_file.with_name(f".tmp_{target_file.stem}_a.m4a")
    try:
        v_res = _download_direct_fallback(
            stream_url, v_tmp, headers=headers, progress_range=(0.0, 80.0), emit_completed=False
        )
        if not v_res.get("success"):
            return v_res

        a_res = _download_direct_fallback(
            audio_url, a_tmp, headers=headers, progress_range=(80.0, 95.0), emit_completed=False
        )
        if not a_res.get("success"):
            return a_res

        print("PROGRESS: 97.0% | Đang ghép hình và tiếng...", flush=True)
        import subprocess
        proc = subprocess.run(
            [
                ffmpeg_bin, "-y",
                "-i", str(v_tmp),
                "-i", str(a_tmp),
                "-c", "copy",
                "-movflags", "+faststart",
                str(target_file),
            ],
            capture_output=True,
            text=True,
            timeout=180,
        )
        if proc.returncode != 0 or not target_file.exists() or target_file.stat().st_size == 0:
            err_tail = (proc.stderr or "").strip().splitlines()[-1:] or ["ffmpeg failed"]
            return {"success": False, "error": f"Lỗi ghép video Douyin: {err_tail[0]}"}

        print("PROGRESS: 100.0% | Done", flush=True)
        print(f"COMPLETED: {target_file.resolve()}", flush=True)
        return {
            "success": True,
            "file_path": str(target_file.resolve()),
            "filename": target_file.name,
            "title": title,
            "size_bytes": target_file.stat().st_size,
        }
    finally:
        for tmp in (v_tmp, a_tmp):
            try:
                if tmp.exists():
                    tmp.unlink()
            except OSError:
                pass


def _download_direct_fallback(
    url: str,
    target_file: Path,
    headers: dict[str, str] | None = None,
    progress_range: tuple[float, float] = (0.0, 100.0),
    emit_completed: bool = True,
) -> dict[str, Any]:
    """Download direct file in chunks with stdout PROGRESS reporting."""
    try:
        ctx = ssl.create_default_context()
        ctx.check_hostname = False
        ctx.verify_mode = ssl.CERT_NONE
        req_headers = {"User-Agent": "Mozilla/5.0"}
        if headers:
            req_headers.update(headers)
        req = urllib.request.Request(url, headers=req_headers)

        p_start, p_end = progress_range
        with urllib.request.urlopen(req, timeout=20, context=ctx) as response:
            total_size = int(response.headers.get("content-length", 0))
            downloaded = 0
            chunk_size = 512 * 1024
            last_print = 0.0
            start_time = time.time()

            with open(target_file, "wb") as out_f:
                while True:
                    chunk = response.read(chunk_size)
                    if not chunk:
                        break
                    out_f.write(chunk)
                    downloaded += len(chunk)

                    now = time.time()
                    if now - last_print > 0.25:
                        last_print = now
                        elapsed = now - start_time
                        speed = downloaded / elapsed if elapsed > 0 else 0
                        eta = (total_size - downloaded) / speed if (speed > 0 and total_size > downloaded) else 0
                        ratio = (downloaded / total_size) if total_size > 0 else 0.0
                        pct = p_start + ratio * (p_end - p_start)
                        print(f"PROGRESS: {pct:.1f}% | SPEED: {format_speed(speed)} | ETA: {format_eta(eta)}", flush=True)

        if emit_completed:
            print(f"PROGRESS: 100.0% | Done", flush=True)
            print(f"COMPLETED: {target_file.resolve()}", flush=True)
        return {
            "success": True,
            "file_path": str(target_file.resolve()),
            "filename": target_file.name,
            "size_bytes": target_file.stat().st_size,
        }
    except Exception as e:
        return {"success": False, "error": f"Lỗi tải file trực tiếp: {str(e)}"}


def main():
    parser = argparse.ArgumentParser(description="Media Link Tool for Sub-Video")
    subparsers = parser.add_subparsers(dest="command", required=True)

    # Probe command
    probe_parser = subparsers.add_parser("probe", help="Probe video URL metadata and CDN stream URL")
    probe_parser.add_argument("url", help="Video URL to probe")
    probe_parser.add_argument("--json", action="store_true", default=True, help="Output single line JSON")

    # Download command
    download_parser = subparsers.add_parser("download", help="Download video URL to directory")
    download_parser.add_argument("url", help="Video URL to download")
    download_parser.add_argument("--out-dir", required=True, help="Destination directory (e.g. resources/<proj>/src/)")
    download_parser.add_argument("--filename", default=None, help="Optional custom base filename")

    args = parser.parse_args()

    if args.command == "probe":
        res = probe_url(args.url)
        print(json.dumps(res, ensure_ascii=False))
        sys.exit(0 if res.get("success") else 1)

    elif args.command == "download":
        res = download_url(args.url, args.out_dir, args.filename)
        if not res.get("success"):
            sys.exit(1)
        sys.exit(0)


if __name__ == "__main__":
    main()
