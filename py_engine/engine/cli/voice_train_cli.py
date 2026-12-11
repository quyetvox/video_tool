#!/usr/bin/env python3
"""
voice_train_cli.py
==================
Công cụ dòng lệnh (CLI Tool) độc lập chuyên trách:
1. Huấn luyện / Nhân bản giọng nói cá nhân hóa bằng VieNeu-TTS (48kHz Neural Voice Cloning).
2. Quản lý danh mục các giọng đã huấn luyện (List, Info, Delete).
3. Đọc thử nghiệm (Test / Preview) văn bản bất kỳ bằng giọng đã huấn luyện.
4. Hỗ trợ xuất JSON có cấu trúc (`--json`) để kết nối trực tiếp với Flutter Desktop GUI.
"""

import argparse
import json
import os
import sys
from pathlib import Path

# Đảm bảo đường dẫn import cho engine
ENGINE_DIR = Path(__file__).resolve().parent.parent
if str(ENGINE_DIR) not in sys.path:
    sys.path.insert(0, str(ENGINE_DIR))
ROOT_DIR = ENGINE_DIR.parent
if str(ROOT_DIR) not in sys.path:
    sys.path.insert(0, str(ROOT_DIR))

from engine.features.voice_clone.voice_registry import (
    VoiceProfileRegistry,
    slugify_voice_id,
)
from engine.features.voice_clone.vieneu_tts import VieNeuTTS
from engine.features.voice_clone.hybrid_tts import HybridTTS


