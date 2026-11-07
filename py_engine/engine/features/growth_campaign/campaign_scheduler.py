"""Campaign Scheduler module: organizes video packages into a 7-day viral growth and monetization roadmap."""
from __future__ import annotations

import json
from dataclasses import asdict, dataclass, field
from pathlib import Path
from typing import Any, Dict, List, Optional
from .viral_packaging import VideoPackage


@dataclass
class PublishSlot:
    slot_time: str
    platforms: List[str]
    package_filename: Optional[str]
    title: str
    cta_link: str
    action_items: List[str] = field(default_factory=list)

    def to_dict(self) -> dict:
        return asdict(self)


@dataclass
class DailySchedule:
    day_number: int
    day_title: str
    strategic_objective: str
    monetization_milestone: str
    target_kpi: str
    publish_slots: List[PublishSlot] = field(default_factory=list)
    daily_checklist: List[str] = field(default_factory=list)

    def to_dict(self) -> dict:
        return asdict(self)


class CampaignScheduler:
    """Schedules content and operational milestones over a 7-day sprint."""

    DAY_TEMPLATES = [
        {
            "day": 1,
            "title": "Tối Ưu Nhận Diện & Phát Pháo Đợt Đầu (Batch 1)",
            "objective": "Chuẩn hóa Avatar/Banner/Bio, phát hành 2 video ngắn đầu tiên để khởi động phễu thuật toán.",
            "monetization": "Tạo Link Bio/Affiliate và chèn sẵn vào bio trang và bio kênh.",
            "kpi": "500 - 1.000 views, 20 subs/followers, 100% bio/channel link hoạt động.",
            "checklist": [
                "Đồng bộ ảnh đại diện và ảnh bìa trên YouTube & Facebook Fanpage.",
                "Đăng video 1 lúc 11:30 (Shorts + Reel song song).",
                "Đăng video 2 lúc 19:30 (Shorts + Reel song song).",
                "Ghim bình luận chứa link ưu đãi/affiliate trong 5 phút đầu sau khi đăng.",
            ],
        },
        {
            "day": 2,
            "title": "A/B Testing Hook 3s & Đo Lường Tỷ Lệ Giữ Chân",
            "objective": "Kiểm tra 2 phong cách mở đầu (Curiosity vs Pain Point) để tối ưu Retention Rate > 70%.",
            "monetization": "Theo dõi tỷ lệ nhấp (CTR) vào link affiliate qua UTM parameters.",
            "kpi": "1.500 - 3.000 views tổng, tỷ lệ lướt qua (Swiped away) < 35%.",
            "checklist": [
                "Xem tab Analytics để xem retention 3 giây đầu của Batch 1.",
                "Áp dụng Hook B (Cảnh báo sai lầm) cho video đăng buổi trưa.",
                "Áp dụng Hook A (Bí mật chưa kể) cho video đăng buổi tối.",
                "Chia sẻ clip vào 2 nhóm Facebook cộng đồng ngách liên quan.",
            ],
        },
        {
            "day": 3,
            "title": "Kích Hoạt Phễu Dòng Tiền & Pinned Comment Loop",
            "objective": "Tăng cường tương tác hai chiều và kích thích hành vi click chuyển đổi tạo doanh thu.",
            "monetization": "Ghi nhận những chuyển đổi hoặc lead đăng ký đầu tiên từ affiliate/inbox.",
            "kpi": "3.000 - 5.000 views, 50 - 100 clicks link affiliate, 10+ comment hỏi mua/hỏi tài liệu.",
            "checklist": [
                "Trả lời 100% comment của khán giả trong 60 phút đầu.",
                "Đưa ra câu hỏi kích thích thảo luận trong Pinned Comment.",
                "Đăng 1 bài Post tương tác dạng bình chọn (Poll) trên YouTube Community.",
                "Cập nhật CTA ngắn gọn, hấp dẫn hơn nếu tỷ lệ click chưa đạt.",
            ],
        },
        {
            "day": 4,
            "title": "Khai Thác Quán Tính Viral & Sản Xuất 'Part 2'",
            "objective": "Đẩy mạnh video có lượng view tăng nhanh nhất bằng cách tung ra phần tiếp theo.",
            "monetization": "Tận dụng độ tin cậy tăng cao để đẩy sản phẩm giá trị cao hơn.",
            "kpi": "5.000 - 10.000 views, xuất hiện video chạm mốc đề xuất của thuật toán Shorts/Reels.",
            "checklist": [
                "Xác định video Top 1 trong 3 ngày qua.",
                "Sản xuất ngay video 'Part 2' giải quyết câu hỏi khán giả để lại nhiều nhất.",
                "Gắn tính năng 'Related Video' trên Shorts trỏ trực tiếp về Part 1 và ngược lại.",
                "Tạo Danh sách phát (Playlist) để người xem cày liên tục.",
            ],
        },
        {
            "day": 5,
            "title": "Đột Phá Video Dài (Long-Form) Cày Giờ Xem",
            "objective": "Tung video 16:9 chất lượng cao để tích lũy nhanh giờ xem cho mốc 4.000 giờ YPP.",
            "monetization": "Chèn lời kêu gọi tài trợ/affiliate trực tiếp vào phút thứ 2 và phút thứ 5 trong video.",
            "kpi": "Tích lũy 100 - 300 giờ xem hợp lệ, giữ chân trung bình > 40% cho video 8 phút.",
            "checklist": [
                "Render video dài bằng Sub-Video (tổng hợp kiến thức sâu hoặc review trọn vẹn).",
                "Thiết kế Thumbnail tương phản cao với dưới 4 chữ đè nổi bật.",
                "Công chiếu (Premiere) hoặc đăng vào khung giờ tối 20:00.",
                "Đăng 1 Shorts teaser cắt từ khoảnh khắc gay cấn nhất để kéo traffic sang full video.",
            ],
        },
        {
            "day": 6,
            "title": "Tối Ưu Hóa Tìm Kiếm (SEO Đa Nền Tảng) & Giữ Chân",
            "objective": "Xây dựng tệp traffic thụ động bền vững từ YouTube Search & Facebook Search.",
            "monetization": "Đón đầu những người dùng có ý định mua sắm cao (High Buyer Intent).",
            "kpi": "Xuất hiện trong Top 5 kết quả tìm kiếm cho 3 từ khóa ngách chính.",
            "checklist": [
                "Rà soát tiêu đề, mô tả và tag của toàn bộ các video đã đăng.",
                "Chèn từ khóa dài (Long-tail keywords) vào 2 dòng đầu của mô tả.",
                "Kiểm tra lại toàn bộ link affiliate xem có link nào bị gãy/lỗi không.",
                "Đăng 1 Story / Reels ngắn giải đáp thắc mắc thường gặp.",
            ],
        },
        {
            "day": 7,
            "title": "Tổng Kết ROI, Đối Soát Doanh Thu & Bàn Giao Quy Trình",
            "objective": "Đo lường toàn diện kết quả chiến dịch 7 ngày và thiết lập tự động hóa dài hạn.",
            "monetization": "Chốt số liệu hoa hồng affiliate/lead thực tế và tiến độ cán mốc YPP/Meta In-Stream.",
            "kpi": "Báo cáo tăng trưởng tổng kết, ROI dương từ chi phí sản xuất, kênh đạt đà tăng trưởng tự nhiên.",
            "checklist": [
                "Xuất báo cáo tổng kết chỉ số: View, Follower, Watch hours, Affiliate Revenue.",
                "Đánh giá nội dung nào hoạt động tốt nhất để nhân bản công thức.",
                "Lập lịch đăng tự động cho tuần tiếp theo bằng các video còn lại trong kho.",
                "Chuẩn bị hồ sơ đăng ký AdSense/In-Stream Ads khi chạm các mốc quy định.",
            ],
        },
    ]

    def build_schedule(self, packages: List[VideoPackage]) -> List[DailySchedule]:
        schedules: List[DailySchedule] = []
        pkg_count = len(packages)

        for tmpl in self.DAY_TEMPLATES:
            d_num = tmpl["day"]
            slots: List[PublishSlot] = []

            # Phân bổ video vào các slot
            if pkg_count > 0:
                idx1 = ((d_num - 1) * 2) % pkg_count
                idx2 = ((d_num - 1) * 2 + 1) % pkg_count

                p1 = packages[idx1]
                slots.append(
                    PublishSlot(
                        slot_time="11:30",
                        platforms=["YouTube Shorts", "Facebook Reels"],
                        package_filename=p1.filename,
                        title=p1.youtube_title,
                        cta_link=p1.affiliate_placeholder,
                        action_items=[
                            f"Lựa chọn hook: '{p1.hooks_3s[0]['hook_text']}'",
                            "Ghim ngay comment chứa CTA trong vòng 5 phút đầu.",
                        ],
                    )
                )

                if d_num == 5:
                    # Ngày 5: slot tối ưu cho Long-Form Video
                    long_pkg = next((p for p in packages if p.target_format == "long_form"), p1)
                    slots.append(
                        PublishSlot(
                            slot_time="20:00",
                            platforms=["YouTube Long-Form", "Facebook Watch"],
                            package_filename=long_pkg.filename,
                            title=long_pkg.youtube_title,
                            cta_link=long_pkg.affiliate_placeholder,
                            action_items=[
                                "Đăng kèm Thumbnail tương phản cao và mô tả đầy đủ timestamps.",
                                "Gắn thẻ End Screen trỏ đến playlist.",
                            ],
                        )
                    )
                else:
                    p2 = packages[idx2]
                    slots.append(
                        PublishSlot(
                            slot_time="19:30",
                            platforms=["YouTube Shorts", "Facebook Reels"],
                            package_filename=p2.filename,
                            title=p2.youtube_title,
                            cta_link=p2.affiliate_placeholder,
                            action_items=[
                                f"Lựa chọn hook: '{p2.hooks_3s[1]['hook_text']}'",
                                "Chia sẻ link vào 2 nhóm cộng đồng Facebook uy tín.",
                            ],
                        )
                    )

            day_sched = DailySchedule(
                day_number=d_num,
                day_title=tmpl["title"],
                strategic_objective=tmpl["objective"],
                monetization_milestone=tmpl["monetization"],
                target_kpi=tmpl["kpi"],
                publish_slots=slots,
                daily_checklist=tmpl["checklist"],
            )
            schedules.append(day_sched)

        return schedules

    def export_json(self, schedules: List[DailySchedule], output_path: Path | str) -> str:
        path = Path(output_path).resolve()
        path.parent.mkdir(parents=True, exist_ok=True)
        data = [s.to_dict() for s in schedules]
        with open(path, "w", encoding="utf-8") as f:
            json.dump(data, f, ensure_ascii=False, indent=2)
        return str(path)

    def export_markdown(self, schedules: List[DailySchedule], output_path: Path | str) -> str:
        path = Path(output_path).resolve()
        path.parent.mkdir(parents=True, exist_ok=True)

        lines = [
            "# Lịch Trình Tác Chiến 7 Ngày: Kéo View, Follow & Tạo Dòng Tiền Thật",
            "",
            "> Bản kế hoạch xuất bản và hành động hàng ngày tối ưu thuật toán đa nền tảng.",
            "",
        ]

        for s in schedules:
            lines.append(f"## 📅 Ngày {s.day_number}: {s.day_title}")
            lines.append(f"- **Mục tiêu chiến lược**: {s.strategic_objective}")
            lines.append(f"- **Mốc kiếm tiền**: {s.monetization_milestone}")
            lines.append(f"- **Chỉ số KPI kỳ vọng**: {s.target_kpi}")
            lines.append("")
            lines.append("### Khung giờ xuất bản:")
            for slot in s.publish_slots:
                lines.append(f"#### ⏰ {slot.slot_time} | Nền tảng: {', '.join(slot.platforms)}")
                lines.append(f"- **Tiêu đề đề xuất**: {slot.title}")
                lines.append(f"- **Video sử dụng**: `{slot.package_filename}`")
                lines.append(f"- **Link CTA chuyển đổi**: {slot.cta_link}")
                if slot.action_items:
                    lines.append("- **Hành động tức thì**:")
                    for act in slot.action_items:
                        lines.append(f"  - {act}")
                lines.append("")
            lines.append("### Checklist công việc:")
            for chk in s.daily_checklist:
                lines.append(f"- [ ] {chk}")
            lines.append("\n---\n")

        content = "\n".join(lines)
        with open(path, "w", encoding="utf-8") as f:
            f.write(content)
        return str(path)

