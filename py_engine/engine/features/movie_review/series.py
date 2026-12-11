"""
Series (phim bộ nhiều tập) helpers for AI Movie Review Studio.

Mỗi tập được phân tích bằng đúng pipeline 1 tập đã chạy tốt (Blueprint → Quét cảnh → Kịch bản),
sau đó các kịch bản được nối thành MỘT video review duy nhất:
- Tập đầu: Hook + Story
- Tập giữa: Story
- Tập cuối: Story + Review + Outro
Mỗi câu thoại/cảnh mang khóa `episode` để Assembler cắt đúng nguồn video của tập đó.
"""

import hashlib
import json
import re
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

from .common import calculate_word_budget_from_plot_beats
from .stream_resolver import RemoteStreamContext, is_remote_url

ROLE_FIRST = "first"
ROLE_MIDDLE = "middle"
ROLE_LAST = "last"
ROLE_ONLY = "only"

VIDEO_EXTENSIONS = {".mp4", ".mkv", ".mov", ".avi", ".webm", ".ts", ".m4v", ".flv"}

_ALLOWED_SECTIONS = {
    ROLE_FIRST: {"hook", "story"},
    ROLE_MIDDLE: {"story"},
    ROLE_LAST: {"story", "review", "outro"},
    ROLE_ONLY: {"hook", "story", "review", "outro"},
}


def _natural_sort_key(text: str) -> List[Any]:
    return [int(tok) if tok.isdigit() else tok.lower() for tok in re.split(r"(\d+)", text)]


def discover_episodes_in_dir(directory: str | Path) -> List[str]:
    """
    Tự động quét các file video tập phim trong thư mục và sắp xếp theo thứ tự tự nhiên
    (VD: ep1.mp4, ep2.mp4, ..., ep10.mp4). Bỏ qua file ẩn và file output *_review*.mp4.
    """
    d = Path(directory).expanduser().resolve()
    if not d.is_dir():
        raise FileNotFoundError(f"Không tìm thấy thư mục tập phim: {d}")
    files: List[Path] = []
    for p in d.iterdir():
        if not p.is_file() or p.name.startswith("."):
            continue
        if p.suffix.lower() not in VIDEO_EXTENSIONS:
            continue
        if "_review" in p.stem.lower():
            continue
        files.append(p)
    files.sort(key=lambda f: _natural_sort_key(f.name))
    return [str(f) for f in files]


def load_series_manifest(manifest: str | Path) -> Tuple[str, List[str]]:
    """
    Đọc manifest phim bộ (đường dẫn file JSON hoặc chuỗi JSON).
    Dạng: {"series_name": "...", "episodes": ["path_or_url", {"source": "path_or_url"}, ...]}
    Trả về (series_name, [source tập 1, source tập 2, ...]) theo đúng thứ tự người dùng sắp xếp.
    """
    raw = str(manifest)
    p = Path(raw)
    data = json.loads(p.read_text(encoding="utf-8")) if p.is_file() else json.loads(raw)
    if isinstance(data, list):
        data = {"episodes": data}
    sources: List[str] = []
    for ep in data.get("episodes", []):
        if isinstance(ep, dict):
            src = ep.get("source") or ep.get("video_path") or ep.get("video_url")
        else:
            src = ep
        if src and str(src).strip():
            sources.append(str(src).strip())
    return str(data.get("series_name") or ""), sources


def episode_workspace(root: Path, index: int) -> Path:
    """Thư mục workspace riêng của từng tập: <root>/ep01, ep02, ..."""
    return Path(root) / f"ep{index:02d}"


def episode_role(index: int, total: int) -> str:
    """index bắt đầu từ 1. Bộ chỉ có 1 tập: vai trò `only` (đủ Hook, Story, Review, Outro)."""
    if total <= 1:
        return ROLE_ONLY
    if index <= 1:
        return ROLE_FIRST
    if index >= total:
        return ROLE_LAST
    return ROLE_MIDDLE