def main():
    parser = argparse.ArgumentParser(description="Sub-Video Custom Voice Trainer & VieNeu-TTS CLI")
    parser.add_argument(
        "--action",
        required=True,
        choices=["train", "list", "test", "delete", "info", "rename"],
        help="Hành động cần thực thi"
    )
    # Tham số cho Train
    parser.add_argument("--name", type=str, default="", help="Tên hiển thị của giọng nói (ví dụ: 'Giọng Review Phim')")
    parser.add_argument("--id", type=str, default="", help="Định danh duy nhất (slug ID, ví dụ: 'review_phim')")
    parser.add_argument("--audio-dir", type=str, default="", help="Thư mục chứa các file ghi âm giọng nói mẫu")
    parser.add_argument("--audio-files", nargs="*", default=[], help="Danh sách các file âm thanh ghi âm mẫu")
    parser.add_argument("--mock", action="store_true", help="Bật chế độ giả lập nhanh để kiểm thử / test CI")

    # Tham số cho Test / Speak
    parser.add_argument("--text", type=str, default="", help="Văn bản cần đọc thử nghiệm")
    parser.add_argument("--output", type=str, default="", help="Đường dẫn file âm thanh xuất ra (.mp3 hoặc .wav)")
    parser.add_argument("--speed", type=float, default=1.0, help="Tốc độ đọc (0.8 - 1.5)")

    # Định dạng output
    parser.add_argument("--json", action="store_true", help="Xuất kết quả ở định dạng JSON để GUI dễ dàng phân tích")

    args = parser.parse_args()
    registry = VoiceProfileRegistry()

    try:
        # 1. ACTION: LIST
        if args.action == "list":
            voices = registry.list_voices()
            if args.json:
                print(json.dumps({"success": True, "total": len(voices), "voices": voices}, ensure_ascii=False, indent=2))
            else:
                print(f"=== DANH MỤC GIỌNG TÙY CHỈNH SUB-VIDEO ({len(voices)} giọng) ===")
                for v in voices:
                    print(f"- ID: {v['id']} | Tên: {v['name']} | Engine: {v.get('engine', 'vieneu')} | Tạo lúc: {v.get('created_at')}")
            return

        # 2. ACTION: INFO
        elif args.action == "info":
            if not args.id:
                raise ValueError("Thiếu tham số --id của giọng cần xem.")
            voice = registry.get_voice(args.id)
            if not voice:
                raise ValueError(f"Không tìm thấy giọng với ID: '{args.id}'")
            if args.json:
                print(json.dumps({"success": True, "voice": voice}, ensure_ascii=False, indent=2))
            else:
                print(f"Chi tiết giọng {voice['id']}: {json.dumps(voice, ensure_ascii=False, indent=2)}")
            return

        # 3. ACTION: DELETE
        elif args.action == "delete":
            if not args.id:
                raise ValueError("Thiếu tham số --id của giọng cần xóa.")
            ok = registry.delete_voice(args.id)
            if args.json:
                print(json.dumps({"success": ok, "id": args.id}))
            else:
                print(f"Đã xóa giọng '{args.id}': {ok}")
            return

        # 4. ACTION: TRAIN (VieNeu-TTS Neural Voice Cloning)
        elif args.action == "train":
            if not args.name and not args.id:
                raise ValueError("Phải cung cấp ít nhất --name hoặc --id để huấn luyện.")

            input_paths = []
            if args.audio_dir and os.path.exists(args.audio_dir):
                input_paths.append(Path(args.audio_dir))
            for f in args.audio_files:
                if os.path.exists(f):
                    input_paths.append(Path(f))

            if not input_paths and not args.mock:
                raise ValueError("Vui lòng cung cấp ít nhất một file âm thanh hoặc thư mục ghi âm qua --audio-dir hoặc --audio-files.")

            def _cli_progress(pct: float, stage: str, msg: str):
                if args.json:
                    line = json.dumps({"type": "progress", "pct": pct, "stage": stage, "message": msg}, ensure_ascii=False)
                    print(line, flush=True)
                else:
                    print(f"[{stage.upper()}] {pct*100:.1f}%: {msg}", flush=True)

            v_id = slugify_voice_id(args.id or args.name)
            v_name = args.name or v_id

            if args.mock:
                _cli_progress(0.2, "mock_init", "Khởi tạo mô phỏng đăng ký giọng...")
                dummy_wav = registry.storage_dir / v_id / "reference.wav"
                dummy_wav.parent.mkdir(parents=True, exist_ok=True)
                dummy_wav.write_bytes(b"RIFF" + b"\x00" * 400)
                profile = registry.save_voice_vieneu(
                    voice_id=v_id,
                    name=v_name,
                    ref_audio_path=dummy_wav,
                    metadata={"mock": True}
                )
                _cli_progress(1.0, "done", "Hoàn tất đăng ký giả lập!")
                res = {
                    "success": True,
                    "voice_id": v_id,
                    "name": v_name,
                    "engine": "vieneu",
                    "reference_path": profile.get("reference_path"),
                }
            else:
                vieneu_tts = VieNeuTTS.get_instance()
                _cli_progress(0.1, "init", "Khởi tạo mô hình VieNeu-TTS Neural Cloning...")
                
                # Tìm file âm thanh hợp lệ đầu tiên
                first_audio = None
                for p in input_paths:
                    if p.is_file():
                        first_audio = p
                        break
                    elif p.is_dir():
                        for sub in p.iterdir():
                            if sub.suffix.lower() in [".wav", ".mp3", ".m4a", ".flac", ".ogg"]:
                                first_audio = sub
                                break
                    if first_audio:
                        break
                
                if not first_audio or not first_audio.exists():
                    raise ValueError("Không tìm thấy file âm thanh mẫu hợp lệ để nhân bản giọng.")

                _cli_progress(0.4, "extract_timbre", f"Trích xuất đặc trưng âm sắc từ {first_audio.name}...")
                
                res_enroll = vieneu_tts.enroll_voice(
                    voice_id=v_id,
                    ref_audio_path=first_audio,
                    name=v_name,
                    save=True
                )
                
                _cli_progress(0.8, "register_profile", "Lưu hồ sơ giọng nói vào Sub-Video Registry...")
                profile = registry.save_voice_vieneu(
                    voice_id=v_id,
                    name=v_name,
                    ref_audio_path=Path(res_enroll["reference_audio"]),
                    metadata={"source": str(first_audio), "engine": "vieneu"}
                )
                _cli_progress(1.0, "done", "Hoàn tất đăng ký giọng VieNeu-TTS thành công!")
                
                res = {
                    "success": True,
                    "voice_id": v_id,
                    "name": v_name,
                    "engine": "vieneu",
                    "reference_path": profile.get("reference_path"),
                }

            if args.json:
                print(json.dumps(res, ensure_ascii=False, indent=2))
            else:
                print("\n=== HUẤN LUYỆN / NHÂN BẢN HOÀN TẤT THÀNH CÔNG ===")
                print(f"Tên giọng: {res['name']}")
                print(f"Mã giọng (ID): {res['voice_id']}")
                print(f"Engine: VieNeu-TTS 48kHz")
                if res.get('reference_path'):
                    print(f"Reference audio: {res['reference_path']}")
                print(f"Dùng mã 'custom:{res['voice_id']}' để tạo thuyết minh!")
            return

        # 5. ACTION: TEST / SPEAK
        elif args.action == "test":
            if not args.id:
                raise ValueError("Thiếu tham số --id của giọng cần đọc thử.")
            if not args.text:
                raise ValueError("Thiếu tham số --text nội dung cần đọc.")

            output_file = Path(args.output).resolve() if args.output else Path.cwd() / f"test_{args.id}.mp3"
            hybrid = HybridTTS(registry=registry)

            res_path = hybrid.synthesize_segment(
                text=args.text,
                output_path=output_file,
                voice=args.id,
                speed_factor=args.speed,
            )

            if args.json:
                print(json.dumps({
                    "success": True,
                    "voice_id": args.id,
                    "audio_path": str(res_path),
                    "file_size": res_path.stat().st_size,
                }, ensure_ascii=False))
            else:
                print(f"Đã sinh audio thành công: {res_path} ({res_path.stat().st_size} bytes)")
            return

        # 6. ACTION: RENAME / UPDATE NAME
        elif args.action == "rename":
            if not args.id:
                raise ValueError("Thiếu tham số --id của giọng cần đổi tên.")
            if not args.name or not args.name.strip():
                raise ValueError("Thiếu tham số --name tên mới.")
            v_id = slugify_voice_id(args.id)
            updated = registry.update_voice_name(v_id, args.name.strip())
            if not updated:
                raise ValueError(f"Không tìm thấy giọng '{v_id}' để đổi tên.")
            if args.json:
                print(json.dumps({
                    "success": True,
                    "voice_id": v_id,
                    "name": updated["name"],
                }, ensure_ascii=False))
            else:
                print(f"Đã cập nhật tên giọng '{v_id}' thành công: '{updated['name']}'")
            return

    except Exception as e:
        if args.json:
            print(json.dumps({"success": False, "error": str(e)}, ensure_ascii=False))
        else:
            print(f"LỖI: {e}", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
