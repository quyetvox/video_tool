#!/usr/bin/env python3
"""
Persistent NDJSON JSON-RPC 2.0 Worker Daemon for Sub-Video Python Engine.

Entrypoint:
    python -m engine.cli.worker_daemon [--config <path>] [--max-models <int>]
    python -m engine.cli.main daemon [--config <path>] [--max-models <int>]
"""
from __future__ import annotations

try:
    from engine.paths import ENGINE_DIR as _ENGINE_DIR
except ModuleNotFoundError:
    import sys as _sys
    from pathlib import Path as _P
    _sys.path.insert(0, str(next(p.parent for p in _P(__file__).resolve().parents if p.name == "engine")))
    from engine.paths import ENGINE_DIR as _ENGINE_DIR

import argparse
import asyncio
import atexit
import contextlib
import contextvars
import gc
import json
import os
import queue
import re
import runpy
import signal
import subprocess
import sys
import threading
import time
import traceback
from collections import OrderedDict
from concurrent.futures import Future, ThreadPoolExecutor
from pathlib import Path
from typing import Any, Callable, Dict, List, Optional, Tuple

# Keep environment quiet and deterministic
os.environ.setdefault("PYTHONWARNINGS", "ignore")
os.environ.setdefault("TOKENIZERS_PARALLELISM", "false")
os.environ.setdefault("LOKY_MAX_CPU_COUNT", "1")
os.environ.setdefault("HF_HUB_DISABLE_SYMLINKS_WARNING", "1")
os.environ.setdefault("HF_HUB_DISABLE_IMPLICIT_TOKEN", "1")

ROOT_DIR = _ENGINE_DIR.parent.resolve()
ENGINE_DIR = _ENGINE_DIR.resolve()
if str(ENGINE_DIR) not in sys.path:
    sys.path.insert(0, str(ENGINE_DIR))
if str(ROOT_DIR) not in sys.path:
    sys.path.insert(0, str(ROOT_DIR))


# ─── JSON-RPC 2.0 Error Codes & Exceptions ────────────────────────────────────

JSONRPC_PARSE_ERROR = -32700
JSONRPC_INVALID_REQUEST = -32600
JSONRPC_METHOD_NOT_FOUND = -32601
JSONRPC_INVALID_PARAMS = -32602
JSONRPC_INTERNAL_ERROR = -32603
JSONRPC_CANCELLED_ERROR = -32001
JSONRPC_FILE_NOT_FOUND = -32002
JSONRPC_STEP_OR_BUSY_ERROR = -32003
JSONRPC_SUBPROCESS_ERROR = -32004
JSONRPC_TIMEOUT_ERROR = -32005


class InvalidParamsError(ValueError):
    """Maps to JSON-RPC -32602."""


class MethodNotFoundError(KeyError):
    """Maps to JSON-RPC -32601."""


class StepExecutionError(RuntimeError):
    """Maps to JSON-RPC -32003."""


class BusyJobConflictError(RuntimeError):
    """Maps to JSON-RPC -32003."""


# ─── Model LRU Cache ──────────────────────────────────────────────────────────

class ModelLRUCache:
    """
    Thread-safe bounded LRU cache for heavy ML models (Demucs, Whisper, MLX Whisper).
    Key format: f"{category}:{model_id}:{device}".
    """

    def __init__(self, max_models: int = 2) -> None:
        self._max_models = max(1, int(max_models))
        self._lock = threading.RLock()
        self._entries: OrderedDict[str, Tuple[Any, Optional[Callable[[Any], None]]]] = OrderedDict()

    @staticmethod
    def make_key(category: str, model_id: str, device: str) -> str:
        return f"{category}:{model_id}:{device}"

    @property
    def max_models(self) -> int:
        with self._lock:
            return self._max_models

    def set_max_models(self, max_models: int) -> None:
        evicted: List[Tuple[Any, Optional[Callable[[Any], None]]]] = []
        with self._lock:
            self._max_models = max(1, int(max_models))
            while len(self._entries) > self._max_models:
                _, item = self._entries.popitem(last=False)
                evicted.append(item)
        if evicted:
            self._release_items(evicted)

    def get(self, category: str, model_id: str, device: str) -> Optional[Any]:
        key = self.make_key(category, model_id, device)
        with self._lock:
            if key not in self._entries:
                return None
            self._entries.move_to_end(key)
            return self._entries[key][0]

    def put(
        self,
        category: str,
        model_id: str,
        device: str,
        model_ref: Any,
        on_evict: Optional[Callable[[Any], None]] = None,
    ) -> Any:
        key = self.make_key(category, model_id, device)
        evicted: List[Tuple[Any, Optional[Callable[[Any], None]]]] = []
        with self._lock:
            if key in self._entries:
                old_ref, old_cb = self._entries.pop(key)
                if old_ref is not model_ref:
                    evicted.append((old_ref, old_cb))
            self._entries[key] = (model_ref, on_evict)
            self._entries.move_to_end(key)
            while len(self._entries) > self._max_models:
                _, item = self._entries.popitem(last=False)
                evicted.append(item)
        if evicted:
            self._release_items(evicted)
        return model_ref

    def get_or_load(
        self,
        category: str,
        model_id: str,
        device: str,
        loader_fn: Callable[[], Any],
        on_evict: Optional[Callable[[Any], None]] = None,
    ) -> Any:
        existing = self.get(category, model_id, device)
        if existing is not None:
            return existing
        loaded = loader_fn()
        return self.put(category, model_id, device, loaded, on_evict=on_evict)

    def evict_category(self, category: str) -> int:
        prefix = f"{category}:"
        evicted: List[Tuple[Any, Optional[Callable[[Any], None]]]] = []
        with self._lock:
            for k in [k for k in self._entries.keys() if k.startswith(prefix)]:
                evicted.append(self._entries.pop(k))
        count = len(evicted)
        if evicted:
            self._release_items(evicted)
        return count

    def clear(self) -> int:
        evicted: List[Tuple[Any, Optional[Callable[[Any], None]]]] = []
        with self._lock:
            while self._entries:
                _, item = self._entries.popitem(last=False)
                evicted.append(item)
        count = len(evicted)
        if evicted:
            self._release_items(evicted)
        return count

    def keys(self) -> List[str]:
        with self._lock:
            return list(self._entries.keys())

    def __len__(self) -> int:
        with self._lock:
            return len(self._entries)

    @staticmethod
    def _release_backend_caches() -> None:
        gc.collect()
        # Only touch already-imported backends to avoid unnecessary heavy imports
        torch_mod = sys.modules.get("torch")
        if torch_mod is not None:
            try:
                if hasattr(torch_mod, "mps") and hasattr(torch_mod.mps, "empty_cache"):
                    if hasattr(torch_mod.backends, "mps") and torch_mod.backends.mps.is_available():
                        torch_mod.mps.empty_cache()
            except Exception:
                pass
            try:
                if hasattr(torch_mod, "cuda") and torch_mod.cuda.is_available():
                    torch_mod.cuda.empty_cache()
            except Exception:
                pass

        mlx_core = sys.modules.get("mlx.core")
        if mlx_core is not None:
            try:
                if hasattr(mlx_core, "metal") and hasattr(mlx_core.metal, "clear_cache"):
                    mlx_core.metal.clear_cache()
                elif hasattr(mlx_core, "clear_cache"):
                    mlx_core.clear_cache()
            except Exception:
                pass

    @classmethod
    def _release_items(cls, items: List[Tuple[Any, Optional[Callable[[Any], None]]]]) -> None:
        for ref, cb in items:
            try:
                if cb is not None:
                    cb(ref)
            except Exception:
                pass
            try:
                del ref
            except Exception:
                pass
        items.clear()
        cls._release_backend_caches()


_MODEL_CACHE_LOCK = threading.Lock()
_MODEL_CACHE: Optional[ModelLRUCache] = None


def get_model_cache(max_models: Optional[int] = None) -> ModelLRUCache:
    """Returns process-wide singleton ModelLRUCache."""
    global _MODEL_CACHE
    with _MODEL_CACHE_LOCK:
        if _MODEL_CACHE is None:
            env_val = os.environ.get("SUBVIDEO_DAEMON_MAX_MODELS", "2")
            try:
                default_max = max(1, int(env_val))
            except (ValueError, TypeError):
                default_max = 2
            _MODEL_CACHE = ModelLRUCache(max_models=max_models if max_models is not None else default_max)
        elif max_models is not None:
            _MODEL_CACHE.set_max_models(max_models)
        return _MODEL_CACHE


