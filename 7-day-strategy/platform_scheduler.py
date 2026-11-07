#!/usr/bin/env python3
"""
Platform Scheduler Matrix Generator:
Builds the complete 7-day scheduled calendar for YouTube Studio and Facebook Meta Business Suite.
Calculates exact wall-clock publishing timestamps, golden hours, file paths, and metadata.
"""

from __future__ import annotations

import json
from datetime import datetime, timedelta
from pathlib import Path
from typing import Any, Dict, List

BASE_RELEASE = Path("/Users/voquyt/Desktop/release-video/release")
STRATEGY_DIR = Path("/Users/voquyt/Documents/projects/video/Sub-Video/7-day-strategy")

SCHEDULE_PLAN = [
    # --- NGÀY 1 (30/10/2026) ---
    {
        "day_offset": 0,
        "time": "11:30",
        "platform": "YouTube Shorts & Facebook Reels",
        "topic_id": "02_api_gateway_short",
        "format": "Shorts/Reels (9:16)",
        "hook": "Ví von Lễ tân khách sạn: Tại sao hệ thống microservices bắt buộc phải có API Gateway?",
    },
    {
        "day_offset": 0,
        "time": "19:30",
        "platform": "YouTube Shorts & Facebook Reels",
        "topic_id": "01_mcp_explainer_longform",
        "format": "Shorts Teaser",
        "hook": "Tại sao giao thức MCP được ví như cổng USB-C của mọi ứng dụng AI?",
    },
    {
        "day_offset": 0,
        "time": "20:00",
        "platform": "YouTube Long-form",
        "topic_id": "01_mcp_explainer_longform",
        "format": "Long-form (16:9, 7m06s)",
        "hook": "Model Context Protocol (MCP): 'Cổng USB-C' Của Kỷ Nguyên AI | Kiến Trúc & Bảo Mật",
    },
    # --- NGÀY 2 (31/10/2026) ---
    {
        "day_offset": 1,
        "time": "11:30",
        "platform": "YouTube Shorts & Facebook Reels",
        "topic_id": "03_finetuning_vs_rag_longform",
        "format": "Shorts Teaser",
        "hook": "Đừng đem model đi Fine-Tune nếu bạn chưa hiểu rõ điều này...",
    },
    {
        "day_offset": 1,
        "time": "19:30",
        "platform": "YouTube Shorts & Facebook Reels",
        "topic_id": "08_vector_db_semantic_search",
        "format": "Shorts/Reels",
        "hook": "Vector Database Hoạt Động Ra Sao? Tìm Kiếm Ngữ Nghĩa Trong 60 Giây",
    },
    # --- NGÀY 3 (01/11/2026) ---
    {
        "day_offset": 2,
        "time": "11:30",
        "platform": "YouTube Shorts & Facebook Reels",
        "topic_id": "11_llm_inference_infrastructure",
        "format": "Shorts/Reels",
        "hook": "Hạ Tầng Suy Luận LLM: vLLM & PagedAttention Tăng Tốc AI 5 Lần",
    },
    {
        "day_offset": 2,
        "time": "19:30",
        "platform": "YouTube Shorts & Facebook Reels",
        "topic_id": "10_ai_workflow_automation",
        "format": "Shorts/Reels",
        "hook": "AI Workflow Automation: Tự Động Hóa 80% Quy Trình Doanh Nghiệp",
    },
    # --- NGÀY 4 (02/11/2026) ---
    {
        "day_offset": 3,
        "time": "11:30",
        "platform": "YouTube Shorts & Facebook Reels",
        "topic_id": "04_multi_agent_explainer",
        "format": "Shorts/Reels",
        "hook": "Multi-Agent Systems: Khi Nhiều AI Hợp Tác Như Một Đội Ngũ Kỹ Sư",
    },
    {
        "day_offset": 3,
        "time": "19:30",
        "platform": "YouTube Shorts & Facebook Reels",
        "topic_id": "06_prompt_context_harness",
        "format": "Shorts/Reels",
        "hook": "Prompt Context Harness: Bí Mật Kiểm Soát Ngữ Cảnh AI Của Senior Engineer",
    },
    # --- NGÀY 5 (03/11/2026) ---
    {
        "day_offset": 4,
        "time": "11:30",
        "platform": "YouTube Shorts & Facebook Reels",
        "topic_id": "03_finetuning_vs_rag_longform",
        "format": "Shorts Teaser",
        "hook": "So sánh chi phí GPU giữa RAG và Fine-tuning doanh nghiệp",
    },
    {
        "day_offset": 4,
        "time": "20:00",
        "platform": "YouTube Long-form",
        "topic_id": "03_finetuning_vs_rag_longform",
        "format": "Long-form (16:9, 6m32s)",
        "hook": "Fine-Tuning Hay RAG? Bản Thiết Kế Kiến Trúc AI Doanh Nghiệp Toàn Tập",
    },
    # --- NGÀY 6 (04/11/2026) ---
    {
        "day_offset": 5,
        "time": "11:30",
        "platform": "YouTube Shorts & Facebook Reels",
        "topic_id": "12_transformer_attention",
        "format": "Shorts/Reels",
        "hook": "Cơ Chế Attention Của Transformer: Trái Tim Của Toàn Bộ AI Hiện Đại",
    },
    {
        "day_offset": 5,
        "time": "19:30",
        "platform": "YouTube Shorts & Facebook Reels",
        "topic_id": "05_php2shell_explainer",
        "format": "Shorts/Reels",
        "hook": "Từ Upload Ảnh Đến Chiếm Quyền Root Server: Lỗ Hổng Bảo Mật PHP2Shell",
    },
    # --- NGÀY 7 (05/11/2026) ---
    {
        "day_offset": 6,
        "time": "11:30",
        "platform": "YouTube Shorts & Facebook Reels",
        "topic_id": "07_workflow_engine_explainer",
        "format": "Shorts/Reels",
        "hook": "Kiến Trúc Workflow Engine: Xử Lý Hàng Triệu Tác Vụ Phân Tán Bền Bỉ",
    },
    {
        "day_offset": 6,
        "time": "21:00",
        "platform": "Platform Milestone Review",
        "topic_id": "09_ai_security_guardrails",
        "format": "KPI & Revenue Audit",
        "hook": "Đối soát lượt xem, giờ xem YPP, followers và doanh thu affiliate",
    },
]


