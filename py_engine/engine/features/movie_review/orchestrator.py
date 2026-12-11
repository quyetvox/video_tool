#!/usr/bin/env python3
"""
Movie Review Orchestrator — Hệ Thống Tự Động Tạo Video Review Phim
CLI Entrypoint, Action Dispatcher & Backward-Compatible Facade.

All core modules are organized under `py_engine/engine/features/movie_review/`:
- `common`: IPC Emitters, Word Budget & Dynamic Content-Driven Budget Resolvers
- `stream_resolver`: RemoteStreamContext (Zero Full-Video Download, Cloud Subtitles, HTTP Range Seek)
- `subtitles`: Speed-Calibrated Splitter, Rhythmic Cues, ASS Subtitles & Inpaint Filter
- `detectors`: TargetedSceneDetector, Keyframe Extraction & Contact Sheet Grid Builder
- `alignment`: VisualAlignmentEngine (Direct Anchor, Plot Hierarchy, Chronological Flow Guard & Zero-Duplicate Law)
- `generators`: NarrativeBlueprintGenerator & GoldenScriptGenerator
- `assembler`: VoiceoverSynthesizer & MovieReviewAssembler
"""

try:
    from engine.paths import ENGINE_DIR as _ENGINE_DIR
except ModuleNotFoundError:
    import sys as _sys
    from pathlib import Path as _P
    _sys.path.insert(0, str(next(p.parent for p in _P(__file__).resolve().parents if p.name == "engine")))
    from engine.paths import ENGINE_DIR as _ENGINE_DIR
import argparse
import json
import os
import sys
from pathlib import Path
from typing import Any, Dict, List, Optional

ROOT_DIR = _ENGINE_DIR.parent.resolve()
ENGINE_DIR = _ENGINE_DIR.resolve()
sys.path.insert(0, str(ENGINE_DIR))
sys.path.insert(0, str(ROOT_DIR))

from engine.shared.ffmpeg_utils import FFmpegUtils, ensure_system_path
ensure_system_path()
from engine.shared.movie_review_tts import MovieReviewTTS, normalize_vietnamese_text

# Re-export all symbols from the modular movie_review package for 100% backward compatibility
from engine.features.movie_review import (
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
    RemoteStreamContext,
    is_remote_url,
    is_youtube_url,
    split_long_segments_by_speed,
    wrap_subtitle_text,
    split_subtitle_into_rhythmic_cues,
    _color_to_ass,
    generate_review_ass_subtitles,
    build_inpaint_filter,
    TargetedSceneDetector,
    VisualAlignmentEngine,
    NarrativeBlueprintGenerator,
    GoldenScriptGenerator,
    VoiceoverSynthesizer,
    MovieReviewAssembler,
)
from engine.features.movie_review.series import (
    load_series_manifest,
    episode_workspace,
    episode_role,
    series_min_importance,
    build_episode_acts_config,
    build_series_signature,
    build_series_context_prompt,
    prepare_episode_blueprint,
    merge_episode_scripts,
    merge_episode_blueprints,
    merge_episode_scenes,
    resolve_episode_source,
)


