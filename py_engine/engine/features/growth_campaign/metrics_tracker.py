"""Metrics Tracker module: monitors daily growth, retention rates, and affiliate cashflow with adaptive diagnosis."""
from __future__ import annotations

import json
from dataclasses import asdict, dataclass, field
from pathlib import Path
from typing import Dict, List, Optional


@dataclass
class MetricReport:
    day_number: int
    views_youtube: int
    views_facebook: int
    total_views: int
    watch_time_hours: float
    new_subscribers: int
    new_followers: int
    affiliate_clicks: int
    affiliate_revenue_vnd: float
    retention_rate_pct: float
    status: str  # "on_track", "needs_adjustment", "breakthrough"
    recommendations: List[str] = field(default_factory=list)

    def to_dict(self) -> dict:
        return asdict(self)


class MetricsTracker:
    """Tracks and evaluates operational KPIs across the 7-day period."""

    def __init__(self, persistence_file: Optional[Path | str] = None):
        self.persistence_file = Path(persistence_file).resolve() if persistence_file else None
        self.daily_records: Dict[int, MetricReport] = {}
        if self.persistence_file and self.persistence_file.exists():
            self._load()

    def log_metrics(
        self,
        day: int,
        views_yt: int,
        views_fb: int,
        watch_hours: float,
        subs: int,
        followers: int,
        aff_clicks: int,
        revenue_vnd: float,
        retention_pct: float,
    ) -> MetricReport:
        total_views = views_yt + views_fb
        recs: List[str] = []

        # Chẩn đoán trạng thái
        if retention_pct >= 70.0 and total_views >= 2000:
            status = "breakthrough"
            recs.append("Video giữ chân xuất sắc (>70%). Lập tức sản xuất phần 2 (Part 2) trong vòng 24h.")
        elif retention_pct < 50.0:
            status = "needs_adjustment"
            recs.append("Retention thấp (<50%). Cắt bỏ phần giới thiệu dài dòng, đẩy thẳng vào hook gay cấn ở 0-3s.")
        else:
            status = "on_track"
            recs.append("Kênh đang tăng trưởng ổn định. Tiếp tục duy trì tần suất 2-3 clip/ngày.")

        if total_views > 1000 and aff_clicks < 10:
            recs.append("Lượt xem tốt nhưng click affiliate thấp. Di chuyển CTA lên sớm hơn và dùng câu kêu gọi hấp dẫn hơn.")

        if revenue_vnd > 0:
            recs.append(f"Ghi nhận doanh thu thực tế {revenue_vnd:,.0f} VNĐ! Tiếp tục đẩy mạnh chủ đề này.")

        report = MetricReport(
            day_number=day,
            views_youtube=views_yt,
            views_facebook=views_fb,
            total_views=total_views,
            watch_time_hours=round(watch_hours, 2),
            new_subscribers=subs,
            new_followers=followers,
            affiliate_clicks=aff_clicks,
            affiliate_revenue_vnd=revenue_vnd,
            retention_rate_pct=round(retention_pct, 1),
            status=status,
            recommendations=recs,
        )

        self.daily_records[day] = report
        if self.persistence_file:
            self._save()
        return report

    def get_summary(self) -> dict:
        total_views = sum(r.total_views for r in self.daily_records.values())
        total_watch_hours = sum(r.watch_time_hours for r in self.daily_records.values())
        total_subs = sum(r.new_subscribers for r in self.daily_records.values())
        total_followers = sum(r.new_followers for r in self.daily_records.values())
        total_clicks = sum(r.affiliate_clicks for r in self.daily_records.values())
        total_revenue = sum(r.affiliate_revenue_vnd for r in self.daily_records.values())

        return {
            "days_recorded": len(self.daily_records),
            "total_views": total_views,
            "total_watch_hours": round(total_watch_hours, 2),
            "total_subscribers": total_subs,
            "total_followers": total_followers,
            "total_affiliate_clicks": total_clicks,
            "total_revenue_vnd": total_revenue,
            "youtube_monetization_progress_pct": round(min(100.0, (total_watch_hours / 4000.0) * 100), 2),
            "facebook_monetization_progress_pct": round(min(100.0, ((total_watch_hours * 60) / 60000.0) * 100), 2),
        }

    def _save(self) -> None:
        if not self.persistence_file:
            return
        self.persistence_file.parent.mkdir(parents=True, exist_ok=True)
        data = {str(k): v.to_dict() for k, v in self.daily_records.items()}
        with open(self.persistence_file, "w", encoding="utf-8") as f:
            json.dump(data, f, ensure_ascii=False, indent=2)

    def _load(self) -> None:
        try:
            with open(self.persistence_file, "r", encoding="utf-8") as f:
                data = json.load(f)
            for k, v in data.items():
                self.daily_records[int(k)] = MetricReport(**v)
        except Exception as e:
            print(f"[MetricsTracker] Không thể đọc file lịch sử: {e}")

