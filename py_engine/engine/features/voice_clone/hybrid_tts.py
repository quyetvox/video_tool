"""
hybrid_tts.py
=============
Engine tổng hợp giọng đọc cá nhân hóa chuẩn xác trên Sub-Video:
Chuyển đổi toàn diện sang VieNeu-TTS (48kHz Neural Voice Cloning).
Loại bỏ hoàn toàn kiến trúc Hybrid RVC v2 cũ.
Cung cấp API tương thích ngược (HybridTTS) trỏ trực tiếp vào VieNeuTTS.
"""

import hashlib
import logging
import os
import shutil
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

from engine.features.voice_clone.voice_registry import VoiceProfileRegistry
from engine.features.voice_clone.vieneu_tts import VieNeuTTS

logger = logging.getLogger("sub_video.voice_clone")


class HybridTTS:
    """
    Lớp điều phối giọng đọc cá nhân hóa (Backward-Compatible Facade).
    Tất cả các lệnh gọi tổng hợp giọng cá nhân hóa đều được chuyển trực tiếp
    sang VieNeu-TTS 48kHz để đạt độ trung thực cao nhất.
    """

    _INSTANCE: Optional['HybridTTS'] = None

    def __init__(
        self,
        registry: Optional[VoiceProfileRegistry] = None,
        converter: Optional[Any] = None,
    ):
        self.registry = registry or VoiceProfileRegistry()
        self.vieneu = VieNeuTTS.get_instance()
        self.cache_dir = Path.home() / ".subvideo" / "vieneu_tts_cache"
        self.cache_dir.mkdir(parents=True, exist_ok=True)

    @classmethod
    def get_instance(cls) -> 'HybridTTS':
        if cls._INSTANCE is None:
            cls._INSTANCE = cls()
        return cls._INSTANCE

    def is_custom_voice(self, voice: Optional[str]) -> bool:
        """Kiểm tra mã giọng có phải là giọng tùy chỉnh đã đăng ký hay không."""
        if not voice:
            return False
        clean = voice.strip()
        if clean.startswith("custom:") or clean.startswith("vieneu:"):
            return True
        return self.registry.voice_exists(clean)

    def resolve_voice_info(self, raw_voice: str) -> Optional[Dict[str, Any]]:
        """Lấy thông tin profile giọng tùy chỉnh nếu có."""
        return self.registry.get_voice(raw_voice)

    def synthesize_segment(
        self,
        text: str,
        output_path: Path,
        voice: str,
        speed_factor: float = 1.0,
        pitch_shift: Optional[int] = None,
    ) -> Path:
        """
        Sinh âm thanh chất lượng cao 48kHz cho 1 câu văn bản bằng VieNeu-TTS.
        
        Args:
            text: Văn bản cần đọc
            output_path: File âm thanh đích cần tạo
            voice: Mã giọng ('custom:my_voice' hoặc 'my_voice')
            speed_factor: Tốc độ đọc (1.0 là bình thường)
            pitch_shift: Không cần thiết trong neural clone (giữ lại để tương thích API)
        """
        out_p = Path(output_path).resolve()
        profile = self.resolve_voice_info(voice)
        
        voice_id = profile["id"] if profile else voice
        ref_path = None
        if profile and profile.get("reference_path"):
            ref_path = Path(profile["reference_path"])

        return self.vieneu.synthesize_segment(
            text=text,
            output_path=out_p,
            voice=voice_id,
            ref_audio=ref_path,
            speed_factor=speed_factor,
        )
