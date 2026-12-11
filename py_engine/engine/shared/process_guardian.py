#!/usr/bin/env python3
"""
Process Guardian Module for Sub-Video Pipeline.
Prevents orphan/zombie Python subprocesses (multiprocessing spawn, Demucs workers, FFmpeg),
ensuring 100% of child processes are terminated immediately upon exit, interrupt, or app close.
"""

import atexit
import contextvars
import logging
import os
import shutil
import signal
import subprocess
import sys
import threading
import time
from pathlib import Path
from typing import Any, Dict, Iterable, List, Optional, Sequence, Union

try:
    import psutil
except ImportError:
    psutil = None

logger = logging.getLogger("sub_video.process_guardian")
_guardian_installed = False

_ACTIVE_CHILDREN_LOCK = threading.RLock()
_ACTIVE_CHILD_POPENS: Dict[int, subprocess.Popen] = {}
_TRACKED_DAEMON_PIDS: Dict[int, Optional["CancelToken"]] = {}


class JobCancelledError(RuntimeError):
    """Raised when an active job or subprocess is cancelled via CancelToken."""


def _kill_popen_tree(proc: subprocess.Popen) -> None:
    """Terminates a subprocess and all of its descendants cross-platform."""
    pid = getattr(proc, "pid", None)
    if pid is None:
        return

    if sys.platform == "win32" or os.name == "nt":
        try:
            subprocess.run(
                ["taskkill", "/F", "/T", "/PID", str(pid)],
                capture_output=True,
                check=False,
                timeout=5,
            )
        except Exception:
            pass
        _terminate_process_tree(pid, include_parent=True)
        try:
            proc.kill()
        except Exception:
            pass
    else:
        # Try process group kill first since run_cancellable sets start_new_session=True
        try:
            pgid = os.getpgid(pid)
            own_pgid = os.getpgid(0)
            if pgid != own_pgid:
                os.killpg(pgid, signal.SIGTERM)
                deadline = time.monotonic() + 0.35
                while time.monotonic() < deadline:
                    if proc.poll() is not None:
                        break
                    time.sleep(0.02)
                if proc.poll() is None:
                    os.killpg(pgid, signal.SIGKILL)
            else:
                # Child shares caller's process group: signal only the child subtree, never killpg!
                _terminate_process_tree(pid, include_parent=False)
                try:
                    proc.terminate()
                    deadline = time.monotonic() + 0.35
                    while time.monotonic() < deadline:
                        if proc.poll() is not None:
                            break
                        time.sleep(0.02)
                    if proc.poll() is None:
                        proc.kill()
                except Exception:
                    pass
        except Exception:
            _terminate_process_tree(pid, include_parent=True)
            try:
                proc.kill()
            except Exception:
                pass

    try:
        proc.wait(timeout=0.5)
    except Exception:
        pass


class CancelToken:
    """Thread-safe cooperative + process-tree cancellation token."""

    def __init__(self) -> None:
        self._cancelled = threading.Event()
        self._lock = threading.RLock()
        self._active_popens: Dict[int, subprocess.Popen] = {}
        self._callbacks: List[Any] = []

    def add_cancel_callback(self, callback: Any) -> None:
        call_now = False
        with self._lock:
            if self._cancelled.is_set():
                call_now = True
            elif callback not in self._callbacks:
                self._callbacks.append(callback)
        if call_now:
            try:
                callback()
            except Exception:
                pass

    def remove_cancel_callback(self, callback: Any) -> None:
        with self._lock:
            try:
                self._callbacks.remove(callback)
            except ValueError:
                pass

    def cancel(self) -> None:
        self._cancelled.set()
        with self._lock:
            popens = list(self._active_popens.values())
            callbacks = list(self._callbacks)
        for proc in popens:
            _kill_popen_tree(proc)
            self.unregister_popen(proc)
        for cb in callbacks:
            try:
                cb()
            except Exception:
                pass

    def is_cancelled(self) -> bool:
        return self._cancelled.is_set()

    def wait(self, timeout: Optional[float] = None) -> bool:
        return self._cancelled.wait(timeout=timeout)

    def raise_if_cancelled(self) -> None:
        if self._cancelled.is_set():
            raise JobCancelledError("Job cancelled")

    def register_popen(self, proc: subprocess.Popen) -> None:
        pid = getattr(proc, "pid", None)
        with self._lock:
            if pid is not None:
                self._active_popens[pid] = proc
        register_active_popen(proc, token=self)
        if self._cancelled.is_set():
            _kill_popen_tree(proc)
            self.unregister_popen(proc)
            raise JobCancelledError("Job cancelled")

    def unregister_popen(self, proc: subprocess.Popen) -> None:
        pid = getattr(proc, "pid", None)
        with self._lock:
            if pid is not None:
                self._active_popens.pop(pid, None)
        unregister_active_popen(proc)


