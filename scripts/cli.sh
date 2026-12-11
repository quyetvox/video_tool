# ─────────────────────────────────────────────────────────────────────────────
# 🚀 SUB-VIDEO CLI CHEATSHEET & AUTOMATION SCRIPT
# ─────────────────────────────────────────────────────────────────────────────

# ─────────────────────────────────────────────────────────────────────────────
# 1. DỊCH VIDEO ĐƠN LẺ & TỰ ĐỘNG PHÂN ĐOẠN (Translate Pipeline)
# Mặc định theo config.yaml của project (Tự động chuyển translate-long nếu >10 phút hoặc >1GB):
.venv/bin/python py_engine/engine/cli/main.py translate resources/xujing/src/video_001.mp4

# Dịch ép kiểu Voice (ASR + Demucs + TTS):
.venv/bin/python py_engine/engine/cli/main.py translate resources/xujing/src/video_001.mp4 --voice

# Dịch ép kiểu Sub Hardsub (OCR Only ~0s audio, giữ 100% âm thanh gốc):
.venv/bin/python py_engine/engine/cli/main.py translate resources/xujing/src/video_001.mp4 --ocr-only

# Dịch giới hạn thời lượng test (Ví dụ: test 15s đầu):
.venv/bin/python py_engine/engine/cli/main.py translate resources/xujing/src/video_001.mp4 --duration 15

# ─────────────────────────────────────────────────────────────────────────────
# 2. DỊCH VIDEO DÀI & NẶNG CHUYÊN SÂU (Smart Chunking & Resumable Engine)
# Dịch video dài/nặng với cơ chế Triple-Lock Split (Silence + I-Frame không re-encode):
.venv/bin/python py_engine/engine/cli/main.py translate-long resources/xujing/src/long_video.mp4

# Tùy chỉnh độ dài mỗi đoạn (ví dụ 8 phút/đoạn) và số worker an toàn:
.venv/bin/python py_engine/engine/cli/main.py translate-long resources/xujing/src/long_video.mp4 --chunk-mins 8 --workers 2

# Dịch video dài chế độ Hardsub (OCR Only):
.venv/bin/python py_engine/engine/cli/main.py translate-long resources/xujing/src/long_video.mp4 --ocr-only

# Ép buộc phân đoạn cho video bất kể thời lượng:
.venv/bin/python py_engine/engine/cli/main.py translate-long resources/xujing/src/video_001.mp4 --force-chunk

# ─────────────────────────────────────────────────────────────────────────────
# 3. DỊCH HÀNG LOẠT (Batch Translation)
# Quét toàn bộ video trong folder src/ và dịch tuần tự:
.venv/bin/python py_engine/engine/cli/batch_translate.py resources/xujing/src/
.venv/bin/python py_engine/engine/cli/main.py batch resources/xujing/src/ --voice
.venv/bin/python py_engine/engine/cli/main.py batch resources/xujing/src/ --ocr-only

# ─────────────────────────────────────────────────────────────────────────────
# 4. RESUME & TỰ ĐỘNG CẬP NHẬT KHI SỬA PHỤ ĐỀ TAY (Smart Invalidation)
# Sau khi sửa s08_translation.json trên GUI hoặc file text, gõ resume để áp dụng ngay (~2s):
# Cách A: Gõ trực tiếp project:job_id (Khuyến nghị)
.venv/bin/python py_engine/engine/cli/main.py resume xujing:job_video_001
.venv/bin/python py_engine/engine/cli/main.py resume foods:job_video_001

# Cách B: Truyền đường dẫn đầy đủ đến workspace hoặc file video
.venv/bin/python py_engine/engine/cli/main.py resume resources/xujing/workspace/job_video_001
.venv/bin/python py_engine/engine/cli/main.py resume resources/xujing/src/video_001.mp4

# Cách C: Gõ ID ngắn (Tự động nhận diện nếu không trùng tên)
.venv/bin/python py_engine/engine/cli/main.py resume job_video_001

