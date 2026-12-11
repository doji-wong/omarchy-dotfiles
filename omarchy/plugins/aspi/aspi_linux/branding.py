"""Branding, contract constants, and bundled resource paths for Aspi on Linux."""

from __future__ import annotations

import os
from pathlib import Path

APP_NAME = "Aspi"
APP_MAKER = "Bryl Lim"
BUNDLE_IDENTIFIER = "com.bryllim.aspi"
TEMP_DIRECTORY_NAME = "aspi"
CONTRACT_VERSION = "2026-04-20-window-motion-runtime"
STATE_PIPELINE_CONTRACT_VERSION = "state-pipeline.sky-techniques"

PRIMARY_ACCENT_HEX = "#FF6A00"
CURSOR_ACCENT_HEXES = [
    "#FF6A00",
    "#00BFA6",
    "#248BFF",
    "#E34B9A",
    "#FFC400",
    "#20C46B",
]

REPO_ROOT = Path(__file__).resolve().parent.parent
RESOURCES_DIR = REPO_ROOT / "Sources" / "BackgroundComputerUse" / "Resources"
LOGO_PATH = RESOURCES_DIR / "aspi_logo.png"
SOUNDS_DIR = RESOURCES_DIR / "Sounds"


def cursor_accent_hex(serial: int) -> str:
    safe_serial = max(1, int(serial))
    return CURSOR_ACCENT_HEXES[(safe_serial - 1) % len(CURSOR_ACCENT_HEXES)]


def temp_root() -> Path:
    base = os.environ.get("TMPDIR") or "/tmp"
    return Path(base) / TEMP_DIRECTORY_NAME


def runtime_manifest_path() -> Path:
    return temp_root() / "runtime-manifest.json"


def screenshots_dir() -> Path:
    return temp_root() / "screenshots"


def config_dir() -> Path:
    xdg = os.environ.get("XDG_CONFIG_HOME")
    base = Path(xdg) if xdg else Path.home() / ".config"
    return base / "aspi"


def data_dir() -> Path:
    xdg = os.environ.get("XDG_DATA_HOME")
    base = Path(xdg) if xdg else Path.home() / ".local" / "share"
    return base / "aspi"


def tts_runtime_dir() -> Path:
    override = os.environ.get("ASPI_TTS_RUNTIME_DIR")
    if override:
        return Path(override).expanduser()
    return data_dir() / "tts"


def settings_path() -> Path:
    return config_dir() / "settings.json"


# Shipped prompt markdown (defaults) and the per-user override directory.
BUNDLED_PROMPTS_DIR = Path(__file__).resolve().parent / "prompts"


def user_prompts_dir() -> Path:
    return config_dir() / "prompts"


def user_memory_path() -> Path:
    return config_dir() / "USER.md"


def learned_skills_path() -> Path:
    return config_dir() / "learned_skills.json"