def build_schedule_matrix(start_date: datetime | None = None) -> List[Dict[str, Any]]:
    base_date = start_date or datetime.now()
    matrix = []

    for idx, item in enumerate(SCHEDULE_PLAN, 1):
        target_day = base_date + timedelta(days=item["day_offset"])
        date_str = target_day.strftime("%Y-%m-%d")
        time_str = item["time"]
        iso_str = f"{date_str}T{time_str}:00+07:00"

        topic_dir = BASE_RELEASE / item["topic_id"]
        meta_file = topic_dir / "metadata.json"
        video_file = topic_dir / f"{item['topic_id']}_video.mp4"
        thumb_file = topic_dir / "thumbnail.png"
        helper_file = topic_dir / "upload_helper.txt"

        meta_data = {}
        if meta_file.exists():
            try:
                with open(meta_file, "r", encoding="utf-8") as f:
                    meta_data = json.load(f)
            except Exception:
                pass

        slot_data = {
            "slot_id": idx,
            "day_number": item["day_offset"] + 1,
            "scheduled_date": date_str,
            "scheduled_time": time_str,
            "scheduled_iso": iso_str,
            "platform": item["platform"],
            "format": item["format"],
            "topic_id": item["topic_id"],
            "hook": item["hook"],
            "video_path": str(video_file) if video_file.exists() else "",
            "thumbnail_path": str(thumb_file) if thumb_file.exists() else "",
            "upload_helper_path": str(helper_file) if helper_file.exists() else "",
            "title_youtube": meta_data.get("title_youtube", item["hook"]),
            "description_youtube": meta_data.get("description_youtube", ""),
            "pinned_comment": meta_data.get("pinned_comment", ""),
            "facebook_caption": meta_data.get("facebook_caption", item["hook"]),
            "tags": meta_data.get("tags", []),
        }
        matrix.append(slot_data)

    return matrix


def export_markdown_guide(matrix: List[Dict[str, Any]], output_path: Path):
    lines = [
        "# LỊCH TRÌNH LẬP LỊCH TỰ ĐỘNG NỀN TẢNG (YOUTUBE & FACEBOOK SCHEDULING)",
        "",
        "> Bản hướng dẫn và ma trận giờ vàng xuất bản bằng tính năng **Lập Lịch (Schedule)** của YouTube Studio và Meta Business Suite.",
        "",
        "---",
        "",
    ]

    for item in matrix:
        lines.append(f"## ⏰ SLOT {item['slot_id']:02d}: Ngày {item['day_number']} — {item['scheduled_date']} lúc {item['scheduled_time']} ({item['platform']})")
        lines.append(f"- **Chủ đề**: `{item['topic_id']}` ({item['format']})")
        lines.append(f"- **Hook mở đầu**: {item['hook']}")
        lines.append(f"- **File Video**: `{item['video_path']}`")
        lines.append(f"- **File Thumbnail**: `{item['thumbnail_path']}`")
        lines.append("")
        lines.append("### 📌 Hướng dẫn lập lịch trên nền tảng:")
        lines.append("1. **Tại YouTube Studio**: Chọn *Tải video lên* -> Kéo thả video -> Điền tiêu đề & mô tả -> Chuyển sang bước 4 *Chế độ hiển thị* -> Tích chọn **Lên lịch (Schedule)** -> Chọn ngày `" + item['scheduled_date'] + "` và giờ `" + item['scheduled_time'] + "` -> Bấm **Lên lịch**.")
        lines.append("2. **Tại Facebook (Meta Business Suite)**: Bấm *Tạo bài viết/Reels* -> Thêm video -> Dán Caption -> Dưới mục *Tuỳ chọn lên lịch* -> Bật **Lên lịch** -> Chọn ngày `" + item['scheduled_date'] + "` và giờ `" + item['scheduled_time'] + "` -> Bấm **Lên lịch**.")
        lines.append("")
        lines.append("```text")
        lines.append(f"TIÊU ĐỀ: {item['title_youtube']}")
        lines.append("```")
        lines.append("")
        lines.append(f"👉 Chi tiết mô tả và tag tại: `{item['upload_helper_path']}`")
        lines.append("\n---\n")

    output_path.parent.mkdir(parents=True, exist_ok=True)
    with open(output_path, "w", encoding="utf-8") as f:
        f.write("\n".join(lines))


def main():
    matrix = build_schedule_matrix()
    json_out = STRATEGY_DIR / "scheduled_publishing_matrix.json"
    md_out = STRATEGY_DIR / "SCHEDULED_POSTS_MANUAL.md"
    release_md = BASE_RELEASE / "SCHEDULED_POSTS_MANUAL.md"

    with open(json_out, "w", encoding="utf-8") as f:
        json.dump(matrix, f, ensure_ascii=False, indent=2)

    export_markdown_guide(matrix, md_out)
    export_markdown_guide(matrix, release_md)

    print(f"✅ Đã tạo ma trận lập lịch 7 ngày ({len(matrix)} slots):")
    print(f"  - JSON: {json_out}")
    print(f"  - Markdown: {md_out}")
    print(f"  - Release copy: {release_md}")


if __name__ == "__main__":
    main()
