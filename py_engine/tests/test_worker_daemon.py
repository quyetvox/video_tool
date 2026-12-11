import json
import os
import subprocess
import sys
import tempfile
import threading
import time
import unittest
from pathlib import Path
from unittest.mock import patch

import engine.cli.worker_daemon as worker_daemon
from engine.cli.worker_daemon import (
    JSONRPC_CANCELLED_ERROR,
    JSONRPC_FILE_NOT_FOUND,
    JSONRPC_INVALID_PARAMS,
    JSONRPC_METHOD_NOT_FOUND,
    JSONRPC_PARSE_ERROR,
    JSONRPC_STEP_OR_BUSY_ERROR,
    JSONRPC_SUBPROCESS_ERROR,
    ModelLRUCache,
    _DaemonRuntime,
    _execute_rpc,
)
from engine.core.job_state import JobState, active_job_scope
from engine.shared.process_guardian import CancelToken, JobCancelledError, run_cancellable


ROOT_DIR = Path(__file__).resolve().parents[2]
PY_ENGINE_DIR = ROOT_DIR / "py_engine"
MAIN_CLI = PY_ENGINE_DIR / "engine" / "cli" / "main.py"


def _daemon_env() -> dict:
    env = os.environ.copy()
    existing_pp = env.get("PYTHONPATH", "")
    env["PYTHONPATH"] = f"{PY_ENGINE_DIR}{os.pathsep}{existing_pp}" if existing_pp else str(PY_ENGINE_DIR)
    env["PYTHONUNBUFFERED"] = "1"
    env["PYTHONIOENCODING"] = "utf-8"
    return env


def _spawn_daemon(*extra_args: str) -> subprocess.Popen:
    return subprocess.Popen(
        [sys.executable, str(MAIN_CLI), "daemon", *extra_args],
        cwd=str(ROOT_DIR),
        env=_daemon_env(),
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        encoding="utf-8",
        bufsize=1,
    )


def _send_rpc(proc: subprocess.Popen, req_id, method: str, params=None) -> None:
    payload = {
        "jsonrpc": "2.0",
        "id": req_id,
        "method": method,
        "params": params if params is not None else {},
    }
    assert proc.stdin is not None
    proc.stdin.write(json.dumps(payload) + "\n")
    proc.stdin.flush()


def _read_until_id(proc: subprocess.Popen, target_id, timeout: float = 15.0):
    assert proc.stdout is not None
    notifications = []
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        line = proc.stdout.readline()
        if line == "":
            raise AssertionError("Daemon stdout closed unexpectedly while waiting for response")
        stripped = line.strip()
        if not stripped:
            continue
        # Must strictly be valid NDJSON JSON-RPC 2.0 (zero raw Rich/print stdout leakage)
        msg = json.loads(stripped)
        assert isinstance(msg, dict), f"Expected JSON object on stdout, got: {stripped!r}"
        assert msg.get("jsonrpc") == "2.0", f"Missing jsonrpc=2.0 on frame: {msg!r}"
        if msg.get("id") == target_id:
            return msg, notifications
        notifications.append(msg)
    raise TimeoutError(f"Timed out waiting for JSON-RPC response id={target_id}")


