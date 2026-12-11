-- Change the default Omarchy look'n'feel.

-- Enforce Hyprland's default dwindle tiling layout so every new window splits and adds up on screen.
hl.config({
  general = {
    layout = "dwindle",
  },
  decoration = {
    rounding = 8,
    rounding_power = 2.0,
    blur = {
      enabled = false,
    },
    shadow = {
      enabled = false,
    },
  },
})

-- https://wiki.hypr.land/Configuring/Basics/Variables/#decoration
-- hl.config({
--   decoration = {
--     -- Use round window corners.
--     rounding = 8,
--
--     -- Dim unfocused windows (0.0 = no dim, 1.0 = fully dimmed).
--     dim_inactive = true,
--     dim_strength = 0.15,
--   },
-- })

-- https://wiki.hypr.land/Configuring/Basics/Variables/#animations
-- hl.config({
--   animations = {
--     -- Disable all animations.
--     enabled = false,
--   },
-- })

-- Snappy horizontal transition when switching workspaces.
hl.animation({
  leaf = "workspaces",
  enabled = true,
  speed = 3.5,
  bezier = "easeOutQuint",
  style = "slide",
})

-- https://wiki.hypr.land/Configuring/Basics/Variables/#layout
-- hl.config({
--   layout = {
--     -- Avoid overly wide single-window layouts on wide screens.
--     single_window_aspect_ratio = { 1, 1 },
--   },
-- })

-- https://wiki.hypr.land/Configuring/Layouts/Scrolling-Layout/
-- hl.config({
--   scrolling = {
--     -- See only one column per screen instead of two.
--     column_width = 0.97,
--   },
-- })

-- Opt another application in to Omarchy's standard transparency.
-- Find its class with: hyprctl clients
-- o.transparent_window("my-app")
-- o.transparent_window("my-app", "0.9 0.85") -- Custom active/inactive opacity.

-- Remove the window border (stroke) on terminals for a clean edge.
o.window({ tag = "terminal" }, { border_size = 0 })

-- Open Flea as a centered floating window on its workspace.
o.window("^com\\.thisisgm\\.flea$", {
  float = true,
  center = true,
  size = { "min(1000,monitor_w*0.8)", "min(640,monitor_h*0.62)" },
})
