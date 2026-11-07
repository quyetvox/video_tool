#!/usr/bin/env python3
"""
Release Orchestrator for Sub-Video AI:
1. Synthesizes Vietnamese Ban Mai voiceover (vi-VN-BanMai)
2. Packages video, thumbnail, metadata (Title, Description, Tags, Pinned Comment, Facebook caption)
   into /Users/voquyt/Desktop/release-video/release/<topic>/ for ALL 12 ready topics.
3. Opens Google Chrome with designated profiles.
"""

from __future__ import annotations

import argparse
import asyncio
import json
import shutil
import subprocess
import sys
from pathlib import Path
from typing import Any, Dict, List, Optional
from PIL import Image, ImageDraw, ImageFont

# Add py_engine to sys.path
ENGINE_DIR = Path(__file__).resolve().parent.parent / "py_engine"
if str(ENGINE_DIR) not in sys.path:
    sys.path.insert(0, str(ENGINE_DIR))

BASE_DIR = Path("/Users/voquyt/Desktop/release-video")
RELEASE_DIR = BASE_DIR / "release"
EXAMPLES_DIR = BASE_DIR / "examples"
MAKE_VIDEO_DIR = BASE_DIR / "make-video"
ASSETS_DIR = BASE_DIR / "assets"

YOUTUBE_STUDIO_URL = "https://studio.youtube.com/channel/UCdbdp8mm7bPSQpqz4c2UUxg/videos/upload?d=pt"
FACEBOOK_PAGE_URL = "https://www.facebook.com/profile.php?id=61595704244456"
CLAUDE_CHAT_URL = "https://claude.ai/chat/ae1e5b87-e982-423c-b1cd-948f8d95635e"
CHATGPT_THUMB_URL = "https://chatgpt.com/g/g-p-6a1d0c8a1c44819192973ac76302727a-photo-gen/c/6adab8cc-cf48-83ec-9f1f-fbfb20b00b7f"


def generate_infographic_thumbnail(
    title: str,
    subtitle: str,
    tag: str,
    output_path: Path,
    width: int = 1920,
    height: int = 1080,
    accent_color: str = "#D87757",
) -> Path:
    """Generates a high-contrast parchment aesthetic thumbnail."""
    output_path.parent.mkdir(parents=True, exist_ok=True)
    img = Image.new("RGB", (width, height), color="#F2EBD9")
    draw = ImageDraw.Draw(img)

    # Grid background lines
    grid_spacing = 80
    for x in range(0, width, grid_spacing):
        draw.line([(x, 0), (x, height)], fill="#E4DBC5", width=1)
    for y in range(0, height, grid_spacing):
        draw.line([(0, y), (width, y)], fill="#E4DBC5", width=1)

    # Outer border
    draw.rectangle([(20, 20), (width - 20, height - 20)], outline="#111111", width=5)

    # Tag chip
    chip_x, chip_y = 100, 100
    chip_text = f"// {tag.upper()}"
    draw.rectangle([(chip_x, chip_y), (chip_x + 480, chip_y + 60)], fill="#FFFFFF", outline="#111111", width=3)
    draw.text((chip_x + 25, chip_y + 14), chip_text, fill="#111111")

    # Main Title
    words = title.split()
    line1 = " ".join(words[:4])
    line2 = " ".join(words[4:]) if len(words) > 4 else ""

    draw.text((100, 220), line1, fill="#111111")
    if line2:
        draw.text((100, 340), line2, fill="#111111")

    # Subtitle with accent color
    sub_y = 480 if line2 else 380
    draw.text((100, sub_y), subtitle, fill=accent_color)

    # Decorative architecture node box on the right
    box_x1, box_y1 = 1150, 150
    box_x2, box_y2 = 1800, 930
    draw.rectangle([(box_x1, box_y1), (box_x2, box_y2)], fill="#FFFFFF", outline="#111111", width=4)
    draw.rectangle([(box_x1 + 40, box_y1 + 40), (box_x2 - 40, box_y1 + 180)], fill="#F2EBD9", outline="#111111", width=3)
    draw.text((box_x1 + 60, box_y1 + 80), "SYSTEM ARCHITECTURE", fill="#111111")

    # Connectors
    draw.line([(box_x1 + 300, box_y1 + 180), (box_x1 + 300, box_y1 + 300)], fill="#111111", width=4)
    draw.rectangle([(box_x1 + 100, box_y1 + 300), (box_x2 - 100, box_y1 + 450)], fill=accent_color, outline="#111111", width=3)
    draw.text((box_x1 + 150, box_y1 + 350), "CORE ENGINE", fill="#FFFFFF")

    draw.line([(box_x1 + 300, box_y1 + 450), (box_x1 + 300, box_y1 + 570)], fill="#111111", width=4)
    draw.rectangle([(box_x1 + 80, box_y1 + 570), (box_x2 - 80, box_y1 + 720)], fill="#10B981", outline="#111111", width=3)
    draw.text((box_x1 + 130, box_y1 + 620), "PRODUCTION GRADE // OPTIMIZED", fill="#FFFFFF")

    img.save(str(output_path), "PNG")
    return output_path


