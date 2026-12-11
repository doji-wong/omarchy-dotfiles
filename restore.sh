#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET_HOME="${HOME}"
CUSTOM_TARGET=0

DRY_RUN=0
SKIP_PACKAGES=0
SKIP_MONITORS=0
ONLY_CONFIGS=0
AUTO_YES=0

# Component toggles (default: all enabled unless --only or --plugin is passed)
MODULAR_MODE=0
DO_PACKAGES=0
DO_THEMES=0
DO_OMARCHY_CORE=0
DO_PLUGINS=0
DO_DESKTOP_WIDGETS=0
DO_RISE_BAR=0
DO_HYPR=0
DO_TERMINAL=0
SINGLE_PLUGINS=()

usage() {
  cat <<'EOF'
Usage: ./restore.sh [options]

Restores the full Omarchy setup, or individual components for segmented installs.

General Options:
  --dry-run                Preview all restore actions without changing anything
  --skip-packages          Skip pacman, AUR, and Flatpak package installation
  --skip-monitors          Keep existing monitors.lua and monitors.conf
  --only-configs           Restore all configs/plugins/local themes (skip packages & git clones)
  --target-home <dir>      Restore into an alternate home directory (for testing)
  --yes, -y                Non-interactive mode (skip confirmation prompts)
  -h, --help               Show this help message

Segmented / Modular Install Options (repeatable or comma-separated):
  --only <component>       Install only the selected component(s):
                             notch            Omarchy Rise Bar (Notch) + hooks + prefs
                             desktop-widgets  doji.desktop-widgets + riseAppearance + collectors + state
                             plugins          All Omarchy plugins
                             themes           Local themes (rise-dark/light, mechanoonna) + git themes
                             omarchy-core     shell.json, shell.toml, extensions, hooks, branding
                             hypr             Hyprland configs (bindings, looknfeel, gaming, input...)
                             terminal         Shell, terminals (foot/alacritty/kitty/ghostty), fastfetch, btop, lazygit
                             packages         pacman, AUR, and Flatpak packages
  --plugin <name>          Install a single Omarchy plugin by folder name (repeatable),
                           e.g. --plugin io.github.claudsondouglas.arcdock --plugin doji.akko

Examples:
  ./restore.sh                                    # Full restore
  ./restore.sh --skip-monitors                    # Full restore on new display hardware
  ./restore.sh --only notch                       # Only Omarchy Rise Bar (Notch)
  ./restore.sh --only desktop-widgets             # Only Desktop Widgets
  ./restore.sh --only notch,desktop-widgets       # Notch + Desktop Widgets together
  ./restore.sh --plugin io.github.claudsondouglas.arcdock  # Only the Arc Dock plugin
EOF
}