def series_min_importance(total_episodes: int) -> int:
    """
    Ngưỡng điểm quan trọng tối thiểu của biến cố được kể trong mỗi tập.
    Phim bộ càng nhiều tập thì mỗi tập chỉ giữ các nút thắt quan trọng hơn,
    để video tổng hợp dài hơn review 1 tập nhưng không lê thê, vẫn giữ trọn mạch nhân quả.
    """
    if total_episodes <= 3:
        return 6
    if total_episodes <= 12:
        return 7
    return 8


def build_episode_acts_config(
    role: str,
    base: Optional[Dict[str, Any]] = None,
) -> Dict[str, Any]:
    """
    Cấu hình hồi theo vai trò của tập trong video tổng hợp. Tôn trọng việc người dùng đã tắt hồi nào
    trong acts_config gốc; bỏ `selected_chapters` vì id chương chỉ có nghĩa trong 1 tập.
    """
    base = dict(base or {})

    def _enabled(key: str) -> bool:
        val = base.get(key)
        if isinstance(val, dict):
            return bool(val.get("enabled", True))
        if isinstance(val, bool):
            return val
        return bool(base.get(f"enable_{key}", True))

    hook_on = _enabled("hook") and role in (ROLE_FIRST, ROLE_ONLY)
    review_on = _enabled("review") and role in (ROLE_LAST, ROLE_ONLY)
    outro_on = _enabled("outro") and role in (ROLE_LAST, ROLE_ONLY)

    hook_pct = (0.10 if role == ROLE_ONLY else 0.08) if hook_on else 0.0
    review_pct = 0.10 if review_on else 0.0
    outro_pct = 0.05 if outro_on else 0.0
    story_pct = round(1.0 - hook_pct - review_pct - outro_pct, 4)

    return {
        "hook": hook_on,
        "story": True,
        "review": review_on,
        "outro": outro_on,
        "hook_pct": hook_pct,
        "story_pct": story_pct,
        "review_pct": review_pct,
        "outro_pct": outro_pct,
    }


def build_series_signature(*parts: Any) -> str:
    """Chữ ký ngắn gọn của tham số để biết cache từng tập còn hợp lệ hay không."""
    raw = json.dumps(parts, ensure_ascii=False, sort_keys=True, default=str)
    return hashlib.md5(raw.encode("utf-8")).hexdigest()[:12]


def _clip(text: str, limit: int = 420) -> str:
    text = (text or "").strip()
    return text if len(text) <= limit else text[:limit].rstrip() + "…"


def build_series_context_prompt(
    index: int,
    total: int,
    summaries: List[str],
    custom_prompt: Optional[str] = None,
) -> str:
    """Chỉ dẫn nối mạch xuyên tập, ghép vào custom_prompt của Stage 2 cho tập `index` (từ 1)."""
    role = episode_role(index, total)
    if role == ROLE_ONLY:
        return (custom_prompt or "").strip()
    recap = "\n".join(
        f"  + Tập {i + 1}: {_clip(s)}" for i, s in enumerate(summaries) if s
    )
    lines = [
        f"ĐÂY LÀ TẬP {index}/{total} CỦA MỘT BỘ PHIM NHIỀU TẬP. Toàn bộ các tập sẽ được nối thành MỘT video review liền mạch.",
        "Tóm tắt các tập (để giữ đúng mạch nhân quả xuyên tập, nhất quán tên nhân vật):",
        recap,
        "Quy tắc nối mạch BẮT BUỘC:",
        "- Chỉ kể các biến cố quan trọng của CHÍNH tập này, kể đầy đủ nguyên nhân -> diễn biến -> hệ quả, không bỏ sót thông tin cốt lõi.",
        "- Giữ nhất quán tên nhân vật và danh xưng với các tập khác.",
    ]
    if role == ROLE_FIRST:
        lines.append("- Hook phải gợi mở cả bộ phim (xung đột lớn xuyên suốt), không chỉ riêng tập này. Cuối tập kể dẫn dắt sang tập kế tiếp, KHÔNG chào tạm biệt, KHÔNG kết thúc video.")
    elif role == ROLE_MIDDLE:
        lines.append("- KHÔNG mở đầu lại, KHÔNG chào khán giả, KHÔNG tóm tắt lại các tập trước; kể nối tiếp tự nhiên từ cảnh kết thúc tập trước và dẫn dắt sang tập kế tiếp. KHÔNG viết hook, review hay outro.")
    else:
        lines.append("- Kể nối tiếp tự nhiên từ tập trước đến kết cục của bộ phim; phần Review và Outro phải nhận xét/đúc kết cho TOÀN BỘ bộ phim (không chỉ tập cuối).")
    if custom_prompt and custom_prompt.strip():
        lines.append(f"- Yêu cầu của người dùng cho cả bộ phim: {custom_prompt.strip()}")
    return "\n".join(lines)