def package_release(
    topic_id: str,
    source_video: Path,
    title_yt: str,
    subtitle_thumb: str,
    tag_thumb: str,
    desc_yt: str,
    pinned_comment: str,
    fb_caption: str,
    tags_list: List[str],
    thumbnail_source: Optional[Path] = None,
    voice: str = "vi-VN-BanMai",
) -> Path:
    topic_dir = RELEASE_DIR / topic_id
    topic_dir.mkdir(parents=True, exist_ok=True)

    dest_video = topic_dir / f"{topic_id}_video.mp4"
    dest_thumb = topic_dir / "thumbnail.png"
    dest_meta = topic_dir / "metadata.json"
    dest_helper = topic_dir / "upload_helper.txt"

    print(f"\n📦 Đang đóng gói tệp phát hành cho: {topic_id} ...")

    # 1. Video
    if source_video.exists():
        if not dest_video.exists() or dest_video.stat().st_size != source_video.stat().st_size:
            shutil.copy2(source_video, dest_video)
            print(f"✅ Đã copy video vào: {dest_video.name}")
    else:
        print(f"⚠️ Video nguồn chưa tồn tại: {source_video}")

    # 2. Thumbnail
    if thumbnail_source and thumbnail_source.exists():
        shutil.copy2(thumbnail_source, dest_thumb)
        print(f"✅ Đã dùng thumbnail infographic gốc: {dest_thumb.name}")
    else:
        generate_infographic_thumbnail(
            title=title_yt.split(":")[0],
            subtitle=subtitle_thumb,
            tag=tag_thumb,
            output_path=dest_thumb,
        )
        print(f"🎨 Đã tạo thumbnail phong cách vintage parchment: {dest_thumb.name}")

    # 3. Metadata JSON
    metadata = {
        "topic_id": topic_id,
        "title_youtube": title_yt,
        "description_youtube": desc_yt,
        "pinned_comment": pinned_comment,
        "facebook_caption": fb_caption,
        "tags": tags_list,
        "video_file": str(dest_video),
        "thumbnail_file": str(dest_thumb),
        "voice_used": voice,
    }
    with open(dest_meta, "w", encoding="utf-8") as f:
        json.dump(metadata, f, ensure_ascii=False, indent=2)

    # 4. Helper text
    helper_content = f"""======================================================================
THÔNG TIN XUẤT BẢN VIDEO: {topic_id.upper()}
======================================================================

▶️ 1. TIÊU ĐỀ YOUTUBE (Copy paste vào ô Title):
{title_yt}

----------------------------------------------------------------------
📝 2. MÔ TẢ YOUTUBE (Copy paste vào ô Description):
{desc_yt}

----------------------------------------------------------------------
🏷️ 3. THẺ TAG YOUTUBE (Copy paste vào ô Tags):
{', '.join(tags_list)}

----------------------------------------------------------------------
💬 4. BÌNH LUẬN GHIM (Pinned Comment sau khi đăng):
{pinned_comment}

----------------------------------------------------------------------
📱 5. CAPTION FACEBOOK PAGE / REELS:
{fb_caption}

======================================================================
📁 File Video: {dest_video}
🖼️ File Thumbnail: {dest_thumb}
======================================================================
"""
    with open(dest_helper, "w", encoding="utf-8") as f:
        f.write(helper_content)

    print(f"📄 Đã tạo file hướng dẫn copy-paste: {dest_helper.name}")
    return topic_dir


