#!/usr/bin/env python3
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
import warnings
from pathlib import Path
from typing import Any, Dict, List, Optional

# Suppress harmless third-party and multiprocessing runtime warnings
os.environ["PYTHONWARNINGS"] = "ignore"
os.environ["TOKENIZERS_PARALLELISM"] = "false"
os.environ["LOKY_MAX_CPU_COUNT"] = "1"
warnings.filterwarnings("ignore")

# Suppress Hugging Face unauthenticated request warnings and HTTP logs
os.environ["HF_HUB_DISABLE_SYMLINKS_WARNING"] = "1"
os.environ["HF_HUB_DISABLE_IMPLICIT_TOKEN"] = "1"
try:
    from huggingface_hub.utils import logging as hf_logging
    hf_logging.set_verbosity_error()
    import huggingface_hub.utils._http as _hf_http
    _hf_http._WARNED_TOPICS.add("")
    _hf_http._WARNED_TOPICS.add("unauthenticated")
except Exception:
    pass

# Reconfigure console output to UTF-8 on Windows to prevent charmap UnicodeEncodeError
if sys.platform == "win32":
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    if hasattr(sys.stderr, "reconfigure"):
        sys.stderr.reconfigure(encoding="utf-8", errors="replace")

ROOT_DIR = _ENGINE_DIR.parent.resolve()
ENGINE_DIR = _ENGINE_DIR.resolve()
sys.path.insert(0, str(ENGINE_DIR))
sys.path.insert(0, str(ROOT_DIR))

from engine.shared.ffmpeg_utils import ensure_system_path
ensure_system_path()

import yaml
from rich.console import Console
from rich.table import Table

import importlib
from engine.core.config_adapter import wrap_config, ConfigDict
from engine.core.job_state import JobState
from engine.core.pipeline_runner import PipelineRunner
from engine.core.project_manager import ProjectManager

from engine.shared.process_guardian import install_guardian, cleanup_orphaned_processes

_STEP_IMPORT_MAP = {
    "StepProbe": ("engine.pipeline.steps.s01_probe", "StepProbe"),
    "StepDemux": ("engine.pipeline.steps.s02_demux", "StepDemux"),
    "StepSubtitleDetect": ("engine.pipeline.steps.s03_subtitle_detect", "StepSubtitleDetect"),
    "StepAudioSeparate": ("engine.pipeline.steps.s04_audio_separate", "StepAudioSeparate"),
    "StepASR": ("engine.pipeline.steps.s05_asr", "StepASR"),
    "StepGenderDetect": ("engine.pipeline.steps.s05b_gender_detect", "StepGenderDetect"),
    "StepOCR": ("engine.pipeline.steps.s06_ocr", "StepOCR"),
    "StepTranscriptMerge": ("engine.pipeline.steps.s07_transcript_merge", "StepTranscriptMerge"),
    "StepTranslation": ("engine.pipeline.steps.s08_translation", "StepTranslation"),
    "StepMetadataGen": ("engine.pipeline.steps.s08b_metadata_gen", "StepMetadataGen"),
    "StepSubtitleTiming": ("engine.pipeline.steps.s08c_timing", "StepSubtitleTiming"),
    "StepSubtitleGen": ("engine.pipeline.steps.s09_subtitle_gen", "StepSubtitleGen"),
    "StepInpaint": ("engine.pipeline.steps.s10_inpaint", "StepInpaint"),
    "StepSubtitleRender": ("engine.pipeline.steps.s11_subtitle_render", "StepSubtitleRender"),
    "StepTTS": ("engine.pipeline.steps.s12_tts", "StepTTS"),
    "StepAudioMix": ("engine.pipeline.steps.s13_audio_mix", "StepAudioMix"),
    "StepEncode": ("engine.pipeline.steps.s14_encode", "StepEncode"),
}


def __getattr__(name: str) -> Any:
    spec = _STEP_IMPORT_MAP.get(name)
    if spec is not None:
        module_name, attr_name = spec
        mod = importlib.import_module(module_name)
        return getattr(mod, attr_name)
    raise AttributeError(f"module {__name__!r} has no attribute {name!r}")