def prepare_episode_blueprint(
    blueprint: Dict[str, Any],
    index: int,
    total: int,
    series_name: str,
    series_summary: str,
    speed_factor: float,
    review_style: str,
    acts_config: Dict[str, Any],
) -> Dict[str, Any]:
    """
    Bản sao blueprint của tập dùng cho Stage 2: chỉ giữ biến cố đạt ngưỡng quan trọng của phim bộ,
    gắn tên bộ phim + tóm tắt toàn series và tính lại ngân sách từ theo đúng các biến cố còn lại.
    """
    bp = json.loads(json.dumps(blueprint, ensure_ascii=False))
    min_score = series_min_importance(total)

    ranges = bp.get("blueprint_ranges", []) or []
    kept = [
        r for r in ranges
        if str(r.get("plot_role", "main_plot")).lower() != "filler"
        and int(r.get("importance_score", 8)) >= min_score
    ]
    # Tập quá nhẹ không có biến cố nào đạt ngưỡng: giữ biến cố quan trọng nhất để không mất tập
    if not kept and ranges:
        non_filler = [r for r in ranges if str(r.get("plot_role", "main_plot")).lower() != "filler"] or ranges
        kept = sorted(non_filler, key=lambda r: -int(r.get("importance_score", 0)))[:2]
        kept.sort(key=lambda r: float(r.get("start_sec", 0.0)))
    bp["blueprint_ranges"] = kept

    ep_title = bp.get("movie_title") or ""
    bp["episode_title"] = ep_title
    bp["movie_title"] = series_name or ep_title or "Bộ phim"
    own_summary = (blueprint.get("summary") or "").strip()
    bp["summary"] = (
        f"Tập {index}/{total}: {own_summary}\n"
        f"Toàn bộ bộ phim: {series_summary}"
    ).strip()

    budget = calculate_word_budget_from_plot_beats(
        blueprint_ranges=kept,
        speed_factor=speed_factor,
        review_style=review_style,
        acts_config=acts_config,
        min_importance_score=min_score,
    )
    bp["word_budget"] = budget
    bp["target_duration_sec"] = budget["target_duration_sec"]
    bp["acts_config"] = acts_config
    bp["speed_factor"] = speed_factor
    return bp


