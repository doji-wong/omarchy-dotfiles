#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOME_DIR="${HOME}"

DRY_RUN=0
DO_PUSH=0

usage() {
  cat <<'EOF'
Usage: ./backup.sh [--dry-run] [--push]

Snapshots the current Omarchy machine into this dotfiles repository.
  --dry-run   Preview what would be synced without modifying files
  --push      Stage, secret-check, commit, and push changes to origin
  -h, --help  Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dry-run) DRY_RUN=1 ;;
    --push) DO_PUSH=1 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage; exit 1 ;;
  esac
  shift
done

log() { printf '==> %s\n' "$*"; }
warn() { printf 'WARNING: %s\n' "$*" >&2; }

RSYNC_BASE=(rsync -a --delete)
if (( DRY_RUN )); then
  RSYNC_BASE+=(--dry-run --itemize-changes)
fi

run_rsync() {
  "${RSYNC_BASE[@]}" "$@"
}

ensure_dir() {
  if (( ! DRY_RUN )); then
    mkdir -p "$1"
  fi
}

write_file() {
  local dest="$1"
  if (( DRY_RUN )); then
    echo "[dry-run] would write $dest"
    cat >/dev/null
  else
    mkdir -p "$(dirname "$dest")"
    cat >"$dest"
  fi
}

# 1. Manifests
log "Exporting package and Omarchy state manifests..."
ensure_dir "$REPO_DIR/manifests"

if command -v pacman >/dev/null 2>&1; then
  pacman -Qqen | sort | write_file "$REPO_DIR/manifests/packages-pacman.txt"
  pacman -Qqem | sort | write_file "$REPO_DIR/manifests/packages-aur.txt"
else
  warn "pacman not found; skipping pacman/AUR package lists"
fi

if command -v flatpak >/dev/null 2>&1; then
  flatpak list --app --columns=application 2>/dev/null | sed '/^$/d' | sort -u | write_file "$REPO_DIR/manifests/packages-flatpak.txt"
else
  printf '' | write_file "$REPO_DIR/manifests/packages-flatpak.txt"
fi

OMARCHY_VERSION="$(omarchy version 2>/dev/null | head -n 1 || echo unknown)"
OMARCHY_THEME="$(omarchy theme current 2>/dev/null | head -n 1 || echo '')"
{
  printf 'OMARCHY_VERSION=%q\n' "$OMARCHY_VERSION"
  printf 'OMARCHY_THEME=%q\n' "$OMARCHY_THEME"
  printf 'BACKUP_TIMESTAMP=%q\n' "$(date -Iseconds)"
} | write_file "$REPO_DIR/manifests/omarchy-state.env"

if command -v omarchy >/dev/null 2>&1; then
  omarchy plugin list 2>/dev/null | grep -vE '^(aspi|macos\.dock|doji\.akko|doji\.soundcore-q20i)[[:space:]]' | write_file "$REPO_DIR/manifests/plugins-state.tsv" || true
fi

# 2. Omarchy core configs
log "Syncing Omarchy core configs (~/.config/omarchy -> omarchy/config)..."
if [[ -d "$HOME_DIR/.config/omarchy" ]]; then
  ensure_dir "$REPO_DIR/omarchy/config"
  run_rsync \
    --exclude='*.bak' \
    --exclude='*.bak.*' \
    --exclude='*.before-*' \
    --exclude='*.tmp' \
    --exclude='*.tmp.*' \
    --exclude='/backups/' \
    --exclude='/themed/' \
    --exclude='/agents/' \
    --exclude='/themes/' \
    --exclude='/backgrounds/' \
    --exclude='/plugins/' \
    --exclude='dock-pinned-macos.json' \
    "$HOME_DIR/.config/omarchy/" \
    "$REPO_DIR/omarchy/config/"
fi

