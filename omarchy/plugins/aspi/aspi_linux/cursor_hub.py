"""Cursor session state & Server-Sent Events (SSE) broadcaster for Aspi's visual overlay."""

from __future__ import annotations

import json
import queue
import threading
import time
from typing import Any, Callable

from .branding import APP_NAME, PRIMARY_ACCENT_HEX
from .linux.sounds import SoundPlayer
from .linux.tts import SpeechOutput


class CursorHub:
    """Broadcasts live Aspi cursor animations, status labels, and answer/follow-up events over SSE."""

    def __init__(
        self,
        sound_player: SoundPlayer | None = None,
        speech_output: SpeechOutput | None = None,
        speech_settings_provider: Callable[[], Any] | None = None,
    ) -> None:
        self._lock = threading.RLock()
        self._subscribers: list[queue.Queue[dict[str, Any]]] = []
        self._sessions: dict[str, dict[str, Any]] = {}
        self._sound_player = sound_player or SoundPlayer()
        self._speech_output = speech_output
        self._speech_settings_provider = speech_settings_provider
        self._cursor_position_provider: Callable[[], dict[str, float]] | None = None
        self._last_failure_label: dict[str, str] = {}

    def set_cursor_position_provider(self, provider: Callable[[], dict[str, float]] | None) -> None:
        self._cursor_position_provider = provider

    def _maybe_speak(self, text: str, *, is_action: bool) -> bool:
        if not self._speech_output or not self._speech_settings_provider or not text:
            return False
        try:
            settings = self._speech_settings_provider()
        except Exception:
            return False
        mode = getattr(settings, "voiceMode", None)
        if mode is None:
            mode = "actions" if getattr(settings, "voiceOutputEnabled", False) else "off"
        if mode == "off":
            return False
        if is_action and mode != "actions":
            return False
        return self._speech_output.speak(
            text,
            engine=str(getattr(settings, "ttsEngine", "auto") or "auto"),
            voice=str(getattr(settings, "ttsVoice", "auto") or "auto"),
            speed=float(getattr(settings, "ttsSpeed", 1.0) or 1.0),
            is_action=is_action,
        )

    def resolve_session(self, requested: dict[str, Any] | None = None) -> dict[str, Any]:
        req = requested or {}
        cid = str(req.get("id") or "aspi").strip() or "aspi"
        name = str(req.get("name") or APP_NAME).strip() or APP_NAME
        color = str(req.get("color") or PRIMARY_ACCENT_HEX).strip() or PRIMARY_ACCENT_HEX
        with self._lock:
            reused = cid in self._sessions
            session = self._sessions.setdefault(
                cid,
                {
                    "id": cid,
                    "name": name,
                    "color": color,
                    "visible": False,
                    "x": 0.0,
                    "y": 0.0,
                    "glyph": "arrow",
                    "statusLabel": "",
                    "thinking": False,
                    "activeRuns": 0,
                    "updatedAt": time.time(),
                },
            )
            session["name"] = name
            session["color"] = color
            session["updatedAt"] = time.time()
            return {
                "id": cid,
                "name": name,
                "color": color,
                "reused": reused,
            }

    def subscribe(self) -> queue.Queue[dict[str, Any]]:
        q: queue.Queue[dict[str, Any]] = queue.Queue(maxsize=256)
        with self._lock:
            self._subscribers.append(q)
            snapshot = list(self._sessions.values())
        q.put({"type": "snapshot", "sessions": snapshot, "ts": time.time()})
        return q

    def unsubscribe(self, q: queue.Queue[dict[str, Any]]) -> None:
        with self._lock:
            if q in self._subscribers:
                self._subscribers.remove(q)

    def emit(self, event_type: str, cursor_id: str = "aspi", **fields: Any) -> dict[str, Any]:
        with self._lock:
            session = self._sessions.get(cursor_id)
            if session is None:
                self.resolve_session({"id": cursor_id})
                session = self._sessions[cursor_id]
            session["updatedAt"] = time.time()
            if "x" in fields and fields["x"] is not None:
                session["x"] = float(fields["x"])
            if "y" in fields and fields["y"] is not None:
                session["y"] = float(fields["y"])
            if "glyph" in fields and fields["glyph"]:
                session["glyph"] = str(fields["glyph"])
            if "label" in fields:
                session["statusLabel"] = str(fields["label"] or "")
            if event_type in ("begin_run", "move_to", "highlight", "click", "type", "scroll", "keycap", "drag", "thinking"):
                session["visible"] = True
            if event_type == "begin_run":
                session["activeRuns"] = int(session.get("activeRuns", 0)) + 1
            elif event_type == "finish_run":
                session["activeRuns"] = max(0, int(session.get("activeRuns", 0)) - 1)
                session["thinking"] = False
                if session["activeRuns"] == 0:
                    session["visible"] = False
                    session["statusLabel"] = ""
            elif event_type == "thinking":
                session["thinking"] = True
            elif event_type == "end_thinking":
                session["thinking"] = False

            event = {
                "type": event_type,
                "cursorId": cursor_id,
                "name": session["name"],
                "color": session["color"],
                "ts": time.time(),
                **fields,
            }
            subscribers = list(self._subscribers)

        for q in subscribers:
            try:
                q.put_nowait(event)
            except queue.Full:
                try:
                    q.get_nowait()
                    q.put_nowait(event)
                except Exception:
                    pass
        return event

    def begin_run(self, cursor: dict[str, Any] | None = None, x: float | None = None, y: float | None = None) -> dict[str, Any]:
        dto = self.resolve_session(cursor)
        if (x is None or y is None) and self._cursor_position_provider is not None:
            try:
                pos = self._cursor_position_provider() or {}
                if x is None and pos.get("x") is not None:
                    x = float(pos["x"])
                if y is None and pos.get("y") is not None:
                    y = float(pos["y"])
            except Exception:
                pass
        self.emit("begin_run", cursor_id=dto["id"], x=x, y=y, glyph="spinner", label="Thinking...")
        return dto

    def finish_run(self, cursor_id: str, ok: bool = True, summary: str = "", suggested_actions: list[dict[str, Any]] | None = None) -> None:
        self.emit(
            "finish_run",
            cursor_id=cursor_id,
            ok=ok,
            summary=summary,
            suggestedActions=suggested_actions or [],
        )
        if ok:
            self._sound_player.play("chat")
            self._last_failure_label.pop(cursor_id, None)
            if summary:
                self._maybe_speak(summary, is_action=False)
        else:
            prev_fail = self._last_failure_label.pop(cursor_id, None)
            if summary and summary != prev_fail:
                self._maybe_speak(summary, is_action=False)

    def thinking(self, cursor_id: str, label: str = "Thinking...") -> None:
        self.emit("thinking", cursor_id=cursor_id, glyph="spinner", label=label)

    def status(self, cursor_id: str, label: str) -> None:
        self.emit("status_label", cursor_id=cursor_id, label=label)
        self._maybe_speak(label, is_action=True)

    def failure(self, cursor_id: str, label: str, hold_seconds: float = 4.5) -> None:
        self.emit("failure", cursor_id=cursor_id, label=label, holdSeconds=hold_seconds)
        self._last_failure_label[cursor_id] = label
        self._maybe_speak(label, is_action=False)

    def move_to(self, cursor_id: str, x: float, y: float, glyph: str = "arrow", label: str | None = None, play_sound: bool = True) -> None:
        payload: dict[str, Any] = {"x": float(x), "y": float(y), "glyph": glyph}
        if label is not None:
            payload["label"] = label
        self.emit("move_to", cursor_id=cursor_id, **payload)
        if play_sound:
            self._sound_player.play("move")

    def click(self, cursor_id: str, x: float, y: float, click_count: int = 1) -> None:
        self.emit("click", cursor_id=cursor_id, x=float(x), y=float(y), glyph="arrow", clickCount=click_count)
        self._sound_player.play("click")

    def typing(self, cursor_id: str, x: float, y: float, text_length: int) -> None:
        self.emit("type", cursor_id=cursor_id, x=float(x), y=float(y), glyph="caret", textLength=text_length)
        self._sound_player.play("type")

    def keycap(self, cursor_id: str, x: float, y: float, key: str) -> None:
        self.emit("keycap", cursor_id=cursor_id, x=float(x), y=float(y), glyph="keycap", key=key)
        self._sound_player.play("type")

    def scroll(self, cursor_id: str, x: float, y: float, direction: str) -> None:
        self.emit("scroll", cursor_id=cursor_id, x=float(x), y=float(y), glyph="chevronPill", direction=direction)

    def drag(self, cursor_id: str, x: float, y: float) -> None:
        self.emit("drag", cursor_id=cursor_id, x=float(x), y=float(y), glyph="arrow")
        self._sound_player.play("drag")

    def highlight(self, cursor_id: str, x: float, y: float, frame: dict[str, Any], hold_seconds: float = 1.2) -> None:
        self.emit("highlight", cursor_id=cursor_id, x=float(x), y=float(y), frame=frame, holdSeconds=hold_seconds, glyph="arrowWithBadge")
        self._sound_player.play("move")

    def play_sound(self, kind: str) -> None:
        self._sound_player.play(kind)

    @staticmethod
    def format_sse(event: dict[str, Any]) -> bytes:
        return f"data: {json.dumps(event, separators=(',', ':'))}\n\n".encode("utf-8")