console = Console()


def emit_json(data: dict):
    print(json.dumps(data, ensure_ascii=False), flush=True)


def load_env_file():
    os.environ.setdefault("PYTHONPYCACHEPREFIX", str((ROOT_DIR / ".venv" / "pycache").resolve()))
    os.environ.pop("MallocStackLogging", None)
    os.environ.pop("MallocScribble", None)

    env_file = ROOT_DIR / ".env"
    if env_file.exists():
        with open(env_file, "r", encoding="utf-8") as f:
            for line in f:
                line = line.strip()
                if line and not line.startswith("#") and "=" in line:
                    k, v = line.split("=", 1)
                    os.environ.setdefault(k.strip(), v.strip().strip("'\""))


def load_config(config_path: Path) -> ConfigDict:
    load_env_file()
    default_config = {}
    if config_path.exists():
        with open(config_path, "r", encoding="utf-8") as f:
            default_config = yaml.safe_load(f) or {}
    return wrap_config(default_config)


def get_default_steps() -> List[Any]:
    from engine.pipeline.steps.s01_probe import StepProbe
    from engine.pipeline.steps.s02_demux import StepDemux
    from engine.pipeline.steps.s03_subtitle_detect import StepSubtitleDetect
    from engine.pipeline.steps.s04_audio_separate import StepAudioSeparate
    from engine.pipeline.steps.s05_asr import StepASR
    from engine.pipeline.steps.s05b_gender_detect import StepGenderDetect
    from engine.pipeline.steps.s06_ocr import StepOCR
    from engine.pipeline.steps.s07_transcript_merge import StepTranscriptMerge
    from engine.pipeline.steps.s08_translation import StepTranslation
    from engine.pipeline.steps.s08b_metadata_gen import StepMetadataGen
    from engine.pipeline.steps.s08c_timing import StepSubtitleTiming
    from engine.pipeline.steps.s09_subtitle_gen import StepSubtitleGen
    from engine.pipeline.steps.s10_inpaint import StepInpaint
    from engine.pipeline.steps.s11_subtitle_render import StepSubtitleRender
    from engine.pipeline.steps.s12_tts import StepTTS
    from engine.pipeline.steps.s13_audio_mix import StepAudioMix
    from engine.pipeline.steps.s14_encode import StepEncode

    return [
        StepProbe(),
        StepDemux(),
        StepSubtitleDetect(),
        StepAudioSeparate(),
        StepASR(),
        StepGenderDetect(),
        StepOCR(),
        StepTranscriptMerge(),
        StepTranslation(),
        StepMetadataGen(),
        StepSubtitleTiming(),
        StepSubtitleGen(),
        StepInpaint(),
        StepSubtitleRender(),
        StepTTS(),
        StepAudioMix(),
        StepEncode()
    ]


def build_pipeline(emit_json_mode: bool = False) -> PipelineRunner:
    steps = get_default_steps()
    return PipelineRunner(steps, emit_json=emit_json_mode)


