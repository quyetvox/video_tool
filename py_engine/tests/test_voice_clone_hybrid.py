"""
test_voice_clone_hybrid.py
===========================
Bộ kiểm thử toàn diện (Unit Tests) cho tính năng Huấn luyện / Nhân bản giọng
và Tổng hợp giọng đọc cá nhân hóa VieNeu-TTS (48kHz Neural Voice Cloning).
"""

import json
import os
import shutil
import tempfile
from pathlib import Path
from unittest.mock import MagicMock, patch

import pytest

from engine.features.voice_clone.voice_registry import (
    VoiceProfileRegistry,
    slugify_voice_id,
)
from engine.features.voice_clone.vieneu_tts import VieNeuTTS
from engine.features.voice_clone.hybrid_tts import HybridTTS
from engine.pipeline.plugins.tts.preset_tts import Plugin as PresetTTSPlugin
from engine.shared.movie_review_tts import MovieReviewTTS
from engine.features.tts_studio.tts_studio_tool import get_all_voices


@pytest.fixture
def temp_voice_storage():
    """Tạo thư mục lưu trữ giọng tạm thời cho kiểm thử."""
    tmp_dir = Path(tempfile.mkdtemp(prefix="test_subvideo_voices_"))
    yield tmp_dir
    shutil.rmtree(tmp_dir, ignore_errors=True)


class TestVoiceProfileRegistry:
    def test_slugify(self):
        assert slugify_voice_id("Giọng Review Phim Hay!") == "giong_review_phim_hay"
        assert slugify_voice_id("Hoài My 123") == "hoai_my_123"
        assert slugify_voice_id("   ") == "voice_custom"

    def test_save_and_list_voices_vieneu(self, temp_voice_storage):
        registry = VoiceProfileRegistry(storage_dir=temp_voice_storage)
        assert len(registry.list_voices()) == 0

        # Tạo file âm thanh mẫu giả lập
        dummy_wav = temp_voice_storage / "sample.wav"
        dummy_wav.write_bytes(b"RIFF" + b"\x00" * 400)

        profile = registry.save_voice_vieneu(
            voice_id="chu_kenh",
            name="Chủ Kênh Official",
            ref_audio_path=dummy_wav,
            metadata={"desc": "Giọng đọc chính thức VieNeu"},
        )

        assert profile["id"] == "chu_kenh"
        assert profile["name"] == "Chủ Kênh Official"
        assert profile["engine"] == "vieneu"

        # Quét lại danh sách
        voices = registry.list_voices()
        assert len(voices) == 1
        assert voices[0]["id"] == "chu_kenh"
        assert voices[0]["name"] == "Chủ Kênh Official"
        assert voices[0]["engine"] == "vieneu"

        # Lấy chi tiết
        fetched = registry.get_voice("chu_kenh")
        assert fetched is not None
        assert fetched["engine"] == "vieneu"

        # Resolve voice ID
        assert registry.resolve_voice_id("custom:chu_kenh") == "chu_kenh"
        assert registry.resolve_voice_id("vieneu:chu_kenh") == "chu_kenh"
        assert registry.resolve_voice_id("chu_kenh") == "chu_kenh"
        assert registry.resolve_voice_id("unknown_voice") is None

        # Xóa
        assert registry.delete_voice("chu_kenh") is True
        assert len(registry.list_voices()) == 0


class TestVoiceTrainCLI:
    def test_cli_train_mock(self, temp_voice_storage):
        from engine.cli.voice_train_cli import main
        import sys

        test_args = [
            "voice_train_cli.py",
            "--action", "train",
            "--id", "giong_moi",
            "--name", "Giọng Mới Test",
            "--mock",
            "--json"
        ]

        with patch("engine.features.voice_clone.voice_registry.get_default_voices_dir", return_value=temp_voice_storage):
            with patch.object(sys, "argv", test_args):
                with patch("builtins.print") as mock_print:
                    main()
                    assert mock_print.called

        registry = VoiceProfileRegistry(storage_dir=temp_voice_storage)
        assert registry.voice_exists("giong_moi") is True


