"""Hyprland IPC window discovery, focus, motion, cursor position, and .desktop app launcher."""

from __future__ import annotations

import configparser
import json
import os
import re
import shutil
import subprocess
import time
from dataclasses import dataclass
from pathlib import Path
from typing import Any

from ..branding import CONTRACT_VERSION

APP_ALIASES: dict[str, list[str]] = {
    "browser": ["microsoft-edge", "chromium", "google-chrome", "firefox", "brave-browser", "zen"],
    "edge": ["microsoft-edge", "microsoft-edge-stable"],
    "chrome": ["google-chrome", "chromium", "microsoft-edge"],
    "google chrome": ["google-chrome", "chromium"],
    "safari": ["microsoft-edge", "chromium", "firefox"],
    "firefox": ["firefox", "org.mozilla.firefox"],
    "terminal": ["foot", "kitty", "alacritty", "com.mitchellh.ghostty", "ghostty", "wezterm"],
    "foot": ["foot"],
    "kitty": ["kitty"],
    "alacritty": ["alacritty"],
    "ghostty": ["com.mitchellh.ghostty", "ghostty"],
    "code": ["code", "code-oss", "visual-studio-code", "com.t3tools.T3Code"],
    "vscode": ["code", "code-oss", "visual-studio-code"],
    "visual studio code": ["code", "code-oss", "visual-studio-code"],
    "finder": ["flea", "org.gnome.Nautilus", "nautilus", "thunar", "dolphin"],
    "files": ["flea", "org.gnome.Nautilus", "nautilus", "thunar"],
    "spotify": ["spotify", "Spotify"],
    "music": ["spotify", "Spotify", "youtube-music"],
    "obsidian": ["obsidian"],
}


def _normalize(text: str) -> str:
    cleaned = re.sub(r"[^a-zA-Z0-9\s\+\.\-_]+", " ", text.lower())
    return re.sub(r"\s+", " ", cleaned).strip()


def _pretty_app_name(window_class: str) -> str:
    low = window_class.lower()
    mapping = {
        "microsoft-edge": "Microsoft Edge",
        "google-chrome": "Google Chrome",
        "chromium": "Chromium",
        "firefox": "Firefox",
        "foot": "Foot",
        "kitty": "Kitty",
        "alacritty": "Alacritty",
        "com.mitchellh.ghostty": "Ghostty",
        "code": "VS Code",
        "code-oss": "VS Code",
        "com.t3tools.t3code": "T3Code",
        "spotify": "Spotify",
        "obsidian": "Obsidian",
        "orca": "Orca",
        "flea": "Flea",
    }
    if low in mapping:
        return mapping[low]
    base = window_class.split(".")[-1] if "." in window_class else window_class
    return " ".join(part.capitalize() for part in re.split(r"[-_\s]+", base) if part) or window_class


@dataclass
class DesktopEntry:
    desktop_id: str
    name: str
    exec_cmd: str
    wm_class: str
    path: Path