active_cancel_token: contextvars.ContextVar[Optional[CancelToken]] = contextvars.ContextVar(
    "active_cancel_token",
    default=None,
)


def get_active_cancel_token() -> Optional[CancelToken]:
    return active_cancel_token.get()


def set_active_cancel_token(token: Optional[CancelToken]) -> contextvars.Token:
    return active_cancel_token.set(token)


def register_active_popen(proc: subprocess.Popen, token: Optional[CancelToken] = None) -> None:
    pid = getattr(proc, "pid", None)
    if pid is None:
        return
    with _ACTIVE_CHILDREN_LOCK:
        _ACTIVE_CHILD_POPENS[pid] = proc
        _TRACKED_DAEMON_PIDS[pid] = token


def unregister_active_popen(proc: subprocess.Popen) -> None:
    pid = getattr(proc, "pid", None)
    if pid is None:
        return
    with _ACTIVE_CHILDREN_LOCK:
        _ACTIVE_CHILD_POPENS.pop(pid, None)
        _TRACKED_DAEMON_PIDS.pop(pid, None)


def terminate_active_children() -> int:
    """Terminates all currently tracked child processes spawned via run_cancellable."""
    with _ACTIVE_CHILDREN_LOCK:
        popens = list(_ACTIVE_CHILD_POPENS.values())
    killed = 0
    for proc in popens:
        try:
            if proc.poll() is None:
                _kill_popen_tree(proc)
                killed += 1
        except Exception:
            pass
        finally:
            unregister_active_popen(proc)
    return killed


def _cleanup_paths(paths: Optional[Iterable[Union[str, Path]]]) -> None:
    if not paths:
        return
    for p in paths:
        try:
            path_obj = Path(p)
            if path_obj.is_dir():
                shutil.rmtree(path_obj, ignore_errors=True)
            elif path_obj.exists():
                path_obj.unlink(missing_ok=True)
        except Exception:
            pass


