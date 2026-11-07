#!/usr/bin/env python3
"""
Auto Schedule Assistant:
Supercharges manual and automated platform scheduling for YouTube Studio and Facebook Meta Business Suite.
1. Highlights the video and thumbnail in macOS Finder (open -R)
2. Copies Title/Description directly to the macOS clipboard (pbcopy)
3. Opens and focuses the exact upload page on Chrome
4. Displays the exact date & time to pick in the platform's Schedule dropdown.
"""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
from pathlib import Path

MATRIX_FILE = Path(__file__).resolve().parent / "scheduled_publishing_matrix.json"


def copy_to_clipboard(text: str) -> None:
    p = subprocess.Popen(["pbcopy"], stdin=subprocess.PIPE)
    p.communicate(text.encode("utf-8"))


def reveal_in_finder(file_path: Path | str) -> None:
    p = Path(file_path).resolve()
    if p.exists():
        subprocess.run(["open", "-R", str(p)], check=False)


def open_browser_upload(platform: str) -> None:
    yt_url = "https://studio.youtube.com/channel/UCdbdp8mm7bPSQpqz4c2UUxg/videos/upload?d=pt"
    fb_url = "https://business.facebook.com/latest/composer?page_id=61595704244456"

    if "YouTube" in platform:
        subprocess.run(["open", yt_url], check=False)
    if "Facebook" in platform:
        subprocess.run(["open", fb_url], check=False)


def handle_slot(slot: dict) -> None:
    print("\n" + "=" * 70)
    print(f"🎬 ĐANG HỖ TRỢ LẬP LỊCH: SLOT {slot['slot_id']:02d} — {slot['topic_id'].upper()}")
    print("=" * 70)
    print(f"📅 Ngày xuất bản: {slot['scheduled_date']} | Khung giờ vàng: {slot['scheduled_time']}")
    print(f"🌐 Nền tảng: {slot['platform']} ({slot['format']})")
    print(f"📁 Tệp video: {slot['video_path']}")
    print(f"🖼️ Tệp thumbnail: {slot['thumbnail_path']}")
    print("-" * 70)

    # 1. Reveal in Finder
    if slot["video_path"]:
        print("📂 [1/3] Đang bôi đen tệp video trong Finder để kéo thả ...")
        reveal_in_finder(slot["video_path"])

    # 2. Copy Title to clipboard
    title = slot["title_youtube"]
    copy_to_clipboard(title)
    print("📋 [2/3] Đã copy TIÊU ĐỀ vào Clipboard (Chỉ cần bấm Cmd+V để dán)!")
    print(f"  👉 Tiêu đề: \"{title}\"")

    # 3. Open Upload Page
    print("🌐 [3/3] Đang mở giao diện tải lên & lập lịch trên trình duyệt ...")
    open_browser_upload(slot["platform"])

    print("\n" + "-" * 70)
    print("⚡ CÁC BƯỚC THỰC HIỆN TRONG 10 GIÂY:")
    print("  1. Kéo tệp video đang bôi đen trong Finder thả vào cửa sổ Chrome.")
    print("  2. Bấm Cmd+V vào ô 'Tiêu đề' (Title).")
    print(f"  3. Sang bước 'Chế độ hiển thị' (Visibility) -> Chọn 'Lên lịch' (Schedule).")
    print(f"  4. Chọn Ngày: {slot['scheduled_date']} | Giờ: {slot['scheduled_time']} -> Bấm 'LÊN LỊCH'!")
    print("=" * 70)


def main():
    parser = argparse.ArgumentParser(description="Auto Schedule Assistant for YouTube & Facebook")
    parser.add_argument("--slot", type=int, default=1, help="Số thứ tự slot cần lập lịch (1 - 15)")
    parser.add_argument("--today", action="store_true", help="Lập lịch toàn bộ slot cho ngày hôm nay (Slot 1, 2, 3)")
    parser.add_argument("--list", action="store_true", help="Liệt kê toàn bộ 15 slot trong tuần")

    args = parser.parse_args()

    if not MATRIX_FILE.exists():
        print("⚠️ Chưa tìm thấy ma trận lập lịch. Đang tạo mới ...")
        from platform_scheduler import main as gen_matrix
        gen_matrix()

    with open(MATRIX_FILE, "r", encoding="utf-8") as f:
        matrix = json.load(f)

    if args.list:
        print("\n📋 DANH SÁCH 15 SLOT XUẤT BẢN TRONG 7 NGÀY:")
        for s in matrix:
            print(f"  [Slot {s['slot_id']:02d}] {s['scheduled_date']} {s['scheduled_time']} | {s['topic_id']} ({s['format']})")
        return

    if args.today:
        today_slots = [s for s in matrix if s["day_number"] == 1]
        for s in today_slots:
            handle_slot(s)
            input("\n👉 Bấm Enter để tiếp tục slot kế tiếp...")
        return

    slot_target = next((s for s in matrix if s["slot_id"] == args.slot), None)
    if not slot_target:
        print(f"❌ Không tìm thấy Slot {args.slot}. Vui lòng chọn từ 1 đến {len(matrix)}.")
        sys.exit(1)

    handle_slot(slot_target)


if __name__ == "__main__":
    main()

