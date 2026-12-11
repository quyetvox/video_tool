try:
    from engine.paths import ENGINE_DIR as _ENGINE_DIR
except ModuleNotFoundError:
    import sys as _sys
    from pathlib import Path as _P
    _sys.path.insert(0, str(next(p.parent for p in _P(__file__).resolve().parents if p.name == "engine")))
    from engine.paths import ENGINE_DIR as _ENGINE_DIR
import os
import re
import sys
import json
import shutil
import subprocess
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

import engine.shared.process_guardian as process_guardian

_ORIG_SUBPROCESS_RUN = subprocess.run


def ensure_system_path():
    """Ensure Homebrew, Windows portable bin, and common binary directories are in PATH."""
    extra_paths = [
        "/opt/homebrew/bin",
        "/opt/homebrew/sbin",
        "/usr/local/bin",
        "/usr/local/sbin",
        os.path.expanduser("~/.local/bin"),
        str(Path(sys.executable).parent / "bin"),
        str(Path(sys.executable).parent.parent / "bin"),
        str(_ENGINE_DIR.parent / "bin"),
        str(_ENGINE_DIR / "bin"),
    ]
    current = os.environ.get("PATH", "")
    current_parts = current.split(os.pathsep) if current else []
    for p in extra_paths:
        if os.path.exists(p) and p not in current_parts:
            current = f"{p}{os.pathsep}{current}"
    os.environ["PATH"] = current

    # Tự động nạp thư mục sandbox site-packages của người dùng vào sys.path
    local_app = os.environ.get("LOCALAPPDATA") or os.environ.get("USERPROFILE")
    user_base = (Path(local_app) / ".subvideo") if local_app else (Path.home() / ".subvideo")
    user_site = str((user_base / "site-packages").resolve())
    if os.path.exists(user_site) and user_site not in sys.path:
        sys.path.insert(0, user_site)


ensure_system_path()


