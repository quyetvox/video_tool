"""
vieneu_tts.py
=============
Engine tổng hợp giọng đọc VieNeu-TTS (48kHz End-to-End Neural TTS):
1. Voice Cloning Zero-Shot: Nhân bản chất giọng tự nhiên trực tiếp từ file mẫu.
2. Chất lượng 48,000 Hz: Âm thanh trong trẻo, chân thực, phát âm tiếng Việt và
   thuật ngữ tiếng Anh tự nhiên không cần qua RVC.
3. ONNX Runtime Inference: Tối ưu hóa trên macOS CPU/MPS và Windows, không phụ thuộc PyTorch khi suy luận.
4. Cache đa tầng: Tăng tốc tái xuất và quản lý phiên bản giọng đọc.
"""

import asyncio
import hashlib
import logging
import os
import re
import shutil
import subprocess
import threading
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

logger = logging.getLogger("sub_video.vieneu_tts")

_VIENEU_LOCK = threading.Lock()
_ENGINE_INSTANCE = None


def normalize_vietnamese_for_vieneu(text: str) -> str:
    """Chuẩn hóa cơ bản cho VieNeu-TTS (VieNeu đã có sẵn Sea-G2P và normalizer nội bộ)."""
    t = text.strip()
    if not t:
        return ""
    # Chuẩn hóa tiền tệ và số phổ biến
    t = re.sub(r'(\d+)\s*\$', r'\1 đô la', t)
    t = re.sub(r'\$\s*(\d+)', r'\1 đô la', t)
    t = re.sub(r'(\d+)\s*k(?=\s|$|[.,!?])', r'\1 nghìn', t, flags=re.IGNORECASE)
    t = re.sub(r'(\d+)\s*tr(?=\s|$|[.,!?])', r'\1 triệu', t, flags=re.IGNORECASE)
    t = re.sub(r'(\d+)\s*%', r'\1 phần trăm', t)
    # Loại bỏ ký tự định dạng markdown thừa
    t = t.replace('`', '')
    t = re.sub(r'[\~\|\^\*#_]', '', t)
    t = re.sub(r'\s+', ' ', t).strip()
    return t


def _ensure_vieneu_imported():
    """Tự động phát hiện và liên kết thư mục chứa vieneu nếu chưa có trong sys.path."""
    try:
        # pyrefly: ignore[missing-import]
        import vieneu
        return vieneu
    except ImportError:
        import sys
        from pathlib import Path
        candidate_paths = [
            "/Library/Frameworks/Python.framework/Versions/3.11/lib/python3.11/site-packages",
            "/usr/local/lib/python3.11/site-packages",
            str(Path.home() / "Documents/projects/video/Sub-Video/.venv/lib/python3.11/site-packages"),
            str(Path.home() / ".subvideo/site-packages"),
            str(Path.home() / "Library/Application Support/SubVideo/engine/ai_packages"),
        ]
        for cp in candidate_paths:
            if Path(cp).exists() and cp not in sys.path:
                sys.path.insert(0, cp)
                try:
                    # pyrefly: ignore[missing-import]
                    import vieneu
                    return vieneu
                except ImportError:
                    pass
        raise ImportError("No module named 'vieneu'")


