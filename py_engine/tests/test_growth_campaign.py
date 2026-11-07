"""Tests for Growth Campaign & 7-Day Monetization Engine."""
import json
import tempfile
from pathlib import Path
from unittest.mock import MagicMock

import pytest

from engine.features.growth_campaign import (
    CampaignScheduler,
    MetricsTracker,
    VideoAuditor,
    VideoMetadata,
    ViralPackager,
)
from engine.features.growth_campaign.growth_cli import run_campaign_pipeline


def test_video_auditor_classification_and_scoring():
    auditor = VideoAuditor()

    # Giả lập probe cho 1 video dọc 9:16 tối ưu (30s)
    auditor.probe_file = MagicMock(
        return_value={
            "format": {"duration": "32.5", "bit_rate": "2500000"},
            "streams": [
                {"codec_type": "video", "width": 1080, "height": 1920, "r_frame_rate": "30/1"},
                {"codec_type": "audio", "codec_name": "aac"},
            ],
        }
    )

    with tempfile.NamedTemporaryFile(suffix=".mp4") as tmp:
        meta = auditor.audit_file(tmp.name)
        assert meta.duration_sec == 32.5
        assert meta.aspect_ratio == "9:16"
        assert meta.format_category == "shorts_reels"
        assert meta.viral_score >= 90
        assert meta.has_audio is True


def test_video_auditor_needs_reformat():
    auditor = VideoAuditor()

    # Video ngắn 16:9 (ngang) cần đổi tỷ lệ
    auditor.probe_file = MagicMock(
        return_value={
            "format": {"duration": "45.0", "bit_rate": "3000000"},
            "streams": [
                {"codec_type": "video", "width": 1920, "height": 1080, "r_frame_rate": "30/1"},
                {"codec_type": "audio", "codec_name": "aac"},
            ],
        }
    )

    with tempfile.NamedTemporaryFile(suffix=".mp4") as tmp:
        meta = auditor.audit_file(tmp.name)
        assert meta.format_category == "needs_reformat"
        assert any("Canvas Studio" in r for r in meta.recommendations)


def test_viral_packaging():
    packager = ViralPackager(affiliate_url="https://shope.ee/test-deal")
    meta = VideoMetadata(
        path="/mock/path/ai_workflow_automation.mp4",
        filename="ai_workflow_automation.mp4",
        duration_sec=35.0,
        width=1080,
        height=1920,
        aspect_ratio="9:16",
        fps=30.0,
        bitrate_kbps=2500,
        has_audio=True,
        format_category="shorts_reels",
        viral_score=95,
        recommendations=[],
    )

    pkg = packager.create_package(meta)
    assert pkg.target_format == "shorts"
    assert "Ai Workflow Automation" in pkg.youtube_title
    assert "#Shorts" in pkg.youtube_title
    assert len(pkg.hooks_3s) == 3
    assert "https://shope.ee/test-deal" in pkg.pinned_comment
    assert "https://shope.ee/test-deal" in pkg.youtube_description


def test_campaign_scheduler():
    packager = ViralPackager()
    meta1 = VideoMetadata(
        path="/mock/v1.mp4",
        filename="video_one.mp4",
        duration_sec=30.0,
        width=1080,
        height=1920,
        aspect_ratio="9:16",
        fps=30.0,
        bitrate_kbps=2000,
        has_audio=True,
        format_category="shorts_reels",
        viral_score=90,
    )
    meta2 = VideoMetadata(
        path="/mock/v2.mp4",
        filename="video_two_deep_dive.mp4",
        duration_sec=420.0,
        width=1920,
        height=1080,
        aspect_ratio="16:9",
        fps=30.0,
        bitrate_kbps=4000,
        has_audio=True,
        format_category="long_form",
        viral_score=85,
    )

    pkgs = [packager.create_package(meta1), packager.create_package(meta2)]
    scheduler = CampaignScheduler()
    schedules = scheduler.build_schedule(pkgs)

    assert len(schedules) == 7
    assert schedules[0].day_number == 1
    assert len(schedules[0].publish_slots) >= 2

    # Verify Day 5 features Long-form video slot
    day_5 = schedules[4]
    assert day_5.day_number == 5
    assert any("Long-Form" in p for slot in day_5.publish_slots for p in slot.platforms)

    with tempfile.TemporaryDirectory() as tmp_dir:
        json_path = Path(tmp_dir) / "sched.json"
        md_path = Path(tmp_dir) / "sched.md"
        scheduler.export_json(schedules, json_path)
        scheduler.export_markdown(schedules, md_path)

        assert json_path.exists()
        assert md_path.exists()
        with open(json_path, "r", encoding="utf-8") as f:
            data = json.load(f)
            assert len(data) == 7


def test_metrics_tracker():
    with tempfile.TemporaryDirectory() as tmp_dir:
        persist = Path(tmp_dir) / "metrics.json"
        tracker = MetricsTracker(persistence_file=persist)

        # Day 1: Breakthrough performance
        rep1 = tracker.log_metrics(
            day=1,
            views_yt=1500,
            views_fb=1200,
            watch_hours=25.0,
            subs=45,
            followers=60,
            aff_clicks=35,
            revenue_vnd=250000.0,
            retention_pct=72.5,
        )
        assert rep1.status == "breakthrough"
        assert rep1.total_views == 2700

        # Day 2: Needs adjustment
        rep2 = tracker.log_metrics(
            day=2,
            views_yt=300,
            views_fb=200,
            watch_hours=5.0,
            subs=5,
            followers=8,
            aff_clicks=2,
            revenue_vnd=0.0,
            retention_pct=42.0,
        )
        assert rep2.status == "needs_adjustment"

        summary = tracker.get_summary()
        assert summary["days_recorded"] == 2
        assert summary["total_views"] == 3200
        assert summary["total_revenue_vnd"] == 250000.0

        # Reload tracker from disk
        tracker_reloaded = MetricsTracker(persistence_file=persist)
        assert len(tracker_reloaded.daily_records) == 2


def test_growth_cli_pipeline_e2e(monkeypatch):
    # Mock probe to return valid video metadata for any temporary mp4
    def mock_probe(self, path):
        return {
            "format": {"duration": "30.0", "bit_rate": "2000000"},
            "streams": [
                {"codec_type": "video", "width": 1080, "height": 1920, "r_frame_rate": "30/1"},
                {"codec_type": "audio", "codec_name": "aac"},
            ],
        }

    monkeypatch.setattr(VideoAuditor, "probe_file", mock_probe)

    with tempfile.TemporaryDirectory() as tmp_dir:
        src_folder = Path(tmp_dir) / "videos"
        src_folder.mkdir()
        (src_folder / "clip_01.mp4").write_bytes(b"\x00" * 100)
        (src_folder / "clip_02.mp4").write_bytes(b"\x00" * 100)

        out_dir = Path(tmp_dir) / "output"
        res = run_campaign_pipeline(
            folder_path=src_folder,
            channel_url="https://youtube.com/@test",
            page_url="https://facebook.com/test",
            affiliate_url="https://shope.ee/test",
            niche="AI Tools",
            output_dir=out_dir,
        )

        assert res["status"] == "ready"
        assert res["video_count"] == 2
        assert Path(res["schedule_json"]).exists()
        assert Path(res["manifest_markdown"]).exists()
        assert Path(res["metrics_json"]).exists()

