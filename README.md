# Omarchy Dotfiles & Disaster Recovery

Self-contained backup and restore repository for Omarchy (Hyprland, Omarchy shell, plugins, themes, **Omarchy Rise Bar — Notch V3 only**, **Desktop Widgets**, packages, and terminal/dev configs).

## What Is Backed Up

- **Package manifests (`manifests/`)**: explicit `pacman` packages, AUR packages, Flatpak apps, active Omarchy version/theme, plugin enable/disable state, and upstream Git references for git-backed plugins/themes.
- **Omarchy core (`omarchy/config/`)**: `shell.json`, `shell.toml`, dock/menu configs, `extensions/`, `hooks/`, `branding/`, `defaults/`.
- **Omarchy plugins (`omarchy/plugins/`)**: all local and patched third-party plugins (including `doji.desktop-widgets`, `riseAppearance`, and dereferenced `doji.soundcore-q20i`) with `.git`/caches stripped.
- **Desktop widget collectors (`omarchy/agents/`)**: `update.sh` and `collectors/` (excluding account/profile credentials).
- **Local themes (`omarchy/themes-local/`)**: `rise-dark`, `rise-light`, `mechanoonna`. Large git-backed themes (e.g. `hinterlands`) are recorded in `manifests/themes-git.tsv` and cloned on restore.
- **Omarchy Rise Bar — Notch V3 only (`quickshell-rise-v3/`)**: `~/.config/quickshell/bar/` (`variants/V3/` + shared `core/`, `modules/`, `panels/`, `assets/`, `shaders/`, excluding `variants/V2/` and legacy V1-only files), `~/.config/quickshell/bin/`, `~/.config/notch/settings.toml`, persisted widget/variant state, and Notch V3 preference files.
- **Hyprland (`hypr/`)**: `bindings.lua`, `looknfeel.lua`, `input.lua`, `gaming.lua`, `hyprland.lua`, `autostart.lua`, `monitors.lua`, etc.
- **Terminal, shell & dev configs (`home/`)**: `.bashrc`, `.bash_profile`, `.XCompose`, `alacritty`, `btop`, `chromium-flags.conf`, `fastfetch`, `foot`, `ghostty`, `git/config`, `kitty`, `lazygit`, `mimeapps`, `uwsm/env.d`.

> **Never stored here:** SSH keys (`~/.ssh`), GPG keys (`~/.gnupg`), `gh` tokens, browser profiles/cookies, `.env` files, or `*.bak.*` files. Back up SSH/GPG keys separately in a password manager or encrypted drive.

---

## Daily / Weekly Backup

Snapshot the current machine into this repo:

```bash
~/omarchy-dotfiles/backup.sh
```

Snapshot, commit, and push to GitHub in one command:

```bash
~/omarchy-dotfiles/backup.sh --push
```

Preview without making changes:

```bash
~/omarchy-dotfiles/backup.sh --dry-run
```

---

## Fresh-Machine Disaster Recovery

On a brand-new Omarchy installation:

```bash
gh auth login
gh repo clone doji-wong/omarchy-dotfiles ~/omarchy-dotfiles
cd ~/omarchy-dotfiles
./restore.sh
```

### Useful `restore.sh` Flags

- `--dry-run`: preview all restore actions without modifying anything
- `--skip-monitors`: keep the new machine's auto-generated `monitors.lua` / `monitors.conf` (recommended on different display hardware)
- `--skip-packages`: restore configs, plugins, and themes without installing pacman/AUR/Flatpak packages
- `--only-configs`: skip packages and git-theme cloning (configs/plugins/local themes only)
- `--target-home <dir>`: restore into an alternate directory (useful for testing)
- `--yes`: non-interactive mode (do not prompt about monitor configs)