class VieNeuTTS:
    """Đầu não xử lý VieNeu-TTS với thread lock an toàn và cơ chế cache chuẩn xác."""

    _INSTANCE: Optional['VieNeuTTS'] = None

    def __init__(self):
        self._engine = None
        self.cache_dir = Path.home() / ".subvideo" / "vieneu_tts_cache"
        self.cache_dir.mkdir(parents=True, exist_ok=True)

    @classmethod
    def get_instance(cls) -> 'VieNeuTTS':
        if cls._INSTANCE is None:
            cls._INSTANCE = cls()
        return cls._INSTANCE

    @staticmethod
    def is_available() -> bool:
        """Kiểm tra thư viện vieneu có cài đặt và sẵn sàng hoạt động hay không."""
        try:
            _ensure_vieneu_imported()
            return True
        except ImportError:
            return False

    def get_engine(self):
        """Khởi tạo hoặc trả về singleton engine VieNeu(mode='v3turbo')."""
        global _ENGINE_INSTANCE
        if _ENGINE_INSTANCE is None:
            with _VIENEU_LOCK:
                if _ENGINE_INSTANCE is None:
                    _ensure_vieneu_imported()
                    # pyrefly: ignore[missing-import]
                    from vieneu import Vieneu
                    logger.info("Đang khởi tạo mô hình VieNeu-TTS (mode=v3turbo)...")
                    _ENGINE_INSTANCE = Vieneu(mode="v3turbo")
        return _ENGINE_INSTANCE

    def get_cache_path(self, text: str, voice: str, speed_factor: float) -> Path:
        """Tạo đường dẫn cache duy nhất theo nội dung, voice và tốc độ."""
        key = f"vieneu_{text}_{voice}_{speed_factor:.2f}".encode("utf-8")
        h = hashlib.md5(key).hexdigest()
        return self.cache_dir / f"{h}.mp3"

    def enroll_voice(
        self,
        voice_id: str,
        ref_audio_path: Path,
        name: Optional[str] = None,
        save: bool = True,
    ) -> Dict[str, Any]:
        """
        Đăng ký một giọng nói mẫu vào VieNeu-TTS.
        Trích xuất đặc trưng âm sắc (speaker embedding) và lưu vào preset voices.
        """
        ref_p = Path(ref_audio_path).resolve()
        if not ref_p.exists():
            raise FileNotFoundError(f"Không tìm thấy file âm thanh mẫu: {ref_p}")

        # Chuẩn hóa âm thanh mẫu về WAV PCM 24kHz Mono nếu cần
        clean_wav = ref_p
        if ref_p.suffix.lower() != ".wav":
            clean_wav = ref_p.parent / f"{ref_p.stem}_converted.wav"
            cmd = ["ffmpeg", "-y", "-i", str(ref_p), "-ar", "24000", "-ac", "1", str(clean_wav)]
            subprocess.run(cmd, check=True, capture_output=True)

        engine = self.get_engine()
        with _VIENEU_LOCK:
            engine.add_voice(name=voice_id, ref_audio=str(clean_wav), save=save)

        return {
            "id": voice_id,
            "name": name or voice_id,
            "engine": "vieneu",
            "reference_audio": str(clean_wav),
            "status": "enrolled",
        }

    def list_preset_voices(self) -> List[Tuple[str, str]]:
        """Lấy danh sách các giọng có sẵn trong VieNeu-TTS."""
        try:
            engine = self.get_engine()
            return engine.list_preset_voices()
        except Exception as e:
            logger.warning(f"Không thể lấy danh sách giọng VieNeu: {e}")
            return []

    def synthesize_segment(
        self,
        text: str,
        output_path: Path,
        voice: str = "ban_ghi_moi_17",
        ref_audio: Optional[Path] = None,
        speed_factor: float = 1.0,
    ) -> Path:
        """
        Sinh âm thanh 48kHz bằng VieNeu-TTS cho một câu văn bản.
        
        Args:
            text: Văn bản cần đọc
            output_path: File âm thanh đích (.mp3 hoặc .wav)
            voice: Tên giọng đã enroll hoặc alias
            ref_audio: File âm thanh mẫu nếu dùng zero-shot trực tiếp
            speed_factor: Tốc độ đọc (1.0 = bình thường)
        """
        out_p = Path(output_path).resolve()
        clean_text = normalize_vietnamese_for_vieneu(text)
        if not clean_text:
            raise ValueError("Văn bản đọc trống.")

        # Resolve voice id nếu có tiền tố custom: hoặc vieneu:
        clean_voice = voice
        if clean_voice.startswith("custom:"):
            clean_voice = clean_voice[len("custom:"):].strip()
        elif clean_voice.startswith("vieneu:"):
            clean_voice = clean_voice[len("vieneu:"):].strip()

        # 1. Kiểm tra cache
        cache_file = self.get_cache_path(clean_text, clean_voice, speed_factor)
        if cache_file.exists() and cache_file.stat().st_size > 500:
            try:
                out_p.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(str(cache_file), str(out_p))
                return out_p
            except Exception:
                pass

        # Tự động tra cứu file reference.wav từ VoiceProfileRegistry nếu chưa có hoặc không tồn tại
        if not ref_audio or not Path(ref_audio).exists():
            try:
                from engine.features.voice_clone.voice_registry import VoiceProfileRegistry
                profile = VoiceProfileRegistry().get_voice(clean_voice)
                if profile and profile.get("reference_path") and Path(profile["reference_path"]).exists():
                    ref_audio = Path(profile["reference_path"])
            except Exception:
                pass

        # 2. Suy luận bằng VieNeu Engine với thread lock
        engine = self.get_engine()
        import soundfile as sf

        with _VIENEU_LOCK:
            # Nếu có ref_audio hợp lệ (zero-shot cloning), ưu tiên dùng ref_audio
            if ref_audio and Path(ref_audio).exists():
                audio_data = engine.infer(clean_text, ref_audio=str(ref_audio))
            else:
                audio_data = engine.infer(clean_text, voice=clean_voice)

        sample_rate = getattr(engine, "sample_rate", 48000)

        # 3. Lưu âm thanh raw vào file tạm
        temp_dir = self.cache_dir / "temp_intermediates"
        temp_dir.mkdir(parents=True, exist_ok=True)
        h = hashlib.md5(f"{clean_text}_{clean_voice}_{os.getpid()}_{threading.get_ident()}".encode("utf-8")).hexdigest()
        raw_wav = temp_dir / f"vieneu_raw_{h}.wav"
        sf.write(str(raw_wav), audio_data, sample_rate)

        # 4. Điều chỉnh tốc độ (speed_factor) bằng ffmpeg atempo nếu cần
        proc_wav = raw_wav
        if abs(speed_factor - 1.0) > 0.02:
            speed_wav = temp_dir / f"vieneu_speed_{h}.wav"
            spd = max(0.5, min(3.0, float(speed_factor)))
            atempo_filter = f"atempo={spd:.3f}" if spd <= 2.0 else f"atempo=2.0,atempo={spd / 2.0:.3f}"
            cmd = ["ffmpeg", "-y", "-i", str(raw_wav), "-filter:a", atempo_filter, str(speed_wav)]
            try:
                subprocess.run(cmd, check=True, capture_output=True)
                proc_wav = speed_wav
            except Exception as e:
                logger.warning(f"Lỗi atempo cho VieNeu audio: {e}")

        # 5. Xuất ra định dạng đích (.mp3 hoặc .wav)
        out_p.parent.mkdir(parents=True, exist_ok=True)
        if out_p.suffix.lower() == ".mp3":
            cmd = ["ffmpeg", "-y", "-i", str(proc_wav), "-b:a", "192k", str(out_p)]
            try:
                subprocess.run(cmd, check=True, capture_output=True)
            except Exception:
                shutil.copy2(str(proc_wav), str(out_p))
        else:
            shutil.copy2(str(proc_wav), str(out_p))

        # 6. Lưu vào cache
        if out_p.exists() and out_p.stat().st_size > 500:
            try:
                shutil.copy2(str(out_p), str(cache_file))
            except Exception:
                pass

        # Dọn dẹp file tạm
        try:
            if raw_wav.exists():
                raw_wav.unlink()
            if proc_wav != raw_wav and proc_wav.exists():
                proc_wav.unlink()
        except Exception:
            pass

        return out_p