class MovieReviewOrchestrator:
    """Bộ điều phối toàn diện cho quy trình Movie Review (Local File & Zero-Download Remote Stream)."""

    def __init__(self, workspace_root: Path, emit_events: bool = True):
        self.workspace_root = safe_ensure_dir(workspace_root, fallback_subdir="movie_review")
        self.emit_events = emit_events

    def _transcribe_audio_to_transcript(self, audio_path: Path) -> Optional[str]:
        """
        Tự động nhận diện giọng nói (ASR) từ audio của phim để tạo transcript kèm [start - end],
        làm nguồn sự thật giúp AI nắm 100% nội dung thực tế và khớp cảnh chuẩn xác.
        """
        try:
            from engine.core.plugin_loader import PluginLoader
            from engine.shared.repetition_cleaner import RepetitionCleaner
            import sys

            engine_name = "mlx_whisper" if sys.platform == "darwin" else "whisper"
            config = {
                "asr": engine_name,
                "asr_model": "tiny",
                "model": "tiny",
            }
            emit_log("info", f"🎙️ Đang khởi động ASR ({engine_name}) để phân tích lời thoại thực tế từ audio phim...")
            asr_plugin = PluginLoader.load_plugin("asr", engine_name, config)
            raw_segments = asr_plugin.transcribe(audio_path)
            if not raw_segments:
                return None

            cleaned = RepetitionCleaner.clean_segments(raw_segments)
            lines = []
            for seg in cleaned:
                s = float(seg.get("start", 0.0))
                e = float(seg.get("end", s + 1.0))
                txt = seg.get("text", "").strip()
                if txt:
                    lines.append(f"[{s:.1f}s - {e:.1f}s] {txt}")

            emit_log("info", f"🎙️ Hoàn tất ASR audio: {len(lines)} câu thoại kèm mốc thời gian.")
            return "\n".join(lines) if lines else None
        except Exception as e:
            emit_log("warning", f"Không thể trích xuất transcript qua ASR ({e}). Sẽ tiếp tục với Blueprint toàn cục.")
            return None

    def run_stage1_blueprint(
        self,
        video_path: Path | str,
        genre: str = "linear_action",
        target_duration_sec: Optional[int] = None,
        speed_factor: float = 1.45,
        api_key: Optional[str] = None,
        model_name: Optional[str] = None,
        target_lang: str = "vi",
        review_style: str = "story_review",
        custom_prompt: Optional[str] = None,
        config_path: Optional[Path] = None,
        stream_ctx: Optional[RemoteStreamContext] = None,
    ) -> Dict[str, Any]:
        """Chạy Stage 1: Trích xuất Transcript Cloud / Audio nhẹ và lập dàn ý trọng tâm Chính/Phụ."""
        if stream_ctx is not None:
            video_dur = float(stream_ctx.duration or 3600.0)
        else:
            probe = FFmpegUtils.probe(Path(str(video_path)))
            video_dur = float(probe.get("format", {}).get("duration", 3600.0))

        local_vp = Path(str(video_path)) if not is_remote_url(video_path) else None
        gen = NarrativeBlueprintGenerator(
            api_key=api_key,
            model_name=model_name,
            workspace=self.workspace_root,
            video_path=local_vp,
            config_path=config_path
        )

        # Ưu tiên 1: Nếu là link mạng, thử trích xuất phụ đề Cloud (YouTube/Bilibili) tức thì trong 1-2s!
        cloud_transcript: Optional[str] = None
        if stream_ctx is not None:
            cloud_transcript = stream_ctx.extract_cloud_transcript()

        # Kiểm tra file cloud_transcript.txt đã lưu trước đó trong workspace
        if not cloud_transcript or len(cloud_transcript.strip()) < 200:
            tr_file = self.workspace_root / "cloud_transcript.txt"
            if tr_file.is_file() and tr_file.stat().st_size > 200:
                cloud_transcript = tr_file.read_text(encoding="utf-8")

        audio_preview: Optional[Path] = self.workspace_root / "audio_low.mp3"
        if cloud_transcript and len(cloud_transcript.strip()) > 200:
            # Có sẵn phụ đề Cloud / transcript -> không cần trích xuất lại
            pass
        else:
            gen.extract_audio_preview(video_path, audio_preview, stream_ctx=stream_ctx)
            # Tự động chạy ASR để có transcript thực tế từ audio_preview
            if audio_preview and audio_preview.is_file() and audio_preview.stat().st_size > 10000:
                cloud_transcript = self._transcribe_audio_to_transcript(audio_preview)
                if cloud_transcript:
                    (self.workspace_root / "cloud_transcript.txt").write_text(cloud_transcript, encoding="utf-8")

        # Xác định movie_title tốt nhất từ stream_ctx, video_path hoặc stream_context.json
        movie_title: Optional[str] = None
        if stream_ctx is not None and stream_ctx.title:
            movie_title = stream_ctx.title
        elif not is_remote_url(video_path):
            movie_title = Path(str(video_path)).stem
        elif (self.workspace_root / "stream_context.json").exists():
            try:
                sc_data = json.loads((self.workspace_root / "stream_context.json").read_text(encoding="utf-8"))
                movie_title = sc_data.get("title")
            except Exception:
                pass
        if not movie_title and self.workspace_root:
            movie_title = self.workspace_root.name.replace("_", " ")

        blueprint = gen.generate_blueprint(
            audio_path=audio_preview,
            genre=genre,
            target_duration_sec=target_duration_sec,
            speed_factor=speed_factor,
            video_duration_sec=video_dur,
            target_lang=target_lang,
            review_style=review_style,
            custom_prompt=custom_prompt,
            cloud_transcript=cloud_transcript,
            movie_title=movie_title,
        )
        if movie_title and not blueprint.get("movie_title"):
            blueprint["movie_title"] = movie_title

        blueprint_file = self.workspace_root / "blueprint.json"
        blueprint_file.write_text(json.dumps(blueprint, indent=2, ensure_ascii=False))
        if self.emit_events:
            emit_json({"type": "blueprint_ready", "data": blueprint})
        return blueprint

    def run_stage2_scenes_and_script(
        self,
        video_path: Path | str,
        blueprint: Dict[str, Any],
        api_key: Optional[str] = None,
        model_name: Optional[str] = None,
        target_lang: str = "vi",
        audio_path: Optional[Path] = None,
        review_style: str = "story_review",
        skip_scene_detect: bool = False,
        acts_config: Optional[Dict[str, Any]] = None,
        custom_prompt: Optional[str] = None,
        config_path: Optional[Path] = None,
        stream_ctx: Optional[RemoteStreamContext] = None,
        num_workers: Optional[int] = None,
    ) -> Dict[str, Any]:
        """Chạy Stage 2: Quét cảnh trọng tâm (bỏ filler), tạo Contact Sheet và sinh kịch bản khớp 1:1."""
        keyframes_dir = self.workspace_root / "keyframes"
        scenes_file = self.workspace_root / "scenes_meta.json"
        local_vp = Path(str(video_path)) if not is_remote_url(video_path) else None
        eff_workers = resolve_num_workers(
            provided_workers=num_workers,
            workspace=self.workspace_root,
            video_path=local_vp,
            config_path=config_path,
        )

        if skip_scene_detect and scenes_file.is_file():
            emit_log("info", f"Tái sử dụng danh sách cảnh có sẵn từ: {scenes_file.name}")
            scenes = json.loads(scenes_file.read_text())
        else:
            ranges = blueprint.get("blueprint_ranges", [])
            target_dur = int(blueprint.get("target_duration_sec", 360))
            target_shots = max(80, int(target_dur // 3.5))

            det_kw: Dict[str, Any] = {}
            if num_workers is not None or eff_workers != 4:
                det_kw["num_workers"] = eff_workers
            scenes = TargetedSceneDetector.detect_scenes_for_ranges(
                video_path=video_path,
                ranges=ranges,
                output_dir=keyframes_dir,
                max_total_scenes=max(450, target_shots * 2),
                target_shots=target_shots,
                stream_ctx=stream_ctx,
                **det_kw,
            )
            scenes_file.write_text(json.dumps(scenes, indent=2, ensure_ascii=False))

        # Tự động tìm kiếm cloud_transcript hoặc file audio của phim
        cloud_transcript: Optional[str] = None
        tr_file = self.workspace_root / "cloud_transcript.txt"
        if tr_file.is_file() and tr_file.stat().st_size > 200:
            cloud_transcript = tr_file.read_text(encoding="utf-8")

        if not audio_path:
            for cand_name in ["audio_low.mp3", "audio_preview.mp3", "audio.mp3", "audio_stream.wav"]:
                cand_path = self.workspace_root / cand_name
                if cand_path.is_file():
                    audio_path = cand_path
                    break

        local_vp = Path(str(video_path)) if not is_remote_url(video_path) else None
        gen = GoldenScriptGenerator(
            api_key=api_key,
            model_name=model_name,
            workspace=self.workspace_root,
            video_path=local_vp,
            config_path=config_path
        )
        script_data = gen.generate_montage_script(
            scenes=scenes,
            blueprint=blueprint,
            keyframes_dir=keyframes_dir,
            target_lang=target_lang,
            audio_path=audio_path,
            review_style=review_style,
            acts_config=acts_config,
            custom_prompt=custom_prompt,
            cloud_transcript=cloud_transcript,
        )

        script_file = self.workspace_root / "review_script.json"
        script_file.write_text(json.dumps(script_data, indent=2, ensure_ascii=False))

        # Sinh file metadata.json chuẩn SEO cho Movie Review
        items = script_data.get("script", [])
        movie_title = (
            blueprint.get("movie_title")
            or (stream_ctx.title if stream_ctx else None)
            or Path(str(video_path)).stem
        )
        first_texts = [seg.get("voiceover_text", "") for seg in items[:3] if seg.get("voiceover_text")]
        desc = " ".join(first_texts) if first_texts else blueprint.get("summary", "")
        if not desc:
            desc = f"Video review tóm tắt nội dung phim {movie_title} kịch tính và hấp dẫn."
        genre_tag = blueprint.get("genre", "reviewphim")

        meta_dict = {
            "title": f"Tóm Tắt Phim: {movie_title} | Cú Twist Nghẹt Thở",
            "description": desc,
            "hashtags": ["#reviewphim", "#tomtatphim", "#phimhay", f"#{genre_tag}", "#cinema"]
        }
        meta_file = self.workspace_root / "metadata.json"
        meta_file.write_text(json.dumps(meta_dict, indent=2, ensure_ascii=False), encoding="utf-8")

        if self.emit_events:
            emit_json({"type": "script_ready", "data": script_data, "metadata": meta_dict})
        return script_data

    def run_stage3_and_4_render(
        self,
        video_path: Path | str,
        script_data: Dict[str, Any],
        output_mp4: Path,
        voice: str = "ban_mai",
        speed_factor: float = 1.15,
        aspect_ratio: str = "16:9",
        tts_volume: float = 1.0,
        original_audio_volume: float = 0.15,
        bgm_volume: float = 0.20,
        burn_subtitles: bool = True,
        enable_inpaint: bool = True,
        flip_horizontal: bool = False,
        crop_zoom: bool = False,
        mute_movie_audio: bool = False,
        from_step: Optional[str] = None,
        config_path: Optional[Path] = None,
        stream_ctx: Optional[RemoteStreamContext] = None,
        sources: Optional[Dict[int, Dict[str, Any]]] = None,
        num_workers: Optional[int] = None,
    ) -> Path:
        """Chạy Stage 3 & 4: Sinh TTS song song trên Cloud và cắt ghép đoạn phim hoàn chỉnh."""
        audio_dir = self.workspace_root / "audio_segments"
        items = script_data.get("script", [])
        items = split_long_segments_by_speed(items, speed_factor=speed_factor)
        script_data["script"] = items
        local_vp = Path(str(video_path)) if not is_remote_url(video_path) else None
        eff_workers = resolve_num_workers(
            provided_workers=num_workers,
            workspace=self.workspace_root,
            video_path=local_vp,
            config_path=config_path,
        )

        skip_tts = from_step in ["mr05_assembly", "mr06_subtitle", "mr07_encode"]
        if skip_tts:
            emit_log("info", "Bỏ qua sinh TTS, tái sử dụng các file audio đã có...")
            emit_progress(0.30, "Đã sẵn sàng giọng đọc, bắt đầu ghép cảnh...")
            for idx, seg in enumerate(items):
                seg_id = seg.get("id", idx + 1)
                cand_voice = f"voice_{seg_id:03d}.mp3"
                cand_tts = f"tts_{seg_id:03d}.mp3"
                default_af = cand_voice if (audio_dir / cand_voice).is_file() else cand_tts
                audio_file = seg.get("audio_file") or default_af
                seg["audio_file"] = audio_file
                af_path = audio_dir / audio_file
                if af_path.is_file() and not seg.get("audio_duration"):
                    try:
                        p_info = FFmpegUtils.probe(af_path)
                        seg["audio_duration"] = float(p_info.get("format", {}).get("duration", 4.0))
                    except Exception:
                        seg["audio_duration"] = 4.0
            updated_items = items
        else:
            tts_kw: Dict[str, Any] = {}
            if num_workers is not None:
                tts_kw["max_concurrency"] = eff_workers
            updated_items = VoiceoverSynthesizer.synthesize_script(
                script_items=items,
                output_dir=audio_dir,
                voice=voice,
                speed_factor=speed_factor,
                start_progress=0.0,
                end_progress=0.30,
                **tts_kw,
            )
        script_data["script"] = updated_items

        # Lưu lại script có thời lượng audio thực tế
        (self.workspace_root / "review_script_synced.json").write_text(
            json.dumps(script_data, indent=2, ensure_ascii=False)
        )

        render_kw: Dict[str, Any] = {}
        if num_workers is not None:
            render_kw["num_workers"] = eff_workers
        # Dựng video (hỗ trợ cả Local File lẫn Surgical Stream Trim từ stream_ctx)
        return MovieReviewAssembler.render_full_review(
            video_path=video_path,
            script_data=script_data,
            workspace_dir=self.workspace_root,
            output_mp4=output_mp4,
            aspect_ratio=aspect_ratio,
            tts_volume=tts_volume,
            original_audio_volume=original_audio_volume,
            bgm_volume=bgm_volume,
            burn_subtitles=burn_subtitles,
            enable_inpaint=enable_inpaint,
            flip_horizontal=flip_horizontal,
            crop_zoom=crop_zoom,
            mute_movie_audio=mute_movie_audio,
            from_step=from_step,
            config_path=config_path,
            stream_ctx=stream_ctx,
            sources=sources,
            **render_kw,
        )

    # ─── PHIM BỘ NHIỀU TẬP (Series Review) ───────────────────────────────────

    def run_series_analyze(
        self,
        episodes: List[str],
        series_name: str,
        genre: str = "linear_action",
        speed_factor: float = 1.45,
        api_key: Optional[str] = None,
        model_name: Optional[str] = None,
        target_lang: str = "vi",
        review_style: str = "story_review",
        custom_prompt: Optional[str] = None,
        acts_config: Optional[Dict[str, Any]] = None,
        config_path: Optional[Path] = None,
        from_step: Optional[str] = None,
        num_workers: Optional[int] = None,
    ) -> Dict[str, Any]:
        """
        Phân tích phim bộ: mỗi tập chạy đúng pipeline 1 tập (Blueprint → Quét cảnh → Kịch bản) trong `epNN/`
        với cache riêng; sau đó nối thành 1 kịch bản review duy nhất (tập đầu: Hook, tập cuối: Review + Outro).
        """
        total = len(episodes)
        if total == 0:
            raise ValueError("Phim bộ chưa có tập nào.")
        series_name = series_name or self.workspace_root.name
        force_bp = from_step == "mr01_blueprint"
        force_scenes = from_step in ("mr01_blueprint", "mr02_scene_detect")
        force_script = force_scenes or from_step == "mr03_script_gen"

        # Giai đoạn 1: Blueprint từng tập (cache theo nguồn + tham số)
        sub_orchs: List[MovieReviewOrchestrator] = []
        sources: List[Any] = []
        blueprints: List[Dict[str, Any]] = []
        bp_sigs: List[str] = []
        for i, raw in enumerate(episodes, start=1):
            emit_progress((i - 1) / total * 0.4, f"Phân tích cốt truyện tập {i}/{total}...")
            ws = episode_workspace(self.workspace_root, i)
            sub = MovieReviewOrchestrator(ws, emit_events=False)
            video_path, stream_ctx = resolve_episode_source(raw, sub.workspace_root)
            has_src = stream_ctx is not None or (isinstance(video_path, Path) and video_path.exists())
            if not has_src:
                raise FileNotFoundError(f"Không tìm thấy nguồn video của tập {i}: {raw}")

            bp_sig = build_series_signature(raw, genre, review_style, custom_prompt, target_lang, speed_factor)
            bp_file = sub.workspace_root / "blueprint.json"
            cached_bp: Optional[Dict[str, Any]] = None
            if bp_file.is_file() and not force_bp:
                try:
                    cand = json.loads(bp_file.read_text(encoding="utf-8"))
                    if cand.get("_series_sig") == bp_sig:
                        cached_bp = cand
                except Exception:
                    cached_bp = None
            if cached_bp is not None:
                emit_log("info", f"Tập {i}/{total}: tái sử dụng Blueprint đã có.")
                bp = cached_bp
            else:
                emit_log("info", f"Tập {i}/{total}: phân tích phim ({Path(str(video_path)).name if not stream_ctx else stream_ctx.title})...")
                bp = sub.run_stage1_blueprint(
                    video_path=video_path,
                    genre=genre,
                    target_duration_sec=None,
                    speed_factor=speed_factor,
                    api_key=api_key,
                    model_name=model_name,
                    target_lang=target_lang,
                    review_style=review_style,
                    custom_prompt=custom_prompt,
                    config_path=config_path,
                    stream_ctx=stream_ctx,
                )
                bp["_series_sig"] = bp_sig
                bp_file.write_text(json.dumps(bp, indent=2, ensure_ascii=False), encoding="utf-8")
            sub_orchs.append(sub)
            sources.append((video_path, stream_ctx))
            blueprints.append(bp)
            bp_sigs.append(bp_sig)

        series_summary = " ".join(
            f"[Tập {i}] {_short(bp.get('summary', ''))}" for i, bp in enumerate(blueprints, start=1)
        )
        summaries = [bp.get("summary", "") for bp in blueprints]

        # Giai đoạn 2: Quét cảnh + kịch bản từng tập theo vai trò (đầu/giữa/cuối)
        episode_scripts: List[Any] = []
        episode_scenes: List[Any] = []
        prepared_bps: List[Any] = []
        for i, (sub, (video_path, stream_ctx), bp, bp_sig) in enumerate(
            zip(sub_orchs, sources, blueprints, bp_sigs), start=1
        ):
            emit_progress(0.4 + (i - 1) / total * 0.55, f"Quét cảnh & viết kịch bản tập {i}/{total}...")
            role = episode_role(i, total)
            ep_acts = build_episode_acts_config(role, acts_config)
            prepared = prepare_episode_blueprint(
                bp, i, total, series_name, series_summary, speed_factor, review_style, ep_acts
            )
            prepared_bps.append((i, prepared))
            ctx_prompt = build_series_context_prompt(i, total, summaries, custom_prompt)
            script_sig = build_series_signature(
                bp_sig, role, ep_acts, series_min_importance(total), total, series_summary, ctx_prompt
            )
            script_file = sub.workspace_root / "review_script.json"
            scenes_file = sub.workspace_root / "scenes_meta.json"
            meta_file = sub.workspace_root / "series_meta.json"
            meta: Dict[str, Any] = {}
            if meta_file.is_file():
                try:
                    meta = json.loads(meta_file.read_text(encoding="utf-8"))
                except Exception:
                    meta = {}

            scene_sig = build_series_signature(bp_sig, series_min_importance(total))
            reuse_scenes = scenes_file.is_file() and not force_scenes and (
                from_step == "mr03_script_gen" or meta.get("scene_sig") == scene_sig
            )
            if script_file.is_file() and not force_script and meta.get("script_sig") == script_sig:
                emit_log("info", f"Tập {i}/{total}: tái sử dụng kịch bản đã có.")
                script_data = json.loads(script_file.read_text(encoding="utf-8"))
            else:
                s2_kw: Dict[str, Any] = {}
                if num_workers is not None:
                    s2_kw["num_workers"] = num_workers
                script_data = sub.run_stage2_scenes_and_script(
                    video_path=video_path,
                    blueprint=prepared,
                    api_key=api_key,
                    model_name=model_name,
                    target_lang=target_lang,
                    review_style=review_style,
                    skip_scene_detect=reuse_scenes,
                    acts_config=ep_acts,
                    custom_prompt=ctx_prompt,
                    config_path=config_path,
                    stream_ctx=stream_ctx,
                    **s2_kw,
                )
                meta.update({"scene_sig": scene_sig, "script_sig": script_sig, "role": role})
                meta_file.write_text(json.dumps(meta, indent=2, ensure_ascii=False), encoding="utf-8")

            ep_sc_list: List[Dict[str, Any]] = []
            if scenes_file.is_file():
                try:
                    raw_sc = json.loads(scenes_file.read_text(encoding="utf-8"))
                    if isinstance(raw_sc, list):
                        ep_sc_list = raw_sc
                except Exception:
                    ep_sc_list = []
            episode_scenes.append((i, ep_sc_list))
            episode_scripts.append((i, total, script_data))

        # Giai đoạn 3: Nối thành 1 kịch bản review duy nhất & ghi đầy đủ artifact ở gốc series
        merged = merge_episode_scripts(episode_scripts, series_name)
        (self.workspace_root / "review_script.json").write_text(
            json.dumps(merged, indent=2, ensure_ascii=False), encoding="utf-8"
        )
        merged_scenes = merge_episode_scenes(episode_scenes)
        (self.workspace_root / "scenes_meta.json").write_text(
            json.dumps(merged_scenes, indent=2, ensure_ascii=False), encoding="utf-8"
        )
        series_bp = merge_episode_blueprints(series_name, prepared_bps)
        series_bp["target_duration_sec"] = merged["target_duration_sec"]
        (self.workspace_root / "blueprint.json").write_text(
            json.dumps(series_bp, indent=2, ensure_ascii=False), encoding="utf-8"
        )

        first_texts = [seg.get("voiceover_text", "") for seg in merged["script"][:3] if seg.get("voiceover_text")]
        meta_dict = {
            "title": f"Tóm Tắt Phim Bộ: {series_name} ({total} Tập) | Full Cốt Truyện",
            "description": " ".join(first_texts) or series_bp.get("summary", ""),
            "hashtags": ["#reviewphim", "#tomtatphim", "#phimbo", "#phimhay", "#cinema"],
        }
        (self.workspace_root / "metadata.json").write_text(
            json.dumps(meta_dict, indent=2, ensure_ascii=False), encoding="utf-8"
        )
        emit_progress(1.0, f"Hoàn tất kịch bản review {total} tập.")
        emit_json({"type": "script_ready", "data": merged, "metadata": meta_dict})
        return merged

    def run_series_render(
        self,
        episodes: List[str],
        script_data: Dict[str, Any],
        output_mp4: Path,
        voice: str = "ban_mai",
        speed_factor: float = 1.15,
        aspect_ratio: str = "16:9",
        tts_volume: float = 1.0,
        original_audio_volume: float = 0.15,
        bgm_volume: float = 0.20,
        burn_subtitles: bool = True,
        enable_inpaint: bool = True,
        flip_horizontal: bool = False,
        crop_zoom: bool = False,
        mute_movie_audio: bool = False,
        from_step: Optional[str] = None,
        config_path: Optional[Path] = None,
        num_workers: Optional[int] = None,
    ) -> Path:
        """Dựng video review phim bộ: TTS 1 giọng cho toàn bộ kịch bản, mỗi cảnh cắt từ đúng nguồn của tập."""
        resolved: Dict[int, Dict[str, Any]] = {}
        for i, raw in enumerate(episodes, start=1):
            ws = safe_ensure_dir(episode_workspace(self.workspace_root, i), fallback_subdir="movie_review")
            video_path, stream_ctx = resolve_episode_source(raw, ws)
            has_src = stream_ctx is not None or (isinstance(video_path, Path) and video_path.exists())
            if not has_src:
                raise FileNotFoundError(f"Không tìm thấy nguồn video của tập {i}: {raw}")
            resolved[i] = {"video_path": video_path, "stream_ctx": stream_ctx}

        first_vp = resolved[1]["video_path"]
        s3_kw: Dict[str, Any] = {}
        if num_workers is not None:
            s3_kw["num_workers"] = num_workers
        # Dùng lại toàn bộ logic Stage 3 & 4 của review 1 tập; chỉ khác nguồn video theo từng tập
        return self.run_stage3_and_4_render(
            video_path=first_vp,
            script_data=script_data,
            output_mp4=output_mp4,
            voice=voice,
            speed_factor=speed_factor,
            aspect_ratio=aspect_ratio,
            tts_volume=tts_volume,
            original_audio_volume=original_audio_volume,
            bgm_volume=bgm_volume,
            burn_subtitles=burn_subtitles,
            enable_inpaint=enable_inpaint,
            flip_horizontal=flip_horizontal,
            crop_zoom=crop_zoom,
            mute_movie_audio=mute_movie_audio,
            from_step=from_step,
            config_path=config_path,
            stream_ctx=resolved[1]["stream_ctx"],
            sources=resolved,
            **s3_kw,
        )


def _short(text: str, limit: int = 600) -> str:
    text = (text or "").strip()
    return text if len(text) <= limit else text[:limit].rstrip() + "…"


def _slugify_name(raw: str, default: str = "movie_review") -> str:
    import hashlib
    import re
    s = (raw or "").strip()
    if not s:
        return default
    if is_remote_url(s):
        digest = hashlib.md5(s.encode("utf-8")).hexdigest()[:10]
        return f"stream_{digest}"
    stem = Path(s).stem or s
    cleaned = re.sub(r"[^\w\-.]+", "_", stem).strip("_")
    return cleaned or default


def _resolve_project_dir(project_arg: str) -> Path:
    cand = Path(project_arg).expanduser()
    if cand.is_dir():
        return cand.resolve()
    res_cand = (ROOT_DIR / "resources" / project_arg).resolve()
    if res_cand.is_dir():
        return res_cand
    return cand.resolve() if ("/" in project_arg or "\\" in project_arg) else res_cand


CLI_EPILOG = """
Ví dụ sử dụng CLI (Phim lẻ & Phim bộ):
  1. Phim lẻ từ file local (tự động đọc cấu hình từ resources/film-robot/config.yaml):
     ./.venv/bin/python py_engine/movie_review_orchestrator.py \\
       --project film-robot \\
       --video resources/film-robot/src/movie.mp4

  2. Phim lẻ từ link trực tuyến (Zero-Download Stream, khung dọc 9:16, 8 workers):
     ./.venv/bin/python py_engine/movie_review_orchestrator.py \\
       --project film-robot \\
       --video-url "https://www.youtube.com/watch?v=..." \\
       --ratio 9:16 --num-workers 8 --translator-type ollama

  3. Phim bộ nhiều tập truyền trực tiếp danh sách tập (--episodes):
     ./.venv/bin/python py_engine/movie_review_orchestrator.py \\
       --project film-robot \\
       --series-name "Hội Pháp Sư" \\
       --episodes tap01.mp4 tap02.mp4 tap03.mp4 \\
       --num-workers 6 --ratio 16:9

  4. Phim bộ quét toàn bộ thư mục tập phim (--series-dir):
     ./.venv/bin/python py_engine/movie_review_orchestrator.py \\
       --project film-robot \\
       --series-dir /path/to/episodes_folder \\
       --series-name "Trọn Bộ Phần 1"

  5. Phim bộ dùng file manifest JSON (--series-manifest) và chạy tách 2 bước (analyze -> render):
     ./.venv/bin/python py_engine/movie_review_orchestrator.py \\
       --action analyze --project film-robot --series-manifest series.json
     ./.venv/bin/python py_engine/movie_review_orchestrator.py \\
       --action render  --project film-robot --series-manifest series.json --from-step mr06_subtitle
"""


def build_arg_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Sub-Video AI Movie Review Orchestrator (Phim lẻ & Phim bộ nhiều tập)",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog=CLI_EPILOG,
    )

    # 1. Chế độ thực thi
    g_mode = parser.add_argument_group("1. Chế độ thực thi (Action & Resume)")
    g_mode.add_argument(
        "-a", "--action",
        choices=["analyze", "render", "auto", "test_word_budget", "test_tts"],
        default="auto",
        help="Chế độ chạy: auto (Phân tích + Render trọn gói, mặc định), analyze (Chỉ phân tích & sinh kịch bản), render (Chỉ dựng video từ kịch bản), test_word_budget, test_tts",
    )
    g_mode.add_argument(
        "--from-step",
        type=str,
        default=None,
        choices=[
            "mr01_blueprint",
            "mr02_scene_detect",
            "mr03_script_gen",
            "mr04_tts",
            "mr05_assembly",
            "mr06_subtitle",
            "mr07_encode",
        ],
        help="Chạy lại từ bước chỉ định (tận dụng cache các bước trước đó)",
    )

    # 2. Nguồn Phim Lẻ (Single Movie)
    g_single = parser.add_argument_group("2. Nguồn Phim Lẻ 1 Tập (Single Movie)")
    g_single.add_argument(
        "-i", "--video",
        type=str,
        default=None,
        help="Đường dẫn file video gốc (.mp4/.mkv/.mov) hoặc URL trực tuyến",
    )
    g_single.add_argument(
        "--video-url",
        type=str,
        default=None,
        help="URL video trực tuyến (YouTube, Bilibili, Douyin, TikTok, Direct CDN/M3U8) xử lý Zero-Download",
    )

    # 3. Nguồn Phim Bộ Nhiều Tập (Multi-Episode Series)
    g_series = parser.add_argument_group("3. Nguồn Phim Bộ Nhiều Tập (Multi-Episode Series)")
    g_series.add_argument(
        "--series-manifest",
        type=str,
        default=None,
        help="Đường dẫn file JSON hoặc chuỗi JSON {\"series_name\": \"...\", \"episodes\": [\"ep1.mp4\", \"ep2.mp4\", ...]}",
    )
    g_series.add_argument(
        "-e", "--episodes",
        nargs="+",
        default=None,
        help="Danh sách đường dẫn file hoặc URL các tập phim theo đúng thứ tự (VD: --episodes ep01.mp4 ep02.mp4 ep03.mp4)",
    )
    g_series.add_argument(
        "--series-dir",
        type=str,
        default=None,
        help="Thư mục chứa các file video tập phim (tự động quét và sắp xếp thứ tự tự nhiên ep1, ep2, ..., ep10)",
    )
    g_series.add_argument(
        "--series-name",
        type=str,
        default=None,
        help="Tên bộ phim (dùng cho tiêu đề kịch bản và đặt tên thư mục workspace/output)",
    )

    # 4. Quản lý Project, Config, Workspace & Output
    g_proj = parser.add_argument_group("4. Quản lý Project, Config & Đường dẫn")
    g_proj.add_argument(
        "-p", "--project",
        type=str,
        default=None,
        help="Tên project trong resources/<project> (VD: film-robot) hoặc đường dẫn thư mục project; tự động suy ra config.yaml, workspace và output",
    )
    g_proj.add_argument(
        "-c", "--config",
        type=str,
        default=None,
        help="Đường dẫn file config.yaml (ưu tiên đọc từ --project nếu không truyền)",
    )
    g_proj.add_argument(
        "-w", "--workspace",
        type=str,
        default=None,
        help="Thư mục lưu trữ trung gian (mặc định: workspace/movie_review hoặc resources/<project>/workspace/movie_review/<slug>)",
    )
    g_proj.add_argument(
        "-o", "--output",
        type=str,
        default=None,
        help="Đường dẫn file MP4 xuất ra (mặc định: output/movie_review.mp4 hoặc resources/<project>/output/<slug>_review_<ratio>.mp4)",
    )

    # 5. AI, Dịch thuật & Đa luồng (Cost & Speed Optimization)
    g_ai = parser.add_argument_group("5. AI, Bộ dịch & Đa luồng (Translator & Workers)")
    g_ai.add_argument(
        "--translator-type", "--translator",
        dest="translator_type",
        type=str,
        default=None,
        choices=["ollama", "gemini"],
        help="Engine AI tạo kịch bản & dịch thuật: ollama (Miễn phí qua Ollama Cloud/Local như gemma4:31b-cloud) hoặc gemini (Google Gemini API); mặc định đọc translator.type từ config.yaml",
    )
    g_ai.add_argument(
        "-m", "--model",
        type=str,
        default=None,
        help="Tên model AI (VD: gemma4:31b-cloud, gemini-3.5-flash-lite, gemini-2.5-flash); mặc định đọc translator.model từ config.yaml",
    )
    g_ai.add_argument(
        "--api-key",
        type=str,
        default=None,
        help="Google Gemini API Key (mặc định đọc biến môi trường GEMINI_API_KEY hoặc config.yaml)",
    )
    g_ai.add_argument(
        "-j", "--num-workers", "--workers",
        dest="num_workers",
        type=int,
        default=None,
        help="Số luồng xử lý song song 1..16 cho Quét cảnh, AI Vision, TTS, FFmpeg Render và Phim bộ (mặc định đọc app.num_workers từ config.yaml)",
    )

    # 6. Cấu hình Kịch bản & Nội dung
    g_script = parser.add_argument_group("6. Kịch bản & Nội dung (Script & Narrative)")
    g_script.add_argument(
        "--style",
        type=str,
        default="story_review",
        choices=["story_review", "critique"],
        help="Phong cách kịch bản: story_review (Kể chuyện kịch tính triệu view) hoặc critique (Phê bình điện ảnh)",
    )
    g_script.add_argument(
        "--genre",
        type=str,
        default="linear_action",
        choices=["linear_action", "complex_psychological", "shorts", "custom"],
        help="Thể loại nhịp phim (linear_action, complex_psychological, shorts, custom)",
    )
    g_script.add_argument(
        "--duration", "--target-duration",
        dest="duration",
        type=int,
        default=None,
        help="Thời lượng review mục tiêu tính bằng giây (để trống = Chế độ Content-Driven tự động co giãn theo mật độ cốt truyện)",
    )
    g_script.add_argument(
        "--lang", "--target-lang",
        dest="lang",
        type=str,
        default=None,
        help="Ngôn ngữ kịch bản review (vi, en, zh, ja, ko...; mặc định đọc app.target_lang từ config.yaml)",
    )
    g_script.add_argument(
        "--prompt",
        type=str,
        default=None,
        help="Gợi ý nội dung / thông điệp kịch bản review tùy biến cho AI",
    )
    g_script.add_argument(
        "--acts-config",
        type=str,
        default=None,
        help="Cấu hình tỷ lệ 4 hồi Hook/Story/Review/Outro và danh sách chương (JSON string hoặc đường dẫn file JSON)",
    )

    # 7. Giọng đọc TTS & Âm lượng
    g_audio = parser.add_argument_group("7. Giọng đọc TTS & Phối trộn Âm thanh (Voice & Audio Mix)")
    g_audio.add_argument(
        "--voice",
        type=str,
        default=None,
        help="Giọng đọc TTS (ban_mai, hoai_my, nam_minh, en-US-JennyNeural, en-US-GuyNeural...; mặc định đọc tts.voice từ config.yaml)",
    )
    g_audio.add_argument(
        "--speed",
        type=float,
        default=None,
        help="Tốc độ đọc TTS (VD: 1.45; mặc định đọc tts.speed_factor từ config.yaml)",
    )
    g_audio.add_argument(
        "--tts-volume",
        type=float,
        default=None,
        help="Âm lượng giọng thuyết minh TTS (mặc định đọc audio.volumes.tts_voice từ config.yaml)",
    )
    g_audio.add_argument(
        "--original-audio-volume",
        type=float,
        default=None,
        help="Âm lượng tiếng phim gốc (mặc định đọc audio.volumes.original_voice từ config.yaml)",
    )
    g_audio.add_argument(
        "--bgm-volume",
        type=float,
        default=None,
        help="Âm lượng nhạc nền BGM (mặc định đọc audio.volumes.music từ config.yaml)",
    )
    g_audio.add_argument(
        "--text",
        type=str,
        default=None,
        help="Văn bản mẫu dùng khi chạy --action test_tts",
    )

    # 8. Khung hình, Phụ đề, Inpaint & Khiên Bản Quyền
    g_visual = parser.add_argument_group("8. Khung hình, Phụ đề, Inpaint & Copyright Shield")
    g_visual.add_argument(
        "--ratio", "--aspect-ratio",
        dest="ratio",
        type=str,
        default=None,
        choices=["16:9", "9:16"],
        help="Tỷ lệ khung hình xuất ra: 16:9 (Ngang YouTube/FB) hoặc 9:16 (Dọc TikTok/Shorts/Reels + Blurred Backdrop); mặc định đọc app.aspect_ratio từ config.yaml",
    )
    g_visual.add_argument(
        "--burn-subtitles",
        dest="burn_subtitles",
        action="store_true",
        default=None,
        help="Ghép phụ đề nhịp điệu ASS vào video (mặc định đọc subtitle.show từ config.yaml)",
    )
    g_visual.add_argument(
        "--no-subtitles",
        dest="burn_subtitles",
        action="store_false",
        help="Tắt ghép phụ đề ASS",
    )
    g_visual.add_argument(
        "--enable-inpaint",
        dest="enable_inpaint",
        action="store_true",
        default=None,
        help="Làm mờ/xóa phụ đề gốc bằng Inpaint theo tọa độ inpaint.manual_regions trong config.yaml",
    )
    g_visual.add_argument(
        "--no-inpaint",
        dest="enable_inpaint",
        action="store_false",
        help="Tắt Inpaint xóa phụ đề gốc",
    )
    g_visual.add_argument(
        "--flip-horizontal",
        dest="flip_horizontal",
        action="store_true",
        default=False,
        help="Lật gương ngang khung hình (Copyright Shield)",
    )
    g_visual.add_argument(
        "--crop-zoom",
        dest="crop_zoom",
        action="store_true",
        default=False,
        help="Phóng to 3%% khung hình tránh quét bản quyền hình ảnh (Copyright Shield)",
    )
    g_visual.add_argument(
        "--mute-movie-audio",
        dest="mute_movie_audio",
        action="store_true",
        default=False,
        help="Tắt hoàn toàn tiếng phim gốc, chỉ giữ giọng thuyết minh TTS",
    )

    return parser


def main(argv: Optional[List[str]] = None):
    parser = build_arg_parser()
    args = parser.parse_args(argv)

    # Nếu truyền --translator-type từ CLI, đồng bộ qua biến môi trường cho toàn bộ pipeline
    if getattr(args, "translator_type", None):
        os.environ["SUB_VIDEO_TRANSLATOR_TYPE"] = args.translator_type.strip().lower()

    # Phân giải --project nếu có
    project_dir: Optional[Path] = _resolve_project_dir(args.project) if getattr(args, "project", None) else None

    config_path: Optional[Path] = None
    if args.config:
        config_path = Path(args.config).expanduser().resolve()
    elif project_dir and (project_dir / "config.yaml").is_file():
        config_path = (project_dir / "config.yaml").resolve()

    # Phân giải danh sách tập phim bộ từ --series-manifest, --episodes, hoặc --series-dir
    series_name: str = (args.series_name or "").strip()
    series_eps: List[str] = []
    is_series_mode = False

    if args.series_manifest:
        is_series_mode = True
        manifest_name, series_eps = load_series_manifest(args.series_manifest)
        if not series_name:
            series_name = manifest_name
    elif getattr(args, "episodes", None):
        is_series_mode = True
        series_eps = [str(ep).strip() for ep in args.episodes if str(ep).strip()]
    elif getattr(args, "series_dir", None):
        is_series_mode = True
        try:
            series_eps = discover_episodes_in_dir(args.series_dir)
        except FileNotFoundError as e:
            emit_log("error", str(e))
            sys.exit(1)
        if not series_name:
            series_name = Path(args.series_dir).expanduser().resolve().name

    raw_video_arg = args.video_url or args.video

    # Xác định slug định danh cho job khi dùng --project mà không truyền --workspace / --output
    if is_series_mode:
        default_slug = _slugify_name(series_name or (series_eps[0] if series_eps else "series"), default="series_review")
    elif raw_video_arg:
        default_slug = _slugify_name(raw_video_arg, default="movie_review")
    else:
        default_slug = "movie_review"

    if args.workspace:
        raw_ws = Path(args.workspace).expanduser().resolve()
    elif project_dir:
        # Tự động tái sử dụng workspace nếu URL này đã từng được phân tích hoặc tải trong project
        mr_root = project_dir / "workspace" / "movie_review"
        found_ws = None
        if mr_root.is_dir() and raw_video_arg and is_remote_url(raw_video_arg):
            for sub_d in mr_root.iterdir():
                if sub_d.is_dir() and (sub_d / "stream_context.json").is_file():
                    try:
                        sc_info = json.loads((sub_d / "stream_context.json").read_text(encoding="utf-8"))
                        if sc_info.get("raw_url") == raw_video_arg:
                            found_ws = sub_d
                            break
                    except Exception:
                        pass
        if found_ws is not None:
            raw_ws = found_ws
        else:
            raw_ws = (project_dir / "workspace" / "movie_review" / default_slug).resolve()
    else:
        raw_ws = Path("workspace/movie_review").resolve()

    workspace = safe_ensure_dir(raw_ws, fallback_subdir="movie_review")

    # Nếu chưa truyền cờ series nhưng trong workspace đã có series_manifest.json (khi chạy --action render để resume)
    cached_manifest_file = workspace / "series_manifest.json"
    if not is_series_mode and not raw_video_arg and cached_manifest_file.is_file():
        try:
            manifest_name, cached_eps = load_series_manifest(cached_manifest_file)
            if cached_eps:
                is_series_mode = True
                series_eps = cached_eps
                if not series_name:
                    series_name = manifest_name
        except Exception:
            pass

    # Phân giải nguồn video đơn (Phim lẻ)
    stream_ctx: Optional[RemoteStreamContext] = None
    video_path: Optional[Path | str] = None

    if raw_video_arg and not is_series_mode:
        if is_remote_url(raw_video_arg):
            stream_ctx = RemoteStreamContext.load_or_probe(raw_video_arg, workspace)
            video_path = raw_video_arg
        else:
            p_cand = Path(raw_video_arg).expanduser().resolve()
            if p_cand.exists():
                video_path = p_cand
            else:
                # Thử khôi phục từ stream_context.json nếu đang resume một phiên làm việc từ link
                stream_ctx = RemoteStreamContext.load_or_probe(raw_video_arg, workspace)
                video_path = stream_ctx.raw_url if stream_ctx else p_cand

    # Parse acts_config nếu có
    acts_config = None
    if args.acts_config:
        try:
            p_acts = Path(args.acts_config)
            if p_acts.is_file():
                acts_config = json.loads(p_acts.read_text(encoding="utf-8"))
            else:
                acts_config = json.loads(args.acts_config)
        except Exception as e:
            emit_log("warning", f"Không thể parse --acts-config: {e}")

    # LƯU Ý QUAN TRỌNG: Khi người dùng không truyền --duration (tức là bật Chế độ Khai thác theo nội dung),
    # giữ nguyên args.duration = None để Stage 1 tự động tính thời lượng động theo mật độ cốt truyện thực tế!
    # Chỉ fallback sang 360s cho action test_word_budget nếu thiếu.
    local_vp_for_cfg = video_path if isinstance(video_path, Path) else None
    if local_vp_for_cfg is None and is_series_mode and series_eps:
        first_ep = series_eps[0]
        if not is_remote_url(first_ep):
            p_first = Path(first_ep).expanduser().resolve()
            if p_first.exists():
                local_vp_for_cfg = p_first

    cfg, resolved_cfg_path = load_project_config(config_path=config_path, video_path=local_vp_for_cfg, workspace=workspace)
    if config_path is None and resolved_cfg_path is not None:
        config_path = resolved_cfg_path

    app_cfg = cfg.get("app", {}) if isinstance(cfg.get("app"), dict) else {}
    tts_cfg = cfg.get("tts", {}) if isinstance(cfg.get("tts"), dict) else {}
    mr_cfg = cfg.get("movie_review", {}) if isinstance(cfg.get("movie_review"), dict) else {}
    sub_cfg = cfg.get("subtitle", {}) if isinstance(cfg.get("subtitle"), dict) else {}
    inp_cfg = cfg.get("inpaint", {}) if isinstance(cfg.get("inpaint"), dict) else {}
    audio_cfg = cfg.get("audio", {}) if isinstance(cfg.get("audio"), dict) else {}
    vols_cfg = audio_cfg.get("volumes", {}) if isinstance(audio_cfg.get("volumes"), dict) else {}

    if not args.voice:
        args.voice = str(mr_cfg.get("voice") or tts_cfg.get("voice") or "ban_mai").strip()
    if args.speed is None:
        try:
            args.speed = float(mr_cfg.get("speed_factor") or tts_cfg.get("speed_factor") or 1.45)
        except (ValueError, TypeError):
            args.speed = 1.45
    if not args.ratio:
        raw_ratio = str(mr_cfg.get("aspect_ratio") or app_cfg.get("aspect_ratio") or "16:9").strip()
        args.ratio = "9:16" if raw_ratio == "9:16" else "16:9"
    if not args.lang:
        args.lang = str(mr_cfg.get("target_lang") or app_cfg.get("target_lang") or "vi").strip()
    if args.tts_volume is None:
        try:
            args.tts_volume = float(vols_cfg.get("tts_voice", 1.0))
        except (ValueError, TypeError):
            args.tts_volume = 1.0
    if args.original_audio_volume is None:
        try:
            args.original_audio_volume = float(vols_cfg.get("original_voice", 0.15))
        except (ValueError, TypeError):
            args.original_audio_volume = 0.15
    if args.bgm_volume is None:
        try:
            args.bgm_volume = float(vols_cfg.get("music", 0.20))
        except (ValueError, TypeError):
            args.bgm_volume = 0.20
    if args.burn_subtitles is None:
        args.burn_subtitles = bool(sub_cfg.get("show", True))
    if args.enable_inpaint is None:
        args.enable_inpaint = bool(inp_cfg.get("show_box", True))

    # Xác định đường dẫn file video xuất ra (output_mp4)
    if args.output:
        raw_out = Path(args.output).expanduser().resolve()
    elif project_dir:
        ratio_tag = args.ratio.replace(":", "x")
        raw_out = (project_dir / "output" / f"{default_slug}_review_{ratio_tag}.mp4").resolve()
    else:
        raw_out = Path("output/movie_review.mp4").resolve()

    output_parent = safe_ensure_dir(raw_out.parent, fallback_subdir="output")
    output_mp4 = output_parent / raw_out.name

    orchestrator = MovieReviewOrchestrator(workspace)

    if is_series_mode and args.action in ("analyze", "render", "auto"):
        if not series_eps:
            emit_log("error", "Phim bộ không có tập nào. Hãy truyền --series-manifest, --episodes hoặc --series-dir.")
            sys.exit(1)
        series_name = series_name or workspace.name
        # Lưu lại series_manifest.json vào workspace để hỗ trợ resume/render dễ dàng
        try:
            (workspace / "series_manifest.json").write_text(
                json.dumps({"series_name": series_name, "episodes": series_eps}, ensure_ascii=False, indent=2),
                encoding="utf-8",
            )
        except Exception:
            pass
        eff_w = resolve_num_workers(args.num_workers, workspace=workspace, video_path=local_vp_for_cfg, config_path=config_path)
        emit_log("info", f"Phim bộ '{series_name}': {len(series_eps)} tập (phong cách: {args.style}, ratio: {args.ratio}, num_workers: {eff_w})")
        try:
            render_only_steps = {"mr04_tts", "mr05_assembly", "mr06_subtitle", "mr07_encode"}
            skip_analyze_in_auto = (
                args.action == "auto"
                and args.from_step in render_only_steps
                and (workspace / "review_script.json").is_file()
            )
            if args.action == "analyze" or (args.action == "auto" and not skip_analyze_in_auto):
                script_data = orchestrator.run_series_analyze(
                    episodes=series_eps,
                    series_name=series_name,
                    genre=args.genre,
                    speed_factor=args.speed,
                    api_key=args.api_key,
                    model_name=args.model,
                    target_lang=args.lang,
                    review_style=args.style,
                    custom_prompt=args.prompt,
                    acts_config=acts_config,
                    config_path=config_path,
                    from_step=args.from_step,
                    num_workers=eff_w,
                )
            if args.action in ("render", "auto"):
                if args.action == "render" or skip_analyze_in_auto:
                    synced_path = workspace / "review_script_synced.json"
                    use_synced = args.from_step in ["mr05_assembly", "mr06_subtitle", "mr07_encode"] and synced_path.exists()
                    script_path = synced_path if use_synced else (workspace / "review_script.json")
                    if not script_path.exists():
                        emit_log("error", f"Không tìm thấy kịch bản review_script.json tại {workspace}")
                        sys.exit(1)
                    script_data = json.loads(script_path.read_text(encoding="utf-8"))
                orchestrator.run_series_render(
                    episodes=series_eps,
                    script_data=script_data,
                    output_mp4=output_mp4,
                    voice=args.voice,
                    speed_factor=args.speed,
                    aspect_ratio=args.ratio,
                    tts_volume=args.tts_volume,
                    original_audio_volume=args.original_audio_volume,
                    bgm_volume=args.bgm_volume,
                    burn_subtitles=args.burn_subtitles,
                    enable_inpaint=args.enable_inpaint,
                    flip_horizontal=args.flip_horizontal,
                    crop_zoom=args.crop_zoom,
                    mute_movie_audio=args.mute_movie_audio,
                    from_step=args.from_step,
                    config_path=config_path,
                    num_workers=eff_w,
                )
        except FileNotFoundError as e:
            emit_log("error", str(e))
            sys.exit(1)
        return

    if args.action == "test_word_budget":
        budget = calculate_word_budget(args.duration or 360, args.speed, acts_config=acts_config)
        print(json.dumps(budget, indent=2, ensure_ascii=False))
        return

    if args.action == "test_tts":
        text = args.text or "Chào bạn, đây là giọng đọc thử nghiệm của Sub-Video Review."
        out_f = output_mp4
        dur = VoiceoverSynthesizer.synthesize_single(
            text=text,
            out_file=out_f,
            voice=args.voice,
            speed_factor=args.speed
        )
        emit_json({"type": "tts_ready", "audio_path": str(out_f), "duration": dur})
        return

    def _has_valid_video_source() -> bool:
        if stream_ctx is not None:
            return True
        if isinstance(video_path, Path) and video_path.exists():
            return True
        return False

    if args.action == "analyze":
        if not _has_valid_video_source():
            emit_log("error", f"Không tìm thấy nguồn video hoặc link hợp lệ: {raw_video_arg}")
            sys.exit(1)

        from_step = args.from_step
        bp_file = workspace / "blueprint.json"

        if from_step in ["mr02_scene_detect", "mr03_script_gen"]:
            if not bp_file.is_file():
                emit_log("error", f"Không tìm thấy {bp_file.name} để chạy lại từ {from_step}. Hãy chạy từ mr01_blueprint.")
                sys.exit(1)
            emit_log("info", f"Tái sử dụng Blueprint có sẵn: {bp_file.name}")
            bp = json.loads(bp_file.read_text(encoding="utf-8"))
        else:
            src_label = stream_ctx.title if stream_ctx else Path(str(video_path)).name
            emit_log("info", f"Bắt đầu phân tích phim: {src_label} (phong cách: {args.style})")
            bp = orchestrator.run_stage1_blueprint(
                video_path=video_path,
                genre=args.genre,
                target_duration_sec=args.duration,
                speed_factor=args.speed,
                api_key=args.api_key,
                model_name=args.model,
                target_lang=args.lang,
                review_style=args.style,
                custom_prompt=args.prompt,
                config_path=config_path,
                stream_ctx=stream_ctx,
            )

        eff_w = resolve_num_workers(args.num_workers, workspace=workspace, video_path=local_vp_for_cfg, config_path=config_path)
        skip_scenes = (from_step == "mr03_script_gen")
        orchestrator.run_stage2_scenes_and_script(
            video_path=video_path,
            blueprint=bp,
            api_key=args.api_key,
            model_name=args.model,
            target_lang=args.lang,
            review_style=args.style,
            skip_scene_detect=skip_scenes,
            acts_config=acts_config,
            custom_prompt=args.prompt,
            config_path=config_path,
            stream_ctx=stream_ctx,
            num_workers=eff_w,
        )

    elif args.action == "render":
        if not _has_valid_video_source():
            emit_log("error", f"Không tìm thấy nguồn video hoặc link hợp lệ: {raw_video_arg}")
            sys.exit(1)

        eff_w = resolve_num_workers(args.num_workers, workspace=workspace, video_path=local_vp_for_cfg, config_path=config_path)
        synced_path = workspace / "review_script_synced.json"
        script_path = synced_path if (args.from_step in ["mr05_assembly", "mr06_subtitle", "mr07_encode"] and synced_path.exists()) else (workspace / "review_script.json")
        if not script_path.exists():
            emit_log("error", f"Không tìm thấy kịch bản review_script.json tại {workspace}")
            sys.exit(1)

        script_data = json.loads(script_path.read_text(encoding="utf-8"))
        orchestrator.run_stage3_and_4_render(
            video_path=video_path,
            script_data=script_data,
            output_mp4=output_mp4,
            voice=args.voice,
            speed_factor=args.speed,
            aspect_ratio=args.ratio,
            tts_volume=args.tts_volume,
            original_audio_volume=args.original_audio_volume,
            bgm_volume=args.bgm_volume,
            burn_subtitles=args.burn_subtitles,
            enable_inpaint=args.enable_inpaint,
            flip_horizontal=args.flip_horizontal,
            crop_zoom=args.crop_zoom,
            mute_movie_audio=args.mute_movie_audio,
            from_step=args.from_step,
            config_path=config_path,
            stream_ctx=stream_ctx,
            num_workers=eff_w,
        )

    elif args.action == "auto":
        if not _has_valid_video_source():
            emit_log("error", f"Không tìm thấy nguồn video hoặc link hợp lệ: {raw_video_arg}")
            sys.exit(1)

        eff_w = resolve_num_workers(args.num_workers, workspace=workspace, video_path=local_vp_for_cfg, config_path=config_path)
        emit_log("info", f"Chạy chế độ tự động hoàn toàn (Auto Full-Pipeline, style={args.style}, ratio={args.ratio}, num_workers={eff_w})...")

        from_step = args.from_step
        render_only_steps = {"mr04_tts", "mr05_assembly", "mr06_subtitle", "mr07_encode"}
        bp_file = workspace / "blueprint.json"
        synced_path = workspace / "review_script_synced.json"
        raw_script_path = workspace / "review_script.json"

        if from_step in render_only_steps and (raw_script_path.is_file() or synced_path.is_file()):
            use_synced = from_step in ["mr05_assembly", "mr06_subtitle", "mr07_encode"] and synced_path.exists()
            script_path = synced_path if use_synced else raw_script_path
            script_data = json.loads(script_path.read_text(encoding="utf-8"))
        else:
            if from_step in ["mr02_scene_detect", "mr03_script_gen"] and bp_file.is_file():
                emit_log("info", f"Tái sử dụng Blueprint có sẵn: {bp_file.name}")
                bp = json.loads(bp_file.read_text(encoding="utf-8"))
            else:
                bp = orchestrator.run_stage1_blueprint(
                    video_path=video_path,
                    genre=args.genre,
                    target_duration_sec=args.duration,
                    speed_factor=args.speed,
                    api_key=args.api_key,
                    model_name=args.model,
                    target_lang=args.lang,
                    review_style=args.style,
                    custom_prompt=args.prompt,
                    config_path=config_path,
                    stream_ctx=stream_ctx,
                )
            skip_scenes = (from_step == "mr03_script_gen")
            script_data = orchestrator.run_stage2_scenes_and_script(
                video_path=video_path,
                blueprint=bp,
                api_key=args.api_key,
                model_name=args.model,
                target_lang=args.lang,
                review_style=args.style,
                skip_scene_detect=skip_scenes,
                acts_config=acts_config,
                custom_prompt=args.prompt,
                config_path=config_path,
                stream_ctx=stream_ctx,
                num_workers=eff_w,
            )

        orchestrator.run_stage3_and_4_render(
            video_path=video_path,
            script_data=script_data,
            output_mp4=output_mp4,
            voice=args.voice,
            speed_factor=args.speed,
            aspect_ratio=args.ratio,
            tts_volume=args.tts_volume,
            original_audio_volume=args.original_audio_volume,
            bgm_volume=args.bgm_volume,
            burn_subtitles=args.burn_subtitles,
            enable_inpaint=args.enable_inpaint,
            flip_horizontal=args.flip_horizontal,
            crop_zoom=args.crop_zoom,
            mute_movie_audio=args.mute_movie_audio,
            from_step=from_step,
            config_path=config_path,
            stream_ctx=stream_ctx,
            num_workers=eff_w,
        )


__all__ = [
    # Facade & CLI
    "MovieReviewOrchestrator",
    "build_arg_parser",
    "discover_episodes_in_dir",
    "main",
    "FFmpegUtils",
    # Re-exported from movie_review
    "emit_json",
    "emit_log",
    "emit_progress",
    "calculate_optimal_review_duration",
    "calculate_word_budget",
    "calculate_word_budget_from_plot_beats",
    "clean_json_str",
    "load_project_config",
    "resolve_gemini_config",
    "resolve_gemini_api_key",
    "RemoteStreamContext",
    "is_remote_url",
    "is_youtube_url",
    "split_long_segments_by_speed",
    "wrap_subtitle_text",
    "split_subtitle_into_rhythmic_cues",
    "_color_to_ass",
    "generate_review_ass_subtitles",
    "build_inpaint_filter",
    "TargetedSceneDetector",
    "VisualAlignmentEngine",
    "NarrativeBlueprintGenerator",
    "GoldenScriptGenerator",
    "VoiceoverSynthesizer",
    "MovieReviewAssembler",
]

if __name__ == "__main__":
    main()
