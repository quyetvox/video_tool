import shutil
import subprocess
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

import engine.shared.process_guardian as process_guardian
from engine.pipeline.plugins.interfaces import InpaintBase
from engine.shared.ffmpeg_utils import FFmpegUtils
from engine.shared.safe_cast import safe_int

_ORIG_SUBPROCESS_RUN = subprocess.run


class Plugin(InpaintBase):
    """
    FFmpeg Box/Avg Blur Inpaint Plugin.
    Applies high-speed hardware-accelerated box blur to target subtitle regions.
    """

    @staticmethod
    def _run_ffmpeg(
        cmd: List[str],
        *,
        capture_output: bool = True,
        text: bool = True,
        cleanup_paths: Optional[List[Path]] = None,
    ) -> subprocess.CompletedProcess:
        if subprocess.run is _ORIG_SUBPROCESS_RUN:
            run_cancellable = getattr(process_guardian, "run_cancellable", None)
            if callable(run_cancellable):
                return run_cancellable(
                    cmd,
                    capture_output=capture_output,
                    text=text,
                    cleanup_paths=cleanup_paths,
                )
        return subprocess.run(cmd, capture_output=capture_output, text=text)

    @staticmethod
    def _build_enable_expr(segments: Optional[List[Dict[str, Any]]]) -> str:
        if not segments:
            return ""
        raw_intervals = []
        for seg in segments:
            try:
                s_start = float(seg.get("start", 0.0))
                s_end = float(seg.get("end", 0.0))
                if s_end > s_start:
                    # Add slight temporal safety padding (±0.08s) to cover hardsub appearance & disappearance
                    s_pad = max(0.0, s_start - 0.08)
                    e_pad = s_end + 0.08
                    raw_intervals.append((s_pad, e_pad))
            except (ValueError, TypeError):
                continue

        if not raw_intervals:
            return ""

        raw_intervals.sort(key=lambda x: x[0])
        merged = []
        for s, e in raw_intervals:
            if not merged:
                merged.append([s, e])
            else:
                # Seamlessly merge if intervals overlap or gap is negligible (<= 0.20s)
                if s <= merged[-1][1] + 0.20:
                    merged[-1][1] = max(merged[-1][1], e)
                else:
                    merged.append([s, e])

        return "+".join(f"between(t,{s:.3f},{e:.3f})" for s, e in merged)

    def build_inpaint_filter(
        self,
        width: int,
        height: int,
        region: List[float],
        segments: Optional[List[Dict[str, Any]]] = None,
        input_stream: str = "[0:v]",
    ) -> Tuple[Optional[str], str]:
        """
        Return (filtergraph_fragment, output_stream_label) for 1-pass consolidation.
        Returns (None, input_stream) when no visual blur filter is needed (e.g. box_color mode).
        """
        inpaint_engine = str(self.config.get("inpaint", "box_color")).lower()
        inpaint_color = str(self.config.get("inpaint_color", "transparent")).strip()
        is_box_color = (inpaint_engine in ["box_color", "box"]) or (inpaint_color.lower() not in ["transparent", "", "none"])

        if is_box_color:
            # In box_color mode, dynamic rounded boxes with borders are rendered per-dialogue in s09/s11 ASS burning.
            # We avoid drawing a static whole-video drawbox so the video remains clean when there is no speech.
            return None, input_stream

        ymin, xmin, ymax, xmax = region if (region and len(region) == 4) else [0.80, 0.10, 0.92, 0.90]
        rx = int(width * xmin) & ~1
        ry = int(height * ymin) & ~1
        rw = int(width * (xmax - xmin)) & ~1
        rh = int(height * (ymax - ymin)) & ~1

        rx = max(0, min(width - 2, rx))
        ry = max(0, min(height - 2, ry))
        rw = max(2, min(width - rx, rw))
        rh = max(2, min(height - ry, rh))

        _ = safe_int(self.config.get("blur_radius") or self.config.get("inpaint_blur_radius"), 15)
        enable_expr = self._build_enable_expr(segments)
        enable_attr = f":enable='{enable_expr}'" if enable_expr else ""

        # High-speed glassmorphism blur: downscale 4x (clamped >= 2px) -> light blur -> bilinear upscale (15-20x speedup)
        scale_w = max(2, rw // 4)
        scale_h = max(2, rh // 4)
        inpaint_str = (
            f"{input_stream}split[inp_main][inp_to_blur];"
            f"[inp_to_blur]crop={rw}:{rh}:{rx}:{ry},scale={scale_w}:{scale_h},avgblur=4,scale={rw}:{rh}:flags=bilinear[inp_blurred];"
            f"[inp_main][inp_blurred]overlay={rx}:{ry}{enable_attr}[v_inpainted]"
        )
        return inpaint_str, "[v_inpainted]"

    def remove_subtitles(
        self,
        video_path: Path,
        region: List[float],
        output_video: Path,
        segments: Optional[List[Dict[str, Any]]] = None,
        sub_path: Optional[Path] = None,
        watermark_config: Optional[Dict[str, Any]] = None
    ) -> Path:
        data = FFmpegUtils.probe(video_path)
        vstream = next((s for s in data.get("streams", []) if s.get("codec_type") == "video"), None)
        if not vstream:
            raise RuntimeError(f"No video stream found in: {video_path}")

        width = int(vstream.get("width") or 1920)
        height = int(vstream.get("height") or 1080)

        inputs = ["-i", str(video_path)]
        filters = []
        last_stream = "[0:v]"

        inpaint_frag, last_stream = self.build_inpaint_filter(
            width=width,
            height=height,
            region=region,
            segments=segments,
            input_stream=last_stream,
        )
        if inpaint_frag:
            filters.append(inpaint_frag)

        # Subtitle burning (if sub_path provided)
        if sub_path and sub_path.exists() and sub_path.stat().st_size > 0:
            escaped_sub = str(sub_path).replace("\\", "/").replace(":", "\\:").replace("'", "'\\''")
            filters.append(f"{last_stream}subtitles='{escaped_sub}'[v_sub_out]")
            last_stream = "[v_sub_out]"

        # Watermark integration (Single-Pass optimization)
        if watermark_config and watermark_config.get("enabled"):
            last_stream, wm_filters = FFmpegUtils.build_watermark_filters(
                last_stream=last_stream,
                width=width,
                height=height,
                watermark_config=watermark_config,
                inputs=inputs
            )
            filters.extend(wm_filters)

        if not filters:
            # Direct copy when no visual inpaint filter is needed
            shutil.copy(str(video_path), str(output_video))
            return output_video

        raw_bitrate = str(self.config.get("video_bitrate") or "auto").strip()
        bitrate = FFmpegUtils.resolve_smart_video_bitrate(video_path, raw_bitrate, codec="h264")
        hw_encoder = FFmpegUtils.get_hardware_h264_encoder()

        if hw_encoder != "libx264":
            pix_fmt_filter = "nv12" if hw_encoder == "h264_videotoolbox" else "yuv420p"
            filters_hw = list(filters) + [f"{last_stream}format={pix_fmt_filter}[v_final_out]"]
            hw_args = FFmpegUtils.get_h264_encode_args(
                hw_encoder,
                bitrate=bitrate,
                pix_fmt=None if hw_encoder == "h264_videotoolbox" else "yuv420p",
            )
            cmd_hw = [
                "ffmpeg", "-y"
            ] + inputs + [
                "-filter_complex", ";".join(filters_hw),
                "-map", "[v_final_out]",
                *hw_args,
                "-c:a", "copy",
                str(output_video)
            ]

            result = self._run_ffmpeg(cmd_hw, capture_output=True, text=True, cleanup_paths=[output_video])
            if result.returncode == 0 and output_video.exists() and output_video.stat().st_size > 0:
                return output_video

        filters_sw = list(filters) + [f"{last_stream}format=yuv420p[v_final_out]"]
        sw_args = FFmpegUtils.get_h264_encode_args("libx264", bitrate=bitrate, preset="ultrafast", pix_fmt="yuv420p")
        cmd_sw = [
            "ffmpeg", "-y"
        ] + inputs + [
            "-filter_complex", ";".join(filters_sw),
            "-map", "[v_final_out]",
            *sw_args,
            "-c:a", "copy",
            str(output_video)
        ]
        result = self._run_ffmpeg(cmd_sw, capture_output=True, text=True, cleanup_paths=[output_video])
        if result.returncode != 0 or not output_video.exists() or output_video.stat().st_size == 0:
            raise RuntimeError(f"FFmpeg blur inpaint failed: {result.stderr}")

        return output_video
