"""
AI blueprint and script generators using Google Gemini for Movie Review engine:
- NarrativeBlueprintGenerator (Stage 1: Plot Hierarchy Main/Subplot/Filler + True Content-Driven Adaptive Duration)
- GoldenScriptGenerator (Stage 2: Multimodal Contact Sheet + Event-Anchored Script Generation)
"""

import base64
import json
import subprocess
import time
import urllib.request
from pathlib import Path
from typing import Any, Dict, List, Optional

from .alignment import VisualAlignmentEngine
from .common import (
    calculate_word_budget,
    calculate_word_budget_from_plot_beats,
    clean_json_str,
    emit_log,
    resolve_gemini_config,
    resolve_translator_config,
)
from .detectors import TargetedSceneDetector
from .stream_resolver import RemoteStreamContext
from .subtitles import split_long_segments_by_speed


def _is_ollama_model(model_name: str, api_key: str = "", translator_type: str = "") -> bool:
    t = (translator_type or "").strip().lower()
    if t == "ollama":
        return True
    m = (model_name or "").strip().lower()
    k = (api_key or "").strip()
    if ":" in m or "ollama" in m or m.startswith("gemma") or m.startswith("qwen"):
        return True
    if not k or k.startswith("ssh-"):
        return True
    return False


def _call_ollama_cloud_json(
    prompt: str,
    model_name: str = "gemma4:31b-cloud",
    image_paths: Optional[List[Path]] = None,
    base_url: str = "http://127.0.0.1:11434",
) -> Dict[str, Any]:
    """
    Gọi mô hình Cloud Free qua cổng Ollama (mặc định gemma4:31b-cloud),
    hỗ trợ truyền kèm lưới ảnh Contact Sheet (multimodal images) và ép chuẩn JSON.
    """
    effective_model = model_name if (":" in (model_name or "")) else "gemma4:31b-cloud"
    payload_dict: Dict[str, Any] = {
        "model": effective_model,
        "prompt": prompt,
        "format": "json",
        "stream": False,
    }
    if image_paths:
        encoded_imgs: List[str] = []
        for p in image_paths[:4]:
            try:
                if Path(p).is_file():
                    encoded_imgs.append(base64.b64encode(Path(p).read_bytes()).decode("ascii"))
            except Exception:
                pass
        if encoded_imgs:
            payload_dict["images"] = encoded_imgs

    effective_base_url = (base_url or "http://127.0.0.1:11434").rstrip("/")
    url = f"{effective_base_url}/api/generate"
    last_err: Optional[Exception] = None
    for attempt in range(3):
        current_payload = dict(payload_dict)
        if attempt == 2 and "images" in current_payload:
            # Nếu đính kèm ảnh Contact Sheet làm model trả rỗng, thử lại chỉ với văn bản ở lần cuối
            current_payload.pop("images", None)
        if attempt > 0:
            # Gia cố chỉ dẫn hệ thống ở các lần thử tiếp theo để ép model chỉ xuất JSON thuần túy
            current_payload["prompt"] = (
                "BẮT BUỘC CHỈ XUẤT DUY NHẤT CHUỖI JSON HỢP LỆ (BẮT ĐẦU BẰNG '{' HOẶC '[' VÀ KẾT THÚC BẰNG '}' HOẶC ']'). "
                "TUYỆT ĐỐI KHÔNG VIẾT BẤT KỲ CÂU CHÀO, CÂU HỎI HAY GIẢI THÍCH NÀO NGOÀI JSON.\n\n"
                + prompt
            )
        data_bytes = json.dumps(current_payload).encode("utf-8")
        req = urllib.request.Request(
            url,
            data=data_bytes,
            headers={"Content-Type": "application/json"},
        )
        try:
            with urllib.request.urlopen(req, timeout=240) as resp:
                resp_json = json.loads(resp.read().decode("utf-8"))
                raw_text = str(resp_json.get("response", "")).strip()
                if not raw_text:
                    raise ValueError("Empty response from Ollama Cloud")
                cleaned = clean_json_str(raw_text)
                if not cleaned or (not cleaned.startswith("{") and not cleaned.startswith("[")):
                    raise ValueError(f"Ollama trả về văn bản không phải JSON: {raw_text[:160]}")
                return json.loads(cleaned)
        except Exception as e:
            last_err = e
            emit_log("warning", f"⚠️ [OLLAMA RETRY {attempt+1}/3] {e}")
            if attempt < 2:
                time.sleep(1.5 * (attempt + 1))
    raise last_err if last_err else RuntimeError("Ollama Cloud JSON call failed")


def _build_fallback_blueprint(
    movie_title: str,
    genre: str,
    video_duration_sec: float,
    target_duration_sec: Optional[int],
    speed_factor: float,
    review_style: str = "story_review",
) -> Dict[str, Any]:
    """
    Sinh blueprint dự phòng thông minh khi các dịch vụ AI tạm thời không phản hồi JSON hợp lệ,
    đảm bảo pipeline không bao giờ bị gián đoạn hay crash bất ngờ.
    """
    m_dur = max(60.0, float(video_duration_sec or 3600.0))
    budget = calculate_word_budget(
        target_duration_sec=target_duration_sec,
        speed_factor=speed_factor,
        movie_duration_sec=m_dur,
        review_style=review_style,
    )
    safe_title = movie_title or "Tác Phẩm Điện Ảnh"
    num_beats = max(4, min(12, int(round(m_dur / 480.0))))
    step_sec = m_dur / max(1, num_beats + 1)

    ranges = []
    # Hook
    ranges.append({
        "id": 1,
        "act": "hook",
        "plot_role": "main_plot",
        "importance_score": 10,
        "recommended_words": max(90, budget.get("hook_words", 120)),
        "start_sec": round(min(m_dur * 0.15, step_sec * 0.5), 1),
        "end_sec": round(min(m_dur * 0.20, step_sec * 0.5 + 45.0), 1),
        "description": f"Khoảnh khắc cao trào mở đầu hé lộ xung đột trọng tâm của {safe_title}",
    })

    # Story beats
    for i in range(1, num_beats - 1):
        s_val = round(step_sec * i, 1)
        e_val = round(min(m_dur - 30.0, s_val + 50.0), 1)
        role = "main_plot" if (i % 2 == 1 or i == num_beats - 2) else "supporting_subplot"
        ranges.append({
            "id": i + 1,
            "act": "storytelling",
            "plot_role": role,
            "importance_score": 9 if role == "main_plot" else 7,
            "recommended_words": 150,
            "start_sec": s_val,
            "end_sec": e_val,
            "description": f"Diễn biến bước ngoặt và phát triển tình tiết quan trọng phần {i}",
        })

    # Review / Outro climax
    climax_s = round(max(0.0, m_dur * 0.82), 1)
    climax_e = round(min(m_dur, climax_s + 60.0), 1)
    ranges.append({
        "id": num_beats,
        "act": "review",
        "plot_role": "main_plot",
        "importance_score": 10,
        "recommended_words": max(100, budget.get("review_words", 160)),
        "start_sec": climax_s,
        "end_sec": climax_e,
        "description": f"Đại kết cục, giải quyết mâu thuẫn lớn nhất và thông điệp lắng đọng của {safe_title}",
    })

    return {
        "movie_title": safe_title,
        "genre": genre,
        "summary": f"Bộ phim {safe_title} mang đến hành trình đầy kịch tính với những xung đột nhân quả sâu sắc và thông điệp ý nghĩa.",
        "central_thesis": f"Giá trị của niềm tin và sự can trường giúp các nhân vật vượt qua thử thách khắc nghiệt trong {safe_title}.",
        "key_arguments": [
            "Mâu thuẫn mở đầu tạo đòn bẩy cho toàn bộ hành trình",
            "Các bước ngoặt diễn biến thử thách bản lĩnh và tình cảm nhân vật",
            "Cú twist cao trào và thông điệp triết lý lắng đọng"
        ],
        "emotional_tone": "kịch tính, hấp dẫn",
        "blueprint_ranges": ranges,
        "word_budget": budget,
        "target_duration_sec": budget.get("target_duration_sec", 360),
    }


