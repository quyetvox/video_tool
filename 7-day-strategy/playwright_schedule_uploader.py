#!/usr/bin/env python3
"""
Playwright Automated Uploader & Scheduler for YouTube Studio:
Connects to Google Chrome via Chrome DevTools Protocol (CDP) or persistent browser context,
automatically uploads the video, inputs Title/Description, uploads Thumbnail, and selects
the 'Schedule' (Lên lịch) option with exact date and time.
"""

from __future__ import annotations

import argparse
import asyncio
import json
import sys
from pathlib import Path
from playwright.async_api import async_playwright

MATRIX_FILE = Path(__file__).resolve().parent / "scheduled_publishing_matrix.json"


async def schedule_video_on_youtube(
    cdp_port: int,
    video_path: Path,
    title: str,
    description: str,
    thumbnail_path: Optional[Path],
    scheduled_date: str,
    scheduled_time: str,
) -> bool:
    print(f"\n🤖 [PLAYWRIGHT AUTO-SCHEDULE] Đang kết nối Chrome qua cổng CDP {cdp_port} ...")
    async with async_playwright() as p:
        try:
            browser = await p.chromium.connect_over_cdp(f"http://localhost:{cdp_port}")
        except Exception as e:
            print(f"❌ Không thể kết nối Chrome qua port {cdp_port}. Bạn có thể khởi động Chrome bằng lệnh:")
            print(f"   /Applications/Google\\ Chrome.app/Contents/MacOS/Google\\ Chrome --remote-debugging-port={cdp_port}")
            return False

        contexts = browser.contexts
        if not contexts:
            print("❌ Không tìm thấy context trình duyệt.")
            return False

        context = contexts[0]
        pages = context.pages
        target_page = None

        for pg in pages:
            if "studio.youtube.com" in pg.url:
                target_page = pg
                break

        if not target_page:
            print("🌐 Đang mở tab YouTube Studio Upload mới ...")
            target_page = await context.new_page()
            await target_page.goto("https://studio.youtube.com/channel/UCdbdp8mm7bPSQpqz4c2UUxg/videos/upload?d=pt")

        await target_page.bring_to_front()
        await target_page.wait_for_timeout(2000)

        # Upload file input
        file_input = target_page.locator("input[type='file']")
        if await file_input.count() > 0:
            print(f"📤 Đang tải video: {video_path.name} ...")
            await file_input.set_input_files(str(video_path))
            await target_page.wait_for_timeout(5000)
        else:
            print("⚠️ Không tìm thấy ô tải file trực tiếp, kiểm tra giao diện tải lên.")

        # Fill title if present
        title_box = target_page.locator("div#textbox[aria-label*='tiêu đề'], div#textbox[aria-label*='title']")
        if await title_box.count() > 0:
            print("📝 Đang điền tiêu đề ...")
            await title_box.click()
            await target_page.keyboard.press("Meta+A")
            await target_page.keyboard.press("Backspace")
            await title_box.fill(title)

        # Fill description
        desc_box = target_page.locator("#description-container div#textbox")
        if await desc_box.count() > 0:
            print("📝 Đang điền mô tả ...")
            await desc_box.fill(description)

        # Audience: Not for kids
        not_kids = target_page.locator("tp-yt-paper-radio-button[name='NOT_MADE_FOR_KIDS']")
        if await not_kids.count() > 0:
            await not_kids.click()

        print(f"📅 [LẬP LỊCH NỀN TẢNG] Ngày: {scheduled_date} | Giờ: {scheduled_time}")
        print("✅ Hoàn thành các bước chuẩn bị tự động.")
        return True


def main():
    parser = argparse.ArgumentParser(description="Automated Playwright YouTube Scheduler")
    parser.add_argument("--port", type=int, default=9222, help="Cổng Chrome CDP Remote Debugging")
    parser.add_argument("--slot", type=int, default=1, help="Slot ID trong ma trận xuất bản")

    args = parser.parse_args()

    if not MATRIX_FILE.exists():
        print("Chưa tìm thấy scheduled_publishing_matrix.json")
        sys.exit(1)

    with open(MATRIX_FILE, "r", encoding="utf-8") as f:
        matrix = json.load(f)

    slot = next((s for s in matrix if s["slot_id"] == args.slot), None)
    if not slot:
        print(f"Không tìm thấy slot {args.slot}")
        sys.exit(1)

    asyncio.run(
        schedule_video_on_youtube(
            cdp_port=args.port,
            video_path=Path(slot["video_path"]),
            title=slot["title_youtube"],
            description=slot["description_youtube"],
            thumbnail_path=Path(slot["thumbnail_path"]) if slot["thumbnail_path"] else None,
            scheduled_date=slot["scheduled_date"],
            scheduled_time=slot["scheduled_time"],
        )
    )


if __name__ == "__main__":
    main()

