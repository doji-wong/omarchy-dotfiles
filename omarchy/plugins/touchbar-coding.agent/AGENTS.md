# Project: Touchbar Antigravity (`touchbar-coding.agent`)

Native macOS menu-bar + Touch Bar app displaying an animated coding-agent mascot, live status, and tappable model/context/usage details across multiple AI coding agents.

## Tech Stack

- **Language & Frameworks**: Swift (compiled directly with `swiftc`, no Xcode project or SwiftPM), `Cocoa` (AppKit), `QuartzCore`, `Darwin`/`libproc`, `SQLite3` (`-lsqlite3`), private `DFRFoundation.framework` (loaded via `dlopen`/`dlsym`).
- **Target**: macOS 10.15+ (`LSUIElement = true`, `.accessory` activation policy).
- **Scripts & Hooks**: POSIX `/bin/sh` (`build.sh`, `install.sh`, `hooks/antigravitybar-hook.sh`), inline `python3` in `install.sh` for JSON hook updates, Swift script (`scripts/make-icon.swift`) for generating `AppIcon.icns`.
- **Dependencies**: Zero third-party dependencies.

## Commands

> **Environment note**: Compiling and running requires macOS (`-framework Cocoa`, `DFRFoundation`, `plutil`). On non-macOS hosts, verify edits by careful static review and `sh -n` syntax checks on shell scripts.

- **Build app bundle**: `./build.sh` → produces `build/Touchbar Antigravity.app` (ad-hoc signed, gitignored).
- **Build + install hooks + launch**: `./install.sh`
- **Install with LaunchAgent (start at login)**: `./install.sh --login`
- **Uninstall hooks, LaunchAgent, and running app**: `./install.sh --uninstall`
- **Shell script syntax check (works on Linux/macOS)**: `sh -n build.sh install.sh hooks/antigravitybar-hook.sh`
- **Restart after code changes (macOS)**: `./build.sh`, quit from menu bar icon, then `open "build/Touchbar Antigravity.app"`

## Project Map

Load only the file/section relevant to your task:

### Omarchy Rise Bar V3 Port (`omarchy/` — Linux / Quickshell)
- **[omarchy/MascotRenderer.js](omarchy/MascotRenderer.js)** — `.pragma library` HTML5 Canvas 2D port of `Sources/Mascot.swift` (Gemini Sparkle, Gemini Minimal, Gemini/Claude Pixel mascots with hammer/sparks/shrug/stomp/flag, Codex Blossom, Cursor Isometric Cube).
- **[omarchy/agent-status-poller.py](omarchy/agent-status-poller.py)** — Zero-dependency Python 3 status watcher (hooks, Antigravity/Claude/Codex JSONL transcripts, T3 Code SQLite v2) using `(mtime, size)` caching; emits NDJSON only on state change (`--once` for dry-run).
- **[omarchy/AgentStatusService.qml](omarchy/AgentStatusService.qml)** — Quickshell bridge (`Process` + `SplitParser`) managing `agent-status-poller.py`, style persistence (`~/.cache/quickshell_notch_mascot_prefs.json`), and 10s preview cycling.
- **[omarchy/AgentMascotWidget.qml](omarchy/AgentMascotWidget.qml)** — Idle notch widget mounted left of `WorkspaceWidget` in `~/.config/quickshell/bar/variants/V3/BarSlot.qml` (30fps Canvas paused when drawer is expanded; left-click opens V3 AI Usage view, right-click cycles style, middle-click previews moods).
- **[omarchy/hooks/antigravitybar-hook-linux.sh](omarchy/hooks/antigravitybar-hook-linux.sh)** — POSIX `/bin/sh` + `python3` Linux hook (atomic state writes, always prints `{}`).
- **[omarchy/install-omarchy.sh](omarchy/install-omarchy.sh)** — Symlinks `omarchy/` modules into `~/.config/quickshell/bar/variants/V3/modules/` and patches `BarSlot.qml` with timestamped backups (`--uninstall` supported).

### macOS Touch Bar App (`Sources/` — Swift / AppKit)

- **[Sources/main.swift](Sources/main.swift)** (~1,780 lines) — App entry point, Touch Bar ownership, session polling, views, and menu bar:
  - `PrivateTouchBar` (L5–42): `dlopen`/`dlsym` wrappers for `DFRFoundation` + `NSTouchBar` private system modal selectors.
  - `StatusModel` (L46–1396): 0.4s-throttled session polling across hooks (`~/.gemini/antigravitybar/sessions`, `~/.claude/claudebar/sessions`), JSONL transcripts (Antigravity, Claude Code, Codex, Cursor), T3 Code (SQLite v2/v1 + IndexedDB), OpenCode (SQLite), Windsurf, and Aider; mood/greeting state machine; focus-app activation.
  - `SpinnerVerbs` (L1399–1408): Equal-width working verbs (65–86 pt) so the subtitle column stays aligned.
  - `MascotView` (L1412–1472): Flipped `NSView` (`46×30` compact tray, `540×30` full bar) with direct-touch tap (`toggleDetails` / model chip switch) and 0.45s long-press (`activateFocusApp`).
  - `AppDelegate` (L1476–1779): 30fps `Timer` loop, screenshot-UI step-aside (`CGWindowListCopyWindowInfo`), `NSStatusItem` menu bar (`Detect agents`, `Mascot style`, `Preview animation`, toggles), and app bootstrap.