# 3. Omarchy desktop widget agent collectors (no credentials/profiles)
log "Syncing Omarchy agent collectors (~/.config/omarchy/agents -> omarchy/agents)..."
if [[ -d "$HOME_DIR/.config/omarchy/agents" ]]; then
  ensure_dir "$REPO_DIR/omarchy/agents"
  if [[ -f "$HOME_DIR/.config/omarchy/agents/update.sh" ]]; then
    if (( DRY_RUN )); then
      echo "[dry-run] would copy ~/.config/omarchy/agents/update.sh"
    else
      cp -a "$HOME_DIR/.config/omarchy/agents/update.sh" "$REPO_DIR/omarchy/agents/update.sh"
    fi
  fi
  if [[ -d "$HOME_DIR/.config/omarchy/agents/collectors" ]]; then
    ensure_dir "$REPO_DIR/omarchy/agents/collectors"
    run_rsync \
      --exclude='*.bak*' \
      --exclude='*.tmp*' \
      --exclude='__pycache__/' \
      --exclude='*.pyc' \
      --exclude='accounts.json' \
      --exclude='antigravity-profiles.json' \
      "$HOME_DIR/.config/omarchy/agents/collectors/" \
      "$REPO_DIR/omarchy/agents/collectors/"
  fi
fi

# 4. Omarchy plugins (vendored working trees, dereferencing symlinks, stripping .git/caches)
log "Syncing Omarchy plugins (~/.config/omarchy/plugins -> omarchy/plugins)..."
ensure_dir "$REPO_DIR/omarchy/plugins"
PLUGINS_UPSTREAM_TMP="$(mktemp)"
trap 'rm -f "$PLUGINS_UPSTREAM_TMP" "${THEMES_GIT_TMP:-}"' EXIT
printf 'name\torigin_url\thead_sha\n' >"$PLUGINS_UPSTREAM_TMP"

