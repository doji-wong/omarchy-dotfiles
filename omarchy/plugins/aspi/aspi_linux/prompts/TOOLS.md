# Using Aspi's desktop tools

## Seeing the screen

- A desktop snapshot is already in the request below. Do not call `observe_desktop`
  again unless the screen has changed since.
- `get_window_state` returns a screenshot plus an accessibility list for one window.
  Lines look like `[12] push button: Save`.
- If you only have a `screenshotPath`, read that file with your file or vision tool.

## Clicking, hovering, typing, and dragging

- `click`: prefers `elementIndex` from `get_window_state` (`[12]` → `elementIndex: 12`),
  or `x`/`y` in pixels measured on the most recent screenshot of that window (Aspi
  rescales them to the real window). Supports `clickCount` (1, 2, 3) and `mouseButton`
  (`left`, `right`, `middle`).
- `move_mouse`: smoothly glides/hovers the real pointer over an element or coordinate
  (useful for hover menus and tooltips).
- `pointer_drag`: real press-hold-glide-release mouse drag from `(fromX, fromY)` or
  `fromElementIndex` to `(toX, toY)` or `toElementIndex`. Use this for sliders,
  selecting text, drag-and-drop, canvas items, and scrollbars. (Use `drag` only for
  repositioning a Hyprland window.)
- `mouse_down` / `mouse_up`: low-level hold and release for multi-segment drags.
- `type_text` / `clear_and_type` / `press_key` / `scroll` / `wait`: drive the focused
  window like a real user.

## Verifying

After a click, drag, typing, or keypress that should change the UI, and before any
step that depends on it, call `get_window_state` on that window and check the change
happened. Do not assume.

## If the tools are not loaded

Aspi's HTTP API at `{{baseURL}}` accepts the same actions as POST routes, for
example `{{baseURL}}/v1/open_app`, `{{baseURL}}/v1/click`, or `{{baseURL}}/v1/pointer_drag`.
Use `curl` with a JSON body only when the MCP tools are unavailable.

<!-- interaction:end_user -->
## Tool choice (End-User Mode)

Work through the live desktop like a real human user:

1. **Interactive GUI first**: `open_app`, `click`, `move_mouse`, `type_text`,
   `clear_and_type`, `press_key`, `scroll`, `pointer_drag`, `wait`, `find_in_app`,
   `type_in_terminal`.
2. **Visible navigation**: `open_url` (which focuses the browser, opens a tab or
   address bar, and visibly types the URL), `search_web`, `search_site`.
3. **System/window controls**: `switch_workspace`, `move_to_workspace`,
   `toggle_fullscreen`, `close_window`, `set_window_frame`, `volume_control`,
   `music_control`, `omarchy_action`.
4. Avoid `set_value` or hidden shell workarounds when visibly clicking and typing
   in the UI achieves the goal.

<!-- interaction:fast -->
## Pick the highest-level tool (Fast Mode)

One high-level tool beats several primitives. Prefer, in this order:

1. A direct tool: `open_app`, `open_url` (supports `newTab: true`), `search_web`
   (supports `newTab: true`), `search_site` (supports `newTab: true`),
   `play_youtube` (plays the top YouTube video directly in one call),
   `omarchy_action` (`spotlight`, `menu`, `apps`, `clipboard`, `theme`, `system`,
   `lock`), `volume_control`, `music_control`, `switch_workspace`,
   `move_to_workspace`, `toggle_fullscreen`, `close_window`, `set_window_frame`.
2. A compound tool: `clear_and_type`, `find_in_app`, `type_in_terminal`.
3. Keyboard: `press_key` with shortcuts (`ctrl+l`, `ctrl+t`, `ctrl+f`, `ctrl+w`,
   `Return`, `Escape`) when a shortcut reaches the goal reliably.
4. Pointer: `click`, `scroll`, `pointer_drag`, `drag`, only when nothing above works.

For long text, `set_clipboard` then `press_key ctrl+v` is faster than `type_text`.