# ─────────────────────────────────────────────────────────────────────────────
# 5. QUẢN LÝ TIẾN TRÌNH & DỌN DẸP TIẾN TRÌNH MỒ CÔI (Process Guardian)
# Quét và dọn sạch các tiến trình Python/Demucs/FFmpeg chạy ngầm mồ côi để giải phóng RAM:
.venv/bin/python py_engine/engine/cli/main.py cleanup-orphans

# Kiểm tra trạng thái job cụ thể:
.venv/bin/python py_engine/engine/cli/main.py status xujing:job_video_001

# Xóa cache step bất kỳ (tự động xóa cascade các bước downstream):
.venv/bin/python py_engine/engine/cli/main.py delete-step xujing:job_video_001 s10_inpaint
.venv/bin/python py_engine/engine/cli/main.py delete-step xujing:job_video_001 s08_translation

# Xóa sạch toàn bộ workspace của một job:
.venv/bin/python py_engine/engine/cli/main.py delete-job xujing:job_video_001

# ─────────────────────────────────────────────────────────────────────────────
# 6. KHỞI CHẠY GIAO DIỆN FLUTTER DESKTOP APP
# Khởi chạy Flutter Desktop Native trên macOS:
cd flutter_app && flutter run -d macos

# ─────────────────────────────────────────────────────────────────────────────
# 7. CẮT VIDEO NHANH (Sub-Video Trimmer - trim.py)
# Cắt siêu tốc (<0.2s - Stream Copy mặc định không re-encode):
.venv/bin/python py_engine/engine/media_tools/trim.py resources/foods/src/video_001.mp4 --start 5 --end 25

# Cắt với định dạng phút:giây linh hoạt (Ví dụ: từ 01:15 đến 02:45):
.venv/bin/python py_engine/engine/media_tools/trim.py resources/foods/src/video_001.mp4 -s 01:15 -e 02:45

# Cắt từ đầu video đến 01:30 (Ghi đè file gốc hoặc xuất file mới):
.venv/bin/python py_engine/engine/media_tools/trim.py resources/foods/src/video_001.mp4 -e 01:30 -o resources/foods/src/video_cut.mp4 --overwrite

# Cắt re-encode chính xác từng frame (Apple Silicon VideoToolbox ~1s):
.venv/bin/python py_engine/engine/media_tools/trim.py resources/foods/src/video_001.mp4 -s 01:00 -e 02:00 --accurate

# ─────────────────────────────────────────────────────────────────────────────
# 8. GHÉP VIDEO & CẮT LOẠI BỎ ĐOẠN RÁC (Sub-Video Studio - concat.py)
# 1. Cắt loại bỏ các đoạn rác (<0.3s Siêu Tốc Stream Copy):
.venv/bin/python py_engine/engine/media_tools/concat.py resources/foods/src/video_001.mp4 --remove 00:15-00:30 01:10-01:20 --overwrite

# Cắt loại bỏ đoạn rác chính xác từng frame (Frame-Accurate VideoToolbox ~1s):
.venv/bin/python py_engine/engine/media_tools/concat.py resources/foods/src/video_001.mp4 --remove 00:15-00:30 --overwrite --accurate

# 2. Ghép nhiều video thành 1 file duy nhất (Tự động scale & letterbox pad nếu khác resolution):
.venv/bin/python py_engine/engine/media_tools/concat.py resources/foods/src/part1.mp4 resources/foods/src/part2.mp4 resources/foods/src/part3.mp4 -o resources/foods/src/merged_final.mp4

# ─────────────────────────────────────────────────────────────────────────────
# 9. THUYẾT MINH AI TỰ ĐỘNG CHO VIDEO VISUAL (narrate.py)
# Dùng Vision AI + LLM phân tích hình ảnh và thuyết minh video không thoại:
.venv/bin/python py_engine/engine/features/tts_studio/narrate.py resources/default/src/video-test.mp4

# ─────────────────────────────────────────────────────────────────────────────
# 10. TẢI VIDEO DOUYIN HÀNG LOẠT (download.py & scripts/download-douyin.js)
# Tải video từ danh sách URL douyin-video-links.txt:
.venv/bin/python py_engine/engine/features/downloader/download.py resources/foods/src/douyin-video-links.txt --limit 5