if [[ -d "$HOME_DIR/.config/omarchy/plugins" ]]; then
  # Remove plugins from repo that no longer exist locally
  if (( ! DRY_RUN )); then
    for existing in "$REPO_DIR/omarchy/plugins"/*; do
      [[ -e "$existing" ]] || continue
      ename="$(basename "$existing")"
      if [[ ! -e "$HOME_DIR/.config/omarchy/plugins/$ename" || "$ename" == "graphify-out" || "$ename" == "aspi" || "$ename" == "macos.dock" || "$ename" == "doji.akko" || "$ename" == "doji.soundcore-q20i" ]]; then
        rm -rf "$existing"
      fi
    done
  fi

  for plugin in "$HOME_DIR/.config/omarchy/plugins"/*; do
    [[ -e "$plugin" ]] || continue
    pname="$(basename "$plugin")"
    [[ "$pname" == "graphify-out" || "$pname" == "aspi" || "$pname" == "macos.dock" || "$pname" == "doji.akko" || "$pname" == "doji.soundcore-q20i" ]] && continue
    [[ -d "$plugin" ]] || continue

    if [[ -d "$plugin/.git" ]]; then
      origin_url="$(git -C "$plugin" remote get-url origin 2>/dev/null || echo '')"
      head_sha="$(git -C "$plugin" rev-parse HEAD 2>/dev/null || echo '')"
      printf '%s\t%s\t%s\n' "$pname" "$origin_url" "$head_sha" >>"$PLUGINS_UPSTREAM_TMP"
    fi

    ensure_dir "$REPO_DIR/omarchy/plugins/$pname"
    run_rsync -L \
      --exclude='.git' \
      --exclude='.git/' \
      --exclude='node_modules/' \
      --exclude='__pycache__/' \
      --exclude='*.pyc' \
      --exclude='*.bak' \
      --exclude='*.bak.*' \
      --exclude='*.tmp' \
      --exclude='*.tmp.*' \
      "$plugin/" \
      "$REPO_DIR/omarchy/plugins/$pname/"
  done
fi
write_file "$REPO_DIR/manifests/plugins-upstream.tsv" <"$PLUGINS_UPSTREAM_TMP"

# 5. Omarchy themes (git-backed -> manifest; local -> omarchy/themes-local)
log "Syncing Omarchy themes..."
ensure_dir "$REPO_DIR/omarchy/themes-local"
THEMES_GIT_TMP="$(mktemp)"
printf 'name\torigin_url\thead_sha\n' >"$THEMES_GIT_TMP"

if [[ -d "$HOME_DIR/.config/omarchy/themes" ]]; then
  declare -A LOCAL_THEMES=()
  for theme in "$HOME_DIR/.config/omarchy/themes"/*; do
    [[ -d "$theme" ]] || continue
    tname="$(basename "$theme")"
    origin_url=""
    if [[ -d "$theme/.git" ]]; then
      origin_url="$(git -C "$theme" remote get-url origin 2>/dev/null || echo '')"
    fi
    if [[ -n "$origin_url" ]]; then
      head_sha="$(git -C "$theme" rev-parse HEAD 2>/dev/null || echo '')"
      printf '%s\t%s\t%s\n' "$tname" "$origin_url" "$head_sha" >>"$THEMES_GIT_TMP"
    else
      LOCAL_THEMES["$tname"]=1
      ensure_dir "$REPO_DIR/omarchy/themes-local/$tname"
      run_rsync \
        --exclude='.git/' \
        --exclude='*.bak*' \
        --exclude='*.tmp*' \
        "$theme/" \
        "$REPO_DIR/omarchy/themes-local/$tname/"
    fi
  done

  if (( ! DRY_RUN )); then
    for existing in "$REPO_DIR/omarchy/themes-local"/*; do
      [[ -e "$existing" ]] || continue
      ename="$(basename "$existing")"
      if [[ -z "${LOCAL_THEMES[$ename]:-}" ]]; then
        rm -rf "$existing"
      fi
    done
  fi
fi
write_file "$REPO_DIR/manifests/themes-git.tsv" <"$THEMES_GIT_TMP"

# 6. Omarchy Rise Bar (Notch) & Desktop Widget persisted state
log "Syncing Omarchy Rise Bar (Notch) and Desktop Widget state..."
if [[ -d "$HOME_DIR/.config/quickshell/bar" ]]; then
  ensure_dir "$REPO_DIR/quickshell-notch/bar"
  run_rsync \
    --exclude='/variants/V1/' \
    --exclude='/variants/V1' \
    --exclude='/variants/V2/' \
    --exclude='/variants/V2' \
    --exclude='/VariantRoot.qml' \
    --exclude='/BarSlot.qml' \
    --exclude='.git/' \
    --exclude='__pycache__/' \
    --exclude='*.bak' \
    --exclude='*.bak.*' \
    --exclude='*.before-*' \
    --exclude='*.tmp' \
    --exclude='*.tmp.*' \
    "$HOME_DIR/.config/quickshell/bar/" \
    "$REPO_DIR/quickshell-notch/bar/"
fi

if [[ -d "$HOME_DIR/.config/quickshell/bin" ]]; then
  ensure_dir "$REPO_DIR/quickshell-notch/bin"
  run_rsync \
    --exclude='*.bak*' \
    --exclude='*.tmp*' \
    "$HOME_DIR/.config/quickshell/bin/" \
    "$REPO_DIR/quickshell-notch/bin/"
fi

if [[ -f "$HOME_DIR/.config/notch/settings.toml" ]]; then
  ensure_dir "$REPO_DIR/quickshell-notch/notch"
  if (( DRY_RUN )); then
    echo "[dry-run] would copy ~/.config/notch/settings.toml"
  else
    cp -a "$HOME_DIR/.config/notch/settings.toml" "$REPO_DIR/quickshell-notch/notch/settings.toml"
  fi
fi

ensure_dir "$REPO_DIR/quickshell-notch/state"
STATE_FILES=(
  "$HOME_DIR/.local/state/quickshell-rise/active-variant:active-variant"
  "$HOME_DIR/.local/state/quickshell-rise/ai-widget.json:ai-widget.json"
  "$HOME_DIR/.local/state/omarchy/desktop-widgets.json:desktop-widgets.json"
  "$HOME_DIR/.local/state/omarchy/desktop-widgets-daily-ask.json:desktop-widgets-daily-ask.json"
)
for entry in "${STATE_FILES[@]}"; do
  src="${entry%%:*}"
  dst="$REPO_DIR/quickshell-notch/state/${entry##*:}"
  if [[ -f "$src" ]]; then
    if (( DRY_RUN )); then
      echo "[dry-run] would copy $src -> $dst"
    else
      cp -a "$src" "$dst"
    fi
  fi
done

ensure_dir "$REPO_DIR/quickshell-notch/cache-prefs"
CACHE_PREFS=(
  quickshell_notch_v3_layout.json
  quickshell_notch_clock_prefs.json
  quickshell_notch_mascot_prefs.json
  quickshell_focus_flight_v3.json
  quickshell_widgets_v2
  quickshell_cabin_chime.wav
)
for cf in "${CACHE_PREFS[@]}"; do
  if [[ -f "$HOME_DIR/.cache/$cf" ]]; then
    if (( DRY_RUN )); then
      echo "[dry-run] would copy ~/.cache/$cf"
    else
      cp -a "$HOME_DIR/.cache/$cf" "$REPO_DIR/quickshell-notch/cache-prefs/$cf"
    fi
  fi
done

# 7. Hyprland config
log "Syncing Hyprland configs (~/.config/hypr -> hypr)..."
if [[ -d "$HOME_DIR/.config/hypr" ]]; then
  ensure_dir "$REPO_DIR/hypr"
  run_rsync \
    --exclude='*.bak' \
    --exclude='*.bak.*' \
    --exclude='*.before-*' \
    --exclude='*.tmp' \
    --exclude='*.tmp.*' \
    "$HOME_DIR/.config/hypr/" \
    "$REPO_DIR/hypr/"
fi

# 8. Terminal, shell & dev tool configs (explicit allowlist)
log "Syncing terminal, shell, and dev tool configs..."
HOME_FILES=(
  .bashrc
  .bash_profile
  .XCompose
)
for hf in "${HOME_FILES[@]}"; do
  if [[ -f "$HOME_DIR/$hf" ]]; then
    ensure_dir "$REPO_DIR/home"
    if (( DRY_RUN )); then
      echo "[dry-run] would copy ~/$hf"
    else
      cp -a "$HOME_DIR/$hf" "$REPO_DIR/home/$hf"
    fi
  fi
done

CONFIG_FILES=(
  btop/btop.conf
  chromium-flags.conf
  git/config
  hyprland-mimeapps.list
  mimeapps.list
)
for cf in "${CONFIG_FILES[@]}"; do
  if [[ -f "$HOME_DIR/.config/$cf" ]]; then
    ensure_dir "$REPO_DIR/home/.config/$(dirname "$cf")"
    if (( DRY_RUN )); then
      echo "[dry-run] would copy ~/.config/$cf"
    else
      cp -a "$HOME_DIR/.config/$cf" "$REPO_DIR/home/.config/$cf"
    fi
  fi
done

CONFIG_DIRS=(
  alacritty
  fastfetch
  foot
  ghostty
  kitty
  lazygit
  uwsm/env.d
)
for cd_rel in "${CONFIG_DIRS[@]}"; do
  if [[ -d "$HOME_DIR/.config/$cd_rel" ]]; then
    ensure_dir "$REPO_DIR/home/.config/$cd_rel"
    run_rsync \
      --exclude='*.bak*' \
      --exclude='*.tmp*' \
      --exclude='.git/' \
      "$HOME_DIR/.config/$cd_rel/" \
      "$REPO_DIR/home/.config/$cd_rel/"
  fi
done

# 9. Secret safety check & optional git commit/push
if (( DRY_RUN )); then
  log "Dry run complete. No files were modified."
  exit 0
fi

secret_check() {
  local hits
  hits="$(grep -rnEI --exclude-dir=.git --exclude='backup.sh' \
    '(-----BEGIN [A-Z ]*PRIVATE KEY-----|gho_[A-Za-z0-9]{20,}|ghp_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|sk-[A-Za-z0-9]{20,}|AKIA[0-9A-Z]{16})' \
    "$REPO_DIR" || true)"
  if [[ -n "$hits" ]]; then
    echo "ERROR: Potential secret detected in repository! Aborting." >&2
    echo "$hits" >&2
    return 1
  fi
}

log "Running secret safety scan..."
secret_check

if (( DO_PUSH )); then
  log "Staging, committing, and pushing to origin..."
  git -C "$REPO_DIR" add -A
  if git -C "$REPO_DIR" diff --cached --quiet; then
    log "No changes to commit."
  else
    git -C "$REPO_DIR" commit -m "backup: $(date '+%Y-%m-%d %H:%M:%S')"
    git -C "$REPO_DIR" push
    log "Backup pushed successfully."
  fi
else
  log "Backup complete. Review with: git -C \"$REPO_DIR\" status"
fi
