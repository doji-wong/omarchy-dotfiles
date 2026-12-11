#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SHELL_JSON="$HOME/.config/omarchy/shell.json"
BINDINGS_LUA="$HOME/.config/hypr/bindings.lua"
INSTALL_OPTIONAL=0

for arg in "$@"; do
  case "$arg" in
    --install-optional) INSTALL_OPTIONAL=1 ;;
  esac
done

echo "==> Checking Arch Linux / Omarchy dependencies for Aspi..."
for cmd in hyprctl grim wtype wl-copy python3 curl; do
  if command -v "$cmd" >/dev/null 2>&1; then
    echo "  [OK] $cmd"
  else
    echo "  [MISSING] $cmd"
  fi
done

echo "==> Checking installed Coding Agent CLIs (no separate API key needed)..."
FOUND_AGENT=0
for agent in claude agy codex opencode; do
  if command -v "$agent" >/dev/null 2>&1; then
    echo "  [OK] $agent ($(command -v "$agent"))"
    FOUND_AGENT=1
  fi
done
if [ "$FOUND_AGENT" -eq 0 ]; then
  echo "  [WARN] No coding agent CLI found on PATH (claude, agy, codex, opencode)."
fi

if [ "$INSTALL_OPTIONAL" -eq 1 ]; then
  if ! command -v ydotool >/dev/null 2>&1 && command -v omarchy >/dev/null 2>&1; then
    echo "==> Installing ydotool for Wayland mouse click/scroll/drag..."
    omarchy pkg add ydotool || true
  fi
  # ydotool is useless without its daemon; Arch ships a user unit for it.
  if command -v ydotoold >/dev/null 2>&1 && ! pgrep -x ydotoold >/dev/null 2>&1; then
    echo "==> Starting ydotoold (user service)..."
    systemctl --user enable --now ydotool.service || true
  fi
  if command -v gsettings >/dev/null 2>&1; then
    echo "==> Enabling AT-SPI2 toolkit accessibility..."
    gsettings set org.gnome.desktop.interface toolkit-accessibility true || true
  fi
  if command -v busctl >/dev/null 2>&1; then
    busctl --user set-property org.a11y.Bus /org/a11y/bus org.a11y.Status IsEnabled b true || true
  fi
fi

# Register Aspi plugin in ~/.config/omarchy/shell.json
if [ -f "$SHELL_JSON" ]; then
  cp "$SHELL_JSON" "${SHELL_JSON}.bak.$(date +%s)"
  python3 - "$SHELL_JSON" <<'PY'
import json, sys
path = sys.argv[1]
data = json.load(open(path, encoding="utf-8"))
plugins = data.setdefault("plugins", [])
if not any((isinstance(p, dict) and p.get("id") == "aspi") or p == "aspi" for p in plugins):
    plugins.append({"id": "aspi"})
    with open(path, "w", encoding="utf-8") as fh:
        json.dump(data, fh, indent=2)
        fh.write("\n")
    print("  [OK] Registered 'aspi' in", path)
else:
    print("  [OK] 'aspi' already registered in", path)
PY
fi

# Register Super+Shift+A keybinding in ~/.config/hypr/bindings.lua
if [ -f "$BINDINGS_LUA" ]; then
  if ! grep -q 'omarchy-shell aspi toggleMini' "$BINDINGS_LUA"; then
    cp "$BINDINGS_LUA" "${BINDINGS_LUA}.bak.$(date +%s)"
    cat >>"$BINDINGS_LUA" <<'LUA'

-- Summon Aspi floating "Ask Aspi..." command pill
hl.unbind("SUPER + SHIFT + A")
o.bind("SUPER + SHIFT + A", "Ask Aspi", "omarchy-shell aspi toggleMini")
LUA
    echo "  [OK] Added SUPER + SHIFT + A binding in $BINDINGS_LUA"
  else
    echo "  [OK] SUPER + SHIFT + A binding already present in $BINDINGS_LUA"
  fi
fi

if command -v hyprctl >/dev/null 2>&1 && [ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]; then
  hyprctl reload >/dev/null 2>&1 || true
  echo "==> Hyprland config errors:"
  hyprctl configerrors || true
fi

if command -v omarchy-shell >/dev/null 2>&1; then
  omarchy-shell shell rescanPlugins >/dev/null 2>&1 || true
  echo "  [OK] Triggered omarchy-shell plugin rescan."
fi

echo
echo "Aspi Linux setup complete!"
echo "  - Start daemon manually: $ROOT_DIR/script/start.sh"
echo "  - Summon Ask Aspi pill:  Super + Shift + A (or: omarchy-shell aspi toggleMini)"
echo "  - Open Control Panel:    omarchy-shell aspi openControl"
echo "  - Optional pointer/a11y: $ROOT_DIR/script/setup_linux.sh --install-optional"