def cmd_translate(args, base_config: Dict[str, Any]):
    # Support both translate <video_file> and translate <project_dir> <video_file>
    if getattr(args, "video_file", None):
        project_dir_arg = Path(args.input_video).resolve()
        input_path = Path(args.video_file).resolve()
    else:
        input_path = Path(args.input_video).resolve()
        project_dir_arg = None

    if not input_path.exists():
        err_msg = f"File not found: {input_path}"
        if getattr(args, "json", False):
            emit_json({"type": "error", "message": err_msg})
        else:
            console.print(f"[bold red]Error:[/bold red] {err_msg}")
        sys.exit(1)

    project_paths = ProjectManager.resolve_project_paths(project_dir_arg if project_dir_arg and project_dir_arg.is_dir() else input_path)
    config = project_paths.load_config()

    if getattr(args, "ocr_only", False):
        config["ocr_only"] = True
    elif getattr(args, "voice", False):
        config["ocr_only"] = False

    if getattr(args, "force_translate", False):
        config["force_translate"] = True

    duration = getattr(args, "duration", None)
    
    # Check if video qualifies for Long Video Smart Chunking automatically
    from engine.features.long_video.orchestrator import LongVideoOrchestrator
    from engine.features.long_video.smart_splitter import SmartSplitter

    video_duration = SmartSplitter.get_video_duration(input_path)
    file_size_bytes = input_path.stat().st_size
    emit_json_mode = getattr(args, "json", False)
    
    long_vid_cfg = config.get("long_video", {}) if isinstance(config, dict) else {}
    long_vid_enabled = long_vid_cfg.get("enabled", False) if isinstance(long_vid_cfg, dict) else False
    chunk_mins = float(long_vid_cfg.get("chunk_duration_min", 2.0)) if isinstance(long_vid_cfg, dict) else 2.0

    if getattr(args, "force_chunk", False):
        long_vid_enabled = True
    if getattr(args, "chunk_mins", None) is not None:
        chunk_mins = float(args.chunk_mins)

    if (
        (duration is None or duration <= 0) and
        (long_vid_enabled or video_duration > LongVideoOrchestrator.SINGLE_PASS_THRESHOLD_SEC or file_size_bytes > LongVideoOrchestrator.SINGLE_PASS_MAX_SIZE_BYTES)
    ):
        orchestrator = LongVideoOrchestrator(
            input_video=input_path,
            project_dir=project_paths.project_dir,
            config=config,
            emit_json=emit_json_mode,
            custom_chunk_minutes=chunk_mins,
            force_chunking=long_vid_enabled
        )
        success = orchestrator.run()
        if not success:
            sys.exit(1)
        return

    if duration is not None and duration > 0:
        config["duration"] = float(duration)
        job_id = f"{ProjectManager.get_job_id(input_path)}_{int(duration)}s"
    else:
        config.pop("duration", None)
        job_id = ProjectManager.get_job_id(input_path)

    job_state = JobState(
        workspace=project_paths.workspace_dir,
        job_id=job_id,
        input_video=str(input_path),
        config=config
    )

    if emit_json_mode:
        emit_json({
            "type": "job_started",
            "job_id": job_id,
            "video_path": str(input_path),
            "project_path": str(project_paths.project_dir)
        })

    runner = build_pipeline(emit_json_mode=emit_json_mode)
    success = runner.run(job_state, config)

    encode_output = job_state.get_step_output("s14_encode") or {}
    output_file = encode_output.get("output_file", "")

    if emit_json_mode:
        emit_json({
            "type": "job_completed",
            "job_id": job_id,
            "success": success,
            "status": job_state.data.get("status", "completed" if success else "failed"),
            "output_file": output_file
        })
    else:
        if success:
            console.print(f"\n[bold green]✨ Video translated successfully![/bold green]")
            console.print(f"[bold cyan]Project:[/bold cyan] {project_paths.project_name}")
            console.print(f"[bold cyan]Job ID:[/bold cyan] {job_id}")
            console.print(f"[bold cyan]Output File:[/bold cyan] {output_file}")
        else:
            console.print(f"\n[bold red]❌ Translation failed for Job ID:[/bold red] {job_state.job_id}")
            console.print(f"You can resume execution with: [yellow]python main.py resume {job_state.job_id}[/yellow]")


def cmd_translate_long(args, base_config: Dict[str, Any]):
    from engine.features.long_video.orchestrator import LongVideoOrchestrator
    
    if getattr(args, "video_file", None):
        project_dir_arg = Path(args.input_video).resolve()
        input_path = Path(args.video_file).resolve()
    else:
        input_path = Path(args.input_video).resolve()
        project_dir_arg = None

    if not input_path.exists():
        err_msg = f"File not found: {input_path}"
        if getattr(args, "json", False):
            emit_json({"type": "error", "message": err_msg})
        else:
            console.print(f"[bold red]Error:[/bold red] {err_msg}")
        sys.exit(1)

    orchestrator = LongVideoOrchestrator(
        input_video=input_path,
        project_dir=project_dir_arg,
        config=base_config,
        emit_json=getattr(args, "json", False),
        custom_chunk_minutes=getattr(args, "chunk_mins", None),
        custom_workers=getattr(args, "workers", None),
        force_chunking=getattr(args, "force_chunk", False)
    )
    if getattr(args, "ocr_only", False):
        orchestrator.config["ocr_only"] = True
    elif getattr(args, "voice", False):
        orchestrator.config["ocr_only"] = False

    success = orchestrator.run()
    if not success:
        sys.exit(1)