# Tải phân trang tiếp theo (bắt đầu từ video #6):
.venv/bin/python py_engine/engine/features/downloader/download.py resources/foods/src/douyin-video-links.txt --start 6 --limit 5

# ─────────────────────────────────────────────────────────────────────────────
# 11. QUẢN LÝ CLOUD STORAGE GCS DIRECT API (storage.py)
# Xem thông tin kết nối & bucket GCS:
.venv/bin/python py_engine/engine/features/cloud_storage/storage.py info

# Kiểm tra trạng thái đồng bộ giữa Local SSD và Cloud Storage:
.venv/bin/python py_engine/engine/features/cloud_storage/storage.py status foods

# Kéo video/dữ liệu từ Cloud về máy Mac để chuẩn bị Dịch AI:
.venv/bin/python py_engine/engine/features/cloud_storage/storage.py sync-down foods
.venv/bin/python py_engine/engine/features/cloud_storage/storage.py sync-down foods --files video_001.mp4 video_002.mp4

# Đẩy video hoàn thành và nguồn lên Cloud:
.venv/bin/python py_engine/engine/features/cloud_storage/storage.py sync-up foods

# Giải phóng ổ cứng SSD (chỉ xóa local khi đã an toàn 100% trên Cloud):
.venv/bin/python py_engine/engine/features/cloud_storage/storage.py offload foods
.venv/bin/python py_engine/engine/features/cloud_storage/storage.py offload foods --files src/video_001.mp4 output/video_001_vi.mp4

# Làm mới danh mục Cloud:
.venv/bin/python py_engine/engine/features/cloud_storage/storage.py refresh foods

# ─────────────────────────────────────────────────────────────────────────────
# 12. ĐÓNG GÓI BẢN VÁ PYTHON CORE ENGINE (.pyc Bytecode & releases/core/)
# Tự động tăng version patch (1.1.47 -> 1.1.48), biên dịch .pyc và xóa mã nguồn thô:
./scripts/package_engine_patch.sh

# Hoặc chỉ định phiên bản và ghi chú cập nhật cụ thể:
./scripts/package_engine_patch.sh 1.1.48 "Bản vá tối ưu hóa ASR timing và Ducking"

# ─────────────────────────────────────────────────────────────────────────────
# 13. BIÊN DỊCH BẢN CÀI ĐẶT ĐA NỀN TẢNG CỤC BỘ (Local Desktop Builders)
# 1. Đóng gói macOS DMG (Apple Silicon arm64 mặc định -> releases/macos/):
bash installer/macos/build_dmg.sh
#    Intel x86_64 (chạy trên máy Intel, hoặc đặt MACOS_ARCH=x86_64):
# MACOS_ARCH=x86_64 bash installer/macos/build_dmg.sh

# 2. Đóng gói Windows x64 (Inno Setup .exe + Portable .zip -> releases/win/):
# Chạy trong PowerShell trên Windows:
powershell -ExecutionPolicy Bypass -File .\installer\windows\build_windows_dist.ps1

# ─────────────────────────────────────────────────────────────────────────────
# 14. KÍCH HOẠT CI/CD GITHUB ACTIONS PHÁT HÀNH TỰ ĐỘNG (Smart Matrix Release)
#
# ── MODE 1: CHỈ PHÁT HÀNH BẢN VÁ PYTHON CORE (~30 GIÂY, ~400KB .PYC) ──
# (Dùng khi chỉ sửa code Python py_engine, chỉnh prompt hay thuật toán)
git add .
git commit -m "fix(core): cập nhật thuật toán nhận diện subtitle"
git push origin v-flutter
git tag core-v1.1.48
git push origin core-v1.1.48
# -> GitHub Actions chỉ chạy job package-core (~30s), skip macOS/Windows, đẩy file zip lên Release!

# ── MODE 2: PHÁT HÀNH DESKTOP APP ĐẦY ĐỦ (CẢ WIN .EXE, MAC .DMG, CORE .ZIP) ──
# (Dùng khi cập nhật Flutter GUI, phát hành bản cài đặt mới toàn diện)
git add .
git commit -m "release: v1.0.1 phát hành bản cài đa nền tảng"
git push origin v-flutter
git tag v1.0.1
git push origin v1.0.1
# -> GitHub Actions chạy đầy đủ 3 máy ảo Win/Mac/Ubuntu, gom và đính kèm đủ 4-5 file lên Release!