class TestVieNeuAndHybridTTS:
    def test_vieneu_availability(self):
        assert VieNeuTTS.is_available() is True

    def test_hybrid_tts_dispatch(self, temp_voice_storage):
        registry = VoiceProfileRegistry(storage_dir=temp_voice_storage)
        dummy_wav = temp_voice_storage / "sample.wav"
        dummy_wav.write_bytes(b"RIFF" + b"\x00" * 400)

        registry.save_voice_vieneu(
            voice_id="my_cloned_voice",
            name="Giọng Cá Nhân",
            ref_audio_path=dummy_wav,
        )

        hybrid = HybridTTS(registry=registry)

        assert hybrid.is_custom_voice("custom:my_cloned_voice") is True
        assert hybrid.is_custom_voice("my_cloned_voice") is True
        assert hybrid.is_custom_voice("vi-VN-HoaiMyNeural") is False

        out_wav = temp_voice_storage / "out.wav"
        with patch.object(VieNeuTTS, "synthesize_segment") as mock_synth:
            def _fake_synth(text, output_path, voice, ref_audio, speed_factor):
                output_path.parent.mkdir(parents=True, exist_ok=True)
                output_path.write_bytes(b"RIFF" + b"\x00" * 1000)
                return output_path
            mock_synth.side_effect = _fake_synth

            res_path = hybrid.synthesize_segment(
                text="Xin chào các bạn",
                output_path=out_wav,
                voice="custom:my_cloned_voice",
                speed_factor=1.1,
            )

            assert res_path.exists()
            assert res_path.stat().st_size > 500


class TestModuleIntegrations:
    def test_preset_tts_integration(self, temp_voice_storage):
        registry = VoiceProfileRegistry(storage_dir=temp_voice_storage)
        dummy_wav = temp_voice_storage / "sample.wav"
        dummy_wav.write_bytes(b"RIFF" + b"\x00" * 400)
        registry.save_voice_vieneu("review_voice", "Review Voice", dummy_wav)

        with patch("engine.features.voice_clone.voice_registry.get_default_voices_dir", return_value=temp_voice_storage):
            plugin = PresetTTSPlugin({})
            resolved = plugin._resolve_voice("custom:review_voice")
            assert resolved == "custom:review_voice"

            resolved_bare = plugin._resolve_voice("review_voice")
            assert resolved_bare == "custom:review_voice"

    def test_movie_review_tts_integration(self, temp_voice_storage):
        registry = VoiceProfileRegistry(storage_dir=temp_voice_storage)
        dummy_wav = temp_voice_storage / "sample.wav"
        dummy_wav.write_bytes(b"RIFF" + b"\x00" * 400)
        registry.save_voice_vieneu("movie_voice", "Movie Voice", dummy_wav)

        with patch("engine.features.voice_clone.voice_registry.get_default_voices_dir", return_value=temp_voice_storage):
            engine_type, voice_code = MovieReviewTTS.resolve_voice("custom:movie_voice")
            assert engine_type == "vieneu"
            assert voice_code == "custom:movie_voice"

            engine_type2, voice_code2 = MovieReviewTTS.resolve_voice("movie_voice")
            assert engine_type2 == "vieneu"
            assert "movie_voice" in voice_code2

            available = MovieReviewTTS.list_available_voices()
            custom_in_list = [v for v in available if v.get("id") == "custom:movie_voice"]
            assert len(custom_in_list) == 1

    def test_tts_studio_catalog_integration(self, temp_voice_storage):
        registry = VoiceProfileRegistry(storage_dir=temp_voice_storage)
        dummy_wav = temp_voice_storage / "sample.wav"
        dummy_wav.write_bytes(b"RIFF" + b"\x00" * 400)
        registry.save_voice_vieneu("studio_custom", "Giọng Tùy Chỉnh Studio", dummy_wav)

        with patch("engine.features.voice_clone.voice_registry.get_default_voices_dir", return_value=temp_voice_storage):
            voices = get_all_voices()
            custom_entries = [v for v in voices if v.get("id") == "custom:studio_custom"]
            assert len(custom_entries) == 1
            assert "Giọng Tùy Chỉnh Studio" in custom_entries[0]["name"]
            assert custom_entries[0]["engine"] == "vieneu"
