"""Wayland keyboard (wtype), pointer (ydotool), and D-Bus MPRIS2 media input backend."""

from __future__ import annotations

import math
import os
import re
import shutil
import subprocess
import time
from pathlib import Path
from typing import Any, Callable

KEY_NAME_MAP: dict[str, str] = {
    "return": "Return",
    "enter": "Return",
    "tab": "Tab",
    "space": "space",
    "escape": "Escape",
    "esc": "Escape",
    "backspace": "BackSpace",
    "delete": "Delete",
    "del": "Delete",
    "up": "Up",
    "down": "Down",
    "left": "Left",
    "right": "Right",
    "home": "Home",
    "end": "End",
    "pageup": "Prior",
    "page_up": "Prior",
    "pagedown": "Next",
    "page_down": "Next",
    "minus": "minus",
    "plus": "plus",
    "equal": "equal",
}

MODIFIER_MAP: dict[str, str] = {
    "ctrl": "ctrl",
    "control": "ctrl",
    # Map macOS-style 'command'/'cmd' to Linux 'ctrl' for cross-platform recipes/prompts
    "cmd": "ctrl",
    "command": "ctrl",
    "alt": "alt",
    "opt": "alt",
    "option": "alt",
    "shift": "shift",
    "super": "logo",
    "meta": "logo",
    "logo": "logo",
    "win": "logo",
}


def parse_key_chord(key_spec: str) -> tuple[list[str], str]:
    """Parse a key specification like 'ctrl+l', 'command+shift+p', or 'return'."""
    raw = (key_spec or "").strip()
    if not raw:
        raise ValueError("Key specification cannot be empty.")

    tokens = [t.strip() for t in re.split(r"[\+\s]+", raw) if t.strip()]
    modifiers: list[str] = []
    main_key: str | None = None
    for idx, token in enumerate(tokens):
        low = token.lower()
        if idx < len(tokens) - 1 and low in MODIFIER_MAP:
            mod = MODIFIER_MAP[low]
            if mod not in modifiers:
                modifiers.append(mod)
        elif len(tokens) == 1 and low in MODIFIER_MAP:
            main_key = KEY_NAME_MAP.get(low, token)
        else:
            main_key = KEY_NAME_MAP.get(low, token if len(token) == 1 else KEY_NAME_MAP.get(low, token))

    if not main_key:
        raise ValueError(f"Could not parse key from '{key_spec}'.")
    return modifiers, main_key


MOUSE_CLICK_CODES: dict[str, str] = {"left": "0xC0", "right": "0xC1", "middle": "0xC2"}
MOUSE_DOWN_CODES: dict[str, str] = {"left": "0x40", "right": "0x41", "middle": "0x42"}
MOUSE_UP_CODES: dict[str, str] = {"left": "0x80", "right": "0x81", "middle": "0x82"}

HUMAN_CHAR_DELAY_MS = 30
HUMAN_MAX_TYPED_CHARS = 600


