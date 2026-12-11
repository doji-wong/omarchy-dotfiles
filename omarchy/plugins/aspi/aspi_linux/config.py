"""Persisted settings and coding-agent backend discovery for Aspi."""

from __future__ import annotations

import json
import os
import shutil
import threading
from dataclasses import asdict, dataclass, field
from pathlib import Path
from typing import Any

from .branding import CONTRACT_VERSION, settings_path

SUPPORTED_CODING_AGENTS = ("claude", "agy", "codex", "opencode")
SUPPORTED_BACKENDS = ("coding_agent", "api", "instant")
SUPPORTED_SAFETY_MODES = ("auto_with_guardrails", "confirm_destructive", "unrestricted")
SUPPORTED_INTERACTION_MODES = ("end_user", "fast")
SUPPORTED_VOICE_MODES = ("off", "summaries", "actions")
SUPPORTED_TTS_ENGINES = ("auto", "piper", "kokoro", "espeak-ng")


def detect_coding_agents() -> list[dict[str, Any]]:
    """Detect installed coding-agent CLIs in priority order."""
    candidates = [
        ("claude", "Claude Code", "Uses your Claude Code CLI subscription with native MCP desktop tools"),
        ("agy", "Antigravity CLI", "Uses your Antigravity CLI login with streaming JSON & desktop tools"),
        ("codex", "Codex CLI", "Uses your Codex CLI login with vision screenshot attachment"),
        ("opencode", "OpenCode", "Uses your OpenCode CLI configuration"),
    ]
    detected: list[dict[str, Any]] = []
    for binary, label, desc in candidates:
        path = shutil.which(binary)
        detected.append(
            {
                "id": binary,
                "name": label,
                "binary": binary,
                "path": path,
                "available": path is not None,
                "description": desc,
            }
        )
    return detected


def default_coding_agent() -> str:
    """Pick the first installed coding agent CLI on this machine."""
    for entry in detect_coding_agents():
        if entry["available"]:
            return str(entry["id"])
    return "claude"


@dataclass
class AspiSettings:
    # Primary brain: coding agent CLI first; API strictly optional
    backend: str = "coding_agent"  # coding_agent | api | instant
    codingAgent: str = field(default_factory=default_coding_agent)  # claude | agy | codex | opencode
    codingAgentModel: str = ""  # optional model override passed to the CLI
    # Optional faster/cheaper model for 'answer' and 'quick' tier requests; empty = codingAgentModel.
    quickModel: str = ""
    workspaceDir: str = field(default_factory=lambda: str(Path.home()))
    persistSession: bool = True
    warmWorker: bool = True  # keep a warm stream-json CLI worker alive for quick/answer turns
    safetyMode: str = "auto_with_guardrails"  # auto_with_guardrails | confirm_destructive | unrestricted
    interactionMode: str = "end_user"  # end_user | fast
    maxSteps: int = 32
    timeoutSeconds: int = 0  # 0 = unlimited (run until done or manually stopped)
    inactivityTimeoutSeconds: int = 0  # 0 = disabled; optional stall safeguard when no output arrives

    # Optional OpenAI-compatible / Ollama API fallback (disabled by default)
    apiEnabled: bool = False
    apiBaseURL: str = "http://127.0.0.1:11434/v1"
    apiModel: str = ""
    apiKeyEnvVar: str = "OPENAI_API_KEY"

    # Legacy macOS compatibility fields kept for /control and API parity
    localModelEnabled: bool = False
    localModelID: str = ""
    localModelServerURL: str = "http://127.0.0.1:11434"

    # Audio / Voice Output
    soundEffectsEnabled: bool = True
    voiceOutputEnabled: bool = False
    voiceMode: str = "off"  # off | summaries | actions
    ttsEngine: str = "auto"  # auto | piper | kokoro | espeak-ng
    ttsVoice: str = "auto"
    ttsSpeed: float = 1.0

    # UI preferences
    hotkey: str = "SUPER + SHIFT + A"


