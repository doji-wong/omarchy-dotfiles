#!/usr/bin/env bash
set -euo pipefail

OS_NAME="$(uname -s)"

setup_linux() {
  local INSTALL_KOKORO=0
  local PIPER_VOICE="${ASPI_PIPER_VOICE:-en_US-lessac-medium}"
  for arg in "$@"; do
    case "$arg" in
      --kokoro) INSTALL_KOKORO=1 ;;
      --voice=*) PIPER_VOICE="${arg#--voice=}" ;;
    esac
  done

  local RUNTIME_DIR="${ASPI_TTS_RUNTIME_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/aspi/tts}"
  local VENV_DIR="$RUNTIME_DIR/venv"
  local PIPER_DIR="$RUNTIME_DIR/voices/piper"
  local KOKORO_DIR="$RUNTIME_DIR/voices/kokoro"

  mkdir -p "$RUNTIME_DIR" "$PIPER_DIR"

  echo "==> Setting up Aspi local neural voice runtime (Linux)"
  echo "    Runtime: $RUNTIME_DIR"

  local USE_UV=0
  if command -v uv >/dev/null 2>&1; then
    USE_UV=1
    if [ ! -x "$VENV_DIR/bin/python3" ]; then
      echo "==> Creating Python 3.12 virtualenv via uv..."
      uv venv --python 3.12 "$VENV_DIR"
    fi
  else
    local PY=""
    for cand in "${ASPI_TTS_PYTHON:-}" python3.12 python3.11 python3.10 python3; do
      if [ -n "$cand" ] && command -v "$cand" >/dev/null 2>&1; then
        PY="$(command -v "$cand")"
        break
      fi
    done
    if [ -z "$PY" ]; then
      echo "ERROR: No compatible Python (3.10-3.12) or uv found." >&2
      exit 1
    fi
    if [ ! -x "$VENV_DIR/bin/python3" ]; then
      echo "==> Creating virtualenv with $PY..."
      "$PY" -m venv "$VENV_DIR"
    fi
  fi

  local VENV_PYTHON="$VENV_DIR/bin/python3"
  echo "==> Installing piper-tts..."
  if [ "$USE_UV" -eq 1 ]; then
    uv pip install --python "$VENV_PYTHON" --upgrade piper-tts
  else
    "$VENV_PYTHON" -m pip install --upgrade pip setuptools wheel
    "$VENV_PYTHON" -m pip install --upgrade piper-tts
  fi

  # Download Piper voice ONNX + config if missing
  # Format: en_US-lessac-medium -> en/en_US/lessac/medium/en_US-lessac-medium.onnx
  local ONNX_PATH="$PIPER_DIR/${PIPER_VOICE}.onnx"
  local JSON_PATH="$PIPER_DIR/${PIPER_VOICE}.onnx.json"
  if [ ! -f "$ONNX_PATH" ] || [ ! -f "$JSON_PATH" ]; then
    local LOCALE="${PIPER_VOICE%%-*}"
    local LANG="${LOCALE%%_*}"
    local REST="${PIPER_VOICE#*-}"
    local SPEAKER="${REST%-*}"
    local QUALITY="${REST##*-}"
    local BASE_URL="https://huggingface.co/rhasspy/piper-voices/resolve/main/${LANG}/${LOCALE}/${SPEAKER}/${QUALITY}/${PIPER_VOICE}"
    echo "==> Downloading Piper voice '${PIPER_VOICE}'..."
    curl -fL --progress-bar "${BASE_URL}.onnx" -o "${ONNX_PATH}.tmp" && mv "${ONNX_PATH}.tmp" "$ONNX_PATH"
    curl -fL --progress-bar "${BASE_URL}.onnx.json" -o "${JSON_PATH}.tmp" && mv "${JSON_PATH}.tmp" "$JSON_PATH"
  else
    echo "  [OK] Piper voice already present: $ONNX_PATH"
  fi

  if [ "$INSTALL_KOKORO" -eq 1 ]; then
    mkdir -p "$KOKORO_DIR"
    echo "==> Installing kokoro-onnx + soundfile..."
    if [ "$USE_UV" -eq 1 ]; then
      uv pip install --python "$VENV_PYTHON" --upgrade kokoro-onnx soundfile
    else
      "$VENV_PYTHON" -m pip install --upgrade kokoro-onnx soundfile
    fi
    local K_MODEL="$KOKORO_DIR/kokoro-v1.0.onnx"
    local K_VOICES="$KOKORO_DIR/voices-v1.0.bin"
    if [ ! -f "$K_MODEL" ]; then
      echo "==> Downloading Kokoro v1.0 ONNX model (~310 MB)..."
      curl -fL --progress-bar "https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files-v1.0/kokoro-v1.0.onnx" -o "${K_MODEL}.tmp" && mv "${K_MODEL}.tmp" "$K_MODEL"
    fi
    if [ ! -f "$K_VOICES" ]; then
      echo "==> Downloading Kokoro v1.0 voices..."
      curl -fL --progress-bar "https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files-v1.0/voices-v1.0.bin" -o "${K_VOICES}.tmp" && mv "${K_VOICES}.tmp" "$K_VOICES"
    fi
  fi

  echo "==> Verifying Piper voice load..."
  "$VENV_PYTHON" - "$ONNX_PATH" <<'PY'
