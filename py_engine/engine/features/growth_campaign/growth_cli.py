"""Growth Campaign CLI: Audits videos, creates viral metadata, builds a 7-day schedule, and sets up monetization tracking."""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

from engine.paths import ROOT_DIR
from .video_auditor import VideoAuditor
from .viral_packaging import ViralPackager
from .campaign_scheduler import CampaignScheduler
from .metrics_tracker import MetricsTracker


def run_campaign_pipeline(
    folder_path: Path | str,
    channel_url: str = "",
    page_url: str = "",
    affiliate_url: str = "",
    niche: str = "Công Nghệ & AI Tối Ưu",
    output_dir: Path | str | None = None,
) -> dict:
    folder = Path(folder_path).resolve()
    if not folder.is_dir():
        raise NotADirectoryError(f"Thư mục không tồn tại: {folder}")

    out = Path(output_dir).resolve() if output_dir else folder / "growth_campaign"
    out.mkdir(parents=True, exist_ok=True)

    print(f"🚀 [1/4] Đang quét và kiểm toán video trong: {folder} ...")
    auditor = VideoAuditor()
    videos = auditor.audit_folder(folder)

    if not videos:
        print(f"⚠️ Không tìm thấy file video hợp lệ trong {folder}")
        return {"status": "no_videos", "count": 0}

    print(f"✅ Đã kiểm toán thành công {len(videos)} video.")
    for idx, v in enumerate(videos, 1):
        print(f"   [{idx}] {v.filename} ({v.duration_sec}s, {v.aspect_ratio}, Điểm viral: {v.viral_score}/100)")

    print(f"\n⚡ [2/4] Đang tạo bộ siêu dữ liệu Viral & Phễu Kiếm Tiền ...")
    packager = ViralPackager(
        default_niche=niche,
        affiliate_url=affiliate_url or "https://link.bio/sub-video-deals",
    )
    packages = [packager.create_package(v) for v in videos]

    print(f"\n📅 [3/4] Đang thiết lập lịch trình tác chiến 7 ngày ...")
    scheduler = CampaignScheduler()
    schedules = scheduler.build_schedule(packages)

    json_path = out / "campaign_schedule.json"
    md_path = out / "7_day_growth_manifest.md"
    scheduler.export_json(schedules, json_path)
    scheduler.export_markdown(schedules, md_path)
    print(f"✅ Đã xuất lịch trình JSON: {json_path}")
    print(f"✅ Đã xuất bản kế hoạch Markdown: {md_path}")

    print(f"\n📊 [4/4] Khởi tạo hệ thống theo dõi KPI & Dòng tiền ...")
    metrics_file = out / "metrics_log.json"
    tracker = MetricsTracker(persistence_file=metrics_file)

    # Khởi tạo mô phỏng ngày 1 sẵn sàng
    tracker.log_metrics(
        day=1,
        views_yt=0,
        views_fb=0,
        watch_hours=0.0,
        subs=0,
        followers=0,
        aff_clicks=0,
        revenue_vnd=0.0,
        retention_pct=0.0,
    )

    summary = {
        "status": "ready",
        "video_count": len(videos),
        "channel_url": channel_url,
        "page_url": page_url,
        "schedule_json": str(json_path),
        "manifest_markdown": str(md_path),
        "metrics_json": str(metrics_file),
    }

    print("\n🎉 CHIẾN DỊCH 7 NGÀY ĐÃ SẴN SÀNG TRIỂN KHAI!")
    print(f"👉 File kế hoạch: {md_path}")
    return summary


def main():
    parser = argparse.ArgumentParser(description="Sub-Video 7-Day Growth & Monetization Engine")
    parser.add_argument("--folder", type=str, help="Đường dẫn thư mục video")
    parser.add_argument("--channel", type=str, default="", help="Link kênh YouTube")
    parser.add_argument("--page", type=str, default="", help="Link Fanpage Facebook")
    parser.add_argument("--affiliate-url", type=str, default="", help="Link affiliate hoặc landing page bán hàng")
    parser.add_argument("--niche", type=str, default="Công nghệ & AI", help="Chủ đề / Ngách nội dung")
    parser.add_argument("--output", type=str, default=None, help="Thư mục xuất file kế hoạch")
    parser.add_argument("--demo", action="store_true", help="Chạy thử với dữ liệu mẫu trong resources/teachtech/src")

    args = parser.parse_args()

    if args.demo:
        demo_folder = ROOT_DIR / "resources" / "teachtech" / "src"
        if not demo_folder.exists():
            print(f"Demo folder không tồn tại: {demo_folder}")
            sys.exit(1)
        run_campaign_pipeline(
            folder_path=demo_folder,
            channel_url="https://youtube.com/@TechMasterVN",
            page_url="https://facebook.com/TechMasterPage",
            affiliate_url="https://link.bio/demo-tech-tools",
            niche="AI Tools & Lập Trình",
        )
        return

    if not args.folder:
        parser.print_help()
        sys.exit(1)

    run_campaign_pipeline(
        folder_path=args.folder,
        channel_url=args.channel,
        page_url=args.page,
        affiliate_url=args.affiliate_url,
        niche=args.niche,
        output_dir=args.output,
    )


if __name__ == "__main__":
    main()