def _validate_and_sanitize_blueprint(
    blueprint_data: Dict[str, Any],
    video_duration_sec: float,
) -> Dict[str, Any]:
    """
    Chuẩn hóa và làm sạch dàn ý cốt truyện theo cấu trúc 3 Hồi chuẩn Điện Ảnh:
    1. Đảm bảo start_sec và end_sec nằm hoàn toàn trong [0, video_duration_sec].
    2. Sắp xếp đơn điệu tăng dần theo thời gian thực (start_sec).
    3. Cinematic Landmark Sanity Guard:
       - Tự động căn chỉnh các biến cố rời nhà / giải cứu (xe bay, rời khỏi nhà) về đúng mốc
         thời gian thực tế của phim điện ảnh (tối thiểu 7% - 14% thời lượng phim).
       - Khắc phục triệt để hiện tượng dồn ép sự kiện xe bay vào 4 phút đầu (410s) của phim 160 phút.
    4. Climax Dedup Guard: Tuyệt đối không để trận chiến diệt trùm cuối, vào Phòng Chứa Bí Mật
       hay phá hủy hiểm họa tối thượng xuất hiện sớm trước 70% thời lượng phim nếu đã có mốc cao trào ở Hồi 3.
    5. Đánh số ID tuần tự 1..N.
    """
    ranges = blueprint_data.get("blueprint_ranges", [])
    if not isinstance(ranges, list) or not ranges:
        return blueprint_data

    cleaned_ranges: List[Dict[str, Any]] = []
    tot = max(60.0, float(video_duration_sec or 3600.0))

    # Từ khóa nhận diện biến cố Khởi phát / Giải cứu rời nhà (Inciting Incident / Call to Adventure)
    departure_keywords = [
        "xe bay", "chiếc xe bay", "giải cứu harry", "ford anglia", "flying car",
        "thoát khỏi nhà dursley", "giải cứu khỏi", "cứu thoát harry", "nhà dursley bằng xe"
    ]

    for r in ranges:
        if not isinstance(r, dict):
            continue
        try:
            s = max(0.0, min(tot - 5.0, float(r.get("start_sec", 0.0))))
            e = max(s + 5.0, min(tot, float(r.get("end_sec", s + 60.0))))
            desc_lower = str(r.get("description", "")).lower()

            # Cinematic Landmark Sanity Guard: Nếu là biến cố xe bay / giải cứu rời nhà
            # trong phim điện ảnh dài (>= 45 phút) nhưng bị gán quá sớm (< 6% thời lượng):
            if tot >= 2700.0 and any(kw in desc_lower for kw in departure_keywords):
                min_departure_s = round(tot * 0.07, 1)  # Ví dụ 9686s * 0.07 = 678s (~11.3m)
                if s < min_departure_s:
                    dur_r = e - s
                    s = min_departure_s
                    e = min(tot, s + max(60.0, dur_r))
                    emit_log("info", f"🎯 [LANDMARK GUARD] Căn chỉnh mốc Xe Bay / Giải Cứu về đúng tiến trình điện ảnh ({s:.0f}s / {s/60:.1f}m): {desc_lower[:50]}...")

            r["start_sec"] = round(s, 1)
            r["end_sec"] = round(e, 1)
            cleaned_ranges.append(r)
        except (ValueError, TypeError):
            continue

    # Bảo toàn thứ tự nhân quả logic: nếu một biến cố trước bị đẩy mốc thời gian lên,
    # các biến cố tiếp theo trong mạch truyện phải bắt đầu sau biến cố đó (Monotonic Causality Guard)
    last_end = 0.0
    for r in cleaned_ranges:
        s_val = float(r.get("start_sec", 0.0))
        e_val = float(r.get("end_sec", s_val + 60.0))
        dur_orig = max(30.0, e_val - s_val)
        if s_val < last_end:
            s_val = round(last_end + 10.0, 1)
            e_val = round(min(tot, s_val + dur_orig), 1)
            r["start_sec"] = s_val
            r["end_sec"] = e_val
        last_end = max(last_end, float(r.get("end_sec", s_val + 30.0)))

    cleaned_ranges.sort(key=lambda x: float(x.get("start_sec", 0.0)))

    # Climax Dedup Guard: phát hiện mốc cao trào bị lặp ảo giác
    climax_keywords = [
        "tiêu diệt", "chém chết", "hạ gục", "trận chiến cuối", "final battle",
        "đâm nanh", "phá hủy linh hồn", "đâm xuyên cuốn nhật ký", "giải cứu ginny",
        "chết quái vật", "chém chết basilisk", "tiêu diệt basilisk", "đối đầu basilisk",
        "bước vào phòng chứa bí mật", "vào phòng chứa bí mật", "lối vào phòng chứa bí mật"
    ]
    act3_threshold = tot * 0.70

    has_act3_climax = any(
        float(r.get("start_sec", 0.0)) >= act3_threshold
        and any(kw in str(r.get("description", "")).lower() for kw in climax_keywords)
        for r in cleaned_ranges
    )

    deduped_ranges: List[Dict[str, Any]] = []
    seen_climax_in_act3 = False
    for r in cleaned_ranges:
        s_val = float(r.get("start_sec", 0.0))
        desc_lower = str(r.get("description", "")).lower()
        is_climax = any(kw in desc_lower for kw in climax_keywords)

        if is_climax:
            if s_val < act3_threshold and has_act3_climax:
                emit_log("info", f"🛡️ [CLIMAX GUARD] Lọc bỏ mốc cao trào ảo giác sớm ({s_val:.0f}s / {s_val/60:.1f}m): {r.get('description', '')[:55]}...")
                continue
            # Nếu trong Hồi 3 đã có 2 biến cố cao trào tương tự nhau, tránh lặp lại chi tiết trùng lặp
            if s_val >= act3_threshold:
                if "tiêu diệt basilisk" in desc_lower or "chém chết basilisk" in desc_lower:
                    if seen_climax_in_act3:
                        emit_log("info", f"🛡️ [CLIMAX GUARD] Lọc bỏ biến cố tiêu diệt quái vật bị lặp ở Hồi 3 ({s_val:.0f}s): {r.get('description', '')[:55]}...")
                        continue
                    seen_climax_in_act3 = True

        deduped_ranges.append(r)

    if not deduped_ranges:
        deduped_ranges = cleaned_ranges

    for idx, r in enumerate(deduped_ranges):
        r["id"] = idx + 1

    blueprint_data["blueprint_ranges"] = deduped_ranges
    return blueprint_data


def _clean_script_cliches(text: str) -> str:
    """Loại bỏ các văn mẫu sáo rỗng AI thường lặp lại trong kịch bản review phim."""
    if not text:
        return text
    import re
    cleaned = text
    cleaned = re.sub(r"(?i)\bthổi bùng ngọn lửa\s+phấn khích\b", "tạo nên sự phấn khích", cleaned)
    cleaned = re.sub(r"(?i)\bthổi bùng ngọn lửa\b", "làm bùng lên", cleaned)
    cleaned = re.sub(r"(?i)\bbiểu tượng cho sự nổi loạn và\b", "thể hiện sự liều lĩnh cùng", cleaned)
    cleaned = re.sub(r"(?i)\bbiểu tượng cho\b", "thể hiện", cleaned)
    cleaned = re.sub(r"(?i)\bđánh dấu khởi đầu cho những rắc rối đầy kịch tính\b", "mở màn cho chuỗi hiểm nguy liên tiếp", cleaned)
    cleaned = re.sub(r"(?i)\bđầy kịch tính\b", "đầy bất ngờ", cleaned)
    cleaned = re.sub(r"(?i)\bcú hích khởi đầu\b", "bước ngoặt quan trọng", cleaned)
    cleaned = re.sub(r"(?i)\bcú hích này không chỉ giải phóng\s+([^,]+)\s+về mặt thể xác\s+còn\b", r"pha giải cứu này đã giúp \1 thoát khỏi sự kìm kẹp và đồng thời", cleaned)
    return cleaned


def _slice_transcript_by_time_window(
    cloud_transcript: Optional[str],
    start_sec: float,
    end_sec: float,
    total_duration_sec: float = 3600.0,
    max_chars: int = 38000,
) -> str:
    """
    Trích xuất đoạn lời thoại (transcript) nằm đúng trong cửa sổ thời gian [start_sec, end_sec]
    để AI phân tích đầy đủ các phim dài 1-3 giờ mà không bị cắt cụt nửa sau phim.
    """
    if not cloud_transcript or not cloud_transcript.strip():
        return ""
    import re
    lines = cloud_transcript.strip().splitlines()
    matched_lines: List[str] = []
    ts_pattern = re.compile(r"^\[(\d+(?:\.\d+)?)s\s*-\s*(\d+(?:\.\d+)?)s\]")
    has_ts = False
    for ln in lines:
        m = ts_pattern.match(ln.strip())
        if m:
            has_ts = True
            l_s = float(m.group(1))
            l_e = float(m.group(2))
            if l_e >= start_sec - 5.0 and l_s <= end_sec + 5.0:
                matched_lines.append(ln)
    if has_ts and matched_lines:
        return "\n".join(matched_lines)[:max_chars]

    # Fallback: cắt theo tỷ lệ vị trí ký tự nếu transcript không có nhãn [start - end]
    raw = cloud_transcript.strip()
    tot = max(1.0, float(total_duration_sec))
    c_start = max(0, int((start_sec / tot) * len(raw)))
    c_end = min(len(raw), int((end_sec / tot) * len(raw)) + 2000)
    return raw[c_start:c_end][:max_chars]