# ── MODE 3: CHỈ BUILD BẢN CÀI ĐẶT WINDOWS X64 (.EXE SETUP & .ZIP PORTABLE) ──
# (Dùng khi chỉ cần xuất file cài đặt cho máy Windows)
git add .
git commit -m "release: cập nhật bản cài đặt Windows"
git push origin v-flutter
git tag win-v1.0.1
git push origin win-v1.0.1
# -> GitHub Actions chỉ chạy job build-windows (skip macOS), xuất file .exe & .zip lên Release!

# ── MODE 4: CHỈ BUILD BẢN CÀI ĐẶT MACOS (APPLE SILICON ARM64 .DMG) ──
# (Dùng khi chỉ cần xuất file DMG cho máy Mac)
git add .
git commit -m "release: cập nhật bản cài đặt macOS"
git push origin v-flutter
git tag mac-v1.0.1
git push origin mac-v1.0.1
# -> GitHub Actions chỉ chạy job build-macos (skip Windows), xuất file .dmg lên Release!

# ── MODE 5: KÍCH HOẠT THỦ CÔNG TRÊN WEB GITHUB (TÙY CHỌN TARGET) ──
# Vào tab Actions -> Chọn "Build & Publish Multi-Platform Release" -> Run workflow:
# Chọn target: core-only | windows-only | macos-only | all

# ─────────────────────────────────────────────────────────────────────────────
# 15. CHUYỂN ĐỔI HTML SANG VIDEO MP4 (html_to_mp4.py)
# Chuyển đổi file HTML (ví dụ: từ scene_renderer) sang video MP4 chất lượng cao:
.venv/bin/python py_engine/engine/features/render/html_to_mp4.py input.html -o output.mp4

# Chuyển đổi với tùy chỉnh resolution và fps (Ví dụ: 1080p, 30fps):
.venv/bin/python py_engine/engine/features/render/html_to_mp4.py input.html -o output.mp4 --res 1920x1080 --fps 30

# Chuyển đổi và burn-in phụ đề ASS:
.venv/bin/python py_engine/engine/features/render/html_to_mp4.py input.html -o output.mp4 --subtitle subtitles.ass

# ─────────────────────────────────────────────────────────────────────────────
# 16. AI MOVIE REVIEW STUDIO (Phim Lẻ & Phim Bộ Nhiều Tập - movie_review)
# Có thể chạy qua:
#   .venv/bin/python py_engine/movie_review_orchestrator.py [args]
# hoặc:
#   .venv/bin/python py_engine/engine/cli/main.py review [args]
# ─────────────────────────────────────────────────────────────────────────────

# ── A. PHIM LẺ (1 TẬP / FILE LOCAL HOẶC STREAM URL ZERO-DOWNLOAD) ──
# 1. Phim lẻ từ file local (Tự động nạp config.yaml của project film-robot, tự đặt workspace và output):
.venv/bin/python py_engine/movie_review_orchestrator.py \
  --project film-robot \
  --video resources/film-robot/src/movie.mp4

# 2. Phim lẻ Zero-Download từ link trực tuyến (YouTube, Bilibili, Douyin, TikTok, Direct CDN):
# (Khung dọc 9:16 TikTok/Shorts, 8 workers, dịch AI miễn phí qua Ollama gemma4:31b-cloud)
.venv/bin/python py_engine/movie_review_orchestrator.py \
  --project film-robot \
  --video-url "https://www.youtube.com/watch?v=..." \
  --ratio 9:16 \
  --num-workers 8 \
  --translator-type ollama

# 3. Phim lẻ với gợi ý nội dung / thông điệp tùy biến (Custom Prompt):
.venv/bin/python py_engine/movie_review_orchestrator.py \
  --project film-robot \
  --video resources/film-robot/src/movie.mp4 \
  --prompt "Nhấn mạnh các cú plot twist bất ngờ và phân tích sâu tâm lý phản diện" \
  --style story_review