def evict_models_if_low_memory(threshold_gb: float = 2.0) -> int:
    """Evicts cached models before heavy encode/inpaint if available RAM is low."""
    cache = get_model_cache()
    if len(cache) == 0:
        return 0
    try:
        from engine.shared.resource_guard import ResourceGuard
        _, avail_ram = ResourceGuard.get_system_ram_gb()
        if avail_ram < threshold_gb or not ResourceGuard.check_memory_threshold(threshold_gb):
            return cache.clear()
    except Exception:
        pass
    return 0


# ─── Stream Routing & NDJSON Framing ──────────────────────────────────────────

_DAEMON_RAW_STDIN = None
_DAEMON_RAW_STDOUT = None
_DAEMON_RAW_STDERR = None
_STDIO_BOOTSTRAPPED = False
_STDOUT_WRITE_LOCK = threading.Lock()
_STDERR_WRITE_LOCK = threading.Lock()

_PROGRESS_LINE_RE = re.compile(r"^PROGRESS:\s*([0-9]+(?:\.[0-9]+)?)%(.*)$")
_PROGRESS_EVENT_TYPES = {
    "job_started",
    "step_status",
    "step_started",
    "step_completed",
    "job_completed",
    "long_video_initialized",
    "long_video_progress",
    "long_video_completed",
    "progress",
}


class _RequestStreamContext:
    def __init__(self, request_id: Any, job_id: str = "") -> None:
        self.request_id = request_id
        self.job_id = job_id
        self._lock = threading.Lock()
        self._buffers: Dict[str, str] = {"stdout": "", "stderr": ""}
        self.stdout_lines: List[str] = []
        self.stderr_lines: List[str] = []
        self.stderr_tail: List[str] = []

    def write(self, stream_name: str, text: str) -> None:
        if not text:
            return
        lines_to_emit: List[str] = []
        with self._lock:
            buf = self._buffers[stream_name] + text.replace("\r\n", "\n").replace("\r", "\n")
            while "\n" in buf:
                line, buf = buf.split("\n", 1)
                if line:
                    lines_to_emit.append(line)
            self._buffers[stream_name] = buf
        for line in lines_to_emit:
            self._dispatch_line(stream_name, line)

    def flush(self, stream_name: Optional[str] = None) -> None:
        targets = [stream_name] if stream_name else ["stdout", "stderr"]
        lines_to_emit: List[Tuple[str, str]] = []
        with self._lock:
            for name in targets:
                rem = self._buffers.get(name, "")
                if rem.strip():
                    lines_to_emit.append((name, rem.strip()))
                self._buffers[name] = ""
        for name, line in lines_to_emit:
            self._dispatch_line(name, line)

    def _dispatch_line(self, stream_name: str, line: str) -> None:
        stripped = line.strip()
        if not stripped:
            return

        if stream_name == "stdout":
            with self._lock:
                self.stdout_lines.append(stripped)
                if len(self.stdout_lines) > 500:
                    self.stdout_lines = self.stdout_lines[-500:]
        elif stream_name == "stderr":
            with self._lock:
                self.stderr_lines.append(stripped)
                if len(self.stderr_lines) > 500:
                    self.stderr_lines = self.stderr_lines[-500:]
                self.stderr_tail.append(stripped)
                if len(self.stderr_tail) > 50:
                    self.stderr_tail = self.stderr_tail[-50:]

        if stream_name == "stdout" and stripped.startswith("{") and stripped.endswith("}"):
            try:
                obj = json.loads(stripped)
                if isinstance(obj, dict) and "type" in obj:
                    ev_type = str(obj.get("type", ""))
                    payload: Dict[str, Any] = {"request_id": self.request_id}
                    if self.job_id and "job_id" not in obj:
                        payload["job_id"] = self.job_id
                    payload.update(obj)
                    if ev_type == "log":
                        _emit_notification("event.log", payload)
                    elif ev_type in _PROGRESS_EVENT_TYPES:
                        _emit_notification("event.progress", payload)
                    else:
                        _emit_notification("event.progress", payload)
                    return
            except Exception:
                pass

        if stream_name == "stdout":
            m = _PROGRESS_LINE_RE.match(stripped)
            if m:
                pct = float(m.group(1))
                detail = m.group(2).strip(" |")
                payload = {
                    "request_id": self.request_id,
                    "type": "progress",
                    "percent": pct,
                    "progress": round(pct / 100.0, 4),
                    "message": stripped,
                }
                if detail:
                    payload["detail"] = detail
                if self.job_id:
                    payload["job_id"] = self.job_id
                _emit_notification("event.progress", payload)
                return

        log_payload: Dict[str, Any] = {
            "request_id": self.request_id,
            "level": "stderr" if stream_name == "stderr" else "info",
            "message": stripped,
        }
        if self.job_id:
            log_payload["job_id"] = self.job_id
        _emit_notification("event.log", log_payload)


_REQUEST_STREAM_CTX: contextvars.ContextVar[Optional[_RequestStreamContext]] = contextvars.ContextVar(
    "_REQUEST_STREAM_CTX",
    default=None,
)


class _ThreadLocalStreamRouter:
    """Routes sys.stdout / sys.stderr per-request via ContextVar, preventing raw stdout pollution."""

    def __init__(self, is_stderr: bool = False) -> None:
        self._is_stderr = is_stderr
        self._stream_name = "stderr" if is_stderr else "stdout"
        self.encoding = "utf-8"
        self.errors = "replace"

    def write(self, data: Any) -> int:
        if data is None:
            return 0
        text = data if isinstance(data, str) else str(data)
        ctx = _REQUEST_STREAM_CTX.get()
        if ctx is not None:
            ctx.write(self._stream_name, text)
            return len(text)

        # Unscoped prints (e.g. startup/background logs) NEVER touch _DAEMON_RAW_STDOUT
        target = _DAEMON_RAW_STDERR
        if target is not None:
            with _STDERR_WRITE_LOCK:
                try:
                    target.write(text)
                    target.flush()
                except Exception:
                    pass
        return len(text)

    def writelines(self, lines: Any) -> None:
        for line in lines:
            self.write(line)

    def flush(self) -> None:
        ctx = _REQUEST_STREAM_CTX.get()
        if ctx is not None:
            ctx.flush(self._stream_name)
        elif _DAEMON_RAW_STDERR is not None:
            with _STDERR_WRITE_LOCK:
                try:
                    _DAEMON_RAW_STDERR.flush()
                except Exception:
                    pass

    def isatty(self) -> bool:
        return False

    def writable(self) -> bool:
        return True

    def readable(self) -> bool:
        return False

    def seekable(self) -> bool:
        return False


def _bootstrap_daemon_stdio() -> None:
    """
    CRITICAL bootstrap order:
    1. Reconfigure stdin/stdout/stderr for UTF-8 line buffering.
    2. Capture _DAEMON_RAW_STDOUT / _DAEMON_RAW_STDERR.
    3. Install _ThreadLocalStreamRouter BEFORE importing rich, main, or pipeline_runner.
    """
    global _DAEMON_RAW_STDIN, _DAEMON_RAW_STDOUT, _DAEMON_RAW_STDERR, _STDIO_BOOTSTRAPPED
    if _STDIO_BOOTSTRAPPED:
        return

    for stream in (sys.stdin, sys.stdout, sys.stderr):
        if stream is not None and hasattr(stream, "reconfigure"):
            try:
                stream.reconfigure(encoding="utf-8", errors="replace", line_buffering=True)
            except Exception:
                pass

    _DAEMON_RAW_STDIN = sys.stdin
    _DAEMON_RAW_STDOUT = sys.stdout
    _DAEMON_RAW_STDERR = sys.stderr

    sys.stdout = _ThreadLocalStreamRouter(is_stderr=False)  # type: ignore[assignment]
    sys.stderr = _ThreadLocalStreamRouter(is_stderr=True)   # type: ignore[assignment]
    _STDIO_BOOTSTRAPPED = True


def _emit_frame(payload: Dict[str, Any]) -> None:
    out = _DAEMON_RAW_STDOUT if _DAEMON_RAW_STDOUT is not None else sys.stdout
    line = json.dumps(payload, ensure_ascii=False, default=str) + "\n"
    with _STDOUT_WRITE_LOCK:
        out.write(line)
        out.flush()


def _emit_notification(method: str, params: Dict[str, Any]) -> None:
    _emit_frame({"jsonrpc": "2.0", "method": method, "params": params})


def _emit_response(req_id: Any, result: Any) -> None:
    _emit_frame({"jsonrpc": "2.0", "id": req_id, "result": result})


def _emit_error(req_id: Any, code: int, message: str, data: Any = None) -> None:
    err: Dict[str, Any] = {"code": code, "message": message}
    if data is not None:
        err["data"] = data
    _emit_frame({"jsonrpc": "2.0", "id": req_id, "error": err})


# ─── Scheduling, Cancellation & Lifecycle State ──────────────────────────────

