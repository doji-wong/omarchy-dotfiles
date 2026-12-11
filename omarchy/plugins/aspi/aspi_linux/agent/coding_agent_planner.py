"""Pluggable Coding Agent Cowork bridge (claude, agy, codex, opencode) + optional OpenAI-compatible API fallback."""

from __future__ import annotations

import json
import os
import shutil
import signal
import subprocess
import sys
import tempfile
import threading
import time
import urllib.error
import urllib.request
import uuid
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Callable

from ..branding import CONTRACT_VERSION, REPO_ROOT
from ..config import AspiSettings, detect_coding_agents
from ..desktop_service import DesktopService
from .classifier import classify_tier, is_follow_up_reply, needs_visual_context
from .prompt_library import PromptLibrary

_NETWORK_ERROR_MARKERS = (
    "eai_again",
    "enotfound",
    "temporary failure in name resolution",
    "name or service not known",
    "network is unreachable",
    "no route to host",
    "could not resolve host",
    "failed to connect",
    "tls handshake timeout",
    "dial tcp",
    "offline",
)


def _looks_like_network_error(message: str) -> bool:
    low = (message or "").lower()
    return any(marker in low for marker in _NETWORK_ERROR_MARKERS)


def has_default_network_route(route_table_path: Path | None = None) -> bool:
    """Fast (<0.2ms) Linux check for an active default route in /proc/net/route.

    Returns True if a default gateway exists or if the route table cannot be read (fail-open).
    """
    path = route_table_path or Path("/proc/net/route")
    try:
        lines = path.read_text(encoding="utf-8").splitlines()
    except OSError:
        return True
    if len(lines) <= 1:
        return False
    for line in lines[1:]:
        parts = line.split()
        if len(parts) < 4:
            continue
        dest = parts[1]
        try:
            flags = int(parts[3], 16)
        except ValueError:
            continue
        # RTF_UP (0x1) | RTF_GATEWAY (0x2) on destination 0.0.0.0
        if dest == "00000000" and (flags & 0x3) == 0x3:
            return True
    return False


def discover_local_api_target(settings: AspiSettings, timeout: float = 0.45) -> tuple[str, str] | None:
    """Probe a local OpenAI-compatible/Ollama server (127.0.0.1) and return (base_url, model_id) if ready."""
    base = (settings.apiBaseURL or "http://127.0.0.1:11434/v1").strip().rstrip("/")
    if not any(host in base for host in ("127.0.0.1", "localhost", "[::1]")):
        return None
    url = base if base.endswith("/models") else f"{base}/models"
    req = urllib.request.Request(url, method="GET")
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            data = json.loads(resp.read().decode("utf-8"))
    except Exception:
        return None
    if settings.apiModel:
        return base, settings.apiModel
    models = data.get("data") if isinstance(data, dict) else None
    if isinstance(models, list):
        for entry in models:
            if isinstance(entry, dict) and entry.get("id"):
                return base, str(entry["id"])
    return None


@dataclass(frozen=True)
class TierProfile:
    """Per-tier run budget: how long the CLI may run, whether to resume the session, which model and effort."""

    tier: str
    timeout: int
    resume: bool
    model: str
    effort: str = ""
    inactivity_timeout: int = 0


# A short reply ("yes", "the second one") this soon after a task continues that task's session.
FOLLOW_UP_WINDOW_SECONDS = 600
# Warm persistent stream-json worker recycling limits for quick/answer turns.
WARM_WORKER_MAX_TURNS = 12
WARM_WORKER_IDLE_SECONDS = 600


class _WarmWorkerBroken(Exception):
    """Internal signal that a warm CLI worker exited unexpectedly; caller falls back to one-shot."""


@dataclass
class _WarmAgyWorker:
    """Long-lived `agy --input-format stream-json --output-format stream-json` process for fast turns."""

    key: tuple[str, ...]
    proc: subprocess.Popen
    turns: int = 0
    last_used_at: float = 0.0
    in_use: bool = False
    stderr_tail: list[str] | None = None


def codex_sandbox_args(safety_mode: str) -> list[str]:
    """Map Aspi's safetyMode onto Codex's OS-level sandbox.

    unrestricted -> no sandbox. Otherwise shell commands may write only inside the workspace
    (and /tmp); network stays on because Aspi's own HTTP API on 127.0.0.1 needs it.
    Uses `-c sandbox_mode=...` because `codex exec resume` has no `-s` flag.
    """
    if safety_mode == "unrestricted":
        return ["-c", 'sandbox_mode="danger-full-access"']
    return ["-c", 'sandbox_mode="workspace-write"', "-c", "sandbox_workspace_write.network_access=true"]


@dataclass
class _RunState:
    """Mutable state of one agent run. Runs are independent: Stop or a timeout touches only its own."""

    proc: subprocess.Popen | None = None
    cancelled: bool = False
    timed_out: bool = False
    timeout_reason: str = ""
    started_at: float = 0.0
    last_activity_at: float = 0.0
    prompt: str = ""
    tier: str = ""


def tier_profile(tier: str, settings: AspiSettings) -> TierProfile:
    raw_timeout = int(settings.timeoutSeconds)
    # 0 disables the timeout; positive values use the user's timeoutSeconds across every tier (no 90s cap).
    main_timeout = 0 if raw_timeout <= 0 else max(15, raw_timeout)
    raw_inactivity = int(getattr(settings, "inactivityTimeoutSeconds", 0) or 0)
    inactivity_timeout = 0 if raw_inactivity <= 0 else max(1, raw_inactivity)
    if tier == "answer":
        return TierProfile(tier, main_timeout, False, settings.quickModel or settings.codingAgentModel, "low", inactivity_timeout)
    if tier == "quick":
        return TierProfile(tier, main_timeout, False, settings.quickModel or settings.codingAgentModel, "low", inactivity_timeout)
    # Only multi-step tasks continue the shared session, so one-off commands do not pile up context.
    return TierProfile("task", main_timeout, bool(settings.persistSession), settings.codingAgentModel, "", inactivity_timeout)


def _pretty_tool_label(tool_name: str, step_index: int) -> str:
    clean = tool_name.split("__")[-1]
    labels = {
        "observe_desktop": "Reading screen...",
        "get_window_state": "Inspecting window...",
        "list_apps": "Checking apps...",
        "list_windows": "Checking windows...",
        "open_app": "Opening app...",
        "highlight_window": "Showing window...",
        "fetch_window": "Fetching window...",
        "click": "Clicking...",
        "move_mouse": "Moving mouse...",
        "pointer_drag": "Dragging...",
        "mouse_down": "Holding mouse...",
        "mouse_up": "Releasing mouse...",
        "wait": "Waiting...",
        "type_text": "Typing...",
        "press_key": "Pressing key...",
        "scroll": "Scrolling...",
        "drag": "Moving window...",
        "resize": "Resizing window...",
        "set_window_frame": "Arranging window...",
        "music_control": "Controlling music...",
        "open_url": "Opening site...",
        "search_web": "Searching web...",
        "search_site": "Searching site...",
        "Read": "Reading file...",
        "Edit": "Editing file...",
        "Write": "Writing file...",
        "Bash": "Running command...",
        "Glob": "Scanning workspace...",
        "Grep": "Searching files...",
    }
    action = labels.get(clean, f"Using {clean}...")
    return f"Step {max(1, step_index)}: {action}"