def cmd_merge_long(args, base_config: Dict[str, Any]):
    from engine.features.long_video.orchestrator import LongVideoOrchestrator
    emit_json_mode = getattr(args, "json", False)
    input_path = Path(args.input_video).resolve()
    video_file = getattr(args, "video_file", None)

    if video_file:
        project_dir = input_path
        target_video = (project_dir / "src" / video_file) if not Path(video_file).is_absolute() else Path(video_file)
    else:
        target_video = input_path
        project_dir = None

    ok = LongVideoOrchestrator.merge_manifest_video(
        video_or_project_path=project_dir or target_video,
        video_path=target_video,
        emit_json=emit_json_mode
    )
    if not ok:
        if emit_json_mode:
            emit_json({"type": "error", "message": "Failed to merge long video chunks"})
        else:
            console.print("[bold red]Failed to merge long video chunks.[/bold red]")
        sys.exit(1)
    else:
        if emit_json_mode:
            emit_json({"type": "merge_completed", "success": True})
        else:
            console.print("[bold green]✔ Successfully merged long video chunks and master subtitles![/bold green]")


def resolve_job_target(target: str, project_dir_override: Path = None) -> tuple[Path, str, str]:
    if project_dir_override and project_dir_override.exists():
        ws_dir = project_dir_override / "workspace"
        clean_id = target if target.startswith("job_") else f"job_{target}"
        return ws_dir, clean_id, project_dir_override.name

    target = target.strip()
    assets_dir = ROOT_DIR / "resources"
    if not assets_dir.exists():
        assets_dir = ROOT_DIR / "assets"

    # Case 1: Target is an existing path or contains slashes
    if "/" in target or "\\" in target or Path(target).exists():
        path_target = Path(target).resolve()
        if path_target.is_file():
            proj_paths = ProjectManager.resolve_project_paths(path_target)
            job_id = ProjectManager.get_job_id(path_target)
            return proj_paths.workspace_dir, job_id, proj_paths.project_name
        elif path_target.is_dir():
            job_id = path_target.name
            proj_paths = ProjectManager.resolve_project_paths(path_target)
            return proj_paths.workspace_dir, job_id, proj_paths.project_name

    # Case 2: Project prefix syntax e.g. 'fashions:job_video_001' or 'fashions/job_video_001'
    if ":" in target:
        proj_name, j_id = target.split(":", 1)
        proj_dir = assets_dir / proj_name.strip()
        ws_dir = proj_dir / "workspace"
        clean_id = j_id.strip()
        actual_id = clean_id if clean_id.startswith("job_") else f"job_{clean_id}"
        return ws_dir, actual_id, proj_name.strip()

    # Case 3: Simple job ID search across projects
    clean_id = target if target.startswith("job_") else f"job_{target}"
    matches = []

    if assets_dir.exists():
        for proj in assets_dir.iterdir():
            if proj.is_dir():
                ws = proj / "workspace"
                if (ws / clean_id).exists():
                    matches.append((ws, clean_id, proj.name))
                elif (ws / target).exists():
                    matches.append((ws, target, proj.name))

    if len(matches) == 1:
        return matches[0]
    elif len(matches) > 1:
        return matches[0]
    elif matches:
        return matches[0]

    # Fallback to default workspace
    default_ws = assets_dir / "default" / "workspace"
    return default_ws, clean_id, "default"