FAST_METHODS = {
    "ping",
    "health",
    "cancel",
    "shutdown",
    "status",
    "probe",
    "delete_step",
    "delete_job",
    "cleanup_orphans",
}
QUEUE_METHODS = {
    "translate",
    "translate_long",
    "resume",
    "merge_long",
    "run_step",
    "review",
    "run_script",
}
EXECUTION_METHODS = QUEUE_METHODS | {"media_link", "tts_preview"}

_START_TIME = time.monotonic()
_DAEMON_CONFIG_PATH: Optional[Path] = None
_SCRIPT_ARGV_LOCK = threading.Lock()
_CACHED_VERSION: Optional[str] = None


def _get_daemon_version() -> str:
    global _CACHED_VERSION
    if _CACHED_VERSION is not None:
        return _CACHED_VERSION
    for candidate in (_ENGINE_DIR.parent / "VERSION", ROOT_DIR / "py_engine" / "VERSION", ROOT_DIR / "VERSION"):
        try:
            if candidate.is_file():
                val = candidate.read_text(encoding="utf-8").strip()
                if val:
                    _CACHED_VERSION = val
                    return val
        except Exception:
            pass
    _CACHED_VERSION = "0.0.0"
    return _CACHED_VERSION


class _DaemonRuntime:
    def __init__(self) -> None:
        self.fast_executor = ThreadPoolExecutor(max_workers=4, thread_name_prefix="daemon_fast")
        self.task_queue: "queue.Queue[Optional[Tuple[Any, bool, str, Dict[str, Any], Any]]]" = queue.Queue()
        self.shutdown_event = threading.Event()
        self.accepting_requests = True

        self._lock = threading.RLock()
        self._tokens_by_req: Dict[str, Any] = {}
        self._tokens_by_job: Dict[str, List[Any]] = {}
        self._req_ids_by_token: Dict[int, str] = {}
        self._active_jobs: Dict[str, int] = {}
        self._fast_futures: set[Future] = set()
        self._queue_thread: Optional[threading.Thread] = None

    def start(self) -> None:
        if self._queue_thread is None:
            self._queue_thread = threading.Thread(
                target=self._queue_worker_loop,
                name="daemon_queue_worker",
                daemon=True,
            )
            self._queue_thread.start()

    def register_token(self, req_id: Any, job_id: str, token: Any, bind_job: bool = True) -> None:
        with self._lock:
            if req_id is not None:
                req_key = str(req_id)
                self._tokens_by_req[req_key] = token
                self._req_ids_by_token[id(token)] = req_key
            if bind_job and job_id:
                lst = self._tokens_by_job.setdefault(job_id, [])
                if token not in lst:
                    lst.append(token)

    def unregister_token(self, req_id: Any, job_id: str, token: Any) -> None:
        with self._lock:
            if req_id is not None and self._tokens_by_req.get(str(req_id)) is token:
                self._tokens_by_req.pop(str(req_id), None)
            self._req_ids_by_token.pop(id(token), None)
            if job_id and job_id in self._tokens_by_job:
                lst = [t for t in self._tokens_by_job[job_id] if t is not token]
                if lst:
                    self._tokens_by_job[job_id] = lst
                else:
                    self._tokens_by_job.pop(job_id, None)

    def mark_job_active(self, job_id: str) -> None:
        if not job_id:
            return
        with self._lock:
            self._active_jobs[job_id] = self._active_jobs.get(job_id, 0) + 1

    def unmark_job_active(self, job_id: str) -> None:
        if not job_id:
            return
        with self._lock:
            val = self._active_jobs.get(job_id, 0) - 1
            if val <= 0:
                self._active_jobs.pop(job_id, None)
            else:
                self._active_jobs[job_id] = val

    def get_active_jobs(self) -> List[str]:
        active = set()
        with self._lock:
            active.update(self._active_jobs.keys())
        try:
            from engine.core.job_state import _ACTIVE_JOBS_BY_ID, _ACTIVE_JOBS_LOCK
            with _ACTIVE_JOBS_LOCK:
                active.update(k for k, v in _ACTIVE_JOBS_BY_ID.items() if v > 0)
        except Exception:
            pass
        return sorted(active)

    def cancel_target(
        self,
        request_id: Any = None,
        job_id: Optional[str] = None,
        all_active: bool = False,
        exclude_req_id: Any = None,
    ) -> Tuple[bool, List[str]]:
        tokens: List[Any] = []
        seen_ids: set[int] = set()
        cancelled_req_ids: List[str] = []
        exclude_key = str(exclude_req_id) if exclude_req_id is not None else None

        def _add_token(tok: Any) -> None:
            if tok is None or id(tok) in seen_ids:
                return
            req_key = self._req_ids_by_token.get(id(tok))
            if exclude_key is not None and req_key == exclude_key:
                return
            seen_ids.add(id(tok))
            tokens.append(tok)
            if req_key is not None:
                cancelled_req_ids.append(req_key)

        with self._lock:
            if all_active:
                for tok in self._tokens_by_req.values():
                    _add_token(tok)
                for lst in self._tokens_by_job.values():
                    for tok in lst:
                        _add_token(tok)
            else:
                if request_id is not None:
                    _add_token(self._tokens_by_req.get(str(request_id)))
                if job_id:
                    for tok in self._tokens_by_job.get(job_id, ()):
                        _add_token(tok)
        for tok in tokens:
            try:
                tok.cancel()
            except Exception:
                pass
        return len(tokens) > 0, cancelled_req_ids

    def cancel_all(self) -> None:
        with self._lock:
            all_toks: List[Any] = list(self._tokens_by_req.values())
            for lst in self._tokens_by_job.values():
                all_toks.extend(lst)
            tokens = list({id(t): t for t in all_toks}.values())
        for tok in tokens:
            try:
                tok.cancel()
            except Exception:
                pass

    def track_fast_future(self, fut: Future) -> None:
        with self._lock:
            self._fast_futures.add(fut)
        fut.add_done_callback(lambda f: self._untrack_fast_future(f))

    def _untrack_fast_future(self, fut: Future) -> None:
        with self._lock:
            self._fast_futures.discard(fut)

    def wait_drained(self, timeout: float = 30.0) -> None:
        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            with self._lock:
                pending_fast = [f for f in self._fast_futures if not f.done()]
            if not pending_fast and self.task_queue.unfinished_tasks == 0:
                break
            time.sleep(0.02)

    def stop(self, cancel_active: bool = False, timeout: float = 5.0) -> None:
        self.accepting_requests = False
        if cancel_active:
            self.cancel_all()
        self.shutdown_event.set()
        self.task_queue.put(None)
        if self._queue_thread is not None and self._queue_thread.is_alive():
            self._queue_thread.join(timeout=timeout)
        self.fast_executor.shutdown(wait=not cancel_active)

    def _queue_worker_loop(self) -> None:
        while True:
            item = self.task_queue.get()
            if item is None:
                self.task_queue.task_done()
                break
            req_id, has_id, method, params, token = item
            try:
                _execute_rpc(req_id, method, params, token=token, runtime=self, has_id=has_id)
            finally:
                self.task_queue.task_done()


_RUNTIME: Optional[_DaemonRuntime] = None


def _is_fast_lane(method: str, params: Dict[str, Any]) -> bool:
    if method in FAST_METHODS:
        return True
    if method == "media_link":
        action = str(params.get("action") or "probe").strip().lower()
        return action == "probe"
    if method == "tts_preview":
        action = str(params.get("action") or "preview_segment").strip().lower() or "preview_segment"
        return action in {"get_voices", "split_script", "import_narration", "preview_segment", "clear_cache"}
    return False


def _is_known_method(method: str) -> bool:
    return method in FAST_METHODS or method in QUEUE_METHODS or method in {"media_link", "tts_preview"}


# ─── Helpers for Resolution & Execution ───────────────────────────────────────

def _require_str(params: Dict[str, Any], key: str, aliases: Tuple[str, ...] = ()) -> str:
    for k in (key, *aliases):
        val = params.get(k)
        if isinstance(val, str) and val.strip():
            return val.strip()
    raise InvalidParamsError(f"Missing required string parameter: '{key}'")


def _optional_path(val: Any) -> Optional[Path]:
    if isinstance(val, str) and val.strip():
        return Path(val.strip()).resolve()
    return None


def _apply_config_overrides(config: Any, params: Dict[str, Any]) -> Any:
    from engine.core.config_adapter import wrap_config
    cfg = wrap_config(dict(config) if config else {})
    if isinstance(params.get("config"), dict):
        cfg.deep_merge(params["config"])
    if isinstance(params.get("config_override"), dict):
        cfg.deep_merge(params["config_override"])
    if params.get("ocr_only") is True:
        cfg["ocr_only"] = True
    elif params.get("voice") is True:
        cfg["ocr_only"] = False
    if params.get("force_translate"):
        cfg["force_translate"] = True
    if params.get("duration") is not None:
        try:
            dur = float(params["duration"])
            if dur > 0:
                cfg["duration"] = dur
        except (TypeError, ValueError) as e:
            raise InvalidParamsError(f"Invalid duration: {e}") from e
    return cfg


