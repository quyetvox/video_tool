#!/usr/bin/env python3
"""
Sub-Video AI Movie Review Orchestrator CLI Shim.
Provides direct command-line execution for both Single Movie and Multi-Episode Series:
  python py_engine/movie_review_orchestrator.py --help
"""
import sys
from pathlib import Path

# Add py_engine and root to sys.path
_DIR = Path(__file__).resolve().parent
_ROOT = _DIR.parent
if str(_DIR) not in sys.path:
    sys.path.insert(0, str(_DIR))
if str(_ROOT) not in sys.path:
    sys.path.insert(0, str(_ROOT))

from engine.features.movie_review.orchestrator import MovieReviewOrchestrator, main  # noqa: E402
from engine.features.movie_review.common import (  # noqa: E402
    calculate_word_budget,
    calculate_word_budget_from_plot_beats,
    clean_json_str,
    resolve_gemini_api_key,
    resolve_gemini_config,
)
from engine.features.movie_review.detectors import TargetedSceneDetector  # noqa: E402
from engine.features.movie_review.generators import (  # noqa: E402
    NarrativeBlueprintGenerator,
    GoldenScriptGenerator,
)
from engine.features.movie_review.alignment import MovieReviewSceneAligner  # noqa: E402
from engine.features.movie_review.assembler import MovieReviewAssembler  # noqa: E402

if __name__ == "__main__":
    main()