class TestWorkerDaemonSubprocess(unittest.TestCase):
    def test_daemon_ndjson_protocol_lifecycle_and_methods(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            sample_mp4 = tmp / "sample.mp4"
            subprocess.run(
                [
                    "ffmpeg", "-y",
                    "-f", "lavfi", "-i", "color=c=blue:s=320x240:d=1",
                    "-f", "lavfi", "-i", "sine=frequency=440:duration=1",
                    "-c:v", "libx264", "-preset", "ultrafast",
                    "-c:a", "aac",
                    str(sample_mp4),
                ],
                capture_output=True,
                check=True,
            )

            proj_dir = tmp / "proj"
            ws_dir = proj_dir / "workspace"
            job = JobState(workspace=ws_dir, job_id="job_sample", input_video=str(sample_mp4))
            job.set_step_status("s01_probe", "done", output={"duration": 1.0})
            job.set_step_status("s02_demux", "done", output={"video_stream": str(sample_mp4)})
            job.set_step_status("s03_subtitle_detect", "done", output={"mode": "none"})

            proc = _spawn_daemon("--max-models", "2")
            try:
                # 1. ping & health
                _send_rpc(proc, "p1", "ping")
                resp, _ = _read_until_id(proc, "p1")
                self.assertIn("result", resp)
                self.assertEqual(resp["result"]["status"], "ok")
                self.assertEqual(resp["result"]["pid"], proc.pid)

                _send_rpc(proc, "h1", "health")
                resp, _ = _read_until_id(proc, "h1")
                self.assertEqual(resp["result"]["status"], "ok")

                # 2. probe local video (cold + fast cache hit)
                _send_rpc(proc, "pr1", "probe", {"video_path": str(sample_mp4), "fast": True})
                resp, _ = _read_until_id(proc, "pr1")
                self.assertIn("streams", resp["result"])
                self.assertIn("format", resp["result"])

                _send_rpc(proc, "pr2", "probe", {"video_path": str(sample_mp4), "fast": True})
                resp, _ = _read_until_id(proc, "pr2")
                self.assertIn("streams", resp["result"])

                # 3. media_link probe offline fast validation
                _send_rpc(proc, "ml1", "media_link", {"action": "probe", "url": "not_a_url"})
                resp, _ = _read_until_id(proc, "ml1")
                self.assertFalse(resp["result"]["success"])
                self.assertIn("URL", resp["result"]["error"])

                # 4. tts_preview offline actions (get_voices & split_script)
                _send_rpc(proc, "tv1", "tts_preview", {"action": "get_voices"})
                resp, _ = _read_until_id(proc, "tv1")
                self.assertTrue(resp["result"]["success"])
                self.assertGreater(len(resp["result"]["voices"]), 0)

                _send_rpc(
                    proc,
                    "ts1",
                    "tts_preview",
                    {"action": "split_script", "text": "Xin chao. Day la kiem thu daemon.", "speed": 1.0},
                )
                resp, _ = _read_until_id(proc, "ts1")
                self.assertTrue(resp["result"]["success"])
                self.assertGreaterEqual(resp["result"]["total_segments"], 1)

                # 5. status (existing & missing)
                _send_rpc(proc, "st1", "status", {"project_dir": str(proj_dir), "job_id": "job_sample"})
                resp, _ = _read_until_id(proc, "st1")
                self.assertEqual(resp["result"]["job_id"], "job_sample")
                self.assertIn("s01_probe", resp["result"]["steps"])

                _send_rpc(proc, "st2", "status", {"project_dir": str(proj_dir), "job_id": "job_missing"})
                resp, _ = _read_until_id(proc, "st2")
                self.assertEqual(resp["result"]["status"], "not_found")

                # 6. delete_step & delete_job
                _send_rpc(
                    proc,
                    "ds1",
                    "delete_step",
                    {"project_dir": str(proj_dir), "job_id": "job_sample", "step_id": "s02_demux"},
                )
                resp, _ = _read_until_id(proc, "ds1")
                self.assertEqual(resp["result"]["status"], "success")
                self.assertIn("s02_demux", resp["result"]["affected_steps"])

                _send_rpc(proc, "dj1", "delete_job", {"project_dir": str(proj_dir), "job_id": "job_sample"})
                resp, _ = _read_until_id(proc, "dj1")
                self.assertEqual(resp["result"]["status"], "success")
                self.assertFalse((ws_dir / "job_sample").exists())

                # 7. SystemExit safety + stdout/Rich isolation via run_script
                _send_rpc(
                    proc,
                    "se0",
                    "run_script",
                    {"module": "engine.media_tools.analyze_video", "args": ["--help"]},
                )
                resp, notes = _read_until_id(proc, "se0")
                self.assertTrue(resp["result"]["success"])
                self.assertTrue(any(n.get("method") == "event.log" for n in notes))

                _send_rpc(
                    proc,
                    "se2",
                    "run_script",
                    {"module": "engine.media_tools.analyze_video", "args": ["--definitely-invalid-flag"]},
                )
                resp, _ = _read_until_id(proc, "se2")
                self.assertEqual(resp["error"]["code"], JSONRPC_SUBPROCESS_ERROR)

                # Daemon must remain alive after SystemExit(0) and SystemExit(2)
                _send_rpc(proc, "p_after", "ping")
                resp, _ = _read_until_id(proc, "p_after")
                self.assertEqual(resp["result"]["status"], "ok")

                # 8. Invalid JSON & unknown method errors keep daemon healthy
                assert proc.stdin is not None
                proc.stdin.write("{broken json\n")
                proc.stdin.flush()
                err_frame, _ = _read_until_id(proc, None)
                self.assertEqual(err_frame["error"]["code"], JSONRPC_PARSE_ERROR)

                _send_rpc(proc, "unk1", "no_such_method")
                resp, _ = _read_until_id(proc, "unk1")
                self.assertEqual(resp["error"]["code"], JSONRPC_METHOD_NOT_FOUND)

                # 9. stdin EOF causes clean exit with code 0
                proc.stdin.close()
                rc = proc.wait(timeout=8)
                self.assertEqual(rc, 0)
            finally:
                if proc.poll() is None:
                    proc.kill()
                    proc.wait(timeout=3)

    def test_legacy_cli_backward_compatibility(self):
        res_help = subprocess.run(
            [sys.executable, str(MAIN_CLI), "--help"],
            cwd=str(ROOT_DIR),
            env=_daemon_env(),
            capture_output=True,
            text=True,
            timeout=20,
        )
        self.assertEqual(res_help.returncode, 0)
        self.assertIn("daemon", res_help.stdout)
        self.assertIn("translate", res_help.stdout)

        with tempfile.TemporaryDirectory() as tmpdir:
            proj = Path(tmpdir) / "proj"
            ws = proj / "workspace"
            job = JobState(workspace=ws, job_id="job_legacy", input_video=str(proj / "src" / "v.mp4"))
            job.set_step_status("s01_probe", "done", output={"duration": 2.0})

            res_status = subprocess.run(
                [sys.executable, str(MAIN_CLI), "status", str(proj), "job_legacy", "--json"],
                cwd=str(ROOT_DIR),
                env=_daemon_env(),
                capture_output=True,
                text=True,
                timeout=20,
            )
            self.assertEqual(res_status.returncode, 0)
            payload = json.loads(res_status.stdout.strip())
            self.assertEqual(payload["type"], "status_result")
            self.assertEqual(payload["job_id"], "job_legacy")


class TestWorkerDaemonUnit(unittest.TestCase):
    def test_model_lru_cache_eviction_and_refresh(self):
        evicted = []
        cache = ModelLRUCache(max_models=2)
        cache.put("asr", "m1", "cpu", {"id": 1}, on_evict=lambda ref: evicted.append(ref["id"]))
        cache.put("asr", "m2", "cpu", {"id": 2}, on_evict=lambda ref: evicted.append(ref["id"]))
        # Touch m1 so m2 becomes LRU
        self.assertEqual(cache.get("asr", "m1", "cpu")["id"], 1)
        cache.put("demucs", "m3", "mps", {"id": 3}, on_evict=lambda ref: evicted.append(ref["id"]))

        self.assertEqual(evicted, [2])
        self.assertIsNone(cache.get("asr", "m2", "cpu"))
        self.assertIsNotNone(cache.get("asr", "m1", "cpu"))
        self.assertIsNotNone(cache.get("demucs", "m3", "mps"))

        removed_cat = cache.evict_category("asr")
        self.assertEqual(removed_cat, 1)
        self.assertEqual(evicted, [2, 1])

        removed_all = cache.clear()
        self.assertEqual(removed_all, 1)
        self.assertEqual(evicted, [2, 1, 3])
        self.assertEqual(len(cache), 0)

    def test_busy_job_guard_returns_32003_for_delete_step_and_delete_job(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            proj = Path(tmpdir) / "proj"
            ws = proj / "workspace"
            job = JobState(workspace=ws, job_id="job_busy", input_video=str(proj / "src" / "v.mp4"))
            job.set_step_status("s01_probe", "done", output={"duration": 1.0})

            emitted = []
            runtime = _DaemonRuntime()
            try:
                with patch.object(worker_daemon, "_emit_frame", side_effect=emitted.append):
                    with active_job_scope("job_busy", job.job_dir):
                        _execute_rpc(
                            "del_step_busy",
                            "delete_step",
                            {"project_dir": str(proj), "job_id": "job_busy", "step_id": "s01_probe"},
                            token=CancelToken(),
                            runtime=runtime,
                        )
                        _execute_rpc(
                            "del_job_busy",
                            "delete_job",
                            {"project_dir": str(proj), "job_id": "job_busy"},
                            token=CancelToken(),
                            runtime=runtime,
                        )
            finally:
                runtime.stop(cancel_active=False)

            by_id = {m.get("id"): m for m in emitted if "id" in m}
            self.assertEqual(by_id["del_step_busy"]["error"]["code"], JSONRPC_STEP_OR_BUSY_ERROR)
            self.assertEqual(by_id["del_job_busy"]["error"]["code"], JSONRPC_STEP_OR_BUSY_ERROR)
            self.assertTrue(job.job_dir.exists())

    def test_tts_preview_cached_segment_and_rich_stdout_isolation(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            fake_wav = Path(tmpdir) / "cached_preview.wav"
            fake_wav.write_bytes(b"RIFF" + b"\x00" * 1024)

            emitted = []
            runtime = _DaemonRuntime()

            async def fake_synth(text, voice, speed, pitch, output_path=None):
                return fake_wav, 1.234, True

            try:
                with patch.object(worker_daemon, "_emit_frame", side_effect=emitted.append):
                    with patch(
                        "engine.features.tts_studio.tts_studio_tool.synth_segment_async",
                        side_effect=fake_synth,
                    ):
                        _execute_rpc(
                            "tp1",
                            "tts_preview",
                            {"action": "preview_segment", "text": "Xin chao", "voice": "vi-VN-BanMai"},
                            token=CancelToken(),
                            runtime=runtime,
                        )
                    # Missing text -> -32602
                    _execute_rpc(
                        "tp_err",
                        "tts_preview",
                        {"action": "preview_segment", "text": ""},
                        token=CancelToken(),
                        runtime=runtime,
                    )

                    # Verify stdout router routes prints/Rich to event.log, never raw stdout
                    with patch.object(
                        worker_daemon,
                        "_dispatch_method",
                        side_effect=lambda *a, **kw: (print("Rich console stdout test"), {"ok": True})[1],
                    ):
                        orig_stdout = sys.stdout
                        sys.stdout = worker_daemon._ThreadLocalStreamRouter(is_stderr=False)
                        try:
                            _execute_rpc("iso1", "ping", {}, token=CancelToken(), runtime=runtime)
                        finally:
                            sys.stdout = orig_stdout
            finally:
                runtime.stop(cancel_active=False)

            by_id = {m.get("id"): m for m in emitted if "id" in m}
            self.assertTrue(by_id["tp1"]["result"]["success"])
            self.assertEqual(by_id["tp1"]["result"]["audio_path"], str(fake_wav))
            self.assertEqual(by_id["tp_err"]["error"]["code"], JSONRPC_INVALID_PARAMS)
            self.assertTrue(by_id["iso1"]["result"]["ok"])

            logs = [m for m in emitted if m.get("method") == "event.log"]
            self.assertTrue(any("Rich console stdout test" in m["params"].get("message", "") for m in logs))

    def test_cancel_token_aborts_run_cancellable_and_cleans_paths(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            partial_file = Path(tmpdir) / "partial_render.mp4"
            partial_file.write_bytes(b"partial-data")

            token = CancelToken()
            from engine.shared.process_guardian import set_active_cancel_token

            def _cancel_soon():
                time.sleep(0.25)
                token.cancel()

            t = threading.Thread(target=_cancel_soon, daemon=True)
            t.start()

            tok_ctx = set_active_cancel_token(token)
            t0 = time.monotonic()
            try:
                with self.assertRaises(JobCancelledError):
                    run_cancellable(
                        [sys.executable, "-c", "import time; time.sleep(30)"],
                        capture_output=True,
                        cleanup_paths=[partial_file],
                    )
            finally:
                set_active_cancel_token(None)
                _ = tok_ctx

            elapsed = time.monotonic() - t0
            self.assertLess(elapsed, 3.0)
            self.assertFalse(partial_file.exists(), "cleanup_paths must remove partial output on cancel")

    def test_daemon_cancel_rpc_aborts_running_queued_job(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            partial = Path(tmpdir) / "queued_partial.tmp"
            partial.write_bytes(b"1234")

            emitted = []
            runtime = _DaemonRuntime()
            runtime.start()
            started_evt = threading.Event()

            def _slow_job(*args, **kwargs):
                started_evt.set()
                return run_cancellable(
                    [sys.executable, "-c", "import time; time.sleep(20)"],
                    capture_output=True,
                    cleanup_paths=[partial],
                )

            try:
                with patch.object(worker_daemon, "_emit_frame", side_effect=emitted.append):
                    with patch.object(worker_daemon, "_handle_run_script", side_effect=_slow_job):
                        worker_daemon._handle_raw_line(
                            json.dumps({
                                "jsonrpc": "2.0",
                                "id": "q_job_1",
                                "method": "run_script",
                                "params": {"module": "engine.media_tools.analyze_video", "job_id": "job_q1"},
                            }),
                            runtime,
                        )
                        self.assertTrue(started_evt.wait(timeout=3.0))
                        time.sleep(0.15)
                        worker_daemon._handle_raw_line(
                            json.dumps({
                                "jsonrpc": "2.0",
                                "id": "cancel_1",
                                "method": "cancel",
                                "params": {"request_id": "q_job_1"},
                            }),
                            runtime,
                        )
                        runtime.wait_drained(timeout=5.0)
            finally:
                runtime.stop(cancel_active=True)

            by_id = {m.get("id"): m for m in emitted if "id" in m}
            self.assertTrue(by_id["cancel_1"]["result"]["cancelled"])
            self.assertEqual(by_id["q_job_1"]["error"]["code"], JSONRPC_CANCELLED_ERROR)
            self.assertFalse(partial.exists())

    def test_cancel_by_job_id_survives_intervening_status_and_delete_step_and_kills_child(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            proj = tmp / "proj"
            ws = proj / "workspace"
            job = JobState(workspace=ws, job_id="job_keep", input_video=str(proj / "src" / "v.mp4"))
            job.set_step_status("s01_probe", "done", output={"duration": 1.0})

            pid_file = tmp / "child.pid"
            emitted = []
            runtime = _DaemonRuntime()
            runtime.start()
            started_evt = threading.Event()

            def _slow_job(*args, **kwargs):
                from engine.core.job_state import active_job_scope

                started_evt.set()
                with active_job_scope("job_keep", job.job_dir):
                    return run_cancellable(
                        [
                            sys.executable,
                            "-c",
                            f"import os, time; open({str(pid_file)!r}, 'w').write(str(os.getpid())); time.sleep(30)",
                        ],
                        capture_output=True,
                    )

            try:
                with patch.object(worker_daemon, "_emit_frame", side_effect=emitted.append):
                    with patch.object(worker_daemon, "_handle_run_script", side_effect=_slow_job):
                        worker_daemon._handle_raw_line(
                            json.dumps({
                                "jsonrpc": "2.0",
                                "id": "job_req_1",
                                "method": "run_script",
                                "params": {"module": "engine.media_tools.analyze_video", "job_id": "job_keep"},
                            }),
                            runtime,
                        )
                        self.assertTrue(started_evt.wait(timeout=3.0))
                        # Wait for child process to write PID
                        deadline = time.monotonic() + 3.0
                        while time.monotonic() < deadline and not pid_file.exists():
                            time.sleep(0.02)
                        self.assertTrue(pid_file.exists(), "Child process did not start")
                        child_pid = int(pid_file.read_text().strip())

                        # Intervening Fast-lane status & delete_step with same job_id must NOT clobber _tokens_by_job
                        worker_daemon._handle_raw_line(
                            json.dumps({
                                "jsonrpc": "2.0",
                                "id": "st_inter",
                                "method": "status",
                                "params": {"project_dir": str(proj), "job_id": "job_keep"},
                            }),
                            runtime,
                        )
                        worker_daemon._handle_raw_line(
                            json.dumps({
                                "jsonrpc": "2.0",
                                "id": "ds_inter",
                                "method": "delete_step",
                                "params": {"project_dir": str(proj), "job_id": "job_keep", "step_id": "s01_probe"},
                            }),
                            runtime,
                        )
                        # Wait for fast-lane calls to complete
                        deadline = time.monotonic() + 3.0
                        while time.monotonic() < deadline:
                            ids = {m.get("id") for m in emitted if "id" in m}
                            if {"st_inter", "ds_inter"}.issubset(ids):
                                break
                            time.sleep(0.02)

                        with runtime._lock:
                            self.assertIn("job_keep", runtime._tokens_by_job)
                            self.assertTrue(len(runtime._tokens_by_job["job_keep"]) >= 1)

                        # Now cancel by job_id
                        worker_daemon._handle_raw_line(
                            json.dumps({
                                "jsonrpc": "2.0",
                                "id": "cancel_by_job",
                                "method": "cancel",
                                "params": {"job_id": "job_keep"},
                            }),
                            runtime,
                        )
                        runtime.wait_drained(timeout=5.0)
            finally:
                runtime.stop(cancel_active=True)

            by_id = {m.get("id"): m for m in emitted if "id" in m}
            self.assertEqual(by_id["ds_inter"]["error"]["code"], JSONRPC_STEP_OR_BUSY_ERROR)
            self.assertTrue(by_id["cancel_by_job"]["result"]["cancelled"])
            self.assertIn("job_req_1", by_id["cancel_by_job"]["result"]["cancelled_request_ids"])
            self.assertEqual(by_id["job_req_1"]["error"]["code"], JSONRPC_CANCELLED_ERROR)

            # Verify child process was actually killed
            alive = True
            for _ in range(20):
                try:
                    os.kill(child_pid, 0)
                    time.sleep(0.05)
                except OSError:
                    alive = False
                    break
            self.assertFalse(alive, f"Child process {child_pid} still alive after cancel")

    def test_cancel_all_returns_cancelled_true_and_request_ids(self):
        emitted = []
        runtime = _DaemonRuntime()
        runtime.start()
        started_evt = threading.Event()

        def _slow_job(*args, **kwargs):
            started_evt.set()
            return run_cancellable([sys.executable, "-c", "import time; time.sleep(20)"], capture_output=True)

        try:
            with patch.object(worker_daemon, "_emit_frame", side_effect=emitted.append):
                with patch.object(worker_daemon, "_handle_run_script", side_effect=_slow_job):
                    worker_daemon._handle_raw_line(
                        json.dumps({
                            "jsonrpc": "2.0",
                            "id": "req_all_1",
                            "method": "run_script",
                            "params": {"module": "engine.media_tools.analyze_video", "job_id": "job_all_1"},
                        }),
                        runtime,
                    )
                    self.assertTrue(started_evt.wait(timeout=3.0))
                    time.sleep(0.1)
                    worker_daemon._handle_raw_line(
                        json.dumps({
                            "jsonrpc": "2.0",
                            "id": "cancel_all_req",
                            "method": "cancel",
                            "params": {"all": True},
                        }),
                        runtime,
                    )
                    runtime.wait_drained(timeout=5.0)
        finally:
            runtime.stop(cancel_active=True)

        by_id = {m.get("id"): m for m in emitted if "id" in m}
        self.assertTrue(by_id["cancel_all_req"]["result"]["cancelled"])
        self.assertIn("req_all_1", by_id["cancel_all_req"]["result"]["cancelled_request_ids"])
        self.assertEqual(by_id["req_all_1"]["error"]["code"], JSONRPC_CANCELLED_ERROR)

    def test_stdin_eof_cancels_active_run_cancellable_job_and_exits_zero_quickly(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            started_flag = tmp / "started.flag"
            pid_file = tmp / "grandchild.pid"
            harness = f"""
import sys, time
from pathlib import Path
from unittest.mock import patch
import engine.cli.worker_daemon as wd
from engine.shared.process_guardian import run_cancellable

def _slow(*a, **kw):
    Path({str(started_flag)!r}).write_text("1")
    return run_cancellable(
        [sys.executable, "-c", "import os, time; open({str(pid_file)!r}, 'w').write(str(os.getpid())); time.sleep(30)"],
        capture_output=True,
    )

with patch.object(wd, "_handle_run_script", side_effect=_slow):
    raise SystemExit(wd.main([]))
"""
            proc = subprocess.Popen(
                [sys.executable, "-c", harness],
                cwd=str(ROOT_DIR),
                env=_daemon_env(),
                stdin=subprocess.PIPE,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                text=True,
                encoding="utf-8",
                bufsize=1,
            )
            try:
                _send_rpc(proc, "p0", "ping")
                resp, _ = _read_until_id(proc, "p0", timeout=10.0)
                self.assertEqual(resp["result"]["status"], "ok")

                _send_rpc(
                    proc,
                    "slow_1",
                    "run_script",
                    {"module": "engine.media_tools.analyze_video", "job_id": "job_eof"},
                )
                deadline = time.monotonic() + 5.0
                while time.monotonic() < deadline and not (started_flag.exists() and pid_file.exists()):
                    time.sleep(0.03)
                self.assertTrue(started_flag.exists() and pid_file.exists(), "Active job grandchild did not start")
                grandchild_pid = int(pid_file.read_text().strip())

                t0 = time.monotonic()
                assert proc.stdin is not None
                proc.stdin.close()
                rc = proc.wait(timeout=5.0)
                elapsed = time.monotonic() - t0
                self.assertEqual(rc, 0)
                self.assertLess(elapsed, 5.0)

                alive = True
                for _ in range(20):
                    try:
                        os.kill(grandchild_pid, 0)
                        time.sleep(0.05)
                    except OSError:
                        alive = False
                        break
                self.assertFalse(alive, f"Grandchild {grandchild_pid} survived daemon stdin EOF")
            finally:
                if proc.poll() is None:
                    proc.kill()
                    proc.wait(timeout=3)

    def test_video_path_alias_and_rpc_response_schemas(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            sample_mp4 = tmp / "schema_sample.mp4"
            subprocess.run(
                [
                    "ffmpeg", "-y",
                    "-f", "lavfi", "-i", "color=c=green:s=320x240:d=1",
                    "-f", "lavfi", "-i", "sine=frequency=440:duration=1",
                    "-c:v", "libx264", "-preset", "ultrafast",
                    "-c:a", "aac",
                    str(sample_mp4),
                ],
                capture_output=True,
                check=True,
            )
            missing_mp4 = tmp / "does_not_exist.mp4"
            fake_wav = tmp / "default_preview.wav"
            fake_wav.write_bytes(b"RIFF" + b"\x00" * 512)

            async def fake_synth(text, voice, speed, pitch, output_path=None):
                return fake_wav, 0.85, True

            emitted = []
            runtime = _DaemonRuntime()
            try:
                with patch.object(worker_daemon, "_emit_frame", side_effect=emitted.append):
                    # 1. ping schema
                    _execute_rpc("p_schema", "ping", {}, token=CancelToken(), runtime=runtime)

                    # 2. probe schema
                    _execute_rpc("pr_schema", "probe", {"video_path": str(sample_mp4)}, token=CancelToken(), runtime=runtime)

                    # 3. tts_preview omitted action defaults to preview_segment
                    with patch("engine.features.tts_studio.tts_studio_tool.synth_segment_async", side_effect=fake_synth):
                        _execute_rpc("tts_def", "tts_preview", {"text": "Xin chao"}, token=CancelToken(), runtime=runtime)

                    # 4. video_path alias accepted on translate, translate_long, merge_long
                    _execute_rpc("tr_alias", "translate", {"video_path": str(missing_mp4)}, token=CancelToken(), runtime=runtime)
                    _execute_rpc("trl_alias", "translate_long", {"video_path": str(missing_mp4)}, token=CancelToken(), runtime=runtime)
                    with patch(
                        "engine.features.long_video.orchestrator.LongVideoOrchestrator.merge_manifest_video",
                        return_value=True,
                    ) as mock_merge:
                        _execute_rpc("mrg_alias", "merge_long", {"video_path": str(sample_mp4)}, token=CancelToken(), runtime=runtime)
                        self.assertEqual(mock_merge.call_count, 1)
                        self.assertEqual(mock_merge.call_args.kwargs["video_path"], sample_mp4.resolve())
            finally:
                runtime.stop(cancel_active=False)

            by_id = {m.get("id"): m for m in emitted if "id" in m}

            ping_res = by_id["p_schema"]["result"]
            for key in ("version", "platform", "cached_models", "active_jobs", "queued_jobs"):
                self.assertIn(key, ping_res)
            self.assertIsInstance(ping_res["cached_models"], list)
            self.assertIsInstance(ping_res["active_jobs"], list)
            self.assertIsInstance(ping_res["queued_jobs"], int)

            probe_res = by_id["pr_schema"]["result"]
            for key in (
                "success", "duration", "full_duration", "size_bytes", "fps",
                "width", "height", "has_audio", "has_embedded_subtitles",
                "subtitle_count", "streams", "format",
            ):
                self.assertIn(key, probe_res)
            self.assertTrue(probe_res["success"])
            self.assertEqual(probe_res["width"], 320)
            self.assertEqual(probe_res["height"], 240)
            self.assertTrue(probe_res["has_audio"])

            tts_res = by_id["tts_def"]["result"]
            self.assertTrue(tts_res["success"])
            self.assertEqual(tts_res["audio_path"], str(fake_wav))

            # Must fail with FileNotFoundError (-32002), NOT InvalidParams (-32602)
            self.assertEqual(by_id["tr_alias"]["error"]["code"], JSONRPC_FILE_NOT_FOUND)
            self.assertEqual(by_id["trl_alias"]["error"]["code"], JSONRPC_FILE_NOT_FOUND)
            self.assertTrue(by_id["mrg_alias"]["result"]["success"])

    def test_composite_render_cancellation_preserves_caller_and_kills_child(self):
        from engine.features.render import composite_render
        from engine.shared.process_guardian import set_active_cancel_token

        with tempfile.TemporaryDirectory() as tmpdir:
            tmp = Path(tmpdir)
            src_video = tmp / "src.mp4"
            subprocess.run(
                [
                    "ffmpeg", "-y",
                    "-f", "lavfi", "-i", "color=c=blue:s=320x240:d=1",
                    "-f", "lavfi", "-i", "sine=frequency=440:duration=1",
                    "-c:v", "libx264", "-preset", "ultrafast",
                    "-c:a", "aac",
                    str(src_video),
                ],
                capture_output=True,
                check=True,
            )

            pid_file = tmp / "fake_ffmpeg.pid"
            fake_ffmpeg = tmp / "fake_ffmpeg.py"
            fake_ffmpeg.write_text(
                f"#!{sys.executable}\n"
                "import os, sys, time\n"
                f"open({str(pid_file)!r}, 'w').write(str(os.getpid()))\n"
                "sys.stdout.write('out_time_ms=100000\\n')\n"
                "sys.stdout.flush()\n"
                "time.sleep(30)\n",
                encoding="utf-8",
            )
            os.chmod(fake_ffmpeg, 0o755)

            out_video = tmp / "out.mp4"
            cfg_json = tmp / "cfg.json"
            cfg_json.write_text(
                json.dumps({
                    "videoPath": str(src_video),
                    "outputPath": str(out_video),
                    "canvas": {"width": 320, "height": 240},
                    "inpaint": {"enabled": False},
                    "subtitles": [],
                    "audioClips": [],
                    "mixState": {"origMuted": False, "origVolume": 100},
                }),
                encoding="utf-8",
            )

            token = CancelToken()

            def _cancel_after_start():
                deadline = time.monotonic() + 5.0
                while time.monotonic() < deadline and not pid_file.exists():
                    time.sleep(0.02)
                time.sleep(0.1)
                token.cancel()

            t = threading.Thread(target=_cancel_after_start, daemon=True)
            t.start()

            set_active_cancel_token(token)
            try:
                with patch.object(composite_render, "resolve_ffmpeg", return_value=str(fake_ffmpeg)):
                    with self.assertRaises(JobCancelledError):
                        composite_render.render_composite(str(cfg_json))
            finally:
                set_active_cancel_token(None)

            self.assertTrue(pid_file.exists())
            child_pid = int(pid_file.read_text().strip())
            alive = True
            for _ in range(20):
                try:
                    os.kill(child_pid, 0)
                    time.sleep(0.05)
                except OSError:
                    alive = False
                    break
            self.assertFalse(alive, f"Fake ffmpeg child {child_pid} still alive after cancel")
            # Caller is still alive if we reached this assertion and process group wasn't killed
            self.assertTrue(os.getpid() > 0)

    def test_handle_resume_does_not_set_standalone_run_step(self):
        from engine.core.pipeline_runner import PipelineRunner

        with tempfile.TemporaryDirectory() as tmpdir:
            proj = Path(tmpdir) / "proj"
            ws = proj / "workspace"
            job = JobState(workspace=ws, job_id="job_resume", input_video=str(proj / "src" / "v.mp4"))
            job.set_step_status("s14_encode", "done", output={"output_file": str(proj / "output" / "v_vi.mp4")})

            captured_resume_cfg = {}
            captured_step_cfg = {}

            def _fake_runner_run(self_runner, js, cfg):
                captured_resume_cfg.update(cfg)
                return True

            class _FakeStep:
                step_id = "s01_probe"

                def run(self, workspace, cfg, js):
                    captured_step_cfg.update(cfg)
                    return {"ok": True}

                def mark_done(self, workspace):
                    pass

            emitted = []
            runtime = _DaemonRuntime()
            try:
                with patch.object(worker_daemon, "_emit_frame", side_effect=emitted.append):
                    with patch.object(PipelineRunner, "run", autospec=True, side_effect=_fake_runner_run):
                        with patch("engine.cli.main.get_default_steps", return_value=[_FakeStep()]):
                            _execute_rpc(
                                "res_1",
                                "resume",
                                {"project_dir": str(proj), "job_id": "job_resume"},
                                token=CancelToken(),
                                runtime=runtime,
                            )
                            _execute_rpc(
                                "step_1",
                                "run_step",
                                {"project_dir": str(proj), "job_id": "job_resume", "step_id": "s01_probe"},
                                token=CancelToken(),
                                runtime=runtime,
                            )
            finally:
                runtime.stop(cancel_active=False)

            by_id = {m.get("id"): m for m in emitted if "id" in m}
            self.assertTrue(by_id["res_1"]["result"]["success"])
            self.assertNotIn("_standalone_run_step", captured_resume_cfg)
            self.assertTrue(by_id["step_1"]["result"]["output"]["ok"])
            self.assertTrue(captured_step_cfg.get("_standalone_run_step"))

    def test_execute_rpc_system_exit_while_cancelled_emits_32001(self):
        emitted = []
        runtime = _DaemonRuntime()
        tok_cancelled = CancelToken()
        tok_normal = CancelToken()

        def _exit_while_cancelled(method, params, token, req_ctx, rt):
            token.cancel()
            raise SystemExit(1)

        def _exit_normally(method, params, token, req_ctx, rt):
            raise SystemExit(1)

        try:
            with patch.object(worker_daemon, "_emit_frame", side_effect=emitted.append):
                with patch.object(worker_daemon, "_dispatch_method", side_effect=_exit_while_cancelled):
                    _execute_rpc("sys_cancel", "run_script", {}, token=tok_cancelled, runtime=runtime)
                with patch.object(worker_daemon, "_dispatch_method", side_effect=_exit_normally):
                    _execute_rpc("sys_err", "run_script", {}, token=tok_normal, runtime=runtime)
        finally:
            runtime.stop(cancel_active=False)

        by_id = {m.get("id"): m for m in emitted if "id" in m}
        self.assertEqual(by_id["sys_cancel"]["error"]["code"], JSONRPC_CANCELLED_ERROR)
        self.assertEqual(by_id["sys_err"]["error"]["code"], JSONRPC_SUBPROCESS_ERROR)

    def test_resolve_allowed_script_module_compat_and_guards(self):
        resolve_fn = worker_daemon._resolve_allowed_script_module
        self.assertEqual(resolve_fn("download.py"), "engine.features.downloader.download")
        self.assertEqual(resolve_fn("download.pyc"), "engine.features.downloader.download")
        self.assertEqual(resolve_fn("trim.py"), "engine.media_tools.trim")
        self.assertEqual(resolve_fn("storage.py"), "engine.features.cloud_storage.storage")
        self.assertEqual(
            resolve_fn("tools/media_link_tool.py"),
            "engine.features.downloader.media_link_tool",
        )
        self.assertEqual(
            resolve_fn(r"tools\media_link_tool.py"),
            "engine.features.downloader.media_link_tool",
        )
        self.assertEqual(
            resolve_fn("engine/features/downloader/download.py"),
            "engine.features.downloader.download",
        )
        with self.assertRaises(worker_daemon.InvalidParamsError):
            resolve_fn("../secret.py")
        with self.assertRaises(worker_daemon.InvalidParamsError):
            resolve_fn("/etc/passwd")


if __name__ == "__main__":
    unittest.main()
