#!/usr/bin/env bash
set -euo pipefail

RUNTIME_DIR="${ASPI_TTS_RUNTIME_DIR:-$HOME/Library/Application Support/Aspi/TTSRuntime}"
SERVER="$RUNTIME_DIR/venv/bin/mlx_audio.server"
LOG_DIR="$RUNTIME_DIR/Logs"
export PATH="$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:${PATH:-}"
export HF_HOME="$RUNTIME_DIR/huggingface"
export HF_HUB_CACHE="$RUNTIME_DIR/huggingface/hub"

if [ ! -x "$SERVER" ]; then
  echo "Aspi local voice runtime is not installed. Run ./script/setup_tts.sh first." >&2
  exit 1
fi

mkdir -p "$LOG_DIR"
exec "$SERVER" --host 127.0.0.1 --port 38288 --log-dir "$LOG_DIR"