def cmd_resume(args, base_config: Dict[str, Any]):
    proj_dir_arg = Path(args.project_dir).resolve() if getattr(args, "project_dir", None) and Path(args.project_dir).is_dir() else None
    workspace_dir, job_id, proj_name = resolve_job_target(args.job_id, project_dir_override=proj_dir_arg)
    job_dir = workspace_dir / job_id

    if not job_dir.exists():
        err_msg = f"Job directory not found: {job_dir}"
        if getattr(args, "json", False):
            emit_json({"type": "error", "message": err_msg})
        else:
            console.print(f"[bold red]Error:[/bold red] {err_msg}")
        sys.exit(1)

    project_paths = ProjectManager.resolve_project_paths(workspace_dir)
    config = project_paths.load_config()

    emit_json_mode = getattr(args, "json", False)
    if emit_json_mode:
        emit_json({
            "type": "job_started",
            "job_id": job_id,
            "project_path": str(project_paths.project_dir)
        })

    job_state = JobState(workspace=workspace_dir, job_id=job_id)
    runner = build_pipeline(emit_json_mode=emit_json_mode)
    success = runner.run(job_state, config)

    encode_output = job_state.get_step_output("s14_encode") or {}
    output_file = encode_output.get("output_file", "")

    if emit_json_mode:
        emit_json({
            "type": "job_completed",
            "job_id": job_id,
            "success": success,
            "status": job_state.data.get("status", "completed" if success else "failed"),
            "output_file": output_file
        })
    else:
        if success:
            console.print(f"\n[bold green]✨ Job resumed and completed successfully![/bold green]")
            console.print(f"[bold cyan]Project:[/bold cyan] {proj_name}")
            console.print(f"[bold cyan]Job ID:[/bold cyan] {job_id}")
            console.print(f"[bold cyan]Output File:[/bold cyan] {output_file}")


def cmd_status(args, base_config: Dict[str, Any]):
    proj_dir_arg = Path(args.project_dir).resolve() if getattr(args, "project_dir", None) and Path(args.project_dir).is_dir() else None
    workspace_dir, job_id, proj_name = resolve_job_target(args.job_id, project_dir_override=proj_dir_arg)
    job_dir = workspace_dir / job_id

    if not job_dir.exists():
        if getattr(args, "json", False):
            emit_json({
                "type": "status_result",
                "job_id": job_id,
                "status": "not_found",
                "steps": {}
            })
        else:
            console.print(f"[bold red]Error:[/bold red] Job directory not found: {job_dir}")
        sys.exit(1)

    job_state = JobState(workspace=workspace_dir, job_id=job_id)

    if getattr(args, "json", False):
        emit_json({
            "type": "status_result",
            "job_id": job_state.job_id,
            "status": job_state.data.get("status", "pending"),
            "steps": job_state.data.get("steps", {}),
            "video_info": job_state.data.get("video_info", {})
        })
    else:
        console.print(f"[bold cyan]Project:[/bold cyan] {proj_name}")
        console.print(f"[bold cyan]Job ID:[/bold cyan] {job_state.job_id}")
        console.print(f"[bold cyan]Status:[/bold cyan] {job_state.data.get('status')}")
        console.print(f"[bold cyan]Input Video:[/bold cyan] {job_state.data.get('input_video')}")

        table = Table(title="Pipeline Steps Status")
        table.add_column("Step ID", style="cyan")
        table.add_column("Status", style="magenta")
        table.add_column("Updated At", style="green")

        for step_id, info in job_state.data.get("steps", {}).items():
            table.add_row(step_id, info.get("status", "pending"), info.get("updated_at", "-"))

        console.print(table)


