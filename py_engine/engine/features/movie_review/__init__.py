"""
Sub-Video AI Movie Review Package:
Modularized architecture for two-stage hierarchical review generation,
Zero Full-Video Download remote stream processing & audio-anchor video assembly.
"""

from .common import (
    emit_json,
    emit_log,
    emit_progress,
    safe_ensure_dir,
    calculate_optimal_review_duration,
    calculate_word_budget,
    calculate_word_budget_from_plot_beats,
    clean_json_str,
    load_project_config,
    resolve_num_workers,
    resolve_translator_config,
    resolve_gemini_config,
    resolve_gemini_api_key,
)

from .stream_resolver import (
    RemoteStreamContext,
    is_remote_url,
    is_youtube_url,
)

from .subtitles import (
    split_long_segments_by_speed,
    wrap_subtitle_text,
    split_subtitle_into_rhythmic_cues,
    _color_to_ass,
    generate_review_ass_subtitles,
    build_inpaint_filter,
)

from .detectors import TargetedSceneDetector

from .alignment import VisualAlignmentEngine

from .generators import (
    NarrativeBlueprintGenerator,
    GoldenScriptGenerator,
)

from .assembler import (
    VoiceoverSynthesizer,
    MovieReviewAssembler,
)

__all__ = [
    # Common / IPC / Budget / Config
    "emit_json",
    "emit_log",
    "emit_progress",
    "safe_ensure_dir",
    "calculate_optimal_review_duration",
    "calculate_word_budget",
    "calculate_word_budget_from_plot_beats",
    "clean_json_str",
    "load_project_config",
    "resolve_num_workers",
    "resolve_translator_config",
    "resolve_gemini_config",
    "resolve_gemini_api_key",
    # Remote Stream Resolver
    "RemoteStreamContext",
    "is_remote_url",
    "is_youtube_url",
    # Subtitles & Inpaint
    "split_long_segments_by_speed",
    "wrap_subtitle_text",
    "split_subtitle_into_rhythmic_cues",
    "_color_to_ass",
    "generate_review_ass_subtitles",
    "build_inpaint_filter",
    # Detectors
    "TargetedSceneDetector",
    # Alignment
    "VisualAlignmentEngine",
    # Generators
    "NarrativeBlueprintGenerator",
    "GoldenScriptGenerator",
    # Assembler
    "VoiceoverSynthesizer",
    "MovieReviewAssembler",
]