class FFmpegUtils:
    _hw_encoder_cache: Dict[str, str] = {}

    @staticmethod
    def _run_ffmpeg(
        cmd: List[str],
        *,
        check: bool = False,
        capture_output: bool = True,
        text: bool = False,
        timeout: Optional[int] = None,
        cleanup_paths: Optional[List[Path]] = None,
    ) -> subprocess.CompletedProcess:
        """Run an FFmpeg subprocess via process_guardian.run_cancellable when available."""
        if subprocess.run is _ORIG_SUBPROCESS_RUN:
            run_cancellable = getattr(process_guardian, "run_cancellable", None)
            if callable(run_cancellable):
                return run_cancellable(
                    cmd,
                    check=check,
                    capture_output=capture_output,
                    text=text,
                    timeout=timeout,
                    cleanup_paths=cleanup_paths,
                )
        return subprocess.run(
            cmd,
            check=check,
            capture_output=capture_output,
            text=text,
            timeout=timeout,
        )

    @staticmethod
    def _resolve_fonts_param() -> str:
        """Resolve libass :fontsdir='...' parameter if bundled TTF fonts exist."""
        root_dir = _ENGINE_DIR.parent
        for fonts_dir in (
            root_dir / "resources" / "fonts",
            root_dir / "assets" / "fonts",
            _ENGINE_DIR / "assets" / "fonts",
        ):
            if fonts_dir.exists() and any(fonts_dir.glob("*.ttf")):
                fdir_str = str(fonts_dir).replace("\\", "/").replace(":", "\\:").replace("'", "'\\''")
                return f":fontsdir='{fdir_str}'"
        return ""

    @staticmethod
    def probe(input_file: Path) -> Dict[str, Any]:
        """Run ffprobe on an input video file and return JSON stream metadata."""
        cmd = [
            "ffprobe",
            "-v", "quiet",
            "-print_format", "json",
            "-show_format",
            "-show_streams",
            str(input_file)
        ]
        result = subprocess.run(cmd, capture_output=True, text=True, check=True)
        return json.loads(result.stdout)

    @staticmethod
    def get_audio_duration(audio_file: Path) -> float:
        """Get exact duration in seconds of an audio file using ffprobe."""
        try:
            cmd = [
                "ffprobe", "-v", "error",
                "-show_entries", "format=duration",
                "-of", "default=noprint_wrappers=1:nokey=1",
                str(audio_file)
            ]
            res = subprocess.run(cmd, capture_output=True, text=True, check=True)
            return float(res.stdout.strip())
        except Exception:
            return 1.0

    @staticmethod
    def demux(input_file: Path, video_out: Path, audio_out: Path, sub_out: Optional[Path] = None, duration: Optional[float] = None) -> None:
        """Demux input video into video stream and audio stream (and subtitle track if requested)."""
        dur_args = ["-t", f"{float(duration):.2f}"] if (duration and float(duration) > 0) else []

        # Extract Video
        cmd_v = [
            "ffmpeg", "-y", "-i", str(input_file)
        ] + dur_args + [
            "-an", "-sn", "-c:v", "copy", str(video_out)
        ]
        res_v = FFmpegUtils._run_ffmpeg(cmd_v, capture_output=True, cleanup_paths=[video_out])
        if res_v.returncode != 0 or not video_out.exists() or video_out.stat().st_size == 0:
            cmd_v_fallback = [
                "ffmpeg", "-y", "-i", str(input_file)
            ] + dur_args + [
                "-an", "-sn", "-c:v", "libx264", "-pix_fmt", "yuv420p", "-preset", "ultrafast", str(video_out)
            ]
            FFmpegUtils._run_ffmpeg(cmd_v_fallback, capture_output=True, check=True, cleanup_paths=[video_out])

        # Extract Audio
        cmd_a = [
            "ffmpeg", "-y", "-i", str(input_file)
        ] + dur_args + [
            "-vn", "-sn", "-c:a", "pcm_s16le", str(audio_out)
        ]
        FFmpegUtils._run_ffmpeg(cmd_a, capture_output=True, check=True, cleanup_paths=[audio_out])

        # Extract Subtitles if sub_out specified
        if sub_out:
            cmd_s = [
                "ffmpeg", "-y", "-i", str(input_file)
            ] + dur_args + [
                "-map", "0:s:0", str(sub_out)
            ]
            FFmpegUtils._run_ffmpeg(cmd_s, capture_output=True, check=False)

    DEFAULT_AUDIO_BITRATE = "128k"

    @classmethod
    def get_hardware_video_encoder(cls, codec: str = "h264") -> str:
        """Detect best available H.264 or HEVC encoder based on platform (probed once per process)."""
        norm_codec = "hevc" if (codec or "").lower().strip() in ("hevc", "h265") else "h264"
        platform = sys.platform
        cache_key = f"{platform}:{norm_codec}"
        if platform == "darwin":
            return "hevc_videotoolbox" if norm_codec == "hevc" else "h264_videotoolbox"
        if cache_key in cls._hw_encoder_cache:
            return cls._hw_encoder_cache[cache_key]

        sw_fallback = "libx265" if norm_codec == "hevc" else "libx264"
        nvenc_target = "hevc_nvenc" if norm_codec == "hevc" else "h264_nvenc"
        detected = sw_fallback
        if platform.startswith("win") or platform.startswith("linux"):
            try:
                res = subprocess.run(
                    ["ffmpeg", "-hide_banner", "-encoders"],
                    capture_output=True,
                    text=True,
                    timeout=10,
                )
                if res.returncode == 0 and re.search(rf"\b{nvenc_target}\b", res.stdout or ""):
                    if subprocess.run is _ORIG_SUBPROCESS_RUN:
                        probe_nvenc = subprocess.run(
                            [
                                "ffmpeg", "-hide_banner", "-y",
                                "-f", "lavfi", "-i", "color=c=black:s=64x64:d=0.1",
                                "-frames:v", "1", "-c:v", nvenc_target, "-f", "null", "-",
                            ],
                            capture_output=True,
                            text=True,
                            timeout=10,
                        )
                        if probe_nvenc.returncode == 0:
                            detected = nvenc_target
                    else:
                        detected = nvenc_target
            except Exception:
                detected = sw_fallback

        cls._hw_encoder_cache[cache_key] = detected
        return detected

    @classmethod
    def get_hardware_h264_encoder(cls) -> str:
        """Detect best available H.264 encoder based on platform (probed once per process)."""
        return cls.get_hardware_video_encoder("h264")

    @staticmethod
    def probe_video_stream_info(video_path: Optional[Path]) -> Dict[str, Any]:
        """Extract source video codec name and video bitrate (bps) safely."""
        if not video_path or not Path(video_path).exists():
            return {"codec_name": "", "video_bitrate_bps": 0}
        try:
            probe_info = FFmpegUtils.probe(Path(video_path))
            codec_name = ""
            video_bps = 0
            audio_bps = 0
            for s in probe_info.get("streams", []):
                stype = s.get("codec_type")
                if stype == "video" and not codec_name:
                    codec_name = str(s.get("codec_name") or "").lower().strip()
                    try:
                        video_bps = int(s.get("bit_rate") or 0)
                    except (TypeError, ValueError):
                        video_bps = 0
                elif stype == "audio" and audio_bps == 0:
                    try:
                        audio_bps = int(s.get("bit_rate") or 0)
                    except (TypeError, ValueError):
                        audio_bps = 0

            if video_bps <= 0:
                fmt = probe_info.get("format", {}) or {}
                try:
                    total_bps = int(fmt.get("bit_rate") or 0)
                except (TypeError, ValueError):
                    total_bps = 0
                if total_bps <= 0:
                    try:
                        dur = float(fmt.get("duration") or 0.0)
                        size_bytes = Path(video_path).stat().st_size
                        if dur > 0 and size_bytes > 0:
                            total_bps = int((size_bytes * 8) / dur)
                    except Exception:
                        total_bps = 0
                if total_bps > 0:
                    video_bps = max(100_000, total_bps - (audio_bps or 96_000))

            return {"codec_name": codec_name, "video_bitrate_bps": video_bps}
        except Exception:
            return {"codec_name": "", "video_bitrate_bps": 0}

    @staticmethod
    def resolve_video_codec(video_path: Optional[Path], configured_codec: str = "auto") -> str:
        """Resolve target video codec ('h264' or 'hevc'). 'auto' mirrors HEVC sources to preserve efficiency."""
        raw = str(configured_codec or "auto").lower().strip()
        if raw in ("hevc", "h265", "x265"):
            return "hevc"
        if raw in ("h264", "avc", "avc1", "x264"):
            return "h264"
        info = FFmpegUtils.probe_video_stream_info(video_path)
        if info.get("codec_name") in ("hevc", "h265"):
            return "hevc"
        return "h264"

    @staticmethod
    def resolve_smart_video_bitrate(
        video_path: Optional[Path],
        configured_bitrate: str = "auto",
        codec: str = "h264",
    ) -> str:
        """Resolve effective bitrate string ('crf' or '<N>k'/'<N>M') without inflating low-bitrate sources."""
        raw = str(configured_bitrate or "auto").strip()
        low = raw.lower()
        if low == "crf":
            return "crf"

        norm_codec = "hevc" if (codec or "").lower().strip() in ("hevc", "h265") else "h264"
        if low not in ("auto", "smart", "none", "", "default"):
            if low.endswith("m"):
                try:
                    return f"{int(float(low[:-1]) * 1000)}k"
                except ValueError:
                    return raw
            if low.endswith("k"):
                return low
            if raw.replace(".", "", 1).isdigit():
                val = float(raw)
                return f"{int(val * 1000)}k" if val < 50 else f"{int(val)}k"
            return raw

        info = FFmpegUtils.probe_video_stream_info(video_path)
        src_bps = int(info.get("video_bitrate_bps") or 0)
        if src_bps <= 0:
            return "900k" if norm_codec == "hevc" else "1.5M"

        # Low-bitrate sources (e.g. Douyin HEVC 140-350kbps) get modest headroom for crisp subtitles/inpaint
        if src_bps < 500_000:
            target_bps = max(350_000, min(int(src_bps * 2.2), 750_000))
        else:
            target_bps = max(500_000, min(int(src_bps * 1.15), 6_000_000))

        if norm_codec == "hevc":
            target_bps = max(280_000, int(target_bps * 0.65))

        return f"{max(280, target_bps // 1000)}k"

    @staticmethod
    def get_video_encode_args(
        encoder: str,
        bitrate: str = "1.5M",
        preset: str = "fast",
        pix_fmt: Optional[str] = "yuv420p",
        quality: Optional[int] = None,
    ) -> List[str]:
        """Build clean FFmpeg H.264/HEVC encoding arguments for VideoToolbox, NVENC, or libx264/libx265."""
        is_hevc = "hevc" in encoder or "265" in encoder
        b_low = str(bitrate or "").strip().lower()
        use_quality = b_low in ("crf", "auto", "smart", "none", "", "default") or quality is not None

        if encoder in ("h264_videotoolbox", "hevc_videotoolbox"):
            if use_quality:
                q_val = quality if quality is not None else (62 if is_hevc else 60)
                args = ["-c:v", encoder, "-q:v", str(q_val)]
            else:
                args = ["-c:v", encoder, "-b:v", str(bitrate)]
        elif encoder in ("h264_nvenc", "hevc_nvenc"):
            if use_quality:
                cq_val = quality if quality is not None else (26 if is_hevc else 24)
                args = ["-c:v", encoder, "-preset", preset, "-rc", "vbr", "-cq", str(cq_val)]
            else:
                args = ["-c:v", encoder, "-preset", preset, "-b:v", str(bitrate)]
        else:
            if use_quality:
                crf_val = quality if quality is not None else (26 if is_hevc else 23)
                args = ["-c:v", encoder, "-preset", preset, "-crf", str(crf_val)]
            else:
                args = ["-c:v", encoder, "-preset", preset, "-b:v", str(bitrate)]

        if is_hevc:
            args.extend(["-tag:v", "hvc1"])
        if pix_fmt:
            args.extend(["-pix_fmt", pix_fmt])
        return args

    @staticmethod
    def get_h264_encode_args(
        encoder: str,
        bitrate: str = "1.5M",
        preset: str = "fast",
        pix_fmt: Optional[str] = "yuv420p",
    ) -> List[str]:
        """Backward-compatible wrapper for get_video_encode_args."""
        return FFmpegUtils.get_video_encode_args(
            encoder=encoder,
            bitrate=bitrate,
            preset=preset,
            pix_fmt=pix_fmt,
        )

    @staticmethod
    def trim_video(
        input_file: Path,
        output_file: Path,
        start_sec: Optional[float] = None,
        end_sec: Optional[float] = None,
        accurate: bool = False,
        bitrate: Optional[str] = "auto",
        fps: Optional[float] = None,
    ) -> None:
        """
        Trim video from start_sec to end_sec.
        - If accurate=False: Tries stream copy first (<0.2s). If stream copy fails or snaps incorrectly due to Keyframe GOP, auto-fallbacks to accurate re-encode.
        - If accurate=True: Frame-accurate re-encode using HW acceleration (VideoToolbox/NVENC) with CPU (libx264 ultrafast) fallback.
          Preserves original bitrate/fps by default to prevent video size inflation.
        """
        s_val = float(start_sec) if (start_sec is not None and float(start_sec) > 0) else None
        e_val = float(end_sec) if (end_sec is not None and float(end_sec) > 0) else None
        expected_dur = (e_val - s_val) if (s_val is not None and e_val is not None) else None

        if not accurate and fps is None:
            cmd = ["ffmpeg", "-y"]
            if s_val is not None:
                cmd.extend(["-ss", f"{s_val:.3f}"])
            cmd.extend(["-i", str(input_file)])
            if expected_dur is not None:
                cmd.extend(["-t", f"{expected_dur:.3f}"])
            elif e_val is not None:
                cmd.extend(["-t", f"{e_val:.3f}"])
            cmd.extend(["-c", "copy", "-avoid_negative_ts", "make_zero", str(output_file)])
            res = subprocess.run(cmd, capture_output=True)
            
            # Verify stream copy output quality & duration
            if res.returncode == 0 and output_file.exists() and output_file.stat().st_size > 0:
                if expected_dur is not None:
                    try:
                        probe_out = FFmpegUtils.probe(output_file)
                        out_dur = float(probe_out.get("format", {}).get("duration", 0))
                        # If duration difference is > 0.5s due to Keyframe snapping, stream copy is invalid -> fallback to accurate!
                        if abs(out_dur - expected_dur) > 0.5:
                            accurate = True
                    except Exception:
                        pass
                if not accurate:
                    return

        # Resolve bitrate smartly to avoid inflating small files or passing 'auto' to -b:v
        eff_bitrate = FFmpegUtils.resolve_smart_video_bitrate(input_file, bitrate, codec="h264")

        # Accurate Re-encode (HW Acceleration Tier 1 -> CPU libx264 Tier 2)
        hw_encoder = FFmpegUtils.get_hardware_h264_encoder()
        if hw_encoder != "libx264":
            cmd_hw = ["ffmpeg", "-y"]
            if s_val is not None:
                cmd_hw.extend(["-ss", f"{s_val:.3f}"])
            cmd_hw.extend(["-i", str(input_file)])
            if expected_dur is not None:
                cmd_hw.extend(["-t", f"{expected_dur:.3f}"])
            elif e_val is not None:
                cmd_hw.extend(["-t", f"{e_val:.3f}"])
            cmd_hw.extend(FFmpegUtils.get_h264_encode_args(hw_encoder, bitrate=eff_bitrate, pix_fmt="yuv420p"))
            if fps is not None:
                cmd_hw.extend(["-r", str(fps)])
            cmd_hw.extend([
                "-c:a", "aac", "-b:a", FFmpegUtils.DEFAULT_AUDIO_BITRATE,
                str(output_file)
            ])
            res_hw = FFmpegUtils._run_ffmpeg(cmd_hw, capture_output=True, cleanup_paths=[output_file])
            if res_hw.returncode == 0 and output_file.exists() and output_file.stat().st_size > 0:
                return

        # Tier 2: CPU libx264 ultrafast (Universal fallback for all machines without GPU)
        cmd_sw = ["ffmpeg", "-y"]
        if s_val is not None:
            cmd_sw.extend(["-ss", f"{s_val:.3f}"])
        cmd_sw.extend(["-i", str(input_file)])
        if expected_dur is not None:
            cmd_sw.extend(["-t", f"{expected_dur:.3f}"])
        elif e_val is not None:
            cmd_sw.extend(["-t", f"{e_val:.3f}"])
        cmd_sw.extend(FFmpegUtils.get_h264_encode_args("libx264", bitrate=eff_bitrate, preset="ultrafast", pix_fmt="yuv420p"))
        if fps is not None:
            cmd_sw.extend(["-r", str(fps)])
        cmd_sw.extend([
            "-c:a", "aac", "-b:a", "192k",
            str(output_file)
        ])
        FFmpegUtils._run_ffmpeg(cmd_sw, capture_output=True, check=True, cleanup_paths=[output_file])


    @staticmethod
    def is_valid_video(video_path: Path) -> bool:
        """Return True if video_path exists, is non-empty, and has a readable video stream (valid moov atom)."""
        if not video_path or not video_path.exists() or not video_path.is_file():
            return False
        if video_path.stat().st_size <= 1024:
            return False
        try:
            res = subprocess.run(
                [
                    "ffprobe", "-v", "error",
                    "-select_streams", "v:0",
                    "-show_entries", "stream=codec_type",
                    "-of", "csv=p=0",
                    str(video_path),
                ],
                capture_output=True,
                text=True,
                timeout=15,
            )
            return res.returncode == 0 and "video" in (res.stdout or "")
        except Exception:
            return False

    @staticmethod
    def burn_subtitles(video_in: Path, sub_in: Path, video_out: Path, bitrate: str = "1.5M") -> None:
        """Burn subtitles (SRT/ASS) into video stream using Hardware Acceleration if available."""
        if not sub_in.exists() or sub_in.stat().st_size == 0:
            cmd = ["ffmpeg", "-y", "-i", str(video_in), "-c", "copy", str(video_out)]
            res_copy = FFmpegUtils._run_ffmpeg(cmd, capture_output=True, text=True, cleanup_paths=[video_out])
            if res_copy.returncode != 0 or not video_out.exists() or video_out.stat().st_size == 0:
                err_tail = (res_copy.stderr or "").strip()[-500:]
                raise RuntimeError(f"FFmpeg burn_subtitles (copy) failed (exit {res_copy.returncode}): {err_tail}")
            return

        eff_bitrate = FFmpegUtils.resolve_smart_video_bitrate(video_in, bitrate, codec="h264")
        sub_path_str = str(sub_in).replace("\\", "/").replace(":", "\\:").replace("'", "'\\''")
        fonts_param = FFmpegUtils._resolve_fonts_param()
        hw_encoder = FFmpegUtils.get_hardware_h264_encoder()

        if hw_encoder != "libx264":
            if hw_encoder == "h264_videotoolbox":
                sub_filter_hw = f"subtitles=filename='{sub_path_str}'{fonts_param},format=nv12"
                hw_args = FFmpegUtils.get_h264_encode_args(hw_encoder, bitrate=str(eff_bitrate), pix_fmt=None)
            else:
                sub_filter_hw = f"subtitles=filename='{sub_path_str}'{fonts_param}"
                hw_args = FFmpegUtils.get_h264_encode_args(hw_encoder, bitrate=str(eff_bitrate), pix_fmt="yuv420p")

            cmd_hw = [
                "ffmpeg", "-y", "-i", str(video_in),
                "-vf", sub_filter_hw,
                *hw_args,
                "-c:a", "copy",
                str(video_out)
            ]
            res_hw = FFmpegUtils._run_ffmpeg(cmd_hw, capture_output=True, text=True, cleanup_paths=[video_out])
            if res_hw.returncode == 0 and video_out.exists() and video_out.stat().st_size > 0:
                return

        # Fallback to libx264 ultrafast preset if hardware encoder fails or unavailable
        sub_filter_sw = f"subtitles=filename='{sub_path_str}'{fonts_param}"
        sw_args = FFmpegUtils.get_h264_encode_args("libx264", bitrate=str(eff_bitrate), preset="ultrafast", pix_fmt="yuv420p")
        cmd_sw = [
            "ffmpeg", "-y", "-i", str(video_in),
            "-vf", sub_filter_sw,
            *sw_args,
            "-c:a", "copy",
            str(video_out)
        ]
        res_sw = FFmpegUtils._run_ffmpeg(cmd_sw, capture_output=True, text=True, cleanup_paths=[video_out])
        if res_sw.returncode != 0 or not video_out.exists() or video_out.stat().st_size == 0:
            err_tail = (res_sw.stderr or "").strip()[-500:]
            raise RuntimeError(f"FFmpeg burn_subtitles failed (exit {res_sw.returncode}): {err_tail}")

    @staticmethod
    def mix_audio(
        music_path: Path,
        voice_path: Path,
        output_path: Path,
        ambient_path: Optional[Path] = None,
        effect_path: Optional[Path] = None,
        target_duration: Optional[float] = None,
        music_volume: float = 0.5,
        ambient_volume: float = 0.75,
        voice_volume: float = 1.0,
        orig_voice_path: Optional[Path] = None,
        orig_voice_volume: float = 0.0
    ) -> None:
        """Mix background music + ambient + effects + translated voice + optional original voice using ffmpeg amix with volume control."""
        inputs = []
        filter_parts = []
        count = 0

        if voice_path and voice_path.exists() and voice_path.stat().st_size > 0 and voice_volume > 0.0:
            inputs.extend(["-i", str(voice_path)])
            filter_parts.append(f"[{count}:a]volume={voice_volume:.2f}[v{count}]")
            count += 1

        if music_path and music_path.exists() and music_path.stat().st_size > 0 and music_volume > 0.0:
            inputs.extend(["-i", str(music_path)])
            filter_parts.append(f"[{count}:a]volume={music_volume:.2f}[v{count}]")
            count += 1

        if ambient_path and ambient_path.exists() and ambient_path.stat().st_size > 0 and ambient_volume > 0.0:
            inputs.extend(["-i", str(ambient_path)])
            filter_parts.append(f"[{count}:a]volume={ambient_volume:.2f}[v{count}]")
            count += 1

        if orig_voice_path and orig_voice_path.exists() and orig_voice_path.stat().st_size > 0 and orig_voice_volume > 0.0:
            inputs.extend(["-i", str(orig_voice_path)])
            filter_parts.append(f"[{count}:a]volume={orig_voice_volume:.3f}[v{count}]")
            count += 1

        if effect_path and effect_path.exists() and effect_path.stat().st_size > 0:
            inputs.extend(["-i", str(effect_path)])
            filter_parts.append(f"[{count}:a]volume=1.0[v{count}]")
            count += 1

        if count == 0:
            dur = f"{target_duration:.2f}" if target_duration else "1.00"
            cmd = ["ffmpeg", "-y", "-f", "lavfi", "-i", "anullsrc=r=44100:cl=stereo", "-t", dur, "-c:a", "pcm_s16le", str(output_path)]
            FFmpegUtils._run_ffmpeg(cmd, capture_output=True, check=True, cleanup_paths=[output_path])
            return

        if count == 1:
            cmd = ["ffmpeg", "-y"] + inputs
            v_filter = f"volume={voice_volume:.2f}"
            if target_duration:
                v_filter += f",apad=whole_dur={target_duration:.2f}"
            cmd.extend(["-af", v_filter])
            if target_duration:
                cmd.extend(["-t", f"{target_duration:.2f}"])
            cmd.extend(["-c:a", "pcm_s16le", str(output_path)])
            FFmpegUtils._run_ffmpeg(cmd, capture_output=True, check=True, cleanup_paths=[output_path])
            return

        # Multi-track mixing with volume filters
        amix_inputs = "".join([f"[v{i}]" for i in range(count)])
        amix_filter = f"{amix_inputs}amix=inputs={count}:duration=longest:dropout_transition=2:normalize=0[aout]"
        if target_duration:
            amix_filter += f";[aout]apad=whole_dur={target_duration:.2f}[afinal]"
            final_map = "[afinal]"
        else:
            final_map = "[aout]"

        filter_complex = ";".join(filter_parts) + ";" + amix_filter

        cmd = ["ffmpeg", "-y"] + inputs + ["-filter_complex", filter_complex, "-map", final_map]
        if target_duration:
            cmd.extend(["-t", f"{target_duration:.2f}"])
        cmd.extend(["-c:a", "pcm_s16le", str(output_path)])
        FFmpegUtils._run_ffmpeg(cmd, capture_output=True, check=True, cleanup_paths=[output_path])

    @staticmethod
    def encode_final(video_in: Path, audio_in: Optional[Path], output_file: Path, bitrate: str = "1.5M") -> None:
        """Combine final video stream and audio stream into MP4 container with H.264 & AAC compatible codecs."""
        probe_info = FFmpegUtils.probe(video_in)
        video_codec = None
        for s in probe_info.get("streams", []):
            if s.get("codec_type") == "video":
                video_codec = s.get("codec_name")
                break

        has_audio = bool(audio_in and audio_in.exists() and audio_in.stat().st_size > 0)
        audio_inputs = ["-i", str(audio_in)] if has_audio else []
        audio_map_args = ["-c:a", "aac", "-b:a", FFmpegUtils.DEFAULT_AUDIO_BITRATE, "-map", "0:v:0", "-map", "1:a:0", "-shortest"] if has_audio else ["-map", "0:v:0", "-an"]

        # If already standard h264 or hvc1/hevc, use fast stream copy (completes in ~0.1s)
        if video_codec in ("h264", "avc1", "hevc", "hvc1", "h265"):
            cmd_copy = [
                "ffmpeg", "-y",
                "-i", str(video_in),
                *audio_inputs,
                "-c:v", "copy",
                *audio_map_args,
                str(output_file)
            ]
            res = FFmpegUtils._run_ffmpeg(cmd_copy, capture_output=True, check=False, cleanup_paths=[output_file])
            if res.returncode == 0 and output_file.exists() and output_file.stat().st_size > 0:
                return

        eff_bitrate = FFmpegUtils.resolve_smart_video_bitrate(video_in, bitrate, codec="h264")
        # Otherwise re-encode video to H.264 (HW encoder first, fallback libx264 yuv420p)
        hw_encoder = FFmpegUtils.get_hardware_h264_encoder()
        if hw_encoder != "libx264":
            cmd_hw = [
                "ffmpeg", "-y",
                "-i", str(video_in),
                *audio_inputs,
                *FFmpegUtils.get_h264_encode_args(hw_encoder, bitrate=str(eff_bitrate), pix_fmt="yuv420p"),
                *audio_map_args,
                str(output_file)
            ]
            res_hw = FFmpegUtils._run_ffmpeg(cmd_hw, capture_output=True, check=False, cleanup_paths=[output_file])
            if res_hw.returncode == 0 and output_file.exists() and output_file.stat().st_size > 0:
                return

        cmd_sw = [
            "ffmpeg", "-y",
            "-i", str(video_in),
            *audio_inputs,
            *FFmpegUtils.get_h264_encode_args("libx264", bitrate=str(eff_bitrate), preset="fast", pix_fmt="yuv420p"),
            *audio_map_args,
            str(output_file)
        ]
        FFmpegUtils._run_ffmpeg(cmd_sw, capture_output=True, check=True, cleanup_paths=[output_file])

    @staticmethod
    def fused_render_and_encode(
        clean_video: Path,
        sub_file: Optional[Path],
        audio_file: Optional[Path],
        output_file: Path,
        bitrate: str = "auto",
        inpaint_plan: Optional[Dict[str, Any]] = None,
        watermark_config: Optional[Dict[str, Any]] = None,
        video_width: Optional[int] = None,
        video_height: Optional[int] = None,
        video_codec: str = "auto",
        denoise: bool = False,
        reference_video: Optional[Path] = None,
    ) -> None:
        """Single-pass Fused Render: Combines optional denoise + deferred inpaint + ASS subtitles + watermark + audio mix in 1 encode pass."""
        probe_target = reference_video if (reference_video and Path(reference_video).exists()) else clean_video
        inputs: List[str] = ["-i", str(clean_video)]
        has_audio = bool(audio_file and audio_file.exists() and audio_file.stat().st_size > 0)
        audio_input_idx: Optional[int] = None
        if has_audio:
            audio_input_idx = inputs.count("-i")
            inputs.extend(["-i", str(audio_file)])

        filters: List[str] = []
        last_stream = "[0:v]"

        # Optional light artifact cleanup for heavily compressed low-bitrate sources
        src_info = FFmpegUtils.probe_video_stream_info(probe_target)
        src_bps = int(src_info.get("video_bitrate_bps") or 0)
        is_auto_mode = str(bitrate or "auto").strip().lower() in ("auto", "smart", "crf", "none", "", "default")
        if denoise or (is_auto_mode and 0 < src_bps < 350_000):
            filters.append(f"{last_stream}hqdn3d=1.2:1.2:2.5:2.5[v_denoised]")
            last_stream = "[v_denoised]"

        # Resolve video dimensions only if needed by inpaint or watermark filters
        need_dims = bool(
            (inpaint_plan and inpaint_plan.get("inpaint_needed"))
            or (watermark_config and watermark_config.get("enabled"))
        )
        if need_dims and (not video_width or not video_height):
            if inpaint_plan and inpaint_plan.get("width") and inpaint_plan.get("height"):
                video_width = int(inpaint_plan["width"])
                video_height = int(inpaint_plan["height"])
            else:
                try:
                    probe = FFmpegUtils.probe(clean_video)
                    for s in probe.get("streams", []):
                        if s.get("codec_type") == "video":
                            video_width = int(s.get("width") or 1920)
                            video_height = int(s.get("height") or 1080)
                            break
                except Exception:
                    pass
            video_width = int(video_width or 1920)
            video_height = int(video_height or 1080)

        # 1. Deferred Inpaint filter fragment (if any)
        if inpaint_plan and inpaint_plan.get("inpaint_needed"):
            frag = inpaint_plan.get("filter_fragment")
            frag_out = inpaint_plan.get("out_stream")
            if frag and frag_out:
                filters.append(frag)
                last_stream = frag_out
            else:
                from engine.pipeline.plugins.inpaint.ffmpeg_blur import Plugin as FFmpegBlurPlugin
                inp_cfg = inpaint_plan.get("config") or {}
                inp_plugin = FFmpegBlurPlugin(inp_cfg)
                region = inpaint_plan.get("region") or [0.80, 0.05, 0.95, 0.95]
                segments = inpaint_plan.get("segments")
                frag, new_stream = inp_plugin.build_inpaint_filter(
                    width=int(video_width or 1920),
                    height=int(video_height or 1080),
                    region=region,
                    segments=segments,
                    input_stream=last_stream,
                )
                if frag:
                    filters.append(frag)
                    last_stream = new_stream

        # 2. Subtitle burn-in (ASS/SRT)
        if sub_file and sub_file.exists() and sub_file.stat().st_size > 0:
            sub_path_str = str(sub_file.resolve()).replace("\\", "/").replace(":", "\\:").replace("'", "'\\''")
            fonts_param = FFmpegUtils._resolve_fonts_param()
            filters.append(f"{last_stream}subtitles=filename='{sub_path_str}'{fonts_param}[v_sub_out]")
            last_stream = "[v_sub_out]"

        # 3. Watermark overlay (logo / text + optional blur bg)
        if watermark_config and watermark_config.get("enabled"):
            last_stream, wm_filters = FFmpegUtils.build_watermark_filters(
                last_stream=last_stream,
                width=int(video_width or 1920),
                height=int(video_height or 1080),
                watermark_config=watermark_config,
                inputs=inputs,
            )
            filters.extend(wm_filters)

        # Fast path when no visual filters are active
        if not filters:
            FFmpegUtils.encode_final(clean_video, audio_file, output_file, bitrate=bitrate)
            return

        target_codec = FFmpegUtils.resolve_video_codec(probe_target, video_codec)
        eff_bitrate = FFmpegUtils.resolve_smart_video_bitrate(probe_target, bitrate, codec=target_codec)
        hw_encoder = FFmpegUtils.get_hardware_video_encoder(target_codec)
        sw_encoder = "libx265" if target_codec == "hevc" else "libx264"
        is_vt = hw_encoder in ("h264_videotoolbox", "hevc_videotoolbox")

        audio_args = (
            ["-map", f"{audio_input_idx}:a:0", "-c:a", "aac", "-b:a", FFmpegUtils.DEFAULT_AUDIO_BITRATE, "-shortest"]
            if has_audio and audio_input_idx is not None
            else ["-an"]
        )

        if hw_encoder != sw_encoder:
            pix_fmt_filter = "nv12" if is_vt else "yuv420p"
            filters_hw = list(filters) + [f"{last_stream}format={pix_fmt_filter}[v_final_out]"]
            hw_args = FFmpegUtils.get_video_encode_args(
                hw_encoder,
                bitrate=str(eff_bitrate),
                pix_fmt=None if is_vt else "yuv420p",
            )
            cmd_hw = [
                "ffmpeg", "-y", *inputs,
                "-filter_complex", ";".join(filters_hw),
                "-map", "[v_final_out]",
                *audio_args,
                *hw_args,
                "-movflags", "+faststart",
                str(output_file),
            ]
            res_hw = FFmpegUtils._run_ffmpeg(cmd_hw, capture_output=True, text=True, cleanup_paths=[output_file])
            if res_hw.returncode == 0 and output_file.exists() and output_file.stat().st_size > 0:
                return

        # CPU Fallback (or direct libx264/libx265 path)
        filters_sw = list(filters) + [f"{last_stream}format=yuv420p[v_final_out]"]
        sw_args = FFmpegUtils.get_video_encode_args(
            sw_encoder,
            bitrate=str(eff_bitrate),
            preset="fast" if sw_encoder == "libx265" else "ultrafast",
            pix_fmt="yuv420p",
        )
        cmd_cpu = [
            "ffmpeg", "-y", *inputs,
            "-filter_complex", ";".join(filters_sw),
            "-map", "[v_final_out]",
            *audio_args,
            *sw_args,
            "-movflags", "+faststart",
            str(output_file),
        ]
        res_cpu = FFmpegUtils._run_ffmpeg(cmd_cpu, capture_output=True, text=True, cleanup_paths=[output_file])
        if res_cpu.returncode != 0 or not output_file.exists() or output_file.stat().st_size == 0:
            err_tail = (res_cpu.stderr or "").strip()[-500:]
            raise RuntimeError(f"FFmpeg fused_render_and_encode failed (exit {res_cpu.returncode}): {err_tail}")

    @staticmethod
    def extract_frames(
        video_file: Path,
        output_dir: Path,
        duration: float = 5.0,
        start_time: float = 0.0,
        fps: float = 1.0,
        img_format: str = "png"
    ) -> List[Path]:
        """Extract frames from video for a specified time range into output_dir."""
        output_dir.mkdir(parents=True, exist_ok=True)
        stem = video_file.stem
        out_pattern = output_dir / f"{stem}_frame_%03d.{img_format}"

        cmd = [
            "ffmpeg", "-y",
            "-ss", str(start_time),
            "-i", str(video_file),
            "-t", str(duration)
        ]

        if fps > 0:
            cmd.extend(["-vf", f"fps={fps}"])

        cmd.append(str(out_pattern))

        subprocess.run(cmd, capture_output=True, check=True)
        return sorted(list(output_dir.glob(f"{stem}_frame_*.{img_format}")))

    @staticmethod
    def validate_watermark_config(
        config: Dict[str, Any],
        workspace: Optional[Path] = None
    ) -> Optional[Dict[str, Any]]:
        """
        Validates whether watermark is permitted and actionable based on active configuration.
        Returns a sanitized watermark dictionary if allowed, or None if disallowed/misconfigured.
        """
        wm_cfg = config.get("watermark") if isinstance(config.get("watermark"), dict) else {}

        # 1. Check enabled flag
        raw_enable = config.get("watermark_enable")
        if raw_enable is None:
            raw_enable = wm_cfg.get("enabled")

        if raw_enable is None:
            return None

        if isinstance(raw_enable, bool):
            is_enabled = raw_enable
        elif isinstance(raw_enable, (int, float)):
            is_enabled = bool(raw_enable)
        elif isinstance(raw_enable, str):
            is_enabled = raw_enable.strip().lower() in ("true", "1", "yes", "on")
        else:
            is_enabled = False

        if not is_enabled:
            return None

        # 2. Check opacity (must be strictly > 0.0)
        raw_opacity = config.get("watermark_opacity") if config.get("watermark_opacity") is not None else wm_cfg.get("opacity", 0.8)
        try:
            opacity = float(raw_opacity)
            if opacity <= 0.0:
                return None
        except (ValueError, TypeError):
            opacity = 0.8

        # 3. Check content (valid image file or non-empty text)
        raw_image = str(config.get("watermark_image") or wm_cfg.get("image") or "").strip()
        raw_text = str(config.get("watermark_text") or wm_cfg.get("text") or "").strip()

        valid_img_path: Optional[Path] = None
        if raw_image:
            p = Path(raw_image)
            if p.is_file():
                valid_img_path = p
            elif workspace:
                ws_dir_str = str(config.get("workspace_dir", ""))
                cand_roots = [workspace]
                if ws_dir_str:
                    cand_roots.append(Path(ws_dir_str))
                cand_roots.extend([workspace.parent, workspace.parent.parent])
                for root in cand_roots:
                    cand = root / raw_image
                    if cand.is_file():
                        valid_img_path = cand
                        break

        has_image = valid_img_path is not None and valid_img_path.is_file()
        has_text = len(raw_text) > 0

        # Anti-misconfiguration guard: enabled but no valid image and empty text
        if not has_image and not has_text:
            return None

        # 4. Region & styling
        raw_region = config.get("watermark_region") or wm_cfg.get("region")
        region = raw_region if (raw_region and len(raw_region) == 4) else [0.02, 0.65, 0.08, 0.95]

        raw_blur = config.get("watermark_blur_bg") if config.get("watermark_blur_bg") is not None else wm_cfg.get("blur_bg", True)
        blur_bg = bool(raw_blur)

        font_name = str(config.get("watermark_font_name") or wm_cfg.get("font_name") or "Arial").strip() or "Arial"
        font_color = str(config.get("watermark_font_color") or wm_cfg.get("font_color") or "white").strip() or "white"

        return {
            "enabled": True,
            "image_path": str(valid_img_path) if has_image else "",
            "text": raw_text if not has_image else "",
            "region": region,
            "opacity": opacity,
            "blur_bg": blur_bg,
            "font_name": font_name,
            "font_color": font_color
        }

    @staticmethod
    def build_watermark_filters(
        last_stream: str,
        width: int,
        height: int,
        watermark_config: Dict[str, Any],
        inputs: List[str]
    ) -> Tuple[str, List[str]]:
        """
        Builds filter complex chain and adds extra inputs for watermark (logo/text + optional blur bg).
        Returns (new_last_stream, list_of_filter_strings).
        """
        filters: List[str] = []
        if not watermark_config or not watermark_config.get("enabled"):
            return last_stream, filters

        wm_region = watermark_config.get("region") or [0.02, 0.65, 0.08, 0.95]
        wm_top, wm_left, wm_bottom, wm_right = wm_region if len(wm_region) == 4 else [0.02, 0.65, 0.08, 0.95]

        wx = int(width * wm_left) & ~1
        wy = int(height * wm_top) & ~1
        ww = int(width * (wm_right - wm_left)) & ~1
        wh = int(height * (wm_bottom - wm_top)) & ~1

        wx = max(0, min(width - 2, wx))
        wy = max(0, min(height - 2, wy))
        ww = max(2, min(width - wx, ww))
        wh = max(2, min(height - wy, wh))

        wm_blur_bg = bool(watermark_config.get("blur_bg", True))
        wm_opacity = float(watermark_config.get("opacity", 0.8))
        wm_img_path = watermark_config.get("image_path")
        wm_text = str(watermark_config.get("text") or "").strip()
        wm_font_color = str(watermark_config.get("font_color") or "white").strip() or "white"
        wm_font_name = str(watermark_config.get("font_name") or "Arial").strip() or "Arial"

        # 1. Glassmorphism blur background behind watermark
        if wm_blur_bg:
            wm_blur_filter = (
                f"split[wm_m][wm_tb];"
                f"[wm_tb]crop={ww}:{wh}:{wx}:{wy},scale=iw/4:ih/4,avgblur=3,scale={ww}:{wh}:flags=bilinear[wm_bl];"
                f"[wm_m][wm_bl]overlay={wx}:{wy}"
            )
            filters.append(f"{last_stream}{wm_blur_filter}[v_wm_bg]")
            last_stream = "[v_wm_bg]"

        # 2. Image logo watermark (priority over text)
        if wm_img_path and Path(wm_img_path).is_file():
            img_input_idx = inputs.count("-i")
            inputs.extend(["-i", str(wm_img_path)])

            if wm_left >= 0.5:
                w_right = int(width * wm_right)
                overlay_x = f"{w_right}-overlay_w"
            else:
                overlay_x = f"{wx}"

            logo_filter = (
                f"[{img_input_idx}:v]scale=-2:{wh},format=rgba,"
                f"colorchannelmixer=aa={wm_opacity:.2f}[logo];"
                f"{last_stream}[logo]overlay={overlay_x}:{wy}"
            )
            filters.append(f"{logo_filter}[v_wm_out]")
            last_stream = "[v_wm_out]"
        elif wm_text:
            wm_fontsize = max(12, int(wh * 0.65))
            escaped_text = wm_text.replace(":", "\\:").replace("'", "\\'")

            # Search fonts in resources/fonts and assets/fonts
            root_dir = _ENGINE_DIR.parent
            font_candidates = [
                root_dir / "resources" / "fonts",
                root_dir / "assets" / "fonts",
                _ENGINE_DIR / "assets" / "fonts",
            ]
            font_param = ""
            if wm_font_name:
                matched_ttf = None
                for f_dir in font_candidates:
                    if f_dir.exists():
                        for ttf in f_dir.glob("*.ttf"):
                            if wm_font_name.lower().replace(" ", "") in ttf.stem.lower().replace(" ", "").replace("-", ""):
                                matched_ttf = ttf
                                break
                    if matched_ttf:
                        break
                if matched_ttf:
                    fpath_str = str(matched_ttf).replace("\\", "/").replace(":", "\\:").replace("'", "'\\''")
                    font_param = f":fontfile='{fpath_str}'"
                else:
                    font_param = f":font='{wm_font_name}'"

            pos_x = f"max(8, min(w-text_w-8, {wx}+({ww}-text_w)/2))"
            pos_y = f"max(8, min(h-text_h-8, {wy}+({wh}-text_h)/2))"
            drawtext_str = f"drawtext=text='{escaped_text}'{font_param}:fontcolor={wm_font_color}@{wm_opacity:.2f}:fontsize={wm_fontsize}:x='{pos_x}':y='{pos_y}'"
            filters.append(f"{last_stream}{drawtext_str}[v_wm_out]")
            last_stream = "[v_wm_out]"

        return last_stream, filters

    @staticmethod
    def apply_watermark(
        input_video: Path,
        output_video: Path,
        config: Dict[str, Any],
        width: Optional[int] = None,
        height: Optional[int] = None,
        reference_video: Optional[Path] = None,
    ) -> bool:
        """
        Applies watermark (image logo or text branding + optional glassmorphism blur background)
        to input_video and saves to output_video.
        """
        wm_cfg = FFmpegUtils.validate_watermark_config(config, workspace=input_video.parent)
        if not wm_cfg:
            return False

        if not width or not height:
            try:
                probe = FFmpegUtils.probe(input_video)
                for s in probe.get("streams", []):
                    if s.get("codec_type") == "video":
                        width = int(s.get("width") or 1920)
                        height = int(s.get("height") or 1080)
                        break
            except Exception:
                pass

        width = int(width or 1920)
        height = int(height or 1080)

        inputs = ["-i", str(input_video)]
        last_stream, filters = FFmpegUtils.build_watermark_filters(
            last_stream="[0:v]",
            width=width,
            height=height,
            watermark_config=wm_cfg,
            inputs=inputs
        )
        if not filters:
            return False

        probe_target = reference_video if (reference_video and Path(reference_video).exists()) else input_video
        raw_bitrate = str(config.get("video_bitrate") or "auto").strip()
        raw_codec = str(config.get("video_codec") or "auto").strip()
        target_codec = FFmpegUtils.resolve_video_codec(probe_target, raw_codec)
        eff_bitrate = FFmpegUtils.resolve_smart_video_bitrate(probe_target, raw_bitrate, codec=target_codec)
        hw_encoder = FFmpegUtils.get_hardware_video_encoder(target_codec)
        sw_encoder = "libx265" if target_codec == "hevc" else "libx264"
        is_vt = hw_encoder in ("h264_videotoolbox", "hevc_videotoolbox")

        if hw_encoder != sw_encoder:
            pix_fmt_filter = "nv12" if is_vt else "yuv420p"
            filters_hw = list(filters) + [f"{last_stream}format={pix_fmt_filter}[v_final_out]"]
            hw_args = FFmpegUtils.get_video_encode_args(
                hw_encoder,
                bitrate=eff_bitrate,
                pix_fmt=None if is_vt else "yuv420p",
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

            res = FFmpegUtils._run_ffmpeg(cmd_hw, capture_output=True, text=True, cleanup_paths=[output_video])
            if res.returncode == 0 and output_video.exists() and output_video.stat().st_size > 0:
                return True

        filters_sw = list(filters) + [f"{last_stream}format=yuv420p[v_final_out]"]
        sw_args = FFmpegUtils.get_video_encode_args(
            sw_encoder,
            bitrate=eff_bitrate,
            preset="fast" if sw_encoder == "libx265" else "ultrafast",
            pix_fmt="yuv420p",
        )
        cmd_sw = [
            "ffmpeg", "-y"
        ] + inputs + [
            "-filter_complex", ";".join(filters_sw),
            "-map", "[v_final_out]",
            *sw_args,
            "-c:a", "copy",
            str(output_video)
        ]
        res2 = FFmpegUtils._run_ffmpeg(cmd_sw, capture_output=True, text=True, cleanup_paths=[output_video])
        if res2.returncode != 0 or not output_video.exists() or output_video.stat().st_size == 0:
            raise RuntimeError(f"FFmpeg watermark application failed: {res2.stderr}")

        return True



