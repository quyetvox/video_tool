"""
Common utilities, IPC emitters, word budget calculators, and config resolvers
for the Movie Review engine.
"""

try:
    from engine.paths import ENGINE_DIR as _ENGINE_DIR
except ModuleNotFoundError:
    import sys as _sys
    from pathlib import Path as _P
    _sys.path.insert(0, str(next(p.parent for p in _P(__file__).resolve().parents if p.name == "engine")))
    from engine.paths import ENGINE_DIR as _ENGINE_DIR
import json
import os
import re
import sys
import time
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

ROOT_DIR = _ENGINE_DIR.parent.resolve()
ENGINE_DIR = _ENGINE_DIR.resolve()


# ─── IPC STREAMING LOGS TO FLUTTER ───────────────────────────────────────────

def emit_json(data: Dict[str, Any]):
    """Emit JSON protocol line for Flutter Desktop UI IPC."""
    print(json.dumps(data, ensure_ascii=False), flush=True)


def emit_log(level: str, message: str, step_id: str = "movie_review"):
    """Emit structured log for Flutter Desktop console."""
    emit_json({
        "type": "log",
        "level": level,
        "step_id": step_id,
        "message": message,
        "timestamp": time.time(),
    })


def emit_progress(progress: float, status: str, step_id: str = "movie_review"):
    """Emit progress update for Flutter Desktop progress indicators."""
    emit_json({
        "type": "progress",
        "step_id": step_id,
        "progress": round(progress, 3),
        "status": status,
        "timestamp": time.time(),
    })


def safe_ensure_dir(target_dir: Path, fallback_subdir: str = "movie_review") -> Path:
    """
    Đảm bảo thư mục tồn tại và có quyền ghi.
    Nếu target_dir nằm trong thư mục được bảo vệ (như Program Files trên Windows, /Applications trên macOS)
    hoặc ném ra PermissionError / OSError:
    Tự động fallback sang thư mục Sandbox người dùng (~/.subvideo hoặc %LOCALAPPDATA%/.subvideo).
    """
    target = Path(target_dir).resolve()
    try:
        target.mkdir(parents=True, exist_ok=True)
        # Test quyền ghi thực tế
        probe_file = target / f".probe_write_{os.getpid()}"
        probe_file.write_text("ok")
        probe_file.unlink(missing_ok=True)
        return target
    except (PermissionError, OSError) as e:
        local_app = os.environ.get("LOCALAPPDATA") or os.environ.get("USERPROFILE")
        user_base = (Path(local_app) / ".subvideo") if local_app else (Path.home() / ".subvideo")

        parts = target.parts
        if "resources" in parts:
            idx = parts.index("resources")
            rel_sub = Path(*parts[idx:])
        else:
            rel_sub = Path("workspace") / fallback_subdir / target.name

        fallback_dir = (user_base / rel_sub).resolve()
        try:
            fallback_dir.mkdir(parents=True, exist_ok=True)
        except Exception:
            # Cuối cùng fallback về home directory
            fallback_dir = (Path.home() / ".subvideo" / rel_sub).resolve()
            fallback_dir.mkdir(parents=True, exist_ok=True)

        emit_log("warning", f"⚠️ Không có quyền ghi vào '{target}' ({e}). Đã tự động chuyển vùng làm việc sang: '{fallback_dir}'")
        return fallback_dir


# ─── WORD COUNT & DURATION CALIBRATION (SOP) ─────────────────────────────────

def calculate_optimal_review_duration(movie_duration_sec: float) -> int:
    """
    Căn chỉnh thời lượng review tối ưu (Sweet-Spot) theo thời lượng thực tế của phim:
    - Phim ngắn <= 20 phút (<=1200s): review 180s - 240s (3-4 phút)
    - Tập phim 20-60 phút (1200-3600s): review 300s - 480s (5-8 phút)
    - Phim điện ảnh 60-150 phút (3600-9000s): review 480s - 720s (8-12 phút)
    - Phim siêu dài > 150 phút (>9000s): review 720s - 900s (12-15 phút, cap ở 15 phút tránh lan man)
    """
    if movie_duration_sec <= 1200:
        return 180
    elif movie_duration_sec <= 3600:
        raw = int(round(movie_duration_sec * 0.12 / 60.0)) * 60
        return max(300, min(480, raw))
    elif movie_duration_sec <= 9000:
        raw = int(round(movie_duration_sec * 0.08 / 60.0)) * 60
        return max(480, min(720, raw))
    else:
        return 900


