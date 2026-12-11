<div align="center">

# Omarchy Rise

A dark-glass desktop setup for [Omarchy](https://omarchy.org/) (Arch Linux + Hyprland), built around a top-center Quickshell Notch, desktop widgets, and a floating glass dock.

**Omarchy `4.6.1-1`** · **Hyprland** · **Quickshell** · **[MIT License](LICENSE)**

[Showcase](#showcase) · [Quick start](#quick-start) · [Modular install](#modular-install) · [Plugins](#plugins) · [Backup](#syncing-a-fork)

<br>

![Omarchy Rise desktop with Notch, Desktop Widgets, and floating glass Dock](assets/desktop.png)

</div>

> **Compatibility:** Notch, Desktop Widgets, plugins, and the Hyprland Lua configs require **Omarchy 4.x** and will not run standalone on vanilla Arch + Hyprland. On other Linux distros, `./restore.sh --only terminal` installs only the portable shell, terminal, and dev configs.

## Showcase

### Notch

![Notch walkthrough](assets/notch-walkthrough.gif)

*[Download full 60fps MP4](assets/notch-walkthrough.mp4)*

A top-center Quickshell bar that expands on hover into a configurable Overview grid. It includes panels for AI usage, audio, Bluetooth, Wi-Fi, brightness, power profiles, weather, calendar, media, notifications, Arch updates, and settings.

- **Dynamic Bluetooth panel:** shows BlueZ battery readouts and device icons for any paired device, and automatically reveals extra controls when supported hardware (Akko 5075B+, Soundcore Q20i, DualShock 4) is paired or connected.
- **Theme sync:** updates colors automatically through Omarchy's `theme-set.d` hook whenever you switch themes.

### Desktop Widgets

![Desktop Widgets](assets/desktop-widgets.png)

Modular desktop cards built with `doji.desktop-widgets` and styled alongside Notch via `riseAppearance`:

- Clock, calendar, weather, and media controls
- AI usage and rate-limit cards for Claude, Antigravity, and Codex (5-hour and weekly windows with reset timers)
- GitHub contribution grid, activity radar, and optional Obsidian vault view

### Dock

![Floating glass Dock](assets/dock.png)

Uses `io.github.claudsondouglas.arcdock` for a bottom glass dock with hover magnification, monochrome icon mode, pinned apps, running indicators, and Trash. Its glass tint and shadow primitives are also shared with `doji.menu`, `doji.agents`, and Desktop Widgets.

## What's included

| Component | Contents |
| --- | --- |
| **Notch** | Quickshell Rise Bar (`quickshell-notch/`), `qs-barctl`, `~/.config/notch/settings.toml`, boot and theme hooks |
| **Desktop Widgets** | `doji.desktop-widgets`, `riseAppearance`, collector scripts (`~/.config/omarchy/agents/`), layout state |
| **Dock & Plugins** | `io.github.claudsondouglas.arcdock`, `doji.*` plugins, and third-party Omarchy plugins |
| **Themes** | `rise-dark`, `rise-light`, `mechanoonna`, plus `hinterlands` (cloned from git) |
| **Hyprland** | Lua configs (`bindings.lua`, `looknfeel.lua`, `input.lua`, `gaming.lua`, `hyprland.lua`, `autostart.lua`) |
| **Terminal & Dev** | `.bashrc`, `.bash_profile`, `foot`, `alacritty`, `kitty`, `ghostty`, `fastfetch`, `btop`, `lazygit`, `git` |
| **Packages** | `pacman`, AUR, and Flatpak manifests (hardware-specific CPU/GPU drivers and kernels excluded) |

## Plugins

| Plugin | What it does |
| --- | --- |
| `doji.desktop-widgets` | Clock, calendar, weather, music, GitHub stats, Obsidian, and AI usage cards |
| `riseAppearance` | Shared glass and accent styling for Notch and Desktop Widgets |
| `io.github.claudsondouglas.arcdock` | Floating glass dock with hover magnification and monochrome icons |
| `doji.agents` / `doji.agents-v2` | Bar panel showing Antigravity, Claude Code, Codex, and Fireworks rate limits and token usage |
| `doji.menu` | Floating search and command launcher for Omarchy |
| `doji.notifications` / `doji.notifications-service` | Notification center and bell widget |
| `dorneles.convert-orb` | Radial menu for converting files between formats |
| `io.github.thisisgm.flea-shelf` | Quick file shelf bar widget |
| `jankeesvw.github-build-monitor` | GitHub Actions commit build status in the bar |
| `touchbar-coding.agent` | Coding-agent status and usage mascot |

## Quick start

Install `git` and `rsync` if you do not have them (`sudo pacman -S --needed git rsync`). `yay` and `flatpak` are optional.

```bash
git clone https://github.com/doji-wong/omarchy-dotfiles.git ~/omarchy-dotfiles
cd ~/omarchy-dotfiles

# Preview changes without modifying anything
./restore.sh --dry-run

# Recommended on a different machine or monitor layout
./restore.sh --skip-monitors
```

Other restore options:
- `./restore.sh`: full install including `monitors.lua`
- `./restore.sh --skip-packages --skip-monitors`: configs, plugins, and themes only

Before writing files, `restore.sh` checks for Omarchy and backs up existing `~/.config/hypr`, `~/.config/omarchy`, and `~/.config/quickshell` to `~/.config-pre-restore-<timestamp>/`. It preserves any existing `~/.config/git/config` and remaps Desktop Widgets to your active Hyprland monitor if `DP-2` or `HDMI-A-1` is not connected.

After restoring:
1. If you did not already have a `~/.config/git/config`, set your Git identity:
   ```bash
   git config --global user.name "Your Name"
   git config --global user.email "you@example.com"
   ```
2. Optionally set `githubUsername` and `obsidianVaultPath` in `~/.local/state/omarchy/desktop-widgets.json`.
3. Review `~/.config/hypr/monitors.lua` if you used `--skip-monitors`.
4. Log out and back in.

## Modular install

Every command below runs from `~/omarchy-dotfiles`. You can combine components with commas, for example `./restore.sh --only notch,desktop-widgets`.

| Component | Command |
| --- | --- |
| Notch bar + hooks | `./restore.sh --only notch` |
| Desktop Widgets + collectors | `./restore.sh --only desktop-widgets` |
| All plugins | `./restore.sh --only plugins` |
| Single plugin | `./restore.sh --plugin io.github.claudsondouglas.arcdock` |
| Themes (`rise-dark`, `rise-light`, `mechanoonna`, `hinterlands`) | `./restore.sh --only themes` |
| Omarchy core config & hooks | `./restore.sh --only omarchy-core` |
| Hyprland Lua configs | `./restore.sh --only hypr --skip-monitors` |
| Terminal, shell & dev configs (portable) | `./restore.sh --only terminal` |
| Packages (`pacman`, AUR, Flatpak) | `./restore.sh --only packages` |

<details>
<summary>Manual copy commands (without restore.sh)</summary>

**Notch**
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

**Desktop Widgets**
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

**Single plugin**
```bash
PLUGIN="io.github.claudsondouglas.arcdock"
mkdir -p ~/.config/omarchy/plugins/"$PLUGIN"
rsync -a "omarchy/plugins/$PLUGIN/" ~/.config/omarchy/plugins/"$PLUGIN"/
omarchy plugin enable "$PLUGIN"
omarchy restart shell
```

**Single theme**
```bash
mkdir -p ~/.config/omarchy/themes
rsync -a omarchy/themes-local/rise-dark/ ~/.config/omarchy/themes/rise-dark/
omarchy theme set "Rise Dark"
```

**Packages**
```bash
sudo pacman -S --needed - < manifests/packages-pacman.txt
yay -S --needed - < manifests/packages-aur.txt
xargs -r -a manifests/packages-flatpak.txt -I{} flatpak install -y {}
```

</details>

## Syncing a fork

```bash
# Copy local configs into the repo (includes a secret scan)
~/omarchy-dotfiles/backup.sh

# Preview without changing files
~/omarchy-dotfiles/backup.sh --dry-run

# Backup, commit, and push
~/omarchy-dotfiles/backup.sh --push
```

`backup.sh` skips SSH keys, GPG keys, `gh` tokens, browser profiles, `.env` files, `accounts.json`, `antigravity-profiles.json`, and `*.bak.*` files.

## License

MIT. See [LICENSE](LICENSE). Third-party vendored plugins under `omarchy/plugins/` keep their respective upstream licenses.
