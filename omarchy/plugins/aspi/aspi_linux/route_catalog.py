"""Self-documenting API route registry and guide for Aspi Linux."""

from __future__ import annotations

from typing import Any

from .branding import CONTRACT_VERSION

API_GUIDE: dict[str, Any] = {
    "summary": (
        "Aspi Linux is a local Arch/Omarchy/Hyprland desktop-control and Coding-Agent Cowork bridge. "
        "It exposes Hyprland windows, grim screenshots, AT-SPI2 elements, Wayland input, and a live orange cursor overlay."
    ),
    "flow": [
        "1. GET /v1/bootstrap to verify Hyprland, grim, wtype, ydotool, AT-SPI2, and installed coding agents.",
        "2. GET /v1/routes for the self-documenting endpoint catalog.",
        "3. POST /v1/agent/run for natural-language Cowork + desktop tasks driven by your coding agent CLI.",
        "4. Or drive desktop primitives directly: /v1/list_apps -> /v1/list_windows -> /v1/get_window_state -> action routes.",
    ],
    "concepts": [
        {
            "name": "Coding Agent Cowork Bridge",
            "description": (
                "Aspi invokes your installed coding agent CLI (claude, agy, codex, or opencode) with Aspi's stdio MCP "
                "server attached, so one assistant can both edit workspace files / run commands and operate desktop windows."
            ),
        },
        {
            "name": "windowID",
            "description": "Stable Hyprland-derived window identifier (hypr:<class>:<pid>:<stableId>) returned by /v1/list_windows.",
        },
        {
            "name": "Cursor Overlay",
            "description": "Every desktop action and agent step broadcasts SSE events on GET /v1/cursor/events for the Quickshell overlay.",
        },
    ],
    "responseReading": [
        "Check ok=true and summary for high-level outcomes.",
        "In get_window_state, prefer screenshots as visual ground truth and AT-SPI2 nodes when exposed.",
    ],
    "troubleshooting": [
        "If pointer clicks fail, run ./script/setup_linux.sh to install ydotool and start ydotoold.",
        "If AT-SPI2 trees are empty, enable toolkit-accessibility via gsettings or use screenshot coordinates.",
    ],
}

