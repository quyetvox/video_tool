#!/usr/bin/env python3
"""
Automated Batch Shorts Renderer for Sub-Video.
Scans /Users/voquyt/Desktop/release-video/make-video for *_9x16.html files and
renders them to 1080x1920 MP4 with AI voiceover and burned rhythmic subtitles.
"""

from __future__ import annotations

import argparse
import subprocess
import sys
from pathlib import Path

# Add py_engine to sys.path
ENGINE_DIR = Path(__file__).resolve().parent.parent / "py_engine"
if str(ENGINE_DIR) not in sys.path:
    sys.path.insert(0, str(ENGINE_DIR))

# pyrefly: ignore[missing-import]
from engine.paths import ROOT_DIR


def render_short(
    html_path: Path,
    output_path: Path,
    script_path: Path | None = None,
    voice: str = "vi-VN-HoaiMyNeural",
    speed: float = 1.0,
    lang: str = "vi",
    fps: int = 24,
) -> bool:
    html_to_mp4_bin = ENGINE_DIR / "engine" / "features" / "render" / "html_to_mp4.py"
    cmd = [
        sys.executable,
        str(html_to_mp4_bin),
        "-i",
        str(html_path),
        "-o",
        str(output_path),
        "--res",
        "1080x1920",
        "--fps",
        str(fps),
        "--voice",
        voice,
        "--speed",
        str(speed),
        "--lang",
        lang,
        "--burn-subtitles",
    ]

    if script_path and script_path.exists():
        cmd.extend(["--script", str(script_path)])

    print(f"🎬 Đang render: {html_path.name} -> {output_path.name} ...")
    res = subprocess.run(cmd, env={"PYTHONPATH": str(ENGINE_DIR)})
    return res.returncode == 0


def main():
    parser = argparse.ArgumentParser(description="Render 9:16 Shorts/Reels from HTML scenes")
    parser.add_argument("--base-dir", type=str, default="/Users/voquyt/Desktop/release-video/make-video")
    parser.add_argument("--topic", type=str, default=None, help="Tên thư mục chủ đề cụ thể (e.g. api_gateway)")
    parser.add_argument("--voice", type=str, default="vi-VN-HoaiMyNeural", help="Giọng đọc TTS AI")
    parser.add_argument("--speed", type=float, default=1.0, help="Tốc độ đọc")
    parser.add_argument("--dry-run", action="store_true", help="Chỉ liệt kê các file 9:16 HTML có thể render")

    args = parser.parse_args()
    base = Path(args.base_dir).resolve()

    if not base.is_dir():
        print(f"❌ Thư mục không tồn tại: {base}")
        sys.exit(1)

    topics = [base / args.topic] if args.topic else sorted(base.iterdir())
    candidates = []

    for t in topics:
        if not t.is_dir() or t.name.endswith("_audio"):
            continue
        html_9x16 = list(t.glob("*9x16*.html"))
        if not html_9x16:
            continue

        scripts = list(t.glob("*narration_script-vi.txt")) or list(t.glob("*narration_script.txt")) or list(t.glob("*.txt"))
        script_file = scripts[0] if scripts else None

        for h in html_9x16:
            out_name = h.stem + "_rendered.mp4"
            out_file = t / out_name
            candidates.append((h, script_file, out_file))

    print(f"🔍 Tìm thấy {len(candidates)} cảnh 9:16 HTML:")
    for h, s, o in candidates:
        status = "✅ Đã render" if o.exists() else "⏳ Chưa render"
        s_name = s.name if s else "Không có script"
        print(f"  - [{status}] {h.parent.name}/{h.name} (Script: {s_name})")

    if args.dry_run:
        return

    success_count = 0
    for h, s, o in candidates:
        if o.exists():
            print(f"⏩ Đã tồn tại {o.name}, bỏ qua.")
            continue
        ok = render_short(h, o, s, voice=args.voice, speed=args.speed)
        if ok:
            success_count += 1

    print(f"\n🎉 Hoàn thành! Đã render thành công {success_count} video mới.")


if __name__ == "__main__":
    main()

