"""
voice_registry.py
=================
Quản lý danh mục và hồ sơ các giọng đọc cá nhân hóa (Custom Voice Profiles)
được huấn luyện / đăng ký bởi VieNeu-TTS (48kHz Neural Voice Cloning) trong Sub-Video.

Lưu trữ mặc định tại: ~/.subvideo/voices/<voice_id>/
Mỗi giọng gồm:
- metadata.json (thông tin cấu hình, id, tên, ngày tạo, reference_file)
- reference.wav (file âm thanh mẫu mono PCM 24kHz/48kHz)
"""

import datetime
import json
import logging
import os
import re
import shutil
from pathlib import Path
from typing import Any, Dict, List, Optional

logger = logging.getLogger("sub_video.voice_clone")


def get_default_voices_dir() -> Path:
    """Trả về thư mục gốc lưu trữ các model giọng tùy chỉnh."""
    env_dir = os.environ.get("SUBVIDEO_VOICES_DIR")
    if env_dir:
        p = Path(env_dir).expanduser().resolve()
    else:
        p = Path.home() / ".subvideo" / "voices"
    p.mkdir(parents=True, exist_ok=True)
    return p


def slugify_voice_id(name: str) -> str:
    """Chuyển đổi tên giọng bất kỳ thành ID định danh an toàn (slug)."""
    s = name.strip().lower()
    # Chuyển ký tự tiếng Việt có dấu sang không dấu cơ bản
    substitutions = {
        'à': 'a', 'á': 'a', 'ả': 'a', 'ã': 'a', 'ạ': 'a',
        'ă': 'a', 'ằ': 'a', 'ắ': 'a', 'ẳ': 'a', 'ẵ': 'a', 'ặ': 'a',
        'â': 'a', 'ầ': 'a', 'ấ': 'a', 'ẩ': 'a', 'ẫ': 'a', 'ậ': 'a',
        'đ': 'd',
        'è': 'e', 'é': 'e', 'ẻ': 'e', 'ẽ': 'e', 'ẹ': 'e',
        'ê': 'e', 'ề': 'e', 'ế': 'e', 'ể': 'e', 'ễ': 'e', 'ệ': 'e',
        'ì': 'i', 'í': 'i', 'ỉ': 'i', 'ĩ': 'i', 'ị': 'i',
        'ò': 'o', 'ó': 'o', 'ỏ': 'o', 'õ': 'o', 'ọ': 'o',
        'ô': 'o', 'ồ': 'o', 'ố': 'o', 'ổ': 'o', 'ỗ': 'o', 'ộ': 'o',
        'ơ': 'o', 'ờ': 'o', 'ớ': 'o', 'ở': 'o', 'ỡ': 'o', 'ợ': 'o',
        'ù': 'u', 'ú': 'u', 'ủ': 'u', 'ũ': 'u', 'ụ': 'u',
        'ư': 'u', 'ừ': 'u', 'ứ': 'u', 'ử': 'u', 'ữ': 'u', 'ự': 'u',
        'ỳ': 'y', 'ý': 'y', 'ỷ': 'y', 'ỹ': 'y', 'ỵ': 'y',
    }
    for k, v in substitutions.items():
        s = s.replace(k, v)
    s = re.sub(r'[^a-z0-9_-]+', '_', s)
    s = re.sub(r'_+', '_', s).strip('_-')
    return s or "voice_custom"


