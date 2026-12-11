# Aspi

Aspi is a local desktop-control and coding-agent Cowork app for inspecting visible windows and asking a desktop agent to act on them. Originally built for macOS by Bryl Lim, this checkout includes a full **Arch Linux / Omarchy (Hyprland + Quickshell)** port driven by your installed coding agent CLI (`claude`, `agy`, `codex`, `opencode`) with optional OpenAI-compatible/Ollama API fallback.

## Arch Linux / Omarchy Quickstart

- **One-time setup** (registers the `aspi` Omarchy shell plugin and binds `Super + Shift + A`):
  ```bash
  ./script/setup_linux.sh
  # Optional: also install ydotool (Wayland pointer clicks/scrolls) and enable AT-SPI2:
  ./script/setup_linux.sh --install-optional
  ```
- **Start the Linux daemon**:
  ```bash
  ./script/start.sh
  ```
- **Summon Aspi anywhere on Hyprland**:
  - `Super + Shift + A` (or `omarchy-shell aspi toggleMini`) — floating orange `"Ask Aspi..."` command pill
  - `omarchy-shell aspi openControl` — native 5-tab Control Panel
  - `http://127.0.0.1:<port>/control` — web control dashboard (read `baseURL` from `${TMPDIR:-/tmp}/aspi/runtime-manifest.json`)
- **Coding Agent Brain (no separate API key needed)**:
  - Defaults automatically to your installed coding agent (`claude`, switchable to `agy`, `codex`, `opencode`, or an optional API/Ollama endpoint in **Agent Modes**).
  - Exposes Aspi's desktop tools over stdio MCP (`python3 -m aspi_linux.mcp_server`) so the coding agent combines Cowork workspace/file/shell work with live Hyprland desktop control and the animated orange Aspi cursor overlay.
- **Run Linux tests**:
  ```bash
  python3 -m unittest discover -s tests_linux -v
  ```

### How Aspi decides what to do

Every request is sorted into a tier before the coding agent starts. Each run result carries it as `tier`.

| Tier | Example | What Aspi does |
|---|---|---|
| `instant` | "volume down", "open YouTube" | Built-in fast path, no AI call. |
| `answer` | "who invented Linux?" | No desktop snapshot, fresh session, up to 90 s, `quickModel` if set. |
| `quick` | "open Firefox and maximize it", "what's on my screen?" | App and window list; screenshot only for visual requests. Fresh session, up to 150 s, `quickModel` if set. |
| `task` | "find yesterday's PDF, rename it and open it" | Full snapshot, plan then verify each step, resumes the shared session, full `timeoutSeconds`. |

The sorting rules are in `aspi_linux/agent/classifier.py` (`classify_tier`). If a quick request turns out bigger, the agent switches to the plan-and-verify method on its own in the same run.

**Instructions are plain markdown** in `aspi_linux/prompts/`:

| File | Purpose |
|---|---|
| `AGENT.md` | Who Aspi is, how it works, the final-summary format |
| `SAFETY.md` | Guardrails; only the section for your `safetyMode` is sent |
| `TOOLS.md` | How to use the desktop tools (not sent for `answer`) |
| `tiers/answer.md`, `tiers/quick.md`, `tiers/task.md` | Per-tier method |
| `MEMORY.md` | When and how Aspi saves facts about you |

To change one without editing the plugin, copy it to the same path under `~/.config/aspi/prompts/` and edit the copy. Edits apply to the next request; no restart needed.

**Memory**: `~/.config/aspi/USER.md` is sent with every request. Edit it yourself, or say "remember that …" and Aspi appends a line.

**Faster model for simple requests**: set `quickModel` (for example `haiku` for Claude Code) via `POST /v1/agent/settings`. Empty means every tier uses `codingAgentModel`.

---

## Original macOS Documentation

Aspi is a local macOS desktop-control app for inspecting visible windows and asking a desktop agent to act on them. It ships as a signed `.app`, opens a native tabbed control window, exposes a loopback HTTP API, and shows an orange on-screen Aspi cursor while it highlights, clicks, types, scrolls, and moves windows.

Made by Bryl Lim.

## What It Does

- Lists visible macOS apps and windows.
- Lets you select a window and highlight it with the Aspi cursor.
- Runs natural-language desktop commands from the Agent tab.
- Can keep a microphone listener open from the Agent tab and auto-run spoken instructions after a short pause.
- Uses a local Gemma 4 MLX model through MLX-VLM by default, with no external API keys and no external LLM calls.
- Keeps an instant local parser available as an explicit diagnostic fallback mode.
- Reads window screenshots and Accessibility state for semantic targeting.
- Dispatches clicks, scrolling, text entry, key presses, secondary actions, and window move/resize operations.
- Provides a web fallback at `/control` plus a self-documenting local API.

