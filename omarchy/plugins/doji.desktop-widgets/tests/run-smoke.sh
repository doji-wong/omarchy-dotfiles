#!/usr/bin/env bash
set -euo pipefail
plugin=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
smoke=$(mktemp -d)
trap 'rm -rf -- "$smoke"' EXIT
ln -s /usr/share/omarchy/shell/Commons "$smoke/Commons"
ln -s /usr/share/omarchy/shell/Ui "$smoke/Ui"
ln -s "$plugin" "$smoke/widgets"
sed 's|import "../" as Widgets|import "widgets" as Widgets|' "$plugin/tests/ai_modes_smoke.qml" > "$smoke/shell.qml"
env -u WAYLAND_DISPLAY QT_QPA_PLATFORM=offscreen timeout 15 qs --no-color -p "$smoke" > "$smoke/output.log" 2>&1
cat "$smoke/output.log"
if grep -Eq 'SMOKE FAIL|ReferenceError|TypeError|Error:|Failed to load configuration|Cannot assign|Unable to assign' "$smoke/output.log"; then
    exit 1
fi
grep -q 'AI mode smoke test passed' "$smoke/output.log"