# ── B. PHIM BỘ NHIỀU TẬP (MULTI-EPISODE SERIES REVIEW) ──
# 1. Phim bộ truyền trực tiếp danh sách các tập (--episodes) theo thứ tự:
.venv/bin/python py_engine/movie_review_orchestrator.py \
  --project film-robot \
  --series-name "Thợ Săn Quái Vật" \
  --episodes tap01.mp4 tap02.mp4 tap03.mp4 tap04.mp4 \
  --ratio 16:9 \
  --num-workers 6

# 2. Phim bộ quét toàn bộ thư mục tập phim (--series-dir, tự sắp xếp tự nhiên ep1 -> ep10):
.venv/bin/python py_engine/movie_review_orchestrator.py \
  --project film-robot \
  --series-dir /Volumes/Data/Series/TayDuKy \
  --series-name "Tây Du Ký Trọn Bộ" \
  --voice ban_mai \
  --ratio 16:9

# 3. Phim bộ sử dụng file JSON manifest (--series-manifest):
.venv/bin/python py_engine/movie_review_orchestrator.py \
  --action auto \
  --project film-robot \
  --series-manifest resources/film-robot/workspace/movie_review/series.json \
  --ratio 16:9 \
  --num-workers 8

# ── C. CHẠY TÁCH 2 BƯỚC: PHÂN TÍCH (ANALYZE) -> DỰNG VIDEO (RENDER) ──
# Bước 1: Chỉ phân tích cốt truyện, quét cảnh và sinh review_script.json:
.venv/bin/python py_engine/movie_review_orchestrator.py \
  --action analyze \
  --project film-robot \
  --video resources/film-robot/src/movie.mp4

# Bước 2: Dựng và render video từ kịch bản đã duyệt (ghép sub, inpaint, chống bản quyền):
.venv/bin/python py_engine/movie_review_orchestrator.py \
  --action render \
  --project film-robot \
  --video resources/film-robot/src/movie.mp4 \
  --burn-subtitles \
  --enable-inpaint \
  --flip-horizontal \
  --crop-zoom

# Chạy lại từ một bước cụ thể khi cần chỉnh sửa (tận dụng cache các bước trước):
# (mr01_blueprint, mr02_scene_detect, mr03_script_gen, mr04_tts, mr05_assembly, mr06_subtitle, mr07_encode)
.venv/bin/python py_engine/movie_review_orchestrator.py \
  --action render \
  --project film-robot \
  --video resources/film-robot/src/movie.mp4 \
  --from-step mr06_subtitle

# ── D. TÙY CHỈNH ÂM THANH 3 LUỒNG & GIỌNG ĐỌC TTS ──
# Tùy chỉnh độc lập âm lượng giọng đọc, âm lượng phim gốc và nhạc nền:
.venv/bin/python py_engine/movie_review_orchestrator.py \
  --project film-robot \
  --video resources/film-robot/src/movie.mp4 \
  --voice hoai_my \
  --speed 1.45 \
  --tts-volume 1.0 \
  --original-audio-volume 0.15 \
  --bgm-volume 0.20

# Tắt hoàn toàn tiếng phim gốc, chỉ giữ lại thuyết minh TTS:
.venv/bin/python py_engine/movie_review_orchestrator.py \
  --project film-robot \
  --video resources/film-robot/src/movie.mp4 \
  --mute-movie-audio

# ── E. TIỆN ÍCH KIỂM TRA NHANH (TEST TTS & WORD BUDGET) ──
# Nghe thử nhanh 1 câu thuyết minh TTS (1-2s):
.venv/bin/python py_engine/movie_review_orchestrator.py \
  --action test_tts \
  --voice ban_mai \
  --speed 1.45 \
  --text "Chào bạn, đây là giọng đọc thử nghiệm chất lượng cao của Sub-Video."

# Tính toán phân bổ số từ và số chương theo thời lượng mục tiêu:
.venv/bin/python py_engine/movie_review_orchestrator.py \
  --action test_word_budget \
  --duration 420 \
  --speed 1.45

