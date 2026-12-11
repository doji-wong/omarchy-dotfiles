"""Top-level AgentRouteService combining fast-path commands, Coding Agent Cowork, sessions, and follow-ups."""

from __future__ import annotations

import re
import threading
import time
from typing import Any, Callable

from ..branding import CONTRACT_VERSION
from ..config import SettingsStore, detect_coding_agents
from ..desktop_service import DesktopService
from ..linux.notifications import notify_desktop
from ..linux.sounds import SpeechOutput

LONG_RUN_NOTIFY_SECONDS = 15.0
from .classifier import classify_prompt
from .coding_agent_planner import CodingAgentPlanner
from .follow_up import suggest_follow_ups
from .heuristic_planner import HeuristicAgentPlanner, command_to_replayable_action, parse_compound_commands, parse_single_command
from .skill_memory import SkillMemory

_TEACH_SHORTCUT_RE = re.compile(
    r"(?i)^(?:remember\s+(?:shortcut|routine|workflow)|save\s+(?:shortcut|routine|workflow)|when\s+i\s+say)\s+[\"']?([^:\"'\n,]{2,60})[\"']?\s*(?::|,|\bdo\b)\s*(.+)$"
)


class AgentRouteService:
    """Routes Aspi agent runs, Q&A streams, session history, cancellation, and availability."""

    def __init__(
        self,
        desktop: DesktopService,
        settings_store: SettingsStore,
        base_url_provider: Callable[[], str | None],
        skill_memory: SkillMemory | None = None,
        speech_output: SpeechOutput | None = None,
    ) -> None:
        self._desktop = desktop
        self._settings = settings_store
        self._heuristic = HeuristicAgentPlanner(desktop)
        self._coding = CodingAgentPlanner(desktop, base_url_provider)
        self._skills = skill_memory or SkillMemory()
        self._speech = speech_output or SpeechOutput()
        self._lock = threading.RLock()
        self._history: list[dict[str, Any]] = []

    def availability(self) -> dict[str, Any]:
        s = self._settings.get()
        agents = detect_coding_agents()
        installed = [a for a in agents if a["available"]]
        active_agent = next((a for a in installed if a["id"] == s.codingAgent), installed[0] if installed else None)
        api_ready = bool(s.apiEnabled and s.apiBaseURL and s.apiModel)

        return {
            "contractVersion": CONTRACT_VERSION,
            "available": True,
            "unavailableReason": None,
            "recovery": [],
            "defaultMode": s.backend,
            "codingAgent": active_agent["id"] if active_agent else None,
            "codingAgentAvailable": active_agent is not None,
            "detectedCodingAgents": agents,
            "apiEnabled": s.apiEnabled,
            "apiReady": api_ready,
            # Legacy compatibility fields
            "localModelEnabled": s.apiEnabled,
            "localModelAvailable": active_agent is not None or api_ready,
            "localModelUnavailableReason": None if (active_agent or api_ready) else "No coding agent CLI found on PATH.",
            "localModelRecovery": []
            if (active_agent or api_ready)
            else ["Install claude, agy, codex, or opencode, or configure the optional API endpoint in Settings."],
            "localModelID": s.codingAgentModel or (active_agent["id"] if active_agent else s.apiModel),
            "localModelServerURL": s.apiBaseURL,
            "notes": [
                f"Active Cowork brain: {active_agent['name']} ({active_agent['path']})"
                if active_agent
                else "No coding agent CLI detected; instant fast-path remains available."
            ],
        }

    def predict_tier(self, payload: dict[str, Any]) -> str:
        """The tier a run of this payload will use, for UIs that show it before the run finishes."""
        prompt = str(payload.get("prompt") or "").strip()
        mode_override = payload.get("mode")
        if mode_override == "instant" or (mode_override is None and self._settings.get().backend == "instant"):
            return "instant"
        if mode_override is None and prompt and self._heuristic.can_handle_fast_path(prompt):
            return "instant"
        if mode_override is None and prompt and self._skills.match(prompt) is not None:
            return "learned"
        return self._coding.effective_tier(prompt)

    def list_skills(self) -> dict[str, Any]:
        skills = self._skills.list_skills()
        return {"contractVersion": CONTRACT_VERSION, "ok": True, "count": len(skills), "skills": skills}

    def clear_skills(self) -> dict[str, Any]:
        cleared = self._skills.clear()
        return {"contractVersion": CONTRACT_VERSION, "ok": True, "cleared": cleared, "summary": f"Cleared {cleared} learned skills."}

    def delete_skill(self, skill_id: str) -> dict[str, Any]:
        removed = self._skills.delete(skill_id)
        return {
            "contractVersion": CONTRACT_VERSION,
            "ok": removed,
            "id": skill_id,
            "summary": "Removed learned skill." if removed else f"No learned skill with id '{skill_id}'.",
        }

    def _try_teach_shortcut(self, prompt: str) -> dict[str, Any] | None:
        m = _TEACH_SHORTCUT_RE.match(prompt.strip())
        if not m:
            return None
        trigger = m.group(1).strip()
        rhs = m.group(2).strip()
        single = parse_single_command(rhs)
        cmds = [single] if single is not None else parse_compound_commands(rhs)
        actions: list[dict[str, Any]] = []
        if cmds:
            for c in cmds:
                act = command_to_replayable_action(c)
                if act is None:
                    return None
                actions.append(act)
        else:
            matched = self._skills.match(rhs)
            if matched is None:
                return None
            actions = list(matched.actions)
        skill = self._skills.remember_shortcut(trigger, actions, example_prompt=trigger)
        if skill is None:
            return None
        return {
            "contractVersion": CONTRACT_VERSION,
            "ok": True,
            "status": "completed",
            "summary": f'Saved shortcut "{trigger}" ({len(actions)} step{"s" if len(actions) != 1 else ""}).',
            "steps": [],
            "warnings": [],
            "suggestedActions": [],
            "tier": "learned",
            "learnedSkillId": skill.id,
        }

    def ensure_user_files(self) -> None:
        """Create ~/.config/aspi/USER.md (Aspi's memory) so the user can find and edit it."""
        self._coding.prompts.ensure_memory_file()

    def sessions(self) -> dict[str, Any]:
        with self._lock:
            snap = self._coding.session_snapshot()
            return {
                "contractVersion": CONTRACT_VERSION,
                "activeRun": snap["activeRun"],
                "activeRunIds": snap["activeRunIds"],
                "activeRuns": snap.get("activeRuns", []),
                "sessions": snap["sessions"],
                "recentRuns": list(self._history[-20:]),
            }

    def reset_sessions(self) -> dict[str, Any]:
        self._coding.reset_sessions()
        with self._lock:
            self._history.clear()
        return {"contractVersion": CONTRACT_VERSION, "ok": True, "summary": "Cowork session history cleared."}

    def cancel(self, run_id: str | None = None) -> dict[str, Any]:
        """Stop one run by its runId, or every active run when no id is given."""
        cancelled = self._coding.cancel_active(run_id or None)
        self._speech.stop()
        return {
            "contractVersion": CONTRACT_VERSION,
            "ok": True,
            "cancelled": cancelled,
            "summary": "Stopped active agent run." if cancelled else "No active agent run to stop.",
        }

    def run(self, payload: dict[str, Any], on_delta: Callable[[str], None] | None = None) -> dict[str, Any]:
        prompt = str(payload.get("prompt") or "").strip()
        if not prompt:
            return {
                "contractVersion": CONTRACT_VERSION,
                "ok": False,
                "status": "failed",
                "summary": "Enter a natural-language desktop or Cowork task.",
                "steps": [],
                "warnings": ["The agent prompt was empty."],
                "suggestedActions": [],
            }

        selected_window = payload.get("selectedWindow")
        cursor = payload.get("cursor")
        mode_override = payload.get("mode")
        settings = self._settings.get()
        effective_mode = str(mode_override or settings.backend)

        started_at = time.time()
        t0 = time.perf_counter()
        response: dict[str, Any]

        taught_direct = False
        if mode_override is None and (taught := self._try_teach_shortcut(prompt)) is not None:
            response = taught
            taught_direct = True
            ms = round((time.perf_counter() - t0) * 1000.0, 1)
            response["timings"] = {"learnedSkillMs": ms, "totalMs": ms}
        elif effective_mode == "instant":
            response = self._heuristic.run(prompt, selected_window=selected_window, cursor=cursor)
            response["tier"] = "instant"
            ms = round((time.perf_counter() - t0) * 1000.0, 1)
            response["timings"] = {"fastPathMs": ms, "totalMs": ms}
        elif mode_override is None and (matched_skill := self._skills.match(prompt)) is not None and matched_skill.skill.pinned:
            # Explicit user-pinned shortcuts take precedence over generic heuristics.
            replayed = self._skills.replay(matched_skill, self._desktop, cursor=cursor)
            if replayed.get("ok"):
                response = replayed
                response["tier"] = "learned"
                ms = round((time.perf_counter() - t0) * 1000.0, 1)
                response["timings"] = {"learnedSkillMs": ms, "totalMs": ms}
            else:
                response = self._coding.run(prompt, settings=settings, selected_window=selected_window, cursor=cursor, on_delta=on_delta)
        elif mode_override is None and self._heuristic.can_handle_fast_path(prompt):
            fast = self._heuristic.run(prompt, selected_window=selected_window, cursor=cursor)
            if fast.get("ok"):
                response = fast
                response["tier"] = "instant"
                ms = round((time.perf_counter() - t0) * 1000.0, 1)
                response["timings"] = {"fastPathMs": ms, "totalMs": ms}
            else:
                # Fall back to coding agent for recovery
                response = self._coding.run(prompt, settings=settings, selected_window=selected_window, cursor=cursor, on_delta=on_delta)
                response["warnings"] = [
                    "Fast path could not complete the step; delegated to coding agent.",
                    *(response.get("warnings") or []),
                ]
        elif mode_override is None and (matched_skill := self._skills.match(prompt)) is not None:
            replayed = self._skills.replay(matched_skill, self._desktop, cursor=cursor)
            if replayed.get("ok"):
                response = replayed
                response["tier"] = "learned"
                ms = round((time.perf_counter() - t0) * 1000.0, 1)
                response["timings"] = {"learnedSkillMs": ms, "totalMs": ms}
            else:
                # Self-heal: if replayed recipe failed, fall back to coding agent (which can learn a fresh recipe).
                response = self._coding.run(prompt, settings=settings, selected_window=selected_window, cursor=cursor, on_delta=on_delta)
                response["warnings"] = [
                    "Learned skill could not replay cleanly; re-solved with coding agent.",
                    *(response.get("warnings") or []),
                ]
                if response.get("ok") and response.get("steps"):
                    learned = self._skills.learn(prompt, response["steps"], summary=str(response.get("summary") or ""))
                    if learned is not None:
                        response["learnedSkillId"] = learned.id
        else:
            if mode_override == "api":
                settings.backend = "api"
            elif mode_override in ("claude", "agy", "codex", "opencode"):
                settings.backend = "coding_agent"
                settings.codingAgent = mode_override
            response = self._coding.run(prompt, settings=settings, selected_window=selected_window, cursor=cursor, on_delta=on_delta)
            if response.get("ok") and response.get("steps"):
                learned = self._skills.learn(prompt, response["steps"], summary=str(response.get("summary") or ""))
                if learned is not None:
                    response["learnedSkillId"] = learned.id

        # Enrich with follow-up suggestions
        try:
            frontmost = self._desktop.list_apps().get("frontmostApp")
        except Exception:
            frontmost = None
        response["suggestedActions"] = suggest_follow_ups(prompt, response, frontmost_app=frontmost)
        response["promptKind"] = classify_prompt(prompt)

        # Direct returns (like teaching a shortcut) bypass CursorHub.finish_run,
        # so narrate their summary here when voice output is enabled.
        if taught_direct and response.get("ok") and settings.voiceMode != "off" and response.get("summary"):
            self._speech.speak(
                response["summary"],
                engine=settings.ttsEngine,
                voice=settings.ttsVoice,
                speed=settings.ttsSpeed,
                is_action=False,
            )

        # Desktop notification for long-running tasks (>= 15 s) so the user gets alerted
        # even if they hid the Answer Bubble or switched workspaces.
        elapsed_s = time.time() - started_at
        if elapsed_s >= LONG_RUN_NOTIFY_SECONDS and response.get("summary"):
            ok_flag = bool(response.get("ok"))
            notify_desktop(
                "Aspi finished" if ok_flag else "Aspi needs attention",
                str(response["summary"]),
                urgency="normal" if ok_flag else "critical",
            )

        # Record in session history
        with self._lock:
            self._history.append(
                {
                    "timestamp": started_at,
                    "durationMs": round(elapsed_s * 1000.0, 1),
                    "prompt": prompt,
                    "ok": bool(response.get("ok")),
                    "status": response.get("status"),
                    "summary": str(response.get("summary") or "")[:600],
                    "stepCount": len(response.get("steps") or []),
                    "tier": response.get("tier"),
                    "timings": response.get("timings") or {},
                }
            )
            if len(self._history) > 50:
                self._history = self._history[-50:]

        return response