def merge_episode_scripts(
    episode_scripts: List[Tuple[int, int, Dict[str, Any]]],
    series_name: str,
) -> Dict[str, Any]:
    """
    Nối kịch bản các tập thành 1 kịch bản duy nhất theo đúng thứ tự tập.
    `episode_scripts`: [(index, total, script_data), ...] với index bắt đầu từ 1.
    Chỉ giữ các hồi hợp lệ theo vai trò của tập; mỗi câu thoại và cảnh được gắn `episode`.
    """
    merged_items: List[Dict[str, Any]] = []
    target_sec = 0
    total_words = 0
    first_title = ""
    central_thesis = ""

    for index, total, data in sorted(episode_scripts, key=lambda t: t[0]):
        role = episode_role(index, total)
        allowed = _ALLOWED_SECTIONS[role]
        for item in data.get("script", []):
            sec = str(item.get("section", "story")).lower()
            sec = "story" if sec == "storytelling" else ("review" if sec == "critique" else sec)
            if sec not in allowed:
                continue
            new_item = dict(item)
            new_item["section"] = sec
            new_item["episode"] = index
            new_item["scenes_to_use"] = [
                {**sc, "episode": index} for sc in item.get("scenes_to_use", []) or []
            ]
            merged_items.append(new_item)
        target_sec += int(data.get("target_duration_sec", 0) or 0)
        total_words += int(data.get("total_word_count", 0) or 0)
        if index == 1:
            first_title = data.get("title", "")
            central_thesis = data.get("central_thesis", "")
        if role == ROLE_LAST and data.get("central_thesis"):
            central_thesis = data.get("central_thesis") or central_thesis

    for idx, item in enumerate(merged_items):
        item["id"] = idx + 1

    return {
        "title": first_title or series_name,
        "central_thesis": central_thesis,
        "target_duration_sec": target_sec,
        "total_word_count": total_words,
        "series_name": series_name,
        "episode_count": len(episode_scripts),
        "script": merged_items,
    }


def merge_episode_blueprints(
    series_name: str,
    episode_blueprints: List[Tuple[int, Dict[str, Any]]],
) -> Dict[str, Any]:
    """Blueprint tổng của phim bộ (ghi ra root blueprint.json để GUI/step progress nhận biết)."""
    ordered = sorted(episode_blueprints, key=lambda t: t[0])
    ranges: List[Dict[str, Any]] = []
    for index, bp in ordered:
        for r in bp.get("blueprint_ranges", []) or []:
            item = dict(r)
            item["episode"] = index
            ranges.append(item)
    for idx, r in enumerate(ranges):
        r["id"] = idx + 1

    summary = " ".join(
        f"[Tập {i}] {(bp.get('summary') or '').strip()}" for i, bp in ordered
    ).strip()
    first_bp = ordered[0][1] if ordered else {}
    return {
        "movie_title": series_name,
        "genre": first_bp.get("genre", "reviewphim"),
        "summary": summary,
        "central_thesis": first_bp.get("central_thesis", ""),
        "key_arguments": first_bp.get("key_arguments", []),
        "emotional_tone": first_bp.get("emotional_tone", ""),
        "episode_count": len(ordered),
        "episodes": [
            {"index": i, "title": bp.get("movie_title", "")} for i, bp in ordered
        ],
        "blueprint_ranges": ranges,
    }


def merge_episode_scenes(
    episode_scenes: List[Tuple[int, List[Dict[str, Any]]]],
) -> List[Dict[str, Any]]:
    """
    Gộp danh sách cảnh (`scenes_meta.json`) của từng tập để ghi ra gốc workspace series.
    Mỗi cảnh giữ nguyên `scene_id` cục bộ trong tập và được gắn thêm khóa `episode`
    để GUI Storyboard / ScenePickerDialog và bộ kiểm tra cache nhận diện đầy đủ.
    """
    merged: List[Dict[str, Any]] = []
    for index, scenes in sorted(episode_scenes, key=lambda t: t[0]):
        for sc in scenes or []:
            if isinstance(sc, dict):
                item = dict(sc)
                item["episode"] = index
                merged.append(item)
    return merged



def resolve_episode_source(
    raw: str,
    episode_ws: Path,
) -> Tuple[Path | str, Optional[RemoteStreamContext]]:
    """Phân giải nguồn của 1 tập: file local hoặc link stream (Zero-Download) với context lưu riêng trong ep workspace."""
    if is_remote_url(raw):
        return raw, RemoteStreamContext.load_or_probe(raw, episode_ws)
    p = Path(raw).resolve()
    if p.exists():
        return p, None
    ctx = RemoteStreamContext.load_or_probe(raw, episode_ws)
    return (ctx.raw_url if ctx else p), ctx