ROUTE_SPECS: list[dict[str, Any]] = [
    {"id": "health", "method": "GET", "path": "/health", "category": "system", "summary": "Health probe for the local loopback runtime."},
    {"id": "bootstrap", "method": "GET", "path": "/v1/bootstrap", "category": "system", "summary": "Connection, Linux capability checks, and route discovery."},
    {"id": "routes", "method": "GET", "path": "/v1/routes", "category": "system", "summary": "Self-documenting route catalog."},
    {"id": "cursor_events", "method": "GET", "path": "/v1/cursor/events", "category": "overlay", "summary": "SSE stream of animated Aspi cursor and status events."},
    {"id": "agent_availability", "method": "GET", "path": "/v1/agent/availability", "category": "agent", "summary": "Report installed coding agents, instant executor, and optional API readiness."},
    {"id": "agent_settings", "method": "GET", "path": "/v1/agent/settings", "category": "agent", "summary": "Read persisted Aspi agent & Cowork settings."},
    {"id": "update_agent_settings", "method": "POST", "path": "/v1/agent/settings", "category": "agent", "summary": "Update persisted Aspi agent & Cowork settings."},
    {"id": "agent_run", "method": "POST", "path": "/v1/agent/run", "category": "agent", "summary": "Run a Cowork or desktop task through the active coding agent or instant fast path."},
    {"id": "agent_ask", "method": "POST", "path": "/v1/agent/ask", "category": "agent", "summary": "Stream a conversational or screen-aware answer (SSE) for the floating Answer Bubble."},
    {"id": "agent_cancel", "method": "POST", "path": "/v1/agent/cancel", "category": "agent", "summary": "Stop/cancel any active coding-agent run."},
    {"id": "agent_sessions", "method": "GET", "path": "/v1/agent/sessions", "category": "agent", "summary": "Inspect recent Cowork runs and active session ID."},
    {"id": "agent_sessions_reset", "method": "POST", "path": "/v1/agent/sessions/reset", "category": "agent", "summary": "Reset Cowork session history to start a fresh thread."},
    {"id": "voice_status", "method": "GET", "path": "/v1/voice/status", "category": "voice", "summary": "Report installed Linux TTS engines (Piper, Kokoro, espeak-ng), voices, and readiness."},
    {"id": "voice_test", "method": "POST", "path": "/v1/voice/test", "category": "voice", "summary": "Speak a short test phrase using the active or requested TTS engine."},
    {"id": "voice_stop", "method": "POST", "path": "/v1/voice/stop", "category": "voice", "summary": "Immediately stop any active TTS voice playback."},
    {"id": "list_apps", "method": "POST", "path": "/v1/list_apps", "category": "discovery", "summary": "List running Hyprland applications."},
    {"id": "list_windows", "method": "POST", "path": "/v1/list_windows", "category": "discovery", "summary": "List Hyprland windows matching an app or title query."},
    {"id": "open_app", "method": "POST", "path": "/v1/open_app", "category": "action", "summary": "Focus an already-running app or launch a Linux .desktop application."},
    {"id": "observe_desktop", "method": "POST", "path": "/v1/observe_desktop", "category": "state", "summary": "Capture mouse position, open apps, frontmost windows, and active window screenshot + tree."},
    {"id": "get_window_state", "method": "POST", "path": "/v1/get_window_state", "category": "state", "summary": "Read screenshot and AT-SPI2 accessibility tree for one window."},
    {"id": "highlight_window", "method": "POST", "path": "/v1/highlight_window", "category": "action", "summary": "Focus a target window and glide the orange Aspi cursor to its titlebar."},
    {"id": "click", "method": "POST", "path": "/v1/click", "category": "action", "summary": "Click an AT-SPI2 element or window-relative x/y coordinate."},
    {"id": "move_mouse", "method": "POST", "path": "/v1/move_mouse", "category": "action", "summary": "Smoothly move/hover the real mouse pointer to an element or coordinate."},
    {"id": "pointer_drag", "method": "POST", "path": "/v1/pointer_drag", "category": "action", "summary": "Real mouse press-hold-glide-release drag from a start point/element to an end point/element."},
    {"id": "mouse_down", "method": "POST", "path": "/v1/mouse_down", "category": "action", "summary": "Press and hold a mouse button at a target point or current position."},
    {"id": "mouse_up", "method": "POST", "path": "/v1/mouse_up", "category": "action", "summary": "Release a held mouse button (optionally after gliding to a point)."},
    {"id": "wait", "method": "POST", "path": "/v1/wait", "category": "action", "summary": "Pause briefly so UI transitions or page loads can settle."},
    {"id": "scroll", "method": "POST", "path": "/v1/scroll", "category": "action", "summary": "Scroll up, down, left, or right inside a target window."},
    {"id": "perform_secondary_action", "method": "POST", "path": "/v1/perform_secondary_action", "category": "action", "summary": "Invoke a named AT-SPI2 secondary action on an element."},
    {"id": "drag", "method": "POST", "path": "/v1/drag", "category": "action", "summary": "Move a Hyprland window to (toX, toY)."},
    {"id": "resize", "method": "POST", "path": "/v1/resize", "category": "action", "summary": "Resize a Hyprland window."},
    {"id": "set_window_frame", "method": "POST", "path": "/v1/set_window_frame", "category": "action", "summary": "Move and resize a Hyprland window in one call."},
    {"id": "type_text", "method": "POST", "path": "/v1/type_text", "category": "action", "summary": "Type text into a window via Wayland wtype / wl-copy."},
    {"id": "press_key", "method": "POST", "path": "/v1/press_key", "category": "action", "summary": "Press a key or chord (e.g. ctrl+l, return) via wtype."},
    {"id": "set_value", "method": "POST", "path": "/v1/set_value", "category": "action", "summary": "Set text or numeric value directly on an AT-SPI2 element."},
    {"id": "music_control", "method": "POST", "path": "/v1/music_control", "category": "action", "summary": "Control active MPRIS2 media playback (play, pause, next, previous)."},
    {"id": "open_url", "method": "POST", "path": "/v1/open_url", "category": "recipe", "summary": "Open a website or URL in the browser."},
    {"id": "search_web", "method": "POST", "path": "/v1/search_web", "category": "recipe", "summary": "Run a Google web search in the browser."},
    {"id": "search_site", "method": "POST", "path": "/v1/search_site", "category": "recipe", "summary": "Search YouTube, GitHub, Reddit, or any site."},
    {"id": "clear_and_type", "method": "POST", "path": "/v1/clear_and_type", "category": "recipe", "summary": "Select all, clear, type, and optionally submit."},
    {"id": "find_in_app", "method": "POST", "path": "/v1/find_in_app", "category": "recipe", "summary": "Open Ctrl+F find and type a query."},
    {"id": "type_in_terminal", "method": "POST", "path": "/v1/type_in_terminal", "category": "recipe", "summary": "Focus or launch a terminal and type a command."},
    {"id": "close_window", "method": "POST", "path": "/v1/close_window", "category": "action", "summary": "Close a Hyprland window."},
    {"id": "toggle_fullscreen", "method": "POST", "path": "/v1/toggle_fullscreen", "category": "action", "summary": "Toggle maximized or fullscreen for a window."},
    {"id": "switch_workspace", "method": "POST", "path": "/v1/switch_workspace", "category": "action", "summary": "Switch to a Hyprland workspace."},
    {"id": "move_to_workspace", "method": "POST", "path": "/v1/move_to_workspace", "category": "action", "summary": "Move a window to another workspace (optionally following it)."},
    {"id": "get_clipboard", "method": "POST", "path": "/v1/get_clipboard", "category": "state", "summary": "Read text from the Wayland clipboard."},
    {"id": "set_clipboard", "method": "POST", "path": "/v1/set_clipboard", "category": "action", "summary": "Write text to the Wayland clipboard."},
    {"id": "volume_control", "method": "POST", "path": "/v1/volume_control", "category": "action", "summary": "Get, raise, lower, set, or mute system volume via PipeWire."},
    {"id": "screenshot_screen", "method": "POST", "path": "/v1/screenshot_screen", "category": "state", "summary": "Capture a whole monitor screenshot."},
]


def bootstrap_routes(base_url: str) -> list[dict[str, Any]]:
    base = base_url.rstrip("/")
    return [
        {
            "id": r["id"],
            "method": r["method"],
            "path": r["path"],
            "url": f"{base}{r['path']}",
            "category": r["category"],
            "summary": r["summary"],
        }
        for r in ROUTE_SPECS
    ]


def public_routes_response() -> dict[str, Any]:
    return {
        "contractVersion": CONTRACT_VERSION,
        "guide": API_GUIDE,
        "routes": [
            {
                **r,
                "implementationStatus": "implemented",
                "notes": [],
            }
            for r in ROUTE_SPECS
        ],
    }