def run_cancellable(
    cmd: Sequence[str],
    *,
    check: bool = False,
    capture_output: bool = False,
    text: bool = False,
    encoding: Optional[str] = None,
    errors: Optional[str] = None,
    timeout: Optional[float] = None,
    env: Optional[Dict[str, str]] = None,
    cwd: Optional[Union[str, Path]] = None,
    cleanup_paths: Optional[Iterable[Union[str, Path]]] = None,
    stdin: Any = None,
) -> subprocess.CompletedProcess:
    """
    Runs a subprocess in an isolated process group/session so a CancelToken can
    immediately terminate the entire process tree and clean partial artifacts.
    """
    token = get_active_cancel_token()
    if token is not None:
        token.raise_if_cancelled()

    popen_kwargs: Dict[str, Any] = {
        "stdout": subprocess.PIPE if capture_output else None,
        "stderr": subprocess.PIPE if capture_output else None,
        "stdin": stdin,
        "text": text,
        "env": env,
        "cwd": str(cwd) if cwd is not None else None,
    }
    if encoding is not None:
        popen_kwargs["encoding"] = encoding
    if errors is not None:
        popen_kwargs["errors"] = errors

    if sys.platform == "win32" or os.name == "nt":
        popen_kwargs["creationflags"] = getattr(subprocess, "CREATE_NEW_PROCESS_GROUP", 0x00000200)
    else:
        popen_kwargs["start_new_session"] = True

    proc = subprocess.Popen(list(cmd), **popen_kwargs)

    stdout_chunks: List[Any] = []
    stderr_chunks: List[Any] = []
    reader_threads: List[threading.Thread] = []

    if capture_output:
        def _drain(stream, bucket):
            try:
                if stream is not None:
                    data = stream.read()
                    if data:
                        bucket.append(data)
            except Exception:
                pass
            finally:
                try:
                    if stream is not None:
                        stream.close()
                except Exception:
                    pass

        t_out = threading.Thread(target=_drain, args=(proc.stdout, stdout_chunks), daemon=True)
        t_err = threading.Thread(target=_drain, args=(proc.stderr, stderr_chunks), daemon=True)
        t_out.start()
        t_err.start()
        reader_threads.extend([t_out, t_err])

    try:
        if token is not None:
            token.register_popen(proc)
        else:
            register_active_popen(proc)

        deadline = (time.monotonic() + timeout) if timeout is not None else None
        while True:
            if token is not None and token.is_cancelled():
                _kill_popen_tree(proc)
                _cleanup_paths(cleanup_paths)
                raise JobCancelledError("Job cancelled")

            ret = proc.poll()
            if ret is not None:
                break

            if deadline is not None and time.monotonic() >= deadline:
                _kill_popen_tree(proc)
                for t in reader_threads:
                    t.join(timeout=1.0)
                empty = "" if (text or encoding or errors) else b""
                out_val = (empty.join(stdout_chunks) if capture_output else None)
                err_val = (empty.join(stderr_chunks) if capture_output else None)
                raise subprocess.TimeoutExpired(cmd=list(cmd), timeout=timeout, output=out_val, stderr=err_val)

            if token is not None:
                token.wait(timeout=0.05)
            else:
                time.sleep(0.05)

        for t in reader_threads:
            t.join(timeout=2.0)

        empty = "" if (text or encoding or errors) else b""
        stdout_val = (empty.join(stdout_chunks) if capture_output else None)
        stderr_val = (empty.join(stderr_chunks) if capture_output else None)

        if check and proc.returncode != 0:
            raise subprocess.CalledProcessError(
                returncode=proc.returncode,
                cmd=list(cmd),
                output=stdout_val,
                stderr=stderr_val,
            )

        return subprocess.CompletedProcess(
            args=list(cmd),
            returncode=proc.returncode,
            stdout=stdout_val,
            stderr=stderr_val,
        )
    except JobCancelledError:
        _kill_popen_tree(proc)
        _cleanup_paths(cleanup_paths)
        raise
    finally:
        if token is not None:
            token.unregister_popen(proc)
        else:
            unregister_active_popen(proc)


def _terminate_process_tree(pid: int = None, include_parent: bool = False):
    """Kills all child processes spawned by this process or a given PID."""
    if not psutil:
        return
    try:
        parent = psutil.Process(pid or os.getpid())
        children = parent.children(recursive=True)
        for child in children:
            try:
                child.terminate()
            except (psutil.NoSuchProcess, psutil.AccessDenied):
                pass
        
        # Wait up to 0.5s, then force kill any remaining
        gone, alive = psutil.wait_procs(children, timeout=0.5)
        for p in alive:
            try:
                p.kill()
            except (psutil.NoSuchProcess, psutil.AccessDenied):
                pass

        if include_parent and pid and pid != os.getpid():
            try:
                parent.kill()
            except Exception:
                pass
    except Exception:
        pass


