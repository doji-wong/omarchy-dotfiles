-- Keep only your personal keybinding overrides here. Add new bindings or
-- unbind defaults before replacing them.

-- See current bindings and descriptions:
--   omarchy menu keybindings --print

-- To disable every Omarchy default binding, set this in
-- ~/.config/hypr/hyprland.lua before require("default.hypr.omarchy"), then add
-- only the bindings you want below:
--   omarchy_default_bindings = false

-- To disable all preinstalled app/webapp bindings, set:
--   omarchy_preinstalled_bindings = false

-- Add a new binding.
-- o.bind("SUPER + SHIFT + R", "SSH", "alacritty -e ssh your-server")
o.rebind("SUPER + Q", "Terminal", o.launch_terminal())
-- SUPER+L was Cycle workspace layout; SUPER+CTRL+L also locks by default.
o.rebind("SUPER + L", "Lock system", "omarchy-system-lock")
o.bind("SUPER + Z", "Full width", hl.dsp.window.fullscreen({ mode = "maximized" }))

-- Use Flea as the default file manager.
hl.unbind("SUPER + E")
o.bind("SUPER + E", "File manager", { launch = "flea" })

-- Windows-style region snip: select an area and copy it to the clipboard.
-- SUPER+SHIFT+S was previously bound to the Google Maps web app.
hl.unbind("SUPER + SHIFT + S")
o.bind("SUPER + SHIFT + S", "Snip region", "omarchy-capture-screenshot region copy")

-- Use SUPER+SHIFT+C for the color picker instead of SUPER+PRINT.
-- SUPER+SHIFT+C was previously bound to the Calendar web app.
hl.unbind("SUPER + PRINT")
hl.unbind("SUPER + SHIFT + C")
o.bind("SUPER + SHIFT + C", "Color picker", "pkill hyprpicker || hyprpicker -a")

-- Use SUPER+V for clipboard history.
-- SUPER+V was Universal paste; SUPER+CTRL+V was Clipboard manager.
hl.unbind("SUPER + V")
hl.unbind("SUPER + CTRL + V")
o.bind("SUPER + V", "Clipboard manager", "omarchy-shell shell toggle omarchy.clipboard")

-- Move the default Omarchy menu from SUPER+SPACE to SUPER+D.
-- SUPER+D was previously bound to the Apps menu; SUPER+SPACE was bound to
-- the Omarchy menu.
hl.unbind("SUPER + D")
hl.unbind("SUPER + SPACE")
o.bind("SUPER + D", "Omarchy menu", "omarchy-menu toggle")

-- SUPER+X was Pop window out (float & pin). Keep the pop-out on its workspace.
hl.unbind("SUPER + O")
o.rebind("SUPER + X", "Toggle workspace pop-out", function()
  local window = hl.get_active_window()
  if not window then
    return
  end

  if window.pinned then
    hl.dispatch(hl.dsp.window.pin({ window = window }))
    return
  end

  if window.floating then
    hl.dispatch(hl.dsp.window.float({ action = "off", window = window }))
    hl.dispatch(hl.dsp.window.tag({ tag = "-pop", window = window }))
    return
  end

  hl.dispatch(hl.dsp.window.float({ action = "on", window = window }))
  hl.dispatch(hl.dsp.window.resize({ x = 1300, y = 900, window = window }))
  hl.dispatch(hl.dsp.window.center({ window = window }))
  hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = window }))
  hl.dispatch(hl.dsp.window.tag({ tag = "+pop", window = window }))
end)

-- Disable a default binding without replacing it.
-- hl.unbind("SUPER + SHIFT + B")

-- Logitech MX Keys examples:
-- o.bind("SUPER + H", nil, "voxtype record toggle")
-- o.bind("SUPER + PERIOD", nil, "omarchy-shell shell toggle omarchy.emojis")

-- Summon Aspi floating "Ask Aspi..." command pill
hl.unbind("SUPER + SHIFT + A")
o.bind("SUPER + SHIFT + A", "Ask Aspi", "omarchy-shell aspi toggleMini")