class VoiceProfileRegistry:
    """Registry quản lý danh sách và thông tin chi tiết các model giọng RVC."""

    def __init__(self, storage_dir: Optional[Path] = None):
        self.storage_dir = Path(storage_dir).expanduser().resolve() if storage_dir else get_default_voices_dir()
        self.storage_dir.mkdir(parents=True, exist_ok=True)

    def list_voices(self) -> List[Dict[str, Any]]:
        """Quét và trả về danh sách toàn bộ giọng đã huấn luyện có trên máy."""
        voices = []
        if not self.storage_dir.exists():
            return voices

        for item in sorted(self.storage_dir.iterdir()):
            if item.is_dir():
                meta_path = item / "metadata.json"
                if meta_path.exists():
                    try:
                        with open(meta_path, "r", encoding="utf-8") as f:
                            data = json.load(f)
                            engine_type = data.get("engine", "rvc_hybrid")
                            model_filename = data.get("model_file") or f"{item.name}.pth"
                            model_file = item / model_filename
                            ref_file = item / (data.get("reference_file") or "reference.wav")

                            # Kiểm tra tính hợp lệ: file RVC model hoặc VieNeu reference audio
                            is_valid = False
                            if model_file.exists():
                                data["model_path"] = str(model_file)
                                is_valid = True
                            if ref_file.exists():
                                data["reference_path"] = str(ref_file)
                                is_valid = True
                            elif engine_type == "vieneu":
                                is_valid = True

                            if is_valid:
                                index_filename = data.get("index_file")
                                if index_filename:
                                    index_file = item / index_filename
                                    data["index_path"] = str(index_file) if index_file.exists() else None
                                else:
                                    data["index_path"] = None
                                data["voice_dir"] = str(item)
                                voices.append(data)
                    except Exception as e:
                        logger.warning(f"Lỗi đọc metadata giọng tại {item}: {e}")
        return voices

    def get_voice(self, voice_id: str) -> Optional[Dict[str, Any]]:
        """Lấy thông tin cấu hình chi tiết của 1 giọng theo ID."""
        clean_id = self.resolve_voice_id(voice_id)
        if not clean_id:
            return None

        voice_dir = self.storage_dir / clean_id
        meta_path = voice_dir / "metadata.json"
        if not meta_path.exists():
            return None

        try:
            with open(meta_path, "r", encoding="utf-8") as f:
                data = json.load(f)
            engine_type = data.get("engine", "rvc_hybrid")
            model_filename = data.get("model_file") or f"{clean_id}.pth"
            model_file = voice_dir / model_filename
            ref_file = voice_dir / (data.get("reference_file") or "reference.wav")

            is_valid = False
            if model_file.exists():
                data["model_path"] = str(model_file)
                is_valid = True
            if ref_file.exists():
                data["reference_path"] = str(ref_file)
                is_valid = True
            elif engine_type == "vieneu":
                is_valid = True

            if not is_valid:
                return None

            index_filename = data.get("index_file")
            if index_filename:
                index_file = voice_dir / index_filename
                data["index_path"] = str(index_file) if index_file.exists() else None
            else:
                data["index_path"] = None
            data["voice_dir"] = str(voice_dir)
            return data
        except Exception as e:
            logger.error(f"Lỗi nạp giọng {voice_id}: {e}")
            return None

    def voice_exists(self, voice_id: str) -> bool:
        """Kiểm tra giọng có tồn tại trong hệ thống hay không."""
        return self.get_voice(voice_id) is not None

    def resolve_voice_id(self, raw_voice: Optional[str]) -> Optional[str]:
        """
        Phân giải chuỗi đầu vào thành voice_id chuẩn:
        - 'custom:my_voice' -> 'my_voice'
        - 'rvc:my_voice'    -> 'my_voice'
        - 'vieneu:my_voice' -> 'my_voice'
        - 'my_voice'        -> 'my_voice' (nếu tồn tại trong thư mục)
        """
        if not raw_voice:
            return None
        v = raw_voice.strip()
        if v.startswith("custom:"):
            return v[len("custom:"):].strip()
        if v.startswith("rvc:"):
            return v[len("rvc:"):].strip()
        if v.startswith("vieneu:"):
            return v[len("vieneu:"):].strip()

        # Kiểm tra xem có trùng ID thư mục nào không
        candidate = self.storage_dir / v
        if (candidate / "metadata.json").exists():
            return v
        return None

    def save_voice(
        self,
        voice_id: str,
        name: str,
        model_path: Path,
        index_path: Optional[Path] = None,
        base_voice: str = "vi-VN-HoaiMyNeural",
        pitch_shift: int = 0,
        index_rate: float = 0.75,
        metadata: Optional[Dict[str, Any]] = None,
    ) -> Dict[str, Any]:
        """Lưu hoặc cập nhật một hồ sơ giọng đã huấn luyện vào hệ thống."""
        clean_id = slugify_voice_id(voice_id)
        target_dir = self.storage_dir / clean_id
        target_dir.mkdir(parents=True, exist_ok=True)

        target_model = target_dir / f"{clean_id}.pth"
        if Path(model_path).resolve() != target_model.resolve():
            shutil.copy2(str(model_path), str(target_model))

        target_index = None
        if index_path and Path(index_path).exists():
            target_index = target_dir / f"{clean_id}.index"
            if Path(index_path).resolve() != target_index.resolve():
                shutil.copy2(str(index_path), str(target_index))

        now_iso = datetime.datetime.now().isoformat()
        profile: Dict[str, Any] = {
            "id": clean_id,
            "name": name.strip() or clean_id,
            "engine": "rvc_hybrid",
            "model_file": target_model.name,
            "index_file": target_index.name if target_index else None,
            "base_voice": base_voice or "vi-VN-HoaiMyNeural",
            "pitch_shift": int(pitch_shift),
            "index_rate": float(index_rate),
            "created_at": now_iso,
            "updated_at": now_iso,
            "metadata": metadata or {},
        }

        meta_path = target_dir / "metadata.json"
        with open(meta_path, "w", encoding="utf-8") as f:
            json.dump(profile, f, ensure_ascii=False, indent=2)

        profile["model_path"] = str(target_model)
        profile["index_path"] = str(target_index) if target_index else None
        profile["voice_dir"] = str(target_dir)

        logger.info(f"Đã lưu hồ sơ giọng tùy chỉnh thành công: {clean_id} ({name}) tại {target_dir}")
        return profile

    def save_voice_vieneu(
        self,
        voice_id: str,
        name: str,
        ref_audio_path: Path,
        metadata: Optional[Dict[str, Any]] = None,
    ) -> Dict[str, Any]:
        """Lưu hoặc cập nhật một hồ sơ giọng VieNeu-TTS vào hệ thống."""
        clean_id = slugify_voice_id(voice_id)
        target_dir = self.storage_dir / clean_id
        target_dir.mkdir(parents=True, exist_ok=True)

        target_ref = target_dir / "reference.wav"
        if Path(ref_audio_path).resolve() != target_ref.resolve() and Path(ref_audio_path).exists():
            shutil.copy2(str(ref_audio_path), str(target_ref))

        now_iso = datetime.datetime.now().isoformat()
        profile: Dict[str, Any] = {
            "id": clean_id,
            "name": name.strip() or clean_id,
            "engine": "vieneu",
            "reference_file": target_ref.name if target_ref.exists() else None,
            "created_at": now_iso,
            "updated_at": now_iso,
            "metadata": metadata or {},
        }

        meta_path = target_dir / "metadata.json"
        with open(meta_path, "w", encoding="utf-8") as f:
            json.dump(profile, f, ensure_ascii=False, indent=2)

        profile["reference_path"] = str(target_ref) if target_ref.exists() else None
        profile["voice_dir"] = str(target_dir)

        logger.info(f"Đã lưu hồ sơ giọng VieNeu thành công: {clean_id} ({name}) tại {target_dir}")
        return profile

    def update_voice_name(self, voice_id: str, new_name: str) -> Optional[Dict[str, Any]]:
        """Cập nhật tên hiển thị của một hồ sơ giọng đã có."""
        clean_id = self.resolve_voice_id(voice_id)
        if not clean_id:
            clean_id = slugify_voice_id(voice_id)
        profile = self.get_voice(clean_id)
        if not profile:
            return None
        profile["name"] = new_name.strip()
        profile["updated_at"] = datetime.datetime.now().isoformat()
        meta_path = self.storage_dir / clean_id / "metadata.json"
        if meta_path.parent.exists():
            meta_path.write_text(json.dumps(profile, ensure_ascii=False, indent=2), encoding="utf-8")
            logger.info(f"Đã đổi tên giọng {clean_id} thành: '{new_name.strip()}'")
            return profile
        return None

    def delete_voice(self, voice_id: str) -> bool:
        """Xóa vĩnh viễn một giọng khỏi hệ thống."""
        clean_id = self.resolve_voice_id(voice_id)
        if not clean_id:
            return False

        target_dir = self.storage_dir / clean_id
        if target_dir.exists():
            try:
                shutil.rmtree(target_dir)
                logger.info(f"Đã xóa giọng tùy chỉnh: {clean_id}")
                return True
            except Exception as e:
                logger.error(f"Lỗi xóa giọng {clean_id}: {e}")
                return False
        return False