## Interface

Aspi opens a native macOS window with two tabs:

- `Agent`: type commands like `open YouTube`, `click the address field`, or `type hello into Terminal`.
- `Settings`: view local API details, permission state, and Local Gemma/MLX setup controls.

The native app uses macOS materials and controls with orange as the primary accent. The default visible cursor is:

```json
{"id":"aspi","name":"Aspi","color":"#FF6A00"}
```

The app bundle includes local sound feedback: `move.mp3` when the visible cursor moves between windows, `click.mp3` when it clicks or activates a target, and `type.mp3` when it types.

## Start

```bash
./script/start.sh
```

The script builds the Swift package, creates/signs `Aspi.app`, installs it to `~/Applications/Aspi.app`, launches it, waits for the runtime manifest, prints the active local URL, and calls `/v1/bootstrap`.

Runtime metadata is written to:

```text
$TMPDIR/aspi/runtime-manifest.json
```

The manifest includes `baseURL`, permission status, bootstrap instructions, and route summaries. Clients should read this file instead of assuming a fixed port.

## Permissions

Aspi needs macOS privacy permissions for:

- Accessibility, to inspect and operate app UI.
- Screen Recording, to capture window screenshots.
- Microphone and Speech Recognition, to transcribe Agent-tab voice instructions when the mic toggle is enabled.

Launch development builds through the scripts so permissions attach to the signed app bundle:

```bash
./script/start.sh
```

or:

```bash
./script/build_and_run.sh run
```

If no signing identity is configured, `script/build_and_run.sh` calls `script/bootstrap_signing_identity.sh` to create a local development code-signing identity in:

```text
~/Library/Keychains/aspi-dev.keychain-db
```

If `/v1/bootstrap` reports missing permissions, grant them in System Settings, quit Aspi, and relaunch through `./script/start.sh`.

## Desktop Agent

The Agent tab and `/v1/agent/run` execute commands immediately. Common desktop commands use a reliable local fast path first so actions like opening, highlighting, fetching, typing, web search, and media controls feel instant. Ambiguous or visual requests use Local Gemma/MLX when the local model runner is ready, and Aspi validates every tool call locally.

The Agent tab also has a microphone toggle. When enabled, Aspi keeps listening, transcribes speech into the instruction field, runs the command after a short pause, clears the field, and keeps listening until you turn the microphone off from the Agent tab or the app menu.

Try these in the Agent tab:

```text
open YouTube
highlight Terminal
switch to Finder
click the address field in Safari
type hello into Terminal
press command f in Safari
scroll down in the selected window
open Safari then click the address bar then type openai.com then press return
bring Terminal here then type echo hello
move Terminal to 100, 200
resize Terminal to 900, 600
set frame Terminal 80 80 1000 700
```

Aspi talks to a loopback MLX server and asks Gemma to emit one desktop tool call at a time. It supports OpenAI-style tool calls, Gemma 4 native `<|tool_call>` output, and compact JSON fallback calls. Aspi still executes the real cursor/window actions itself, logs every tool call, and sends only text/window/Accessibility summaries and local screenshot file paths to the local model. Gemma 4 models use MLX-VLM; text-only MLX models use MLX-LM. The default model is:

```text
mlx-community/gemma-4-e4b-it-4bit
```

Use `Set Up Local Model` in Settings to let Aspi prepare everything from the GUI. If a compatible Python is missing, Aspi downloads a private standalone Python from `python-build-standalone`, creates a private environment, then installs the configured MLX runner. No Terminal commands, Homebrew install, or admin prompt should be needed.

The first setup downloads the private runtime into:

```text
~/Library/Application Support/Aspi/MLXRuntime
```

The first start may download the model to Aspi's Application Support model cache.
Gemma 4 uses MLX-VLM, so Aspi prepares Python 3.12 when Apple's bundled Xcode Python is too old. When Aspi uses Apple's bundled Python for text-only MLX-LM models, the installer pins `urllib3<2` to avoid LibreSSL/OpenSSL warning noise during local model downloads.

## Web Fallback

The same core controls are available in a browser:

```text
http://127.0.0.1:<runtime-port>/control
```

Use the port printed by `./script/start.sh` or read `baseURL` from `$TMPDIR/aspi/runtime-manifest.json`.

## API Flow

1. `GET /v1/bootstrap`
2. Check `permissions` and `instructions.ready`.
3. `GET /v1/routes`
4. `POST /v1/list_apps`
5. `POST /v1/list_windows`
6. `POST /v1/get_window_state`
7. Act with one or more action routes.
8. Read state again before planning the next meaningful action.