def _load_base_config(config_path: Optional[Path] = None) -> Any:
    from engine.cli.main import load_config
    cfg_p = config_path or _DAEMON_CONFIG_PATH or (ROOT_DIR / "config.yaml")
    return load_config(cfg_p)


def _infer_job_id(method: str, params: Dict[str, Any]) -> str:
    if isinstance(params.get("job_id"), str) and params["job_id"].strip():
        return params["job_id"].strip()
    raw_video = params.get("input_video") or params.get("video_path") or params.get("path")
    if method in ("translate", "translate_long", "merge_long") and isinstance(raw_video, str) and raw_video.strip():
        from engine.core.project_manager import ProjectManager
        base_id = ProjectManager.get_job_id(raw_video.strip())
        if method == "translate":
            dur = params.get("duration")
            if dur is not None:
                try:
                    if float(dur) > 0:
                        return f"{base_id}_{int(float(dur))}s"
                except Exception:
                    pass
        return base_id
    return ""


# ─── RPC Handlers ─────────────────────────────────────────────────────────────

def _handle_ping(params: Dict[str, Any], runtime: _DaemonRuntime) -> Dict[str, Any]:
    q_size = runtime.task_queue.qsize()
    return {
        "status": "ok",
        "pid": os.getpid(),
        "version": _get_daemon_version(),
        "uptime_sec": round(time.monotonic() - _START_TIME, 3),
        "platform": sys.platform,
        "cached_models": get_model_cache().keys(),
        "active_jobs": runtime.get_active_jobs(),
        "queued_jobs": q_size,
        "queue_size": q_size,
    }


def _handle_cancel(params: Dict[str, Any], runtime: _DaemonRuntime, req_ctx: Optional[_RequestStreamContext] = None) -> Dict[str, Any]:
    target_req_id = params.get("request_id")
    if target_req_id is None:
        target_req_id = params.get("target_id")
    if target_req_id is None and "id" in params:
        target_req_id = params.get("id")
    job_id = params.get("job_id")
    cancel_all_flag = bool(params.get("all", False))
    if target_req_id is None and not job_id and not cancel_all_flag:
        raise InvalidParamsError("cancel requires 'request_id', 'job_id', or 'all=True'")
    cancelled, cancelled_ids = runtime.cancel_target(
        request_id=target_req_id,
        job_id=str(job_id) if job_id else None,
        all_active=cancel_all_flag,
        exclude_req_id=req_ctx.request_id if req_ctx is not None else None,
    )
    return {
        "cancelled": cancelled,
        "cancelled_request_ids": cancelled_ids,
        "request_id": target_req_id,
        "job_id": job_id,
    }


def _handle_shutdown(params: Dict[str, Any], runtime: _DaemonRuntime) -> Dict[str, Any]:
    cancel_active = bool(params.get("force", True))
    runtime.accepting_requests = False
    if cancel_active:
        runtime.cancel_all()
    runtime.shutdown_event.set()
    return {"status": "shutting_down", "ok": True}


def _handle_status(params: Dict[str, Any]) -> Dict[str, Any]:
    from engine.cli.main import resolve_job_target
    from engine.core.job_state import JobState

    raw_job_id = _require_str(params, "job_id")
    proj_dir = _optional_path(params.get("project_dir"))
    if proj_dir is not None and not proj_dir.is_dir():
        proj_dir = None

    workspace_dir, job_id, _ = resolve_job_target(raw_job_id, project_dir_override=proj_dir)
    job_dir = workspace_dir / job_id
    if not job_dir.exists():
        return {
            "type": "status_result",
            "job_id": job_id,
            "status": "not_found",
            "steps": {},
        }

    job_state = JobState(workspace=workspace_dir, job_id=job_id)
    return {
        "type": "status_result",
        "job_id": job_state.job_id,
        "status": job_state.data.get("status", "pending"),
        "steps": job_state.data.get("steps", {}),
        "video_info": job_state.data.get("video_info", {}),
    }


def _handle_delete_step(params: Dict[str, Any]) -> Dict[str, Any]:
    from engine.cli.main import resolve_job_target
    from engine.core.job_state import JobState, get_job_lock, is_job_active

    raw_job_id = _require_str(params, "job_id")
    step_id = _require_str(params, "step_id")
    proj_dir = _optional_path(params.get("project_dir"))
    if proj_dir is not None and not proj_dir.is_dir():
        proj_dir = None

    workspace_dir, job_id, _ = resolve_job_target(raw_job_id, project_dir_override=proj_dir)
    job_dir = workspace_dir / job_id

    with get_job_lock(job_dir):
        if is_job_active(job_id=job_id, job_dir=job_dir):
            raise BusyJobConflictError(f"Job '{job_id}' is currently running")
        if not job_dir.exists():
            raise FileNotFoundError(f"Job directory not found: {job_dir}")

        job_state = JobState(workspace=workspace_dir, job_id=job_id)
        affected = job_state.clear_step(step_id)
    return {
        "type": "step_deleted",
        "job_id": job_id,
        "step_id": step_id,
        "affected_steps": affected,
        "status": "success",
    }


def _handle_delete_job(params: Dict[str, Any]) -> Dict[str, Any]:
    from engine.cli.main import resolve_job_target
    from engine.core.job_state import JobState, get_job_lock, is_job_active

    raw_job_id = _require_str(params, "job_id")
    proj_dir = _optional_path(params.get("project_dir"))
    if proj_dir is not None and not proj_dir.is_dir():
        proj_dir = None

    workspace_dir, job_id, _ = resolve_job_target(raw_job_id, project_dir_override=proj_dir)
    job_dir = workspace_dir / job_id

    with get_job_lock(job_dir):
        if is_job_active(job_id=job_id, job_dir=job_dir):
            raise BusyJobConflictError(f"Job '{job_id}' is currently running")
        if not job_dir.exists():
            raise FileNotFoundError(f"Job directory not found: {job_dir}")

        job_state = JobState(workspace=workspace_dir, job_id=job_id)
        job_state.delete_job()
    return {
        "type": "job_deleted",
        "job_id": job_id,
        "status": "success",
    }


def _handle_cleanup_orphans(params: Dict[str, Any]) -> Dict[str, Any]:
    from engine.shared.process_guardian import cleanup_orphaned_processes
    keyword = str(params.get("project_root_keyword") or "Sub-Video")
    killed = cleanup_orphaned_processes(project_root_keyword=keyword)
    return {"type": "cleanup_completed", "killed_count": killed}


_PROBE_CACHE_LOCK = threading.Lock()
_PROBE_CACHE: OrderedDict[Tuple[str, int, int], Dict[str, Any]] = OrderedDict()


def _parse_fps_str(val: Any, default: float = 24.0) -> float:
    if isinstance(val, (int, float)) and val > 0:
        return float(val)
    if isinstance(val, str) and val.strip():
        s = val.strip()
        if "/" in s:
            parts = s.split("/", 1)
            try:
                num = float(parts[0])
                den = float(parts[1])
                if den > 0 and num > 0:
                    return round(num / den, 4)
            except (TypeError, ValueError):
                return default
        else:
            try:
                f = float(s)
                if f > 0:
                    return f
            except (TypeError, ValueError):
                return default
    return default


