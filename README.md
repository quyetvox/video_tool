# 🎬 Sub-Video — AI Video Translator & Studio System

**Sub-Video** là hệ thống dịch thuật, thuyết minh và biên tập video AI đa nền tảng (**macOS Apple Silicon** & **Windows x64**), phân tách thành 2 module cốt lõi:
- 📱 **`flutter_app/`**: Desktop GUI Flutter (13 màn hình Studio: Video Editor, Video Studio, Movie Review, Vlog Story, Lecture Illustrator, TTS Studio, HTML-to-Video, Voice Training, Downloader, Cloud Sync, Setup).
- 🐍 **`py_engine/`**: Lõi xử lý AI Python (`engine/` package) gồm pipeline dịch video 17 bước (`s01` → `s14`), các orchestrator chuyên biệt, media tools và FFmpeg hardware encode.
- 📖 **Tài liệu Kiến trúc & Flow chi tiết (Single Source of Truth)**: Xem [docs/ARCHITECTURE_AND_FLOWS.md](docs/ARCHITECTURE_AND_FLOWS.md).

---

## 🏗️ Cấu trúc Thư mục Chính

```
Sub-Video/
├── flutter_app/                 # Frontend GUI Flutter Desktop (macOS & Windows)
├── py_engine/                   # Core Python Engine
│   ├── engine/
│   │   ├── cli/                 # CLI entrypoints (main.py, batch_translate.py, ocr_cli.py, voice_train_cli.py)
│   │   ├── core/                # PipelineRunner, JobState, ProjectManager, ConfigAdapter
│   │   ├── pipeline/            # 17 steps (s01..s14) + plugins (ASR, OCR, Inpaint, Translation, TTS)
│   │   ├── features/            # movie_review, vlog_story, lecture_illustrator, tts_studio, voice_clone, render, downloader, cloud_storage, long_video
│   │   ├── media_tools/         # trim, concat, compress, analyze, detect/blur/remove_text, copyright_scan
│   │   └── shared/              # ffmpeg_utils, audio_vad, gender_detector, process_guardian, resource_guard
│   └── tests/                   # Unit & integration tests (pytest)
├── docs/
│   └── ARCHITECTURE_AND_FLOWS.md # Tài liệu duy nhất mô tả kiến trúc & toàn bộ flow hiện tại
├── installer/                   # Bộ đóng gói DMG (macOS) & Inno Setup / CI (Windows)
├── releases/                    # Manifest & Hot-Patch bundles
├── resources/                   # Workspace các project cục bộ (src/, workspace/, output/, config.yaml)
└── scripts/                     # cli.sh, package_engine_patch.sh
```

---

## 🚀 Hướng Dẫn Sử Dụng Nhanh (Quick Start)

### 1. Chạy Desktop App (GUI)
```bash
cd flutter_app
flutter run -d macos      # macOS Apple Silicon
# hoặc: flutter run -d windows  # Windows x64
```

### 2. Chạy CLI Engine Trực Tiếp
```bash
# Dịch 1 video đơn lẻ:
.venv/bin/python py_engine/engine/cli/main.py translate resources/<project>/src/video.mp4

# Dịch video dài (tự động chia chunk):
.venv/bin/python py_engine/engine/cli/main.py translate-long resources/<project>/src/long_video.mp4

# Resume job bị gián đoạn:
.venv/bin/python py_engine/engine/cli/main.py resume <project>:job_<video_stem>
```

### 3. Chạy Kiểm thử (Tests)
```bash
# Python Engine tests:
.venv/bin/python -m pytest py_engine/tests

# Flutter App tests:
cd flutter_app && flutter test
```