class HyprlandBackend:
    """Interfaces with Hyprland via `hyprctl` and XDG `.desktop` entries."""

    def __init__(self, runner=None) -> None:
        self._runner = runner or self._default_runner
        self._use_cache = runner is None
        self._desktop_cache: list[DesktopEntry] = []
        self._desktop_cache_ts: float = 0.0
        self._lua_dispatch_supported: bool | None = None
        self._clients_cache: list[dict[str, Any]] | None = None
        self._clients_cache_ts: float = 0.0
        self._active_cache: dict[str, Any] | None = None
        self._active_cache_ts: float = 0.0

    def _invalidate_window_cache(self) -> None:
        self._clients_cache = None
        self._clients_cache_ts = 0.0
        self._active_cache = None
        self._active_cache_ts = 0.0

    @staticmethod
    def _default_runner(args: list[str], timeout: float = 2.5) -> subprocess.CompletedProcess:
        return subprocess.run(args, capture_output=True, text=True, timeout=timeout, check=False)

    def _hyprctl_json(self, *args: str) -> Any:
        res = self._runner(["hyprctl", *args, "-j"])
        if res.returncode != 0:
            raise RuntimeError(f"hyprctl {' '.join(args)} failed: {res.stderr.strip() or res.stdout.strip()}")
        text = res.stdout.strip()
        if not text:
            return []
        return json.loads(text)

    def _hyprctl_dispatch(self, *args: str) -> str:
        res = self._runner(["hyprctl", "dispatch", *args])
        if res.returncode != 0:
            raise RuntimeError(f"hyprctl dispatch {' '.join(args)} failed: {res.stderr.strip() or res.stdout.strip()}")
        return res.stdout.strip()

    def _hyprctl_dispatch_dual(self, lua_expr: str, *legacy_args: str) -> str:
        """Issue Hyprland 0.56+ Lua dispatcher first, caching capability to avoid wasted retries."""
        self._invalidate_window_cache()
        if self._lua_dispatch_supported is False and legacy_args:
            legacy = self._runner(["hyprctl", "dispatch", *legacy_args])
            if legacy.returncode == 0:
                return legacy.stdout.strip()
            raise RuntimeError(f"hyprctl dispatch failed: {legacy.stderr.strip() or legacy.stdout.strip()}")

        res = self._runner(["hyprctl", "dispatch", lua_expr])
        if res.returncode == 0:
            self._lua_dispatch_supported = True
            return res.stdout.strip()
        if legacy_args:
            legacy = self._runner(["hyprctl", "dispatch", *legacy_args])
            if legacy.returncode == 0:
                self._lua_dispatch_supported = False
                return legacy.stdout.strip()
            raise RuntimeError(
                f"hyprctl dispatch failed (lua: {res.stderr.strip() or res.stdout.strip()}; "
                f"legacy: {legacy.stderr.strip() or legacy.stdout.strip()})"
            )
        raise RuntimeError(f"hyprctl dispatch failed: {res.stderr.strip() or res.stdout.strip()}")

    @staticmethod
    def _lua_escape(value: str) -> str:
        return value.replace("\\", "\\\\").replace('"', '\\"')

    def monitors(self) -> list[dict[str, Any]]:
        data = self._hyprctl_json("monitors")
        return data if isinstance(data, list) else []

    def cursor_position(self) -> dict[str, float]:
        try:
            data = self._hyprctl_json("cursorpos")
            if isinstance(data, dict) and "x" in data and "y" in data:
                return {"x": float(data["x"]), "y": float(data["y"])}
        except Exception:
            pass
        return {"x": 0.0, "y": 0.0}

    def raw_clients(self) -> list[dict[str, Any]]:
        now = time.monotonic()
        if self._use_cache and self._clients_cache is not None and (now - self._clients_cache_ts) < 0.075:
            return list(self._clients_cache)
        data = self._hyprctl_json("clients")
        clients = [c for c in data if isinstance(c, dict)] if isinstance(data, list) else []
        if self._use_cache:
            self._clients_cache = clients
            self._clients_cache_ts = now
        return list(clients)

    def active_window(self) -> dict[str, Any] | None:
        now = time.monotonic()
        if self._use_cache and self._active_cache_ts > 0.0 and (now - self._active_cache_ts) < 0.075:
            return dict(self._active_cache) if self._active_cache is not None else None
        try:
            data = self._hyprctl_json("activewindow")
            active = data if (isinstance(data, dict) and data.get("address")) else None
        except Exception:
            active = None
        if self._use_cache:
            self._active_cache = active
            self._active_cache_ts = now
        return dict(active) if active is not None else None

    @staticmethod
    def make_window_id(client: dict[str, Any]) -> str:
        cls = (client.get("class") or client.get("initialClass") or "window").strip() or "window"
        pid = int(client.get("pid") or 0)
        stable = client.get("stableId") or client.get("address") or "0"
        return f"hypr:{cls}:{pid}:{stable}"

    @staticmethod
    def window_number(client: dict[str, Any]) -> int:
        addr = str(client.get("address") or "0x0")
        try:
            return int(addr, 16) & 0x7FFFFFFF
        except ValueError:
            return abs(hash(addr)) & 0x7FFFFFFF

    def client_to_window_dto(self, client: dict[str, Any], active_address: str | None = None) -> dict[str, Any]:
        at = client.get("at") or [0, 0]
        size = client.get("size") or [0, 0]
        address = str(client.get("address") or "")
        cls = str(client.get("class") or client.get("initialClass") or "unknown")
        is_focused = bool(active_address and address == active_address)
        mapped = bool(client.get("mapped", True))
        hidden = bool(client.get("hidden", False))
        visible = bool(client.get("visible", mapped and not hidden))
        workspace = client.get("workspace") or {}
        return {
            "windowID": self.make_window_id(client),
            "address": address,
            "title": str(client.get("title") or client.get("initialTitle") or cls),
            "bundleID": cls,
            "pid": int(client.get("pid") or 0),
            "launchDate": None,
            "role": "window",
            "subrole": "floating" if client.get("floating") else "tiled",
            "windowNumber": self.window_number(client),
            "frameAppKit": {
                "x": float(at[0]),
                "y": float(at[1]),
                "width": float(size[0]),
                "height": float(size[1]),
            },
            "workspace": workspace.get("name") or str(workspace.get("id") or ""),
            "monitor": client.get("monitor"),
            "floating": bool(client.get("floating", False)),
            "fullscreen": bool(client.get("fullscreen", 0)),
            "isFocused": is_focused,
            "isMain": is_focused,
            "isMinimized": hidden,
            "isOnScreen": visible and not hidden,
        }

    def list_apps(self) -> dict[str, Any]:
        clients = self.raw_clients()
        active = self.active_window()
        active_addr = str(active.get("address")) if active else None

        grouped: dict[str, dict[str, Any]] = {}
        for client in clients:
            cls = str(client.get("class") or client.get("initialClass") or "").strip()
            if not cls:
                continue
            key = cls.lower()
            is_active = bool(active_addr and str(client.get("address")) == active_addr)
            visible = bool(client.get("visible", client.get("mapped", True))) and not bool(client.get("hidden", False))
            if key not in grouped:
                grouped[key] = {
                    "name": _pretty_app_name(cls),
                    "bundleID": cls,
                    "pid": int(client.get("pid") or 0),
                    "launchDate": None,
                    "activationPolicy": "regular",
                    "isActive": is_active,
                    "isHidden": not visible,
                    "isFrontmost": is_active,
                    "onscreenWindowCount": 1 if visible else 0,
                }
            else:
                entry = grouped[key]
                entry["isActive"] = entry["isActive"] or is_active
                entry["isFrontmost"] = entry["isFrontmost"] or is_active
                if visible:
                    entry["isHidden"] = False
                    entry["onscreenWindowCount"] += 1

        running_apps = sorted(
            grouped.values(),
            key=lambda a: (not a["isFrontmost"], -a["onscreenWindowCount"], a["name"].lower()),
        )
        frontmost = next((a for a in running_apps if a["isFrontmost"]), running_apps[0] if running_apps else None)
        return {
            "contractVersion": CONTRACT_VERSION,
            "frontmostApp": frontmost,
            "runningApps": running_apps,
            "notes": [f"Discovered {len(running_apps)} running Hyprland application(s) across {len(clients)} window(s)."],
        }

    def _matches_app_query(self, client: dict[str, Any], query: str) -> int:
        """Return match score (higher is better, 0 means no match)."""
        q = _normalize(query)
        if not q:
            return 1
        cls = str(client.get("class") or "")
        init_cls = str(client.get("initialClass") or "")
        title = str(client.get("title") or "")
        pretty = _pretty_app_name(cls)
        n_cls = _normalize(cls)
        n_init = _normalize(init_cls)
        n_pretty = _normalize(pretty)
        n_title = _normalize(title)

        aliases = [_normalize(a) for a in APP_ALIASES.get(q, [])]
        if q in (n_cls, n_init, n_pretty):
            return 100
        if any(a in (n_cls, n_init) for a in aliases):
            return 90
        if q in n_cls or q in n_pretty:
            return 75
        if any(a in n_cls or n_cls in a for a in aliases if a):
            return 70
        if q in n_title:
            return 50
        return 0

    def list_windows(self, app_query: str = "") -> dict[str, Any]:
        clients = self.raw_clients()
        active = self.active_window()
        active_addr = str(active.get("address")) if active else None

        scored: list[tuple[int, dict[str, Any]]] = []
        for c in clients:
            score = self._matches_app_query(c, app_query)
            if score > 0:
                scored.append((score, c))

        scored.sort(
            key=lambda item: (
                -item[0],
                str(item[1].get("address")) != active_addr,
                not bool(item[1].get("visible", True)),
                int(item[1].get("focusHistoryID", 9999)),
            )
        )
        matched_clients = [c for _, c in scored]
        windows = [self.client_to_window_dto(c, active_addr) for c in matched_clients]

        if windows:
            first = windows[0]
            app_ref = {
                "name": _pretty_app_name(first["bundleID"]),
                "bundleID": first["bundleID"],
                "pid": first["pid"],
                "launchDate": None,
            }
        else:
            app_ref = {
                "name": app_query or "All Windows",
                "bundleID": app_query or "*",
                "pid": 0,
                "launchDate": None,
            }

        return {
            "contractVersion": CONTRACT_VERSION,
            "app": app_ref,
            "windows": windows,
            "notes": [f"Matched {len(windows)} Hyprland window(s) for query '{app_query}'."],
        }

    def resolve_window(self, window_ref: str) -> dict[str, Any]:
        """Resolve a window by windowID, Hyprland address, app class, or title substring."""
        ref = (window_ref or "").strip()
        clients = self.raw_clients()
        active = self.active_window()
        active_addr = str(active.get("address")) if active else None

        if not ref:
            if active:
                return self._to_resolved(active, active_addr, "active_window")
            if clients:
                return self._to_resolved(clients[0], active_addr, "first_client")
            raise KeyError("No Hyprland windows are currently open.")

        for c in clients:
            if self.make_window_id(c) == ref:
                return self._to_resolved(c, active_addr, "exact_window_id")
        for c in clients:
            if str(c.get("address") or "") == ref:
                return self._to_resolved(c, active_addr, "exact_address")

        # Fallback: treat ref as app/title query
        best_score = 0
        best_client: dict[str, Any] | None = None
        for c in clients:
            score = self._matches_app_query(c, ref)
            if score > best_score:
                best_score = score
                best_client = c
        if best_client is not None:
            return self._to_resolved(best_client, active_addr, "query_match")

        raise KeyError(f"Could not resolve window '{window_ref}'.")

    def _to_resolved(self, client: dict[str, Any], active_addr: str | None, strategy: str) -> dict[str, Any]:
        dto = self.client_to_window_dto(client, active_addr)
        return {
            "windowID": dto["windowID"],
            "address": dto["address"],
            "title": dto["title"],
            "bundleID": dto["bundleID"],
            "pid": dto["pid"],
            "launchDate": None,
            "windowNumber": dto["windowNumber"],
            "frameAppKit": dto["frameAppKit"],
            "workspace": dto["workspace"],
            "floating": dto["floating"],
            "isFocused": dto["isFocused"],
            "isOnScreen": dto["isOnScreen"],
            "resolutionStrategy": strategy,
        }

    def focus_window(self, window_ref: str) -> dict[str, Any]:
        resolved = self.resolve_window(window_ref)
        if resolved.get("isFocused"):
            # Already focused: skip the dispatch + settle sleep + second resolve (saves ~70ms per action).
            return resolved
        addr = resolved["address"]
        win = f"address:{addr}"
        self._hyprctl_dispatch_dual(
            f'hl.dsp.focus({{ window = "{self._lua_escape(win)}" }})',
            "focuswindow",
            win,
        )
        time.sleep(0.06)
        return self.resolve_window(resolved["windowID"])

    def move_window(self, window_ref: str, x: float, y: float) -> dict[str, Any]:
        resolved = self.resolve_window(window_ref)
        addr = resolved["address"]
        win = f"address:{addr}"
        if not resolved.get("floating"):
            self._hyprctl_dispatch_dual(
                f'hl.dsp.window.float({{ window = "{self._lua_escape(win)}", action = "toggle" }})',
                "togglefloating",
                win,
            )
            time.sleep(0.05)
        ix, iy = int(round(x)), int(round(y))
        self._hyprctl_dispatch_dual(
            f'hl.dsp.window.move({{ window = "{self._lua_escape(win)}", x = {ix}, y = {iy} }})',
            "movewindowpixel",
            f"exact {ix} {iy},{win}",
        )
        time.sleep(0.05)
        return self.resolve_window(resolved["windowID"])

    def resize_window(self, window_ref: str, width: float, height: float) -> dict[str, Any]:
        resolved = self.resolve_window(window_ref)
        addr = resolved["address"]
        win = f"address:{addr}"
        if not resolved.get("floating"):
            self._hyprctl_dispatch_dual(
                f'hl.dsp.window.float({{ window = "{self._lua_escape(win)}", action = "toggle" }})',
                "togglefloating",
                win,
            )
            time.sleep(0.05)
        w = max(120, int(round(width)))
        h = max(80, int(round(height)))
        self._hyprctl_dispatch_dual(
            f'hl.dsp.window.resize({{ window = "{self._lua_escape(win)}", x = {w}, y = {h} }})',
            "resizewindowpixel",
            f"exact {w} {h},{win}",
        )
        time.sleep(0.05)
        return self.resolve_window(resolved["windowID"])

    def set_window_frame(self, window_ref: str, x: float, y: float, width: float, height: float) -> dict[str, Any]:
        resolved = self.resolve_window(window_ref)
        addr = resolved["address"]
        win = f"address:{addr}"
        if not resolved.get("floating"):
            self._hyprctl_dispatch_dual(
                f'hl.dsp.window.float({{ window = "{self._lua_escape(win)}", action = "toggle" }})',
                "togglefloating",
                win,
            )
            time.sleep(0.05)
        w = max(120, int(round(width)))
        h = max(80, int(round(height)))
        ix, iy = int(round(x)), int(round(y))
        self._hyprctl_dispatch_dual(
            f'hl.dsp.window.resize({{ window = "{self._lua_escape(win)}", x = {w}, y = {h} }})',
            "resizewindowpixel",
            f"exact {w} {h},{win}",
        )
        self._hyprctl_dispatch_dual(
            f'hl.dsp.window.move({{ window = "{self._lua_escape(win)}", x = {ix}, y = {iy} }})',
            "movewindowpixel",
            f"exact {ix} {iy},{win}",
        )
        time.sleep(0.06)
        return self.resolve_window(resolved["windowID"])

    def close_window(self, window_ref: str) -> dict[str, Any]:
        resolved = self.resolve_window(window_ref)
        win = f"address:{resolved['address']}"
        self._hyprctl_dispatch_dual(
            f'hl.dsp.window.close({{ window = "{self._lua_escape(win)}" }})',
            "closewindow",
            win,
        )
        return resolved

    def toggle_fullscreen(self, window_ref: str, mode: str = "maximized") -> dict[str, Any]:
        resolved = self.focus_window(window_ref)
        win = f"address:{resolved['address']}"
        lua_mode = "fullscreen" if mode == "fullscreen" else "maximized"
        self._hyprctl_dispatch_dual(
            f'hl.dsp.window.fullscreen({{ mode = "{lua_mode}", action = "toggle", window = "{self._lua_escape(win)}" }})',
            "fullscreen",
            "0" if lua_mode == "fullscreen" else "1",
        )
        time.sleep(0.05)
        return self.resolve_window(resolved["windowID"])

    def focus_workspace(self, workspace: str) -> str:
        ws = self._lua_escape(str(workspace).strip())
        if not ws:
            raise ValueError("Missing required argument: workspace")
        return self._hyprctl_dispatch_dual(f'hl.dsp.focus({{ workspace = "{ws}" }})', "workspace", ws)

    def move_window_to_workspace(self, window_ref: str, workspace: str, follow: bool = False) -> dict[str, Any]:
        resolved = self.resolve_window(window_ref)
        ws = self._lua_escape(str(workspace).strip())
        if not ws:
            raise ValueError("Missing required argument: workspace")
        win = f"address:{resolved['address']}"
        self._hyprctl_dispatch_dual(
            f'hl.dsp.window.move({{ workspace = "{ws}", follow = {"true" if follow else "false"}, window = "{self._lua_escape(win)}" }})',
            "movetoworkspace" if follow else "movetoworkspacesilent",
            f"{ws},{win}",
        )
        time.sleep(0.05)
        return self.resolve_window(resolved["windowID"])

    def move_cursor(self, x: float, y: float) -> bool:
        """Warp the real pointer to global logical coordinates (exact on multi-monitor layouts)."""
        ix, iy = int(round(x)), int(round(y))
        try:
            self._hyprctl_dispatch_dual(f"hl.dsp.cursor.move({{ x = {ix}, y = {iy} }})", "movecursor", f"{ix} {iy}")
            return True
        except Exception:
            return False

    def launch_command(self, cmd: str) -> None:
        try:
            self._hyprctl_dispatch_dual(f'hl.dsp.exec("{self._lua_escape(cmd)}")', "exec", cmd)
        except Exception:
            subprocess.Popen(
                ["bash", "-lc", cmd],
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                start_new_session=True,
            )

    def _scan_desktop_entries(self) -> list[DesktopEntry]:
        now = time.time()
        if self._desktop_cache and (now - self._desktop_cache_ts) < 60.0:
            return self._desktop_cache

        dirs = [
            Path.home() / ".local/share/applications",
            Path("/usr/local/share/applications"),
            Path("/usr/share/applications"),
        ]
        entries: list[DesktopEntry] = []
        seen: set[str] = set()
        for root in dirs:
            if not root.exists():
                continue
            for path in sorted(root.glob("*.desktop")):
                desktop_id = path.name
                if desktop_id in seen:
                    continue
                parser = configparser.ConfigParser(interpolation=None, strict=False)
                try:
                    parser.read(path, encoding="utf-8")
                except Exception:
                    continue
                if "Desktop Entry" not in parser:
                    continue
                sec = parser["Desktop Entry"]
                if sec.get("NoDisplay", "").lower() == "true" or sec.get("Hidden", "").lower() == "true":
                    continue
                name = sec.get("Name", "").strip()
                exec_cmd = sec.get("Exec", "").strip()
                wm_class = sec.get("StartupWMClass", "").strip()
                if not name or not exec_cmd:
                    continue
                seen.add(desktop_id)
                entries.append(
                    DesktopEntry(
                        desktop_id=desktop_id,
                        name=name,
                        exec_cmd=exec_cmd,
                        wm_class=wm_class,
                        path=path,
                    )
                )
        self._desktop_cache = entries
        self._desktop_cache_ts = now
        return entries

    def _find_desktop_entry(self, query: str) -> DesktopEntry | None:
        q = _normalize(query)
        if not q:
            return None
        aliases = [_normalize(a) for a in APP_ALIASES.get(q, [])]
        candidates = [q, *aliases]
        entries = self._scan_desktop_entries()

        best: tuple[int, DesktopEntry] | None = None
        for entry in entries:
            n_name = _normalize(entry.name)
            n_id = _normalize(entry.desktop_id.removesuffix(".desktop"))
            n_wm = _normalize(entry.wm_class)
            score = 0
            for idx, cand in enumerate(candidates):
                weight = 100 if idx == 0 else 85
                if cand in (n_name, n_id, n_wm):
                    score = max(score, weight)
                elif cand and (cand in n_name or cand in n_id or (n_wm and cand in n_wm)):
                    score = max(score, weight - 20)
            if score > 0 and (best is None or score > best[0]):
                best = (score, entry)
        return best[1] if best else None

    def open_or_activate(self, query: str) -> dict[str, Any]:
        trimmed = (query or "").strip()
        if not trimmed:
            raise ValueError("Missing required argument: app")

        notes: list[str] = []
        # 1. Check if already running in Hyprland
        existing = self.list_windows(trimmed)["windows"]
        if existing:
            target = existing[0]
            self.focus_window(target["windowID"])
            notes.append(f"Focused running Hyprland window '{target['title']}' ({target['bundleID']}).")
            return {
                "contractVersion": CONTRACT_VERSION,
                "ok": True,
                "query": trimmed,
                "appName": _pretty_app_name(target["bundleID"]),
                "bundleID": target["bundleID"],
                "launched": False,
                "activated": True,
                "windows": self.list_windows(target["bundleID"])["windows"],
                "notes": notes,
            }

        # 2. Check .desktop entries
        entry = self._find_desktop_entry(trimmed)
        launched = False
        app_name = trimmed
        bundle_id: str | None = None

        if entry is not None:
            app_name = entry.name
            bundle_id = entry.wm_class or entry.desktop_id.removesuffix(".desktop")
            if shutil.which("gtk-launch"):
                self.launch_command(f"gtk-launch {entry.desktop_id}")
            else:
                cmd = re.sub(r"\s+%[fFuUdDnNickvm]", "", entry.exec_cmd).strip()
                self.launch_command(cmd)
            launched = True
            notes.append(f"Launched '{entry.name}' ({entry.desktop_id}).")
        else:
            # 3. Direct executable check (e.g. 'foot', 'firefox', 'code')
            candidates = [trimmed.lower(), *APP_ALIASES.get(_normalize(trimmed), [])]
            exe = next((c for c in candidates if shutil.which(c)), None)
            if exe:
                self.launch_command(exe)
                launched = True
                app_name = _pretty_app_name(exe)
                bundle_id = exe
                notes.append(f"Launched executable '{exe}' via Hyprland.")
            else:
                raise ValueError(f"No running window or installed Linux application matched '{trimmed}'.")

        # Wait briefly for window to appear
        windows: list[dict[str, Any]] = []
        for _ in range(12):
            time.sleep(0.15)
            windows = self.list_windows(bundle_id or trimmed)["windows"]
            if windows:
                break

        activated = False
        if windows:
            self.focus_window(windows[0]["windowID"])
            activated = True
            bundle_id = windows[0]["bundleID"]

        return {
            "contractVersion": CONTRACT_VERSION,
            "ok": launched or activated,
            "query": trimmed,
            "appName": app_name,
            "bundleID": bundle_id,
            "launched": launched,
            "activated": activated,
            "windows": windows,
            "notes": notes,
        }