def _handle_probe(params: Dict[str, Any]) -> Dict[str, Any]:
    url = params.get("url")
    if isinstance(url, str) and url.strip():
        from engine.features.downloader.media_link_tool import probe_url
        return probe_url(url.strip())

    raw_path = _require_str(params, "video_path", aliases=("path", "input_video"))
    video_path = Path(raw_path).resolve()
    if not video_path.exists():
        raise FileNotFoundError(f"File not found: {video_path}")

    st = video_path.stat()
    if params.get("metadata_only", False):
        return {
            "success": True,
            "file": str(video_path),
            "filename": video_path.name,
            "size_bytes": st.st_size,
            "mtime": st.st_mtime,
        }

    cache_key = (str(video_path), st.st_mtime_ns, st.st_size)
    probe_info: Optional[Dict[str, Any]] = None
    if params.get("fast", False) and not params.get("detailed", False):
        with _PROBE_CACHE_LOCK:
            cached = _PROBE_CACHE.get(cache_key)
            if cached is not None:
                _PROBE_CACHE.move_to_end(cache_key)
                probe_info = cached

    if probe_info is None:
        from engine.shared.ffmpeg_utils import FFmpegUtils
        probe_info = FFmpegUtils.probe(video_path)
        with _PROBE_CACHE_LOCK:
            _PROBE_CACHE[cache_key] = probe_info
            _PROBE_CACHE.move_to_end(cache_key)
            while len(_PROBE_CACHE) > 64:
                _PROBE_CACHE.popitem(last=False)

    streams = probe_info.get("streams", []) or []
    fmt = probe_info.get("format", {}) or {}
    video_stream = next((s for s in streams if s.get("codec_type") == "video"), None)
    audio_streams = [s for s in streams if s.get("codec_type") == "audio"]
    sub_streams = [s for s in streams if s.get("codec_type") == "subtitle"]

    try:
        full_duration = float(fmt.get("duration") or (video_stream.get("duration") if video_stream else 0) or 0.0)
    except (TypeError, ValueError):
        full_duration = 0.0
    try:
        size_bytes = int(fmt.get("size") or st.st_size)
    except (TypeError, ValueError):
        size_bytes = st.st_size
    fps = _parse_fps_str(
        (video_stream.get("r_frame_rate") or video_stream.get("avg_frame_rate")) if video_stream else None,
        default=24.0,
    )
    width = int(video_stream.get("width", 0)) if video_stream and video_stream.get("width") else 0
    height = int(video_stream.get("height", 0)) if video_stream and video_stream.get("height") else 0

    summary: Dict[str, Any] = {
        "success": True,
        "duration": full_duration,
        "full_duration": full_duration,
        "size_bytes": size_bytes,
        "fps": fps,
        "width": width,
        "height": height,
        "has_audio": len(audio_streams) > 0,
        "has_embedded_subtitles": len(sub_streams) > 0,
        "subtitle_count": len(sub_streams),
        "streams": streams,
        "format": fmt,
    }

    if params.get("detailed", False):
        from engine.media_tools import analyze_video
        data = analyze_video.analyze_video(video_path, probe_info)
        if params.get("with_recommendations", False):
            data["recommendations"] = analyze_video.analyze_optimization(data)
        merged = dict(summary)
        for k, v in data.items():
            if k == "duration":
                merged["duration_formatted"] = v
            else:
                merged[k] = v
        return merged

    return summary


def _handle_media_link(params: Dict[str, Any]) -> Dict[str, Any]:
    action = str(params.get("action") or "probe").strip().lower()
    url = params.get("url")
    if not isinstance(url, str):
        raise InvalidParamsError("Missing required string parameter: 'url'")

    clean_url = url.strip()
    if action == "probe":
        if not clean_url or not clean_url.startswith("http"):
            return {
                "success": False,
                "error": "URL không hợp lệ (phải bắt đầu bằng http:// hoặc https://)",
            }
        from engine.features.downloader import media_link_tool
        return media_link_tool.probe_url(clean_url)
    elif action == "download":
        from engine.features.downloader import media_link_tool
        out_dir = _require_str(params, "out_dir", aliases=("output_dir",))
        filename = params.get("filename")
        return media_link_tool.download_url(
            url=clean_url,
            out_dir=out_dir,
            custom_filename=str(filename) if filename else None,
        )
    else:
        raise InvalidParamsError(f"Unsupported media_link action: '{action}'")


def _handle_tts_preview(params: Dict[str, Any]) -> Dict[str, Any]:
    from engine.features.tts_studio import tts_studio_tool
    from engine.features.tts_studio.tts_cache_manager import TTS_CACHE_LOCK, auto_clean_tts_cache

    action = str(params.get("action") or "preview_segment").strip().lower() or "preview_segment"

    if action == "get_voices":
        return {"success": True, "voices": tts_studio_tool.get_all_voices()}

    if action in ("split_script", "import_narration"):
        text = str(params.get("text") or "")
        input_json = str(params.get("input_json") or "")
        if not text and input_json and os.path.exists(input_json):
            with open(input_json, "r", encoding="utf-8") as f:
                text = f.read()
        speed = float(params.get("speed", 1.0))
        pause_sec = float(params.get("pause", params.get("pause_sec", 0.35)))
        segments = tts_studio_tool.split_script_into_segments(text, speed=speed, pause_sec=pause_sec)
        return {"success": True, "total_segments": len(segments), "segments": segments}

    if action == "preview_segment":
        text = str(params.get("text") or "").strip()
        if not text:
            raise InvalidParamsError("preview_segment requires non-empty 'text'")
        voice = str(params.get("voice") or "en-US-JennyNeural")
        speed = float(params.get("speed", 1.0))
        pitch = int(params.get("pitch", 0))
        out_audio_raw = params.get("output_audio")
        out_p = Path(out_audio_raw) if out_audio_raw else None
        out_file, dur, ok = asyncio.run(
            tts_studio_tool.synth_segment_async(
                text=text,
                voice=voice,
                speed=speed,
                pitch=pitch,
                output_path=out_p,
            )
        )
        if ok and out_file.exists():
            return {"success": True, "audio_path": str(out_file), "duration": round(dur, 3)}
        raise StepExecutionError("Lỗi sinh audio preview")

    if action == "clear_cache":
        with TTS_CACHE_LOCK:
            deleted, freed = auto_clean_tts_cache(force_all=True)
        return {
            "success": True,
            "deleted_files": deleted,
            "freed_mb": round(freed / (1024 * 1024), 2),
        }

    if action == "render_full":
        segments = params.get("segments")
        data: Dict[str, Any] = {}
        input_json = str(params.get("input_json") or "")
        if segments is None:
            if not input_json or not os.path.exists(input_json):
                raise InvalidParamsError("render_full requires 'segments' or existing 'input_json'")
            with open(input_json, "r", encoding="utf-8") as f:
                raw_content = f.read()
            try:
                parsed = json.loads(raw_content)
                if isinstance(parsed, dict):
                    data = parsed
            except Exception:
                parsed = None
            if isinstance(parsed, dict) and "segments" in parsed:
                segments = parsed.get("segments", [])
            else:
                segments = tts_studio_tool.split_script_into_segments(
                    raw_content,
                    speed=float(params.get("speed", 1.0)),
                    pause_sec=float(params.get("pause", 0.35)),
                )

        default_voice = str(params.get("default_voice") or data.get("default_voice") or params.get("voice") or "en-US-JennyNeural")
        default_speed = float(params.get("default_speed") or data.get("default_speed") or params.get("speed") or 1.0)
        default_pitch = int(params.get("default_pitch") if params.get("default_pitch") is not None else (data.get("default_pitch") if data.get("default_pitch") is not None else params.get("pitch", 0)))
        pause_sec = float(params.get("pause_sec") if params.get("pause_sec") is not None else (data.get("pause_sec") if data.get("pause_sec") is not None else params.get("pause", 0.35)))
        lock_timeline = bool(params.get("lock_timeline") or data.get("lock_timeline", False))

        out_audio = Path(str(params.get("output_audio") or data.get("output_audio") or "output_tts.mp3"))
        out_srt_raw = params.get("output_srt") or data.get("output_srt")
        out_vtt_raw = params.get("output_vtt") or data.get("output_vtt")
        out_srt = Path(str(out_srt_raw)) if out_srt_raw else None
        out_vtt = Path(str(out_vtt_raw)) if out_vtt_raw else None

        return asyncio.run(
            tts_studio_tool.render_full_batch(
                segments=segments,
                default_voice=default_voice,
                default_speed=default_speed,
                default_pitch=default_pitch,
                pause_sec=pause_sec,
                output_audio=out_audio,
                output_srt=out_srt,
                output_vtt=out_vtt,
                lock_timeline=lock_timeline,
            )
        )

    raise InvalidParamsError(f"Unsupported tts_preview action: '{action}'")


def _make_runner_callbacks(req_ctx: _RequestStreamContext, job_id: str) -> Tuple[Callable[[Dict[str, Any]], None], Callable[[str, str, str], None]]:
    def _on_event(ev: Dict[str, Any]) -> None:
        payload = {"request_id": req_ctx.request_id}
        if job_id and "job_id" not in ev:
            payload["job_id"] = job_id
        payload.update(ev)
        _emit_notification("event.progress", payload)

    def _on_log(step_id: str, message: str, level: str = "info") -> None:
        payload = {
            "request_id": req_ctx.request_id,
            "type": "log",
            "step_id": step_id,
            "message": message,
            "level": level,
        }
        if job_id:
            payload["job_id"] = job_id
        _emit_notification("event.log", payload)

    return _on_event, _on_log