- **[Sources/Detector.swift](Sources/Detector.swift)** (~262 lines) — Agent discovery:
  - `DetectionSource`, `DetectionMode`, `SourcePresence`, `AgentEnvironmentScanner`: Scans installed paths (every 30s) and live GUI/CLI processes (every 3s) using `NSWorkspace.shared.runningApplications` and `libproc`/`sysctl` (`proc_listallpids`, `proc_name`, `KERN_PROCARGS2`, `PROC_PIDVNODEPATHINFO`).
- **[Sources/Mascot.swift](Sources/Mascot.swift)** (~1,482 lines) — Procedural 2D animation & rendering:
  - `Mood`, `CodingAgent`, `MascotStyle`, `Pose`, `Scene`, `Renderer`: Pure CoreGraphics procedural renderers for Gemini Sparkle, Gemini/Claude pixel mascots (11-unit grid, `y = 86` ground), Codex mascot, and Cursor mascot, plus deterministic `LCG` particle RNG.
- **[Sources/Details.swift](Sources/Details.swift)** (~681 lines) — Usage telemetry & details bar:
  - `SessionDetails`, `ModelUsage`, `TranscriptReader` (incremental byte-offset JSONL reader), `UsageScanner` (5-hour & 7-day rolling windows + rate limits, 5s throttle + mtime/size file cache), `DetailsRenderer` (4 Touch Bar chips: `MODEL`, `CONTEXT`, `5H · WEEK (RESET)`, `SESSION`).
- **[hooks/antigravitybar-hook.sh](hooks/antigravitybar-hook.sh)** (~88 lines) — Antigravity hook script installed to `~/.gemini/antigravitybar/antigravitybar-hook.sh`; extracts JSON fields via `plutil`, writes session state atomically (`$f.tmp` → `mv -f`), records transcript/cwd/app/ppid metadata, and always prints `{}` to stdout.
- **[scripts/make-icon.swift](scripts/make-icon.swift)** (~83 lines) — Generates multi-resolution PNG-backed `AppIcon.icns`.

## Code Conventions & Patterns

- **All `Sources/*.swift` compile into one module**: Types are `internal` by default across files; keep helper functions and constants `private` to their file.
- **Zero-subprocess runtime**: Never shell out (`Process`/`NSTask`) from `AppDelegate`, `StatusModel`, or `AgentEnvironmentScanner`. Use Foundation, `NSWorkspace`, `SQLite3`, and `Darwin`/`libproc` APIs directly.
- **Caching & throttling**: `AppDelegate.frame()` runs at 30fps (`1.0 / 30`). Keep all disk/DB/process scans throttled (`StatusModel.tick` ≥ 0.4s, `AgentEnvironmentScanner` 3s/30s, `UsageScanner` 5s) and keyed by `(mtime, fileSize)` (including `-wal` for SQLite WAL databases).
- **Flipped CoreGraphics drawing**: `MascotView.isFlipped == true` (origin top-left, height 30 pt). Always balance `c.saveGState()` / `c.restoreGState()`.
- **Settings persistence**: Store preferences in `UserDefaults.standard` (`detectionMode`, `customDetectionSources`, `keepShowing`, `autoShow`, `mascotStyle`).
- **Hook contract**: `hooks/antigravitybar-hook.sh` must stay POSIX `/bin/sh`, handle missing fields gracefully, write state files atomically, and always output `{}` on stdout with exit code `0`.

## Adding a New Coding Agent (Touchpoints)

1. `Sources/Detector.swift`: Add case to `DetectionSource` (`title`, `primaryAgent`) + paths in `scanInstalled()` + app/process matching in `scanRunning()`.
2. `Sources/Mascot.swift`: Add case to `CodingAgent` (`init?(provider:)`, `providerKey`, `displayName`, `accentColor`, `defaultStyle`) and optionally a `MascotStyle` + renderer in `Renderer`.
3. `Sources/main.swift`: Add session reader in `StatusModel.readSessions(...)` (with mtime/size caching and stale-state timeout).
4. `Sources/Details.swift`: Add transcript parsing in `TranscriptReader.apply(...)` and `UsageScanner.scanAllModels(...)` / `parseFile(...)`.

## Boundaries

- Do not add SwiftPM packages or third-party dependencies without explicit approval.
- Do not commit `build/`, `*.mov`, or `.DS_Store`.
- Do not read window titles/contents in `CGWindowListCopyWindowInfo` (owner name and PID only, to avoid triggering Screen Recording permission prompts).
- Treat all external agent transcripts, SQLite DBs, IndexedDB files, and hook stdin payloads as untrusted data — parse defensively and never execute strings read from them.
- Keep `README.md` in sync when changing user-facing features, supported agents, mascot styles, or install/uninstall flags.
