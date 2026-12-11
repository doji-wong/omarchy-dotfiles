# Omarchy Dotfiles (`doji-wong/omarchy-dotfiles`)

Complete, reproducible configuration and personalization setup for **[Omarchy](https://omarchy.org/)** (Arch Linux + Hyprland), including:

- **Omarchy Rise Bar — Notch V3 only** (Quickshell bar, `variants/V3`, `qs-barctl`, hooks, and V3 preferences)
- **Desktop Widgets** (`doji.desktop-widgets` + `riseAppearance`, AI usage widget, clock/calendar/weather/music/GitHub/Obsidian widgets, and collector scripts)
- **Omarchy Plugins** (custom `doji.*` plugins + patched third-party plugins like `macos.dock`, `aspi`, `arcdock`, `convert-orb`, `flea-shelf`)
- **Custom Themes** (`rise-dark`, `rise-light`, `mechanoonna`, plus upstream reference for `hinterlands`)
- **Hyprland Configuration** (`bindings.lua`, `looknfeel.lua`, `gaming.lua`, `input.lua`, `autostart.lua`, `monitors.lua`)
- **Terminal, Shell & Dev Tool Configs** (`.bashrc`, `alacritty`, `foot`, `kitty`, `ghostty`, `fastfetch`, `btop`, `lazygit`, `git`)
- **Package Manifests** (explicit `pacman`, AUR, and Flatpak lists)

You can install **everything at once** or **pick only the specific parts you want** using the segmented guides below.

---

## Table of Contents

1. [Repository Structure](#repository-structure)
2. [Full Installation Guide](#full-installation-guide)
3. [Segmented Installation Guides (Install Only What You Want)](#segmented-installation-guides-install-only-what-you-want)
   - [Part 1: Omarchy Rise Bar — Notch V3 Only](#part-1-omarchy-rise-bar--notch-v3-only)
   - [Part 2: Desktop Widgets (`doji.desktop-widgets` + `riseAppearance`)](#part-2-desktop-widgets-dojidesktop-widgets--riseappearance)
   - [Part 3: Omarchy Plugins (All or Pick One)](#part-3-omarchy-plugins-all-or-pick-one)
   - [Part 4: Themes (`rise-dark`, `rise-light`, `mechanoonna`, `hinterlands`)](#part-4-themes-rise-dark-rise-light-mechanoonna-hinterlands)
   - [Part 5: Omarchy Core Shell & Hooks](#part-5-omarchy-core-shell--hooks)
   - [Part 6: Hyprland Configuration](#part-6-hyprland-configuration)
   - [Part 7: Terminal, Shell & Dev Tool Configs](#part-7-terminal-shell--dev-tool-configs)
   - [Part 8: Packages (`pacman`, AUR, Flatpak)](#part-8-packages-pacman-aur-flatpak)
4. [Backup & Maintenance (For Your Own Fork)](#backup--maintenance-for-your-own-fork)

---

## Repository Structure

| Path | Contents |
| --- | --- |
| `quickshell-rise-v3/` | Omarchy Rise Bar **Notch V3 only** (`bar/`, `bin/`, `notch/`, `state/`, `cache-prefs/`) |
| `omarchy/plugins/` | All Omarchy plugins including `doji.desktop-widgets` and `riseAppearance` |
| `omarchy/agents/` | AI usage collectors (`update.sh`, `collectors/`) for Desktop Widgets |
| `omarchy/config/` | `shell.json`, `shell.toml`, dock/menu configs, `extensions/`, `hooks/`, `branding/`, `defaults/` |
| `omarchy/themes-local/` | Vendored themes: `rise-dark`, `rise-light`, `mechanoonna` |
| `hypr/` | Hyprland configs (`bindings.lua`, `looknfeel.lua`, `gaming.lua`, `input.lua`, `autostart.lua`, `monitors.lua`) |
| `home/` | `.bashrc`, `.bash_profile`, `.XCompose`, and `~/.config/` terminal/dev tool configs |
| `manifests/` | `packages-pacman.txt`, `packages-aur.txt`, `packages-flatpak.txt`, `themes-git.tsv`, `plugins-upstream.tsv`, `plugins-state.tsv`, `omarchy-state.env` |
| `restore.sh` | Full and modular restore script (backs up existing configs before overwriting) |
| `backup.sh` | Idempotent snapshot & secret-scan script for updating the repo |

---

## Full Installation Guide

### Prerequisites

- A fresh or existing **[Omarchy](https://omarchy.org/)** installation (built and tested on Omarchy `4.6.1-1` with Hyprland + Quickshell)
- `git` and `rsync` installed (`sudo pacman -S --needed git rsync`)
- Optional: `yay` for AUR packages, `flatpak` for Flatpak apps

### Step 1: Clone the Repository

```bash
git clone https://github.com/doji-wong/omarchy-dotfiles.git ~/omarchy-dotfiles
cd ~/omarchy-dotfiles
```

### Step 2: Preview Before Changing Anything (Recommended)

```bash
./restore.sh --dry-run
```

### Step 3: Run the Full Restore

- **On a different machine / different monitor setup (Recommended):**
  ```bash
  ./restore.sh --skip-monitors
  ```
- **On identical display hardware:**
  ```bash
  ./restore.sh
  ```
- **Configs, plugins, and themes only (skip installing 200+ packages):**
  ```bash
  ./restore.sh --skip-packages --skip-monitors
  ```

> **Safety:** `restore.sh` automatically copies your existing `~/.config/hypr`, `~/.config/omarchy`, and `~/.config/quickshell` into `~/.config-pre-restore-<timestamp>/` before writing anything.

### Step 4: Post-Install Personalization

1. **Update your Git identity** (if you restored terminal/dev configs):
   ```bash
   git config --global user.name "Your Name"
   git config --global user.email "you@example.com"
   ```
2. **Customize Desktop Widgets** in `~/.local/state/omarchy/desktop-widgets.json`:
   - Change `"githubUsername"` to your GitHub handle
   - Change `"obsidianVaultPath"` to your local Obsidian vault path (or set `"obsidianVisible": false`)
   - Change `"aiScreen"` if your primary monitor is not `DP-2`
3. **Check monitors** (if you used `--skip-monitors`): verify `~/.config/hypr/monitors.lua` matches your displays.
4. **Log out & back in** (or reboot) to ensure all hooks, environment variables, and Hyprland rules load cleanly.

---

## Segmented Installation Guides (Install Only What You Want)

You can mix and match any components using `./restore.sh --only <component>` (comma-separated or repeated), or follow the manual commands for any single part.

> All commands below assume you have cloned the repo to `~/omarchy-dotfiles`:
> ```bash
> git clone https://github.com/doji-wong/omarchy-dotfiles.git ~/omarchy-dotfiles
> cd ~/omarchy-dotfiles
> ```

---

### Part 1: Omarchy Rise Bar — Notch V3 Only

Installs **only V3** of the Quickshell Rise Bar (`variants/V3` + shared `core/`, `modules/`, `panels/`, `assets/`, `shaders/`), `qs-barctl`, `~/.config/notch/settings.toml`, the `quickshell-rise` post-boot & theme-set hooks, `active-variant` set to `v3`, and Notch V3 layout/clock/mascot preferences. (`variants/V2` and legacy V1 files are excluded.)

**Requirements:** `quickshell` (included with Omarchy).

#### Option A: One-Command Install

```bash
./restore.sh --only rise-bar
```

#### Option B: Manual Install

```bash
mkdir -p ~/.config/quickshell/bar ~/.config/quickshell/bin ~/.config/notch \
         ~/.config/omarchy/hooks/post-boot.d ~/.config/omarchy/hooks/theme-set.d \
         ~/.local/state/quickshell-rise ~/.cache

rsync -a quickshell-rise-v3/bar/ ~/.config/quickshell/bar/
rsync -a quickshell-rise-v3/bin/ ~/.config/quickshell/bin/
rsync -a quickshell-rise-v3/notch/ ~/.config/notch/
cp -a quickshell-rise-v3/state/active-variant ~/.local/state/quickshell-rise/active-variant
rsync -a quickshell-rise-v3/cache-prefs/ ~/.cache/

# Post-boot launcher & theme wallpaper sync hook
cp -a omarchy/config/hooks/post-boot.d/quickshell-rise ~/.config/omarchy/hooks/post-boot.d/
cp -a omarchy/config/hooks/theme-set.d/50-quickshell-bar.sh ~/.config/omarchy/hooks/theme-set.d/
chmod +x ~/.config/quickshell/bin/qs-barctl \
         ~/.config/omarchy/hooks/post-boot.d/quickshell-rise \
         ~/.config/omarchy/hooks/theme-set.d/50-quickshell-bar.sh

# Launch Rise Bar V3 now
~/.config/omarchy/hooks/post-boot.d/quickshell-rise
```

---

### Part 2: Desktop Widgets (`doji.desktop-widgets` + `riseAppearance`)

Installs the Desktop Widgets plugin (Clock, Calendar, Weather, Music, GitHub Contributions, Obsidian, and AI Agent Usage widget), the companion `riseAppearance` module, AI usage collectors (`~/.config/omarchy/agents/`), and persisted widget layout/settings.

#### Option A: One-Command Install

```bash
./restore.sh --only desktop-widgets
```

*(Want both Rise Bar V3 and Desktop Widgets together? Run `./restore.sh --only rise-bar,desktop-widgets`.)*

#### Option B: Manual Install

```bash
mkdir -p ~/.config/omarchy/plugins ~/.config/omarchy/agents \
         ~/.local/state/omarchy ~/.local/state/quickshell-rise ~/.cache

rsync -a omarchy/plugins/doji.desktop-widgets/ ~/.config/omarchy/plugins/doji.desktop-widgets/
rsync -a omarchy/plugins/riseAppearance/ ~/.config/omarchy/plugins/riseAppearance/
rsync -a omarchy/agents/ ~/.config/omarchy/agents/
chmod +x ~/.config/omarchy/agents/update.sh

cp -a quickshell-rise-v3/state/desktop-widgets.json ~/.local/state/omarchy/
cp -a quickshell-rise-v3/state/desktop-widgets-daily-ask.json ~/.local/state/omarchy/
cp -a quickshell-rise-v3/state/ai-widget.json ~/.local/state/quickshell-rise/
cp -a quickshell-rise-v3/cache-prefs/quickshell_widgets_v2 ~/.cache/

# Enable plugin and restart Omarchy shell
omarchy plugin enable doji.desktop-widgets
omarchy restart shell
```

> **Tip:** Edit `~/.local/state/omarchy/desktop-widgets.json` to set your own `githubUsername`, `obsidianVaultPath`, and `aiScreen`.

---

### Part 3: Omarchy Plugins (All or Pick One)

Available plugins in `omarchy/plugins/`:

| Plugin Folder | Description |
| --- | --- |
| `doji.desktop-widgets` | Desktop widgets suite (Clock, Calendar, Weather, Music, GitHub, Obsidian, AI Usage) |
| `riseAppearance` | Shared glass/accent appearance helper for Rise Bar & Desktop Widgets |
| `macos.dock` | macOS-style dock (with local tweaks) |
| `io.github.claudsondouglas.arcdock` | Arc Dock panel/service (with local tweaks) |
| `aspi` | Aspi panel/service (with local tweaks) |
| `doji.menu` | Custom Omarchy menu plugin |
| `doji.notifications` / `doji.notifications-service` | Custom notification service & UI |
| `doji.agents` / `doji.agents-v2` | AI agents usage bar widgets |
| `doji.akko` | Akko keyboard battery/status widget |
| `doji.soundcore-q20i` | Soundcore Q20i headset widget |
| `dorneles.convert-orb` | Morph / Convert Orb utility |
| `io.github.thisisgm.flea-shelf` | Flea Shelf plugin |
| `jankeesvw.github-build-monitor` | GitHub Actions build monitor |
| `touchbar-coding.agent` | Touchbar coding agent widget |

#### Install All Plugins

```bash
./restore.sh --only plugins
```

#### Install a Single Plugin (or Several)

```bash
./restore.sh --plugin macos.dock
# or multiple:
./restore.sh --plugin macos.dock --plugin dorneles.convert-orb
```

#### Manual Install (Single Plugin)

```bash
PLUGIN="macos.dock"
mkdir -p ~/.config/omarchy/plugins/"$PLUGIN"
rsync -a "omarchy/plugins/$PLUGIN/" ~/.config/omarchy/plugins/"$PLUGIN"/
omarchy plugin enable "$PLUGIN"
omarchy restart shell
```

---

### Part 4: Themes (`rise-dark`, `rise-light`, `mechanoonna`, `hinterlands`)

Includes three vendored themes (`rise-dark`, `rise-light`, `mechanoonna`) and clones the upstream `hinterlands` theme listed in `manifests/themes-git.tsv`.

#### Option A: One-Command Install

```bash
./restore.sh --only themes
```

*(Add `--only-configs` if you want only the 3 local themes without cloning `hinterlands`.)*

#### Option B: Manual Install (Pick One Theme)

```bash
mkdir -p ~/.config/omarchy/themes

# Local theme example (rise-dark):
rsync -a omarchy/themes-local/rise-dark/ ~/.config/omarchy/themes/rise-dark/
omarchy theme set "Rise Dark"

# Or clone hinterlands:
git clone https://github.com/OldJobobo/omarchy-hinterlands-theme ~/.config/omarchy/themes/hinterlands
```

---

### Part 5: Omarchy Core Shell & Hooks

Installs `shell.json`, `shell.toml`, `arc-dock.json`, `convert-orb.json`, `dock-pinned-macos.json`, `extensions/omarchy-menu.jsonc`, `hooks/`, `branding/`, and `defaults/`.

#### Option A: One-Command Install

```bash
./restore.sh --only omarchy-core
```

#### Option B: Manual Install

```bash
rsync -a omarchy/config/ ~/.config/omarchy/
omarchy restart shell
```

---

### Part 6: Hyprland Configuration

Installs `bindings.lua`, `looknfeel.lua`, `input.lua`, `gaming.lua`, `hyprland.lua`, `autostart.lua`, `hyprsunset.conf`, `xdph.conf`, and optionally `monitors.lua` / `monitors.conf`.

#### Option A: One-Command Install

```bash
# Recommended on different monitor hardware:
./restore.sh --only hypr --skip-monitors

# Or include monitors.lua:
./restore.sh --only hypr
```

#### Option B: Manual Install (Single File Example)

```bash
# Example: copy only keybindings and look-and-feel
cp -a hypr/bindings.lua ~/.config/hypr/
cp -a hypr/looknfeel.lua ~/.config/hypr/
hyprctl reload
```

---

### Part 7: Terminal, Shell & Dev Tool Configs

Installs `.bashrc`, `.bash_profile`, `.XCompose`, `alacritty`, `btop`, `chromium-flags.conf`, `fastfetch`, `foot`, `ghostty`, `git/config`, `kitty`, `lazygit`, `mimeapps.list`, and `hyprland-mimeapps.list`.

#### Option A: One-Command Install

```bash
./restore.sh --only terminal
```

#### Option B: Manual Install (Pick Specific Tools)

```bash
# Example: install only Ghostty + Fastfetch + Lazygit configs
rsync -a home/.config/ghostty/ ~/.config/ghostty/
rsync -a home/.config/fastfetch/ ~/.config/fastfetch/
rsync -a home/.config/lazygit/ ~/.config/lazygit/
```

> **Reminder:** If you copy `home/.config/git/config`, update `[user]` (`name` and `email`) to your own.

---

### Part 8: Packages (`pacman`, AUR, Flatpak)

Installs the explicit package lists in `manifests/packages-pacman.txt`, `manifests/packages-aur.txt`, and `manifests/packages-flatpak.txt`.

#### Option A: One-Command Install

```bash
./restore.sh --only packages
```

#### Option B: Manual Install

```bash
# Official Arch repo packages
sudo pacman -S --needed - < manifests/packages-pacman.txt

# AUR packages (via yay)
yay -S --needed - < manifests/packages-aur.txt

# Flatpak apps
xargs -r -a manifests/packages-flatpak.txt -I{} flatpak install -y {}
```

---

## Backup & Maintenance (For Your Own Fork)

If you fork this repository for your own machine:

```bash
# Snapshot current machine into repo (runs secret scan automatically)
~/omarchy-dotfiles/backup.sh

# Preview what would change without modifying files
~/omarchy-dotfiles/backup.sh --dry-run

# Snapshot, commit, and push in one command
~/omarchy-dotfiles/backup.sh --push
```

> **Never committed:** SSH keys (`~/.ssh`), GPG keys (`~/.gnupg`), `gh` tokens, browser profiles/cookies, `.env` files, `accounts.json`, `antigravity-profiles.json`, or `*.bak.*` clutter. Back up SSH/GPG keys separately in a password manager or encrypted drive.