def _handle_translate(params: Dict[str, Any], token: Any, req_ctx: _RequestStreamContext) -> Dict[str, Any]:
    from engine.cli.main import get_default_steps
    from engine.core.job_state import JobState, active_job_scope
    from engine.core.pipeline_runner import PipelineRunner
    from engine.core.project_manager import ProjectManager

    input_path = Path(_require_str(params, "input_video", aliases=("video_path", "path"))).resolve()
    if not input_path.exists():
        raise FileNotFoundError(f"File not found: {input_path}")

    proj_dir_arg = _optional_path(params.get("project_dir"))
    target_for_proj = proj_dir_arg if (proj_dir_arg and proj_dir_arg.is_dir()) else input_path
    project_paths = ProjectManager.resolve_project_paths(target_for_proj)

    config = project_paths.load_config()
    if _DAEMON_CONFIG_PATH and _DAEMON_CONFIG_PATH.exists():
        base_cfg = _load_base_config(_DAEMON_CONFIG_PATH)
        base_cfg.deep_merge(config)
        config = base_cfg
    config = _apply_config_overrides(config, params)

    duration = params.get("duration")
    from engine.features.long_video.orchestrator import LongVideoOrchestrator
    from engine.features.long_video.smart_splitter import SmartSplitter

    video_duration = SmartSplitter.get_video_duration(input_path)
    file_size_bytes = input_path.stat().st_size

    long_vid_cfg = config.get("long_video", {}) if isinstance(config, dict) else {}
    long_vid_enabled = bool(long_vid_cfg.get("enabled", False)) if isinstance(long_vid_cfg, dict) else False
    chunk_mins = float(long_vid_cfg.get("chunk_duration_min", 2.0)) if isinstance(long_vid_cfg, dict) else 2.0
    if params.get("force_chunk"):
        long_vid_enabled = True
    if params.get("chunk_mins") is not None:
        chunk_mins = float(params["chunk_mins"])

    if (
        (duration is None or float(duration) <= 0)
        and (
            long_vid_enabled
            or video_duration > LongVideoOrchestrator.SINGLE_PASS_THRESHOLD_SEC
            or file_size_bytes > LongVideoOrchestrator.SINGLE_PASS_MAX_SIZE_BYTES
        )
    ):
        token.raise_if_cancelled()
        job_id = str(params.get("job_id") or ProjectManager.get_job_id(input_path)).strip()
        req_ctx.job_id = job_id
        orchestrator = LongVideoOrchestrator(
            input_video=input_path,
            project_dir=project_paths.project_dir,
            config=config,
            emit_json=True,
            custom_chunk_minutes=chunk_mins,
            force_chunking=long_vid_enabled,
        )
        success = orchestrator.run()
        if not success:
            token.raise_if_cancelled()
            raise StepExecutionError("Long video translation failed")
        manifest_data = getattr(orchestrator.manifest_mgr, "data", None)
        output_file = str(
            getattr(manifest_data, "final_output_path", "")
            or (orchestrator.project_paths.output_dir / f"{input_path.stem}_vi{input_path.suffix}").resolve()
        )
        return {
            "job_id": job_id,
            "success": True,
            "status": "completed",
            "output_file": output_file,
            "project_path": str(project_paths.project_dir),
            "mode": "long_video",
        }

    if duration is not None and float(duration) > 0:
        config["duration"] = float(duration)
        job_id = f"{ProjectManager.get_job_id(input_path)}_{int(float(duration))}s"
    else:
        config.pop("duration", None)
        job_id = ProjectManager.get_job_id(input_path)

    req_ctx.job_id = job_id
    job_state = JobState(
        workspace=project_paths.workspace_dir,
        job_id=job_id,
        input_video=str(input_path),
        config=config,
    )

    on_event, on_log = _make_runner_callbacks(req_ctx, job_id)
    on_event({
        "type": "job_started",
        "job_id": job_id,
        "video_path": str(input_path),
        "project_path": str(project_paths.project_dir),
    })

    runner = PipelineRunner(
        get_default_steps(),
        emit_json=True,
        cancel_token=token,
        event_callback=on_event,
        log_callback=on_log,
    )

    with active_job_scope(job_id, job_state.job_dir):
        success = runner.run(job_state, config)

    token.raise_if_cancelled()
    encode_output = job_state.get_step_output("s14_encode") or {}
    output_file = encode_output.get("output_file", "")
    status = job_state.data.get("status", "completed" if success else "failed")

    on_event({
        "type": "job_completed",
        "job_id": job_id,
        "success": success,
        "status": status,
        "output_file": output_file,
    })

    if not success:
        raise StepExecutionError(job_state.data.get("error") or f"Translation failed for job '{job_id}'")

    return {
        "type": "job_completed",
        "job_id": job_id,
        "success": True,
        "status": status,
        "output_file": output_file,
        "project_path": str(project_paths.project_dir),
    }


def _handle_translate_long(params: Dict[str, Any], token: Any, req_ctx: _RequestStreamContext) -> Dict[str, Any]:
    from engine.core.project_manager import ProjectManager
    from engine.features.long_video.orchestrator import LongVideoOrchestrator

    input_path = Path(_require_str(params, "input_video", aliases=("video_path", "path"))).resolve()
    if not input_path.exists():
        raise FileNotFoundError(f"File not found: {input_path}")

    proj_dir_arg = _optional_path(params.get("project_dir"))
    base_config = _load_base_config(_optional_path(params.get("config_path")))
    base_config = _apply_config_overrides(base_config, params)

    job_id = str(params.get("job_id") or ProjectManager.get_job_id(input_path)).strip()
    req_ctx.job_id = job_id

    orchestrator = LongVideoOrchestrator(
        input_video=input_path,
        project_dir=proj_dir_arg,
        config=base_config,
        emit_json=True,
        custom_chunk_minutes=float(params["chunk_mins"]) if params.get("chunk_mins") is not None else None,
        custom_workers=int(params["workers"]) if params.get("workers") is not None else None,
        force_chunking=bool(params.get("force_chunk", False)),
    )
    token.raise_if_cancelled()
    success = orchestrator.run()
    if not success:
        token.raise_if_cancelled()
        raise StepExecutionError("Long video orchestration failed")
    manifest_data = getattr(orchestrator.manifest_mgr, "data", None)
    output_file = str(
        getattr(manifest_data, "final_output_path", "")
        or (orchestrator.project_paths.output_dir / f"{input_path.stem}_vi{input_path.suffix}").resolve()
    )
    return {
        "job_id": job_id,
        "success": True,
        "status": "completed",
        "output_file": output_file,
        "project_path": str(orchestrator.project_paths.project_dir),
    }


def _handle_resume(params: Dict[str, Any], token: Any, req_ctx: _RequestStreamContext) -> Dict[str, Any]:
    from engine.cli.main import get_default_steps, resolve_job_target
    from engine.core.job_state import JobState, active_job_scope
    from engine.core.pipeline_runner import PipelineRunner
    from engine.core.project_manager import ProjectManager

    raw_job_id = _require_str(params, "job_id")
    proj_dir = _optional_path(params.get("project_dir"))
    if proj_dir is not None and not proj_dir.is_dir():
        proj_dir = None

    workspace_dir, job_id, _ = resolve_job_target(raw_job_id, project_dir_override=proj_dir)
    job_dir = workspace_dir / job_id
    if not job_dir.exists():
        raise FileNotFoundError(f"Job directory not found: {job_dir}")

    req_ctx.job_id = job_id
    project_paths = ProjectManager.resolve_project_paths(workspace_dir)
    config = _apply_config_overrides(project_paths.load_config(), params)
    job_state = JobState(workspace=workspace_dir, job_id=job_id)

    on_event, on_log = _make_runner_callbacks(req_ctx, job_id)
    on_event({
        "type": "job_started",
        "job_id": job_id,
        "project_path": str(project_paths.project_dir),
    })

    runner = PipelineRunner(
        get_default_steps(),
        emit_json=True,
        cancel_token=token,
        event_callback=on_event,
        log_callback=on_log,
    )
    with active_job_scope(job_id, job_state.job_dir):
        success = runner.run(job_state, config)

    token.raise_if_cancelled()
    encode_output = job_state.get_step_output("s14_encode") or {}
    output_file = encode_output.get("output_file", "")
    status = job_state.data.get("status", "completed" if success else "failed")
    on_event({
        "type": "job_completed",
        "job_id": job_id,
        "success": success,
        "status": status,
        "output_file": output_file,
    })

    if not success:
        raise StepExecutionError(job_state.data.get("error") or f"Resume failed for job '{job_id}'")

    return {
        "type": "job_completed",
        "job_id": job_id,
        "success": True,
        "status": status,
        "output_file": output_file,
    }


