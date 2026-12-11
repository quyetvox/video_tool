import gc
import hashlib
import json
import shutil
from pathlib import Path
from typing import Any, Dict, Optional

from engine.core.step_base import StepBase
from engine.shared.ffmpeg_utils import FFmpegUtils
from engine.shared.safe_cast import safe_float


class StepEncode(StepBase):
    step_id = "s14_encode"
    depends_on = ["s11_subtitle_render", "s13_audio_mix"]
    STEP_CONFIG_KEYS = ["output_suffix", "output_dir", "video_bitrate", "video_codec", "video_denoise", "enable_one_pass_encode"]

    @staticmethod
    def _load_segments(workspace: Path) -> Optional[list]:
        for cand_name in ["s08c_timing.json", "s08_translation.json", "s07_transcript.json"]:
            cand_file = workspace / cand_name
            if cand_file.exists():
                try:
                    data = json.loads(cand_file.read_text(encoding="utf-8"))
                    if data:
                        return data
                except Exception:
                    pass
        return None

    @staticmethod
    def _compute_visual_fingerprint(
        source_video: Path,
        inpaint_plan: Optional[Dict[str, Any]],
        sub_file: Optional[Path],
        watermark_config: Optional[Dict[str, Any]],
        bitrate: str,
        show_subtitle: bool,
        video_codec: str = "auto",
        video_denoise: bool = False,
    ) -> str:
        sub_meta: Dict[str, Any] = {}
        if sub_file and sub_file.exists():
            st = sub_file.stat()
            sub_meta = {"path": str(sub_file), "size": st.st_size, "mtime": round(st.st_mtime, 3)}
        src_meta: Dict[str, Any] = {"path": str(source_video)}
        if source_video.exists():
            st = source_video.stat()
            src_meta.update({"size": st.st_size, "mtime": round(st.st_mtime, 3)})
        payload = {
            "source": src_meta,
            "inpaint_plan": inpaint_plan,
            "sub": sub_meta,
            "watermark": watermark_config,
            "bitrate": bitrate,
            "video_codec": video_codec,
            "video_denoise": bool(video_denoise),
            "show_subtitle": bool(show_subtitle),
        }
        raw = json.dumps(payload, sort_keys=True, ensure_ascii=False, default=str)
        return hashlib.sha256(raw.encode("utf-8")).hexdigest()

    def run(self, workspace: Path, config: Dict[str, Any], job_state: Any) -> Dict[str, Any]:
        render_info = job_state.get_step_output("s11_subtitle_render") or {}
        inpaint_info = job_state.get_step_output("s10_inpaint") or {}
        mix_info = job_state.get_step_output("s13_audio_mix") or {}
        demux_info = job_state.get_step_output("s02_demux") or {}
        sub_info = job_state.get_step_output("s09_subtitle_gen") or {}

        # Resolve audio file safely across voice translator and ocr_only subtitle translator modes
        mixed_audio_str = mix_info.get("mixed_audio")
        if mixed_audio_str and Path(mixed_audio_str).exists() and Path(mixed_audio_str).stat().st_size > 0:
            mixed_audio = Path(mixed_audio_str)
        elif demux_info.get("audio_stream") and Path(demux_info["audio_stream"]).exists():
            mixed_audio = Path(demux_info["audio_stream"])
        elif (workspace / "audio_stream.wav").exists():
            mixed_audio = workspace / "audio_stream.wav"
        else:
            mixed_audio = None

        input_video_val = job_state.data.get("input_video")
        if input_video_val:
            input_video = Path(input_video_val)
        else:
            stem_guess = workspace.name.replace("job_", "")
            input_video = Path(workspace.parent.parent / "src" / f"{stem_guess}.mp4")

        duration = config.get("duration")
        dur_val = safe_float(duration, 0.0)
        dur_tag = f"_{int(dur_val)}s" if dur_val > 0 else ""

        base_suffix = config.get("output_suffix", "_vi")
        if dur_tag and dur_tag not in base_suffix:
            suffix = f"{dur_tag}{base_suffix}"
        else:
            suffix = base_suffix

        output_name = f"{input_video.stem}{suffix}.mp4"
        output_file = workspace / output_name
        bitrate = str(config.get("video_bitrate") or "auto").strip()
        video_codec = str(config.get("video_codec") or "auto").strip()
        video_denoise = bool(config.get("video_denoise", False))
        show_subtitle = config.get("show_subtitle", True)

        rendered_video = Path(render_info.get("rendered_video") or workspace / "video_with_subtitles.mp4")
        deferred_burn = bool(render_info.get("deferred_burn", False))
        deferred_inpaint = bool(inpaint_info.get("deferred_inpaint", False))
        visual_fp = ""

        # Selective Step Caching Fast Path 1: pre-rendered video_with_subtitles.mp4 exists and is valid
        if not deferred_burn and not deferred_inpaint and rendered_video.exists() and FFmpegUtils.is_valid_video(rendered_video):
            print(f"[Encode Final] Finalizing output '{output_name}' with fast hardware muxing (-c:v copy)...", flush=True)
            FFmpegUtils.encode_final(rendered_video, mixed_audio, output_file, bitrate=bitrate)
        else:
            # Resolve source video, deferred inpaint plan, watermark, and subtitles
            src_cand = (
                render_info.get("input_video")
                or inpaint_info.get("source_video")
                or inpaint_info.get("clean_video")
                or demux_info.get("video_stream")
            )
            if src_cand and Path(src_cand).exists():
                source_video = Path(src_cand)
            elif (workspace / "clean_video.mp4").exists():
                source_video = workspace / "clean_video.mp4"
            else:
                source_video = workspace / "demux" / "video_stream.mp4"

            inpaint_plan: Optional[Dict[str, Any]] = None
            if deferred_inpaint:
                inpaint_plan = inpaint_info.get("inpaint_plan")
                if not inpaint_plan and (workspace / "s10_inpaint_plan.json").exists():
                    try:
                        inpaint_plan = json.loads((workspace / "s10_inpaint_plan.json").read_text(encoding="utf-8"))
                    except Exception:
                        inpaint_plan = None
                if isinstance(inpaint_plan, dict):
                    inpaint_plan = dict(inpaint_plan)
                    if inpaint_plan.get("inpaint_needed") and not inpaint_plan.get("segments"):
                        inpaint_plan["segments"] = self._load_segments(workspace)

            if deferred_inpaint:
                watermark_config = (inpaint_plan or {}).get("watermark_config") or FFmpegUtils.validate_watermark_config(
                    config, workspace=workspace
                )
            else:
                watermark_config = None

            sub_cand = render_info.get("ass_path") or sub_info.get("ass_file") or sub_info.get("srt_file")
            sub_file: Optional[Path] = Path(sub_cand) if (show_subtitle and sub_cand) else None
            if show_subtitle and sub_file is None and (workspace / "subtitles_vi.ass").exists():
                sub_file = workspace / "subtitles_vi.ass"
            if sub_file and (not sub_file.exists() or sub_file.stat().st_size == 0):
                sub_file = None

            visual_fp = self._compute_visual_fingerprint(
                source_video=source_video,
                inpaint_plan=inpaint_plan,
                sub_file=sub_file,
                watermark_config=watermark_config,
                bitrate=bitrate,
                show_subtitle=show_subtitle,
                video_codec=video_codec,
                video_denoise=video_denoise,
            )

            # Selective Step Caching Fast Path 2: only audio/TTS re-ran and previous encoded video matches visual fingerprint
            prev_encode = job_state.get_step_output("s14_encode") or {}
            prev_out_str = prev_encode.get("output_file")
            if (
                prev_encode.get("visual_fingerprint") == visual_fp
                and prev_out_str
                and Path(prev_out_str).resolve() != output_file.resolve()
                and FFmpegUtils.is_valid_video(Path(prev_out_str))
            ):
                print(f"[Encode Final] Visual tracks unchanged — fast muxing new audio into '{output_name}' (-c:v copy)...", flush=True)
                FFmpegUtils.encode_final(Path(prev_out_str), mixed_audio, output_file, bitrate=bitrate)
            else:
                # ResourceGuard memory check before heavy 1-pass encode
                try:
                    from engine.shared.resource_guard import ResourceGuard
                    max_ram = safe_float(config.get("max_ram_usage_gb"), 0.0)
                    if not ResourceGuard.check_memory_threshold(max_ram):
                        gc.collect()
                        print("[Encode Final] ⚠️ Low available RAM (<1.5GB), reclaimed Python memory before encode.", flush=True)
                except Exception:
                    pass

                print(f"[Encode Final] Executing 1-pass fused render & encode for '{output_name}'...", flush=True)
                ref_cand = demux_info.get("video_stream")
                if ref_cand and Path(ref_cand).exists():
                    reference_video = Path(ref_cand)
                elif (workspace / "demux" / "video_stream.mp4").exists():
                    reference_video = workspace / "demux" / "video_stream.mp4"
                elif input_video.exists():
                    reference_video = input_video
                else:
                    reference_video = source_video

                FFmpegUtils.fused_render_and_encode(
                    clean_video=source_video,
                    sub_file=sub_file,
                    audio_file=mixed_audio,
                    output_file=output_file,
                    bitrate=bitrate,
                    inpaint_plan=inpaint_plan,
                    watermark_config=watermark_config,
                    video_codec=video_codec,
                    denoise=video_denoise,
                    reference_video=reference_video,
                )

        final_output = str(output_file)
        output_dir_str = config.get("output_dir") or str(workspace.parent.parent / "output")
        if output_dir_str:
            output_dir = Path(output_dir_str).resolve()
            output_dir.mkdir(parents=True, exist_ok=True)
            target_file = output_dir / output_name
            shutil.move(str(output_file), str(target_file))
            final_output = str(target_file)

        # Cleanup test_speed files in workspace if any
        for test_file in workspace.glob("test_speed*.mp4"):
            try:
                test_file.unlink()
            except Exception:
                pass

        result: Dict[str, Any] = {
            "output_file": final_output,
            "filename": output_name,
            "workspace_output_file": final_output,
        }
        if visual_fp:
            result["visual_fingerprint"] = visual_fp
        return result
