#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP_ROOT="${TMPDIR:-/tmp}"
TMP_ROOT="${TMP_ROOT%/}"
MANIFEST_PATH="$TMP_ROOT/aspi/runtime-manifest.json"
LOG_PATH="$TMP_ROOT/aspi/aspi-daemon.log"

rm -f "$MANIFEST_PATH"

if [ "$(uname -s)" = "Linux" ]; then
  mkdir -p "$TMP_ROOT/aspi"
  pkill -f "[p]ython3 -m aspi_linux" >/dev/null 2>&1 || true
  sleep 0.15
  (
    cd "$ROOT_DIR"
    setsid -f python3 -m aspi_linux </dev/null >"$LOG_PATH" 2>&1
  )
else
  "$ROOT_DIR/script/build_and_run.sh" run
fi

for _ in $(seq 1 80); do
  if [ -f "$MANIFEST_PATH" ]; then
    BASE_URL="$(python3 - "$MANIFEST_PATH" <<'PY'
import json, sys
try:
    print(json.load(open(sys.argv[1]))["baseURL"])
except Exception:
    sys.exit(1)
PY
)"
    if [ -n "$BASE_URL" ] && curl -fsS "$BASE_URL/health" >/dev/null 2>&1; then
      break
    fi
  fi
  sleep 0.25
done

if [ ! -f "$MANIFEST_PATH" ]; then
  echo "Runtime manifest was not created at $MANIFEST_PATH" >&2
  exit 1
fi

BASE_URL="$(python3 - "$MANIFEST_PATH" <<'PY'
import json, sys
print(json.load(open(sys.argv[1]))["baseURL"])
PY
)"

echo "Aspi running at $BASE_URL"
echo "Runtime manifest: $MANIFEST_PATH"
echo
echo "Bootstrap:"
curl -fsS "$BASE_URL/v1/bootstrap" | python3 -m json.tool
