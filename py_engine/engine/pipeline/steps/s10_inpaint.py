import json
import shutil
import sys
from pathlib import Path
from typing import Any, Dict

from engine.core.plugin_loader import PluginLoader
from engine.core.step_base import StepBase
from engine.shared.ffmpeg_utils import FFmpegUtils


class StepInpaint(StepBase):
    step_id = "s10_inpaint"
    depends_on = ["s02_demux", "s03_subtitle_detect"]
    STEP_CONFIG_KEYS = [
        "show_subtitle", "inpaint", "inpaint_show_box", "inpaint_method", "inpaint_region", "inpaint_color", "blur_radius", 
        "video_bitrate", "video_codec", "blur_box_padding_y", "watermark_enable", "watermark_region", 
        "watermark_image", "watermark_text", "watermark_font_name", "watermark_blur_bg", 
        "watermark_opacity", "watermark_font_color", "enable_one_pass_encode"
    ]

    def can_skip(self, workspace: Path) -> bool:
        """Check if inpaint completed and clean_video.mp4 (or deferred source video) is valid."""
        marker = workspace / f"{self.step_id}.done"
        if not marker.exists():
            return False
        clean_video = workspace / "clean_video.mp4"
        if clean_video.exists():
            return FFmpegUtils.is_valid_video(clean_video)
        plan_file = workspace / "s10_inpaint_plan.json"
        if plan_file.exists():
            try:
                plan = json.loads(plan_file.read_text(encoding="utf-8"))
                src = plan.get("source_video")
                if src:
                    return FFmpegUtils.is_valid_video(Path(src))
            except Exception:
                return False
        return False

    def run(self, workspace: Path, config: Dict[str, Any], job_state: Any) -> Dict[str, Any]:
        detect_info = job_state.get_step_output("s03_subtitle_detect") or {}
        ocr_info = job_state.get_step_output("s06_ocr") or {}
        demux_info = job_state.get_step_output("s02_demux") or {}
        probe_info = job_state.get_step_output("s01_probe") or {}

        mode = detect_info.get("mode")
        v_cand = demux_info.get("video_stream")
        if v_cand and Path(v_cand).exists():
            input_video = Path(v_cand)
        elif (workspace / "demux" / "video_stream.mp4").exists():
            input_video = workspace / "demux" / "video_stream.mp4"
        elif (workspace / "video_stream.mp4").exists():
            input_video = workspace / "video_stream.mp4"
        elif Path(job_state.data.get("input_video", "")).exists():
            input_video = Path(job_state.data["input_video"])
        else:
            input_video = Path(v_cand) if v_cand else (workspace / "demux" / "video_stream.mp4")

        clean_video = workspace / "clean_video.mp4"
        temp_inpainted = workspace / "temp_inpainted.mp4"
        plan_file = workspace / "s10_inpaint_plan.json"

        enable_one_pass = bool(config.get("enable_one_pass_encode", True))
        is_standalone = bool(config.get("_standalone_run_step")) or ("run-step" in sys.argv)

        inpaint_cfg = config.get("inpaint") if isinstance(config.get("inpaint"), dict) else {}
        ocr_only = config.get("ocr_only", False)
        show_sub = config.get("show_subtitle", True)
        show_box = bool(config.get("inpaint_show_box") if config.get("inpaint_show_box") is not None else inpaint_cfg.get("show_box", True))
        override_region = config.get("inpaint_region") or inpaint_cfg.get("region")
        need_inpaint = show_box

        if need_inpaint:
            # Calculate inpaint region: manual config region > auto-detect burnin > ocr detected region > fallback
            raw_region = override_region or detect_info.get("burnin_region") or ocr_info.get("detected_sub_region")
            padding_y = float(inpaint_cfg.get("padding_y") or config.get("blur_box_padding_y") or 0.01)

            if raw_region and len(raw_region) == 4:
                if not override_region:
                    ymin, xmin, ymax, xmax = raw_region
                    padded_ymin = max(0.0, ymin - padding_y)
                    padded_ymax = min(1.0, ymax + padding_y)
                    region = [round(padded_ymin, 3), xmin, round(padded_ymax, 3), xmax]
                else:
                    region = raw_region
            else:
                region = None

            segments = None
            for cand_name in ["s08c_timing.json", "s08_translation.json", "s07_transcript.json"]:
                cand_file = workspace / cand_name
                if cand_file.exists():
                    try:
                        with open(cand_file, "r", encoding="utf-8") as f:
                            segments = json.load(f)
                            if segments:
                                break
                    except Exception:
                        pass

            if not region and segments:
                # Auto-calculate bounding box enclosing all OCR detected subtitle texts with 10% side margins (0.1 -> 0.9)
                bboxes = [s["bbox"] for s in segments if "bbox" in s and isinstance(s["bbox"], list) and len(s["bbox"]) == 4]
                if bboxes:
                    auto_ymin = max(0.0, min(b[0] for b in bboxes) - padding_y)
                    auto_ymax = min(1.0, max(b[2] for b in bboxes) + padding_y)
                    region = [round(auto_ymin, 3), 0.1, round(auto_ymax, 3), 0.9]

            if not region:
                region = [0.80, 0.05, 0.95, 0.95]

            inpaint_engine = str(inpaint_cfg.get("engine") or config.get("inpaint") or "ffmpeg_blur").replace("-", "_").lower()
            inpaint_color = str(inpaint_cfg.get("color") or config.get("inpaint_color") or "transparent").strip().lower()
            is_solid_box = (inpaint_engine in ["box_color", "box"]) or (inpaint_color not in ["transparent", "", "none"])

            # When a solid colored box is requested (e.g. black, white), ffmpeg_blur's drawbox is optimal (~0.5s)
            if is_solid_box:
                inpaint_plugin_name = "ffmpeg_blur"
            elif inpaint_engine == "opencv":
                inpaint_plugin_name = "opencv_inpaint"
            elif inpaint_engine in ("apple_vision", "apple_vision_inpaint", "applevision"):
                inpaint_plugin_name = "ffmpeg_blur" if sys.platform == "win32" else "apple_vision_inpaint"
            elif inpaint_engine in ("blur", "ffmpeg_blur", "boxblur"):
                inpaint_plugin_name = "ffmpeg_blur"
            else:
                inpaint_plugin_name = "ffmpeg_blur"

            # Merge and preserve all engine-specific configurations to prevent miss-config
            merged_config = dict(config)
            merged_config["inpaint_region"] = region
            merged_config["inpaint_method"] = inpaint_cfg.get("method") or config.get("inpaint_method") or "vertical_gradient"
            merged_config["blur_radius"] = inpaint_cfg.get("blur_radius") or config.get("blur_radius") or 15
            merged_config["blur_box_padding_y"] = padding_y
            if "box" in inpaint_cfg and isinstance(inpaint_cfg["box"], dict):
                merged_config["inpaint_box"] = inpaint_cfg["box"]

            inpaint_plugin = PluginLoader.load_plugin("inpaint", inpaint_plugin_name, merged_config)
            inpaint_segments = segments

            # Validate watermark config strictly before processing
            wm_cfg = FFmpegUtils.validate_watermark_config(config, workspace=workspace)

            if enable_one_pass and not is_standalone and inpaint_plugin_name == "ffmpeg_blur":
                video_width = int(probe_info.get("width") or 0)
                video_height = int(probe_info.get("height") or 0)
                if (not video_width or not video_height) and input_video.exists() and input_video.stat().st_size > 0:
                    try:
                        p_data = FFmpegUtils.probe(input_video)
                        v_s = next((s for s in p_data.get("streams", []) if s.get("codec_type") == "video"), {})
                        video_width = int(v_s.get("width") or 0)
                        video_height = int(v_s.get("height") or 0)
                    except Exception:
                        pass

                inpaint_plan = {
                    "deferred": True,
                    "inpaint_needed": True,
                    "plugin": inpaint_plugin_name,
                    "source_video": str(input_video),
                    "region": region,
                    "segments": inpaint_segments,
                    "width": video_width or None,
                    "height": video_height or None,
                    "config": {
                        "inpaint": merged_config.get("inpaint"),
                        "inpaint_color": merged_config.get("inpaint_color"),
                        "inpaint_method": merged_config.get("inpaint_method"),
                        "blur_radius": merged_config.get("blur_radius"),
                        "inpaint_box": merged_config.get("inpaint_box"),
                    },
                    "watermark_config": wm_cfg,
                }
                clean_video.unlink(missing_ok=True)
                plan_file.write_text(json.dumps(inpaint_plan, ensure_ascii=False, indent=2), encoding="utf-8")
                return {
                    "inpaint_applied": True,
                    "watermark_applied": bool(wm_cfg and wm_cfg.get("enabled")),
                    "clean_video": str(input_video),
                    "source_video": str(input_video),
                    "deferred_inpaint": True,
                    "inpaint_plan": inpaint_plan,
                }

            plan_file.unlink(missing_ok=True)

            # Non-deferred encode (Apple Vision / OpenCV / standalone run-step / 1-pass disabled)
            try:
                inpaint_plugin.remove_subtitles(
                    input_video,
                    region,
                    clean_video,
                    segments=inpaint_segments,
                    watermark_config=wm_cfg
                )
                inpaint_applied = True
                wm_applied = bool(wm_cfg and wm_cfg.get("enabled"))
            except TypeError:
                # Fallback for third-party inpaint plugins without watermark_config support
                try:
                    inpaint_plugin.remove_subtitles(input_video, region, temp_inpainted, segments=inpaint_segments)
                except TypeError:
                    inpaint_plugin.remove_subtitles(input_video, region, temp_inpainted)
                inpaint_applied = True

                if wm_cfg and enable_one_pass and not is_standalone:
                    shutil.move(str(temp_inpainted), str(clean_video))
                    inpaint_plan = {
                        "deferred": True,
                        "inpaint_needed": False,
                        "plugin": inpaint_plugin_name,
                        "source_video": str(clean_video),
                        "watermark_config": wm_cfg,
                    }
                    plan_file.write_text(json.dumps(inpaint_plan, ensure_ascii=False, indent=2), encoding="utf-8")
                    return {
                        "inpaint_applied": True,
                        "watermark_applied": True,
                        "clean_video": str(clean_video),
                        "source_video": str(clean_video),
                        "deferred_inpaint": True,
                        "inpaint_plan": inpaint_plan,
                    }
                elif wm_cfg:
                    video_width = int(probe_info.get("width") or 1920)
                    video_height = int(probe_info.get("height") or 1080)
                    config_ctx = config.copy() if hasattr(config, "copy") else dict(config)
                    config_ctx["workspace_dir"] = str(workspace)
                    wm_applied = FFmpegUtils.apply_watermark(
                        temp_inpainted,
                        clean_video,
                        config_ctx,
                        width=video_width,
                        height=video_height,
                        reference_video=input_video,
                    )
                else:
                    shutil.move(str(temp_inpainted), str(clean_video))
                    wm_applied = False
        else:
            inpaint_applied = False
            # Check if watermark is permitted and requested even when inpaint is skipped
            wm_cfg = FFmpegUtils.validate_watermark_config(config, workspace=workspace)
            if enable_one_pass and not is_standalone:
                inpaint_plan = {
                    "deferred": True,
                    "inpaint_needed": False,
                    "plugin": "none",
                    "source_video": str(input_video),
                    "watermark_config": wm_cfg,
                }
                clean_video.unlink(missing_ok=True)
                plan_file.write_text(json.dumps(inpaint_plan, ensure_ascii=False, indent=2), encoding="utf-8")
                return {
                    "inpaint_applied": False,
                    "watermark_applied": bool(wm_cfg and wm_cfg.get("enabled")),
                    "clean_video": str(input_video),
                    "source_video": str(input_video),
                    "deferred_inpaint": True,
                    "inpaint_plan": inpaint_plan,
                }

            plan_file.unlink(missing_ok=True)
            if wm_cfg:
                video_width = int(probe_info.get("width") or 1920)
                video_height = int(probe_info.get("height") or 1080)
                config_ctx = config.copy() if hasattr(config, "copy") else dict(config)
                config_ctx["workspace_dir"] = str(workspace)
                wm_applied = FFmpegUtils.apply_watermark(
                    input_video,
                    clean_video,
                    config_ctx,
                    width=video_width,
                    height=video_height,
                    reference_video=input_video,
                )
            else:
                shutil.copy(str(input_video), str(clean_video))
                wm_applied = False

        if temp_inpainted.exists():
            temp_inpainted.unlink(missing_ok=True)

        return {
            "inpaint_applied": inpaint_applied,
            "watermark_applied": wm_applied,
            "clean_video": str(clean_video)
        }