class LinuxInputBackend:
    """Dispatches keyboard, pointer, and media actions on Arch Linux / Hyprland."""

    def __init__(
        self,
        runner=None,
        cursor_mover=None,
        cursor_position_provider: Callable[[], dict[str, float]] | None = None,
        interaction_mode_provider: Callable[[], str] | None = None,
        sleep_fn: Callable[[float], None] | None = None,
    ) -> None:
        self._runner = runner or self._default_runner
        self._custom_runner = runner is not None
        # Optional callable(x, y) -> bool that warps the pointer to exact global coordinates
        # (Hyprland `hl.dsp.cursor.move`). ydotool's --absolute mode is unreliable on multi-monitor layouts.
        self._cursor_mover = cursor_mover
        self._cursor_position_provider = cursor_position_provider
        self._interaction_mode_provider = interaction_mode_provider
        self._sleep = sleep_fn or time.sleep

    def set_cursor_mover(self, mover) -> None:
        self._cursor_mover = mover

    def set_cursor_position_provider(self, provider: Callable[[], dict[str, float]] | None) -> None:
        self._cursor_position_provider = provider

    def set_interaction_mode_provider(self, provider: Callable[[], str] | None) -> None:
        self._interaction_mode_provider = provider

    def is_end_user_mode(self) -> bool:
        if self._interaction_mode_provider is None:
            return True
        try:
            return str(self._interaction_mode_provider() or "end_user") == "end_user"
        except Exception:
            return True

    def _run_ydotool(self, args: list[str], env: dict[str, str], timeout: float = 3.0) -> subprocess.CompletedProcess:
        cmd = ["ydotool", *args]
        if self._custom_runner:
            return self._runner(cmd, timeout=timeout)
        return subprocess.run(
            cmd,
            capture_output=True,
            text=True,
            timeout=timeout,
            env=env,
            check=False,
        )

    def _warp_pointer(self, x: float, y: float, env: dict[str, str]) -> tuple[bool, str]:
        if self._cursor_mover is not None:
            try:
                if self._cursor_mover(x, y):
                    return True, ""
            except Exception:
                pass
        res = self._run_ydotool(
            ["mousemove", "--absolute", "-x", str(int(round(x))), "-y", str(int(round(y)))],
            env=env,
        )
        return res.returncode == 0, (res.stderr or "").strip()

    @staticmethod
    def _cubic_ease_in_out(t: float) -> float:
        if t < 0.5:
            return 4.0 * t * t * t
        return 1.0 - ((-2.0 * t + 2.0) ** 3) / 2.0

    def _current_cursor_pos(self) -> tuple[float, float] | None:
        if self._cursor_position_provider is None:
            return None
        try:
            pos = self._cursor_position_provider() or {}
            if pos.get("x") is not None and pos.get("y") is not None:
                return float(pos["x"]), float(pos["y"])
        except Exception:
            return None
        return None

    def glide_to(
        self,
        x: float,
        y: float,
        env: dict[str, str] | None = None,
        *,
        duration_ms: int | None = None,
        smooth: bool | None = None,
        on_step: Callable[[float, float], None] | None = None,
    ) -> tuple[bool, str]:
        """Smoothly glide the real pointer from its current position to (x, y) along a gentle arc."""
        ydo_env = env if env is not None else self._ydotool_env()
        use_smooth = self.is_end_user_mode() if smooth is None else bool(smooth)
        start = self._current_cursor_pos() if use_smooth else None

        if not use_smooth or start is None:
            ok, err = self._warp_pointer(x, y, ydo_env)
            if ok and on_step is not None:
                on_step(x, y)
            return ok, err

        sx, sy = start
        dx = float(x) - sx
        dy = float(y) - sy
        dist = math.hypot(dx, dy)
        if dist < 4.0:
            ok, err = self._warp_pointer(x, y, ydo_env)
            if ok and on_step is not None:
                on_step(x, y)
            return ok, err

        # Natural human duration scaled gently by distance (~180-280ms default)
        dur = duration_ms if duration_ms is not None else int(max(160, min(280, 150 + dist * 0.14)))
        steps = max(12, min(28, int(round(dur / 14.0))))
        step_sleep = (dur / 1000.0) / steps

        # Subtle perpendicular Bézier control point so motion feels natural rather than robotic
        arc = min(18.0, dist * 0.06)
        nx = -dy / dist
        ny = dx / dist
        cx = (sx + float(x)) * 0.5 + nx * arc
        cy = (sy + float(y)) * 0.5 + ny * arc

        last_err = ""
        for i in range(1, steps + 1):
            t = self._cubic_ease_in_out(i / steps)
            inv = 1.0 - t
            px = inv * inv * sx + 2.0 * inv * t * cx + t * t * float(x)
            py = inv * inv * sy + 2.0 * inv * t * cy + t * t * float(y)
            ok, err = self._warp_pointer(px, py, ydo_env)
            if not ok:
                last_err = err
                return False, last_err
            if on_step is not None:
                on_step(px, py)
            if i < steps and step_sleep > 0:
                self._sleep(step_sleep)
        return True, ""

    @staticmethod
    def _default_runner(args: list[str], input_text: str | None = None, timeout: float = 5.0) -> subprocess.CompletedProcess:
        return subprocess.run(
            args,
            input=input_text,
            capture_output=True,
            text=True,
            timeout=timeout,
            check=False,
        )

    def _ydotool_env(self) -> dict[str, str]:
        env = dict(os.environ)
        if not env.get("YDOTOOL_SOCKET"):
            uid = os.getuid()
            for candidate in (f"/run/user/{uid}/.ydotool_socket", "/tmp/.ydotool_socket"):
                if Path(candidate).exists():
                    env["YDOTOOL_SOCKET"] = candidate
                    break
        return env

    def ydotool_available(self) -> bool:
        if not shutil.which("ydotool"):
            return False
        env = self._ydotool_env()
        sock = env.get("YDOTOOL_SOCKET")
        if sock and Path(sock).exists():
            return True
        res = self._runner(["pgrep", "-x", "ydotoold"], timeout=1.0)
        return res.returncode == 0

    def type_text(
        self,
        text: str,
        *,
        char_delay_ms: int | None = None,
        human: bool | None = None,
    ) -> tuple[bool, str, str]:
        """Type text into the focused Wayland window via wtype (human cadence in end_user mode)."""
        if not shutil.which("wtype"):
            return False, "wtype_missing", "wtype is not installed (run: omarchy pkg add wtype)."

        use_human = self.is_end_user_mode() if human is None else bool(human)

        if use_human:
            # For very large paste blocks, use clipboard so we don't stall for a minute.
            if len(text) > HUMAN_MAX_TYPED_CHARS and shutil.which("wl-copy"):
                cp = self._runner(["wl-copy"], input_text=text)
                if cp.returncode == 0:
                    ok, _prim, note = self.press_key("ctrl+v")
                    return ok, "wl_copy_paste", note

            delay = HUMAN_CHAR_DELAY_MS if char_delay_ms is None else max(0, int(char_delay_ms))
            lines = text.split("\n")
            for idx, line in enumerate(lines):
                if line:
                    timeout = max(5.0, (len(line) * max(1, delay)) / 1000.0 + 4.0)
                    cmd = ["wtype", "-d", str(delay), "--", line] if delay > 0 else ["wtype", "--", line]
                    res = self._runner(cmd, timeout=timeout)
                    if res.returncode != 0:
                        return False, "wtype", f"wtype failed: {res.stderr.strip() or res.stdout.strip()}"
                if idx < len(lines) - 1:
                    k_ok, _k_prim, k_note = self.press_key("Return")
                    if not k_ok:
                        return False, "wtype", k_note
                    if delay > 0:
                        self._sleep(min(0.08, (delay * 2) / 1000.0))
            return True, "wtype_human", f"Typed {len(text)} character(s) via wtype ({delay}ms/char)."

        if "\n" in text or len(text) > 180:
            if shutil.which("wl-copy"):
                cp = self._runner(["wl-copy"], input_text=text)
                if cp.returncode == 0:
                    ok, prim, note = self.press_key("ctrl+v")
                    return ok, "wl_copy_paste", note
        res = self._runner(["wtype", "--", text])
        if res.returncode == 0:
            return True, "wtype", f"Typed {len(text)} character(s) via wtype."
        return False, "wtype", f"wtype failed: {res.stderr.strip() or res.stdout.strip()}"

    def press_key(self, key_spec: str) -> tuple[bool, str, str]:
        if not shutil.which("wtype"):
            return False, "wtype_missing", "wtype is not installed (run: omarchy pkg add wtype)."
        modifiers, main_key = parse_key_chord(key_spec)
        cmd = ["wtype"]
        for mod in modifiers:
            cmd.extend(["-M", mod])
        cmd.extend(["-k", main_key])
        for mod in reversed(modifiers):
            cmd.extend(["-m", mod])
        res = self._runner(cmd)
        if res.returncode == 0:
            return True, "wtype_key", f"Pressed {'+'.join([*modifiers, main_key])} via wtype."
        return False, "wtype_key", f"wtype key failed: {res.stderr.strip() or res.stdout.strip()}"

    def move_to(
        self,
        x: float,
        y: float,
        *,
        smooth: bool | None = None,
        duration_ms: int | None = None,
        on_step: Callable[[float, float], None] | None = None,
    ) -> tuple[bool, str, str]:
        """Move/hover the real pointer to global coordinates (x, y) without clicking."""
        env = self._ydotool_env()
        moved, err = self.glide_to(x, y, env=env, duration_ms=duration_ms, smooth=smooth, on_step=on_step)
        if not moved:
            return False, "pointer_move_failed", f"Could not move the pointer: {err}"
        return True, "pointer_move", f"Moved pointer to ({int(round(x))}, {int(round(y))})."

    def mouse_down(
        self,
        x: float | None = None,
        y: float | None = None,
        mouse_button: str = "left",
        *,
        smooth: bool | None = None,
        on_step: Callable[[float, float], None] | None = None,
    ) -> tuple[bool, str, str]:
        if mouse_button not in MOUSE_DOWN_CODES:
            return False, "unsupported_button", f"Unsupported mouse button '{mouse_button}'."
        if not self._custom_runner and not shutil.which("ydotool"):
            return False, "ydotool_missing", "Pointer actions on Wayland require ydotool."
        env = self._ydotool_env()
        if x is not None and y is not None:
            moved, err = self.glide_to(x, y, env=env, smooth=smooth, on_step=on_step)
            if not moved:
                return False, "pointer_move_failed", f"Could not move the pointer: {err}"
            self._sleep(0.03)
        res = self._run_ydotool(["click", MOUSE_DOWN_CODES[mouse_button]], env=env)
        if res.returncode != 0:
            return False, "ydotool_mouse_down_failed", f"ydotool mouse_down failed: {(res.stderr or '').strip()}"
        return True, "ydotool_mouse_down", f"Pressed and held {mouse_button} mouse button."

    def mouse_up(
        self,
        x: float | None = None,
        y: float | None = None,
        mouse_button: str = "left",
        *,
        smooth: bool | None = None,
        on_step: Callable[[float, float], None] | None = None,
    ) -> tuple[bool, str, str]:
        if mouse_button not in MOUSE_UP_CODES:
            return False, "unsupported_button", f"Unsupported mouse button '{mouse_button}'."
        if not self._custom_runner and not shutil.which("ydotool"):
            return False, "ydotool_missing", "Pointer actions on Wayland require ydotool."
        env = self._ydotool_env()
        if x is not None and y is not None:
            moved, err = self.glide_to(x, y, env=env, smooth=smooth, on_step=on_step)
            if not moved:
                return False, "pointer_move_failed", f"Could not move the pointer: {err}"
            self._sleep(0.03)
        res = self._run_ydotool(["click", MOUSE_UP_CODES[mouse_button]], env=env)
        if res.returncode != 0:
            return False, "ydotool_mouse_up_failed", f"ydotool mouse_up failed: {(res.stderr or '').strip()}"
        return True, "ydotool_mouse_up", f"Released {mouse_button} mouse button."

    def drag_pointer(
        self,
        from_x: float,
        from_y: float,
        to_x: float,
        to_y: float,
        *,
        mouse_button: str = "left",
        duration_ms: int = 340,
        hold_before_ms: int = 60,
        hold_after_ms: int = 40,
        on_step: Callable[[float, float], None] | None = None,
    ) -> tuple[bool, str, str]:
        """Real press-hold-glide-release pointer drag from (from_x, from_y) to (to_x, to_y)."""
        if mouse_button not in MOUSE_DOWN_CODES:
            return False, "unsupported_button", f"Unsupported mouse button '{mouse_button}'."
        if not self._custom_runner and not shutil.which("ydotool"):
            return (
                False,
                "ydotool_missing",
                "Pointer drags on Wayland require ydotool. Run ./script/setup_linux.sh or `omarchy pkg add ydotool`.",
            )
        env = self._ydotool_env()
        moved, err = self.glide_to(from_x, from_y, env=env, on_step=on_step)
        if not moved:
            return False, "pointer_move_failed", f"Could not move to drag start: {err}"
        self._sleep(0.03)

        down_res = self._run_ydotool(["click", MOUSE_DOWN_CODES[mouse_button]], env=env)
        if down_res.returncode != 0:
            return False, "ydotool_drag_failed", f"ydotool drag press failed: {(down_res.stderr or '').strip()}"

        drag_ok = True
        drag_err = ""
        try:
            if hold_before_ms > 0:
                self._sleep(hold_before_ms / 1000.0)
            dur = max(80, min(3000, int(duration_ms)))
            steps = max(14, min(40, int(round(dur / 14.0))))
            step_sleep = (dur / 1000.0) / steps
            for i in range(1, steps + 1):
                t = self._cubic_ease_in_out(i / steps)
                px = float(from_x) + (float(to_x) - float(from_x)) * t
                py = float(from_y) + (float(to_y) - float(from_y)) * t
                ok_step, err_step = self._warp_pointer(px, py, env)
                if not ok_step:
                    drag_ok = False
                    drag_err = err_step
                    break
                if on_step is not None:
                    on_step(px, py)
                if i < steps and step_sleep > 0:
                    self._sleep(step_sleep)
            if drag_ok and hold_after_ms > 0:
                self._sleep(hold_after_ms / 1000.0)
        finally:
            # Always release button so the user is never left with a stuck mouse button
            self._run_ydotool(["click", MOUSE_UP_CODES[mouse_button]], env=env)

        if not drag_ok:
            return False, "ydotool_drag_failed", f"Pointer drag interrupted: {drag_err}"
        return (
            True,
            "ydotool_drag",
            f"Dragged {mouse_button} button from ({int(round(from_x))}, {int(round(from_y))}) to ({int(round(to_x))}, {int(round(to_y))}).",
        )

    def click_at(
        self,
        x: float,
        y: float,
        click_count: int = 1,
        mouse_button: str = "left",
        *,
        on_step: Callable[[float, float], None] | None = None,
    ) -> tuple[bool, str, str]:
        if mouse_button not in MOUSE_CLICK_CODES:
            return False, "unsupported_button", f"Unsupported mouse button '{mouse_button}'."
        if not self._custom_runner and not shutil.which("ydotool"):
            return (
                False,
                "ydotool_missing",
                "Pointer clicks on Wayland require ydotool. Run ./script/setup_linux.sh or `omarchy pkg add ydotool`.",
            )
        button_code = MOUSE_CLICK_CODES[mouse_button]
        env = self._ydotool_env()
        moved, move_err = self.glide_to(x, y, env=env, on_step=on_step)
        if not moved:
            return (
                False,
                "pointer_move_failed",
                f"Could not move the pointer (is ydotoold running?): {move_err}",
            )
        self._sleep(0.035 if self.is_end_user_mode() else 0.02)
        repeat = max(1, min(3, int(click_count)))
        click_args = ["click"]
        if repeat > 1:
            click_args.extend(["-D", "45"])
        click_args.extend(["--repeat", str(repeat), button_code])
        res_click = self._run_ydotool(click_args, env=env)
        if res_click.returncode != 0:
            return False, "ydotool_click_failed", f"ydotool click failed: {(res_click.stderr or '').strip()}"
        return True, "ydotool", f"Dispatched {repeat}x {mouse_button} click at ({int(round(x))}, {int(round(y))})."

    def scroll_at(
        self,
        x: float,
        y: float,
        direction: str,
        pages: int = 1,
        *,
        on_step: Callable[[float, float], None] | None = None,
    ) -> tuple[bool, str, str]:
        if not self._custom_runner and not shutil.which("ydotool"):
            return (
                False,
                "ydotool_missing",
                "Pointer scroll requires ydotool. Run ./script/setup_linux.sh or use keyboard Page_Down/Page_Up.",
            )
        env = self._ydotool_env()
        self.glide_to(x, y, env=env, on_step=on_step)
        steps = max(1, min(15, int(pages) * 4))
        d = (direction or "down").lower()
        sign_x, sign_y = 0, 0
        if d == "down":
            sign_y = -1
        elif d == "up":
            sign_y = 1
        elif d == "left":
            sign_x = -1
        elif d == "right":
            sign_x = 1

        if self.is_end_user_mode() and steps > 2:
            remaining = steps
            while remaining > 0:
                chunk = min(2, remaining)
                res = self._run_ydotool(
                    ["mousemove", "-w", "-x", str(sign_x * chunk), "-y", str(sign_y * chunk)],
                    env=env,
                )
                if res.returncode != 0:
                    return False, "ydotool_scroll_failed", f"ydotool scroll failed: {(res.stderr or '').strip()}"
                remaining -= chunk
                if remaining > 0:
                    self._sleep(0.035)
        else:
            res = self._run_ydotool(
                ["mousemove", "-w", "-x", str(sign_x * steps), "-y", str(sign_y * steps)],
                env=env,
            )
            if res.returncode != 0:
                return False, "ydotool_scroll_failed", f"ydotool scroll failed: {(res.stderr or '').strip()}"
        return True, "ydotool_wheel", f"Scrolled {d} ({pages} page(s)) at ({int(round(x))}, {int(round(y))})."

    def music_control(self, action: str, app_hint: str | None = None) -> dict[str, Any]:
        """Control media playback via D-Bus MPRIS2 (works without playerctl)."""
        normalized = (action or "").strip().lower().replace(" ", "")
        method_map = {
            "play": "Play",
            "resume": "Play",
            "pause": "Pause",
            "stop": "Stop",
            "playpause": "PlayPause",
            "play/pause": "PlayPause",
            "toggle": "PlayPause",
            "next": "Next",
            "skip": "Next",
            "previous": "Previous",
            "prev": "Previous",
            "back": "Previous",
            "last": "Previous",
        }
        method = method_map.get(normalized)
        if not method:
            raise ValueError(f"Unsupported music action '{action}'.")

        players = self._list_mpris_players()
        if not players:
            return {
                "ok": False,
                "appName": "MPRIS2",
                "action": action,
                "summary": "No active MPRIS2 media player was found on D-Bus.",
                "notes": ["Open Spotify, a browser media tab, or another MPRIS2 player first."],
            }

        chosen = players[0]
        if app_hint:
            needle = app_hint.strip().lower()
            for p in players:
                if needle in p.lower():
                    chosen = p
                    break

        res = self._runner(
            [
                "gdbus",
                "call",
                "--session",
                "--dest",
                chosen,
                "--object-path",
                "/org/mpris/MediaPlayer2",
                "--method",
                f"org.mpris.MediaPlayer2.Player.{method}",
            ]
        )
        ok = res.returncode == 0
        player_label = chosen.removeprefix("org.mpris.MediaPlayer2.")
        return {
            "ok": ok,
            "appName": player_label,
            "action": action,
            "summary": f"Sent {method} to {player_label}." if ok else f"MPRIS2 {method} failed: {res.stderr.strip()}",
            "notes": [f"D-Bus destination: {chosen}"],
        }

    def _list_mpris_players(self) -> list[str]:
        res = self._runner(
            [
                "gdbus",
                "call",
                "--session",
                "--dest",
                "org.freedesktop.DBus",
                "--object-path",
                "/org/freedesktop/DBus",
                "--method",
                "org.freedesktop.DBus.ListNames",
            ]
        )
        if res.returncode != 0:
            return []
        return re.findall(r"org\.mpris\.MediaPlayer2\.[A-Za-z0-9_.\-]+", res.stdout)

    # ---- Clipboard (wl-clipboard) ----

    def get_clipboard(self, max_chars: int = 20000) -> tuple[bool, str, str]:
        if not shutil.which("wl-paste"):
            return False, "", "wl-paste is not installed (run: omarchy pkg add wl-clipboard)."
        res = self._runner(["wl-paste", "--no-newline", "--type", "text"], timeout=2.0)
        if res.returncode != 0:
            err = (res.stderr or "").strip()
            if "nothing is copied" in err.lower() or "no selection" in err.lower():
                return True, "", "Clipboard is empty."
            if "not available as requested type" in err.lower():
                types = self._runner(["wl-paste", "--list-types"], timeout=2.0)
                kinds = ", ".join((types.stdout or "").split()[:4]) or "unknown"
                return True, "", f"Clipboard holds non-text content ({kinds})."
            return False, "", f"wl-paste failed: {err}"
        text = res.stdout or ""
        truncated = len(text) > max_chars
        return True, text[:max_chars], f"Read {len(text)} character(s) from the clipboard" + (" (truncated)." if truncated else ".")

    def set_clipboard(self, text: str) -> tuple[bool, str]:
        if not shutil.which("wl-copy"):
            return False, "wl-copy is not installed (run: omarchy pkg add wl-clipboard)."
        res = self._runner(["wl-copy"], input_text=text)
        if res.returncode != 0:
            return False, f"wl-copy failed: {(res.stderr or '').strip()}"
        return True, f"Copied {len(text)} character(s) to the clipboard."

    # ---- Volume (PipeWire wpctl) ----

    def volume_control(self, action: str, amount: int = 5) -> dict[str, Any]:
        if not shutil.which("wpctl"):
            return {"ok": False, "summary": "wpctl (PipeWire) is not installed.", "volume": None, "muted": None}
        sink = "@DEFAULT_AUDIO_SINK@"
        act = (action or "").strip().lower().replace("-", "_").replace(" ", "_")
        step = max(1, min(100, int(amount or 5)))
        if act in ("up", "raise", "increase", "louder"):
            args = ["wpctl", "set-volume", "-l", "1.0", sink, f"{step}%+"]
        elif act in ("down", "lower", "decrease", "quieter"):
            args = ["wpctl", "set-volume", sink, f"{step}%-"]
        elif act in ("set",):
            args = ["wpctl", "set-volume", "-l", "1.0", sink, f"{step}%"]
        elif act in ("mute",):
            args = ["wpctl", "set-mute", sink, "1"]
        elif act in ("unmute",):
            args = ["wpctl", "set-mute", sink, "0"]
        elif act in ("toggle_mute", "toggle"):
            args = ["wpctl", "set-mute", sink, "toggle"]
        elif act in ("get", "status", ""):
            args = None
        else:
            raise ValueError(f"Unsupported volume action '{action}'.")
        if args is not None:
            res = self._runner(args, timeout=2.0)
            if res.returncode != 0:
                return {"ok": False, "summary": f"wpctl failed: {(res.stderr or '').strip()}", "volume": None, "muted": None}
        status = self._runner(["wpctl", "get-volume", sink], timeout=2.0)
        volume: int | None = None
        muted = "MUTED" in (status.stdout or "")
        m = re.search(r"([0-9]*\.?[0-9]+)", status.stdout or "")
        if m:
            volume = int(round(float(m.group(1)) * 100))
        label = f"{volume}%" if volume is not None else "unknown"
        return {
            "ok": True,
            "summary": f"Volume is {label}{' (muted)' if muted else ''}.",
            "volume": volume,
            "muted": muted,
        }
