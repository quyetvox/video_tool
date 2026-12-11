"""
py_engine/engine/features/voice_clone/__init__.py
================================================
Gói tính năng huấn luyện và tổng hợp giọng nói cá nhân hóa
VieNeu-TTS (48kHz Neural Voice Cloning) trên nền tảng Sub-Video.
"""

from engine.features.voice_clone.voice_registry import (
    VoiceProfileRegistry,
    get_default_voices_dir,
    slugify_voice_id,
)
from engine.features.voice_clone.vieneu_tts import (
    VieNeuTTS,
)
from engine.features.voice_clone.hybrid_tts import (
    HybridTTS,
)

__all__ = [
    "VoiceProfileRegistry",
    "get_default_voices_dir",
    "slugify_voice_id",
    "VieNeuTTS",
    "HybridTTS",
]