def calculate_word_budget_from_plot_beats(
    blueprint_ranges: List[Dict[str, Any]],
    speed_factor: float = 1.45,
    review_style: str = "story_review",
    acts_config: Optional[Dict[str, Any]] = None,
    min_importance_score: int = 6,
) -> Dict[str, Any]:
    """
    Tính toán ngân sách từ và thời lượng review ĐỘNG 100% theo mật độ nội dung phim thực tế
    (True Content-Driven Adaptive Duration):
    - Tự động loại bỏ các phân cảnh phụ/râu ria có plot_role == 'filler' hoặc importance_score < min_importance_score.
    - Mỗi biến cố cốt truyện chính (main_plot) và tuyến phụ quan trọng (supporting_subplot) đóng góp
      số chữ tối ưu theo đúng sức nặng nội dung của biến cố đó, KHÔNG ép vào một mốc cố định (600s/840s/1080s).
    """
    speed = max(0.8, min(2.0, speed_factor))
    words_per_min = 140.0 * speed

    # Lọc các mốc cốt truyện trọng tâm (bỏ filler)
    essential_beats = []
    for r in (blueprint_ranges or []):
        role = str(r.get("plot_role", "main_plot")).lower()
        score = int(r.get("importance_score", 8))
        if role == "filler" or score < min_importance_score:
            continue
        essential_beats.append(r)

    if not essential_beats and blueprint_ranges:
        essential_beats = list(blueprint_ranges)

    # Nếu acts_config có chọn lọc chapters cụ thể
    if acts_config:
        selected_ch = (
            acts_config.get("selected_chapters")
            or acts_config.get("selected_chapter_ids")
            or acts_config.get("chapters")
            or (acts_config.get("story", {}).get("chapters") if isinstance(acts_config.get("story"), dict) else None)
        )
        if isinstance(selected_ch, (list, tuple)) and len(selected_ch) > 0:
            filtered = [r for r in essential_beats if r.get("id") in selected_ch]
            if filtered:
                essential_beats = filtered

    # Tính tổng số từ của phần Story từ các nút thắt thực tế
    story_words_sum = 0
    for r in essential_beats:
        rec_w = int(r.get("recommended_words", 0))
        if rec_w <= 0:
            # Nếu AI chưa trả về recommended_words, tính động theo importance_score và thời lượng biến cố
            s_sec = float(r.get("start_sec", 0.0))
            e_sec = float(r.get("end_sec", s_sec + 45.0))
            span = max(15.0, e_sec - s_sec)
            score = int(r.get("importance_score", 8))
            role = str(r.get("plot_role", "main_plot")).lower()
            weight = 1.15 if role == "main_plot" else 0.75
            rec_w = int(round((span * 0.35 + score * 12.0) * weight))
        story_words_sum += max(60, rec_w)

    story_words_sum = max(120, story_words_sum)

    # Xác định tỷ lệ các hồi để suy ra tổng số từ và thời lượng mục tiêu thực tế
    story_ratio = 0.75 if review_style == "story_review" else 0.45
    if acts_config:
        s_val = acts_config.get("story")
        if isinstance(s_val, dict):
            story_ratio = float(s_val.get("pct", story_ratio))
        else:
            story_ratio = float(acts_config.get("story_pct", story_ratio))
    story_ratio = max(0.25, min(0.90, story_ratio))

    total_words = int(round(story_words_sum / story_ratio))
    dynamic_target_sec = max(30, int(round((total_words / words_per_min) * 60.0)))

    # Gom các essential_beats thành số chương tự nhiên (không chặn trần số chương!)
    num_beats = len(essential_beats)
    dynamic_chapters = max(1, (num_beats + 1) // 2) if num_beats > 0 else 1

    budget = calculate_word_budget(
        target_duration_sec=dynamic_target_sec,
        speed_factor=speed_factor,
        review_style=review_style,
        acts_config=acts_config,
    )
    budget["num_chapters"] = dynamic_chapters
    budget["chapter_words"] = max(120, budget["story_words"] // max(1, dynamic_chapters))
    budget["is_content_driven_dynamic"] = True
    budget["essential_beats_count"] = num_beats
    return budget


def calculate_word_budget(
    target_duration_sec: Optional[int] = None,
    speed_factor: float = 1.45,
    movie_duration_sec: Optional[float] = None,
    review_style: str = "critique",
    acts_config: Optional[Dict[str, Any]] = None
) -> Dict[str, Any]:
    """
    SOP Công thức quy đổi số chữ theo tốc độ đọc TTS (Thesis-Driven Review):
    Total Words = (Duration_min) x (140 x speed_factor)
    Hỗ trợ phân rã số Chương (Chapters) linh hoạt không giới hạn trần cứng.
    """
    speed = max(0.8, min(2.0, speed_factor))
    words_per_min = 140.0 * speed

    if target_duration_sec is None or target_duration_sec <= 0:
        m_dur = max(60.0, float(movie_duration_sec or 1800.0))
        target_sec = max(60, int(round(m_dur * 0.20)))
        num_chapters = max(1, int(round(target_sec / 90.0)))
    else:
        target_sec = target_duration_sec
        if target_sec <= 360 and review_style != "story_review":
            num_chapters = 0
        else:
            num_chapters = max(4, int(round(target_sec / 115.0)))

    # Nếu acts_config có danh sách chapters cụ thể được chọn
    if acts_config:
        selected_ch = (
            acts_config.get("selected_chapters")
            or acts_config.get("selected_chapter_ids")
            or acts_config.get("chapters")
            or (acts_config.get("story", {}).get("chapters") if isinstance(acts_config.get("story"), dict) else None)
        )
        if isinstance(selected_ch, (list, tuple)) and len(selected_ch) > 0:
            num_chapters = len(selected_ch)

    minutes = max(1.0, target_sec / 60.0)
    total_words = int(round(minutes * words_per_min))

    if acts_config:
        def _parse_act(key: str, default_pct: float):
            val = acts_config.get(key)
            if isinstance(val, dict):
                enabled = bool(val.get("enabled", True))
                pct = float(val.get("pct", default_pct))
            elif isinstance(val, bool):
                enabled = val
                pct = float(acts_config.get(f"{key}_pct", default_pct))
            else:
                enabled = bool(acts_config.get(f"enable_{key}", True))
                pct = float(acts_config.get(f"{key}_pct", default_pct))
            return enabled, pct

        default_h_pct = 0.10 if review_style == "story_review" else 0.15
        default_r_pct = 0.10 if review_style == "story_review" else 0.30
        default_o_pct = 0.05 if review_style == "story_review" else 0.10

        hook_enabled, hook_pct = _parse_act("hook", default_h_pct)
        story_enabled, story_pct = _parse_act("story", 0.75 if review_style == "story_review" else 0.45)
        review_enabled, review_pct = _parse_act("review", default_r_pct)
        outro_enabled, outro_pct = _parse_act("outro", default_o_pct)

        hook_words = max(20, int(round(total_words * hook_pct))) if hook_enabled and hook_pct > 0 else 0
        review_words = max(30, int(round(total_words * review_pct))) if review_enabled and review_pct > 0 else 0
        outro_words = max(20, int(round(total_words * outro_pct))) if outro_enabled and outro_pct > 0 else 0

        if story_enabled:
            story_words = max(50, total_words - hook_words - review_words - outro_words)
        else:
            story_words = 0
            num_chapters = 0
    elif review_style == "story_review":
        hook_words = max(30, int(round(total_words * 0.10)))
        review_words = max(50, int(round(total_words * 0.10)))
        outro_words = max(30, int(round(total_words * 0.05)))
        story_words = max(80, total_words - hook_words - review_words - outro_words)
    else:
        hook_words = max(30, int(round(total_words * 0.15)))
        review_words = max(60, int(round(total_words * 0.30)))
        outro_words = max(30, int(round(total_words * 0.10)))
        story_words = max(80, total_words - hook_words - review_words - outro_words)

    chapter_words = max(150, story_words // max(1, num_chapters)) if num_chapters > 0 else story_words

    return {
        "total_words": total_words,
        "target_duration_sec": target_sec,
        "hook_words": hook_words,
        "story_words": story_words,
        "review_words": review_words,
        "outro_words": outro_words,
        "words_per_min": int(round(words_per_min)),
        "num_chapters": num_chapters,
        "chapter_words": chapter_words,
        "acts_config": acts_config,
    }


def clean_json_str(raw_text: str) -> str:
    """
    Trích xuất và làm sạch chuỗi JSON từ phản hồi của LLM:
    1. Loại bỏ các block thinking <think>...</think> hoặc <thought>...</thought> (DeepSeek/Qwen/Gemma Thinking).
    2. Trích xuất nội dung code fence ```json ... ``` nếu có.
    3. Gỡ bỏ unclosed markdown fence nếu bị cắt ngắn.
    4. Loại bỏ comment // kiểu javascript.
    5. Định vị chính xác khối JSON ngoài cùng giữa { ... } hoặc [ ... ] (bỏ qua mọi lời chào, giải thích trước và sau JSON).
    6. Sửa lỗi trailing commas phổ biến (, } -> } và , ] -> ]).
    """
    if not raw_text:
        return ""
    text = str(raw_text).strip()

    # 1. Loại bỏ các block thinking <think>...</think> hoặc <thought>...</thought>
    text = re.sub(r"<(?:think|thought)>[\s\S]*?</(?:think|thought)>", "", text, flags=re.IGNORECASE).strip()

    # 2. Trích xuất code fence nếu có
    match = re.search(r"```(?:json)?\s*([\s\S]*?)\s*```", text, re.IGNORECASE)
    if match:
        text = match.group(1).strip()
    elif "```" in text:
        parts = text.split("```")
        if len(parts) >= 2:
            cand = parts[1].strip()
            if cand.lower().startswith("json"):
                cand = cand[4:].strip()
            text = cand

    # 3. Loại bỏ comment // kiểu javascript mà LLM hay chèn vào JSON
    text = re.sub(r"//.*$", "", text, flags=re.MULTILINE)

    # 4. Tìm vùng JSON ngoài cùng giữa { ... } hoặc [ ... ]
    first_brace = text.find("{")
    first_bracket = text.find("[")
    start_idx = -1
    end_idx = -1
    if first_brace != -1 and (first_bracket == -1 or first_brace < first_bracket):
        start_idx = first_brace
        end_idx = text.rfind("}")
    elif first_bracket != -1:
        start_idx = first_bracket
        end_idx = text.rfind("]")

    if start_idx != -1 and end_idx != -1 and end_idx > start_idx:
        text = text[start_idx : end_idx + 1].strip()
    else:
        # Không tìm thấy bất kỳ khối JSON { ... } hoặc [ ... ] nào trong văn bản (chỉ có câu từ chối hội thoại)
        return ""

    # 5. Sửa lỗi trailing comma phổ biến của LLM: , } -> } và , ] -> ]
    text = re.sub(r",\s*([\]}])", r"\1", text)
    return text


def load_project_config(
    config_path: Optional[Path] = None,
    video_path: Optional[Path] = None,
    workspace: Optional[Path] = None
) -> Tuple[Dict[str, Any], Optional[Path]]:
    """Tìm và đọc file config.yaml của project (ưu tiên config_path truyền trực tiếp)."""
    if config_path:
        cp = Path(config_path).resolve()
        if cp.is_file():
            try:
                import yaml
                data = yaml.safe_load(cp.read_text(encoding="utf-8")) or {}
                if data:
                    return data, cp
            except Exception as e:
                emit_log("warning", f"Không thể đọc config từ {cp}: {e}")

    search_paths = []
    if video_path:
        vp = Path(video_path).resolve()
        search_paths.append(vp.parent / "config.yaml")
        search_paths.append(vp.parent.parent / "config.yaml")
        for parent in vp.parents:
            search_paths.append(parent / "config.yaml")
            if parent == ROOT_DIR:
                break

    if workspace:
        w = Path(workspace).resolve()
        search_paths.append(w / "config.yaml")
        for parent in w.parents:
            search_paths.append(parent / "config.yaml")
            if parent == ROOT_DIR:
                break

    search_paths.append(ROOT_DIR / "config.yaml")

    for p in search_paths:
        try:
            if p.is_file():
                import yaml
                data = yaml.safe_load(p.read_text(encoding="utf-8")) or {}
                if data:
                    return data, p
        except Exception:
            pass
    return {}, None


def resolve_num_workers(
    provided_workers: Optional[int | str] = None,
    workspace: Optional[Path] = None,
    video_path: Optional[Path] = None,
    config_path: Optional[Path] = None,
) -> int:
    """
    Xác định số luồng xử lý song song (num_workers) từ CLI hoặc config.yaml của dự án:
    1. Tham số CLI `--num-workers` truyền trực tiếp (nếu > 0).
    2. Khóa `movie_review.num_workers` hoặc `app.num_workers` trong file `config.yaml` của dự án.
    3. Nếu là 'auto' hoặc chưa cấu hình: tự tính theo số nhân CPU (tối thiểu 2, tối đa 8, mặc định 4).
    """
    if provided_workers is not None:
        try:
            val = int(str(provided_workers).strip())
            if val > 0:
                return max(1, min(16, val))
        except (ValueError, TypeError):
            pass

    data, _ = load_project_config(config_path=config_path, video_path=video_path, workspace=workspace)
    if data:
        mr = data.get("movie_review", {}) or {}
        app = data.get("app", {}) or {}
        raw_w = mr.get("num_workers") if mr.get("num_workers") is not None else app.get("num_workers")
        if raw_w is not None:
            raw_str = str(raw_w).strip().lower()
            if raw_str and raw_str != "auto":
                try:
                    return max(1, min(16, int(float(raw_str))))
                except (ValueError, TypeError):
                    pass

    cpu_cnt = os.cpu_count() or 4
    return max(2, min(8, cpu_cnt))


def resolve_translator_config(
    provided_key: Optional[str] = None,
    provided_model: Optional[str] = None,
    workspace: Optional[Path] = None,
    video_path: Optional[Path] = None,
    config_path: Optional[Path] = None,
    provided_type: Optional[str] = None,
) -> Dict[str, str]:
    """
    Đọc cấu hình bộ dịch / AI (translator) từ CLI, biến môi trường hoặc config.yaml của dự án:
    Trả về dict {"type": ..., "model": ..., "api_key": ..., "base_url": ...}.
    """
    api_key = (provided_key or "").strip() or os.environ.get("GEMINI_API_KEY", "").strip()
    explicit_model = (provided_model or "").strip() or os.environ.get("GEMINI_MODEL", "").strip()
    model = explicit_model
    explicit_type = (provided_type or "").strip().lower() or os.environ.get("SUB_VIDEO_TRANSLATOR_TYPE", "").strip().lower()
    trans_type = explicit_type if explicit_type in ("ollama", "gemini") else ""
    base_url = ""

    data, _ = load_project_config(config_path=config_path, video_path=video_path, workspace=workspace)
    if data:
        mr = data.get("movie_review", {}) or {}
        trans = data.get("translator", {}) or data.get("translation", {}) or {}

        if not trans_type:
            t = mr.get("type") or trans.get("type") or ""
            if isinstance(t, str) and t.strip():
                trans_type = t.strip().lower()

        if not base_url:
            b = mr.get("base_url") or trans.get("base_url") or ""
            if isinstance(b, str) and b.strip():
                base_url = b.strip()

        if not api_key:
            k = (
                mr.get("api_key") or mr.get("gemini_api_key") or
                trans.get("api_key") or trans.get("gemini_api_key") or
                data.get("gemini_api_key") or data.get("api_key")
            )
            if k and isinstance(k, str) and k.strip():
                api_key = k.strip()

        if not model:
            m = mr.get("model") or trans.get("model") or data.get("gemini_model")
            if m and isinstance(m, str) and m.strip():
                cand_m = m.strip()
                cand_low = cand_m.lower()
                is_ollama_model = ":" in cand_low or cand_low.startswith("gemma") or cand_low.startswith("qwen")
                if explicit_type == "gemini" and is_ollama_model:
                    model = ""
                elif explicit_type == "ollama" and cand_low.startswith("gemini"):
                    model = ""
                else:
                    model = cand_m

    if not model:
        model = "gemma4:31b-cloud" if trans_type == "ollama" else "gemini-2.5-flash"

    if not trans_type:
        m_low = model.lower()
        if ":" in m_low or "ollama" in m_low or m_low.startswith("gemma") or m_low.startswith("qwen") or api_key.startswith("ssh-"):
            trans_type = "ollama"
        else:
            trans_type = "gemini"

    if not base_url and trans_type == "ollama":
        base_url = "http://127.0.0.1:11434"

    return {
        "type": trans_type,
        "model": model,
        "api_key": api_key,
        "base_url": base_url,
    }


def resolve_gemini_config(
    provided_key: Optional[str] = None,
    provided_model: Optional[str] = None,
    workspace: Optional[Path] = None,
    video_path: Optional[Path] = None,
    config_path: Optional[Path] = None
) -> Tuple[str, str]:
    """Xác định API Key và Model theo thứ tự ưu tiên từ CLI -> Env -> config.yaml của dự án."""
    info = resolve_translator_config(
        provided_key=provided_key,
        provided_model=provided_model,
        workspace=workspace,
        video_path=video_path,
        config_path=config_path,
    )
    return info["api_key"], info["model"]


def resolve_gemini_api_key(
    provided_key: Optional[str] = None,
    workspace: Optional[Path] = None,
    video_path: Optional[Path] = None,
    config_path: Optional[Path] = None
) -> str:
    """Helper tương thích ngược chỉ lấy API Key."""
    key, _ = resolve_gemini_config(provided_key=provided_key, workspace=workspace, video_path=video_path, config_path=config_path)
    return key