def _handle_merge_long(params: Dict[str, Any]) -> Dict[str, Any]:
    from engine.features.long_video.orchestrator import LongVideoOrchestrator

    input_path = Path(_require_str(params, "input_video", aliases=("video_path", "path"))).resolve()
    proj_dir = _optional_path(params.get("project_dir"))
    video_file = params.get("video_file")
    if video_file and proj_dir is None:
        proj_dir = input_path
        target_video = (proj_dir / "src" / str(video_file)) if not Path(str(video_file)).is_absolute() else Path(str(video_file))
    else:
        target_video = input_path

    ok = LongVideoOrchestrator.merge_manifest_video(
        video_or_project_path=proj_dir or target_video,
        video_path=target_video,
        emit_json=True,
    )
    if not ok:
        raise StepExecutionError("Failed to merge long video chunks")
    return {"type": "merge_completed", "success": True}


def _handle_run_step(params: Dict[str, Any], token: Any, req_ctx: _RequestStreamContext) -> Dict[str, Any]:
    from engine.cli.main import get_default_steps, resolve_job_target
    from engine.core.job_state import JobState, active_job_scope
    from engine.core.project_manager import ProjectManager

    raw_job_id = _require_str(params, "job_id")
    step_id = _require_str(params, "step_id")
    proj_dir = _optional_path(params.get("project_dir"))
    if proj_dir is not None and not proj_dir.is_dir():
        proj_dir = None

    workspace_dir, job_id, _ = resolve_job_target(raw_job_id, project_dir_override=proj_dir)
    job_dir = workspace_dir / job_id
    if not job_dir.exists():
        raise FileNotFoundError(f"Job directory not found: {job_dir}")

    step = next((s for s in get_default_steps() if s.step_id == step_id), None)
    if step is None:
        raise InvalidParamsError(f"Step not found: {step_id}")

    req_ctx.job_id = job_id
    project_paths = ProjectManager.resolve_project_paths(workspace_dir)
    config = _apply_config_overrides(project_paths.load_config(), params)
    config["_standalone_run_step"] = True
    job_state = JobState(workspace=workspace_dir, job_id=job_id)

    on_event, _ = _make_runner_callbacks(req_ctx, job_id)
    on_event({"type": "step_started", "job_id": job_id, "step_id": step_id})

    token.raise_if_cancelled()
    with active_job_scope(job_id, job_state.job_dir):
        try:
            job_state.set_step_status(step_id, "running")
            output = step.run(job_state.job_dir, config, job_state)
            step.mark_done(job_state.job_dir)
            job_state.set_step_status(step_id, "done", output=output)
        except Exception as exc:
            job_state.set_step_status(step_id, "failed", error=str(exc))
            raise StepExecutionError(str(exc)) from exc

    on_event({"type": "step_completed", "job_id": job_id, "step_id": step_id, "output": output})
    return {
        "type": "step_completed",
        "job_id": job_id,
        "step_id": step_id,
        "output": output,
    }


def _handle_review(params: Dict[str, Any], req_ctx: _RequestStreamContext) -> Dict[str, Any]:
    from engine.features.movie_review.orchestrator import main as movie_review_main

    argv = params.get("argv") or params.get("args")
    if argv is None:
        argv = []
        flag_map = [
            ("action", "--action"),
            ("video", "--video"),
            ("workspace", "--workspace"),
            ("output", "--output"),
            ("config", "--config"),
            ("style", "--style"),
            ("ratio", "--ratio"),
            ("voice", "--voice"),
            ("speed", "--speed"),
            ("lang", "--lang"),
            ("genre", "--genre"),
            ("duration", "--duration"),
            ("prompt", "--prompt"),
            ("from_step", "--from-step"),
            ("num_workers", "--num-workers"),
            ("text", "--text"),
        ]
        for key, flag in flag_map:
            val = params.get(key)
            if val is not None and str(val) != "":
                argv.extend([flag, str(val)])
    elif not isinstance(argv, list):
        raise InvalidParamsError("'argv' must be a list of strings")
    else:
        argv = [str(x) for x in argv]

    if _DAEMON_CONFIG_PATH and "--config" not in argv and "-c" not in argv:
        argv.extend(["--config", str(_DAEMON_CONFIG_PATH)])

    movie_review_main(argv)
    req_ctx.flush()
    return {
        "success": True,
        "exit_code": 0,
        "stdout_lines": list(req_ctx.stdout_lines),
        "stderr_lines": list(req_ctx.stderr_lines),
    }


def _resolve_allowed_script_module(target: str) -> str:
    from engine import compat

    target = target.strip()
    if target.endswith((".py", ".pyc")) or "/" in target or "\\" in target:
        normalized = target.replace("\\", "/")
        candidate = Path(normalized)
        if not candidate.is_absolute() and ".." not in candidate.parts:
            mod_key = ".".join(candidate.with_suffix("").parts)
            mapped = compat._target(mod_key)
            if mapped and mapped.startswith("engine."):
                return mapped

        if not candidate.is_absolute():
            engine_candidate = (ENGINE_DIR / candidate).resolve()
            root_candidate = (ROOT_DIR / candidate).resolve()
            if engine_candidate.is_file() or (
                engine_candidate.suffix == ".py" and engine_candidate.with_suffix(".pyc").is_file()
            ):
                candidate = engine_candidate
            else:
                candidate = root_candidate
        else:
            candidate = candidate.resolve()
        try:
            rel = candidate.relative_to(ENGINE_DIR)
        except ValueError as e:
            raise InvalidParamsError(f"Script path outside engine directory: {target}") from e
        if not candidate.is_file() and not (
            candidate.suffix == ".py" and candidate.with_suffix(".pyc").is_file()
        ):
            raise FileNotFoundError(f"Script not found: {candidate}")
        parts = list(rel.with_suffix("").parts)
        return ".".join(parts)

    if target.startswith("engine."):
        return target
    mapped = compat._target(target)
    if mapped and mapped.startswith("engine."):
        return mapped
    raise InvalidParamsError(f"Unsupported script/module target: '{target}'")


def _handle_run_script(params: Dict[str, Any], req_ctx: _RequestStreamContext) -> Dict[str, Any]:
    import importlib

    target = _require_str(params, "module", aliases=("script", "target"))
    mod_name = _resolve_allowed_script_module(target)
    raw_args = params.get("args") if params.get("args") is not None else params.get("argv", [])
    if not isinstance(raw_args, list):
        raise InvalidParamsError("'args' must be a list of strings")
    argv_list = [mod_name] + [str(a) for a in raw_args]

    with _SCRIPT_ARGV_LOCK:
        old_argv = sys.argv
        sys.argv = argv_list
        try:
            mod = importlib.import_module(mod_name)
            main_fn = getattr(mod, "main", None)
            if callable(main_fn):
                res = main_fn()
                if isinstance(res, int) and not isinstance(res, bool) and res != 0:
                    raise SystemExit(res)
                req_ctx.flush()
                out: Dict[str, Any] = {
                    "success": True,
                    "exit_code": 0,
                    "module": mod_name,
                    "result": res,
                    "stdout_lines": list(req_ctx.stdout_lines),
                    "stderr_lines": list(req_ctx.stderr_lines),
                }
                if isinstance(res, str) and res:
                    out["output_path"] = res
                elif isinstance(res, dict) and res.get("output_path"):
                    out["output_path"] = res["output_path"]
                return out
            runpy.run_module(mod_name, run_name="__main__")
            req_ctx.flush()
            return {
                "success": True,
                "exit_code": 0,
                "module": mod_name,
                "stdout_lines": list(req_ctx.stdout_lines),
                "stderr_lines": list(req_ctx.stderr_lines),
            }
        finally:
            sys.argv = old_argv


# ─── Core Dispatcher ──────────────────────────────────────────────────────────

def _dispatch_method(
    method: str,
    params: Dict[str, Any],
    token: Any,
    req_ctx: _RequestStreamContext,
    runtime: _DaemonRuntime,
) -> Any:
    if method in ("ping", "health"):
        return _handle_ping(params, runtime)
    if method == "cancel":
        return _handle_cancel(params, runtime, req_ctx=req_ctx)
    if method == "shutdown":
        return _handle_shutdown(params, runtime)
    if method == "status":
        return _handle_status(params)
    if method == "delete_step":
        return _handle_delete_step(params)
    if method == "delete_job":
        return _handle_delete_job(params)
    if method == "cleanup_orphans":
        return _handle_cleanup_orphans(params)
    if method == "probe":
        return _handle_probe(params)
    if method == "media_link":
        return _handle_media_link(params)
    if method == "tts_preview":
        return _handle_tts_preview(params)
    if method == "translate":
        return _handle_translate(params, token, req_ctx)
    if method == "translate_long":
        return _handle_translate_long(params, token, req_ctx)
    if method == "resume":
        return _handle_resume(params, token, req_ctx)
    if method == "merge_long":
        return _handle_merge_long(params)
    if method == "run_step":
        return _handle_run_step(params, token, req_ctx)
    if method == "review":
        return _handle_review(params, req_ctx)
    if method == "run_script":
        return _handle_run_script(params, req_ctx)
    raise MethodNotFoundError(f"Method not found: {method}")