def extract_session_id(event: dict[str, Any]) -> str | None:
    """Pull a resumable session/conversation/thread ID out of any supported CLI stream event."""
    for key in ("session_id", "sessionID", "conversation_id", "thread_id"):
        value = event.get(key)
        if isinstance(value, str) and value:
            return value
    result = event.get("result")
    if isinstance(result, dict):
        value = result.get("conversation_id") or result.get("session_id")
        if isinstance(value, str) and value:
            return value
    return None


class CodingAgentPlanner:
    """Drives Aspi via the user's installed coding agent CLI (no separate API key required), with optional API fallback."""

    def __init__(
        self,
        desktop: DesktopService,
        base_url_provider: Callable[[], str | None],
        prompts: PromptLibrary | None = None,
    ) -> None:
        self._desktop = desktop
        self._base_url_provider = base_url_provider
        self._prompts = prompts or PromptLibrary()
        self._lock = threading.RLock()
        # Active runs keyed by cursor/run id; several runs may be in flight at once.
        self._runs: dict[str, _RunState] = {}
        # Each HTTP request runs on its own thread; this holds that thread's run id so the
        # CLI launchers (which only know the shared cursor id) register under the right run.
        self._local = threading.local()
        self._session_ids: dict[str, str] = {}
        self._last_task_at = 0.0
        self._last_quick_at = 0.0
        self._warm_agy: _WarmAgyWorker | None = None

    @property
    def prompts(self) -> PromptLibrary:
        return self._prompts

    def system_prompt(self, tier: str, settings: AspiSettings, *, has_mcp: bool = True) -> str:
        return self._prompts.compose_system_prompt(
            tier,
            safety_mode=settings.safetyMode,
            interaction_mode=settings.interactionMode,
            workspace_dir=settings.workspaceDir,
            base_url=self._base_url_provider() or "",
            has_mcp=has_mcp,
        )

    def reset_sessions(self) -> None:
        with self._lock:
            self._session_ids.clear()
            self._last_task_at = 0.0
            self._last_quick_at = 0.0
        self._close_warm_agy()

    def _close_warm_agy(self, target: _WarmAgyWorker | None = None) -> None:
        with self._lock:
            worker = self._warm_agy
            if worker is None or (target is not None and worker is not target):
                return
            self._warm_agy = None
        for stream in (worker.proc.stdin, worker.proc.stdout, worker.proc.stderr):
            try:
                if stream and not stream.closed:
                    stream.close()
            except Exception:
                pass
        self._kill(worker.proc)
        try:
            worker.proc.wait(timeout=1.0)
        except Exception:
            pass

    @staticmethod
    def _drain_stderr(proc: subprocess.Popen, tail: list[str]) -> None:
        try:
            if proc.stderr is None:
                return
            for line in proc.stderr:
                text = line.strip()
                if text:
                    tail.append(text)
                    if len(tail) > 20:
                        del tail[:-20]
        except Exception:
            pass

    def _acquire_warm_agy(
        self,
        *,
        key: tuple[str, ...],
        cmd: list[str],
        workdir: str,
        env: dict[str, str],
    ) -> tuple[_WarmAgyWorker | None, bool]:
        """Return (worker, is_warm_hit). Returns (None, False) if the warm worker is busy."""
        retired: _WarmAgyWorker | None = None
        now = time.time()
        with self._lock:
            existing = self._warm_agy
            if existing is not None:
                if existing.in_use:
                    return None, False
                alive = existing.proc.poll() is None
                fresh = (
                    alive
                    and existing.key == key
                    and existing.turns < WARM_WORKER_MAX_TURNS
                    and (now - existing.last_used_at) < WARM_WORKER_IDLE_SECONDS
                )
                if fresh:
                    existing.in_use = True
                    return existing, True
                retired = existing
                self._warm_agy = None

        if retired is not None:
            try:
                if retired.proc.stdin and not retired.proc.stdin.closed:
                    retired.proc.stdin.close()
            except Exception:
                pass
            self._kill(retired.proc)

        proc = subprocess.Popen(
            cmd,
            cwd=workdir,
            env=env,
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            bufsize=1,
            start_new_session=True,
        )
        tail: list[str] = []
        threading.Thread(target=self._drain_stderr, args=(proc, tail), daemon=True).start()
        worker = _WarmAgyWorker(key=key, proc=proc, turns=0, last_used_at=now, in_use=True, stderr_tail=tail)
        with self._lock:
            if self._warm_agy is None:
                self._warm_agy = worker
        return worker, False

    def effective_tier(self, prompt: str) -> str:
        """classify_tier, except a short reply right after a task/quick run keeps context."""
        tier = classify_tier(prompt)
        if tier != "task" and is_follow_up_reply(prompt):
            now = time.time()
            with self._lock:
                recent_task = now - self._last_task_at < FOLLOW_UP_WINDOW_SECONDS
                recent_quick = now - self._last_quick_at < FOLLOW_UP_WINDOW_SECONDS
            if recent_task:
                return "task"
            if tier == "answer" and recent_quick:
                return "quick"
        return tier

    def session_snapshot(self) -> dict[str, Any]:
        now = time.monotonic()
        with self._lock:
            live: list[str] = []
            active_runs: list[dict[str, Any]] = []
            for rid, st in self._runs.items():
                if st.proc is None or st.proc.poll() is None:
                    live.append(rid)
                    active_runs.append(
                        {
                            "runId": rid,
                            "prompt": st.prompt[:200],
                            "tier": st.tier,
                            "elapsedSeconds": round(max(0.0, now - st.started_at), 1) if st.started_at else 0.0,
                            "idleSeconds": round(max(0.0, now - st.last_activity_at), 1) if st.last_activity_at else 0.0,
                        }
                    )
            return {
                "sessions": dict(self._session_ids),
                "activeRun": bool(live),
                "activeRunIds": live,
                "activeRuns": active_runs,
            }

    # ---- per-run state -------------------------------------------------

    def _begin_run_state(self, run_id: str, prompt: str = "", tier: str = "") -> None:
        now = time.monotonic()
        with self._lock:
            self._runs[run_id] = _RunState(started_at=now, last_activity_at=now, prompt=prompt, tier=tier)

    def _touch_activity(self, run_id: str) -> None:
        with self._lock:
            state = self._runs.get(run_id)
            if state is not None:
                state.last_activity_at = time.monotonic()

    def _start_inactivity_watchdog(self, run_id: str, inactivity_timeout: int) -> threading.Event | None:
        if inactivity_timeout <= 0:
            return None
        stop_event = threading.Event()
        poll_interval = min(5.0, max(0.05, float(inactivity_timeout) / 4.0))

        def _watch() -> None:
            while not stop_event.wait(poll_interval):
                with self._lock:
                    state = self._runs.get(run_id)
                    if state is None or state.cancelled or state.timed_out:
                        return
                    idle = time.monotonic() - state.last_activity_at
                if idle >= float(inactivity_timeout):
                    self._on_timeout(run_id, reason="inactivity")
                    return

        threading.Thread(target=_watch, daemon=True).start()
        return stop_event

    def _end_run_state(self, run_id: str) -> None:
        with self._lock:
            self._runs.pop(run_id, None)

    def _attach_proc(self, run_id: str, proc: subprocess.Popen) -> None:
        with self._lock:
            state = self._runs.setdefault(run_id, _RunState())
            state.proc = proc
            already_cancelled = state.cancelled
        if already_cancelled:
            # Stop was pressed while the context was still being gathered.
            self._kill(proc)

    @staticmethod
    def _kill(proc: subprocess.Popen) -> None:
        if proc.poll() is not None:
            return
        try:
            os.killpg(os.getpgid(proc.pid), signal.SIGTERM)
        except Exception:
            try:
                proc.terminate()
            except Exception:
                pass

    def cancel_active(self, run_id: str | None = None) -> bool:
        """Stop one run (run_id) or every active run. Returns True if anything was stopped."""
        with self._lock:
            if run_id:
                targets = [self._runs[run_id]] if run_id in self._runs else []
            else:
                targets = list(self._runs.values())
            for state in targets:
                state.cancelled = True
            procs = [st.proc for st in targets if st.proc is not None]
        for proc in procs:
            self._kill(proc)
        return bool(targets)

    def _on_timeout(self, run_id: str, reason: str = "wall_clock") -> None:
        with self._lock:
            state = self._runs.get(run_id)
            if state is None:
                return
            state.timed_out = True
            state.timeout_reason = reason
        self.cancel_active(run_id)

    def _was_timed_out(self, run_id: str) -> bool:
        with self._lock:
            state = self._runs.get(run_id)
            return bool(state and state.timed_out)

    def _timeout_reason(self, run_id: str) -> str:
        with self._lock:
            state = self._runs.get(run_id)
            return state.timeout_reason if state else ""

    def _was_cancelled(self, run_id: str) -> bool:
        with self._lock:
            state = self._runs.get(run_id)
            return bool(state and state.cancelled)

    def build_context_prompt(
        self,
        prompt: str,
        selected_window: str | None,
        settings: AspiSettings,
        include_http_hint: bool = False,
        tier: str | None = None,
    ) -> tuple[str, str | None]:
        """The user-turn text: the request plus only as much desktop context as the tier needs.

        answer -> no desktop snapshot at all (the agent can still call tools if needed)
        quick  -> apps + windows; screenshot + AT-SPI only when the request is visual
        task   -> full snapshot of the target window
        """
        tier = tier or classify_tier(prompt)
        shot_path = None
        snapshot_block = ""

        if tier != "answer":
            t_obs0 = time.perf_counter()
            visual = tier == "task" or needs_visual_context(prompt)
            obs = self._desktop.observe_desktop(
                selected_window=selected_window,
                max_nodes=220,
                image_mode="path" if visual else "omit",
                include_window_state=visual,
            )
            timings = getattr(self._local, "timings", None)
            if isinstance(timings, dict):
                timings["observeMs"] = round((time.perf_counter() - t_obs0) * 1000.0, 1)
            if obs.get("observedWindow") and obs["observedWindow"].get("screenshot"):
                shot_path = obs["observedWindow"]["screenshot"].get("imagePath")

            compact_obs: dict[str, Any] = {
                "frontmostApp": obs.get("frontmostApp"),
                "runningApps": [
                    {"name": a["name"], "bundleID": a["bundleID"], "onscreenWindowCount": a["onscreenWindowCount"]}
                    for a in (obs.get("runningApps") or [])[:12]
                ],
                "frontmostWindows": [
                    {"windowID": w["windowID"], "title": w["title"], "bundleID": w["bundleID"], "frame": w["frameAppKit"], "isFocused": w["isFocused"]}
                    for w in (obs.get("frontmostWindows") or [])[:8]
                ],
                "mouse": obs.get("currentMouseAppKit"),
                "selectedWindowHint": selected_window,
            }
            if shot_path:
                shot = obs["observedWindow"]["screenshot"] or {}
                compact_obs["screenshotPath"] = shot_path
                compact_obs["screenshotPixelSize"] = [shot.get("pixelWidth"), shot.get("pixelHeight")]
                compact_obs["atspiPreview"] = (
                    ((obs.get("observedWindow") or {}).get("tree") or {}).get("renderedTextPreview", "")[:900]
                )
            snapshot_block = f"Desktop snapshot (taken just now):\n{json.dumps(compact_obs, ensure_ascii=False)}\n"

        # TOOLS.md already documents the HTTP fallback for every tier except 'answer'.
        base_url = self._base_url_provider()
        http_block = ""
        if include_http_hint and base_url and tier == "answer":
            http_block = (
                f"If you need a desktop action and Aspi's MCP tools are not loaded, POST JSON to "
                f"{base_url}/v1/<action> (for example {base_url}/v1/open_app) with curl.\n"
            )

        full_prompt = (
            f"User request: {prompt}\n"
            f"Workspace directory: {settings.workspaceDir}\n"
            f"{http_block}"
            f"{snapshot_block}"
        )
        return full_prompt, shot_path

    def run(
        self,
        prompt: str,
        settings: AspiSettings,
        selected_window: str | None = None,
        cursor: dict[str, Any] | None = None,
        on_delta: Callable[[str], None] | None = None,
    ) -> dict[str, Any]:
        tier = self.effective_tier(prompt)
        profile = tier_profile(tier, settings)
        if settings.backend == "api":
            result = self._run_openai_compatible_api(prompt, settings, selected_window, cursor, on_delta)
            result["tier"] = tier
            return result

        # Offline fast-path: if the machine has no default network route, avoid a 90s cloud CLI timeout.
        if not has_default_network_route():
            local_target = discover_local_api_target(settings)
            if local_target is not None:
                local_settings = AspiSettings(**settings.__dict__)
                local_settings.apiBaseURL, local_settings.apiModel = local_target
                result = self._run_openai_compatible_api(prompt, local_settings, selected_window, cursor, on_delta)
                result["tier"] = "offline_local"
                result["warnings"] = [
                    f"Offline mode: ran locally via {local_target[1]}.",
                    *(result.get("warnings") or []),
                ]
                return result
            return {
                "contractVersion": CONTRACT_VERSION,
                "ok": False,
                "status": "offline",
                "summary": "You are offline and no local model (Ollama) is running. Built-in and learned desktop commands still work offline.",
                "steps": [],
                "warnings": ["Start Ollama locally for offline AI answers, or reconnect to use your cloud coding agent."],
                "suggestedActions": [],
                "tier": tier,
            }

        agent_id = settings.codingAgent
        binary = shutil.which(agent_id)
        if not binary:
            # Auto-fallback to any installed coding agent
            detected = [a for a in detect_coding_agents() if a["available"]]
            if detected:
                agent_id = str(detected[0]["id"])
                binary = str(detected[0]["path"])
            else:
                return {
                    "contractVersion": CONTRACT_VERSION,
                    "ok": False,
                    "status": "unavailable",
                    "summary": "No coding agent CLI (claude, agy, codex, opencode) was found on PATH.",
                    "steps": [],
                    "warnings": ["Install a coding agent CLI or enable the optional API backend in Settings -> Agent Modes."],
                    "suggestedActions": [],
                }

        session = self._desktop.cursor.begin_run(cursor)
        cid = session["id"]
        steps: list[dict[str, Any]] = []
        warnings: list[str] = []
        # The cursor id is shared by every run from the panel, so runs get their own id.
        run_id = uuid.uuid4().hex[:12]
        t_run0 = time.perf_counter()
        timings: dict[str, float] = {}
        self._local.run_id = run_id
        self._local.timings = timings
        self._begin_run_state(run_id, prompt=prompt, tier=tier)

        try:
            if agent_id == "claude":
                summary = self._run_claude(binary, prompt, settings, selected_window, cid, steps, warnings, on_delta, profile)
            elif agent_id == "agy":
                summary = self._run_agy(binary, prompt, settings, selected_window, cid, steps, warnings, on_delta, profile)
            elif agent_id == "codex":
                summary = self._run_codex(binary, prompt, settings, selected_window, cid, steps, warnings, on_delta, profile)
            elif agent_id == "opencode":
                summary = self._run_opencode(binary, prompt, settings, selected_window, cid, steps, warnings, on_delta, profile)
            else:
                raise RuntimeError(f"Unsupported coding agent: {agent_id}")

            timings["totalMs"] = round((time.perf_counter() - t_run0) * 1000.0, 1)

            if self._was_timed_out(run_id):
                reason = self._timeout_reason(run_id)
                if reason == "inactivity":
                    note = f"Timed out after {profile.inactivity_timeout} s of inactivity."
                    warn = (
                        f"The {tier} run produced no output for {profile.inactivity_timeout} s. "
                        "Raise or disable Inactivity Safeguard in Settings if this task runs silently for long stretches."
                    )
                else:
                    note = f"Timed out after {profile.timeout} s."
                    warn = f"The {tier} run hit its {profile.timeout} s limit. Set Task Timeout to Unlimited in Settings for longer tasks."
                self._desktop.cursor.failure(cid, note)
                self._desktop.cursor.finish_run(cid, ok=False, summary=note)
                return {
                    "contractVersion": CONTRACT_VERSION,
                    "ok": False,
                    "status": "failed",
                    "summary": note,
                    "steps": steps,
                    "warnings": warnings + [warn],
                    "suggestedActions": [],
                    "tier": tier,
                    "runId": run_id,
                    "timings": dict(timings),
                }

            if self._was_cancelled(run_id):
                self._desktop.cursor.failure(cid, "Cancelled by user.")
                self._desktop.cursor.finish_run(cid, ok=False, summary="Cancelled.")
                return {
                    "contractVersion": CONTRACT_VERSION,
                    "ok": False,
                    "status": "failed",
                    "summary": "Stopped by user.",
                    "steps": steps,
                    "warnings": warnings + ["Run was cancelled via Stop/Cancel."],
                    "suggestedActions": [],
                    "tier": tier,
                    "runId": run_id,
                    "timings": dict(timings),
                }

            self._desktop.cursor.finish_run(cid, ok=True, summary=summary)
            return {
                "contractVersion": CONTRACT_VERSION,
                "ok": True,
                "status": "completed",
                "summary": summary or "Completed.",
                "steps": steps,
                "warnings": warnings,
                "suggestedActions": [],
                "tier": tier,
                "runId": run_id,
                "timings": dict(timings),
            }
        except Exception as exc:
            timings["totalMs"] = round((time.perf_counter() - t_run0) * 1000.0, 1)
            msg = str(exc)
            # If the cloud CLI failed due to a network error, try a local Ollama/OpenAI-compatible server automatically.
            if _looks_like_network_error(msg):
                local_target = discover_local_api_target(settings)
                if local_target is not None:
                    local_settings = AspiSettings(**settings.__dict__)
                    local_settings.apiBaseURL, local_settings.apiModel = local_target
                    local_res = self._run_openai_compatible_api(prompt, local_settings, selected_window, cursor, on_delta)
                    local_res["tier"] = "offline_local"
                    local_res["warnings"] = [
                        f"Cloud agent unreachable; fell back to local model {local_target[1]}.",
                        *(local_res.get("warnings") or []),
                    ]
                    return local_res
            self._desktop.cursor.failure(cid, msg)
            self._desktop.cursor.finish_run(cid, ok=False, summary=msg)
            return {
                "contractVersion": CONTRACT_VERSION,
                "ok": False,
                "status": "failed",
                "summary": f"{agent_id} agent could not complete the request: {msg}",
                "steps": steps,
                "warnings": warnings + [msg],
                "suggestedActions": [],
                "tier": tier,
                "runId": run_id,
                "timings": dict(timings),
            }
        finally:
            self._end_run_state(run_id)
            self._local.run_id = None
            self._local.timings = None
            now = time.time()
            with self._lock:
                if tier == "task":
                    self._last_task_at = now
                elif tier == "quick":
                    self._last_quick_at = now

    def _write_mcp_config(self, cursor_id: str) -> Path:
        base_url = self._base_url_provider() or ""
        cfg = {
            "mcpServers": {
                "aspi": {
                    "command": sys.executable,
                    "args": ["-m", "aspi_linux.mcp_server"],
                    "env": {
                        "PYTHONPATH": str(REPO_ROOT),
                        "ASPI_BASE_URL": base_url,
                        "ASPI_CURSOR_ID": cursor_id,
                    },
                }
            }
        }
        fd, tmp_name = tempfile.mkstemp(prefix="aspi-mcp-", suffix=".json")
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            json.dump(cfg, fh)
        return Path(tmp_name)

    def _run_claude(
        self,
        binary: str,
        prompt: str,
        settings: AspiSettings,
        selected_window: str | None,
        cid: str,
        steps: list[dict[str, Any]],
        warnings: list[str],
        on_delta: Callable[[str], None] | None,
        profile: TierProfile | None = None,
    ) -> str:
        profile = profile or tier_profile(classify_tier(prompt), settings)
        full_prompt, _ = self.build_context_prompt(prompt, selected_window, settings, include_http_hint=False, tier=profile.tier)
        mcp_path = self._write_mcp_config(cid)
        try:
            perm_mode = "auto" if settings.safetyMode != "unrestricted" else "bypassPermissions"
            cmd = [
                binary,
                "-p",
                "--output-format",
                "stream-json",
                "--verbose",
                "--mcp-config",
                str(mcp_path),
                # Only load Aspi's MCP server: skipping the user's global MCP servers saves ~1.8s startup
                # and ~6.5k context tokens per run.
                "--strict-mcp-config",
                # Pre-approve every Aspi desktop tool so headless (-p) runs never stall on a permission check.
                "--allowedTools",
                "mcp__aspi",
                "--permission-mode",
                perm_mode,
                "--append-system-prompt",
                self.system_prompt(profile.tier, settings),
            ]
            if on_delta is not None:
                # Token-level deltas so the answer bubble fills in live instead of per finished message.
                cmd.append("--include-partial-messages")
            if profile.model:
                cmd.extend(["--model", profile.model])
            if profile.resume and self._session_ids.get("claude"):
                cmd.extend(["--resume", self._session_ids["claude"]])
            cmd.append(full_prompt)

            return self._stream_ndjson_cli(
                cmd=cmd,
                cwd=settings.workspaceDir,
                agent_key="claude",
                cid=cid,
                steps=steps,
                warnings=warnings,
                timeout=profile.timeout,
                inactivity_timeout=profile.inactivity_timeout,
                on_delta=on_delta,
                capture_session=profile.resume or not settings.persistSession,
            )
        finally:
            mcp_path.unlink(missing_ok=True)

    def _run_agy(
        self,
        binary: str,
        prompt: str,
        settings: AspiSettings,
        selected_window: str | None,
        cid: str,
        steps: list[dict[str, Any]],
        warnings: list[str],
        on_delta: Callable[[str], None] | None,
        profile: TierProfile | None = None,
    ) -> str:
        profile = profile or tier_profile(classify_tier(prompt), settings)
        full_prompt, _ = self.build_context_prompt(prompt, selected_window, settings, include_http_hint=True, tier=profile.tier)

        # Use a warm persistent stream-json worker for one-off answer/quick turns to skip CLI+MCP cold start.
        if settings.warmWorker and not profile.resume:
            try:
                warm_result = self._run_agy_warm(
                    binary=binary,
                    raw_prompt=prompt,
                    full_prompt=full_prompt,
                    settings=settings,
                    cid=cid,
                    steps=steps,
                    warnings=warnings,
                    on_delta=on_delta,
                    profile=profile,
                )
                if warm_result is not None:
                    return warm_result
            except _WarmWorkerBroken:
                # Worker exited unexpectedly before finishing; fall back cleanly to one-shot invocation.
                pass

        combined = f"{self.system_prompt(profile.tier, settings, has_mcp=False)}\n\n{full_prompt}"
        cmd = [
            binary,
            "--output-format",
            "stream-json",
            "--mode",
            "auto",
            "--disable-slash-commands",
        ]
        if settings.safetyMode != "confirm_destructive":
            cmd.append("--dangerously-skip-permissions")
        if profile.model:
            cmd.extend(["--model", profile.model])
        if profile.effort:
            cmd.extend(["--effort", profile.effort])
        if profile.resume and self._session_ids.get("agy"):
            cmd.extend(["--conversation", self._session_ids["agy"]])
        cmd.extend(["-p", combined])

        return self._stream_ndjson_cli(
            cmd=cmd,
            cwd=settings.workspaceDir,
            agent_key="agy",
            cid=cid,
            steps=steps,
            warnings=warnings,
            timeout=profile.timeout,
            inactivity_timeout=profile.inactivity_timeout,
            on_delta=on_delta,
            capture_session=profile.resume or not settings.persistSession,
        )

    def _run_agy_warm(
        self,
        *,
        binary: str,
        raw_prompt: str,
        full_prompt: str,
        settings: AspiSettings,
        cid: str,
        steps: list[dict[str, Any]],
        warnings: list[str],
        on_delta: Callable[[str], None] | None,
        profile: TierProfile,
    ) -> str | None:
        """Run one quick/answer turn on a warm persistent `agy --input-format stream-json` worker.

        Returns None when the warm worker is busy (caller should run one-shot).
        Raises _WarmWorkerBroken if the worker crashed mid-turn so caller can retry one-shot.
        """
        workdir = settings.workspaceDir if Path(settings.workspaceDir).is_dir() else str(Path.home())
        base_url = self._base_url_provider() or ""
        env = dict(os.environ)
        env["ASPI_BASE_URL"] = base_url
        env["ASPI_CURSOR_ID"] = cid

        cmd = [
            binary,
            "--input-format",
            "stream-json",
            "--output-format",
            "stream-json",
            "--mode",
            "auto",
            "--disable-slash-commands",
        ]
        if settings.safetyMode != "confirm_destructive":
            cmd.append("--dangerously-skip-permissions")
        if profile.model:
            cmd.extend(["--model", profile.model])
        if profile.effort:
            cmd.extend(["--effort", profile.effort])

        key = (binary, workdir, settings.safetyMode, settings.interactionMode, profile.model, profile.effort, base_url)
        worker, is_warm_hit = self._acquire_warm_agy(key=key, cmd=cmd, workdir=workdir, env=env)
        if worker is None:
            return None

        timings = getattr(self._local, "timings", None)
        if isinstance(timings, dict):
            timings["warmWorker"] = 1.0 if is_warm_hit else 0.0

        run_id = getattr(self._local, "run_id", None) or cid
        self._attach_proc(run_id, worker.proc)
        self._desktop.cursor.thinking(cid, "Thinking (agy warm)..." if is_warm_hit else "Thinking (agy)...")

        if worker.turns == 0:
            # Seed the warm worker once with the quick-tier system prompt (covers both answer and quick turns).
            turn_text = f"{self.system_prompt('quick', settings, has_mcp=False)}\n\n{full_prompt}"
        elif is_follow_up_reply(raw_prompt):
            turn_text = f"[Follow-up to your previous turn]\n{full_prompt}"
        else:
            turn_text = f"[New independent quick request]\n{full_prompt}"

        timer: threading.Timer | None = None
        if profile.timeout > 0:
            timer = threading.Timer(float(profile.timeout), self._on_timeout, args=(run_id,))
            timer.daemon = True
            timer.start()
        inactivity_stop = self._start_inactivity_watchdog(run_id, profile.inactivity_timeout)

        t_turn0 = time.perf_counter()
        final_result = ""
        accumulated_text: list[str] = []
        stream_state: dict[str, Any] = {"partial": False}
        got_result = False
        broken = False

        try:
            assert worker.proc.stdin is not None and worker.proc.stdout is not None
            payload = json.dumps({"event": "user", "message": {"content": turn_text}}, ensure_ascii=False)
            worker.proc.stdin.write(payload + "\n")
            worker.proc.stdin.flush()

            for raw_line in worker.proc.stdout:
                self._touch_activity(run_id)
                line = raw_line.strip()
                if not line:
                    continue
                if isinstance(timings, dict) and "firstEventMs" not in timings:
                    timings["firstEventMs"] = round((time.perf_counter() - t_turn0) * 1000.0, 1)
                try:
                    event = json.loads(line)
                except json.JSONDecodeError:
                    continue

                prev_acc = len(accumulated_text)
                prev_steps = len(steps)
                self._consume_stream_event(
                    event=event,
                    agent_key="agy",
                    cid=cid,
                    steps=steps,
                    accumulated_text=accumulated_text,
                    on_delta=on_delta,
                    stream_state=stream_state,
                )
                if isinstance(timings, dict) and "firstTokenMs" not in timings and (
                    len(accumulated_text) > prev_acc or len(steps) > prev_steps
                ):
                    timings["firstTokenMs"] = round((time.perf_counter() - t_turn0) * 1000.0, 1)

                if event.get("event") == "result" and isinstance(event.get("result"), dict):
                    got_result = True
                    res_obj = event["result"]
                    resp_text = res_obj.get("response")
                    if isinstance(resp_text, str) and resp_text.strip():
                        final_result = resp_text.strip()
                    if res_obj.get("status") not in (None, "SUCCESS") and not final_result:
                        err = str(res_obj.get("error") or res_obj.get("status"))
                        warnings.append(err[:400])
                    break
        except (BrokenPipeError, OSError):
            broken = True
        finally:
            if timer is not None:
                timer.cancel()
            if inactivity_stop is not None:
                inactivity_stop.set()
            # Detach proc from per-run state before releasing worker so late cancels don't kill an idle worker.
            with self._lock:
                st = self._runs.get(run_id)
                if st is not None and st.proc is worker.proc:
                    st.proc = None

            cancelled_or_timed_out = self._was_cancelled(run_id) or self._was_timed_out(run_id)
            if broken or not got_result or cancelled_or_timed_out or worker.proc.poll() is not None:
                worker.in_use = False
                self._close_warm_agy(worker)
            else:
                worker.turns += 1
                worker.last_used_at = time.time()
                worker.in_use = False
                if worker.turns >= WARM_WORKER_MAX_TURNS:
                    self._close_warm_agy(worker)

        if not got_result:
            if self._was_cancelled(run_id) or self._was_timed_out(run_id):
                return ""
            raise _WarmWorkerBroken("Warm agy worker exited before emitting a result event.")

        if final_result:
            return final_result
        if accumulated_text:
            return "".join(accumulated_text).strip()
        return "Completed."

    def _run_codex(
        self,
        binary: str,
        prompt: str,
        settings: AspiSettings,
        selected_window: str | None,
        cid: str,
        steps: list[dict[str, Any]],
        warnings: list[str],
        on_delta: Callable[[str], None] | None,
        profile: TierProfile | None = None,
    ) -> str:
        profile = profile or tier_profile(classify_tier(prompt), settings)
        full_prompt, shot_path = self.build_context_prompt(prompt, selected_window, settings, include_http_hint=True, tier=profile.tier)
        resume_id = self._session_ids.get("codex") if profile.resume else None
        # A resumed thread already holds Aspi's instructions from its first turn; resend only the request.
        combined = full_prompt if resume_id else f"{self.system_prompt(profile.tier, settings)}\n\n{full_prompt}"
        base_url = self._base_url_provider() or ""
        cmd = [binary, "exec", *(["resume"] if resume_id else []), "--json"]
        cmd += [
            # Aspi runs in workspaceDir (default: $HOME), which is usually not a git repo.
            "--skip-git-repo-check",
            *codex_sandbox_args(settings.safetyMode),
            "-c",
            f'mcp_servers.aspi.command="{sys.executable}"',
            "-c",
            'mcp_servers.aspi.args=["-m","aspi_linux.mcp_server"]',
            "-c",
            f'mcp_servers.aspi.env.PYTHONPATH="{REPO_ROOT}"',
            "-c",
            f'mcp_servers.aspi.env.ASPI_BASE_URL="{base_url}"',
            "-c",
            f'mcp_servers.aspi.env.ASPI_CURSOR_ID="{cid}"',
            # Pre-approve Aspi's own desktop tools (as --allowedTools mcp__aspi does for Claude).
            # Without this, sandboxed headless runs refuse every Aspi tool call: "MCP tool call
            # requires approval, but approval policy is never". Shell commands stay sandboxed.
            "-c",
            'mcp_servers.aspi.default_tools_approval_mode="approve"',
        ]
        if shot_path and Path(shot_path).exists():
            cmd.extend(["-i", shot_path])
        if profile.model:
            cmd.extend(["-c", f'model="{profile.model}"'])
        if profile.effort:
            cmd.extend(["-c", f'model_reasoning_effort="{profile.effort}"'])
        # `--` stops variadic `-i <FILE>...` from swallowing the prompt as an image path.
        cmd.extend(["--", *([resume_id] if resume_id else []), combined])
        return self._stream_ndjson_cli(
            cmd=cmd,
            cwd=settings.workspaceDir,
            agent_key="codex",
            cid=cid,
            steps=steps,
            warnings=warnings,
            timeout=profile.timeout,
            inactivity_timeout=profile.inactivity_timeout,
            on_delta=on_delta,
            capture_session=profile.resume or not settings.persistSession,
        )

    def _run_opencode(
        self,
        binary: str,
        prompt: str,
        settings: AspiSettings,
        selected_window: str | None,
        cid: str,
        steps: list[dict[str, Any]],
        warnings: list[str],
        on_delta: Callable[[str], None] | None,
        profile: TierProfile | None = None,
    ) -> str:
        profile = profile or tier_profile(classify_tier(prompt), settings)
        full_prompt, shot_path = self.build_context_prompt(prompt, selected_window, settings, include_http_hint=True, tier=profile.tier)
        combined = f"{self.system_prompt(profile.tier, settings, has_mcp=False)}\n\n{full_prompt}"
        cmd = [binary, "run", "--format", "json", "--auto"]
        if shot_path and Path(shot_path).exists():
            cmd.extend(["--file", shot_path])
        if profile.model:
            cmd.extend(["--model", profile.model])
        if profile.resume and self._session_ids.get("opencode"):
            cmd.extend(["--session", self._session_ids["opencode"]])
        cmd.append(combined)
        return self._stream_ndjson_cli(
            cmd=cmd,
            cwd=settings.workspaceDir,
            agent_key="opencode",
            cid=cid,
            steps=steps,
            warnings=warnings,
            timeout=profile.timeout,
            inactivity_timeout=profile.inactivity_timeout,
            on_delta=on_delta,
            capture_session=profile.resume or not settings.persistSession,
        )

    def _stream_ndjson_cli(
        self,
        *,
        cmd: list[str],
        cwd: str,
        agent_key: str,
        cid: str,
        steps: list[dict[str, Any]],
        warnings: list[str],
        timeout: int,
        inactivity_timeout: int = 0,
        on_delta: Callable[[str], None] | None,
        capture_session: bool = True,
    ) -> str:
        workdir = cwd if Path(cwd).is_dir() else str(Path.home())
        env = dict(os.environ)
        env["ASPI_BASE_URL"] = self._base_url_provider() or ""
        env["ASPI_CURSOR_ID"] = cid
        if agent_key == "claude":
            # Aspi's ~30 tools are small enough to load up front; deferring them behind ToolSearch
            # costs an extra model round trip (~1-2s) before the first desktop action.
            env.setdefault("ENABLE_TOOL_SEARCH", "false")

        self._desktop.cursor.thinking(cid, f"Thinking ({agent_key})...")
        t_cli0 = time.perf_counter()
        timings = getattr(self._local, "timings", None)
        proc = subprocess.Popen(
            cmd,
            cwd=workdir,
            env=env,
            # Never inherit an open stdin: `claude -p` waits 3s for piped stdin data otherwise.
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            bufsize=1,
            start_new_session=True,
        )
        run_id = getattr(self._local, "run_id", None) or cid
        self._attach_proc(run_id, proc)

        timer: threading.Timer | None = None
        if timeout > 0:
            timer = threading.Timer(float(timeout), self._on_timeout, args=(run_id,))
            timer.daemon = True
            timer.start()
        inactivity_stop = self._start_inactivity_watchdog(run_id, inactivity_timeout)

        final_result = ""
        accumulated_text: list[str] = []
        plain_lines: list[str] = []
        stream_state: dict[str, Any] = {"partial": False}

        try:
            assert proc.stdout is not None
            for raw_line in proc.stdout:
                self._touch_activity(run_id)
                line = raw_line.strip()
                if not line:
                    continue
                if isinstance(timings, dict) and "firstEventMs" not in timings:
                    timings["firstEventMs"] = round((time.perf_counter() - t_cli0) * 1000.0, 1)
                try:
                    event = json.loads(line)
                except json.JSONDecodeError:
                    plain_lines.append(line)
                    if on_delta:
                        on_delta("\n".join(plain_lines))
                    continue

                prev_acc = len(accumulated_text)
                prev_steps = len(steps)
                self._consume_stream_event(
                    event=event,
                    agent_key=agent_key,
                    cid=cid,
                    steps=steps,
                    accumulated_text=accumulated_text,
                    on_delta=on_delta,
                    stream_state=stream_state,
                )
                if isinstance(timings, dict) and "firstTokenMs" not in timings and (
                    len(accumulated_text) > prev_acc or len(steps) > prev_steps
                ):
                    timings["firstTokenMs"] = round((time.perf_counter() - t_cli0) * 1000.0, 1)
                # Capture session / conversation ID for persistent Cowork turns
                # Only task-tier runs update the resumable session, so quick one-offs never replace it.
                sid = extract_session_id(event) if capture_session else None
                if sid:
                    with self._lock:
                        self._session_ids[agent_key] = str(sid)
                if event.get("type") == "result" and isinstance(event.get("result"), str):
                    final_result = event["result"].strip()
                elif event.get("event") == "result" and isinstance(event.get("result"), dict):
                    resp_text = event["result"].get("response")
                    if isinstance(resp_text, str) and resp_text.strip():
                        final_result = resp_text.strip()

            stderr_text = proc.stderr.read().strip() if proc.stderr else ""
            rc = proc.wait(timeout=10.0)
            if rc != 0 and not final_result and not accumulated_text and not self._was_cancelled(run_id):
                raise RuntimeError(stderr_text or f"{agent_key} exited with code {rc}.")
            if stderr_text and rc != 0:
                warnings.append(stderr_text[:400])
        finally:
            if timer is not None:
                timer.cancel()
            if inactivity_stop is not None:
                inactivity_stop.set()

        if final_result:
            return final_result
        if stream_state.get("last_message"):
            return str(stream_state["last_message"])
        if accumulated_text:
            return "".join(accumulated_text).strip()
        if plain_lines:
            return "\n".join(plain_lines).strip()
        return "Completed."

    def _consume_stream_event(
        self,
        *,
        event: dict[str, Any],
        agent_key: str,
        cid: str,
        steps: list[dict[str, Any]],
        accumulated_text: list[str],
        on_delta: Callable[[str], None] | None,
        stream_state: dict[str, Any] | None = None,
    ) -> None:
        state = stream_state if stream_state is not None else {"partial": False}
        raw_type = event.get("type") or event.get("event") or ""
        etype = raw_type if isinstance(raw_type, str) else ""

        # Claude --include-partial-messages token deltas
        if etype == "stream_event":
            inner = event.get("event") or {}
            delta = inner.get("delta") if isinstance(inner, dict) else None
            if isinstance(delta, dict) and delta.get("type") == "text_delta" and isinstance(delta.get("text"), str):
                state["partial"] = True
                accumulated_text.append(delta["text"])
                if on_delta:
                    on_delta("".join(accumulated_text))
            elif isinstance(inner, dict) and inner.get("type") == "message_start" and accumulated_text and accumulated_text[-1] != "\n\n":
                # Separate consecutive assistant turns ("Opening Edge…" / "Done.") in the live bubble.
                accumulated_text.append("\n\n")
            return

        # Antigravity (agy) stream-json step_update events
        if etype == "step_update":
            su = event.get("step_update") or {}
            if isinstance(su, dict):
                delta = su.get("text_delta")
                if isinstance(delta, str) and delta:
                    accumulated_text.append(delta)
                    if on_delta:
                        on_delta("".join(accumulated_text))
                step_type = str(su.get("step_type") or "")
                tool_name = str(su.get("tool_name") or su.get("name") or "")
                step_idx = su.get("step_index")
                if tool_name and su.get("state") == "ACTIVE":
                    idx = len(steps) + 1
                    label = _pretty_tool_label(tool_name, idx)
                    self._desktop.cursor.status(cid, label)
                    steps.append(
                        {
                            "index": idx,
                            "tool": tool_name.split("__")[-1],
                            "ok": True,
                            "summary": label,
                            "targetWindow": None,
                            "request": step_type,
                            "args": {},
                            "responsePreview": None,
                            "_stepIndex": step_idx,
                        }
                    )
                elif su.get("state") == "DONE" and isinstance(su.get("tool_info"), dict):
                    tinfo = su["tool_info"]
                    tname = str(tinfo.get("name") or tool_name or "")
                    params = tinfo.get("parameters") if isinstance(tinfo.get("parameters"), dict) else {}
                    ok = not bool(tinfo.get("error"))
                    matched_step = None
                    if step_idx is not None:
                        for st in reversed(steps):
                            if st.get("_stepIndex") == step_idx:
                                matched_step = st
                                break
                    if matched_step is not None:
                        matched_step["args"] = dict(params)
                        matched_step["ok"] = ok
                        if params:
                            matched_step["request"] = json.dumps(params, ensure_ascii=False)[:240]
                    elif tname:
                        idx = len(steps) + 1
                        label = _pretty_tool_label(tname, idx)
                        steps.append(
                            {
                                "index": idx,
                                "tool": tname.split("__")[-1],
                                "ok": ok,
                                "summary": label,
                                "targetWindow": params.get("window") if isinstance(params, dict) else None,
                                "request": json.dumps(params, ensure_ascii=False)[:240] if params else step_type,
                                "args": dict(params),
                                "responsePreview": None,
                            }
                        )
            return

        # Claude assistant message blocks
        if etype == "assistant":
            msg = event.get("message") or {}
            content = msg.get("content")
            if isinstance(content, list):
                for block in content:
                    if not isinstance(block, dict):
                        continue
                    btype = block.get("type")
                    if btype == "tool_use":
                        tname = str(block.get("name") or "tool")
                        tinput = block.get("input") or {}
                        idx = len(steps) + 1
                        label = _pretty_tool_label(tname, idx)
                        self._desktop.cursor.status(cid, label)
                        steps.append(
                            {
                                "index": idx,
                                "tool": tname.split("__")[-1],
                                "ok": True,
                                "summary": label,
                                "targetWindow": tinput.get("window") if isinstance(tinput, dict) else None,
                                "request": json.dumps(tinput, ensure_ascii=False)[:240] if isinstance(tinput, dict) else str(tinput)[:240],
                                "args": dict(tinput) if isinstance(tinput, dict) else {},
                                "responsePreview": None,
                            }
                        )
                    elif btype == "text" and isinstance(block.get("text"), str) and not state["partial"]:
                        chunk = block["text"]
                        accumulated_text.append(chunk)
                        if on_delta:
                            on_delta("".join(accumulated_text))

        # Generic delta / text events (codex, opencode, stream-json variants)
        elif etype in ("content_block_delta", "text", "message", "item.completed"):
            text = (
                (event.get("delta") or {}).get("text")
                or event.get("text")
                or (event.get("item") or {}).get("text")
                or ""
            )
            item = event.get("item")
            if isinstance(text, str) and text:
                if etype == "item.completed":
                    # Codex sends each finished message whole ("Saving that…", then the answer).
                    # Keep them apart in the live bubble, and remember the last one: per AGENT.md
                    # the final message is the summary.
                    if accumulated_text and accumulated_text[-1] != "\n\n":
                        accumulated_text.append("\n\n")
                    if not isinstance(item, dict) or item.get("type") in (None, "agent_message", "message"):
                        state["last_message"] = text.strip()
                accumulated_text.append(text)
                if on_delta:
                    on_delta("".join(accumulated_text))
            if isinstance(item, dict) and item.get("type") in ("command_execution", "mcp_tool_call"):
                tname = str(item.get("tool") or item.get("command") or item.get("type"))
                idx = len(steps) + 1
                label = _pretty_tool_label(tname, idx)
                self._desktop.cursor.status(cid, label)
                steps.append(
                    {
                        "index": idx,
                        "tool": tname[:60],
                        "ok": True,
                        "summary": label,
                        "targetWindow": None,
                        "request": str(item.get("command") or item.get("arguments") or "")[:240],
                        "responsePreview": str(item.get("aggregated_output") or "")[:240] or None,
                    }
                )

    def _run_openai_compatible_api(
        self,
        prompt: str,
        settings: AspiSettings,
        selected_window: str | None,
        cursor: dict[str, Any] | None,
        on_delta: Callable[[str], None] | None,
    ) -> dict[str, Any]:
        """Optional OpenAI-compatible / Ollama endpoint fallback when user chooses backend='api'."""
        if not settings.apiBaseURL or not settings.apiModel:
            return {
                "contractVersion": CONTRACT_VERSION,
                "ok": False,
                "status": "unavailable",
                "summary": "Optional API mode requires apiBaseURL and apiModel in Settings -> Agent Modes.",
                "steps": [],
                "warnings": ["Switch back to your Coding Agent CLI or configure apiBaseURL & apiModel."],
                "suggestedActions": [],
            }

        session = self._desktop.cursor.begin_run(cursor)
        cid = session["id"]
        self._desktop.cursor.thinking(cid, f"Thinking ({settings.apiModel})...")
        tier = self.effective_tier(prompt)
        full_prompt, _ = self.build_context_prompt(prompt, selected_window, settings, include_http_hint=False, tier=tier)

        url = f"{settings.apiBaseURL.rstrip('/')}/chat/completions"
        headers = {"Content-Type": "application/json"}
        api_key = os.environ.get(settings.apiKeyEnvVar or "OPENAI_API_KEY", "").strip()
        if api_key:
            headers["Authorization"] = f"Bearer {api_key}"

        body = {
            "model": settings.apiModel,
            "messages": [
                {"role": "system", "content": self.system_prompt(tier, settings)},
                {"role": "user", "content": full_prompt},
            ],
            "temperature": 0.2,
        }
        req = urllib.request.Request(url, data=json.dumps(body).encode("utf-8"), headers=headers, method="POST")
        api_timeout = None if int(settings.timeoutSeconds) <= 0 else float(settings.timeoutSeconds)
        try:
            with urllib.request.urlopen(req, timeout=api_timeout) as resp:
                data = json.loads(resp.read().decode("utf-8"))
            text = (
                (((data.get("choices") or [{}])[0]).get("message") or {}).get("content") or "Completed."
            ).strip()
            if on_delta:
                on_delta(text)
            self._desktop.cursor.finish_run(cid, ok=True, summary=text)
            return {
                "contractVersion": CONTRACT_VERSION,
                "ok": True,
                "status": "completed",
                "summary": text,
                "steps": [],
                "warnings": [],
                "suggestedActions": [],
            }
        except (urllib.error.URLError, Exception) as exc:
            msg = str(exc)
            self._desktop.cursor.failure(cid, msg)
            self._desktop.cursor.finish_run(cid, ok=False, summary=msg)
            return {
                "contractVersion": CONTRACT_VERSION,
                "ok": False,
                "status": "failed",
                "summary": f"Optional API request failed: {msg}",
                "steps": [],
                "warnings": [msg],
                "suggestedActions": [],
            }
