-- Gaming optimizations (CS2, Steam/Proton, Gamescope)

hl.config({
  general = {
    -- Allow tearing for windows that explicitly opt in via `immediate = true`.
    allow_tearing = true,
  },
  render = {
    -- Direct scanout for fullscreen game content (bypasses compositor overhead).
    direct_scanout = 2,
  },
  misc = {
    -- Fullscreen-only VRR (G-Sync Compatible / FreeSync).
    vrr = 2,
  },
})

-- Native CS2
o.window("^cs2$", {
  immediate = true,
  content = "game",
  idle_inhibit = "fullscreen",
})

-- Gamescope microcompositor
o.window("^gamescope$", {
  immediate = true,
  content = "game",
  idle_inhibit = "fullscreen",
})

-- Steam / Proton games
o.window("^steam_app_.*$", {
  immediate = true,
  content = "game",
  idle_inhibit = "fullscreen",
})
