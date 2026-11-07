"""Viral Packaging module: generates high-CTR titles, 3s hooks, SEO descriptions, and conversion CTA comments."""
from __future__ import annotations

import re
from dataclasses import asdict, dataclass, field
from typing import Dict, List, Optional
from .video_auditor import VideoMetadata


@dataclass
class VideoPackage:
    video_path: str
    filename: str
    target_format: str  # "shorts", "reels", "long_form"
    youtube_title: str
    facebook_caption: str
    hooks_3s: List[Dict[str, str]]
    youtube_description: str
    pinned_comment: str
    recommended_tags: List[str]
    thumbnail_concept: str
    affiliate_placeholder: str

    def to_dict(self) -> dict:
        return asdict(self)


class ViralPackager:
    """Creates algorithmic-ready metadata and high-converting marketing copy."""

    def __init__(self, default_niche: str = "Công nghệ & AI", affiliate_url: Optional[str] = None):
        self.default_niche = default_niche
        self.affiliate_url = affiliate_url or "https://link.bio/your-best-tools"

    def clean_name_to_topic(self, filename: str) -> str:
        stem = re.sub(r"[_\-]+", " ", filename.rsplit(".", 1)[0])
        # Bỏ các hậu tố render
        stem = re.sub(r"(rendered|edited|cut|merge|output|final|\d+x\d+)", "", stem, flags=re.IGNORECASE)
        stem = " ".join(stem.split()).strip()
        return stem.title() if stem else "Kiến Thức Thực Chiến"

    def generate_hooks(self, topic: str) -> List[Dict[str, str]]:
        return [
            {
                "type": "Curiosity Gap (Kích Thích Tò Mò)",
                "hook_text": f"Bạn có biết bí mật về {topic} mà 99% người dùng chưa từng nhận ra?",
                "visual_cue": "Cận cảnh vào chi tiết bất ngờ, zoom in nhanh 1.2x trong 1.5 giây đầu.",
            },
            {
                "type": "Pain Point & Urgency (Đánh Vào Nỗi Đau)",
                "hook_text": f"Đừng tiếp tục làm {topic} theo cách cũ nếu bạn không muốn lãng phí hàng giờ mỗi ngày!",
                "visual_cue": "Biểu tượng cảnh báo đỏ ⚠️, text overlay chữ hoa màu vàng nền đen nổi bật.",
            },
            {
                "type": "Practical Shortcut (Đòn Bẩy Nhanh)",
                "hook_text": f"3 bước làm chủ {topic} cực mượt mà ai cũng có thể làm được ngay hôm nay.",
                "visual_cue": "Hiển thị đếm số 1-2-3 dạng motion graphics với âm thanh 'pop'.",
            },
        ]

    def create_package(self, meta: VideoMetadata, niche: Optional[str] = None, affiliate_link: Optional[str] = None) -> VideoPackage:
        active_niche = niche or self.default_niche
        aff_link = affiliate_link or self.affiliate_url
        topic = self.clean_name_to_topic(meta.filename)

        is_short = meta.duration_sec <= 60.0 and meta.aspect_ratio == "9:16"
        target_format = "shorts" if is_short else ("reels" if meta.duration_sec <= 60.0 else "long_form")

        hooks = self.generate_hooks(topic)

        # YouTube Title (CTR focused, <= 60 chars)
        if target_format in ("shorts", "reels"):
            yt_title = f"{topic}: Bí Mật Giúp Bạn Tiết Kiệm Hàng Giờ! #Shorts"
            if len(yt_title) > 65:
                yt_title = f"{topic}: Tuyệt Chiêu Đột Phá! #Shorts"
        else:
            yt_title = f"Hướng Dẫn Chi Tiết: Làm Chủ {topic} Từ A-Z (Cập Nhật Mới Nhất)"

        # Facebook Caption
        fb_caption = (
            f"🔥 Bạn đã biết tuyệt chiêu về {topic} này chưa?\n\n"
            f"💡 Áp dụng ngay để tăng tốc độ xử lý và bứt phá hiệu suất công việc.\n"
            f"👇 Xem chi tiết bên dưới & bình luận góc nhìn của bạn nhé!\n\n"
            f"#SubVideo #KienThuc #CongNghe #{topic.replace(' ', '')} #ReelsVN"
        )

        # SEO Description
        yt_desc = (
            f"🚀 Trong video này, chúng ta sẽ cùng khám phá bí kíp về: {topic}.\n\n"
            f"📌 NỘI DUNG CHÍNH:\n"
            f"00:00 - Điểm mấu chốt 99% người bỏ lỡ\n"
            f"00:15 - Hướng dẫn từng bước thực chiến\n"
            f"00:35 - Bí quyết tối ưu chuyển đổi\n\n"
            f"🎁 TÀI NGUYÊN & CÔNG CỤ ĐƯỢC NHẮC ĐẾN:\n"
            f"👉 Nhận trọn bộ công cụ & link ưu đãi độc quyền tại: {aff_link}\n\n"
            f"🔔 Đừng quên bấm Đăng Ký kênh & Bật Chuông để không bỏ lỡ video mới nhất!\n\n"
            f"#Shorts #{topic.replace(' ', '')} #CongNghe #KiemTienOnline"
        )

        # Pinned Comment (High-Conversion CTA)
        pinned_comment = (
            f"👇 Trọn bộ công cụ & ưu đãi độc quyền về {topic} mình để tại đây nhé:\n"
            f"👉 Link nhận ngay: {aff_link}\n\n"
            f"💬 Bạn thấy cách này thế nào? Để lại câu hỏi bên dưới mình sẽ giải đáp 100%!"
        )

        tags = [
            topic.lower(),
            f"hướng dẫn {topic.lower()}",
            "công nghệ ai",
            "tối ưu video",
            "sub video",
            "kiếm tiền online",
            "mẹo hay",
        ]

        thumb_concept = (
            f"Hình ảnh tương phản cao. Bên trái: biểu cảm ngạc nhiên; Bên phải: kết quả nổi bật của {topic}. "
            f"Chữ đè lớn (tối đa 3 từ): 'BÍ MẬT NÀY?' với viền đen font sans dày."
        )

        return VideoPackage(
            video_path=meta.path,
            filename=meta.filename,
            target_format=target_format,
            youtube_title=yt_title,
            facebook_caption=fb_caption,
            hooks_3s=hooks,
            youtube_description=yt_desc,
            pinned_comment=pinned_comment,
            recommended_tags=tags,
            thumbnail_concept=thumb_concept,
            affiliate_placeholder=aff_link,
        )