For visual work, request screenshots with `imageMode: "path"` or `imageMode: "base64"` and inspect them whenever possible. The AX tree is useful for semantic targeting, but screenshots are the visual ground truth.

## Routes

`GET /v1/routes` is the machine-readable API catalog. It returns each route's method, path, summary, request schema, response schema, execution policy, examples, and error codes.

Core routes:

- `GET /health`
- `GET /v1/bootstrap`
- `GET /v1/routes`
- `GET /v1/agent/availability`
- `GET /v1/agent/settings`
- `POST /v1/agent/settings`
- `GET /v1/agent/local_model/status`
- `POST /v1/agent/local_model/install`
- `POST /v1/agent/local_model/start`
- `POST /v1/agent/local_model/stop`
- `POST /v1/agent/run`
- `POST /v1/list_apps`
- `POST /v1/list_windows`
- `POST /v1/get_window_state`
- `POST /v1/highlight_window`
- `POST /v1/click`
- `POST /v1/scroll`
- `POST /v1/perform_secondary_action`
- `POST /v1/drag`
- `POST /v1/resize`
- `POST /v1/set_window_frame`
- `POST /v1/type_text`
- `POST /v1/press_key`
- `POST /v1/set_value`

Action responses omit verbose implementation `notes` by default. Add `"debug": true` to action requests when you want transport/planner notes for debugging.

## Minimal Curl

```bash
BASE="$(python3 - <<'PY'
import json, os
path = os.path.join(os.environ["TMPDIR"], "aspi", "runtime-manifest.json")
print(json.load(open(path))["baseURL"])
PY
)"

curl -s "$BASE/v1/bootstrap" | python3 -m json.tool
curl -s "$BASE/v1/agent/availability" | python3 -m json.tool
curl -s "$BASE/v1/routes" | python3 -m json.tool
```

Run the desktop agent:

```bash
curl -s -X POST "$BASE/v1/agent/run" \
  -H 'content-type: application/json' \
  -d '{"prompt":"highlight Safari"}' | python3 -m json.tool
```

Configure and start the Local Gemma/MLX agent:

```bash
curl -s -X POST "$BASE/v1/agent/settings" \
  -H 'content-type: application/json' \
  -d '{"localModelID":"mlx-community/gemma-4-e4b-it-4bit","localModelServerURL":"http://127.0.0.1:38287"}' | python3 -m json.tool

curl -s -X POST "$BASE/v1/agent/local_model/install" \
  -H 'content-type: application/json' \
  -d '{}' | python3 -m json.tool

curl -s -X POST "$BASE/v1/agent/local_model/start" \
  -H 'content-type: application/json' \
  -d '{}' | python3 -m json.tool

curl -s -X POST "$BASE/v1/agent/run" \
  -H 'content-type: application/json' \
  -d '{"prompt":"open Safari then click the address bar then type openai.com then press return"}' | python3 -m json.tool
```

List apps and windows:

```bash
curl -s -X POST "$BASE/v1/list_apps" \
  -H 'content-type: application/json' \
  -d '{}' | python3 -m json.tool

curl -s -X POST "$BASE/v1/list_windows" \
  -H 'content-type: application/json' \
  -d '{"app":"Safari"}' | python3 -m json.tool
```

Read a window:

```bash
curl -s -X POST "$BASE/v1/get_window_state" \
  -H 'content-type: application/json' \
  -d '{"window":"WINDOW_ID","imageMode":"path","maxNodes":6500}' | python3 -m json.tool
```

Highlight a window with the visible Aspi cursor:

```bash
curl -s -X POST "$BASE/v1/highlight_window" \
  -H 'content-type: application/json' \
  -d '{"window":"WINDOW_ID","cursor":{"id":"aspi","name":"Aspi","color":"#FF6A00"},"holdSeconds":1.5}' | python3 -m json.tool
```

Click or type by Accessibility element:

```bash
curl -s -X POST "$BASE/v1/click" \
  -H 'content-type: application/json' \
  -d '{"window":"WINDOW_ID","elementIndex":12,"clickCount":1,"imageMode":"path"}' | python3 -m json.tool

curl -s -X POST "$BASE/v1/type_text" \
  -H 'content-type: application/json' \
  -d '{"window":"WINDOW_ID","elementIndex":4,"text":"hello","focusAssistMode":"focus_and_caret_end","imageMode":"path"}' | python3 -m json.tool
```

## Development

Build and test:

```bash
swift build --product Aspi
swift test
```

The Swift product is `Aspi`. The module and source directory are still `BackgroundComputerUse` internally, so existing test imports use `@testable import BackgroundComputerUse`.

## Contributing

Issues and pull requests are welcome. Before opening a pull request, run `swift test` and keep API documentation and tests in sync with any route changes.

## License

MIT
