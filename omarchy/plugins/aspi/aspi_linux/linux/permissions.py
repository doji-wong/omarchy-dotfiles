"""Linux / Hyprland / Wayland capability and permission checks for Aspi."""

from __future__ import annotations

import os
import shutil
import subprocess
import time
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

from ..config import detect_coding_agents


def _check_hyprland() -> tuple[bool, str]:
    if not shutil.which("hyprctl"):
        return False, "hyprctl is not installed or not on PATH."
    if not os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
        return False, "HYPRLAND_INSTANCE_SIGNATURE is not set (run inside a Hyprland session)."
    try:
        res = subprocess.run(
            ["hyprctl", "monitors", "-j"],
            capture_output=True,
            text=True,
            timeout=2.0,
            check=False,
        )
        if res.returncode == 0:
            return True, "Hyprland IPC is reachable."
        return False, f"hyprctl exited with {res.returncode}: {res.stderr.strip()}"
    except Exception as exc:
        return False, f"hyprctl check failed: {exc}"


def _check_ydotool() -> tuple[bool, bool, str]:
    """Return (installed, daemon_ready, detail)."""
    if not shutil.which("ydotool"):
        return False, False, "ydotool is not installed (needed for Wayland mouse clicks, scrolls, and drags)."
    # Check common ydotoold socket locations
    uid = os.getuid()
    candidates = [
        os.environ.get("YDOTOOL_SOCKET"),
        f"/run/user/{uid}/.ydotool_socket",
        "/tmp/.ydotool_socket",
    ]
    for sock in candidates:
        if sock and Path(sock).exists():
            return True, True, f"ydotool socket ready at {sock}."
    # Check if ydotoold is running
    try:
        pg = subprocess.run(["pgrep", "-x", "ydotoold"], capture_output=True, timeout=1.0, check=False)
        if pg.returncode == 0:
            return True, True, "ydotoold process is running."
    except Exception:
        pass
    return True, False, "ydotool is installed, but ydotoold is not running."


def _check_atspi() -> tuple[bool, str]:
    try:
        res = subprocess.run(
            [
                "gdbus",
                "call",
                "--session",
                "--dest",
                "org.a11y.Bus",
                "--object-path",
                "/org/a11y/bus",
                "--method",
                "org.freedesktop.DBus.Properties.Get",
                "org.a11y.Status",
                "IsEnabled",
            ],
            capture_output=True,
            text=True,
            timeout=1.5,
            check=False,
        )
        if res.returncode == 0 and "true" in res.stdout.lower():
            return True, "AT-SPI2 accessibility bus is enabled."
        if res.returncode == 0:
            return False, "AT-SPI2 is installed, but org.a11y.Status.IsEnabled is false."
        return False, res.stderr.strip() or "Could not query org.a11y.Bus."
    except Exception as exc:
        return False, f"AT-SPI2 probe failed: {exc}"


def probe_permissions(base_url: str | None = None) -> tuple[dict[str, Any], dict[str, Any]]:
    """Return (permissions_dto, bootstrap_instructions_dto) matching Aspi's contract."""
    started = time.perf_counter()

    hypr_ok, hypr_note = _check_hyprland()
    grim_ok = shutil.which("grim") is not None
    wtype_ok = shutil.which("wtype") is not None
    wl_copy_ok = shutil.which("wl-copy") is not None
    ydotool_installed, ydotool_ready, ydotool_note = _check_ydotool()
    atspi_enabled, atspi_note = _check_atspi()
    uinput_exists = Path("/dev/uinput").exists()
    agents = detect_coding_agents()
    available_agents = [a["id"] for a in agents if a["available"]]

    elapsed_ms = round((time.perf_counter() - started) * 1000.0, 2)
    checked_at = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")

    # Map Linux capabilities into Aspi's core permission fields + rich Linux breakdown
    # accessibility = desktop inspection/control readiness (Hyprland + keyboard; AT-SPI enriches semantic nodes)
    accessibility_granted = hypr_ok and wtype_ok
    screen_recording_granted = hypr_ok and grim_ok

    permissions_dto: dict[str, Any] = {
        "accessibility": {
            "granted": accessibility_granted,
            "promptable": False,
        },
        "screenRecording": {
            "granted": screen_recording_granted,
            "promptable": False,
        },
        "checkedAt": checked_at,
        "checkMs": elapsed_ms,
        "platform": "arch-linux-hyprland",
        "capabilities": {
            "hyprland": {"ok": hypr_ok, "detail": hypr_note},
            "grim": {"ok": grim_ok, "detail": "grim available" if grim_ok else "Install grim for screenshots."},
            "wtype": {"ok": wtype_ok, "detail": "wtype available" if wtype_ok else "Install wtype for Wayland typing."},
            "wlCopy": {"ok": wl_copy_ok, "detail": "wl-copy available" if wl_copy_ok else "Install wl-clipboard."},
            "ydotool": {
                "installed": ydotool_installed,
                "ok": ydotool_ready,
                "uinput": uinput_exists,
                "detail": ydotool_note,
            },
            "atspi": {"ok": atspi_enabled, "detail": atspi_note},
            "codingAgents": agents,
        },
    }

    user_steps: list[str] = []
    agent_steps: list[str] = []

    if not hypr_ok:
        user_steps.append("Start Aspi inside an active Hyprland Wayland session.")
    if not grim_ok:
        user_steps.append("Install screenshot capture: omarchy pkg add grim")
    if not wtype_ok:
        user_steps.append("Install Wayland keyboard injection: omarchy pkg add wtype")
    if not ydotool_installed:
        user_steps.append("For mouse click/scroll/drag on Wayland, run: ./script/setup_linux.sh (installs ydotool).")
    elif not ydotool_ready:
        user_steps.append("Start the ydotoold user daemon: systemctl --user enable --now ydotool (or ydotoold &).")
    if not atspi_enabled:
        user_steps.append(
            "Optional for semantic UI element trees: gsettings set org.gnome.desktop.interface toolkit-accessibility true"
        )
    if not available_agents:
        user_steps.append("Install a coding agent CLI (claude, agy, codex, or opencode) or configure an optional API endpoint in Settings.")

    ready = hypr_ok and grim_ok and wtype_ok
    if ready:
        extras = []
        if not ydotool_ready:
            extras.append("pointer clicks need ydotool/ydotoold")
        if not atspi_enabled:
            extras.append("AT-SPI2 semantic tree disabled (vision + Hyprland active)")
        suffix = f" ({'; '.join(extras)})" if extras else ""
        summary = f"Aspi Linux runtime is ready on Hyprland{suffix}."
        agent_steps.append("Call GET /v1/routes, POST /v1/list_apps, or POST /v1/agent/run to operate this machine.")
        if available_agents:
            agent_steps.append(f"Detected coding agents: {', '.join(available_agents)}.")
        if base_url:
            agent_steps.append(f"Web control fallback is available at {base_url}/control.")
    else:
        summary = "Aspi Linux runtime is missing required Hyprland/Wayland tools."
        agent_steps.append("Pause desktop action calls until the user resolves the missing Linux dependencies.")

    instructions_dto = {
        "ready": ready,
        "summary": summary,
        "agent": agent_steps,
        "user": user_steps,
    }
    return permissions_dto, instructions_dto