def cmd_run_step(args, base_config: Dict[str, Any]):
    proj_dir_arg = Path(args.project_dir).resolve() if getattr(args, "project_dir", None) and Path(args.project_dir).is_dir() else None
    workspace_dir, job_id, proj_name = resolve_job_target(args.job_id, project_dir_override=proj_dir_arg)
    job_dir = workspace_dir / job_id

    if not job_dir.exists():
        err_msg = f"Job directory not found: {job_dir}"
        if getattr(args, "json", False):
            emit_json({"type": "error", "message": err_msg})
        else:
            console.print(f"[bold red]Error:[/bold red] {err_msg}")
        sys.exit(1)

    project_paths = ProjectManager.resolve_project_paths(workspace_dir)
    config = project_paths.load_config()
    config["_standalone_run_step"] = True
    job_state = JobState(workspace=workspace_dir, job_id=job_id)

    step_id = args.step_id
    default_steps = get_default_steps()
    step = next((s for s in default_steps if s.step_id == step_id), None)
    if not step:
        err_msg = f"Step not found: {step_id}"
        if getattr(args, "json", False):
            emit_json({"type": "error", "message": err_msg})
        else:
            console.print(f"[bold red]Error:[/bold red] {err_msg}")
        sys.exit(1)

    if getattr(args, "json", False):
        emit_json({"type": "step_started", "job_id": job_id, "step_id": step_id})

    try:
        job_state.set_step_status(step_id, "running")
        output = step.run(job_state.job_dir, config, job_state)
        step.mark_done(job_state.job_dir)
        job_state.set_step_status(step_id, "done", output=output)

        if getattr(args, "json", False):
            emit_json({
                "type": "step_completed",
                "job_id": job_id,
                "step_id": step_id,
                "output": output
            })
        else:
            console.print(f"[bold green]✓ Step '{step_id}' completed successfully![/bold green]")
    except Exception as e:
        err_msg = str(e)
        job_state.set_step_status(step_id, "failed", error=err_msg)
        if getattr(args, "json", False):
            emit_json({
                "type": "error",
                "step_id": step_id,
                "message": err_msg
            })
        else:
            console.print(f"[bold red]❌ Step '{step_id}' failed:[/bold red] {err_msg}")
        sys.exit(1)


def cmd_delete_step(args, base_config: Dict[str, Any]):
    proj_dir_arg = Path(args.project_dir).resolve() if getattr(args, "project_dir", None) and Path(args.project_dir).is_dir() else None
    workspace_dir, job_id, proj_name = resolve_job_target(args.job_id, project_dir_override=proj_dir_arg)
    job_dir = workspace_dir / job_id

    if not job_dir.exists():
        err_msg = f"Job directory not found: {job_dir}"
        if getattr(args, "json", False):
            emit_json({"type": "error", "message": err_msg})
        else:
            console.print(f"[bold red]Error:[/bold red] {err_msg}")
        sys.exit(1)

    job_state = JobState(workspace=workspace_dir, job_id=job_id)
    affected = job_state.clear_step(args.step_id)

    if getattr(args, "json", False):
        emit_json({
            "type": "step_deleted",
            "job_id": job_id,
            "step_id": args.step_id,
            "affected_steps": affected,
            "status": "success"
        })
    else:
        console.print(f"[bold green]🗑️ Successfully cleared step '[cyan]{args.step_id}[/cyan]' cache for job '[cyan]{job_id}[/cyan]' in project '[cyan]{proj_name}[/cyan]'![/bold green]")
        console.print(f"[bold yellow]Invalidated & cleaned artifact steps:[/bold yellow] {', '.join(affected)}")


def cmd_delete_job(args, base_config: Dict[str, Any]):
    proj_dir_arg = Path(args.project_dir).resolve() if getattr(args, "project_dir", None) and Path(args.project_dir).is_dir() else None
    workspace_dir, job_id, proj_name = resolve_job_target(args.job_id, project_dir_override=proj_dir_arg)
    job_dir = workspace_dir / job_id

    if not job_dir.exists():
        err_msg = f"Job directory not found: {job_dir}"
        if getattr(args, "json", False):
            emit_json({"type": "error", "message": err_msg})
        else:
            console.print(f"[bold red]Error:[/bold red] {err_msg}")
        sys.exit(1)

    job_state = JobState(workspace=workspace_dir, job_id=job_id)
    job_state.delete_job()

    if getattr(args, "json", False):
        emit_json({
            "type": "job_deleted",
            "job_id": job_id,
            "status": "success"
        })
    else:
        console.print(f"[bold green]🗑️ Successfully deleted job workspace '[cyan]{job_id}[/cyan]' from project '[cyan]{proj_name}[/cyan]'![/bold green]")


