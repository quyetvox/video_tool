# 7-DAY VIDEO GROWTH & MONETIZATION OPERATIONAL CENTER

## 📌 NGUYÊN LIỆU & TÀI LIỆU GỐC
- **Folder video gốc**: `/Users/voquyt/Desktop/release-video`
- **Thư mục phát hành sẵn sàng**: `/Users/voquyt/Desktop/release-video/release`
- **Ví dụ mẫu chuẩn**: `/Users/voquyt/Desktop/release-video/examples`
  - `reel-short/api_gateway_9x16_rendered_edited.mp4` (57.8s, 9:16 Shorts/Reels)
  - `youtube/merged_1793261212387.mp4` (7m06s, 16:9 Long-Form)
  - `youtube/Model Context Protocol Infographic.png` (Thumbnail chuẩn)
- **Kênh YouTube Studio**: `https://studio.youtube.com/channel/UCdbdp8mm7bPSQpqz4c2UUxg`
  - URL công khai: `https://www.youtube.com/channel/UCdbdp8mm7bPSQpqz4c2UUxg`
- **Fanpage Facebook**: `https://www.facebook.com/profile.php?id=61595704244456`
- **Tạo Thumbnail Custom GPT**: `https://chatgpt.com/g/g-p-6a1d0c8a1c44819192973ac76302727a-photo-gen/c/6adab8cc-cf48-83ec-9f1f-fbfb20b00b7f`
- **Tạo Content HTML & Script**: `https://claude.ai/chat/ae1e5b87-e982-423c-b1cd-948f8d95635e`
- **Engine kết xuất**: `Sub-Video AI` (`py_engine/engine/features/render/html_to_mp4.py`)

---

## 🚀 TRUNG TÂM TÁC CHIẾN ĐÃ THIẾT LẬP

### 1. Tự Động Lập Lịch Xuất Bản 7 Ngày Bằng Nền Tảng (Schedule Automation)
Bạn có thể thiết lập lịch xuất bản cho cả 7 ngày một lần duy nhất. Server của YouTube và Facebook sẽ tự động phát sóng theo đúng ngày giờ bạn cài đặt mà không cần bật máy tính.

- **Xem danh sách 15 slot xuất bản**:
  ```bash
  .venv/bin/python 7-day-strategy/auto_schedule_assistant.py --list
  ```
- **Hỗ trợ lập lịch nhanh 10 giây/slot** (Tự bôi đen file trong Finder, tự copy tiêu đề vào clipboard, tự mở tab upload):
  ```bash
  # Lập lịch Slot 1 (Shorts API Gateway 11:30 hôm nay):
  .venv/bin/python 7-day-strategy/auto_schedule_assistant.py --slot 1

  # Lập lịch toàn bộ các slot hôm nay (Slot 1, 2, 3):
  .venv/bin/python 7-day-strategy/auto_schedule_assistant.py --today
  ```
- **Cẩm nang hướng dẫn chi tiết**: Xem file [`SCHEDULED_POSTS_MANUAL.md`](./SCHEDULED_POSTS_MANUAL.md)

### 2. Cẩm Nang Đăng Bài Từng Ngày (Copy & Paste Đầy Đủ)
👉 Xem chi tiết tại: **[`day_by_day_publishing_kit.md`](./day_by_day_publishing_kit.md)**  
*(Đầy đủ file video, tiêu đề giật CTR cao, mô tả chuẩn SEO có timestamps, Pinned Comment gắn link chuyển đổi, và prompt sinh Thumbnail cho tất cả 7 ngày)*

### 3. Phân Tích Kênh & Phễu Kiếm Tiền Ngách System Design
👉 Xem chi tiết tại: **[`channel_audit_and_niche_strategy.md`](./channel_audit_and_niche_strategy.md)**  
*(Phân tích CPM $8 - $25, phễu 3 tầng: Affiliate Dev Tools + Bán tư vấn/khóa học + Bật AdSense YPP & Meta In-Stream)*

### 4. Công Cụ Render Tự Động Hàng Loạt 9:16 Shorts/Reels Với Giọng Ban Mai
Dùng lệnh sau để render tự động 11 video ngắn từ HTML sang MP4 Full HD (1080x1920) kèm phụ đề và giọng đọc tiếng Việt Ban Mai:
```bash
# Kiểm tra danh sách video 9:16 sẵn sàng render:
.venv/bin/python 7-day-strategy/render_batch_shorts.py --dry-run

# Render toàn bộ các video còn lại:
.venv/bin/python 7-day-strategy/render_batch_shorts.py
```

### 5. Đóng Gói Tự Động & Mở Trình Duyệt Bằng Release Orchestrator
```bash
.venv/bin/python 7-day-strategy/release_orchestrator.py
```
Lệnh này sẽ tự động:
1. Đóng gói video, thumbnail, metadata vào `/Users/voquyt/Desktop/release-video/release/<topic>/`
2. Mở trình duyệt Chrome đúng Profile tương ứng (Profile Quyet cho YouTube/Facebook/Claude, Profile QA cho ChatGPT Photo-Gen)
3. Tạo 5 prompt gợi ý cho Claude AI về các chủ đề trending.

### 6. Bảng Theo Dõi Chỉ Số & Dòng Tiền Hàng Ngày
Ghi nhận số liệu thực tế sau mỗi ngày xuất bản:
```bash
# Xem dashboard tổng quan:
.venv/bin/python 7-day-strategy/metrics_tracker.py --show

# Ghi nhận số liệu ngày 1:
.venv/bin/python 7-day-strategy/metrics_tracker.py \
  --day 1 \
  --yt-views 1500 \
  --fb-views 1200 \
  --watch-hours 25.5 \
  --subs 35 \
  --followers 48 \
  --clicks 20 \
  --revenue 250000 \
  --retention 72.0
```
