import json
import shutil
import sys
from pathlib import Path
from typing import Any, Dict

from engine.core.step_base import StepBase
from engine.shared.ffmpeg_utils import FFmpegUtils


class StepSubtitleRender(StepBase):
    step_id = "s11_subtitle_render"
    depends_on = ["s09_subtitle_gen", "s10_inpaint"]
    STEP_CONFIG_KEYS = ["show_subtitle", "video_bitrate", "enable_one_pass_encode"]

    def can_skip(self, workspace: Path) -> bool:
        """Check if subtitle render (or deferred render plan) has completed."""
        marker = workspace / f"{self.step_id}.done"
        if not marker.exists():
            return False
        rendered = workspace / "video_with_subtitles.mp4"
        if rendered.exists() and rendered.stat().st_size > 1024:
            return True
        plan_file = workspace / "s11_render_plan.json"
        if plan_file.exists():
            try:
                plan = json.loads(plan_file.read_text(encoding="utf-8"))
                inp = plan.get("input_video")
                if not inp or not Path(inp).exists():
                    return False
                ass_p = plan.get("ass_path")
                if plan.get("show_subtitle", True) and ass_p and not Path(ass_p).exists():
                    return False
                return True
            except Exception:
                return False
        return False

    def run(self, workspace: Path, config: Dict[str, Any], job_state: Any) -> Dict[str, Any]:
        inpaint_info = job_state.get_step_output("s10_inpaint") or {}
        sub_info = job_state.get_step_output("s09_subtitle_gen") or {}

        clean_video_cand = inpaint_info.get("source_video") or inpaint_info.get("clean_video")
        clean_video = Path(clean_video_cand) if clean_video_cand and Path(clean_video_cand).exists() else (workspace / "clean_video.mp4")
        if not FFmpegUtils.is_valid_video(clean_video):
            (workspace / "s10_inpaint.done").unlink(missing_ok=True)
            raise RuntimeError(
                f"Input clean_video is missing or corrupted (cannot read video stream): {clean_video}. "
                "Cleared s10_inpaint cache so re-running the job will regenerate clean_video.mp4."
            )

        show_subtitle = config.get("show_subtitle", True)
        bitrate = str(config.get("video_bitrate") or "auto").strip()
        if bitrate.lower() in ("auto", "smart", "none", "", "default"):
            bitrate = FFmpegUtils.resolve_smart_video_bitrate(clean_video, bitrate, codec="h264")
        enable_one_pass = bool(config.get("enable_one_pass_encode", True))
        is_standalone = bool(config.get("_standalone_run_step")) or ("run-step" in sys.argv)

        rendered_video = workspace / "video_with_subtitles.mp4"
        plan_file = workspace / "s11_render_plan.json"

        sub_cand = sub_info.get("ass_file") or sub_info.get("srt_file")
        sub_file = Path(sub_cand) if sub_cand else (workspace / "subtitles_vi.ass")

        if enable_one_pass and not is_standalone:
            ass_path_str = str(sub_file) if (show_subtitle and sub_file.exists()) else None
            rendered_video.unlink(missing_ok=True)
            render_plan = {
                "deferred_burn": True,
                "input_video": str(clean_video),
                "ass_path": ass_path_str,
                "show_subtitle": bool(show_subtitle),
            }
            plan_file.write_text(json.dumps(render_plan, ensure_ascii=False, indent=2), encoding="utf-8")
            return {
                "deferred_burn": True,
                "input_video": str(clean_video),
                "ass_path": ass_path_str,
                "show_subtitle": bool(show_subtitle),
                "rendered_video": str(clean_video),
            }

        plan_file.unlink(missing_ok=True)
        if not show_subtitle:
            shutil.copy(str(clean_video), str(rendered_video))
        else:
            FFmpegUtils.burn_subtitles(clean_video, sub_file, rendered_video, bitrate=bitrate)

        return {
            "rendered_video": str(rendered_video),
            "deferred_burn": False,
        }