class SettingsStore:
    """Thread-safe JSON-backed settings store at ~/.config/aspi/settings.json."""

    def __init__(self, path: Path | None = None) -> None:
        self._path = path or settings_path()
        self._lock = threading.RLock()
        self._settings = self._load()

    def _load(self) -> AspiSettings:
        defaults = AspiSettings()
        if not self._path.exists():
            return defaults
        try:
            raw = json.loads(self._path.read_text(encoding="utf-8"))
        except Exception:
            return defaults
        if not isinstance(raw, dict):
            return defaults

        data = asdict(defaults)
        for key in data:
            if key in raw and raw[key] is not None:
                data[key] = raw[key]

        # Ensure codingAgent falls back to an installed CLI if configured one is missing
        installed = {a["id"] for a in detect_coding_agents() if a["available"]}
        if data["codingAgent"] not in SUPPORTED_CODING_AGENTS or (
            installed and data["codingAgent"] not in installed
        ):
            data["codingAgent"] = default_coding_agent()
        if data["backend"] not in SUPPORTED_BACKENDS:
            data["backend"] = "coding_agent"
        if data["safetyMode"] not in SUPPORTED_SAFETY_MODES:
            data["safetyMode"] = "auto_with_guardrails"
        if data["interactionMode"] not in SUPPORTED_INTERACTION_MODES:
            data["interactionMode"] = "end_user"
        if data["ttsEngine"] not in SUPPORTED_TTS_ENGINES:
            data["ttsEngine"] = "auto"
        if data["voiceMode"] not in SUPPORTED_VOICE_MODES:
            data["voiceMode"] = "actions" if data["voiceOutputEnabled"] else "off"
        # Keep legacy voiceOutputEnabled synchronized with voiceMode
        if "voiceMode" not in raw:
            data["voiceMode"] = "actions" if data["voiceOutputEnabled"] else "off"
        else:
            data["voiceOutputEnabled"] = data["voiceMode"] != "off"
        return AspiSettings(**data)

    def _save_locked(self) -> None:
        self._path.parent.mkdir(parents=True, exist_ok=True)
        tmp = self._path.with_suffix(".json.tmp")
        tmp.write_text(json.dumps(asdict(self._settings), indent=2) + "\n", encoding="utf-8")
        os.replace(tmp, self._path)

    def get(self) -> AspiSettings:
        with self._lock:
            return AspiSettings(**asdict(self._settings))

    def update(self, patch: dict[str, Any]) -> AspiSettings:
        with self._lock:
            data = asdict(self._settings)
            for key, value in patch.items():
                if key not in data or value is None:
                    continue
                if key == "backend" and value not in SUPPORTED_BACKENDS:
                    continue
                if key == "codingAgent" and value not in SUPPORTED_CODING_AGENTS:
                    continue
                if key == "safetyMode" and value not in SUPPORTED_SAFETY_MODES:
                    continue
                if key == "interactionMode" and value not in SUPPORTED_INTERACTION_MODES:
                    continue
                if key == "voiceMode" and value not in SUPPORTED_VOICE_MODES:
                    continue
                if key == "ttsEngine" and value not in SUPPORTED_TTS_ENGINES:
                    continue
                if key == "maxSteps":
                    value = max(1, min(500, int(value)))
                if key == "timeoutSeconds":
                    raw_t = int(value)
                    value = 0 if raw_t <= 0 else max(15, min(86400, raw_t))
                if key == "inactivityTimeoutSeconds":
                    raw_it = int(value)
                    value = 0 if raw_it <= 0 else max(60, min(86400, raw_it))
                if key == "ttsSpeed":
                    value = max(0.5, min(2.0, float(value)))
                if key in ("apiBaseURL", "localModelServerURL"):
                    value = str(value).strip().rstrip("/")
                data[key] = value
            # Synchronize voiceMode and legacy voiceOutputEnabled
            if "voiceMode" in patch and patch["voiceMode"] in SUPPORTED_VOICE_MODES:
                data["voiceMode"] = patch["voiceMode"]
                data["voiceOutputEnabled"] = patch["voiceMode"] != "off"
            elif "voiceOutputEnabled" in patch and patch["voiceOutputEnabled"] is not None:
                enabled = bool(patch["voiceOutputEnabled"])
                data["voiceOutputEnabled"] = enabled
                if enabled and data["voiceMode"] == "off":
                    data["voiceMode"] = "actions"
                elif not enabled:
                    data["voiceMode"] = "off"
            # Keep legacy fields synchronized with optional API config
            if "localModelServerURL" in patch and patch["localModelServerURL"]:
                url = str(patch["localModelServerURL"]).strip().rstrip("/")
                if not url.endswith("/v1"):
                    data["apiBaseURL"] = f"{url}/v1"
                else:
                    data["apiBaseURL"] = url
            if "localModelID" in patch and patch["localModelID"]:
                data["apiModel"] = str(patch["localModelID"]).strip()
            if "apiModel" in patch and patch["apiModel"]:
                data["localModelID"] = str(patch["apiModel"]).strip()
            if "apiBaseURL" in patch and patch["apiBaseURL"]:
                data["localModelServerURL"] = str(patch["apiBaseURL"]).strip()
            self._settings = AspiSettings(**data)
            self._save_locked()
            return AspiSettings(**asdict(self._settings))

    def to_response_dict(self) -> dict[str, Any]:
        s = self.get()
        payload = asdict(s)
        payload["contractVersion"] = CONTRACT_VERSION
        payload["detectedCodingAgents"] = detect_coding_agents()
        return payload
