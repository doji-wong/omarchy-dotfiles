"""Core desktop action orchestration combining Hyprland, grim, AT-SPI2, input, and cursor presence."""

from __future__ import annotations

import json
import re
import shlex
import shutil
import threading
import time
import urllib.parse
import urllib.request
import uuid
from typing import Any, Callable

from .branding import CONTRACT_VERSION
from .cursor_hub import CursorHub
from .linux.atspi import AtspiBackend
from .linux.hyprland import HyprlandBackend
from .linux.input_backend import LinuxInputBackend
from .linux.screenshot import ScreenshotService

KNOWN_SITES: dict[str, str] = {
    "youtube": "https://youtube.com",
    "you tube": "https://youtube.com",
    "openai": "https://openai.com",
    "chatgpt": "https://chatgpt.com",
    "claude": "https://claude.ai",
    "google": "https://google.com",
    "gmail": "https://mail.google.com",
    "github": "https://github.com",
    "spotify": "https://open.spotify.com",
    "figma": "https://figma.com",
    "notion": "https://notion.so",
    "reddit": "https://reddit.com",
    "x": "https://x.com",
    "twitter": "https://x.com",
}


class DesktopService:
    """Implements all Aspi v1 desktop inspection, window motion, and input routes on Arch Linux."""

    def __init__(
        self,
        hyprland: HyprlandBackend | None = None,
        screenshots: ScreenshotService | None = None,
        atspi: AtspiBackend | None = None,
        input_backend: LinuxInputBackend | None = None,
        cursor_hub: CursorHub | None = None,
        interaction_mode_provider: Callable[[], str] | None = None,
    ) -> None:
        self.hyprland = hyprland or HyprlandBackend()
        self.screenshots = screenshots or ScreenshotService()
        self.atspi = atspi or AtspiBackend()
        self.input = input_backend or LinuxInputBackend()
        self.cursor = cursor_hub or CursorHub()
        self._interaction_mode_provider = interaction_mode_provider
        self._lane_guard = threading.Lock()
        self._window_lanes: dict[str, threading.RLock] = {}
        # windowID -> (scaleX, scaleY) mapping pixels of the latest screenshot to window-logical points,
        # so models can click at coordinates they measured on the (possibly downscaled) image.
        self._shot_scale: dict[str, tuple[float, float]] = {}
        if hasattr(self.input, "set_cursor_mover") and hasattr(self.hyprland, "move_cursor"):
            self.input.set_cursor_mover(self.hyprland.move_cursor)
        if hasattr(self.input, "set_cursor_position_provider") and hasattr(self.hyprland, "cursor_position"):
            self.input.set_cursor_position_provider(self.hyprland.cursor_position)
        if hasattr(self.input, "set_interaction_mode_provider"):
            self.input.set_interaction_mode_provider(self.interaction_mode)
        if hasattr(self.cursor, "set_cursor_position_provider") and hasattr(self.hyprland, "cursor_position"):
            self.cursor.set_cursor_position_provider(self.hyprland.cursor_position)

    def interaction_mode(self) -> str:
        if self._interaction_mode_provider is None:
            return "end_user"
        try:
            mode = str(self._interaction_mode_provider() or "end_user")
            return mode if mode in ("end_user", "fast") else "end_user"
        except Exception:
            return "end_user"

    def _is_end_user_mode(self) -> bool:
        return self.interaction_mode() == "end_user"

    def _window_lock(self, window_id: str) -> threading.RLock:
        with self._lane_guard:
            lock = self._window_lanes.get(window_id)
            if lock is None:
                lock = threading.RLock()
                self._window_lanes[window_id] = lock
            return lock

    def list_apps(self) -> dict[str, Any]:
        return self.hyprland.list_apps()

    def list_windows(self, app_query: str = "") -> dict[str, Any]:
        return self.hyprland.list_windows(app_query)

    def open_app(self, query: str) -> dict[str, Any]:
        return self.hyprland.open_or_activate(query)

    def get_window_state(
        self,
        window_ref: str,
        max_nodes: int = 650,
        image_mode: str = "path",
    ) -> dict[str, Any]:
        t0 = time.perf_counter()
        active_before = self.hyprland.active_window()
        frontmost_before = str(active_before.get("class")) if active_before else None

        t_res0 = time.perf_counter()
        resolved = self.hyprland.resolve_window(window_ref)
        resolve_ms = (time.perf_counter() - t_res0) * 1000.0

        state_token = f"st-{uuid.uuid4().hex[:12]}"

        t_ax0 = time.perf_counter()
        tree, focused_element, ax_notes = self.atspi.capture_window_tree(resolved, max_nodes=max_nodes)
        capture_ms = (time.perf_counter() - t_ax0) * 1000.0

        t_shot0 = time.perf_counter()
        screenshot = self.screenshots.capture_window(resolved, state_token=state_token, image_mode=image_mode)
        screenshot_ms = (time.perf_counter() - t_shot0) * 1000.0
        self._remember_screenshot_scale(resolved["windowID"], screenshot)

        active_after = self.hyprland.active_window()
        frontmost_after = str(active_after.get("class")) if active_after else None

        notes = list(ax_notes)
        if screenshot.get("captureError"):
            notes.append(str(screenshot["captureError"]))

        total_ms = (time.perf_counter() - t0) * 1000.0
        return {
            "contractVersion": CONTRACT_VERSION,
            "stateToken": state_token,
            "window": resolved,
            "screenshot": screenshot,
            "tree": tree,
            "menuPresentation": None,
            "focusedElement": focused_element,
            "selectionSummary": None,
            "backgroundSafety": {
                "frontmostBefore": {"bundleID": frontmost_before},
                "frontmostAfter": {"bundleID": frontmost_after},
                "backgroundSafeReadObserved": frontmost_before == frontmost_after,
                "backgroundSafeObserved": frontmost_before == frontmost_after,
            },
            "performance": {
                "resolveMs": round(resolve_ms, 2),
                "captureMs": round(capture_ms, 2),
                "projectionMs": 0.0,
                "screenshotMs": round(screenshot_ms, 2),
                "totalMs": round(total_ms, 2),
            },
            "debug": None,
            "notes": notes,
        }

    def _remember_screenshot_scale(self, window_id: str, screenshot: dict[str, Any]) -> None:
        contract = (screenshot or {}).get("coordinateContract") or {}
        scale = contract.get("scaleToWindowLogical") or {}
        if scale.get("x") and scale.get("y"):
            self._shot_scale[window_id] = (float(scale["x"]), float(scale["y"]))

    def screenshot_point_to_global(self, window_id: str, frame: dict[str, Any], x: float, y: float) -> tuple[float, float]:
        """Convert pixel coordinates measured on the latest screenshot of a window into global logical coordinates."""
        sx, sy = self._shot_scale.get(window_id, (1.0, 1.0))
        return frame["x"] + float(x) * sx, frame["y"] + float(y) * sy

    def observe_desktop(
        self,
        selected_window: str | None = None,
        max_nodes: int = 500,
        image_mode: str = "path",
        include_window_state: bool = True,
    ) -> dict[str, Any]:
        apps = self.list_apps()
        mouse = self.hyprland.cursor_position()
        frontmost = apps.get("frontmostApp")
        front_windows: list[dict[str, Any]] = []
        if frontmost and frontmost.get("bundleID"):
            front_windows = self.list_windows(frontmost["bundleID"])["windows"]

        target_window_id = (selected_window or "").strip() or None
        if not target_window_id and front_windows:
            best = next((w for w in front_windows if w.get("isFocused") or w.get("isOnScreen")), front_windows[0])
            target_window_id = best["windowID"]

        observed_summary = None
        if target_window_id and include_window_state:
            try:
                state = self.get_window_state(target_window_id, max_nodes=max_nodes, image_mode=image_mode)
                shot = state.get("screenshot") or {}
                img = shot.get("image") or {}
                tree = state.get("tree") or {}
                nodes = tree.get("nodes") or []
                observed_summary = {
                    "stateToken": state["stateToken"],
                    "window": state["window"],
                    "screenshot": {
                        "status": shot.get("status"),
                        "imagePath": img.get("imagePath"),
                        "pixelWidth": img.get("pixelWidth"),
                        "pixelHeight": img.get("pixelHeight"),
                        "coordinateOrigin": img.get("coordinateOrigin"),
                        "coordinateSpace": img.get("coordinateSpace"),
                        "captureKind": img.get("captureKind"),
                        "captureError": shot.get("captureError"),
                        "attachedToModel": bool(img.get("imagePath")),
                    },
                    "focusedElement": state["focusedElement"],
                    "tree": {
                        "nodeCount": tree.get("nodeCount", 0),
                        "truncated": tree.get("truncated", False),
                        "renderedTextPreview": str(tree.get("renderedText") or "")[:1500],
                        "nodes": nodes[:120],
                    },
                    "notes": state.get("notes", []),
                }
            except Exception:
                observed_summary = None

        notes = [
            "Observed active Hyprland desktop and captured a screenshot for visual context."
            if observed_summary
            else "No active window screenshot was available. Use list_windows or open_app first."
        ]
        return {
            "contractVersion": CONTRACT_VERSION,
            "currentMouseAppKit": mouse,
            "selectedWindowHint": selected_window,
            "frontmostApp": frontmost,
            "runningApps": (apps.get("runningApps") or [])[:24],
            "frontmostWindows": front_windows[:12],
            "observedWindow": observed_summary,
            "notes": notes,
        }

    def highlight_window(
        self,
        window_ref: str,
        cursor: dict[str, Any] | None = None,
        hold_seconds: float = 1.2,
    ) -> dict[str, Any]:
        cursor_dto = self.cursor.resolve_session(cursor)
        active_before = self.hyprland.active_window()
        frontmost_before = str(active_before.get("class")) if active_before else None

        resolved = self.hyprland.focus_window(window_ref)
        frame = resolved["frameAppKit"]
        anchor_x = frame["x"] + frame["width"] * 0.5
        anchor_y = frame["y"] + min(24.0, max(12.0, frame["height"] * 0.05))
        self.cursor.highlight(cursor_dto["id"], anchor_x, anchor_y, frame=frame, hold_seconds=hold_seconds)

        active_after = self.hyprland.active_window()
        frontmost_after = str(active_after.get("class")) if active_after else None

        return {
            "contractVersion": CONTRACT_VERSION,
            "ok": True,
            "cursor": cursor_dto,
            "window": resolved,
            "points": [{"label": "titlebar_anchor", "x": anchor_x, "y": anchor_y}],
            "backgroundSafety": {
                "frontmostBefore": {"bundleID": frontmost_before},
                "frontmostAfter": {"bundleID": frontmost_after},
                "backgroundSafeObserved": False,
            },
            "notes": [f"Focused and highlighted '{resolved['title']}' with Aspi cursor."],
        }

    def click(
        self,
        window_ref: str,
        element_index: int | None = None,
        x: float | None = None,
        y: float | None = None,
        click_count: int = 1,
        mouse_button: str = "left",
        cursor: dict[str, Any] | None = None,
        image_mode: str = "omit",
    ) -> dict[str, Any]:
        cursor_dto = self.cursor.resolve_session(cursor)
        resolved = self.hyprland.resolve_window(window_ref)
        with self._window_lock(resolved["windowID"]):
            frame = resolved["frameAppKit"]
            notes: list[str] = []
            warnings: list[str] = []

            # 1. Resolve element_index if provided.
            # In end_user mode, prefer a physical pointer glide+click when coordinates and ydotool are available,
            # so Aspi visibly moves the mouse and clicks like a real user.
            if element_index is not None and mouse_button == "left" and click_count == 1:
                cached = self.atspi.get_cached_node(resolved["windowID"], int(element_index))
                has_bounds = bool(cached and cached.dto.get("frameAppKit"))
                prefer_physical = self._is_end_user_mode() and has_bounds and self.input.ydotool_available()

                if not prefer_physical:
                    if has_bounds:
                        ef = cached.dto["frameAppKit"]
                        cx = ef["x"] + ef["width"] * 0.5
                        cy = ef["y"] + ef["height"] * 0.5
                        self.cursor.click(cursor_dto["id"], cx, cy, click_count=1)
                    ok_ax, ax_note = self.atspi.perform_action(resolved["windowID"], int(element_index))
                    notes.append(ax_note)
                    if ok_ax:
                        return self._click_response(
                            ok=True,
                            classification="success",
                            summary=f"Clicked element {element_index} via AT-SPI2.",
                            resolved=resolved,
                            cursor_dto=cursor_dto,
                            final_route="semantic_ax",
                            click_count=click_count,
                            mouse_button=mouse_button,
                            element_index=element_index,
                            x=x,
                            y=y,
                            notes=notes,
                            warnings=warnings,
                        )
                # Physical pointer click using cached element center coordinates
                if has_bounds:
                    ef = cached.dto["frameAppKit"]
                    gx = ef["x"] + ef["width"] * 0.5
                    gy = ef["y"] + ef["height"] * 0.5
                else:
                    return self._click_response(
                        ok=False,
                        classification="unsupported",
                        summary=f"Element {element_index} had no AT-SPI2 action or coordinates.",
                        resolved=resolved,
                        cursor_dto=cursor_dto,
                        final_route="rejected",
                        click_count=click_count,
                        mouse_button=mouse_button,
                        element_index=element_index,
                        x=x,
                        y=y,
                        notes=notes,
                        warnings=["Call get_window_state first or supply window-relative x/y coordinates."],
                    )
            else:
                if element_index is not None:
                    cached = self.atspi.get_cached_node(resolved["windowID"], int(element_index))
                    if cached and cached.dto.get("frameAppKit"):
                        ef = cached.dto["frameAppKit"]
                        gx = ef["x"] + ef["width"] * 0.5
                        gy = ef["y"] + ef["height"] * 0.5
                    elif x is not None and y is not None:
                        gx, gy = self.screenshot_point_to_global(resolved["windowID"], frame, float(x), float(y))
                    else:
                        gx = frame["x"] + frame["width"] * 0.5
                        gy = frame["y"] + frame["height"] * 0.5
                elif x is None or y is None:
                    gx = frame["x"] + frame["width"] * 0.5
                    gy = frame["y"] + frame["height"] * 0.5
                else:
                    # x/y are pixels on the latest screenshot of this window (window_image_pixels contract);
                    # rescale to logical points because screenshots may be downscaled or HiDPI.
                    gx, gy = self.screenshot_point_to_global(resolved["windowID"], frame, float(x), float(y))

            self.hyprland.focus_window(resolved["windowID"])
            self.cursor.click(cursor_dto["id"], gx, gy, click_count=click_count)
            ok, primitive, detail = self.input.click_at(gx, gy, click_count=click_count, mouse_button=mouse_button)
            notes.append(f"{primitive}: {detail}")
            if not ok:
                warnings.append(detail)
            return self._click_response(
                ok=ok,
                classification="success" if ok else "unsupported",
                summary=detail,
                resolved=resolved,
                cursor_dto=cursor_dto,
                final_route="coordinate_xy" if ok else "rejected",
                click_count=click_count,
                mouse_button=mouse_button,
                element_index=element_index,
                x=gx,
                y=gy,
                notes=notes,
                warnings=warnings,
            )

    @staticmethod
    def _click_response(
        *,
        ok: bool,
        classification: str,
        summary: str,
        resolved: dict[str, Any],
        cursor_dto: dict[str, Any],
        final_route: str,
        click_count: int,
        mouse_button: str,
        element_index: int | None,
        x: float | None,
        y: float | None,
        notes: list[str],
        warnings: list[str],
    ) -> dict[str, Any]:
        return {
            "contractVersion": CONTRACT_VERSION,
            "ok": ok,
            "classification": classification,
            "failureDomain": None if ok else "transport",
            "summary": summary,
            "window": resolved,
            "requestedTarget": {
                "kind": "element" if element_index is not None else "coordinate",
                "elementIndex": element_index,
                "x": x,
                "y": y,
                "coordinateSpace": "window_image_pixels",
            },
            "clickCount": click_count,
            "mouseButton": mouse_button,
            "finalRoute": final_route,
            "fallbackReason": "none" if ok else "transport_failed",
            "cursor": {
                "session": cursor_dto,
                "targetPointAppKit": {"x": x or 0.0, "y": y or 0.0},
                "moved": True,
                "movement": "swoopy",
                "warnings": [],
            },
            "warnings": warnings,
            "notes": notes,
        }

    def scroll(
        self,
        window_ref: str,
        direction: str = "down",
        pages: int = 1,
        element_index: int | None = None,
        cursor: dict[str, Any] | None = None,
    ) -> dict[str, Any]:
        cursor_dto = self.cursor.resolve_session(cursor)
        resolved = self.hyprland.resolve_window(window_ref)
        with self._window_lock(resolved["windowID"]):
            self.hyprland.focus_window(resolved["windowID"])
            frame = resolved["frameAppKit"]
            cx = frame["x"] + frame["width"] * 0.5
            cy = frame["y"] + frame["height"] * 0.5
            self.cursor.scroll(cursor_dto["id"], cx, cy, direction=direction)
            ok, primitive, detail = self.input.scroll_at(cx, cy, direction=direction, pages=pages)
            if not ok and direction.lower() in ("up", "down"):
                # Keyboard fallback when ydotool isn't installed
                key = "Page_Down" if direction.lower() == "down" else "Page_Up"
                all_ok = True
                for _ in range(max(1, min(10, int(pages)))):
                    k_ok, _, k_note = self.input.press_key(key)
                    all_ok = all_ok and k_ok
                ok = all_ok
                primitive = "wtype_page_key_fallback"
                detail = f"Scrolled {direction} using {pages}x {key} fallback ({detail})."
            return {
                "contractVersion": CONTRACT_VERSION,
                "ok": ok,
                "classification": "success" if ok else "unsupported",
                "summary": detail,
                "window": resolved,
                "cursor": cursor_dto,
                "notes": [f"{primitive}: {detail}"],
                "warnings": [] if ok else [detail],
            }

    def perform_secondary_action(
        self,
        window_ref: str,
        element_index: int,
        action: str,
        cursor: dict[str, Any] | None = None,
    ) -> dict[str, Any]:
        cursor_dto = self.cursor.resolve_session(cursor)
        resolved = self.hyprland.resolve_window(window_ref)
        with self._window_lock(resolved["windowID"]):
            ok, note = self.atspi.perform_action(resolved["windowID"], int(element_index), action_name=action)
            return {
                "contractVersion": CONTRACT_VERSION,
                "ok": ok,
                "classification": "success" if ok else "unsupported",
                "summary": note,
                "window": resolved,
                "cursor": cursor_dto,
                "notes": [note],
                "warnings": [] if ok else [note],
            }

    def type_text(
        self,
        window_ref: str,
        text: str,
        element_index: int | None = None,
        focus_assist_mode: str | None = None,
        cursor: dict[str, Any] | None = None,
    ) -> dict[str, Any]:
        cursor_dto = self.cursor.resolve_session(cursor)
        resolved = self.hyprland.resolve_window(window_ref)
        with self._window_lock(resolved["windowID"]):
            self.hyprland.focus_window(resolved["windowID"])
            frame = resolved["frameAppKit"]
            tx = frame["x"] + frame["width"] * 0.5
            ty = frame["y"] + frame["height"] * 0.5
            if element_index is not None:
                cached = self.atspi.get_cached_node(resolved["windowID"], int(element_index))
                if cached and cached.dto.get("frameAppKit"):
                    ef = cached.dto["frameAppKit"]
                    tx = ef["x"] + ef["width"] * 0.5
                    ty = ef["y"] + ef["height"] * 0.5
                    self.input.click_at(tx, ty, click_count=1)
            self.cursor.typing(cursor_dto["id"], tx, ty, text_length=len(text))
            ok, primitive, detail = self.input.type_text(text)
            return {
                "contractVersion": CONTRACT_VERSION,
                "ok": ok,
                "classification": "success" if ok else "unsupported",
                "summary": detail,
                "window": resolved,
                "cursor": {
                    "session": cursor_dto,
                    "targetPointAppKit": {"x": tx, "y": ty},
                    "moved": True,
                    "movement": "swoopy",
                    "warnings": [],
                },
                "notes": [f"{primitive}: {detail}"],
                "warnings": [] if ok else [detail],
            }

    def press_key(
        self,
        window_ref: str,
        key: str,
        cursor: dict[str, Any] | None = None,
    ) -> dict[str, Any]:
        cursor_dto = self.cursor.resolve_session(cursor)
        resolved = self.hyprland.resolve_window(window_ref)
        with self._window_lock(resolved["windowID"]):
            self.hyprland.focus_window(resolved["windowID"])
            frame = resolved["frameAppKit"]
            kx = frame["x"] + frame["width"] * 0.5
            ky = frame["y"] + frame["height"] * 0.5
            self.cursor.keycap(cursor_dto["id"], kx, ky, key=key)
            ok, primitive, detail = self.input.press_key(key)
            return {
                "contractVersion": CONTRACT_VERSION,
                "ok": ok,
                "classification": "success" if ok else "unsupported",
                "summary": detail,
                "window": resolved,
                "cursor": cursor_dto,
                "notes": [f"{primitive}: {detail}"],
                "warnings": [] if ok else [detail],
            }

    def set_value(
        self,
        window_ref: str,
        element_index: int,
        value: str,
        cursor: dict[str, Any] | None = None,
    ) -> dict[str, Any]:
        cursor_dto = self.cursor.resolve_session(cursor)
        resolved = self.hyprland.resolve_window(window_ref)
        with self._window_lock(resolved["windowID"]):
            ok, note = self.atspi.set_value(resolved["windowID"], int(element_index), value)
            return {
                "contractVersion": CONTRACT_VERSION,
                "ok": ok,
                "classification": "success" if ok else "unsupported",
                "summary": note,
                "window": resolved,
                "requestedValue": {"original": value},
                "cursor": cursor_dto,
                "notes": [note],
                "warnings": [] if ok else [note],
            }

    def _resolve_point(
        self,
        window_ref: str | None,
        *,
        element_index: int | None = None,
        x: float | None = None,
        y: float | None = None,
    ) -> tuple[dict[str, Any] | None, float, float]:
        """Resolve a target point to global logical coordinates (supports window element, screenshot pixels, or global x/y)."""
        win_ref = (window_ref or "").strip()
        if not win_ref:
            if x is None or y is None:
                raise ValueError("Provide either a window or global (x, y) coordinates.")
            return None, float(x), float(y)

        resolved = self.hyprland.resolve_window(win_ref)
        frame = resolved["frameAppKit"]
        if element_index is not None:
            cached = self.atspi.get_cached_node(resolved["windowID"], int(element_index))
            if cached and cached.dto.get("frameAppKit"):
                ef = cached.dto["frameAppKit"]
                return resolved, ef["x"] + ef["width"] * 0.5, ef["y"] + ef["height"] * 0.5
        if x is not None and y is not None:
            gx, gy = self.screenshot_point_to_global(resolved["windowID"], frame, float(x), float(y))
            return resolved, gx, gy
        return resolved, frame["x"] + frame["width"] * 0.5, frame["y"] + frame["height"] * 0.5

    def move_mouse(
        self,
        window_ref: str | None = None,
        x: float | None = None,
        y: float | None = None,
        element_index: int | None = None,
        cursor: dict[str, Any] | None = None,
    ) -> dict[str, Any]:
        """Smoothly move/hover the real mouse cursor to a target point without clicking."""
        cursor_dto = self.cursor.resolve_session(cursor)
        resolved, gx, gy = self._resolve_point(window_ref, element_index=element_index, x=x, y=y)
        self.cursor.emit("move_to", cursor_id=cursor_dto["id"], x=gx, y=gy, glyph="arrow", label="Moving mouse...")
        ok, primitive, detail = self.input.move_to(gx, gy)
        return {
            "contractVersion": CONTRACT_VERSION,
            "ok": ok,
            "classification": "success" if ok else "unsupported",
            "summary": detail,
            "window": resolved,
            "point": {"x": gx, "y": gy},
            "cursor": cursor_dto,
            "notes": [f"{primitive}: {detail}"],
            "warnings": [] if ok else [detail],
        }

    def pointer_drag(
        self,
        window_ref: str | None = None,
        from_x: float | None = None,
        from_y: float | None = None,
        to_x: float | None = None,
        to_y: float | None = None,
        from_element_index: int | None = None,
        to_element_index: int | None = None,
        mouse_button: str = "left",
        duration_ms: int = 340,
        cursor: dict[str, Any] | None = None,
    ) -> dict[str, Any]:
        """Real mouse press-hold-glide-release drag from a start target to an end target."""
        cursor_dto = self.cursor.resolve_session(cursor)
        resolved, sx, sy = self._resolve_point(window_ref, element_index=from_element_index, x=from_x, y=from_y)
        _, ex, ey = self._resolve_point(window_ref, element_index=to_element_index, x=to_x, y=to_y)

        def _do_drag() -> dict[str, Any]:
            if resolved is not None:
                self.hyprland.focus_window(resolved["windowID"])
            self.cursor.emit("move_to", cursor_id=cursor_dto["id"], x=sx, y=sy, glyph="arrow", label="Dragging...")
            self.cursor.drag(cursor_dto["id"], ex, ey)
            ok, primitive, detail = self.input.drag_pointer(
                sx,
                sy,
                ex,
                ey,
                mouse_button=mouse_button,
                duration_ms=duration_ms,
            )
            return {
                "contractVersion": CONTRACT_VERSION,
                "ok": ok,
                "classification": "success" if ok else "unsupported",
                "summary": detail,
                "window": resolved,
                "fromPoint": {"x": sx, "y": sy},
                "toPoint": {"x": ex, "y": ey},
                "mouseButton": mouse_button,
                "cursor": cursor_dto,
                "notes": [f"{primitive}: {detail}"],
                "warnings": [] if ok else [detail],
            }

        if resolved is not None:
            with self._window_lock(resolved["windowID"]):
                return _do_drag()
        return _do_drag()

    def mouse_down(
        self,
        window_ref: str | None = None,
        x: float | None = None,
        y: float | None = None,
        element_index: int | None = None,
        mouse_button: str = "left",
        cursor: dict[str, Any] | None = None,
    ) -> dict[str, Any]:
        """Move to a target point (optional) and press and hold a mouse button."""
        cursor_dto = self.cursor.resolve_session(cursor)
        resolved: dict[str, Any] | None = None
        gx: float | None = None
        gy: float | None = None
        if (window_ref or "").strip() or (x is not None and y is not None):
            resolved, gx, gy = self._resolve_point(window_ref, element_index=element_index, x=x, y=y)
            if resolved is not None:
                self.hyprland.focus_window(resolved["windowID"])
            self.cursor.emit("move_to", cursor_id=cursor_dto["id"], x=gx, y=gy, glyph="arrow", label="Holding mouse...")
        ok, primitive, detail = self.input.mouse_down(gx, gy, mouse_button=mouse_button)
        return {
            "contractVersion": CONTRACT_VERSION,
            "ok": ok,
            "classification": "success" if ok else "unsupported",
            "summary": detail,
            "window": resolved,
            "point": {"x": gx, "y": gy} if gx is not None and gy is not None else None,
            "mouseButton": mouse_button,
            "cursor": cursor_dto,
            "notes": [f"{primitive}: {detail}"],
            "warnings": [] if ok else [detail],
        }

    def mouse_up(
        self,
        window_ref: str | None = None,
        x: float | None = None,
        y: float | None = None,
        mouse_button: str = "left",
        cursor: dict[str, Any] | None = None,
    ) -> dict[str, Any]:
        """Optionally move to a target point and release a held mouse button."""
        cursor_dto = self.cursor.resolve_session(cursor)
        resolved: dict[str, Any] | None = None
        gx: float | None = None
        gy: float | None = None
        if (window_ref or "").strip() or (x is not None and y is not None):
            resolved, gx, gy = self._resolve_point(window_ref, x=x, y=y)
            self.cursor.emit("move_to", cursor_id=cursor_dto["id"], x=gx, y=gy, glyph="arrow", label="Releasing mouse...")
        ok, primitive, detail = self.input.mouse_up(gx, gy, mouse_button=mouse_button)
        return {
            "contractVersion": CONTRACT_VERSION,
            "ok": ok,
            "classification": "success" if ok else "unsupported",
            "summary": detail,
            "window": resolved,
            "point": {"x": gx, "y": gy} if gx is not None and gy is not None else None,
            "mouseButton": mouse_button,
            "cursor": cursor_dto,
            "notes": [f"{primitive}: {detail}"],
            "warnings": [] if ok else [detail],
        }

    def wait(self, seconds: float = 1.0) -> dict[str, Any]:
        """Pause briefly so UI transitions, menus, or page loads can settle."""
        clamped = max(0.05, min(15.0, float(seconds or 1.0)))
        time.sleep(clamped)
        return {
            "contractVersion": CONTRACT_VERSION,
            "ok": True,
            "seconds": round(clamped, 2),
            "summary": f"Waited {clamped:.2f}s.",
        }

    def drag_window(
        self,
        window_ref: str,
        to_x: float,
        to_y: float,
        cursor: dict[str, Any] | None = None,
    ) -> dict[str, Any]:
        cursor_dto = self.cursor.resolve_session(cursor)
        resolved = self.hyprland.resolve_window(window_ref)
        with self._window_lock(resolved["windowID"]):
            self.cursor.drag(cursor_dto["id"], to_x, to_y)
            updated = self.hyprland.move_window(resolved["windowID"], to_x, to_y)
            return {
                "contractVersion": CONTRACT_VERSION,
                "ok": True,
                "cursor": cursor_dto,
                "action": {"kind": "drag", "toX": to_x, "toY": to_y},
                "window": updated,
                "backgroundSafety": {"backgroundSafeObserved": True},
                "performance": {"totalMs": 60.0},
                "error": None,
            }

    def fetch_window(self, window_ref: str, cursor: dict[str, Any] | None = None) -> dict[str, Any]:
        mouse = self.hyprland.cursor_position()
        resolved = self.hyprland.resolve_window(window_ref)
        frame = resolved["frameAppKit"]
        dest_x = max(0.0, mouse["x"] - frame["width"] * 0.5)
        dest_y = max(0.0, mouse["y"] - 24.0)
        return self.drag_window(resolved["windowID"], dest_x, dest_y, cursor=cursor)

    def resize_window(
        self,
        window_ref: str,
        handle: str,
        to_x: float,
        to_y: float,
        cursor: dict[str, Any] | None = None,
    ) -> dict[str, Any]:
        cursor_dto = self.cursor.resolve_session(cursor)
        resolved = self.hyprland.resolve_window(window_ref)
        with self._window_lock(resolved["windowID"]):
            frame = resolved["frameAppKit"]
            # Support both explicit target size (toX/toY as width/height when handle is bottomRight) and edge math
            if handle in ("bottomRight", "right", "bottom"):
                new_w = max(200.0, to_x - frame["x"]) if to_x > frame["x"] + 120 else max(200.0, to_x)
                new_h = max(160.0, to_y - frame["y"]) if to_y > frame["y"] + 120 else max(160.0, to_y)
            else:
                new_w = max(200.0, to_x)
                new_h = max(160.0, to_y)
            self.cursor.drag(cursor_dto["id"], frame["x"] + new_w, frame["y"] + new_h)
            updated = self.hyprland.resize_window(resolved["windowID"], new_w, new_h)
            return {
                "contractVersion": CONTRACT_VERSION,
                "ok": True,
                "cursor": cursor_dto,
                "action": {"kind": "resize", "handle": handle, "width": new_w, "height": new_h},
                "window": updated,
                "backgroundSafety": {"backgroundSafeObserved": True},
                "performance": {"totalMs": 60.0},
                "error": None,
            }

    def set_window_frame(
        self,
        window_ref: str,
        x: float,
        y: float,
        width: float,
        height: float,
        cursor: dict[str, Any] | None = None,
    ) -> dict[str, Any]:
        cursor_dto = self.cursor.resolve_session(cursor)
        resolved = self.hyprland.resolve_window(window_ref)
        with self._window_lock(resolved["windowID"]):
            self.cursor.drag(cursor_dto["id"], x + width * 0.5, y + 20.0)
            updated = self.hyprland.set_window_frame(resolved["windowID"], x, y, width, height)
            return {
                "contractVersion": CONTRACT_VERSION,
                "ok": True,
                "cursor": cursor_dto,
                "action": {"kind": "set_window_frame", "x": x, "y": y, "width": width, "height": height},
                "window": updated,
                "backgroundSafety": {"backgroundSafeObserved": True},
                "performance": {"totalMs": 70.0},
                "error": None,
            }

    def music_control(self, action: str, app_hint: str | None = None) -> dict[str, Any]:
        res = self.input.music_control(action=action, app_hint=app_hint)
        res["contractVersion"] = CONTRACT_VERSION
        return res

    # ---- High-level desktop recipes (matching Aspi's macOS recipe tools) ----

    @staticmethod
    def normalize_web_destination(raw: str) -> str:
        trimmed = (raw or "").strip()
        if not trimmed:
            return trimmed
        if "://" in trimmed:
            return trimmed
        low = trimmed.lower()
        if low in KNOWN_SITES:
            return KNOWN_SITES[low]
        if " " not in trimmed and "." in trimmed:
            return f"https://{trimmed}"
        if " " not in trimmed:
            return f"https://{low}.com"
        return trimmed

    _BROWSER_BINARIES: dict[str, tuple[list[str], bool]] = {
        # bundleID substring -> (candidate binaries, supports --new-tab flag)
        "microsoft-edge": (["microsoft-edge-stable", "microsoft-edge"], False),
        "google-chrome": (["google-chrome-stable", "google-chrome"], False),
        "chromium": (["chromium"], False),
        "brave": (["brave", "brave-browser"], False),
        "firefox": (["firefox"], True),
        "zen": (["zen-browser", "zen"], True),
    }

    def _native_browser_open_tab(self, bundle_id: str, url: str) -> bool:
        low = (bundle_id or "").lower()
        if not low:
            return False
        for key, (bins, use_flag) in self._BROWSER_BINARIES.items():
            if key in low:
                for b in bins:
                    exe = shutil.which(b)
                    if exe:
                        flag = "--new-tab " if use_flag else ""
                        self.hyprland.launch_command(f"{shlex.quote(exe)} {flag}{shlex.quote(url)}")
                        return True
        return False

    @staticmethod
    def resolve_youtube_video(query: str, timeout: float = 2.5) -> tuple[str, str | None] | None:
        """Resolve the top playable YouTube video (url, title) for `query` in ~250-400ms."""
        q = urllib.parse.quote_plus((query or "").strip())
        if not q:
            return None
        search_url = f"https://www.youtube.com/results?search_query={q}"
        req = urllib.request.Request(
            search_url,
            headers={
                "User-Agent": "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36",
                "Accept-Language": "en-US,en;q=0.9",
            },
        )
        try:
            with urllib.request.urlopen(req, timeout=timeout) as resp:
                html = resp.read(700_000).decode("utf-8", errors="ignore")
        except Exception:
            return None

        # Match videoRenderer blocks so we pick a real playable video (skipping channel/ad ids).
        m = re.search(
            r'"videoRenderer":\{"videoId":"([a-zA-Z0-9_-]{11})".*?"title":\{"runs":\[\{"text":"((?:[^"\\]|\\.){1,180})"',
            html,
        )
        if m:
            vid, raw_title = m.group(1), m.group(2)
            try:
                title = json.loads(f'"{raw_title}"')
            except Exception:
                title = raw_title
            return f"https://www.youtube.com/watch?v={vid}", title

        m2 = re.search(r'"videoId":"([a-zA-Z0-9_-]{11})"', html)
        if m2:
            return f"https://www.youtube.com/watch?v={m2.group(1)}", None
        return None

    def open_url(
        self,
        url: str,
        browser: str | None = None,
        cursor: dict[str, Any] | None = None,
        new_tab: bool = False,
    ) -> dict[str, Any]:
        dest = self.normalize_web_destination(url)
        browser_query = browser or "browser"
        opened = self.open_app(browser_query)
        windows = opened.get("windows") or []
        if windows:
            wid = windows[0]["windowID"]
            app_name = opened.get("appName") or browser_query
            bundle_id = str(windows[0].get("bundleID") or "")
            # Fast path for new_tab=True only in fast mode: native browser CLI IPC (~15ms).
            # In end_user mode, visibly press Ctrl+T, type the URL, and press Enter like a real user.
            if new_tab and not self._is_end_user_mode() and self._native_browser_open_tab(bundle_id, dest):
                return {
                    "contractVersion": CONTRACT_VERSION,
                    "ok": True,
                    "recipe": "open_url",
                    "summary": f"Opened {dest} in a new tab in {app_name}.",
                    "windowID": wid,
                    "url": dest,
                    "newTab": True,
                }
            if new_tab:
                self.press_key(wid, "ctrl+t", cursor=cursor)
                time.sleep(0.08)
            else:
                self.press_key(wid, "ctrl+l", cursor=cursor)
                time.sleep(0.08)
                self.press_key(wid, "ctrl+a", cursor=cursor)
            self.type_text(wid, dest, cursor=cursor)
            self.press_key(wid, "return", cursor=cursor)
            where = f"in a new tab in {app_name}" if new_tab else f"in {app_name}"
            return {
                "contractVersion": CONTRACT_VERSION,
                "ok": True,
                "recipe": "open_url",
                "summary": f"Opened {dest} {where}.",
                "windowID": wid,
                "url": dest,
                "newTab": bool(new_tab),
            }
        # Fallback: xdg-open directly
        self.hyprland.launch_command(f"xdg-open {shlex.quote(dest)}")
        return {
            "contractVersion": CONTRACT_VERSION,
            "ok": True,
            "recipe": "open_url",
            "summary": f"Opened {dest} via xdg-open.",
            "windowID": None,
            "url": dest,
            "newTab": bool(new_tab),
        }

    def play_youtube(
        self,
        query: str,
        browser: str | None = None,
        cursor: dict[str, Any] | None = None,
        new_tab: bool = True,
    ) -> dict[str, Any]:
        """Resolve and immediately play the top YouTube video for `query` without an LLM click loop."""
        cleaned = (query or "").strip()
        if not cleaned:
            return self.open_url("youtube", browser=browser, cursor=cursor, new_tab=new_tab)
        resolved = self.resolve_youtube_video(cleaned)
        if resolved is None:
            res = self.search_site("youtube", cleaned, browser=browser, cursor=cursor, new_tab=new_tab)
            res["recipe"] = "play_youtube"
            return res
        video_url, title = resolved
        res = self.open_url(video_url, browser=browser, cursor=cursor, new_tab=new_tab)
        res["recipe"] = "play_youtube"
        res["videoTitle"] = title
        if title:
            where = "in a new tab" if new_tab else "in the browser"
            res["summary"] = f'Playing "{title}" on YouTube {where}.'
        return res

    def search_web(
        self,
        query: str,
        browser: str | None = None,
        cursor: dict[str, Any] | None = None,
        new_tab: bool = False,
    ) -> dict[str, Any]:
        q = urllib.parse.quote_plus(query.strip())
        return self.open_url(f"https://www.google.com/search?q={q}", browser=browser, cursor=cursor, new_tab=new_tab)

    def search_site(
        self,
        site: str,
        query: str,
        browser: str | None = None,
        cursor: dict[str, Any] | None = None,
        new_tab: bool = False,
    ) -> dict[str, Any]:
        q = urllib.parse.quote_plus(query.strip())
        low = site.strip().lower()
        if "youtube" in low:
            url = f"https://www.youtube.com/results?search_query={q}"
        elif "github" in low:
            url = f"https://github.com/search?q={q}"
        elif "reddit" in low:
            url = f"https://www.reddit.com/search/?q={q}"
        else:
            url = f"https://www.google.com/search?q={urllib.parse.quote_plus(f'site:{low} {query.strip()}')}"
        return self.open_url(url, browser=browser, cursor=cursor, new_tab=new_tab)

    OMARCHY_ACTIONS: dict[str, tuple[str, str]] = {
        "spotlight": ("omarchy-menu toggle", "Toggled Omarchy Spotlight menu."),
        "menu": ("omarchy-menu toggle", "Toggled Omarchy menu."),
        "apps": ("omarchy-menu toggle apps", "Toggled Omarchy Apps launcher."),
        "clipboard": ("omarchy-shell shell toggle omarchy.clipboard", "Toggled clipboard manager."),
        "theme": ("omarchy-menu toggle appearance.theme", "Opened Omarchy theme menu."),
        "system": ("omarchy-menu toggle system", "Opened Omarchy system menu."),
        "lock": ("omarchy-system-lock", "Locked the screen."),
    }

    def trigger_omarchy_action(self, action: str) -> dict[str, Any]:
        key = (action or "").strip().lower()
        entry = self.OMARCHY_ACTIONS.get(key)
        if entry is None:
            raise ValueError(f"Unsupported Omarchy action '{action}'. Supported: {', '.join(sorted(self.OMARCHY_ACTIONS))}.")
        cmd, summary = entry
        self.hyprland.launch_command(cmd)
        return {
            "contractVersion": CONTRACT_VERSION,
            "ok": True,
            "recipe": "omarchy_action",
            "action": key,
            "summary": summary,
        }

    def clear_and_type(
        self,
        window_ref: str,
        text: str,
        element_index: int | None = None,
        submit: bool = False,
        cursor: dict[str, Any] | None = None,
    ) -> dict[str, Any]:
        if element_index is not None:
            self.click(window_ref, element_index=element_index, cursor=cursor)
        self.press_key(window_ref, "ctrl+a", cursor=cursor)
        self.press_key(window_ref, "BackSpace", cursor=cursor)
        res = self.type_text(window_ref, text, cursor=cursor)
        if submit:
            self.press_key(window_ref, "return", cursor=cursor)
        return {
            "contractVersion": CONTRACT_VERSION,
            "ok": bool(res.get("ok")),
            "recipe": "clear_and_type",
            "summary": "Replaced text and submitted." if submit else "Replaced text in the focused field.",
            "windowID": (res.get("window") or {}).get("windowID"),
        }

    def find_in_app(self, window_ref: str, query: str, cursor: dict[str, Any] | None = None) -> dict[str, Any]:
        self.press_key(window_ref, "ctrl+f", cursor=cursor)
        time.sleep(0.08)
        self.press_key(window_ref, "ctrl+a", cursor=cursor)
        res = self.type_text(window_ref, query, cursor=cursor)
        return {
            "contractVersion": CONTRACT_VERSION,
            "ok": bool(res.get("ok")),
            "recipe": "find_in_app",
            "summary": f"Searched in window for '{query}'.",
            "windowID": (res.get("window") or {}).get("windowID"),
        }

    def type_in_terminal(self, text: str, submit: bool = False, cursor: dict[str, Any] | None = None) -> dict[str, Any]:
        opened = self.open_app("terminal")
        windows = opened.get("windows") or []
        if not windows:
            raise RuntimeError("Could not find or launch a Linux terminal window.")
        wid = windows[0]["windowID"]
        res = self.type_text(wid, text, cursor=cursor)
        if submit:
            self.press_key(wid, "return", cursor=cursor)
        return {
            "contractVersion": CONTRACT_VERSION,
            "ok": bool(res.get("ok")),
            "recipe": "type_in_terminal",
            "summary": "Typed and ran command in terminal." if submit else "Typed text in terminal.",
            "windowID": wid,
        }

    # ---- Window management, workspaces, clipboard, volume, full-screen capture ----

    def close_window(self, window_ref: str, cursor: dict[str, Any] | None = None) -> dict[str, Any]:
        cursor_dto = self.cursor.resolve_session(cursor)
        resolved = self.hyprland.resolve_window(window_ref)
        frame = resolved["frameAppKit"]
        self.cursor.click(cursor_dto["id"], frame["x"] + frame["width"] - 16.0, frame["y"] + 12.0, click_count=1)
        self.hyprland.close_window(resolved["windowID"])
        return {
            "contractVersion": CONTRACT_VERSION,
            "ok": True,
            "summary": f"Closed {resolved['title']}.",
            "window": resolved,
        }

    def toggle_fullscreen(self, window_ref: str, mode: str = "maximized", cursor: dict[str, Any] | None = None) -> dict[str, Any]:
        cursor_dto = self.cursor.resolve_session(cursor)
        updated = self.hyprland.toggle_fullscreen(window_ref, mode=mode)
        frame = updated["frameAppKit"]
        self.cursor.highlight(cursor_dto["id"], frame["x"] + frame["width"] * 0.5, frame["y"] + 24.0, frame=frame, hold_seconds=0.6)
        return {
            "contractVersion": CONTRACT_VERSION,
            "ok": True,
            "summary": f"Toggled {mode} for {updated['title']}.",
            "window": updated,
        }

    def switch_workspace(self, workspace: str) -> dict[str, Any]:
        self.hyprland.focus_workspace(str(workspace))
        return {"contractVersion": CONTRACT_VERSION, "ok": True, "summary": f"Switched to workspace {workspace}."}

    def move_to_workspace(
        self,
        window_ref: str,
        workspace: str,
        follow: bool = False,
        cursor: dict[str, Any] | None = None,
    ) -> dict[str, Any]:
        self.cursor.resolve_session(cursor)
        updated = self.hyprland.move_window_to_workspace(window_ref, str(workspace), follow=follow)
        return {
            "contractVersion": CONTRACT_VERSION,
            "ok": True,
            "summary": f"Moved {updated['title']} to workspace {workspace}.",
            "window": updated,
        }

    def get_clipboard(self) -> dict[str, Any]:
        ok, text, note = self.input.get_clipboard()
        return {"contractVersion": CONTRACT_VERSION, "ok": ok, "text": text, "summary": note}

    def set_clipboard(self, text: str) -> dict[str, Any]:
        ok, note = self.input.set_clipboard(text)
        return {"contractVersion": CONTRACT_VERSION, "ok": ok, "summary": note}

    def volume_control(self, action: str, amount: int = 5) -> dict[str, Any]:
        res = self.input.volume_control(action=action, amount=amount)
        res["contractVersion"] = CONTRACT_VERSION
        return res

    def screenshot_screen(self, monitor: str | None = None, image_mode: str = "path") -> dict[str, Any]:
        """Capture a whole monitor (default: the focused one), e.g. for "what's on my screen" across windows."""
        monitors = self.hyprland.monitors()
        if not monitors:
            raise KeyError("No Hyprland monitors were reported.")
        wanted = (monitor or "").strip().lower()
        chosen = None
        if wanted:
            chosen = next((m for m in monitors if str(m.get("name", "")).lower() == wanted or str(m.get("id")) == wanted), None)
            if chosen is None:
                raise KeyError(f"No monitor named '{monitor}'.")
        else:
            chosen = next((m for m in monitors if m.get("focused")), monitors[0])
        token = f"screen-{uuid.uuid4().hex[:8]}"
        shot = self.screenshots.capture_output(chosen, state_token=token, image_mode=image_mode)
        return {
            "contractVersion": CONTRACT_VERSION,
            "ok": shot.get("status") == "captured",
            "summary": f"Captured monitor {chosen.get('name')}." if shot.get("status") == "captured" else str(shot.get("captureError")),
            "monitor": {k: chosen.get(k) for k in ("name", "x", "y", "width", "height", "scale")},
            "screenshot": shot,
            "monitors": [m.get("name") for m in monitors],
        }