enable_component() {
  local comp="$1"
  MODULAR_MODE=1
  case "$comp" in
    packages) DO_PACKAGES=1 ;;
    themes) DO_THEMES=1 ;;
    omarchy-core|core) DO_OMARCHY_CORE=1 ;;
    plugins) DO_PLUGINS=1 ;;
    desktop-widgets|widgets) DO_DESKTOP_WIDGETS=1 ;;
    notch|rise-bar|bar) DO_RISE_BAR=1 ;;
    hypr|hyprland) DO_HYPR=1 ;;
    terminal|terminals|shell|dev) DO_TERMINAL=1 ;;
    *)
      echo "Unknown component: $comp" >&2
      usage
      exit 1
      ;;
  esac
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dry-run) DRY_RUN=1 ;;
    --skip-packages) SKIP_PACKAGES=1 ;;
    --skip-monitors) SKIP_MONITORS=1 ;;
    --only-configs) ONLY_CONFIGS=1; SKIP_PACKAGES=1 ;;
    --only)
      shift
      [[ $# -gt 0 ]] || { echo "--only requires a component name" >&2; exit 1; }
      IFS=',' read -ra comps <<<"$1"
      for c in "${comps[@]}"; do
        enable_component "$c"
      done
      ;;
    --plugin)
      shift
      [[ $# -gt 0 ]] || { echo "--plugin requires a plugin directory name" >&2; exit 1; }
      MODULAR_MODE=1
      SINGLE_PLUGINS+=("$1")
      ;;
    --target-home)
      shift
      [[ $# -gt 0 ]] || { echo "--target-home requires a path" >&2; exit 1; }
      TARGET_HOME="$1"
      CUSTOM_TARGET=1
      ;;
    --yes|-y) AUTO_YES=1 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage; exit 1 ;;
  esac
  shift
done

# Default (full restore) enables everything
if (( ! MODULAR_MODE )); then
  DO_PACKAGES=1
  DO_THEMES=1
  DO_OMARCHY_CORE=1
  DO_PLUGINS=1
  DO_DESKTOP_WIDGETS=1
  DO_RISE_BAR=1
  DO_HYPR=1
  DO_TERMINAL=1
fi

if (( SKIP_PACKAGES )); then
  DO_PACKAGES=0
fi

log() { printf '==> %s\n' "$*"; }
warn() { printf 'WARNING: %s\n' "$*" >&2; }

RSYNC_ARGS=(rsync -a)
if (( DRY_RUN )); then
  RSYNC_ARGS+=(--dry-run --itemize-changes)
fi

run_cmd() {
  if (( DRY_RUN )); then
    printf '[dry-run]'
    printf ' %q' "$@"
    printf '\n'
  else
    "$@"
  fi
}

# Interactive monitor safety prompt on a real restore that touches Hyprland
if (( DO_HYPR && ! DRY_RUN && ! SKIP_MONITORS && ! AUTO_YES && ! CUSTOM_TARGET )); then
  if [[ -f "$REPO_DIR/hypr/monitors.lua" || -f "$REPO_DIR/hypr/monitors.conf" ]]; then
    if [[ -t 0 ]]; then
      read -r -p "Restore monitors.lua / monitors.conf from backup? (skip if on different display hardware) [y/N]: " ans
      case "${ans,,}" in
        y|yes) SKIP_MONITORS=0 ;;
        *) SKIP_MONITORS=1 ;;
      esac
    fi
  fi
fi

# 0. Omarchy preflight check (skip for --only terminal or --target-home tests)
NEEDS_OMARCHY=$(( DO_THEMES || DO_OMARCHY_CORE || DO_PLUGINS || DO_DESKTOP_WIDGETS || DO_RISE_BAR || DO_HYPR || ${#SINGLE_PLUGINS[@]} > 0 ))
if (( NEEDS_OMARCHY && ! CUSTOM_TARGET )); then
  if ! command -v omarchy >/dev/null 2>&1 && [[ ! -d /usr/share/omarchy ]]; then
    warn "Omarchy does not appear to be installed on this machine."
    warn "Hyprland Lua configs, Notch, Desktop Widgets, and plugins require Omarchy 4.x."
    warn "For non-Omarchy Linux systems, use: ./restore.sh --only terminal"
    if (( ! DRY_RUN && ! AUTO_YES )); then
      if [[ -t 0 ]]; then
        read -r -p "Continue anyway? [y/N]: " omarchy_ans
        case "${omarchy_ans,,}" in
          y|yes) ;;
          *) echo "Aborted."; exit 1 ;;
        esac
      else
        echo "Aborted (re-run with --yes to force on non-Omarchy systems)." >&2
        exit 1
      fi
    fi
  fi
fi

# 1. Pre-flight backup of existing configs that will be touched
PRE_BACKUP_DIR="$TARGET_HOME/.config-pre-restore-$(date '+%Y%m%d-%H%M%S')"
log "Creating pre-flight backup at $PRE_BACKUP_DIR (if existing configs are present)..."
for d in .config/hypr .config/omarchy .config/quickshell; do
  if [[ -d "$TARGET_HOME/$d" ]]; then
    run_cmd mkdir -p "$PRE_BACKUP_DIR/$(dirname "$d")"
    run_cmd cp -a "$TARGET_HOME/$d" "$PRE_BACKUP_DIR/$d"
  fi
done

# 2. Packages (pacman, AUR, Flatpak)
if (( DO_PACKAGES )); then
  if [[ -f "$REPO_DIR/manifests/packages-pacman.txt" ]] && command -v pacman >/dev/null 2>&1; then
    log "Installing official repo packages from manifests/packages-pacman.txt..."
    avail_pkgs=()
    missing_pkgs=()
    while IFS= read -r pkg; do
      [[ -z "$pkg" || "$pkg" == \#* ]] && continue
      if pacman -Si "$pkg" >/dev/null 2>&1; then
        avail_pkgs+=("$pkg")
      else
        missing_pkgs+=("$pkg")
      fi
    done <"$REPO_DIR/manifests/packages-pacman.txt"

    if (( ${#missing_pkgs[@]} > 0 )); then
      warn "Skipping ${#missing_pkgs[@]} unavailable repo package(s): ${missing_pkgs[*]}"
    fi
    if (( ${#avail_pkgs[@]} > 0 )); then
      run_cmd sudo pacman -S --needed --noconfirm "${avail_pkgs[@]}"
    fi
  fi

  if [[ -f "$REPO_DIR/manifests/packages-aur.txt" ]]; then
    mapfile -t aur_pkgs < <(grep -Ev '^\s*(#|$)' "$REPO_DIR/manifests/packages-aur.txt" || true)
    if (( ${#aur_pkgs[@]} > 0 )); then
      log "Installing AUR packages from manifests/packages-aur.txt..."
      if command -v yay >/dev/null 2>&1; then
        run_cmd yay -S --needed --noconfirm "${aur_pkgs[@]}"
      elif command -v omarchy-pkg-aur-add >/dev/null 2>&1; then
        run_cmd omarchy-pkg-aur-add "${aur_pkgs[@]}"
      else
        warn "Neither yay nor omarchy-pkg-aur-add found; skipping AUR packages: ${aur_pkgs[*]}"
      fi
    fi
  fi

  if [[ -f "$REPO_DIR/manifests/packages-flatpak.txt" ]] && command -v flatpak >/dev/null 2>&1; then
    while IFS= read -r app; do
      [[ -z "$app" || "$app" == \#* || "$app" == "Application ID" ]] && continue
      log "Installing Flatpak app: $app"
      run_cmd flatpak install -y "$app"
    done <"$REPO_DIR/manifests/packages-flatpak.txt"
  fi
fi

# 3. Themes (git-backed + local)
if (( DO_THEMES )); then
  if (( ! ONLY_CONFIGS )) && [[ -f "$REPO_DIR/manifests/themes-git.tsv" ]]; then
    log "Restoring git-backed Omarchy themes..."
    run_cmd mkdir -p "$TARGET_HOME/.config/omarchy/themes"
    while IFS=$'\t' read -r tname turl tsha; do
      [[ -z "$tname" || "$tname" == "name" ]] && continue
      dest="$TARGET_HOME/.config/omarchy/themes/$tname"
      if [[ -d "$dest" ]]; then
        log "Theme '$tname' already exists at $dest; skipping clone."
      else
        log "Cloning theme '$tname' from $turl..."
        run_cmd git clone "$turl" "$dest"
      fi
    done <"$REPO_DIR/manifests/themes-git.tsv"
  fi

  if [[ -d "$REPO_DIR/omarchy/themes-local" ]]; then
    log "Restoring local Omarchy themes..."
    run_cmd mkdir -p "$TARGET_HOME/.config/omarchy/themes"
    "${RSYNC_ARGS[@]}" "$REPO_DIR/omarchy/themes-local/" "$TARGET_HOME/.config/omarchy/themes/"
  fi
fi

# 4. Omarchy core configs (shell.json, shell.toml, hooks, extensions, branding, defaults)
if (( DO_OMARCHY_CORE )) && [[ -d "$REPO_DIR/omarchy/config" ]]; then
  log "Restoring Omarchy core configs..."
  run_cmd mkdir -p "$TARGET_HOME/.config/omarchy"
  "${RSYNC_ARGS[@]}" "$REPO_DIR/omarchy/config/" "$TARGET_HOME/.config/omarchy/"
fi

# 5. Omarchy plugins (all or single)
if (( DO_PLUGINS )) && [[ -d "$REPO_DIR/omarchy/plugins" ]]; then
  log "Restoring all Omarchy plugins..."
  run_cmd mkdir -p "$TARGET_HOME/.config/omarchy/plugins"
  "${RSYNC_ARGS[@]}" "$REPO_DIR/omarchy/plugins/" "$TARGET_HOME/.config/omarchy/plugins/"
fi

if (( ${#SINGLE_PLUGINS[@]} > 0 )); then
  run_cmd mkdir -p "$TARGET_HOME/.config/omarchy/plugins"
  for pname in "${SINGLE_PLUGINS[@]}"; do
    src="$REPO_DIR/omarchy/plugins/$pname"
    if [[ ! -d "$src" ]]; then
      echo "ERROR: Plugin '$pname' not found in $REPO_DIR/omarchy/plugins/" >&2
      echo "Available plugins:" >&2
      ls -1 "$REPO_DIR/omarchy/plugins/" >&2
      exit 1
    fi
    log "Restoring plugin: $pname"
    run_cmd mkdir -p "$TARGET_HOME/.config/omarchy/plugins/$pname"
    "${RSYNC_ARGS[@]}" "$src/" "$TARGET_HOME/.config/omarchy/plugins/$pname/"
  done
fi

# 6. Desktop Widgets (doji.desktop-widgets + riseAppearance + agent collectors + persisted state)
if (( DO_DESKTOP_WIDGETS )); then
  log "Restoring Desktop Widgets (doji.desktop-widgets + riseAppearance + collectors + state)..."
  run_cmd mkdir -p "$TARGET_HOME/.config/omarchy/plugins"
  for wplugin in doji.desktop-widgets riseAppearance; do
    if [[ -d "$REPO_DIR/omarchy/plugins/$wplugin" ]]; then
      run_cmd mkdir -p "$TARGET_HOME/.config/omarchy/plugins/$wplugin"
      "${RSYNC_ARGS[@]}" "$REPO_DIR/omarchy/plugins/$wplugin/" "$TARGET_HOME/.config/omarchy/plugins/$wplugin/"
    fi
  done

  if [[ -d "$REPO_DIR/omarchy/agents" ]]; then
    run_cmd mkdir -p "$TARGET_HOME/.config/omarchy/agents"
    "${RSYNC_ARGS[@]}" "$REPO_DIR/omarchy/agents/" "$TARGET_HOME/.config/omarchy/agents/"
    if (( ! DRY_RUN )) && [[ -f "$TARGET_HOME/.config/omarchy/agents/update.sh" ]]; then
      chmod +x "$TARGET_HOME/.config/omarchy/agents/update.sh"
    fi
  fi

  run_cmd mkdir -p "$TARGET_HOME/.local/state/omarchy" "$TARGET_HOME/.local/state/quickshell-rise" "$TARGET_HOME/.cache"
  for wf in desktop-widgets.json desktop-widgets-daily-ask.json; do
    if [[ -f "$REPO_DIR/quickshell-notch/state/$wf" ]]; then
      run_cmd cp -a "$REPO_DIR/quickshell-notch/state/$wf" "$TARGET_HOME/.local/state/omarchy/$wf"
    fi
  done
  # Auto-map desktop-widgets.json monitor names to the current primary monitor if DP-2/HDMI-A-1 aren't present
  if (( ! DRY_RUN && ! CUSTOM_TARGET )) && [[ -f "$TARGET_HOME/.local/state/omarchy/desktop-widgets.json" ]] && command -v hyprctl >/dev/null 2>&1 && command -v python3 >/dev/null 2>&1; then
    python3 - "$TARGET_HOME/.local/state/omarchy/desktop-widgets.json" <<'PYEOF' || true
import json, subprocess, sys
cfg_path = sys.argv[1]
try:
    monitors = json.loads(subprocess.check_output(["hyprctl", "monitors", "-j"], stderr=subprocess.DEVNULL))
except Exception:
    sys.exit(0)
if not monitors:
    sys.exit(0)
names = {m.get("name") for m in monitors if m.get("name")}
primary = next((m["name"] for m in monitors if m.get("focused") and m.get("name")), monitors[0].get("name"))
if not primary:
    sys.exit(0)
with open(cfg_path, "r", encoding="utf-8") as f:
    data = json.load(f)
changed = False
if data.get("aiScreen") and data["aiScreen"] not in names:
    data["aiScreen"] = primary
    changed = True
for extra in data.get("aiExtras", []):
    if isinstance(extra, dict) and extra.get("screen") and extra["screen"] not in names:
        extra["screen"] = primary
        changed = True
for key in ("clock", "calendar", "github", "weather", "music", "obsidian"):
    entry = data.get(key)
    if isinstance(entry, dict) and entry.get("screen") and entry["screen"] not in names:
        entry["screen"] = primary
        changed = True
if changed:
    with open(cfg_path, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2)
        f.write("\n")
    print(f"==> Mapped Desktop Widgets screens to active monitor: {primary}")
PYEOF
  fi
  if [[ -f "$REPO_DIR/quickshell-notch/state/ai-widget.json" ]]; then
    run_cmd cp -a "$REPO_DIR/quickshell-notch/state/ai-widget.json" "$TARGET_HOME/.local/state/quickshell-rise/ai-widget.json"
  fi
  if [[ -f "$REPO_DIR/quickshell-notch/cache-prefs/quickshell_widgets_v2" ]]; then
    run_cmd cp -a "$REPO_DIR/quickshell-notch/cache-prefs/quickshell_widgets_v2" "$TARGET_HOME/.cache/quickshell_widgets_v2"
  fi
fi

# 7. Omarchy Rise Bar (Notch)
if (( DO_RISE_BAR )); then
  log "Restoring Omarchy Rise Bar (Notch)..."
  if [[ -d "$REPO_DIR/quickshell-notch/bar" ]]; then
    run_cmd mkdir -p "$TARGET_HOME/.config/quickshell/bar"
    "${RSYNC_ARGS[@]}" "$REPO_DIR/quickshell-notch/bar/" "$TARGET_HOME/.config/quickshell/bar/"
  fi

  if [[ -d "$REPO_DIR/quickshell-notch/bin" ]]; then
    run_cmd mkdir -p "$TARGET_HOME/.config/quickshell/bin"
    "${RSYNC_ARGS[@]}" "$REPO_DIR/quickshell-notch/bin/" "$TARGET_HOME/.config/quickshell/bin/"
    if (( ! DRY_RUN )) && [[ -f "$TARGET_HOME/.config/quickshell/bin/qs-barctl" ]]; then
      chmod +x "$TARGET_HOME/.config/quickshell/bin/qs-barctl"
    fi
  fi

  if [[ -d "$REPO_DIR/quickshell-notch/notch" ]]; then
    run_cmd mkdir -p "$TARGET_HOME/.config/notch"
    "${RSYNC_ARGS[@]}" "$REPO_DIR/quickshell-notch/notch/" "$TARGET_HOME/.config/notch/"
  fi

  # Also install the Rise Bar post-boot and theme-set hooks when installing Rise Bar standalone
  if [[ -f "$REPO_DIR/omarchy/config/hooks/post-boot.d/quickshell-rise" ]]; then
    run_cmd mkdir -p "$TARGET_HOME/.config/omarchy/hooks/post-boot.d"
    run_cmd cp -a "$REPO_DIR/omarchy/config/hooks/post-boot.d/quickshell-rise" "$TARGET_HOME/.config/omarchy/hooks/post-boot.d/quickshell-rise"
    if (( ! DRY_RUN )); then
      chmod +x "$TARGET_HOME/.config/omarchy/hooks/post-boot.d/quickshell-rise"
    fi
  fi
  if [[ -f "$REPO_DIR/omarchy/config/hooks/theme-set.d/50-quickshell-bar.sh" ]]; then
    run_cmd mkdir -p "$TARGET_HOME/.config/omarchy/hooks/theme-set.d"
    run_cmd cp -a "$REPO_DIR/omarchy/config/hooks/theme-set.d/50-quickshell-bar.sh" "$TARGET_HOME/.config/omarchy/hooks/theme-set.d/50-quickshell-bar.sh"
    if (( ! DRY_RUN )); then
      chmod +x "$TARGET_HOME/.config/omarchy/hooks/theme-set.d/50-quickshell-bar.sh"
    fi
  fi

  run_cmd mkdir -p "$TARGET_HOME/.local/state/quickshell-rise" "$TARGET_HOME/.cache"
  if [[ -f "$REPO_DIR/quickshell-notch/state/active-variant" ]]; then
    run_cmd cp -a "$REPO_DIR/quickshell-notch/state/active-variant" "$TARGET_HOME/.local/state/quickshell-rise/active-variant"
  elif (( ! DRY_RUN )); then
    printf 'v3\n' >"$TARGET_HOME/.local/state/quickshell-rise/active-variant"
  fi

  if [[ -d "$REPO_DIR/quickshell-notch/cache-prefs" ]]; then
    "${RSYNC_ARGS[@]}" "$REPO_DIR/quickshell-notch/cache-prefs/" "$TARGET_HOME/.cache/"
  fi
fi

# 8. Hyprland config
if (( DO_HYPR )) && [[ -d "$REPO_DIR/hypr" ]]; then
  log "Restoring Hyprland configs (skip_monitors=$SKIP_MONITORS)..."
  run_cmd mkdir -p "$TARGET_HOME/.config/hypr"
  HYPR_RSYNC=("${RSYNC_ARGS[@]}")
  if (( SKIP_MONITORS )); then
    HYPR_RSYNC+=(--exclude='monitors.lua' --exclude='monitors.conf')
  fi
  "${HYPR_RSYNC[@]}" "$REPO_DIR/hypr/" "$TARGET_HOME/.config/hypr/"
fi

# 9. Terminal, shell & dev tool configs
if (( DO_TERMINAL )) && [[ -d "$REPO_DIR/home" ]]; then
  log "Restoring terminal, shell, and dev tool configs..."
  HOME_RSYNC=("${RSYNC_ARGS[@]}")
  if [[ -f "$TARGET_HOME/.config/git/config" ]]; then
    log "Preserving existing $TARGET_HOME/.config/git/config (keeping your Git identity)"
    HOME_RSYNC+=(--exclude='.config/git/config')
  fi
  "${HOME_RSYNC[@]}" "$REPO_DIR/home/" "$TARGET_HOME/"
fi

# 10. Re-apply Omarchy state & reload (only on live $HOME)
if (( ! DRY_RUN && ! CUSTOM_TARGET )); then
  if (( DO_THEMES || DO_OMARCHY_CORE )) && [[ -f "$REPO_DIR/manifests/omarchy-state.env" ]]; then
    # shellcheck disable=SC1090
    source "$REPO_DIR/manifests/omarchy-state.env"
    if [[ -n "${OMARCHY_THEME:-}" ]] && command -v omarchy >/dev/null 2>&1; then
      log "Applying Omarchy theme: $OMARCHY_THEME"
      omarchy theme set "$OMARCHY_THEME" || warn "Failed to apply theme '$OMARCHY_THEME'"
    fi
  fi

  if (( DO_HYPR )) && [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] && command -v hyprctl >/dev/null 2>&1; then
    log "Reloading Hyprland..."
    hyprctl reload || warn "hyprctl reload failed"
  fi

  if (( DO_OMARCHY_CORE || DO_PLUGINS || DO_DESKTOP_WIDGETS || ${#SINGLE_PLUGINS[@]} > 0 )) && command -v omarchy >/dev/null 2>&1; then
    log "Restarting Omarchy shell..."
    omarchy restart shell || warn "omarchy restart shell failed"
  fi

  if (( DO_RISE_BAR )) && [[ -x "$TARGET_HOME/.config/omarchy/hooks/post-boot.d/quickshell-rise" ]]; then
    log "Starting Omarchy Rise Bar (Notch)..."
    "$TARGET_HOME/.config/omarchy/hooks/post-boot.d/quickshell-rise" || warn "quickshell-rise launch returned non-zero"
  fi
fi

cat <<EOF

Restore complete! (target: $TARGET_HOME)

Post-restore notes:
  - Previous configs (if any) were backed up to: $PRE_BACKUP_DIR
  - If you restored terminal/dev configs, update [user] name/email in ~/.config/git/config
  - If you skipped monitors (--skip-monitors), check ~/.config/hypr/monitors.lua
  - If you restored Desktop Widgets, adjust githubUsername / obsidianVaultPath in ~/.local/state/omarchy/desktop-widgets.json
EOF
