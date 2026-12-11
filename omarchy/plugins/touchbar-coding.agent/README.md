# Touchbar Antigravity

A little Gemini Antigravity mascot on your MacBook Touch Bar that shows what Gemini Antigravity is doing!

## What it shows

- **Local-time greetings** — pops up with a time-aware greeting (*Good morning!*, *Good afternoon!*, *Good evening!*, *Good night!*) on launch, after waking from sleep, or when you've been away/idle.
- **Ready** — idling and looking around while waiting for your prompt.
- **Building** — hammering away with sparks and bricks while Antigravity thinks and runs tools.
- **Needs you** — shrugging with a floating `?` when Antigravity asks you a question.
- **Done** — celebrating with confetti and waving a checkered flag when a turn finishes.

## Tap and hold

- **Tap** the mascot to toggle your usage view: model, context window gauge, **5-hour & weekly usage with reset countdowns (`↻`)**, and session info — automatically matching the active coding agent or selected mascot (Antigravity, Claude Code, or Codex).
- **Tap the `MODEL ▸` chip** while usage is open to cycle between models for that coding agent.
- **Hold** the mascot to jump back to your Antigravity session.

## Install

Open Terminal and go to the project folder:
```bash
cd path/to/touchbar-claude
```

Run the installer. It builds the app, sets up the Gemini Antigravity hooks in `~/.gemini/config/hooks.json`, and starts it:
```bash
./install.sh
```

To have it start on its own every time you log in, run this once instead:
```bash
./install.sh --login
```

## Everyday use

You only need to install once. After that:

- **Start it** (for example after restarting your Mac): `open "build/Touchbar Antigravity.app"`
- **After changing the code:** `./build.sh`, then quit Touchbar Antigravity from its menu bar icon and open it again
- **Choose what to detect:** menu bar icon → Detect agents (**Auto-Detect (Installed & Active)** automatically discovers and monitors whichever CLI/terminal and IDE coding agents are installed or running — Antigravity, Claude Code, OpenAI Codex, T3 Code, Cursor, OpenCode, Windsurf, and Aider — or toggle individual sources manually)
- **Switch mascot style:** menu bar icon → Mascot style (**Auto (Match Active Agent)** dynamically switches between Gemini Sparkle, Claude Code Mascot, Codex Mascot, and Cursor Mascot depending on which coding agent is active; or pin any style manually)
- **Preview an animation:** menu bar icon → Preview animation
- **Stop it:** menu bar icon → Quit Touchbar Antigravity

## Omarchy Rise Bar V3 (Linux / Quickshell Notch)

Run the animated coding-agent mascot directly inside **Omarchy Rise Bar V3**'s idle notch beside your workspace dots:

```bash
./omarchy/install-omarchy.sh
```

- **Adaptive notch chip**: Shows a compact animated mascot left of the workspace dots when idle, and smoothly expands with live status (`Forging…`, `Needs you`, `Done`) when Antigravity, Claude Code, Codex, or T3 Code is active.
- **Idle to-do thoughts & quarter-hour chime**: While idle (and right after an agent finishes), surfaces reminders from unchecked tasks (`- [ ] ...`) in `~/Documents/Vault/to-do/` (today's `YYYY-MM-DD.md` note or latest note; override path with `MASCOT_TODO_DIR`), falling back to time-of-day greetings when none exist, and announces the current time every quarter hour (`:00`, `:15`, `:30`, `:45`). Text wider than the 200px notch slot scrolls once as a marquee (soft edge fades) while the mascot's eyes follow along; long to-dos hide after one pass, and tasks are trimmed at a word boundary past 120 characters.
- **Left-click**: Opens the V3 **AI Agent Usage** notch view.
- **Right-click**: Cycles mascot styles (`Auto`, `Sparkle`, `Gemini Pixel`, `Claude Pixel`, `Codex`, `Cursor`, `Minimal`) — saved automatically.
- **Middle-click**: Previews animations (`Building` → `Waiting` → `Done` → `Live`) for 10 seconds.
- **Completion voice**: In **Notch Settings → Mascot**, turn on spoken announcements and edit the shared completion phrase (default “Done coding.”). Select Codex, Claude Code, Antigravity, or T3 Code and click **Preview** to hear its voice. Playback runs offline, using Piper when its local English voices are available and Qt Speech with Flite otherwise. On Omarchy, install the speech support with `omarchy pkg add qt6-speech flite`. For the optional Piper voices:

  ```sh
  uv tool install --python 3.12 piper-tts
  "$(uv tool dir)/piper-tts/bin/python" -m piper_tts.download_voices \
    en_US-lessac-medium en_US-ryan-medium \
    --data-dir "${XDG_DATA_HOME:-$HOME/.local/share}/touchbar-antigravity/voices"
  ```
- **Uninstall**: `./omarchy/install-omarchy.sh --uninstall`

---

## Uninstall (macOS)
```bash
./install.sh --uninstall
```

## Omarchy idle performance

The Linux status bridge checks known recent transcripts every second, but scans
historical directories only once every five seconds. New or resumed sessions
without hooks may take up to five seconds to appear. Parsed inactive transcripts
expire after ten minutes. The notch mascot uses 15fps for idle motion and 30fps
for active moods, and pauses while the drawer is expanded.
