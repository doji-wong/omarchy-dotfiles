#!/usr/bin/env python3
"""Speak a completion phrase with a locally installed Piper voice."""

import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile


PROFILES = {
    "codex": ("en_US-ryan-medium", "1.10"),
    "claude": ("en_US-lessac-medium", "1.10"),
    "gemini": ("en_US-lessac-medium", "1.02"),
    "t3": ("en_US-ryan-medium", "1.02"),
}


def speak(agent, phrase):
    voice, pace = PROFILES[agent]
    piper = shutil.which("piper-tts") or shutil.which("piper")
    if not piper:
        piper = Path.home() / ".local/bin/piper-tts"
    player = shutil.which("pw-play")
    data_dir = os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share"
    model = Path(data_dir) / "touchbar-antigravity/voices" / f"{voice}.onnx"
    config = model.with_suffix(".onnx.json")
    if not player or not os.access(piper, os.X_OK) or not model.is_file() or not config.is_file():
        return False

    with tempfile.TemporaryDirectory(prefix="touchbar-speech-") as directory:
        output = Path(directory) / "phrase.wav"
        subprocess.run(
            [piper, "--model", model, "--config", config, "--output-file", output,
             "--length-scale", pace, "--sentence-silence", "0.16", "--volume", "0.8"],
            input=phrase + "\n", text=True, encoding="utf-8", check=True, timeout=15,
        )
        subprocess.run([player, output], check=True, timeout=60)
    return True


if __name__ == "__main__":
    if len(sys.argv) != 3 or sys.argv[1] not in PROFILES or not 0 < len(sys.argv[2]) <= 120:
        sys.exit(2)
    try:
        sys.exit(0 if speak(sys.argv[1], sys.argv[2]) else 3)
    except (OSError, subprocess.SubprocessError) as error:
        sys.exit(f"Piper playback failed: {error}")