import sys
from piper import PiperVoice
v = PiperVoice.load(sys.argv[1])
print(f"  [OK] Loaded Piper voice ({v.config.sample_rate} Hz)")
PY

  echo
  echo "Aspi Linux local voice runtime is ready!"
  echo "  - Primary engine: Piper ($PIPER_VOICE)"
  if [ "$INSTALL_KOKORO" -eq 1 ]; then
    echo "  - Optional engine: Kokoro ONNX (installed)"
  else
    echo "  - Optional Kokoro engine: re-run with './script/setup_tts.sh --kokoro'"
  fi
  if command -v espeak-ng >/dev/null 2>&1; then
    echo "  - Fallback engine: espeak-ng (installed)"
  else
    echo "  - Fallback engine: espeak-ng (not installed; optional: sudo pacman -S espeak-ng)"
  fi
}

if [ "$OS_NAME" = "Linux" ]; then
  setup_linux "$@"
  exit 0
fi

# ---- macOS (Apple Silicon MLX-Audio / Kokoro) ----
MODEL_ID="${ASPI_TTS_MODEL_ID:-mlx-community/Kokoro-82M-4bit}"
VOICE="${ASPI_TTS_VOICE:-am_michael}"
RUNTIME_DIR="${ASPI_TTS_RUNTIME_DIR:-$HOME/Library/Application Support/Aspi/TTSRuntime}"
VENV_DIR="$RUNTIME_DIR/venv"

python_version_tuple() {
  "$1" - <<'PY'
import sys
print(f"{sys.version_info.major}.{sys.version_info.minor}.{sys.version_info.micro}")
PY
}

python_is_compatible() {
  "$1" - <<'PY'
import sys
sys.exit(0 if sys.version_info >= (3, 10) else 1)
PY
}

first_compatible_python() {
  if [ -n "${ASPI_TTS_PYTHON:-}" ] && [ -x "$ASPI_TTS_PYTHON" ] && python_is_compatible "$ASPI_TTS_PYTHON"; then
    printf '%s\n' "$ASPI_TTS_PYTHON"
    return 0
  fi

  while IFS= read -r candidate; do
    if [ -x "$candidate" ] && python_is_compatible "$candidate"; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done < <(find "$HOME/Library/Application Support/Aspi/MLXRuntime/Python" -path '*/bin/python3' -type f 2>/dev/null | sort -r)

  for candidate in \
    /opt/homebrew/bin/python3.12 \
    /usr/local/bin/python3.12 \
    /Library/Frameworks/Python.framework/Versions/3.12/bin/python3 \
    /opt/homebrew/bin/python3 \
    /usr/local/bin/python3 \
    /usr/bin/python3 \
    "$(command -v python3 2>/dev/null || true)"; do
    if [ -n "$candidate" ] && [ -x "$candidate" ] && python_is_compatible "$candidate"; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done

  return 1
}

mkdir -p "$RUNTIME_DIR"
PYTHON="$(first_compatible_python)"
echo "Using Python $("$PYTHON" --version 2>&1) at $PYTHON"

if ! command -v espeak-ng >/dev/null 2>&1; then
  if command -v brew >/dev/null 2>&1; then
    echo "Installing espeak-ng for Kokoro fallback phonemes..."
    brew install espeak-ng
  else
    echo "espeak-ng is not installed. Kokoro can skip unfamiliar words without it." >&2
    echo "Install espeak-ng with Homebrew for best quality: brew install espeak-ng" >&2
  fi
fi

if [ ! -x "$VENV_DIR/bin/python3" ]; then
  "$PYTHON" -m venv "$VENV_DIR"
fi

VENV_PYTHON="$VENV_DIR/bin/python3"
echo "Runtime: $RUNTIME_DIR"
echo "Venv Python: $(python_version_tuple "$VENV_PYTHON")"

"$VENV_PYTHON" -m pip install --upgrade pip setuptools wheel
"$VENV_PYTHON" -m pip install --upgrade \
  "mlx-audio[server,tts]" \
  misaki \
  num2words \
  "spacy==3.8.13" \
  "phonemizer==3.3.0"
"$VENV_PYTHON" -m pip install --upgrade \
  "https://github.com/explosion/spacy-models/releases/download/en_core_web_sm-3.8.0/en_core_web_sm-3.8.0-py3-none-any.whl"

if [ ! -x "$VENV_DIR/bin/mlx_audio.server" ]; then
  "$VENV_PYTHON" - <<'PY'
import importlib.util, sys
sys.exit(0 if importlib.util.find_spec("mlx_audio.server") else 1)
PY
fi

echo
echo "Local Aspi voice runtime is installed."
echo "Model: $MODEL_ID"
echo "Voice: $VOICE"
echo "Aspi will auto-start the local speech server when it needs to speak."
echo
echo "Manual server command:"
printf '  %q --host 127.0.0.1 --port 38288 --log-dir %q\n' "$VENV_DIR/bin/mlx_audio.server" "$RUNTIME_DIR/Logs"
