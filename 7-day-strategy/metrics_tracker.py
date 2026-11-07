#!/usr/bin/env python3
"""
Interactive Metrics Tracker for 7-Day Strategy.
Logs daily view, subscriber, watch time, and affiliate earnings to track
real platform monetization progress.
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

# Add py_engine to sys.path
ENGINE_DIR = Path(__file__).resolve().parent.parent / "py_engine"
if str(ENGINE_DIR) not in sys.path:
    sys.path.insert(0, str(ENGINE_DIR))

from engine.features.growth_campaign import MetricsTracker

DASHBOARD_FILE = Path(__file__).resolve().parent / "metrics_dashboard.json"


def display_dashboard(tracker: MetricsTracker):
    summary = tracker.get_summary()
    print("=" * 65)
    print("📊 BẢNG THEO DÕI TĂNG TRƯỞNG & DÒNG TIỀN (7-DAY DASHBOARD)")
    print("=" * 65)
    print(f"📅 Số ngày đã ghi nhận: {summary['days_recorded']}/7 ngày")
    print(f"👀 Tổng lượt xem (YouTube + Facebook): {summary['total_views']:,} views")
    print(f"⏱️ Tổng giờ xem tích lũy: {summary['total_watch_hours']:.1f} giờ")
    print(f"👥 Subscribers YouTube mới: +{summary['total_subscribers']}")
    print(f"👍 Fanpage Followers mới: +{summary['total_followers']}")
    print(f"🔗 Số lượt click link Affiliate/Lead: {summary['total_affiliate_clicks']} clicks")
    print(f"💰 Doanh thu thực tế đã ghi nhận: {summary['total_revenue_vnd']:,.0f} VNĐ")
    print("-" * 65)
    print("🎯 TIẾN ĐỘ BẬT KIẾM TIỀN NỀN TẢNG (MONETIZATION ELIGIBILITY):")
    print(f"  - YouTube YPP (Mục tiêu 4.000 giờ): {summary['youtube_monetization_progress_pct']}%")
    print(f"  - Facebook In-Stream (Mục tiêu 60.000 phút): {summary['facebook_monetization_progress_pct']}%")
    print("=" * 65)


def main():
    parser = argparse.ArgumentParser(description="7-Day Growth Metrics Tracker")
    parser.add_argument("--day", type=int, help="Ngày ghi nhận (1-7)")
    parser.add_argument("--yt-views", type=int, default=0, help="Lượt xem YouTube")
    parser.add_argument("--fb-views", type=int, default=0, help="Lượt xem Facebook")
    parser.add_argument("--watch-hours", type=float, default=0.0, help="Số giờ xem (Watch Hours)")
    parser.add_argument("--subs", type=int, default=0, help="Số subscribers mới")
    parser.add_argument("--followers", type=int, default=0, help="Số followers mới")
    parser.add_argument("--clicks", type=int, default=0, help="Số click affiliate")
    parser.add_argument("--revenue", type=float, default=0.0, help="Doanh thu VNĐ")
    parser.add_argument("--retention", type=float, default=65.0, help="Tỷ lệ giữ chân trung bình (%)")
    parser.add_argument("--show", action="store_true", help="Hiển thị tổng quan dashboard")

    args = parser.parse_args()
    tracker = MetricsTracker(persistence_file=DASHBOARD_FILE)

    if args.day:
        rep = tracker.log_metrics(
            day=args.day,
            views_yt=args.yt_views,
            views_fb=args.fb_views,
            watch_hours=args.watch_hours,
            subs=args.subs,
            followers=args.followers,
            aff_clicks=args.clicks,
            revenue_vnd=args.revenue,
            retention_pct=args.retention,
        )
        print(f"\n✅ Đã ghi nhận số liệu Ngày {args.day}!")
        print(f"  - Trạng thái: {rep.status.upper()}")
        print(f"  - Tổng view ngày: {rep.total_views:,}")
        for r in rep.recommendations:
            print(f"  👉 Khuyến nghị: {r}")

    display_dashboard(tracker)


if __name__ == "__main__":
    main()

