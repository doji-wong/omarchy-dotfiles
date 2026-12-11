<div align="center">

# Omarchy Rise

A dark-glass desktop setup for [Omarchy 4.x](https://omarchy.org/) (Arch Linux + Hyprland).

[Install](#install) · [Modules](#install-only-what-you-want) · [License](#license)

<br>

![Omarchy Rise desktop](assets/desktop.png)

</div>

## Notch

![Notch walkthrough](assets/notch-walkthrough.gif)

Top-center Quickshell bar with an expandable Overview grid, built-in system and AI panels, dynamic Bluetooth battery readouts, and automatic Omarchy theme sync. ([MP4](assets/notch-walkthrough.mp4))

## Search Launcher

![Search Launcher demo](assets/launcher-demo.gif)

Floating glass launcher (`doji.menu`, `Super + D`) for searching apps, Omarchy actions, and running inline calculations. ([MP4](assets/launcher-demo.mp4))

## Desktop Widgets

![Desktop Widgets](assets/desktop-widgets.png)

Clock, calendar, weather, media, GitHub stats, Obsidian, and AI usage cards for Claude, Antigravity, and Codex.

## Dock

![Floating glass Dock demo](assets/dock-demo.gif)

Floating bottom glass dock (`io.github.claudsondouglas.arcdock`) with hover magnification, monochrome icons, and Trash. ([MP4](assets/dock-demo.mp4))

## Install

Requires **Omarchy 4.x** (`git` and `rsync` installed). For non-Omarchy Linux distros, only `--only terminal` is portable.

```bash
git clone https://github.com/doji-wong/omarchy-dotfiles.git ~/omarchy-dotfiles
cd ~/omarchy-dotfiles

# Preview first (changes nothing)
./restore.sh --dry-run

# Install on your machine (keeps your monitor layout)
./restore.sh --skip-monitors
```

`restore.sh` backs up your current configs first, preserves any existing `~/.config/git/config`, and maps Desktop Widgets to your active monitor automatically. Log out and back in when it finishes.

## Install only what you want

```bash
./restore.sh --only notch                  # Notch bar + hooks
./restore.sh --only desktop-widgets        # Desktop Widgets + collectors
./restore.sh --only themes                 # rise-dark, rise-light, mechanoonna, hinterlands
./restore.sh --only plugins                # All Omarchy plugins
./restore.sh --only hypr --skip-monitors   # Hyprland Lua configs
./restore.sh --only terminal               # Shell, terminals, btop, fastfetch, lazygit
./restore.sh --only packages               # pacman, AUR, and Flatpak lists
```

Combine components with commas (`./restore.sh --only notch,desktop-widgets`), or install one plugin with `./restore.sh --plugin <name>`.

<details>
<summary>Included plugins &amp; fork backup</summary>

**Plugins:** `doji.desktop-widgets`, `riseAppearance`, `io.github.claudsondouglas.arcdock`, `doji.agents`, `doji.agents-v2`, `doji.menu`, `doji.notifications`, `doji.notifications-service`, `dorneles.convert-orb`, `io.github.thisisgm.flea-shelf`, `jankeesvw.github-build-monitor`, `touchbar-coding.agent`.

**Sync your fork:**
```bash
~/omarchy-dotfiles/backup.sh --dry-run   # preview
~/omarchy-dotfiles/backup.sh --push      # backup, commit, and push
```

Optional widget config lives in `~/.local/state/omarchy/desktop-widgets.json` (`githubUsername`, `obsidianVaultPath`).

</details>

## License

MIT. See [LICENSE](LICENSE). Third-party plugins under `omarchy/plugins/` keep their own upstream licenses.