def main():
    if len(sys.argv) > 1 and sys.argv[1] == "daemon":
        from engine.cli.worker_daemon import main as worker_daemon_main
        raise SystemExit(worker_daemon_main(sys.argv[2:]))

    if len(sys.argv) > 1 and sys.argv[1] == "review":
        install_guardian()
        from engine.features.movie_review.orchestrator import main as movie_review_main
        movie_review_main(sys.argv[2:])
        return

    parser = argparse.ArgumentParser(description="Sub-Video AI Python Sidecar Engine CLI")
    parser.add_argument("--config", default="config.yaml", help="Path to config.yaml")
    parser.add_argument("--json", action="store_true", default=False, help="Emit structured JSON lines output for GUI bridges")

    subparsers = parser.add_subparsers(dest="command", required=True)

    # translate command
    p_trans = subparsers.add_parser("translate", help="Translate single video")
    p_trans.add_argument("input_video", help="Path to input video file (or project_dir)")
    p_trans.add_argument("video_file", nargs="?", default=None, help="Optional video file if first arg is project_dir")
    p_trans.add_argument("-t", "--t", "--duration", dest="duration", type=float, default=None, help="Process only first N seconds")
    p_trans.add_argument("--ocr-only", dest="ocr_only", action="store_true", default=None, help="Force OCR-only hardsub translation")
    p_trans.add_argument("--voice", dest="voice", action="store_true", default=None, help="Force full Voice AI translation with TTS voiceover")
    p_trans.add_argument("--chunk-mins", type=float, default=None, help="Target duration per chunk in minutes")
    p_trans.add_argument("--force-chunk", action="store_true", default=False, help="Force chunking even if video is short (<10 min)")
    p_trans.add_argument("--force-translate", dest="force_translate", action="store_true", default=False, help="Force re-translation even if s08_translation.json exists")
    p_trans.add_argument("--json", action="store_true", default=False, help="Emit JSON lines")

    # translate-long command (Smart Chunker & Resumable Orchestrator)
    p_trans_long = subparsers.add_parser("translate-long", help="Translate long/large video using Smart Chunking & Resume")
    p_trans_long.add_argument("input_video", help="Path to input video file (or project_dir)")
    p_trans_long.add_argument("video_file", nargs="?", default=None, help="Optional video file if first arg is project_dir")
    p_trans_long.add_argument("--chunk-mins", type=float, default=None, help="Target duration per chunk in minutes (e.g. 5, 8, 10)")
    p_trans_long.add_argument("--workers", type=int, default=None, help="Maximum concurrent workers")
    p_trans_long.add_argument("--force-chunk", action="store_true", default=False, help="Force chunking even if video is short (<10 min)")
    p_trans_long.add_argument("--ocr-only", dest="ocr_only", action="store_true", default=None, help="Force OCR-only hardsub translation")
    p_trans_long.add_argument("--voice", dest="voice", action="store_true", default=None, help="Force full Voice AI translation with TTS voiceover")
    p_trans_long.add_argument("--json", action="store_true", default=False, help="Emit JSON lines")

    # merge-long command (Merge Chunks from Manifest & Combine Master Subtitles)
    p_merge = subparsers.add_parser("merge-long", help="Merge long video chunks and master subtitles from manifest")
    p_merge.add_argument("input_video", help="Path to input video file, manifest.json, or project_dir")
    p_merge.add_argument("video_file", nargs="?", default=None, help="Optional video file if first arg is project_dir")
    p_merge.add_argument("--json", action="store_true", default=False, help="Emit JSON lines")

    # resume command
    p_res = subparsers.add_parser("resume", help="Resume failed or interrupted job")
    p_res.add_argument("project_dir", nargs="?", default=None, help="Optional project directory")
    p_res.add_argument("job_id", help="ID of job to resume")
    p_res.add_argument("--json", action="store_true", default=False, help="Emit JSON lines")

    # status command
    p_stat = subparsers.add_parser("status", help="Check job status")
    p_stat.add_argument("project_dir", nargs="?", default=None, help="Optional project directory")
    p_stat.add_argument("job_id", help="ID of job to inspect")
    p_stat.add_argument("--json", action="store_true", default=False, help="Emit JSON lines")

    # run-step command
    p_step = subparsers.add_parser("run-step", help="Run a single step")
    p_step.add_argument("project_dir", nargs="?", default=None, help="Optional project directory")
    p_step.add_argument("job_id", help="ID of job")
    p_step.add_argument("step_id", help="Step ID to run (e.g. s08_translation)")
    p_step.add_argument("--json", action="store_true", default=False, help="Emit JSON lines")

    # delete-step command
    p_del_step = subparsers.add_parser("delete-step", help="Delete cache for a specific step and downstream steps")
    p_del_step.add_argument("project_dir", nargs="?", default=None, help="Optional project directory")
    p_del_step.add_argument("job_id", help="ID of job")
    p_del_step.add_argument("step_id", help="Step ID to invalidate (e.g. s08_translation)")
    p_del_step.add_argument("--json", action="store_true", default=False, help="Emit JSON lines")

    # delete-job command
    p_del_job = subparsers.add_parser("delete-job", help="Delete entire job workspace directory")
    p_del_job.add_argument("project_dir", nargs="?", default=None, help="Optional project directory")
    p_del_job.add_argument("job_id", help="ID of job to delete")
    p_del_job.add_argument("--json", action="store_true", default=False, help="Emit JSON lines")

    # cleanup-orphans command
    p_clean = subparsers.add_parser("cleanup-orphans", help="Find and kill dangling orphan Python/Demucs/FFmpeg processes")
    p_clean.add_argument("--json", action="store_true", default=False, help="Emit JSON lines")

    # review command (AI Movie Review Studio: Phim lẻ & Phim bộ nhiều tập)
    p_review = subparsers.add_parser(
        "review",
        help="AI Movie Review Studio (Phim lẻ & Phim bộ nhiều tập)",
        add_help=False,
    )
    p_review.add_argument("review_args", nargs=argparse.REMAINDER, help="Arguments forwarded to movie review orchestrator")

    # daemon command (Persistent NDJSON JSON-RPC 2.0 Worker Daemon)
    p_daemon = subparsers.add_parser("daemon", help="Run persistent NDJSON JSON-RPC 2.0 worker daemon")
    p_daemon.add_argument("--config", dest="daemon_config", default=None, help="Optional config.yaml path")
    p_daemon.add_argument("--max-models", type=int, default=None, help="Max models retained in ModelLRUCache")

    args = parser.parse_args()
    if args.command == "daemon":
        from engine.cli.worker_daemon import main as worker_daemon_main
        daemon_argv: List[str] = []
        cfg_val = getattr(args, "daemon_config", None) or (args.config if args.config != "config.yaml" else None)
        if cfg_val:
            daemon_argv.extend(["--config", cfg_val])
        if getattr(args, "max_models", None) is not None:
            daemon_argv.extend(["--max-models", str(args.max_models)])
        raise SystemExit(worker_daemon_main(daemon_argv))

    # Install automatic signal & child process killer only for non-daemon CLI commands
    install_guardian()
    config = load_config(Path(args.config))

    # Auto-propagate root --json flag to subcommands
    if getattr(args, "json", False) is True:
        pass

    if args.command == "translate":
        cmd_translate(args, config)
    elif args.command == "translate-long":
        cmd_translate_long(args, config)
    elif args.command == "merge-long":
        cmd_merge_long(args, config)
    elif args.command == "cleanup-orphans":
        count = cleanup_orphaned_processes()
        if getattr(args, "json", False):
            emit_json({"type": "cleanup_completed", "killed_count": count})
        else:
            console.print(f"[bold green]🧹 Đã dọn dẹp sạch {count} tiến trình mồ côi![/bold green]")
    elif args.command == "resume":
        cmd_resume(args, config)
    elif args.command == "status":
        cmd_status(args, config)
    elif args.command == "run-step":
        cmd_run_step(args, config)
    elif args.command == "delete-step":
        cmd_delete_step(args, config)
    elif args.command == "delete-job":
        cmd_delete_job(args, config)
    elif args.command == "review":
        from engine.features.movie_review.orchestrator import main as movie_review_main
        review_argv = list(getattr(args, "review_args", []) or [])
        if getattr(args, "config", None) and "--config" not in review_argv and "-c" not in review_argv:
            review_argv.extend(["--config", args.config])
        movie_review_main(review_argv)


if __name__ == "__main__":
    main()
