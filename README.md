# Omarchy Dotfiles

My [Omarchy](https://omarchy.org/) (Arch Linux + Hyprland) dotfiles, tested on **Omarchy `4.6.1-1`**.

> **Compatibility:** Notch, Desktop Widgets, plugins, and Hyprland Lua configs are built for **Omarchy 4.x** and will not work standalone on vanilla Arch + Hyprland. On other Linux distros, use `./restore.sh --only terminal` for the portable shell, terminal, and dev tool configs.

![Desktop setup with Notch, Desktop Widgets, and floating glass Dock](assets/desktop.png)

Includes:
- Omarchy Rise Bar (Notch)
- Desktop Widgets (`doji.desktop-widgets` and `riseAppearance`)
- Docks (`macos.dock` and `arcdock`)
- Omarchy plugins (custom `doji.*` plugins and third-party plugins)
- Themes (`rise-dark`, `rise-light`, `mechanoonna`, plus `hinterlands` via git)
- Omarchy shell config and hooks
- Hyprland config
- Terminal, shell, and dev tool configs (`.bashrc`, `alacritty`, `foot`, `kitty`, `ghostty`, `fastfetch`, `btop`, `lazygit`, `git`)
- Package lists (`pacman`, AUR, Flatpak)

You can install everything or pick only the parts you want.

## Highlights

### Notch

![Notch walkthrough](assets/notch-walkthrough.gif)

*[Download full 60fps MP4 walkthrough](assets/notch-walkthrough.mp4)*

- Compact top-center Quickshell bar with hover-to-expand Overview bento grid, workspace dots, and live AI agent status
- Built-in panels for AI usage, audio, Bluetooth, Wi-Fi, brightness, power profile, weather, calendar, media, notifications, Arch updates, and Settings
- Hardware modules for Akko keyboard battery and Soundcore Q20i headset
- Syncs colors automatically when you switch Omarchy themes

### Desktop Widgets

![Desktop Widgets](assets/desktop-widgets.png)

- Clock, calendar, weather, and media player cards
- AI usage and rate-limit cards for Claude, Antigravity, and Codex (5h and weekly windows with reset countdowns)
- GitHub contribution grid and activity radar, plus Obsidian vault support
- Glass and accent styling shared with Notch through `riseAppearance`

### Dock

![Floating glass Dock](assets/dock.png)

- **`macos.dock`** (active): floating bottom dock with pinned apps, running indicators, hover window previews, Alt+Tab switcher, custom icon overrides, and Downloads/Trash
- **`io.github.claudsondouglas.arcdock`** (included): alternative dock with hover magnification

<details>
<summary>Arc Dock preview</summary>

![Arc Dock preview](omarchy/plugins/io.github.claudsondouglas.arcdock/preview.png)

</details>

### Plugins

| Plugin | Features |
| --- | --- |
| `doji.desktop-widgets` | Clock, calendar, weather, music, GitHub stats, Obsidian, and AI usage cards |
| `riseAppearance` | Shared glass and accent styling for Notch and Desktop Widgets |
| `macos.dock` | Floating glass dock with pinning, window previews, and custom icons |
| `io.github.claudsondouglas.arcdock` | Alternative Arc-style dock with magnification |
| `doji.agents` / `doji.agents-v2` | Bar panel showing Antigravity, Claude Code, Codex, and Fireworks rate limits and token usage |
| `doji.menu` | Custom floating search and command launcher for Omarchy |
| `doji.notifications` / `doji.notifications-service` | Custom notification center and bell widget |
| `doji.akko` | Akko 5075B Plus keyboard battery and status widget |
| `doji.soundcore-q20i` | Soundcore Q20i headset battery and mode widget |
| `dorneles.convert-orb` | Radial menu for converting files between formats |
| `io.github.thisisgm.flea-shelf` | Quick file shelf bar widget |
| `jankeesvw.github-build-monitor` | GitHub Actions commit build status in the bar |
| `touchbar-coding.agent` | Coding-agent status and usage mascot |

## Full install

Make sure you have `git` and `rsync` (`sudo pacman -S --needed git rsync`). `yay` and `flatpak` are optional.

```bash
git clone https://github.com/doji-wong/omarchy-dotfiles.git ~/omarchy-dotfiles
cd ~/omarchy-dotfiles

# Preview first (changes nothing)
./restore.sh --dry-run

# Recommended on a different machine or monitor setup
./restore.sh --skip-monitors
```

Other full-install options:
- `./restore.sh`: full install including `monitors.lua`
- `./restore.sh --skip-packages --skip-monitors`: configs, plugins, and themes only

Before writing anything, `restore.sh` runs an Omarchy preflight check and backs up your existing `~/.config/hypr`, `~/.config/omarchy`, and `~/.config/quickshell` to `~/.config-pre-restore-<timestamp>/`. It also preserves any existing `~/.config/git/config` and automatically remaps Desktop Widgets to your active monitor if `DP-2` / `HDMI-A-1` aren't connected.

After installing:
1. If you didn't already have a `~/.config/git/config`, set your Git identity:
   ```bash
   git config --global user.name "Your Name"
   git config --global user.email "you@example.com"
   ```
2. Optionally set `githubUsername` and `obsidianVaultPath` in `~/.local/state/omarchy/desktop-widgets.json`.
3. Check `~/.config/hypr/monitors.lua` if you used `--skip-monitors`.
4. Log out and back in.

## Install only what you want

All commands below assume you already cloned the repo and are inside `~/omarchy-dotfiles`. You can combine parts with commas, like `./restore.sh --only notch,desktop-widgets`.

### 1. Omarchy Rise Bar (Notch)

Installs the Quickshell Rise Bar (Notch), `qs-barctl`, `~/.config/notch/settings.toml`, the boot and theme hooks, and Notch preferences. To update Notch, pull the latest changes and run the install command again.

```bash
./restore.sh --only notch
```

Or copy manually:

```bash
mkdir -p ~/.config/quickshell/bar ~/.config/quickshell/bin ~/.config/notch \
         ~/.config/omarchy/hooks/post-boot.d ~/.config/omarchy/hooks/theme-set.d \
         ~/.local/state/quickshell-rise ~/.cache

rsync -a quickshell-notch/bar/ ~/.config/quickshell/bar/
rsync -a quickshell-notch/bin/ ~/.config/quickshell/bin/
rsync -a quickshell-notch/notch/ ~/.config/notch/
cp -a quickshell-notch/state/active-variant ~/.local/state/quickshell-rise/active-variant
rsync -a quickshell-notch/cache-prefs/ ~/.cache/

cp -a omarchy/config/hooks/post-boot.d/quickshell-rise ~/.config/omarchy/hooks/post-boot.d/
cp -a omarchy/config/hooks/theme-set.d/50-quickshell-bar.sh ~/.config/omarchy/hooks/theme-set.d/
chmod +x ~/.config/quickshell/bin/qs-barctl \
         ~/.config/omarchy/hooks/post-boot.d/quickshell-rise \
         ~/.config/omarchy/hooks/theme-set.d/50-quickshell-bar.sh

~/.config/omarchy/hooks/post-boot.d/quickshell-rise
```

### 2. Desktop Widgets

Installs `doji.desktop-widgets` (clock, calendar, weather, music, GitHub, Obsidian, AI usage), `riseAppearance`, the collector scripts in `~/.config/omarchy/agents/`, and saved widget positions.

```bash
./restore.sh --only desktop-widgets
```

Or copy manually:

```bash
mkdir -p ~/.config/omarchy/plugins ~/.config/omarchy/agents \
         ~/.local/state/omarchy ~/.local/state/quickshell-rise ~/.cache

rsync -a omarchy/plugins/doji.desktop-widgets/ ~/.config/omarchy/plugins/doji.desktop-widgets/
rsync -a omarchy/plugins/riseAppearance/ ~/.config/omarchy/plugins/riseAppearance/
rsync -a omarchy/agents/ ~/.config/omarchy/agents/
chmod +x ~/.config/omarchy/agents/update.sh

cp -a quickshell-notch/state/desktop-widgets.json ~/.local/state/omarchy/
cp -a quickshell-notch/state/desktop-widgets-daily-ask.json ~/.local/state/omarchy/
cp -a quickshell-notch/state/ai-widget.json ~/.local/state/quickshell-rise/
cp -a quickshell-notch/cache-prefs/quickshell_widgets_v2 ~/.cache/

omarchy plugin enable doji.desktop-widgets
omarchy restart shell
```

`restore.sh` automatically remaps widget screens to your active Hyprland monitor. Edit `~/.local/state/omarchy/desktop-widgets.json` afterward if you want to set your `githubUsername` or `obsidianVaultPath`.

### 3. Omarchy Plugins

Install all plugins:

```bash
./restore.sh --only plugins
```

Install one or more specific plugins:

```bash
./restore.sh --plugin macos.dock
./restore.sh --plugin macos.dock --plugin dorneles.convert-orb
```

Or copy a single plugin manually:

```bash
PLUGIN="macos.dock"
mkdir -p ~/.config/omarchy/plugins/"$PLUGIN"
rsync -a "omarchy/plugins/$PLUGIN/" ~/.config/omarchy/plugins/"$PLUGIN"/
omarchy plugin enable "$PLUGIN"
omarchy restart shell
```

See the [Plugins](#plugins) table above for the full list of included plugins in `omarchy/plugins/`.

### 4. Themes

Installs `rise-dark`, `rise-light`, `mechanoonna`, and clones `hinterlands`.

```bash
./restore.sh --only themes
```

Add `--only-configs` to skip cloning `hinterlands`.

Or install a single theme manually:

```bash
mkdir -p ~/.config/omarchy/themes
rsync -a omarchy/themes-local/rise-dark/ ~/.config/omarchy/themes/rise-dark/
omarchy theme set "Rise Dark"
```

### 5. Omarchy Core Config and Hooks

Installs `shell.json`, `shell.toml`, dock/menu configs, `extensions/`, `hooks/`, `branding/`, and `defaults/`.

```bash
./restore.sh --only omarchy-core
```

Or copy manually:

```bash
rsync -a omarchy/config/ ~/.config/omarchy/
omarchy restart shell
```

### 6. Hyprland Config

Installs `bindings.lua`, `looknfeel.lua`, `input.lua`, `gaming.lua`, `hyprland.lua`, `autostart.lua`, `hyprsunset.conf`, and `xdph.conf`.

```bash
./restore.sh --only hypr --skip-monitors
```

Drop `--skip-monitors` if you also want `monitors.lua` and `monitors.conf`.

Or copy specific files manually:

```bash
cp -a hypr/bindings.lua ~/.config/hypr/
cp -a hypr/looknfeel.lua ~/.config/hypr/
hyprctl reload
```

### 7. Terminal, Shell, and Dev Configs

Installs `.bashrc`, `.bash_profile`, `.XCompose`, `alacritty`, `btop`, `chromium-flags.conf`, `fastfetch`, `foot`, `ghostty`, `git/config`, `kitty`, `lazygit`, `mimeapps.list`, and `hyprland-mimeapps.list`.

```bash
./restore.sh --only terminal
```

Or copy just the tools you use:

```bash
rsync -a home/.config/ghostty/ ~/.config/ghostty/
rsync -a home/.config/fastfetch/ ~/.config/fastfetch/
rsync -a home/.config/lazygit/ ~/.config/lazygit/
```

`restore.sh` preserves your existing `~/.config/git/config` if one is already present. On a fresh machine, set your Git `user.name` and `user.email` afterward.

### 8. Packages

Installs the lists in `manifests/packages-pacman.txt`, `manifests/packages-aur.txt`, and `manifests/packages-flatpak.txt` (hardware-specific CPU microcode, GPU drivers, and kernel packages are excluded).

```bash
./restore.sh --only packages
```

Or install manually:

```bash
sudo pacman -S --needed - < manifests/packages-pacman.txt
yay -S --needed - < manifests/packages-aur.txt
xargs -r -a manifests/packages-flatpak.txt -I{} flatpak install -y {}
```

## Updating a fork with `backup.sh`

```bash
# Copy current machine configs into the repo (runs a secret check)
~/omarchy-dotfiles/backup.sh

# Preview without changing files
~/omarchy-dotfiles/backup.sh --dry-run

# Backup, commit, and push
~/omarchy-dotfiles/backup.sh --push
```

`backup.sh` never copies SSH keys, GPG keys, `gh` tokens, browser profiles, `.env` files, `accounts.json`, `antigravity-profiles.json`, or `*.bak.*` files.

## License

MIT — see [LICENSE](LICENSE). Third-party vendored plugins under `omarchy/plugins/` retain their respective upstream licenses.