def package_all_available_topics():
    RELEASE_DIR.mkdir(parents=True, exist_ok=True)

    topics_data = [
        # 1. MCP
        {
            "id": "01_mcp_explainer_longform",
            "video": EXAMPLES_DIR / "youtube" / "merged_1793261212387.mp4",
            "thumb": EXAMPLES_DIR / "youtube" / "Model Context Protocol Infographic.png",
            "title": "Model Context Protocol (MCP): 'Cổng USB-C' Của Kỷ Nguyên AI | Kiến Trúc & Bảo Mật",
            "sub_thumb": "CỔNG USB-C CỦA KỶ NGUYÊN AI?",
            "tag": "System Architecture",
            "desc": "🚀 Khám phá giao thức MCP (Model Context Protocol) - Tiêu chuẩn mở kết nối AI với mọi database, file và công cụ.\n\n00:00 - Nhu cầu cấp thiết của MCP\n01:10 - Kiến trúc Host, Client, Server\n01:56 - Tools, Resources, Prompts\n04:20 - stdio vs SSE HTTP\n05:38 - Bảo mật Tool Poisoning\n\n👉 Nhận tài liệu: https://link.bio/dev-system-design\n👉 Cloud VPS ($200 credit): https://link.bio/cloud-vps-deal",
            "pinned": "👇 Bạn đã thử viết MCP Server nào chưa? Nhận tài liệu kiến trúc tại: https://link.bio/dev-system-design",
            "fb": "🔌 Bất kỳ AI nào cũng có thể cắm-và-chạy với bất kỳ database nào nhờ MCP! Xem full video tại YouTube channel!",
            "tags": ["model context protocol", "mcp", "system design", "software architecture", "ai infrastructure", "claude ai", "anthropic"],
        },
        # 2. API Gateway
        {
            "id": "02_api_gateway_short",
            "video": EXAMPLES_DIR / "reel-short" / "api_gateway_9x16_rendered_edited.mp4",
            "thumb": None,
            "title": "API Gateway Là Gì? Tại Sao Hệ Thống Lớn BẮT BUỘC Phải Có? #Shorts",
            "sub_thumb": "3 NHIỆM VỤ SỐNG CÒN",
            "tag": "Microservices Pattern",
            "desc": "🔥 API Gateway như một Lễ Tân Khách Sạn: định tuyến, kiểm tra token xác thực, gộp kết quả và bảo vệ toàn bộ microservices.\n\n👉 Roadmap System Design: https://link.bio/dev-system-design",
            "pinned": "📌 Hệ thống của bạn đang dùng API Gateway nào? Cần tư vấn nhắn Fanpage nhé!",
            "fb": "🔥 Tại sao hệ thống Microservices bắt buộc phải có API Gateway? Xem ngay 57s giải thích cực dễ hiểu!",
            "tags": ["api gateway", "system design", "microservices", "backend", "reverse proxy", "shorts"],
        },
        # 3. Fine-Tuning vs RAG
        {
            "id": "03_finetuning_vs_rag_longform",
            "video": MAKE_VIDEO_DIR / "finetuning-vs-rag-explainer" / "finetuning-vs-rag-explainer.mp4",
            "thumb": None,
            "title": "Fine-Tuning Hay RAG? Bản Thiết Kế Kiến Trúc AI Doanh Nghiệp Toàn Tập",
            "sub_thumb": "RAG HAY FINE-TUNE?",
            "tag": "AI Architecture",
            "desc": "💡 Khi nào doanh nghiệp nên dùng RAG và khi nào bắt buộc phải Fine-Tuning mô hình AI?\n\n00:00 - Bài toán dạy AI kiến thức mới\n01:15 - Bản chất Fine-Tuning\n02:40 - Bản chất RAG\n03:55 - So sánh Chi phí & Độ trễ\n05:10 - Mô hình Hybrid\n\n👉 Sơ đồ so sánh: https://link.bio/dev-system-design",
            "pinned": "💬 Bạn đang dùng RAG hay Fine-Tuning cho dự án? Chia sẻ bên dưới nhé!",
            "fb": "⚖️ Doanh nghiệp nên chọn RAG hay Fine-Tuning để không lãng phí hàng trăm triệu GPU? Xem ngay video phân tích!",
            "tags": ["rag", "fine tuning", "retrieval augmented generation", "llm", "system design", "ai architecture"],
        },
        # 4. Multi-Agent Systems
        {
            "id": "04_multi_agent_explainer",
            "video": MAKE_VIDEO_DIR / "multi-agent-explainer" / "multi-agent-explainer.mp4",
            "thumb": None,
            "title": "Multi-Agent Systems: Khi Nhiều AI Hợp Tác Như Một Đội Ngũ Kỹ Sư #Shorts",
            "sub_thumb": "KHI NHIỀU AI PHỐI HỢP",
            "tag": "Autonomous Agents",
            "desc": "🤖 Cách các AI Agent phân chia vai trò: Planner, Coder, Reviewer để hoàn thành các tác vụ phần mềm phức tạp.\n\n👉 Nhận tài liệu: https://link.bio/dev-system-design",
            "pinned": "🤖 Bạn đã dùng AutoGen hay CrewAI chưa? Nhận tài liệu tại: https://link.bio/dev-system-design",
            "fb": "🤖 Khi nhiều AI phối hợp cùng nhau như một công ty thu nhỏ! Xem ngay cơ chế hoạt động của Multi-Agent Systems.",
            "tags": ["multi agent", "ai agents", "autogen", "crewai", "system design", "langchain"],
        },
        # 5. PHP2Shell
        {
            "id": "05_php2shell_explainer",
            "video": MAKE_VIDEO_DIR / "php2shell-explainer" / "php2shell-explainer.mp4",
            "thumb": None,
            "title": "Từ Upload Ảnh Đến Chiếm Quyền Root Server: Lỗ Hổng Bảo Mật PHP2Shell #Shorts",
            "sub_thumb": "TỪ ẢNH ĐẾN ROOT SERVER",
            "tag": "Cyber Security",
            "desc": "🛡️ Phân tích cơ chế tấn công Reverse Shell qua lỗ hổng upload file ảnh và cách phòng thủ cho Backend Developer.\n\n👉 Tài liệu bảo mật: https://link.bio/dev-system-design",
            "pinned": "🛡️ Bạn đã kiểm tra tính năng upload ảnh trên server của mình chưa? Chia sẻ cách validate nhé!",
            "fb": "⚠️ Lỗ hổng bảo mật nghiêm trọng: Hacker biến 1 file ảnh thành quyền kiểm soát toàn bộ server như thế nào?",
            "tags": ["cyber security", "php2shell", "reverse shell", "web security", "devsecops", "cve"],
        },
        # 6. Prompt Context Harness
        {
            "id": "06_prompt_context_harness",
            "video": MAKE_VIDEO_DIR / "prompt_context_harness_engineering" / "prompt_context_harness_engineering.mp4",
            "thumb": None,
            "title": "Prompt Context Harness: Bí Mật Kiểm Soát Ngữ Cảnh AI Của Senior Engineer #Shorts",
            "sub_thumb": "KIỂM SOÁT NGỮ CẢNH AI",
            "tag": "Prompt Engineering",
            "desc": "🧠 Làm chủ kỹ thuật Harness Engineering để kiểm soát hành vi của LLM, ngăn chặn hallucination và tối ưu token.\n\n👉 Tài liệu: https://link.bio/dev-system-design",
            "pinned": "🧠 Cách bạn đang quản lý context cho LLM là gì? Thảo luận bên dưới nhé!",
            "fb": "🧠 Kỹ thuật Harness Engineering giúp Senior Engineer kiểm soát AI chuẩn xác 100%. Xem ngay!",
            "tags": ["prompt engineering", "context window", "llm harness", "system design", "ai"],
        },
        # 7. Workflow Engine
        {
            "id": "07_workflow_engine_explainer",
            "video": MAKE_VIDEO_DIR / "workflow-engine-explainer" / "workflow-engine-explainer.mp4",
            "thumb": None,
            "title": "Kiến Trúc Workflow Engine: Xử Lý Hàng Triệu Tác Vụ Phân Tán Bền Bỉ #Shorts",
            "sub_thumb": "HỆ THỐNG PHÂN TÁN BỀN BỈ",
            "tag": "Distributed Systems",
            "desc": "⚙️ Tại sao Temporal, Cadence hay Airflow lại là xương sống của các hệ thống thanh toán và xử lý đơn hàng lớn?\n\n👉 Tài liệu: https://link.bio/dev-system-design",
            "pinned": "⚙️ Hệ thống của bạn đang dùng Workflow Engine nào? Nhận tài liệu tại: https://link.bio/dev-system-design",
            "fb": "⚙️ Làm thế nào để đảm bảo hàng triệu đơn hàng không bao giờ bị mất dữ liệu giữa chừng? Bí mật là Workflow Engine!",
            "tags": ["workflow engine", "temporal", "event driven", "distributed systems", "backend"],
        },
        # 8. Vector Database
        {
            "id": "08_vector_db_semantic_search",
            "video": MAKE_VIDEO_DIR / "vector_db_semantic_search" / "vector_db_semantic_search.mp4",
            "thumb": None,
            "title": "Vector Database Hoạt Động Ra Sao? Tìm Kiếm Ngữ Nghĩa Trong 60 Giây #Shorts",
            "sub_thumb": "TÌM KIẾM NGỮ NGHĨA",
            "tag": "Vector Search",
            "desc": "🔍 Máy tính hiểu nghĩa từ ngữ như thế nào? Khám phá không gian Vector Embeddings và thuật toán HNSW.\n\n👉 Tài liệu: https://link.bio/dev-system-design",
            "pinned": "🔍 Bạn đang dùng Qdrant, Pinecone hay pgvector? Bình luận bên dưới nhé!",
            "fb": "🔍 Làm sao máy tính hiểu được từ 'iPhone' và 'Quả Táo' có liên quan? Xem ngay video giải thích Vector Database!",
            "tags": ["vector database", "semantic search", "embeddings", "hnsw", "rag", "qdrant"],
        },
        # 9. AI Security Guardrails
        {
            "id": "09_ai_security_guardrails",
            "video": MAKE_VIDEO_DIR / "ai_security_guardrails" / "ai_security_guardrails.mp4",
            "thumb": None,
            "title": "AI Security Guardrails: Phòng Thủ Lỗ Hổng Prompt Injection #Shorts",
            "sub_thumb": "BẢO VỆ MÔ HÌNH AI",
            "tag": "AI Security",
            "desc": "🛡️ Xây dựng các lớp kiểm duyệt Input/Output Guardrails để bảo vệ mô hình AI khỏi tấn công bẻ khóa (Jailbreak).\n\n👉 Tài liệu: https://link.bio/dev-system-design",
            "pinned": "🛡️ Hệ thống AI của bạn đã có lớp Guardrails bảo vệ chưa? Nhận checklist tại: https://link.bio/dev-system-design",
            "fb": "🛡️ Đừng để người dùng lừa AI làm lộ dữ liệu nội bộ! Xem cách thiết lập AI Guardrails chuẩn xác.",
            "tags": ["ai guardrails", "prompt injection", "ai security", "llm security", "devsecops"],
        },
        # 10. AI Workflow Automation
        {
            "id": "10_ai_workflow_automation",
            "video": MAKE_VIDEO_DIR / "ai_workflow_automation" / "ai_workflow_automation.mp4",
            "thumb": None,
            "title": "AI Workflow Automation: Tự Động Hóa 80% Quy Trình Doanh Nghiệp #Shorts",
            "sub_thumb": "TỰ ĐỘNG HÓA 24/7",
            "tag": "Automation",
            "desc": "🚀 Ứng dụng AI để tự động đọc tài liệu, phân loại email và cập nhật CRM không cần sự can thiệp thủ công.\n\n👉 Nhận tài liệu: https://link.bio/dev-system-design",
            "pinned": "🚀 Quy trình nào trong công ty bạn tốn thời gian nhất? Cần tư vấn tự động hóa nhắn Fanpage nhé!",
            "fb": "🚀 Tự động hóa 80% công việc văn phòng thủ công với AI Agents. Xem ngay demo thực tế!",
            "tags": ["ai workflow", "automation", "n8n", "ai agents", "productivity"],
        },
        # 11. LLM Inference Infrastructure
        {
            "id": "11_llm_inference_infrastructure",
            "video": MAKE_VIDEO_DIR / "llm_inference_infrastructure" / "llm_inference_infrastructure.mp4",
            "thumb": None,
            "title": "Hạ Tầng Suy Luận LLM: vLLM & PagedAttention Tăng Tốc AI 5 Lần #Shorts",
            "sub_thumb": "TĂNG TỐC SUY LUẬN AI 5X",
            "tag": "AI Infrastructure",
            "desc": "⚡ Tại sao server vLLM lại nhanh hơn Hugging Face chuẩn đến 5-10 lần? Giải mã thuật toán PagedAttention.\n\n👉 Tài liệu: https://link.bio/dev-system-design",
            "pinned": "⚡ Bạn đang host mô hình AI bằng engine nào (vLLM, TGI, hay Ollama)? Thảo luận bên dưới nhé!",
            "fb": "⚡ Bí mật đằng sau tốc độ của các ứng dụng AI hàng triệu người dùng: Hạ tầng suy luận vLLM!",
            "tags": ["vllm", "pagedattention", "llm inference", "gpu cluster", "cuda", "ai infrastructure"],
        },
        # 12. Transformer Attention
        {
            "id": "12_transformer_attention",
            "video": MAKE_VIDEO_DIR / "transformer-attention-native-script" / "transformer-attention-explainer.mp4",
            "thumb": None,
            "title": "Cơ Chế Attention Của Transformer: Trái Tim Của Toàn Bộ AI Hiện Đại #Shorts",
            "sub_thumb": "TRÁI TIM CỦA MỌI AI",
            "tag": "Deep Learning",
            "desc": "🧠 Giải thích trực quan cơ chế Self-Attention: Ma trận Query, Key, Value giúp AI hiểu toàn diện ngữ cảnh câu.\n\n👉 Sơ đồ chi tiết: https://link.bio/dev-system-design",
            "pinned": "🧠 Bạn đã hiểu trọn vẹn phép nhân ma trận Q-K-V trong Transformer chưa? Nhận sơ đồ tại: https://link.bio/dev-system-design",
            "fb": "🧠 Cơ chế 'Attention' — Đột phá toán học làm thay đổi cả thế giới AI hiện đại được giải thích cực trực quan!",
            "tags": ["transformer", "attention mechanism", "self attention", "deep learning", "nlp", "ai architecture"],
        },
    ]

    for item in topics_data:
        package_release(
            topic_id=item["id"],
            source_video=item["video"],
            thumbnail_source=item.get("thumb"),
            title_yt=item["title"],
            subtitle_thumb=item["sub_thumb"],
            tag_thumb=item["tag"],
            desc_yt=item["desc"],
            pinned_comment=item["pinned"],
            fb_caption=item["fb"],
            tags_list=item["tags"],
            voice="vi-VN-BanMai",
        )

    print("\n" + "=" * 70)
    print(f"🎉 ĐÃ ĐÓNG GÓI THÀNH CÔNG TẤT CẢ {len(topics_data)} GÓI PHÁT HÀNH!")
    print(f"👉 Thư mục: {RELEASE_DIR}")
    print("=" * 70)


def main():
    package_all_available_topics()


if __name__ == "__main__":
    main()