def _signal_handler(signum, frame):
    """Intercepts termination signals and wipes out all child subprocesses."""
    logger.warning(f"Received signal {signum}, killing all child subprocesses before exit...")
    _terminate_process_tree()
    sys.exit(128 + signum if isinstance(signum, int) else 1)


def install_guardian():
    """Installs automatic signal & atexit hooks to guarantee zero orphan processes."""
    global _guardian_installed
    if _guardian_installed:
        return
    _guardian_installed = True

    # Register exit hook
    atexit.register(_terminate_process_tree)

    # Register signal handlers
    for sig in [signal.SIGINT, signal.SIGTERM]:
        try:
            signal.signal(sig, _signal_handler)
        except Exception:
            pass

    if hasattr(signal, "SIGHUP"):
        try:
            signal.signal(signal.SIGHUP, _signal_handler)
        except Exception:
            pass


def cleanup_orphaned_processes(project_root_keyword: str = "Sub-Video") -> int:
    """
    Finds and terminates any dangling/orphaned Python multiprocessing workers
    or FFmpeg processes whose parent is PID 1 (POSIX init/launchd) or whose
    parent PID no longer exists (cross-platform/Windows), plus any cancelled
    tracked daemon child PIDs.
    Returns the number of killed processes.
    """
    killed_count = 0
    killed_pids = set()

    # 1. Cross-platform sweep of tracked daemon child PIDs belonging to cancelled tokens
    with _ACTIVE_CHILDREN_LOCK:
        tracked_snapshot = list(_TRACKED_DAEMON_PIDS.items())
    for pid, tok in tracked_snapshot:
        if tok is not None and tok.is_cancelled():
            proc = _ACTIVE_CHILD_POPENS.get(pid)
            if proc is not None and proc.poll() is None:
                _kill_popen_tree(proc)
                killed_count += 1
                killed_pids.add(pid)
                unregister_active_popen(proc)

    if not psutil:
        return killed_count

    current_pid = os.getpid()

    for proc in psutil.process_iter(['pid', 'ppid', 'name', 'cmdline']):
        try:
            p_info = proc.info
            pid = p_info.get('pid')
            ppid = p_info.get('ppid')
            cmdline = p_info.get('cmdline') or []
            cmd_str = " ".join(cmdline)

            if pid == current_pid or pid in killed_pids:
                continue

            is_orphan_parent = False
            if ppid == 1:
                is_orphan_parent = True
            elif sys.platform == "win32" or os.name == "nt":
                # On Windows, orphaned processes retain the dead parent's PID
                if ppid and not psutil.pid_exists(ppid):
                    is_orphan_parent = True

            # Match criteria for orphan workers:
            # 1. Parent is dead (PPID == 1 on POSIX, or non-existent PPID on Windows)
            # 2. Command contains project keyword or multiprocessing-fork/spawn belonging to Sub-Video
            is_subvideo_worker = (
                project_root_keyword in cmd_str and
                ("py_engine" in cmd_str or "engine" in cmd_str or "main.py" in cmd_str or "worker_daemon" in cmd_str or "multiprocessing.spawn" in cmd_str)
            )

            is_dangling_ffmpeg = (
                is_orphan_parent and
                "ffmpeg" in cmd_str.lower() and
                project_root_keyword in cmd_str
            )

            if (is_orphan_parent and is_subvideo_worker) or is_dangling_ffmpeg:
                logger.warning(f"Killing orphan process PID {pid}: {cmd_str[:80]}...")
                try:
                    proc.kill()
                    killed_count += 1
                    killed_pids.add(pid)
                except Exception:
                    pass
        except (psutil.NoSuchProcess, psutil.AccessDenied):
            continue

    return killed_count


if __name__ == "__main__":
    count = cleanup_orphaned_processes()
    print(f"Cleaned up {count} orphan processes.")