class NarrativeBlueprintGenerator:
    """Stage 1: Phân tích sâu cốt truyện (Chính/Phụ/Filler) & tự động tính thời lượng theo mật độ nội dung."""

    def __init__(
        self,
        api_key: Optional[str] = None,
        model_name: Optional[str] = None,
        workspace: Optional[Path] = None,
        video_path: Optional[Path] = None,
        config_path: Optional[Path] = None
    ):
        info = resolve_translator_config(
            config_path=config_path,
            provided_key=api_key,
            provided_model=model_name,
            workspace=workspace,
            video_path=video_path
        )
        self.api_key = info["api_key"]
        self.model_name = info["model"]
        self.translator_type = info["type"]
        self.base_url = info["base_url"] or "http://127.0.0.1:11434"
        self.workspace = Path(workspace) if workspace else None

        if not self.api_key and not _is_ollama_model(self.model_name, self.api_key, self.translator_type):
            self.model_name = "gemma4:31b-cloud"
            self.translator_type = "ollama"

    def extract_audio_preview(
        self,
        video_path: Path | str,
        output_audio: Path,
        stream_ctx: Optional[RemoteStreamContext] = None,
    ) -> Path:
        """
        Bóc tách audio mono 16kHz nhẹ (24kbps) trong vài giây.
        Nếu là Remote Stream URL: ưu tiên đọc trực tiếp từ luồng audio_url nhẹ nhất mà không tải video gốc!
        """
        if output_audio.is_file() and output_audio.stat().st_size > 100_000:
            emit_log("info", f"⚡ Tái sử dụng audio preview đã có sẵn: {output_audio.name} ({output_audio.stat().st_size / 1024 / 1024:.1f}MB)")
            return output_audio

        output_audio.parent.mkdir(parents=True, exist_ok=True)
        if stream_ctx is not None:
            input_args = stream_ctx.build_ffmpeg_input_args(use_audio_stream=True)
            cmd = [
                "ffmpeg", "-y",
                *input_args,
                "-vn", "-sn",
                "-ac", "1",
                "-ar", "16000",
                "-b:a", "24k",
                str(output_audio),
            ]
            emit_log("info", f"🌐 Trích xuất luồng âm thanh siêu nhẹ trực tiếp từ Stream CDN: {output_audio.name}")
        else:
            cmd = [
                "ffmpeg", "-y", "-i", str(video_path),
                "-vn", "-sn",
                "-ac", "1",
                "-ar", "16000",
                "-b:a", "24k",
                str(output_audio)
            ]
            emit_log("info", f"Trích xuất âm thanh nén siêu nhẹ: {output_audio.name}")

        subprocess.run(cmd, capture_output=True, check=True)
        return output_audio

    def generate_blueprint(
        self,
        audio_path: Optional[Path],
        genre: str,
        target_duration_sec: Optional[int],
        speed_factor: float,
        video_duration_sec: float,
        target_lang: str = "vi",
        review_style: str = "story_review",
        custom_prompt: Optional[str] = None,
        cloud_transcript: Optional[str] = None,
        movie_title: Optional[str] = None,
    ) -> Dict[str, Any]:
        use_ollama = _is_ollama_model(self.model_name, self.api_key, getattr(self, "translator_type", ""))
        client = None
        if not use_ollama:
            from engine.shared.pkg_bootstrap import ensure_package
            if ensure_package("google.genai", "google-genai>=2.23.0",
                              extras=["google-cloud-storage>=2.0.0", "google-auth>=2.0.0"]):
                from google import genai
                client = genai.Client(api_key=self.api_key)
            else:
                use_ollama = True

        effective_movie_title = (movie_title or "").strip()
        if not effective_movie_title and hasattr(self, "workspace") and self.workspace:
            ctx_f = self.workspace / "stream_context.json"
            if ctx_f.is_file():
                try:
                    cdata = json.loads(ctx_f.read_text(encoding="utf-8"))
                    effective_movie_title = str(cdata.get("title", "")).strip()
                except Exception:
                    pass
            if not effective_movie_title:
                effective_movie_title = self.workspace.name.replace("_", " ").replace("-", " ")
        if not effective_movie_title and audio_path:
            effective_movie_title = Path(audio_path).stem.replace("_", " ").replace("-", " ")
        if not effective_movie_title:
            effective_movie_title = "Bộ Phim"
        else:
            import re
            c_t = re.sub(r"(?i)\b(?:vietsub|thuy[eế]t\s*minh|l[oồ]ng\s*ti[eế]ng|full\s*hd|hd|cam|tap\s*\d+|t[aậ]p\s*\d+)\b", "", effective_movie_title).strip()
            c_t = re.sub(r"\s+", " ", c_t).strip(" -_:,")
            if c_t:
                effective_movie_title = c_t

        is_content_driven = target_duration_sec is None or target_duration_sec <= 0

        budget = calculate_word_budget(
            target_duration_sec=target_duration_sec,
            speed_factor=speed_factor,
            movie_duration_sec=video_duration_sec,
            review_style=review_style
        )
        effective_target_sec = budget["target_duration_sec"]
        num_chapters = budget.get("num_chapters", 6)

        audio_file = None
        contents: List[Any] = []

        if cloud_transcript and len(cloud_transcript.strip()) > 200:
            emit_log("info", "☁️ [CLOUD FREE] Phân tích trực tiếp từ Transcript/Subtitles gốc (tiết kiệm 100% thời gian upload audio)...")
        elif not use_ollama and client is not None and audio_path and Path(audio_path).is_file():
            try:
                emit_log("info", "Đang tải audio lên Google AI Cloud để phân tích...")
                audio_file = client.files.upload(file=str(audio_path))
                emit_log("info", f"Upload thành công (URI: {audio_file.name}). Chờ xử lý...")

                while audio_file.state.name == "PROCESSING":
                    time.sleep(3)
                    audio_file = client.files.get(name=audio_file.name)

                if audio_file.state.name == "FAILED":
                    raise ValueError("Xử lý file audio trên Google AI thất bại.")
                contents.append(audio_file)
            except Exception as e:
                emit_log("warning", f"Không thể upload audio lên Gemini ({e}), chuyển sang phân tích Cloud Free (gemma4:31b-cloud)...")
                use_ollama = True

        genre_guidelines = {
            "linear_action": (
                "Thể loại Tuyến tính / Hành động: Cốt truyện đơn giản, hãy bỏ qua tiểu tiết, "
                "tập trung chọn các mốc thời gian có cảnh hành động gay cấn, truy đuổi, cận chiến, kỹ xảo mãn nhãn."
            ),
            "complex_psychological": (
                "Thể loại Phức tạp / Tâm lý / Trinh thám: Hãy chọn các mốc thời gian giải thích quy luật thế giới, "
                "diễn biến tâm lý bước ngoặt và các cú Twist quan trọng nhất."
            ),
            "shorts": (
                "Video Ngắn (Shorts/Reels): Hãy tập trung vào 1 biến cố éo le duy nhất và khoảnh khắc cao trào nhất."
            ),
        }.get(genre, "Chọn các mốc thời gian cao trào và nút thắt đắt giá nhất của phim.")

        user_prompt_instruction = ""
        if custom_prompt and custom_prompt.strip():
            user_prompt_instruction = f"\nĐẶC BIỆT - ĐỊNH HƯỚNG TỪ NGƯỜI DÙNG (USER PROMPT):\n\"{custom_prompt.strip()}\"\nHãy định hướng toàn bộ dàn ý, luận điểm trung tâm và lựa chọn phân cảnh theo sát yêu cầu trên.\n"

        transcript_block = ""
        if cloud_transcript and len(cloud_transcript.strip()) > 200:
            clipped_tr = cloud_transcript.strip()[:45000]
            transcript_block = f"\nBẢN GHI LỜI THOẠI GỐC KÈM MỐC THỜI GIAN (TRANSCRIPT):\n{clipped_tr}\n"

        duration_mode_instruction = (
            "CHẾ ĐỘ THỜI LƯỢNG ĐỘNG THEO NỘI DUNG (100% CONTENT-DRIVEN): Không giới hạn số mốc sự kiện hay thời lượng! "
            "Hãy rà soát toàn bộ bộ phim và liệt kê ĐẦY ĐỦ tất cả các nút thắt chính (`main_plot`) và tuyến phụ quan trọng (`supporting_subplot`), "
            "đồng thời tự ước lượng số từ cần thiết (`recommended_words` từ 90 đến 280 từ cho mỗi mốc) "
            "tùy theo mật độ thông tin thực tế của bộ phim sao cho truyền tải trọn vẹn 100% mạch phim mà không bỏ sót bất kỳ bước ngoặt nào."
            if is_content_driven
            else f"Thời lượng video review mục tiêu: ~{effective_target_sec/60.0:.1f} phút ({effective_target_sec}s)."
        )

        beats_range_instruction = (
            "Hãy liệt kê ĐẦY ĐỦ TẤT CẢ các khoảng thời gian (timestamp ranges) chứa biến cố chính/phụ theo trình tự nhân quả từ đầu đến cuối phim (không giới hạn số lượng mốc)."
            if is_content_driven
            else f"Hãy chọn ra khoảng {max(6, num_chapters * 2)} khoảng thời gian (timestamp ranges) theo trình tự nhân quả từ đầu đến cuối phim."
        )

        title_block = f"TÊN BỘ PHIM CẦN PHÂN TÍCH: {effective_movie_title}\n"
        act1_end = video_duration_sec * 0.25
        act2a_end = video_duration_sec * 0.50
        act2b_end = video_duration_sec * 0.75
        act3_end = video_duration_sec

        prompt = f"""
Bạn là một đạo diễn và biên kịch review phim chuyên nghiệp (chuẩn bị nội dung chuyển hóa Transformative Content cho kênh triệu view).
{title_block}Hãy phân tích toàn bộ nội dung bộ phim này để xác định rõ: ĐÂU LÀ TUYẾN CHÍNH (MAIN PLOT), ĐÂU LÀ TUYẾN PHỤ (SUBPLOT) và ĐÂU LÀ CẢNH THỪA (FILLER), từ đó lập dàn ý kịch bản giữ trọn vẹn mạch nhân quả và trọng tâm phim.
Tổng thời lượng phim gốc: {video_duration_sec:.1f} giây ({video_duration_sec/60.0:.1f} phút).
{duration_mode_instruction}
Định hướng thể loại: {genre_guidelines}
{user_prompt_instruction}{transcript_block}

YÊU CẦU QUAN TRỌNG VỀ PHÂN TẦNG CỐT TRUYỆN & MỐC THỜI GIAN (BẮT BUỘC):
1. XÁC ĐỊNH LUẬN ĐIỂM TRUNG TÂM & TRỌNG TÂM PHIM (CENTRAL THESIS & CORE PLOT):
   - Đưa ra 1 câu chủ đề sâu sắc bao quát ý nghĩa cốt lõi của bộ phim.
   - Đưa ra 3-5 luận cứ đắt giá (key arguments) để chứng minh cho luận điểm (về cốt truyện, tâm lý nhân vật, cú twist hoặc nghệ thuật điện ảnh).
   - Xác định sắc thái cảm xúc chủ đạo (emotional_tone: kịch tính, lắng đọng, châm biếm, hồi hộp).
2. PHÂN TÍCH MẠCH NHÂN QUẢ & PHÂN LOẠI CHÍNH / PHỤ (PLOT HIERARCHY):
   - {beats_range_instruction}
   - Mỗi mốc thời gian BẮT BUỘC phải gắn nhãn:
     + `plot_role`: `"main_plot"` (biến cố cốt lõi bắt buộc phải review để không đứt mạch phim) hoặc `"supporting_subplot"` (tuyến phụ bổ trợ chiều sâu). TUYỆT ĐỐI LOẠI BỎ các cảnh `"filler"` (chuyển cảnh rườm rà, hội thoại xã giao vô nghĩa).
     + `importance_score`: Điểm quan trọng từ `1` đến `10` (ưu tiên các mốc >= 7).
     + `recommended_words`: Số từ thuyết minh tối ưu (90 - 280 từ) để kể trọn vẹn sự kiện trong mốc đó mà không bị thiếu thông tin quan trọng.
   - MỖI MỐC THỜI GIAN PHẢI ĐỦ DÀI: Tối thiểu từ 30 đến 90 giây mỗi mốc (ví dụ: start_sec: 60.0, end_sec: 120.0). TUYỆT ĐỐI KHÔNG chọn các mốc quá ngắn 5-10 giây.
3. RÀNG BUỘC PHÂN BỔ 3 HỒI ĐIỆN ẢNH CHUẨN (BẮT BUỘC TUÂN THỦ MỐC THỜI GIAN THEO TIẾN TRÌNH THỰC TẾ):
   - HỒI 1 (Setup, Call to Adventure & First Threshold: 0s đến {act1_end:.0f}s - 0m đến {act1_end/60:.1f}m):
     + Giai đoạn 1A (Thiết lập cuộc sống thường nhật & Nhân vật chính): 0% đến 8% thời lượng phim (từ 0s đến {video_duration_sec*0.08:.0f}s). Giới thiệu hoàn cảnh nhân vật, sự cô độc, mâu thuẫn mở đầu.
     + Giai đoạn 1B (Biến cố khởi phát / Giải cứu / Rời khỏi thế giới cũ / Xe bay): 8% đến 15% thời lượng phim (từ {video_duration_sec*0.08:.0f}s đến {video_duration_sec*0.15:.0f}s). TUYỆT ĐỐI KHÔNG đặt biến cố giải cứu hoặc chiếc xe bay xuất hiện trước mốc {video_duration_sec*0.07:.0f}s!
     + Giai đoạn 1C (Bước qua ngưỡng cửa thế giới mới / Hẻm Xéo / Sân ga / Bay đến trường): 15% đến 25% thời lượng phim (từ {video_duration_sec*0.15:.0f}s đến {act1_end:.0f}s).
   - HỒI 2A (Rising Action & Thử thách ban đầu: {act1_end:.0f}s đến {act2a_end:.0f}s - {act1_end/60:.1f}m đến {act2a_end/60:.1f}m):
     Mâu thuẫn leo thang, năm học mới, khám phá quy tắc thế giới, tìm kiếm manh mối đầu tiên và những cảnh báo hiểm nguy.
   - HỒI 2B (Complications, Midpoint Crisis & Darkest Hour: {act2a_end:.0f}s đến {act2b_end:.0f}s - {act2a_end/60:.1f}m đến {act2b_end/60:.1f}m):
     Nguy hiểm bủa vây, nhân vật rơi vào bế tắc, hiểu lầm, điều tra, phát hiện manh mối then chốt nhất trước trận chiến.
   - HỒI 3 (Final Climax Battle & Resolution: {act2b_end:.0f}s đến {act3_end:.0f}s - {act2b_end/60:.1f}m đến {act3_end/60:.1f}m):
     ĐỘT PHÁ, BƯỚC VÀO TRẬN ĐÁNH CUỐI CÙNG & CAO TRÀO TỐI THƯỢNG (Đột nhập sào huyệt, đối đầu và hạ gục trùm cuối/quái vật, phá hủy hiểm họa) và KẾT CỤC.
   QUY TẮC CỐT TỬ:
   + Biến cố Cao trào Tối thượng (Final Climax Battle / Hạ gục trùm cuối) BẮT BUỘC chỉ được xuất hiện ở Hồi 3 (từ {act2b_end:.0f}s trở đi). TUYỆT ĐỐI KHÔNG đặt trận chiến kết thúc phim ở Hồi 1 hay Hồi 2 (trước {act2b_end:.0f}s)!
   + TUYỆT ĐỐI KHÔNG lặp lại cùng một biến cố cao trào ở nhiều mốc thời gian khác nhau. Mỗi sự kiện lớn chỉ diễn ra DUY NHẤT một lần theo đúng tiến trình thời gian thực.
   + Các mốc thời gian start_sec phải TĂNG DẦN LIÊN TỤC theo trình tự nhân quả từ 0s đến {video_duration_sec:.0f}s, tuyệt đối không bỏ sót phần cao trào và kết cục.

YÊU CẦU BẮT BUỘC: Trả về DUY NHẤT một chuỗi JSON thuần túy bắt đầu bằng '{{' và kết thúc bằng '}}' (không kèm lời chào, câu hỏi hay văn bản giải thích nào ngoài JSON) theo cấu trúc sau:
{{
  "movie_title": "{effective_movie_title}",
  "genre": "{genre}",
  "summary": "Tóm tắt ngắn gọn cốt truyện chính của phim trong 2-3 câu",
  "central_thesis": "Luận điểm trung tâm sâu sắc bao quát ý nghĩa của bộ phim",
  "key_arguments": [
    "Luận cứ 1 về mâu thuẫn cốt lõi của nhân vật",
    "Luận cứ 2 về bước ngoặt hoặc quy luật thế giới trong phim",
    "Luận cứ 3 về cú twist và thông điệp đọng lại"
  ],
  "emotional_tone": "kịch tính, lắng đọng",
  "blueprint_ranges": [
    {{
      "id": 1,
      "act": "hook",
      "plot_role": "main_plot",
      "importance_score": 10,
      "recommended_words": 110,
      "start_sec": 120.0,
      "end_sec": 160.0,
      "description": "Khoảnh khắc nhân vật gặp nguy hiểm tột cùng"
    }},
    {{
      "id": 2,
      "act": "storytelling",
      "plot_role": "main_plot",
      "importance_score": 9,
      "recommended_words": 150,
      "start_sec": 300.0,
      "end_sec": 420.0,
      "description": "Bối cảnh xuất phát và mâu thuẫn mở đầu"
    }}
  ]
}}
"""
        contents.append(prompt)
        emit_log("info", f"Đang gọi AI ({self.model_name}) phân tích trọng tâm chính/phụ & lập dàn ý...")
        ollama_base_url = getattr(self, "base_url", "http://127.0.0.1:11434")
        blueprint_data: Dict[str, Any] = {}
        try:
            try:
                if use_ollama or client is None:
                    blueprint_data = _call_ollama_cloud_json(
                        prompt,
                        model_name=self.model_name,
                        base_url=ollama_base_url,
                    )
                else:
                    try:
                        response = client.models.generate_content(
                            model=self.model_name,
                            contents=contents,
                            config={"response_mime_type": "application/json"}
                        )
                        raw_text = response.text.strip()
                        blueprint_data = json.loads(clean_json_str(raw_text))
                    except Exception as gemini_err:
                        emit_log("warning", f"☁️ [CLOUD FALLBACK] Gemini trả lỗi ({gemini_err}), tự động chuyển sang Cloud Free (gemma4:31b-cloud)...")
                        blueprint_data = _call_ollama_cloud_json(
                            prompt,
                            model_name="gemma4:31b-cloud",
                            base_url=ollama_base_url,
                        )
                        use_ollama = True
            except Exception as ai_err:
                emit_log("warning", f"⚠️ Không thể trích xuất dàn ý từ AI ({ai_err}), tự động kích hoạt Blueprint dự phòng nội dung...")
                blueprint_data = _build_fallback_blueprint(
                    movie_title=effective_movie_title,
                    genre=genre,
                    video_duration_sec=video_duration_sec,
                    target_duration_sec=target_duration_sec,
                    speed_factor=speed_factor,
                    review_style=review_style,
                )

            if not isinstance(blueprint_data, dict):
                blueprint_data = _build_fallback_blueprint(
                    movie_title=effective_movie_title,
                    genre=genre,
                    video_duration_sec=video_duration_sec,
                    target_duration_sec=target_duration_sec,
                    speed_factor=speed_factor,
                    review_style=review_style,
                )

            if not blueprint_data.get("movie_title") or blueprint_data.get("movie_title") == "Tên phim tiếng Việt hoặc quốc tế":
                blueprint_data["movie_title"] = effective_movie_title

            if not blueprint_data.get("blueprint_ranges"):
                fb = _build_fallback_blueprint(
                    movie_title=effective_movie_title,
                    genre=genre,
                    video_duration_sec=video_duration_sec,
                    target_duration_sec=target_duration_sec,
                    speed_factor=speed_factor,
                    review_style=review_style,
                )
                blueprint_data["blueprint_ranges"] = fb["blueprint_ranges"]

            # Với phim điện ảnh dài (>= 45 phút = 2700s) ở chế độ Content-Driven:
            # CHỈ quét cuốn chiếu theo từng cửa sổ thời gian (Time-Windowed Plot Discovery) KHI CÓ transcript thật!
            # Nếu KHÔNG CÓ transcript, sử dụng Single-Pass Blueprint toàn cục để giữ trọn vẹn 100% tính nhân quả,
            # tránh việc AI ở các cửa sổ độc lập bị hallucinate nén sai lệch thời gian hoặc lặp lại biến cố trùm cuối!
            if is_content_driven and video_duration_sec >= 2700.0 and (cloud_transcript and len(cloud_transcript.strip()) > 40000):
                window_sec = 2100.0  # Mỗi cửa sổ 35 phút
                num_windows = max(2, int((video_duration_sec + window_sec - 1) // window_sec))
                merged_ranges: List[Dict[str, Any]] = []
                movie_title_hint = blueprint_data.get("movie_title", "Bộ phim")
                summary_hint = blueprint_data.get("summary", "")
                emit_log("info", f"🔍 Phim dài {video_duration_sec/60.0:.1f} phút: Kích hoạt quét cốt truyện theo {num_windows} hồi dựa trên Transcript gốc...")

                for w_idx in range(num_windows):
                    w_start = round(w_idx * window_sec, 1)
                    w_end = round(min(video_duration_sec, (w_idx + 1) * window_sec), 1)
                    if w_end - w_start < 180.0:
                        continue
                    w_tr = _slice_transcript_by_time_window(
                        cloud_transcript, w_start, w_end, total_duration_sec=video_duration_sec, max_chars=32000
                    )
                    w_tr_block = f"\nBẢN GHI LỜI THOẠI HỒI {w_idx+1} [{w_start:.0f}s - {w_end:.0f}s]:\n{w_tr}\n" if w_tr else ""

                    # Xác định vai trò kịch bản theo Three-Act Structure cho từng cửa sổ thời gian
                    act_fraction = (w_start + w_end) / (2.0 * video_duration_sec)
                    if act_fraction < 0.25:
                        act_guidance = "GIAI ĐOẠN ĐIỆN ẢNH: HỒI 1 (Khởi đầu & Thiết lập). Tập trung: giới thiệu nhân vật, hoàn cảnh sống, mâu thuẫn mở đầu và biến cố khởi phát ban đầu đưa nhân vật vào cuộc phiêu lưu."
                        climax_restriction = "TUYỆT ĐỐI KHÔNG miêu tả các trận chiến đối đầu trùm cuối hay giải quyết biến cố lớn nhất của phim ở hồi này."
                    elif act_fraction < 0.50:
                        act_guidance = "GIAI ĐOẠN ĐIỆN ẢNH: HỒI 2A (Phát triển mâu thuẫn & Điều tra bước đầu). Tập trung: các xung đột leo thang, khám phá quy tắc thế giới, tìm kiếm manh mối đầu tiên và những hiểm nguy ban đầu."
                        climax_restriction = "TUYỆT ĐỐI KHÔNG miêu tả trận chiến tiêu diệt trùm cuối hay giải cứu tối thượng ở hồi này."
                    elif act_fraction < 0.75:
                        act_guidance = "GIAI ĐOẠN ĐIỆN ẢNH: HỒI 2B (Khủng hoảng leo thang & Điểm rơi tồi tệ nhất - Darkest Hour). Tập trung: nguy hiểm bủa vây, nhân vật rơi vào bế tắc, hiểu lầm, phát hiện ra manh mối then chốt nhất nhưng chưa thể giải quyết."
                        climax_restriction = "TUYỆT ĐỐI KHÔNG miêu tả việc tiêu diệt trùm cuối hay phá hủy hiểm họa tối thượng (trận chiến quyết định chỉ diễn ra ở Hồi kết tiếp theo)!"
                    else:
                        act_guidance = "GIAI ĐOẠN ĐIỆN ẢNH: HỒI 3 (Đột phá, Trận Chiến Cao Trào Quyết Định & Kết Cục). Tập trung: ĐỘT NHẬP SÀO HUYỆT, ĐỐI ĐẦU TRỰC DIỆN TRÙM CUỐI, tiêu diệt hiểm họa, cú lật mặt cuối cùng, giải cứu và đại kết cục."
                        climax_restriction = "Đây là hồi cao trào cuối cùng của phim: hãy miêu tả trọn vẹn trận chiến quyết định và kết cục hậu truyện."

                    w_prompt = f"""
Bạn là đạo diễn và biên kịch review phim chuyên nghiệp.
Đang phân tích sâu HỒI {w_idx+1}/{num_windows} (từ mốc {w_start:.0f}s đến {w_end:.0f}s trên tổng thời lượng {video_duration_sec:.0f}s) của bộ phim "{movie_title_hint}".
Tóm tắt bối cảnh chung: {summary_hint}
{user_prompt_instruction}{w_tr_block}
{act_guidance}

LƯU Ý QUAN TRỌNG VỀ THỨ TỰ CỐT TRUYỆN:
- {climax_restriction}
- Hãy chỉ trích xuất các biến cố diễn biến logic đúng với giai đoạn này của bộ phim.
- Tuyệt đối không lặp lại các biến cố đã diễn ra ở các hồi trước.

Hãy trích xuất ĐẦY ĐỦ tất cả các biến cố cốt truyện chính (`main_plot`) và tuyến phụ quan trọng (`supporting_subplot`) diễn ra TRONG KHOẢNG THỜI GIAN TỪ {w_start:.0f}s ĐẾN {w_end:.0f}s (tối thiểu 5-8 biến cố quan trọng trong hồi này, bỏ qua cảnh thừa `filler`).
Mỗi biến cố phải có `start_sec` và `end_sec` nằm hoàn toàn trong [{w_start:.0f}, {w_end:.0f}], độ dài mỗi mốc 35-90s, kèm `recommended_words` (100 - 240 từ) tương ứng với độ quan trọng của sự kiện.

Trả về DUY NHẤT chuỗi JSON:
{{
  "ranges": [
    {{
      "act": "storytelling",
      "plot_role": "main_plot",
      "importance_score": 9,
      "recommended_words": 160,
      "start_sec": {w_start + 30.0:.1f},
      "end_sec": {min(w_end, w_start + 95.0):.1f},
      "description": "Mô tả chi tiết biến cố nhân quả diễn ra trong phân đoạn này"
    }}
  ]
}}
"""
                    try:
                        w_res = _call_ollama_cloud_json(
                            w_prompt,
                            model_name=self.model_name if use_ollama else "gemma4:31b-cloud",
                            base_url=ollama_base_url,
                        )
                        w_list = w_res.get("ranges") or w_res.get("blueprint_ranges") or []
                        if isinstance(w_list, list):
                            for item_r in w_list:
                                if isinstance(item_r, dict) and item_r.get("description"):
                                    rs = max(w_start, min(w_end - 10.0, float(item_r.get("start_sec", w_start))))
                                    re = max(rs + 25.0, min(w_end, float(item_r.get("end_sec", rs + 60.0))))
                                    item_r["start_sec"] = round(rs, 1)
                                    item_r["end_sec"] = round(re, 1)
                                    merged_ranges.append(item_r)
                    except Exception as w_err:
                        emit_log("warning", f"Quét hồi {w_idx+1} gặp lỗi nhẹ ({w_err}), giữ các mốc mặc định...")

                if len(merged_ranges) >= len(blueprint_data.get("blueprint_ranges", [])):
                    merged_ranges.sort(key=lambda x: float(x.get("start_sec", 0.0)))
                    for idx_r, mr in enumerate(merged_ranges):
                        mr["id"] = idx_r + 1
                    blueprint_data["blueprint_ranges"] = merged_ranges

            # BƯỚC QUAN TRỌNG: Làm sạch và chuẩn hóa dàn ý qua Three-Act Climax Dedup Validator
            blueprint_data = _validate_and_sanitize_blueprint(blueprint_data, video_duration_sec)

            # Nếu ở chế độ Content-Driven (target_duration_sec is None), tính lại ngân sách từ & thời lượng ĐỘNG
            # dựa trên chính các nút thắt main_plot / supporting_subplot mà AI vừa trích xuất!
            if is_content_driven and blueprint_data.get("blueprint_ranges"):
                dynamic_budget = calculate_word_budget_from_plot_beats(
                    blueprint_ranges=blueprint_data["blueprint_ranges"],
                    speed_factor=speed_factor,
                    review_style=review_style,
                )
                blueprint_data["word_budget"] = dynamic_budget
                blueprint_data["target_duration_sec"] = dynamic_budget["target_duration_sec"]
                emit_log(
                    "info",
                    f"✨ [DYNAMIC DURATION] Tự động cân chỉnh theo mật độ cốt truyện: "
                    f"{dynamic_budget['essential_beats_count']} nút thắt chính -> "
                    f"~{dynamic_budget['total_words']} từ ({dynamic_budget['target_duration_sec']//60}p{dynamic_budget['target_duration_sec']%60:02d}s)"
                )
            else:
                blueprint_data["word_budget"] = budget
            return blueprint_data
        finally:
            if audio_file:
                try:
                    client.files.delete(name=audio_file.name)
                    emit_log("info", "Đã giải phóng file audio trên Cloud.")
                except Exception:
                    pass


class GoldenScriptGenerator:
    """Stage 2: Viết kịch bản Thesis-Driven & Khớp Cảnh 1:1 qua Contact Sheet + Event Timestamp Anchor."""

    def __init__(
        self,
        api_key: Optional[str] = None,
        model_name: Optional[str] = None,
        workspace: Optional[Path] = None,
        video_path: Optional[Path] = None,
        config_path: Optional[Path] = None
    ):
        info = resolve_translator_config(
            config_path=config_path,
            provided_key=api_key,
            provided_model=model_name,
            workspace=workspace,
            video_path=video_path
        )
        self.api_key = info["api_key"]
        self.model_name = info["model"]
        self.translator_type = info["type"]
        self.base_url = info["base_url"] or "http://127.0.0.1:11434"

        if not self.api_key and not _is_ollama_model(self.model_name, self.api_key, self.translator_type):
            self.model_name = "gemma4:31b-cloud"
            self.translator_type = "ollama"

    def _build_fallback_script(self, blueprint: Dict[str, Any], budget: Dict[str, Any]) -> Dict[str, Any]:
        """Tạo kịch bản dự phòng an toàn từ bản thiết kế Blueprint khi AI gặp sự cố."""
        movie_title = blueprint.get("movie_title") or "Bộ phim"
        ranges = blueprint.get("blueprint_ranges", [])
        hook_text = (
            f"Chào mừng bạn đến với bài tóm tắt và đánh giá bộ phim {movie_title}. "
            "Hãy cùng khám phá toàn bộ diễn biến ly kỳ và những tình tiết cao trào ngay sau đây."
        )
        chapters = []
        for idx, r in enumerate(ranges):
            desc = r.get("description") or f"Diễn biến sự kiện phần {idx + 1}"
            chapters.append({
                "chapter_id": idx + 1,
                "title": f"Phần {idx + 1}: {desc[:40]}",
                "time_range": [float(r.get("start_sec", 0.0)), float(r.get("end_sec", 60.0))],
                "anchored_scene_ids": [],
                "text": desc,
                "visual_intent": "direct",
            })
        if not chapters:
            chapters.append({
                "chapter_id": 1,
                "title": f"Tóm tắt {movie_title}",
                "time_range": [0.0, float(blueprint.get("target_duration_sec", 300.0))],
                "anchored_scene_ids": [],
                "text": blueprint.get("summary") or f"Toàn bộ câu chuyện trong {movie_title}.",
                "visual_intent": "direct",
            })
        review_text = (
            blueprint.get("central_thesis")
            or f"Tác phẩm {movie_title} đã để lại nhiều ấn tượng sâu sắc nhờ thông điệp rõ ràng và nhịp phim cuốn hút."
        )
        outro_text = (
            f"Cảm ơn các bạn đã theo dõi video review bộ phim {movie_title}. "
            "Đừng quên bấm Like và Subscribe kênh để cập nhật những bộ phim hay tiếp theo nhé!"
        )
        return {
            "title": f"Review Phim {movie_title} Siêu Cuốn",
            "central_thesis": blueprint.get("central_thesis", ""),
            "target_duration_sec": budget.get("target_duration_sec", blueprint.get("target_duration_sec", 300)),
            "hook": {"text": hook_text, "visual_intent": "symbolic", "anchored_scene_ids": []},
            "chapters": chapters,
            "review": {"text": review_text, "visual_intent": "symbolic", "anchored_scene_ids": []},
            "outro": {"text": outro_text, "visual_intent": "direct", "anchored_scene_ids": []},
        }

    def generate_montage_script(
        self,
        scenes: List[Dict[str, Any]],
        blueprint: Dict[str, Any],
        keyframes_dir: Path,
        target_lang: str = "vi",
        audio_path: Optional[Path] = None,
        review_style: str = "story_review",
        acts_config: Optional[Dict[str, Any]] = None,
        custom_prompt: Optional[str] = None,
        cloud_transcript: Optional[str] = None,
    ) -> Dict[str, Any]:
        use_ollama = _is_ollama_model(self.model_name, self.api_key, getattr(self, "translator_type", ""))
        client = None
        if not use_ollama:
            from engine.shared.pkg_bootstrap import ensure_package
            if ensure_package("google.genai", "google-genai>=2.23.0",
                              extras=["google-cloud-storage>=2.0.0", "google-auth>=2.0.0"]):
                from google import genai
                client = genai.Client(api_key=self.api_key)
            else:
                use_ollama = True
        speed = float(blueprint.get("speed_factor", 1.45))
        effective_acts_cfg = acts_config or blueprint.get("acts_config")

        # Ưu tiên sử dụng word_budget động đã tính ở Stage 1 nếu không có override acts_config khác biệt
        if blueprint.get("word_budget") and (
            not effective_acts_cfg or effective_acts_cfg == blueprint.get("acts_config")
        ):
            budget = blueprint["word_budget"]
        elif blueprint.get("word_budget", {}).get("is_content_driven_dynamic") and blueprint.get("blueprint_ranges"):
            budget = calculate_word_budget_from_plot_beats(
                blueprint_ranges=blueprint["blueprint_ranges"],
                speed_factor=speed,
                review_style=review_style,
                acts_config=effective_acts_cfg,
            )
        else:
            target_dur_init = int(blueprint.get("target_duration_sec", 360))
            budget = calculate_word_budget(target_dur_init, speed, review_style=review_style, acts_config=effective_acts_cfg)

        target_dur = int(budget.get("target_duration_sec", blueprint.get("target_duration_sec", 360)))
        num_chapters = budget.get("num_chapters", 0)
        chapter_words = budget.get("chapter_words", budget.get("story_words", 500))

        # Lọc storyline beats: bỏ các mốc filler, chỉ giữ main_plot và supporting_subplot
        raw_ranges = blueprint.get("blueprint_ranges", [])
        blueprint_ranges = [
            r for r in raw_ranges
            if str(r.get("plot_role", "main_plot")).lower() != "filler"
            and int(r.get("importance_score", 8)) >= 5
        ]
        if not blueprint_ranges:
            blueprint_ranges = list(raw_ranges)

        if effective_acts_cfg:
            selected_ch = (
                effective_acts_cfg.get("selected_chapters")
                or effective_acts_cfg.get("selected_chapter_ids")
                or (effective_acts_cfg.get("story", {}).get("chapters") if isinstance(effective_acts_cfg.get("story"), dict) else None)
            )
            if isinstance(selected_ch, (list, tuple)) and len(selected_ch) > 0:
                filtered = [r for r in blueprint_ranges if r.get("id") in selected_ch]
                if filtered:
                    blueprint_ranges = filtered

        story_outline = "\n".join([
            f"- Beat #{r.get('id', idx+1)} [{r.get('start_sec', 0):.0f}s - {r.get('end_sec', 0):.0f}s] "
            f"({r.get('plot_role', 'main_plot').upper()}, Điểm trọng tâm: {r.get('importance_score', 8)}/10, "
            f"Gợi ý ~{r.get('recommended_words', 120)} từ): {r.get('description', '')}"
            for idx, r in enumerate(blueprint_ranges)
        ])

        # Xây dựng danh mục Scene Pool tóm tắt nhóm theo Beat để phủ 100% các Hồi của bộ phim
        scenes_by_beat: Dict[int, List[Dict[str, Any]]] = {}
        for sc in scenes:
            b_id = int(sc.get("beat_id") or 1)
            scenes_by_beat.setdefault(b_id, []).append(sc)

        scene_catalog_lines = []
        for r_idx, r in enumerate(blueprint_ranges):
            b_id = int(r.get("id") or (r_idx + 1))
            b_scenes = scenes_by_beat.get(b_id, [])
            if not b_scenes:
                b_s = float(r.get("start_sec", 0.0))
                b_e = float(r.get("end_sec", b_s + 100.0))
                b_scenes = [sc for sc in scenes if b_s <= float(sc.get("start_sec", 0.0)) <= b_e]

            desc_snip = (r.get("description", "") or "")[:55]
            scene_catalog_lines.append(f"• BEAT #{b_id} [{r.get('start_sec', 0):.0f}s - {r.get('end_sec', 0):.0f}s] ({desc_snip}):")
            if b_scenes:
                stride = max(1, len(b_scenes) // 4)
                sample_scenes = b_scenes[::stride][:4]
                if b_scenes[0] not in sample_scenes:
                    sample_scenes.insert(0, b_scenes[0])
                if b_scenes[-1] not in sample_scenes:
                    sample_scenes.append(b_scenes[-1])
                for sc in sample_scenes:
                    sc_id = sc.get("scene_id", 0)
                    s_t = float(sc.get("start_sec", 0.0))
                    e_t = float(sc.get("end_sec", 0.0))
                    scene_catalog_lines.append(f"    - Scene #{sc_id}: [{s_t:.0f}s - {e_t:.0f}s]")
            else:
                scene_catalog_lines.append("    - (Khớp tự động theo time_range)")
        scene_catalog_str = "\n".join(scene_catalog_lines) if scene_catalog_lines else "  (Tự động khớp theo time_range)"

        key_args = blueprint.get("key_arguments", [])
        args_text = "\n".join([f"- {a}" for a in key_args]) if key_args else "- Khám phá ý nghĩa ẩn sâu và diễn biến tâm lý nhân vật"

        user_prompt_instruction = ""
        if custom_prompt and custom_prompt.strip():
            user_prompt_instruction = f"\n- LƯU Ý ĐẶC BIỆT TỪ NGƯỜI DÙNG: \"{custom_prompt.strip()}\"\nHãy lồng ghép phong cách, góc nhìn và thông điệp này vào bài viết."

        transcript_hint = ""
        if cloud_transcript and len(cloud_transcript.strip()) > 200:
            transcript_hint = f"\nBẢN GHI LỜI THOẠI GỐC KÈM TIMESTAMP:\n{cloud_transcript.strip()[:35000]}\n"

        if review_style == "critique":
            emit_log("info", f"Đang yêu cầu Gemini viết kịch bản Phê Bình Tác Phẩm (ngân sách ~{budget['total_words']} từ, {num_chapters} chương, speed {speed:.2f}x)...")
            if num_chapters > 0:
                prompt = f"""
Bạn là Chuyên Gia Biên Kịch & Phê Bình Phim số 1 (phong cách cuốn hút, sắc bén, kịch tính như Phê Phim, Khen Phim, Xem Phim Làm Sao).
Nhiệm vụ của bạn là phân tích bộ phim "{blueprint.get('movie_title', 'Bộ phim')}" và viết một bài Review Phim hoàn chỉnh đạt chuẩn MONETIZATION YOUTUBE (Nội dung chuyển hóa - Transformative Content, lập luận sâu sắc, bám sát trọng tâm chính của phim, không bỏ sót nút thắt quan trọng).

THÔNG TIN ĐỊNH HƯỚNG TỪ BẢN THIẾT KẾ:
- Tóm tắt cốt truyện chính: {blueprint.get('summary', '')}
- Luận điểm trung tâm (Central Thesis): {blueprint.get('central_thesis', 'Bộ phim là câu chuyện sâu sắc về số phận và lựa chọn của nhân vật')}
- Các luận cứ chính (Key Arguments):
{args_text}
- Dòng sự kiện chính đã lọc bỏ cảnh phụ rườm rà (Core Storyline Beats):
{story_outline}
- Danh mục Kho Cảnh (Scene Pool) để đối chiếu hình ảnh:
{scene_catalog_str}{user_prompt_instruction}{transcript_hint}

QUY CHUẨN BÀI REVIEW ĐIỆN ẢNH & ĐỒNG BỘ HÌNH ẢNH 1:1 (BẮT BUỘC):
1. ĐÓNG VAI NGÔI THỨ BA CỦA NHÀ PHÊ BÌNH ĐIỆN ẢNH:
   - Bạn là người đánh giá, phân tích và bình phẩm tác phẩm.
   - NGHIÊM CẤM miêu tả cử chỉ vật lý vụn vặt từng khung hình.
   - BÁM SÁT MẠCH NHÂN QUẢ & LỜI THOẠI THỰC TẾ: Tập trung 100% vào các nút thắt `MAIN_PLOT`, giải thích rõ nguyên nhân -> hệ quả để khán giả nắm trọn trọng tâm phim mà không bị rối.
2. KHỚP CẢNH 1:1 VỚI GIỌNG ĐỌC & RÀNG BUỘC THEO BEAT:
   - Mỗi chương (`chapters`) tương ứng với một BEAT sự kiện. BẮT BUỘC phải chỉ định chính xác `time_range: [start_sec, end_sec]` của đúng Beat đó.
   - DANH SÁCH ANCHORED SCENE IDS: BẮT BUỘC chỉ được chọn các mã `Scene #ID` được liệt kê dưới đúng mục `BEAT` đó trong Kho Cảnh. TUYỆT ĐỐI KHÔNG chọn Scene của Beat khác!
   - CHỐNG VĂN MẪU SÁO RỖNG (ANTI-AI CLICHÉS): TUYỆT ĐỐI KHÔNG dùng các cụm từ sáo rỗng: "không chỉ... mà còn...", "thổi bùng ngọn lửa", "biểu tượng cho sự nổi loạn", "đánh dấu khởi đầu cho những rắc rối", "cú hích khởi đầu", "đầy kịch tính". Hãy dùng câu ngắn gọn, chắc nịch (12 - 20 từ) như một reviewer điện ảnh đời thực!
3. BỐ CỤC PHÂN CHƯƠNG ĐA HỒI ({num_chapters + 3} PHẦN - TỔNG NGÂN SÁCH ~{budget['total_words']} TỪ):
   - Hồi "hook" (~{budget['hook_words']} từ): Mở bài giật gân, nêu ngay nghịch lý hoặc câu hỏi mở từ Luận Điểm Trung Tâm.
   - BẰNG CHỨNG CỐT TRUYỆN ĐƯỢC CHIA THÀNH {num_chapters} CHƯƠNG (MỖI CHƯƠNG TỐI THIỂU TỪ {max(150, chapter_words - 40)} TỪ TRỞ LÊN):
     Mỗi chương phân tích một giai đoạn biến cố cốt lõi theo đúng trình tự thời gian của phim.
   - Hồi "review" (~{budget['review_words']} từ): Phân tích sâu cú twist, diễn xuất, ẩn ý hình ảnh, điểm khen/chê thuyết phục.
   - Hồi "outro" (~{budget['outro_words']} từ): Đúc kết thông điệp đọng lại sâu sắc nhất, chấm điểm phim trên thang 10 và kêu gọi CTA.

4. ĐỊNH DẠNG ĐẦU RA (JSON BẮT BUỘC):
Trả về DUY NHẤT một chuỗi JSON theo cấu trúc sau:
{{
  "title": "Tên video review hấp dẫn, giật gân chuẩn YouTube",
  "central_thesis": "{blueprint.get('central_thesis', '')}",
  "target_duration_sec": {target_dur},
  "total_word_count": {budget['total_words']},
  "hook": {{
    "text": "Nội dung văn xuôi hoàn chỉnh của phần mở đầu...",
    "visual_intent": "symbolic",
    "anchored_scene_ids": [1, 2]
  }},
  "chapters": [
    {{
      "chapter_id": 1,
      "title": "Tên chương 1 theo diễn biến phim",
      "time_range": [0, 600],
      "anchored_scene_ids": [3, 4, 5],
      "text": "Nội dung phân tích chương 1...",
      "visual_intent": "direct"
    }}
  ],
  "review": {{
    "text": "Nội dung văn xuôi bình luận chuyên sâu, cú twist...",
    "visual_intent": "symbolic"
  }},
  "outro": {{
    "text": "Nội dung văn xuôi tổng kết, chấm điểm và kêu gọi CTA...",
    "visual_intent": "direct"
  }}
}}
"""
            else:
                prompt = f"""
Bạn là Chuyên Gia Biên Kịch & Phê Bình Phim số 1.
Nhiệm vụ của bạn là phân tích bộ phim "{blueprint.get('movie_title', 'Bộ phim')}" và viết một bài Review Phim hoàn chỉnh đạt chuẩn MONETIZATION YOUTUBE.

THÔNG TIN ĐỊNH HƯỚNG TỪ BẢN THIẾT KẾ:
- Tóm tắt cốt truyện: {blueprint.get('summary', '')}
- Luận điểm trung tâm (Central Thesis): {blueprint.get('central_thesis', '')}
- Các luận cứ chính:
{args_text}
- Dòng sự kiện chính (Storyline Beats):
{story_outline}
- Danh mục Kho Cảnh (Scene Pool):
{scene_catalog_str}{user_prompt_instruction}{transcript_hint}

Trả về DUY NHẤT một chuỗi JSON theo cấu trúc sau:
{{
  "title": "Tên video review hấp dẫn, giật gân chuẩn YouTube",
  "central_thesis": "{blueprint.get('central_thesis', '')}",
  "target_duration_sec": {target_dur},
  "total_word_count": {budget['total_words']},
  "sections": [
    {{
      "section": "hook",
      "text": "Nội dung văn xuôi hoàn chỉnh của phần mở đầu...",
      "visual_intent": "symbolic"
    }},
    {{
      "section": "story",
      "text": "Nội dung văn xuôi phân tích diễn biến cốt truyện...",
      "visual_intent": "direct"
    }},
    {{
      "section": "review",
      "text": "Nội dung văn xuôi bình luận chuyên sâu, cú twist...",
      "visual_intent": "symbolic"
    }},
    {{
      "section": "outro",
      "text": "Nội dung văn xuôi tổng kết, chấm điểm và kêu gọi CTA...",
      "visual_intent": "direct"
    }}
  ]
}}
"""
        else:
            hook_words = budget.get("hook_words", int(budget["total_words"] * 0.10))
            story_words = budget.get("story_words", int(budget["total_words"] * 0.75))
            review_words = budget.get("review_words", int(budget["total_words"] * 0.10))
            outro_words = budget.get("outro_words", budget["total_words"] - hook_words - story_words - review_words)

            emit_log("info", f"Đang yêu cầu Gemini viết kịch bản Review Kể Chuyện Kịch Tính (ngân sách ~{budget['total_words']} từ, {num_chapters} chương, speed {speed:.2f}x)...")
            if num_chapters > 0:
                prompt = f"""
Bạn là Vua Biên Kịch Review Phim Triệu View trên YouTube & TikTok (phong cách dẫn chuyện kịch tính, lôi cuốn, gay cấn, nhịp nhanh, cuốn hút từng giây).
Nhiệm vụ của bạn là viết kịch bản Review Phim Kể Chuyện Kịch Tính (Story-Driven Review) cho bộ phim "{blueprint.get('movie_title', 'Bộ phim')}" chuẩn Monetization YouTube.

THÔNG TIN ĐỊNH HƯỚNG TỪ BẢN THIẾT KẾ:
- Tóm tắt cốt truyện chính: {blueprint.get('summary', '')}
- Dòng sự kiện chính đã lọc bỏ cảnh phụ rườm rà (Core Storyline Beats):
{story_outline}
- Danh mục Kho Cảnh (Scene Pool) để đối chiếu hình ảnh:
{scene_catalog_str}{user_prompt_instruction}{transcript_hint}

QUY CHUẨN KỂ CHUYỆN KỊCH TÍNH & KHỚP CẢNH 1:1 (BẮT BUỘC):
1. BẢO TOÀN 100% MẠCH PHIM & TRỌNG TÂM CỐT TRUYỆN:
   - Kể lại toàn bộ diễn biến câu chuyện theo đúng mạch nhân quả (nguyên nhân -> mâu thuẫn -> cao trào -> cú twist -> kết cục).
   - Tập trung sâu vào các biến cố `MAIN_PLOT`, lược bỏ các chi tiết phụ vụn vặt nhưng TUYỆT ĐỐI KHÔNG làm đứt mạch phim hay bỏ sót thông tin quan trọng khiến người xem khó hiểu.
   - DỰA TRÊN LỜI THOẠI & SỰ KIỆN THỰC TẾ: Kể đúng tên nhân vật, tình huống kịch tính thật, mâu thuẫn thật.
2. KHỚP CẢNH 1:1 VỚI GIỌNG ĐỌC & RÀNG BUỘC THEO BEAT:
   - Mỗi chương (`chapters`) tương ứng với một BEAT sự kiện. BẮT BUỘC phải chỉ định chính xác `time_range: [start_sec, end_sec]` của đúng sự kiện đó trên phim gốc.
   - DANH SÁCH ANCHORED SCENE IDS: BẮT BUỘC chỉ được chọn các mã `Scene #ID` được liệt kê dưới đúng mục `BEAT` đó trong Kho Cảnh. TUYỆT ĐỐI KHÔNG chọn Scene của Beat khác!
   - CHỐNG VĂN MẪU SÁO RỖNG (ANTI-AI CLICHÉS): TUYỆT ĐỐI KHÔNG dùng các cụm từ sáo rỗng: "không chỉ... mà còn...", "thổi bùng ngọn lửa", "biểu tượng cho sự nổi loạn", "đánh dấu khởi đầu cho những rắc rối", "cú hích khởi đầu", "đầy kịch tính". Hãy dùng câu ngắn gọn, chắc nịch (12 - 20 từ) như một reviewer điện ảnh đời thực!
3. BỐ CỤC PHÂN CHƯƠNG ĐA HỒI ({num_chapters + 3} PHẦN - TỔNG NGÂN SÁCH ~{budget['total_words']} TỪ):
   - Hồi "hook" (~{hook_words} từ): Mở đầu giật gân, cảnh báo hiểm họa hoặc nghịch cảnh trớ trêu để giữ chân khán giả 10 giây đầu.
   - CỐT TRUYỆN ĐƯỢC CHIA THÀNH {num_chapters} CHƯƠNG (MỖI CHƯƠNG TỐI THIỂU TỪ {max(150, chapter_words - 40)} TỪ TRỞ LÊN, TÙY THEO SỨC NẶNG CỦA BIẾN CỐ):
     Kể chi tiết toàn bộ diễn biến câu chuyện bám sát các mốc thời gian (Core Storyline Beats) từ đầu đến cuối phim.
   - Hồi "review" (~{review_words} từ): Nhận xét cảm xúc tự nhiên của người xem về sự éo le, khen chê các pha xử lý của nhân vật và cú lật mặt của phim.
   - Hồi "outro" (~{outro_words} từ): Đúc kết ngắn gọn, đặt câu hỏi cho khán giả thảo luận và kêu gọi Subscribe.

4. ĐỊNH DẠNG ĐẦU RA (JSON BẮT BUỘC):
Trả về DUY NHẤT một chuỗi JSON theo cấu trúc sau:
{{
  "title": "Tên video review giật gân, siêu cuốn hút chuẩn YouTube",
  "central_thesis": "{blueprint.get('central_thesis', '')}",
  "target_duration_sec": {target_dur},
  "total_word_count": {budget['total_words']},
  "hook": {{
    "text": "Nội dung mở đầu giật gân, lôi cuốn khán giả...",
    "visual_intent": "symbolic",
    "anchored_scene_ids": [1, 2]
  }},
  "chapters": [
    {{
      "chapter_id": 1,
      "title": "Tên chương 1 theo mạch phim",
      "time_range": [0, 600],
      "anchored_scene_ids": [3, 4, 5],
      "text": "Nội dung kể chi tiết diễn biến, lời thoại thật của chương 1...",
      "visual_intent": "direct"
    }}
  ],
  "review": {{
    "text": "Nội dung nhận xét cảm xúc, cú quay xe bất ngờ...",
    "visual_intent": "symbolic"
  }},
  "outro": {{
    "text": "Nội dung tổng kết ngắn gọn và CTA subscribe...",
    "visual_intent": "direct"
  }}
}}
"""
            else:
                prompt = f"""
Bạn là Vua Biên Kịch Review Phim Triệu View trên YouTube & TikTok.
Nhiệm vụ của bạn là viết một kịch bản Review Phim Kể Chuyện Kịch Tính cho bộ phim "{blueprint.get('movie_title', 'Bộ phim')}".

THÔNG TIN ĐỊNH HƯỚNG TỪ BẢN THIẾT KẾ:
- Tóm tắt cốt truyện: {blueprint.get('summary', '')}
- Dòng sự kiện chính (Storyline Beats):
{story_outline}
- Danh mục Kho Cảnh (Scene Pool):
{scene_catalog_str}{user_prompt_instruction}{transcript_hint}

Trả về DUY NHẤT một chuỗi JSON theo cấu trúc sau:
{{
  "title": "Tên video review giật gân, siêu cuốn hút chuẩn YouTube",
  "central_thesis": "{blueprint.get('central_thesis', '')}",
  "target_duration_sec": {target_dur},
  "total_word_count": {budget['total_words']},
  "sections": [
    {{
      "section": "hook",
      "text": "Nội dung mở đầu giật gân, lôi cuốn khán giả...",
      "visual_intent": "symbolic"
    }},
    {{
      "section": "story",
      "text": "Nội dung kể lại cốt truyện kịch tính, dồn dập...",
      "visual_intent": "direct"
    }},
    {{
      "section": "review",
      "text": "Nội dung nhận xét cảm xúc, cú quay xe bất ngờ...",
      "visual_intent": "symbolic"
    }},
    {{
      "section": "outro",
      "text": "Nội dung tổng kết ngắn gọn và CTA subscribe...",
      "visual_intent": "direct"
    }}
  ]
}}
"""

        audio_file = None
        uploaded_sheets: List[Any] = []
        contents: List[Any] = []

        # 1. Tạo và đính kèm Lưới ảnh Contact Sheet (nếu có keyframes) để AI nhìn hình gán cảnh 1:1
        contact_sheets = TargetedSceneDetector.build_contact_sheets(scenes=scenes, keyframes_dir=keyframes_dir)
        if not use_ollama and client is not None:
            for sheet_path in contact_sheets:
                try:
                    sf = client.files.upload(file=str(sheet_path))
                    uploaded_sheets.append(sf)
                    contents.append(sf)
                except Exception:
                    pass
            if uploaded_sheets:
                emit_log("info", f"🖼️ Đã đính kèm {len(uploaded_sheets)} tấm lưới ảnh Contact Sheet ({len(scenes)} cảnh) lên Gemini để đối chiếu hình ảnh 1:1.")
        elif contact_sheets:
            emit_log("info", f"🖼️ Đã tạo {len(contact_sheets)} tấm lưới ảnh Contact Sheet ({len(scenes)} cảnh) để đối chiếu hình ảnh 1:1.")

        # 2. Nếu chưa có cloud_transcript, tải audio lên để Gemini nghe thoại
        if not use_ollama and client is not None and not (cloud_transcript and len(cloud_transcript.strip()) > 200):
            if audio_path and Path(audio_path).is_file():
                try:
                    emit_log("info", f"Đang tải audio gốc ({Path(audio_path).name}) lên Gemini để nghe lời thoại và phân tích kịch bản...")
                    audio_file = client.files.upload(file=str(audio_path))
                    while audio_file.state.name == "PROCESSING":
                        time.sleep(2)
                        audio_file = client.files.get(name=audio_file.name)
                    contents.append(audio_file)
                    emit_log("info", "Upload audio thành công. Đang gọi Gemini nghe audio & sinh bài luận Review...")
                except Exception as e:
                    emit_log("warning", f"Không thể tải audio lên Gemini ({e}), chuyển sang sinh kịch bản từ text blueprint...")

        contents.append(prompt)

        ollama_base_url = getattr(self, "base_url", "http://127.0.0.1:11434")
        result: Dict[str, Any] = {}
        try:
            try:
                if use_ollama or client is None:
                    result = _call_ollama_cloud_json(
                        prompt,
                        model_name=self.model_name,
                        image_paths=contact_sheets,
                        base_url=ollama_base_url,
                    )
                else:
                    try:
                        response = client.models.generate_content(
                            model=self.model_name,
                            contents=contents,
                            config={"response_mime_type": "application/json"}
                        )
                        raw_text = response.text.strip()
                        result = json.loads(clean_json_str(raw_text))
                    except Exception as gemini_err:
                        emit_log("warning", f"☁️ [CLOUD FALLBACK] Gemini trả lỗi ({gemini_err}), tự động chuyển sang Cloud Free (gemma4:31b-cloud)...")
                        result = _call_ollama_cloud_json(
                            prompt,
                            model_name="gemma4:31b-cloud",
                            image_paths=contact_sheets,
                            base_url=ollama_base_url,
                        )
                        use_ollama = True

                # MULTI-BATCH CHAPTER GENERATION (Viết kịch bản cuốn chiếu theo từng cụm sự kiện cho phim nhiều tình tiết):
                # Tránh giới hạn output token của 1 lần gọi JSON duy nhất khi phim có > 6 nút thắt cốt truyện!
                if num_chapters > 0 and len(blueprint_ranges) > 6 and use_ollama:
                    batch_size = 4
                    batches = [
                        blueprint_ranges[i : i + batch_size]
                        for i in range(0, len(blueprint_ranges), batch_size)
                    ]
                    emit_log(
                        "info",
                        f"📚 [MULTI-BATCH SCRIPT] Triển khai viết kịch bản cuốn chiếu qua {len(batches)} cụm sự kiện "
                        f"({len(blueprint_ranges)} nút thắt cốt truyện, không giới hạn trần thời lượng)..."
                    )
                    multi_chapters: List[Dict[str, Any]] = []
                    max_movie_t = max([float(r.get("end_sec", 0.0)) for r in blueprint_ranges], default=3600.0)
                    chapter_counter = 1

                    for b_idx, batch_beats in enumerate(batches):
                        b_start = min(float(r.get("start_sec", 0.0)) for r in batch_beats)
                        b_end = max(float(r.get("end_sec", b_start + 60.0)) for r in batch_beats)
                        b_outline = "\n".join([
                            f"- Sự kiện #{r.get('id', idx_b+1)} [{r.get('start_sec', 0):.0f}s - {r.get('end_sec', 0):.0f}s] "
                            f"({r.get('plot_role', 'main_plot').upper()}, Điểm: {r.get('importance_score', 8)}/10, "
                            f"Độ dài cần viết: ~{max(130, int(r.get('recommended_words', 160)))} từ): {r.get('description', '')}"
                            for idx_b, r in enumerate(batch_beats)
                        ])
                        b_scenes = [
                            sc for sc in scenes
                            if float(sc.get("end_sec", 0.0)) >= b_start - 10.0
                            and float(sc.get("start_sec", 0.0)) <= b_end + 10.0
                        ]
                        if not b_scenes:
                            b_scenes = scenes[:20]
                        b_scene_lines = [
                            f"  + Scene #{sc.get('scene_id', 0)}: [{float(sc.get('start_sec', 0)):.1f}s - {float(sc.get('end_sec', 0)):.1f}s] {sc.get('beat_description', '')[:60]}"
                            for sc in b_scenes[:35]
                        ]
                        b_scene_str = "\n".join(b_scene_lines)
                        b_tr = _slice_transcript_by_time_window(
                            cloud_transcript, b_start, b_end, total_duration_sec=max_movie_t, max_chars=24000
                        )
                        b_tr_block = f"\nLỜI THOẠI GỐC TRONG ĐOẠN [{b_start:.0f}s - {b_end:.0f}s]:\n{b_tr}\n" if b_tr else ""

                        batch_prompt = f"""
Bạn là Biên Kịch Review Phim Triệu View. Đang viết nối tiếp Cụm {b_idx+1}/{len(batches)} cho bộ phim "{blueprint.get('movie_title', 'Bộ phim')}".
Tóm tắt chung: {blueprint.get('summary', '')}
{user_prompt_instruction}
CÁC BIẾN CỐ BẮT BUỘC PHẢI KỂ CHI TIẾT TRONG CỤM NÀY (MỖI BIẾN CỐ = 1 CHƯƠNG RIÊNG BIỆT, TỪ 140 ĐẾN 250 TỪ/CHƯƠNG):
{b_outline}

KHO CẢNH ĐỐI CHIẾU HÌNH ẢNH 1:1 CỦA CỤM NÀY:
{b_scene_str}{b_tr_block}

YÊU CẦU BẮT BUỘC:
1. Viết ĐÚNG {len(batch_beats)} chương (mỗi chương tương ứng với 1 sự kiện ở trên theo đúng trình tự thời gian).
2. Nội dung văn xuôi mỗi chương phải chi tiết, kịch tính, giải thích rõ nguyên nhân -> diễn biến -> hệ quả, bám sát lời thoại và tình tiết thật, đạt tối thiểu 140 - 240 từ mỗi chương.
3. Gán chính xác `time_range: [start_sec, end_sec]` và `anchored_scene_ids` (các mã `Scene #ID` từ Kho Cảnh ở trên) cho từng chương.

Trả về DUY NHẤT chuỗi JSON:
{{
  "chapters": [
    {{
      "chapter_id": {chapter_counter},
      "title": "Tên chương theo biến cố",
      "time_range": [{b_start:.0f}, {b_end:.0f}],
      "anchored_scene_ids": [{b_scenes[0].get('scene_id', 1) if b_scenes else 1}],
      "text": "Nội dung thuyết minh chi tiết của chương (140-240 từ)...",
      "visual_intent": "direct"
    }}
  ]
}}
"""
                        try:
                            b_res = _call_ollama_cloud_json(
                                batch_prompt,
                                model_name=self.model_name if ":" in (self.model_name or "") else "gemma4:31b-cloud",
                                base_url=ollama_base_url,
                            )
                            b_ch_list = b_res.get("chapters") or []
                            if isinstance(b_ch_list, list):
                                for ch_obj in b_ch_list:
                                    if isinstance(ch_obj, dict) and str(ch_obj.get("text", "")).strip():
                                        ch_obj["chapter_id"] = chapter_counter
                                        chapter_counter += 1
                                        multi_chapters.append(ch_obj)
                        except Exception as b_err:
                            emit_log("warning", f"Viết cụm kịch bản {b_idx+1}/{len(batches)} gặp lỗi nhẹ ({b_err})...")

                    if len(multi_chapters) > len(result.get("chapters", [])):
                        result["chapters"] = multi_chapters
            except Exception as script_ai_err:
                emit_log("warning", f"⚠️ Không thể sinh kịch bản từ AI ({script_ai_err}), tự động kích hoạt kịch bản dự phòng từ Blueprint...")
                result = self._build_fallback_script(blueprint, budget)
        finally:
            if audio_file:
                try:
                    client.files.delete(name=audio_file.name)
                    emit_log("info", "Đã dọn dẹp file audio kịch bản trên Cloud.")
                except Exception:
                    pass
            for sf in uploaded_sheets:
                try:
                    client.files.delete(name=sf.name)
                except Exception:
                    pass

        # Chuyển đổi sections/chapters thành các cues thoại ngắn bằng split_long_segments_by_speed
        raw_items = []
        if "chapters" in result and isinstance(result["chapters"], list):
            # 1. Hook
            if "hook" in result and isinstance(result["hook"], dict):
                h_text = result["hook"].get("text", "").strip()
                if h_text:
                    raw_items.append({
                        "section": "hook",
                        "voiceover_text": _clean_script_cliches(h_text),
                        "visual_intent": result["hook"].get("visual_intent", "symbolic"),
                        "anchored_scene_ids": result["hook"].get("anchored_scene_ids", []),
                    })
            elif "sections" in result and isinstance(result["sections"], list):
                for sec in result["sections"]:
                    if sec.get("section") == "hook":
                        raw_items.append({
                            "section": "hook",
                            "voiceover_text": sec.get("text", "").strip(),
                            "visual_intent": sec.get("visual_intent", "symbolic"),
                            "anchored_scene_ids": sec.get("anchored_scene_ids", []),
                        })
            # 2. Chapters
            for ch_idx, ch in enumerate(result["chapters"]):
                c_text = ch.get("text", "").strip()
                if c_text:
                    b_id = ch.get("beat_id") or ch.get("chapter_id") or (ch_idx + 1)
                    raw_items.append({
                        "section": "story",
                        "beat_id": b_id,
                        "chapter_id": b_id,
                        "voiceover_text": _clean_script_cliches(c_text),
                        "visual_intent": ch.get("visual_intent", "direct"),
                        "chapter_title": ch.get("title", ""),
                        "time_range": ch.get("time_range"),
                        "anchored_scene_ids": ch.get("anchored_scene_ids", []),
                    })
            # 3. Review
            if "review" in result and isinstance(result["review"], dict):
                r_text = result["review"].get("text", "").strip()
                if r_text:
                    raw_items.append({
                        "section": "review",
                        "voiceover_text": _clean_script_cliches(r_text),
                        "visual_intent": result["review"].get("visual_intent", "symbolic"),
                        "anchored_scene_ids": result["review"].get("anchored_scene_ids", []),
                    })
            elif "sections" in result and isinstance(result["sections"], list):
                for sec in result["sections"]:
                    if sec.get("section") in ["review", "critique"]:
                        raw_items.append({
                            "section": "review",
                            "voiceover_text": _clean_script_cliches(sec.get("text", "").strip()),
                            "visual_intent": sec.get("visual_intent", "symbolic"),
                        })
            # 4. Outro
            if "outro" in result and isinstance(result["outro"], dict):
                o_text = result["outro"].get("text", "").strip()
                if o_text:
                    raw_items.append({
                        "section": "outro",
                        "voiceover_text": _clean_script_cliches(o_text),
                        "visual_intent": result["outro"].get("visual_intent", "direct"),
                        "anchored_scene_ids": result["outro"].get("anchored_scene_ids", []),
                    })
            elif "sections" in result and isinstance(result["sections"], list):
                for sec in result["sections"]:
                    if sec.get("section") == "outro":
                        raw_items.append({
                            "section": "outro",
                            "voiceover_text": _clean_script_cliches(sec.get("text", "").strip()),
                            "visual_intent": sec.get("visual_intent", "direct"),
                        })
        elif "sections" in result and isinstance(result["sections"], list):
            for sec in result["sections"]:
                s_name = sec.get("section", "story")
                s_text = sec.get("text", "").strip()
                s_intent = sec.get("visual_intent", "direct")
                if s_text:
                    raw_items.append({
                        "section": s_name,
                        "voiceover_text": s_text,
                        "visual_intent": s_intent,
                        "anchored_scene_ids": sec.get("anchored_scene_ids", []),
                    })
        elif "script" in result and isinstance(result["script"], list):
            for item in result["script"]:
                raw_items.append({
                    "section": item.get("section", "story"),
                    "voiceover_text": item.get("text") or item.get("voiceover_text", ""),
                    "visual_intent": item.get("visual_intent", "direct"),
                    "anchored_scene_ids": item.get("anchored_scene_ids", []),
                })

        if not raw_items:
            emit_log("warning", "⚠️ Kịch bản AI rỗng hoặc sai cấu trúc, kích hoạt kịch bản dự phòng từ Blueprint...")
            fb = self._build_fallback_script(blueprint, budget)
            raw_items.append({
                "section": "hook",
                "voiceover_text": fb["hook"]["text"],
                "visual_intent": "symbolic",
                "anchored_scene_ids": [],
            })
            for ch in fb["chapters"]:
                raw_items.append({
                    "section": "story",
                    "voiceover_text": ch["text"],
                    "visual_intent": "direct",
                    "chapter_title": ch.get("title", ""),
                    "time_range": ch.get("time_range"),
                    "anchored_scene_ids": [],
                })
            raw_items.append({
                "section": "review",
                "voiceover_text": fb["review"]["text"],
                "visual_intent": "symbolic",
                "anchored_scene_ids": [],
            })
            raw_items.append({
                "section": "outro",
                "voiceover_text": fb["outro"]["text"],
                "visual_intent": "direct",
                "anchored_scene_ids": [],
            })

        if effective_acts_cfg:
            allowed_secs = set()
            if budget.get("hook_words", 1) > 0:
                allowed_secs.add("hook")
            if budget.get("story_words", 1) > 0:
                allowed_secs.update({"story", "storytelling"})
            if budget.get("review_words", 1) > 0:
                allowed_secs.update({"review", "critique"})
            if budget.get("outro_words", 1) > 0:
                allowed_secs.add("outro")
            if allowed_secs:
                filtered_raw = [it for it in raw_items if str(it.get("section", "story")).lower() in allowed_secs]
                if filtered_raw:
                    raw_items = filtered_raw

        # Phân đoạn thành các cues 3.5s - 7.5s (10-22 từ) theo tốc độ đọc
        # Đồng thời phân bổ đều anchored_scene_ids và nội suy source_time_range cho các câu con
        split_items = split_long_segments_by_speed(raw_items, speed_factor=speed, target_shot_sec_range=(3.5, 7.5))

        # So khớp Visual Alignment In-Memory Đa Tầng (Anchor + Chronological Flow Guard + Zero-Duplicate)
        max_scene_end = max([float(s.get("end_sec", 0.0)) for s in scenes], default=float(target_dur))
        aligned_items = VisualAlignmentEngine.align_script_with_scenes(
            split_items,
            scenes=scenes,
            video_duration_sec=max(float(target_dur), max_scene_end)
        )

        # Đánh số ID tuần tự 1, 2, 3...
        for idx, item in enumerate(aligned_items):
            item["id"] = idx + 1

        result["script"] = aligned_items
        return result