def _execute_rpc(
    req_id: Any,
    method: str,
    params: Dict[str, Any],
    *,
    token: Any,
    runtime: _DaemonRuntime,
    has_id: bool = True,
) -> None:
    from engine.shared.process_guardian import JobCancelledError, set_active_cancel_token

    job_id = _infer_job_id(method, params)
    req_ctx = _RequestStreamContext(request_id=req_id, job_id=job_id)

    is_execution = method in EXECUTION_METHODS
    if is_execution and job_id:
        runtime.mark_job_active(job_id)

    ctx_stream_tok = _REQUEST_STREAM_CTX.set(req_ctx)
    ctx_cancel_tok = set_active_cancel_token(token)
    try:
        token.raise_if_cancelled()
        try:
            result = _dispatch_method(method, params, token, req_ctx, runtime)
            req_ctx.flush()
            if has_id:
                _emit_response(req_id, result)
        except SystemExit as exc:
            req_ctx.flush()
            if token.is_cancelled():
                raise JobCancelledError("Job cancelled")
            code = exc.code
            if code in (0, None):
                if has_id:
                    _emit_response(
                        req_id,
                        {
                            "success": True,
                            "exit_code": 0,
                            "stdout_lines": list(req_ctx.stdout_lines),
                            "stderr_lines": list(req_ctx.stderr_lines),
                        },
                    )
            else:
                tail = " | ".join(req_ctx.stderr_tail[-5:]) if req_ctx.stderr_tail else ""
                msg = f"Command exited with status {code}" + (f": {tail}" if tail else "")
                if has_id:
                    _emit_error(req_id, JSONRPC_SUBPROCESS_ERROR, msg, data={"exit_code": code})
    except JobCancelledError as exc:
        req_ctx.flush()
        if has_id:
            _emit_error(req_id, JSONRPC_CANCELLED_ERROR, str(exc) or "Job cancelled")
    except asyncio.CancelledError as exc:
        req_ctx.flush()
        if has_id:
            _emit_error(req_id, JSONRPC_CANCELLED_ERROR, str(exc) or "Cancelled")
    except MethodNotFoundError as exc:
        req_ctx.flush()
        if has_id:
            _emit_error(req_id, JSONRPC_METHOD_NOT_FOUND, str(exc))
    except InvalidParamsError as exc:
        req_ctx.flush()
        if has_id:
            _emit_error(req_id, JSONRPC_INVALID_PARAMS, str(exc))
    except FileNotFoundError as exc:
        req_ctx.flush()
        if has_id:
            _emit_error(req_id, JSONRPC_FILE_NOT_FOUND, str(exc))
    except (BusyJobConflictError, StepExecutionError) as exc:
        req_ctx.flush()
        if has_id:
            _emit_error(req_id, JSONRPC_STEP_OR_BUSY_ERROR, str(exc))
    except (subprocess.TimeoutExpired, TimeoutError) as exc:
        req_ctx.flush()
        if has_id:
            _emit_error(req_id, JSONRPC_TIMEOUT_ERROR, str(exc) or "Operation timed out")
    except subprocess.SubprocessError as exc:
        req_ctx.flush()
        if has_id:
            _emit_error(req_id, JSONRPC_SUBPROCESS_ERROR, str(exc) or "Subprocess failed")
    except Exception as exc:
        req_ctx.flush()
        tb = traceback.format_exc(limit=8)
        if has_id:
            _emit_error(req_id, JSONRPC_INTERNAL_ERROR, str(exc) or exc.__class__.__name__, data={"traceback": tb})
    finally:
        if is_execution and job_id:
            runtime.unmark_job_active(job_id)
        runtime.unregister_token(req_id, job_id, token)
        set_active_cancel_token(None)
        _REQUEST_STREAM_CTX.reset(ctx_stream_tok)


def _handle_raw_line(raw_line: str, runtime: _DaemonRuntime) -> None:
    line = raw_line.rstrip("\r\n").strip()
    if not line:
        return

    try:
        msg = json.loads(line)
    except Exception as exc:
        _emit_error(None, JSONRPC_PARSE_ERROR, f"Parse error: {exc}")
        return

    if not isinstance(msg, dict):
        _emit_error(None, JSONRPC_INVALID_REQUEST, "Invalid Request: JSON-RPC payload must be an object")
        return

    has_id = "id" in msg
    req_id = msg.get("id")
    if msg.get("jsonrpc") != "2.0":
        _emit_error(req_id, JSONRPC_INVALID_REQUEST, "Invalid Request: 'jsonrpc' must be '2.0'")
        return

    method = msg.get("method")
    if not isinstance(method, str) or not method.strip():
        _emit_error(req_id, JSONRPC_INVALID_REQUEST, "Invalid Request: 'method' must be a non-empty string")
        return
    method = method.strip()

    raw_params = msg.get("params")
    if raw_params is None:
        params: Dict[str, Any] = {}
    elif isinstance(raw_params, dict):
        params = dict(raw_params)
    else:
        _emit_error(req_id, JSONRPC_INVALID_PARAMS, "Invalid params: 'params' must be an object")
        return

    if not _is_known_method(method):
        _emit_error(req_id, JSONRPC_METHOD_NOT_FOUND, f"Method not found: {method}")
        return

    from engine.shared.process_guardian import CancelToken

    token = CancelToken()
    job_id = _infer_job_id(method, params)
    runtime.register_token(req_id, job_id, token, bind_job=(method in EXECUTION_METHODS))

    if _is_fast_lane(method, params):
        fut = runtime.fast_executor.submit(
            _execute_rpc,
            req_id,
            method,
            params,
            token=token,
            runtime=runtime,
            has_id=has_id,
        )
        runtime.track_fast_future(fut)
    else:
        runtime.task_queue.put((req_id, has_id, method, params, token))


# ─── Entrypoint ───────────────────────────────────────────────────────────────

def _install_daemon_signals(runtime: _DaemonRuntime) -> None:
    from engine.shared.process_guardian import terminate_active_children

    atexit.register(terminate_active_children)

    def _on_signal(signum, frame):
        # Never call sys.exit() from signal handler in daemon mode
        runtime.accepting_requests = False
        runtime.cancel_all()
        runtime.shutdown_event.set()

    for sig in (signal.SIGINT, signal.SIGTERM):
        try:
            signal.signal(sig, _on_signal)
        except Exception:
            pass
    if hasattr(signal, "SIGHUP"):
        try:
            signal.signal(signal.SIGHUP, _on_signal)
        except Exception:
            pass


def main(argv: Optional[List[str]] = None) -> int:
    global _DAEMON_CONFIG_PATH, _RUNTIME

    # Bootstrap stdio FIRST before any rich / pipeline_runner / main imports
    _bootstrap_daemon_stdio()

    parser = argparse.ArgumentParser(description="Sub-Video Persistent NDJSON JSON-RPC 2.0 Worker Daemon")
    parser.add_argument("--config", default=None, help="Optional default config.yaml path")
    parser.add_argument("--max-models", type=int, default=None, help="Max models retained in ModelLRUCache")
    args = parser.parse_args(argv)

    if args.config:
        _DAEMON_CONFIG_PATH = Path(args.config).resolve()

    get_model_cache(max_models=args.max_models)

    from engine.shared.ffmpeg_utils import ensure_system_path
    from engine.shared.process_guardian import terminate_active_children

    ensure_system_path()

    runtime = _DaemonRuntime()
    _RUNTIME = runtime
    runtime.start()
    _install_daemon_signals(runtime)

    eof_event = threading.Event()

    def _stdin_loop() -> None:
        raw_in = _DAEMON_RAW_STDIN if _DAEMON_RAW_STDIN is not None else sys.stdin
        try:
            while not runtime.shutdown_event.is_set():
                line = raw_in.readline()
                if line == "":
                    # stdin EOF: drain already-enqueued tasks before shutting down
                    eof_event.set()
                    break
                if runtime.accepting_requests:
                    _handle_raw_line(line, runtime)
        except Exception:
            eof_event.set()

    reader_thread = threading.Thread(target=_stdin_loop, name="daemon_stdin_reader", daemon=True)
    reader_thread.start()

    while not runtime.shutdown_event.is_set():
        if eof_event.is_set():
            break
        runtime.shutdown_event.wait(timeout=0.1)

    cancel_on_stop = runtime.shutdown_event.is_set() or eof_event.is_set()
    runtime.stop(cancel_active=cancel_on_stop, timeout=5.0)
    terminate_active_children()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
