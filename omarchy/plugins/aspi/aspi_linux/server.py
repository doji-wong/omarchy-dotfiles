"""Loopback HTTP + SSE server for Aspi Linux."""

from __future__ import annotations

import json
import os
import queue
import threading
import uuid
from datetime import datetime, timezone
from http import HTTPStatus
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import Any

from .agent.service import AgentRouteService
from .branding import CONTRACT_VERSION, LOGO_PATH, runtime_manifest_path
from .config import SettingsStore
from .control_panel_html import render_control_panel_html
from .cursor_hub import CursorHub
from .desktop_service import DesktopService
from .linux.permissions import probe_permissions
from .linux.sounds import SoundPlayer
from .linux.tts import SpeechOutput
from .route_catalog import API_GUIDE, bootstrap_routes, public_routes_response


class AspiRuntime:
    """Owns the loopback HTTP server, services, settings, and runtime manifest lifecycle."""

    def __init__(
        self,
        host: str = "127.0.0.1",
        port: int = 0,
        settings_store: SettingsStore | None = None,
        desktop_service: DesktopService | None = None,
        manifest_path: Path | None = None,
    ) -> None:
        self.host = host
        self.requested_port = port
        self.settings_store = settings_store or SettingsStore()
        self.sound_player = SoundPlayer(enabled_provider=lambda: self.settings_store.get().soundEffectsEnabled)
        self.speech_output = SpeechOutput()
        self.cursor_hub = (
            desktop_service.cursor
            if desktop_service
            else CursorHub(
                sound_player=self.sound_player,
                speech_output=self.speech_output,
                speech_settings_provider=self.settings_store.get,
            )
        )
        self.desktop = desktop_service or DesktopService(
            cursor_hub=self.cursor_hub,
            interaction_mode_provider=lambda: self.settings_store.get().interactionMode,
        )
        self.agent = AgentRouteService(
            desktop=self.desktop,
            settings_store=self.settings_store,
            base_url_provider=lambda: self.base_url,
            speech_output=self.speech_output,
        )
        self.manifest_path = manifest_path or runtime_manifest_path()
        self.started_at: str | None = None
        self.base_url: str | None = None
        self.ask_keepalive_seconds: float = 15.0
        self._httpd: ThreadingHTTPServer | None = None
        self._thread: threading.Thread | None = None

    def start(self, write_manifest: bool = True) -> str:
        runtime = self

        class Handler(BaseHTTPRequestHandler):
            protocol_version = "HTTP/1.1"

            def log_message(self, format: str, *args: Any) -> None:  # noqa: A002
                return

            def _send_json(self, payload: dict[str, Any], status: int = 200) -> None:
                raw = json.dumps(payload, ensure_ascii=False).encode("utf-8")
                self.send_response(status)
                self.send_header("Content-Type", "application/json; charset=utf-8")
                self.send_header("Content-Length", str(len(raw)))
                self.send_header("Cache-Control", "no-store")
                self.end_headers()
                self.wfile.write(raw)

            def _send_bytes(self, data: bytes, content_type: str, status: int = 200) -> None:
                self.send_response(status)
                self.send_header("Content-Type", content_type)
                self.send_header("Content-Length", str(len(data)))
                self.end_headers()
                self.wfile.write(data)

            def _read_json(self) -> dict[str, Any]:
                length = int(self.headers.get("Content-Length") or 0)
                if length <= 0:
                    return {}
                raw = self.rfile.read(min(length, 2_000_000))
                if not raw.strip():
                    return {}
                parsed = json.loads(raw.decode("utf-8"))
                return parsed if isinstance(parsed, dict) else {}

            def _error(self, code: str, message: str, status: int = 400, recovery: list[str] | None = None) -> None:
                self._send_json(
                    {
                        "contractVersion": CONTRACT_VERSION,
                        "ok": False,
                        "error": code,
                        "message": message,
                        "requestID": str(uuid.uuid4()),
                        "recovery": recovery or [],
                    },
                    status=status,
                )

            def do_GET(self) -> None:  # noqa: N802
                path = self.path.split("?", 1)[0]
                if path in ("/", "/control"):
                    self._send_bytes(render_control_panel_html().encode("utf-8"), "text/html; charset=utf-8")
                    return
                if path == "/assets/aspi_logo.png":
                    if LOGO_PATH.exists():
                        self._send_bytes(LOGO_PATH.read_bytes(), "image/png")
                    else:
                        self._error("not_found", "Logo not found.", status=404)
                    return
                if path == "/health":
                    self._send_json(
                        {
                            "ok": True,
                            "contractVersion": CONTRACT_VERSION,
                            "timestamp": datetime.now(timezone.utc).isoformat().replace("+00:00", "Z"),
                        }
                    )
                    return
                if path == "/v1/bootstrap":
                    perms, instructions = probe_permissions(runtime.base_url)
                    self._send_json(
                        {
                            "contractVersion": CONTRACT_VERSION,
                            "baseURL": runtime.base_url,
                            "startedAt": runtime.started_at,
                            "permissions": perms,
                            "instructions": instructions,
                            "guide": API_GUIDE,
                            "routes": bootstrap_routes(runtime.base_url or ""),
                        }
                    )
                    return
                if path == "/v1/routes":
                    self._send_json(public_routes_response())
                    return
                if path == "/v1/agent/availability":
                    self._send_json(runtime.agent.availability())
                    return
                if path == "/v1/agent/settings":
                    payload = runtime.settings_store.to_response_dict()
                    payload["ttsStatus"] = runtime.speech_output.status()
                    self._send_json(payload)
                    return
                if path == "/v1/voice/status":
                    self._send_json(
                        {
                            "contractVersion": CONTRACT_VERSION,
                            **runtime.speech_output.status(),
                        }
                    )
                    return
                if path == "/v1/agent/sessions":
                    self._send_json(runtime.agent.sessions())
                    return
                if path == "/v1/agent/skills":
                    self._send_json(runtime.agent.list_skills())
                    return
                if path == "/v1/cursor/events":
                    self._handle_cursor_sse()
                    return
                self._error("route_not_found", f"No route matched GET {path}.", status=404)

            def _handle_cursor_sse(self) -> None:
                self.send_response(HTTPStatus.OK)
                self.send_header("Content-Type", "text/event-stream")
                self.send_header("Cache-Control", "no-cache")
                self.send_header("Connection", "keep-alive")
                self.end_headers()
                sub = runtime.cursor_hub.subscribe()
                try:
                    while True:
                        try:
                            event = sub.get(timeout=15.0)
                            self.wfile.write(CursorHub.format_sse(event))
                            self.wfile.flush()
                        except queue.Empty:
                            self.wfile.write(b": keepalive\n\n")
                            self.wfile.flush()
                except (BrokenPipeError, ConnectionResetError, OSError):
                    pass
                finally:
                    runtime.cursor_hub.unsubscribe(sub)

            def do_POST(self) -> None:  # noqa: N802
                path = self.path.split("?", 1)[0]
                try:
                    body = self._read_json()
                except Exception as exc:
                    self._error("invalid_json", f"Invalid JSON request body: {exc}", status=400)
                    return

                try:
                    if path == "/v1/agent/settings":
                        runtime.settings_store.update(body)
                        payload = runtime.settings_store.to_response_dict()
                        payload["ttsStatus"] = runtime.speech_output.status()
                        self._send_json(payload)
                        return
                    if path == "/v1/voice/test":
                        s = runtime.settings_store.get()
                        sample = str(body.get("text") or "Hi, I'm Aspi. Live voice dictation is ready.").strip()
                        engine = str(body.get("engine") or s.ttsEngine or "auto")
                        voice = str(body.get("voice") or s.ttsVoice or "auto")
                        speed = float(body.get("speed") or s.ttsSpeed or 1.0)
                        spoke = runtime.speech_output.speak(
                            sample,
                            engine=engine,
                            voice=voice,
                            speed=speed,
                            is_action=False,
                        )
                        st = runtime.speech_output.status()
                        self._send_json(
                            {
                                "contractVersion": CONTRACT_VERSION,
                                "ok": spoke,
                                "spoken": sample if spoke else "",
                                "status": st,
                                "summary": "Playing voice sample." if spoke else (st.get("setupHint") or "No TTS engine ready."),
                            }
                        )
                        return
                    if path == "/v1/voice/stop":
                        runtime.speech_output.stop()
                        self._send_json({"contractVersion": CONTRACT_VERSION, "ok": True, "summary": "Stopped voice output."})
                        return
                    if path == "/v1/agent/run":
                        self._send_json(runtime.agent.run(body))
                        return
                    if path == "/v1/agent/ask":
                        self._handle_agent_ask_sse(body)
                        return
                    if path == "/v1/agent/cancel":
                        self._send_json(runtime.agent.cancel(str(body.get("runId") or "") or None if isinstance(body, dict) else None))
                        return
                    if path == "/v1/agent/sessions/reset":
                        self._send_json(runtime.agent.reset_sessions())
                        return
                    if path == "/v1/agent/skills/clear":
                        self._send_json(runtime.agent.clear_skills())
                        return
                    if path == "/v1/agent/skills/delete":
                        self._send_json(runtime.agent.delete_skill(str(body.get("id") or "")))
                        return
                    if path == "/v1/list_apps":
                        self._send_json(runtime.desktop.list_apps())
                        return
                    if path == "/v1/list_windows":
                        self._send_json(runtime.desktop.list_windows(str(body.get("app") or "")))
                        return
                    if path == "/v1/open_app":
                        self._send_json(runtime.desktop.open_app(str(body.get("app") or "")))
                        return
                    if path == "/v1/observe_desktop":
                        self._send_json(
                            runtime.desktop.observe_desktop(
                                selected_window=body.get("selectedWindow"),
                                max_nodes=int(body.get("maxNodes") or 500),
                                image_mode=str(body.get("imageMode") or "path"),
                            )
                        )
                        return
                    if path == "/v1/get_window_state":
                        self._send_json(
                            runtime.desktop.get_window_state(
                                window_ref=str(body.get("window") or ""),
                                max_nodes=int(body.get("maxNodes") or 650),
                                image_mode=str(body.get("imageMode") or "path"),
                            )
                        )
                        return
                    if path == "/v1/highlight_window":
                        self._send_json(
                            runtime.desktop.highlight_window(
                                window_ref=str(body.get("window") or ""),
                                cursor=body.get("cursor"),
                                hold_seconds=float(body.get("holdSeconds") or 1.2),
                            )
                        )
                        return
                    if path == "/v1/fetch_window":
                        self._send_json(
                            runtime.desktop.fetch_window(
                                window_ref=str(body.get("window") or ""),
                                cursor=body.get("cursor"),
                            )
                        )
                        return
                    if path == "/v1/click":
                        self._send_json(
                            runtime.desktop.click(
                                window_ref=str(body.get("window") or ""),
                                element_index=body.get("elementIndex"),
                                x=body.get("x"),
                                y=body.get("y"),
                                click_count=int(body.get("clickCount") or (2 if body.get("mode") == "double" else 1)),
                                mouse_button=str(body.get("mouseButton") or "left"),
                                cursor=body.get("cursor"),
                                image_mode=str(body.get("imageMode") or "omit"),
                            )
                        )
                        return
                    if path == "/v1/scroll":
                        self._send_json(
                            runtime.desktop.scroll(
                                window_ref=str(body.get("window") or ""),
                                direction=str(body.get("direction") or "down"),
                                pages=int(body.get("pages") or 1),
                                element_index=body.get("elementIndex"),
                                cursor=body.get("cursor"),
                            )
                        )
                        return
                    if path == "/v1/perform_secondary_action":
                        self._send_json(
                            runtime.desktop.perform_secondary_action(
                                window_ref=str(body.get("window") or ""),
                                element_index=int(body.get("elementIndex") or 0),
                                action=str(body.get("action") or ""),
                                cursor=body.get("cursor"),
                            )
                        )
                        return
                    if path == "/v1/move_mouse":
                        self._send_json(
                            runtime.desktop.move_mouse(
                                window_ref=body.get("window"),
                                x=body.get("x"),
                                y=body.get("y"),
                                element_index=body.get("elementIndex"),
                                cursor=body.get("cursor"),
                            )
                        )
                        return
                    if path == "/v1/pointer_drag":
                        self._send_json(
                            runtime.desktop.pointer_drag(
                                window_ref=body.get("window"),
                                from_x=body.get("fromX"),
                                from_y=body.get("fromY"),
                                to_x=body.get("toX"),
                                to_y=body.get("toY"),
                                from_element_index=body.get("fromElementIndex"),
                                to_element_index=body.get("toElementIndex"),
                                mouse_button=str(body.get("mouseButton") or "left"),
                                duration_ms=int(body.get("durationMs") or 340),
                                cursor=body.get("cursor"),
                            )
                        )
                        return
                    if path == "/v1/mouse_down":
                        self._send_json(
                            runtime.desktop.mouse_down(
                                window_ref=body.get("window"),
                                x=body.get("x"),
                                y=body.get("y"),
                                element_index=body.get("elementIndex"),
                                mouse_button=str(body.get("mouseButton") or "left"),
                                cursor=body.get("cursor"),
                            )
                        )
                        return
                    if path == "/v1/mouse_up":
                        self._send_json(
                            runtime.desktop.mouse_up(
                                window_ref=body.get("window"),
                                x=body.get("x"),
                                y=body.get("y"),
                                mouse_button=str(body.get("mouseButton") or "left"),
                                cursor=body.get("cursor"),
                            )
                        )
                        return
                    if path == "/v1/wait":
                        self._send_json(
                            runtime.desktop.wait(
                                seconds=float(body.get("seconds") if body.get("seconds") is not None else 1.0),
                            )
                        )
                        return
                    if path == "/v1/drag":
                        self._send_json(
                            runtime.desktop.drag_window(
                                window_ref=str(body.get("window") or ""),
                                to_x=float(body.get("toX") or 0),
                                to_y=float(body.get("toY") or 0),
                                cursor=body.get("cursor"),
                            )
                        )
                        return
                    if path == "/v1/resize":
                        self._send_json(
                            runtime.desktop.resize_window(
                                window_ref=str(body.get("window") or ""),
                                handle=str(body.get("handle") or "bottomRight"),
                                to_x=float(body.get("toX") or 800),
                                to_y=float(body.get("toY") or 600),
                                cursor=body.get("cursor"),
                            )
                        )
                        return
                    if path == "/v1/set_window_frame":
                        self._send_json(
                            runtime.desktop.set_window_frame(
                                window_ref=str(body.get("window") or ""),
                                x=float(body.get("x") or 0),
                                y=float(body.get("y") or 0),
                                width=float(body.get("width") or 800),
                                height=float(body.get("height") or 600),
                                cursor=body.get("cursor"),
                            )
                        )
                        return
                    if path == "/v1/type_text":
                        self._send_json(
                            runtime.desktop.type_text(
                                window_ref=str(body.get("window") or ""),
                                text=str(body.get("text") or ""),
                                element_index=body.get("elementIndex"),
                                focus_assist_mode=body.get("focusAssistMode"),
                                cursor=body.get("cursor"),
                            )
                        )
                        return
                    if path == "/v1/press_key":
                        self._send_json(
                            runtime.desktop.press_key(
                                window_ref=str(body.get("window") or ""),
                                key=str(body.get("key") or ""),
                                cursor=body.get("cursor"),
                            )
                        )
                        return
                    if path == "/v1/set_value":
                        self._send_json(
                            runtime.desktop.set_value(
                                window_ref=str(body.get("window") or ""),
                                element_index=int(body.get("elementIndex") or 0),
                                value=str(body.get("value") or ""),
                                cursor=body.get("cursor"),
                            )
                        )
                        return
                    if path == "/v1/music_control":
                        self._send_json(
                            runtime.desktop.music_control(
                                action=str(body.get("action") or "playPause"),
                                app_hint=body.get("appHint"),
                            )
                        )
                        return
                    if path == "/v1/open_url":
                        self._send_json(
                            runtime.desktop.open_url(
                                url=str(body.get("url") or ""),
                                browser=body.get("browser"),
                                cursor=body.get("cursor"),
                                new_tab=bool(body.get("newTab", False)),
                            )
                        )
                        return
                    if path == "/v1/search_web":
                        self._send_json(
                            runtime.desktop.search_web(
                                query=str(body.get("query") or ""),
                                browser=body.get("browser"),
                                cursor=body.get("cursor"),
                                new_tab=bool(body.get("newTab", False)),
                            )
                        )
                        return
                    if path == "/v1/search_site":
                        self._send_json(
                            runtime.desktop.search_site(
                                site=str(body.get("site") or "YouTube"),
                                query=str(body.get("query") or ""),
                                browser=body.get("browser"),
                                cursor=body.get("cursor"),
                                new_tab=bool(body.get("newTab", False)),
                            )
                        )
                        return
                    if path == "/v1/play_youtube":
                        self._send_json(
                            runtime.desktop.play_youtube(
                                query=str(body.get("query") or ""),
                                browser=body.get("browser"),
                                cursor=body.get("cursor"),
                                new_tab=bool(body.get("newTab", True)),
                            )
                        )
                        return
                    if path == "/v1/omarchy_action":
                        self._send_json(
                            runtime.desktop.trigger_omarchy_action(
                                action=str(body.get("action") or ""),
                            )
                        )
                        return
                    if path == "/v1/clear_and_type":
                        self._send_json(
                            runtime.desktop.clear_and_type(
                                window_ref=str(body.get("window") or ""),
                                text=str(body.get("text") or ""),
                                element_index=body.get("elementIndex"),
                                submit=bool(body.get("submit", False)),
                                cursor=body.get("cursor"),
                            )
                        )
                        return
                    if path == "/v1/find_in_app":
                        self._send_json(
                            runtime.desktop.find_in_app(
                                window_ref=str(body.get("window") or ""),
                                query=str(body.get("query") or ""),
                                cursor=body.get("cursor"),
                            )
                        )
                        return
                    if path == "/v1/type_in_terminal":
                        self._send_json(
                            runtime.desktop.type_in_terminal(
                                text=str(body.get("text") or ""),
                                submit=bool(body.get("submit", False)),
                                cursor=body.get("cursor"),
                            )
                        )
                        return

                    if path == "/v1/close_window":
                        self._send_json(runtime.desktop.close_window(str(body.get("window") or ""), cursor=body.get("cursor")))
                        return
                    if path == "/v1/toggle_fullscreen":
                        self._send_json(
                            runtime.desktop.toggle_fullscreen(
                                str(body.get("window") or ""),
                                mode=str(body.get("mode") or "maximized"),
                                cursor=body.get("cursor"),
                            )
                        )
                        return
                    if path == "/v1/switch_workspace":
                        self._send_json(runtime.desktop.switch_workspace(str(body.get("workspace") or "")))
                        return
                    if path == "/v1/move_to_workspace":
                        self._send_json(
                            runtime.desktop.move_to_workspace(
                                str(body.get("window") or ""),
                                str(body.get("workspace") or ""),
                                follow=bool(body.get("follow", False)),
                                cursor=body.get("cursor"),
                            )
                        )
                        return
                    if path == "/v1/get_clipboard":
                        self._send_json(runtime.desktop.get_clipboard())
                        return
                    if path == "/v1/set_clipboard":
                        self._send_json(runtime.desktop.set_clipboard(str(body.get("text") or "")))
                        return
                    if path == "/v1/volume_control":
                        self._send_json(
                            runtime.desktop.volume_control(
                                action=str(body.get("action") or "get"),
                                amount=int(body.get("amount") or 5),
                            )
                        )
                        return
                    if path == "/v1/screenshot_screen":
                        self._send_json(
                            runtime.desktop.screenshot_screen(
                                monitor=body.get("monitor"),
                                image_mode=str(body.get("imageMode") or "path"),
                            )
                        )
                        return

                    self._error("route_not_found", f"No route matched POST {path}.", status=404)
                except KeyError as exc:
                    self._error("target_not_found", str(exc).strip("'"), status=404)
                except ValueError as exc:
                    self._error("invalid_request", str(exc), status=400)
                except Exception as exc:
                    self._error("internal_error", str(exc), status=500)

            def _handle_agent_ask_sse(self, body: dict[str, Any]) -> None:
                self.send_response(HTTPStatus.OK)
                self.send_header("Content-Type", "text/event-stream")
                self.send_header("Cache-Control", "no-cache")
                # The stream has no length, so end it by closing the connection after 'done';
                # with HTTP/1.1 keep-alive clients would otherwise wait forever.
                self.send_header("Connection", "close")
                self.close_connection = True
                self.end_headers()

                write_lock = threading.Lock()
                stop_keepalive = threading.Event()

                def _write_raw(raw: bytes) -> bool:
                    with write_lock:
                        try:
                            self.wfile.write(raw)
                            self.wfile.flush()
                            return True
                        except Exception:
                            return False

                def _send_frame(payload: dict[str, Any]) -> None:
                    frame = f"data: {json.dumps(payload, ensure_ascii=False)}\n\n".encode("utf-8")
                    _write_raw(frame)

                def _keepalive_loop() -> None:
                    interval = max(0.05, float(runtime.ask_keepalive_seconds))
                    while not stop_keepalive.wait(interval):
                        if not _write_raw(b": keepalive\n\n"):
                            return

                hb = threading.Thread(target=_keepalive_loop, daemon=True)
                hb.start()
                try:
                    # Tell the UI up front which tier this request will run as.
                    _send_frame({"type": "start", "tier": runtime.agent.predict_tier(body)})
                    result = runtime.agent.run(body, on_delta=lambda text: _send_frame({"type": "delta", "text": text}))
                    _send_frame({"type": "done", "result": result})
                finally:
                    stop_keepalive.set()

        self._httpd = ThreadingHTTPServer((self.host, self.requested_port), Handler)
        self._httpd.daemon_threads = True
        actual_port = int(self._httpd.server_address[1])
        self.base_url = f"http://{self.host}:{actual_port}"
        self.started_at = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")

        if write_manifest:
            self._write_manifest()

        self._thread = threading.Thread(target=self._httpd.serve_forever, daemon=True)
        self._thread.start()
        return self.base_url

    def _write_manifest(self) -> None:
        perms, instructions = probe_permissions(self.base_url)
        manifest = {
            "contractVersion": CONTRACT_VERSION,
            "baseURL": self.base_url,
            "startedAt": self.started_at,
            "pid": os.getpid(),
            "permissions": perms,
            "instructions": instructions,
            "guide": API_GUIDE,
            "routes": bootstrap_routes(self.base_url or ""),
        }
        self.manifest_path.parent.mkdir(parents=True, exist_ok=True)
        tmp = self.manifest_path.with_suffix(".json.tmp")
        tmp.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
        os.replace(tmp, self.manifest_path)

    def stop(self) -> None:
        self.agent.cancel()
        self.speech_output.close()
        if self._httpd is not None:
            self._httpd.shutdown()
            self._httpd.server_close()
            self._httpd = None
        try:
            if self.manifest_path.exists():
                data = json.loads(self.manifest_path.read_text(encoding="utf-8"))
                if data.get("pid") == os.getpid():
                    self.manifest_path.unlink(missing_ok=True)
        except Exception:
            pass
