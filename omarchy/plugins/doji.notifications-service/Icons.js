// The names a card's icon may go by, best first. Toast.qml looks them up in
// the icon theme and the desktop entries, in the shell like
// the dock does; nothing here touches a file.
.pragma library
.import "Security.js" as Security

// A name as an icon file would spell it: "Google Chrome" -> google-chrome.
function slug(text) {
  return String(text || "").slice(0, 256).toLowerCase()
    .replace(/[^a-z0-9._-]+/g, "-").replace(/^[-.]+|[-.]+$/g, "").slice(0, 100)
}

function unique(names) {
  var out = []
  for (var i = 0; i < names.length; i++)
    if (names[i] && out.indexOf(names[i]) < 0) out.push(names[i])
  return out
}

// app.slack.com -> app.slack.com, slack. The middle label is almost always the
// name of the thing; the site is never fetched, only named.
var SITE_PREFIXES = ["www", "app", "web", "my", "m"]
function siteNames(source) {
  var host = Security.canonicalHostname(String(source || ""))
  if (!host) return []
  var labels = host.split(".").filter(function(label) { return SITE_PREFIXES.indexOf(label) < 0 })
  var names = [host]
  if (labels.length >= 2) names.push(labels[labels.length - 2])
  if (labels.length) names.push(labels[0])
  return unique(names)
}

// Explicit icon & desktop-entry aliases for desktop apps, PWAs, and coding agents
// whose notification app_name/source does not match their installed icon name 1:1.
var APP_ALIASES = {
  "orca":               { themed: ["orca-ide", "orca"], entries: ["orca"] },
  "orca-ide":           { themed: ["orca-ide", "orca"], entries: ["orca"] },
  "tailscale":          { themed: ["tailscale"], entries: ["Tailscale", "tailscale"] },
  "tailscaled":         { themed: ["tailscale"], entries: ["Tailscale", "tailscale"] },
  "tailscale-systray":  { themed: ["tailscale"], entries: ["Tailscale", "tailscale"] },
  "t3":                 { themed: ["t3code"], entries: ["com.t3tools.T3Code", "t3code"] },
  "t3code":             { themed: ["t3code"], entries: ["com.t3tools.T3Code", "t3code"] },
  "t3-code":            { themed: ["t3code"], entries: ["com.t3tools.T3Code", "t3code"] },
  "com.t3tools.t3code": { themed: ["t3code"], entries: ["com.t3tools.T3Code", "t3code"] },
  "claude":             { themed: ["claude-desktop", "omarchy-agent-claude", "claude"], entries: ["com.anthropic.Claude", "omarchy-agent-claude"] },
  "claude-code":        { themed: ["omarchy-agent-claude", "claude-desktop"], entries: ["omarchy-agent-claude", "com.anthropic.Claude"] },
  "com.anthropic.claude": { themed: ["claude-desktop", "omarchy-agent-claude"], entries: ["com.anthropic.Claude", "omarchy-agent-claude"] },
  "chatgpt":            { themed: ["chatgpt"], entries: ["chatgpt"] },
  "openai":             { themed: ["chatgpt"], entries: ["chatgpt"] },
  "obsidian":           { themed: ["obsidian"], entries: ["obsidian"] },
  "md.obsidian.obsidian": { themed: ["obsidian"], entries: ["obsidian"] },
  "spotify":            { themed: ["spotify-launcher", "spotify", "spotify-client"], entries: ["spotify-launcher", "spotify"] },
  "spotify-launcher":   { themed: ["spotify-launcher", "spotify", "spotify-client"], entries: ["spotify-launcher", "spotify"] },
  "spotify_player":     { themed: ["spotify-launcher", "spotify", "spotify-client"], entries: ["spotify-launcher", "spotify"] },
  "msedge":             { themed: ["microsoft-edge"], entries: ["microsoft-edge", "com.microsoft.Edge"] },
  "edge":               { themed: ["microsoft-edge"], entries: ["microsoft-edge", "com.microsoft.Edge"] },
  "microsoft-edge":     { themed: ["microsoft-edge"], entries: ["microsoft-edge", "com.microsoft.Edge"] },
  "com.microsoft.edge": { themed: ["microsoft-edge"], entries: ["microsoft-edge", "com.microsoft.Edge"] },
  "antigravity":        { themed: ["antigravity-ide"], entries: ["antigravity-ide"] },
  "antigravity-ide":    { themed: ["antigravity-ide"], entries: ["antigravity-ide"] },
  "codex":              { themed: ["omarchy-agent-codex"], entries: ["omarchy-agent-codex"] },
  "cursor":             { themed: ["omarchy-agent-cursor-agent", "cursor"], entries: ["omarchy-agent-cursor-agent", "cursor"] },
  "cursor-cli":         { themed: ["omarchy-agent-cursor-agent", "cursor"], entries: ["omarchy-agent-cursor-agent", "cursor"] }
}

function aliasFor(name) {
  var key = slug(name)
  if (!key) return null
  return APP_ALIASES[key] || null
}

function displayNameFor(raw) {
  var key = slug(raw)
  if (key === "msedge" || key === "microsoft-edge" || key === "com.microsoft.edge") return "Microsoft Edge"
  if (key === "spotify-launcher" || key === "spotify_player") return "Spotify"
  if (key === "t3code" || key === "t3-code" || key === "com.t3tools.t3code") return "T3 Code"
  if (key === "com.anthropic.claude") return "Claude"
  if (key === "md.obsidian.obsidian") return "Obsidian"
  if (key === "tailscaled" || key === "tailscale-systray") return "Tailscale"
  if (key === "orca-ide") return "Orca"
  if (key === "antigravity-ide") return "Antigravity"
  return String(raw || "").trim()
}

// What to look for, in order. A site comes first and its browser last, and a
// site's names only as exact icon names: a fuzzy desktop-entry match on
// a domain label is how mail.google.com ends up wearing Google Contacts. The
// hint of a browser notification always names the browser, so it waits too.
// An anonymous sender (omarchy-action, notify-send) names no app: looked up,
// omarchy-action resolves to the Omarchy logo, covering the glyph it sent.
function candidates(row) {
  row = row || {}
  var site = String(row.groupKey || "").indexOf("web:") === 0 ? siteNames(row.source) : []
  var appIcon = String(row.appIcon || ""), source = String(row.source || ""), app = String(row.app || "")
  if (app === "omarchy-action" || app === "notify-send") app = source = ""
  var own = [appIcon, source, app]
  var themed = site.length ? site.slice() : [appIcon]
  var entries = site.length ? [appIcon, app] : own.slice()
  for (var s = 0; s < site.length; s++) {
    var sa = aliasFor(site[s])
    if (sa) {
      themed = themed.concat(sa.themed)
      entries = entries.concat(sa.entries)
    }
  }
  for (var i = 0; i < own.length; i++) {
    var al = aliasFor(own[i])
    if (al) {
      themed = themed.concat(al.themed)
      entries = entries.concat(al.entries)
    }
    themed = themed.concat([own[i], slug(own[i])])
  }
  return {
    themed: unique(themed.map(function(name) { return /^[A-Za-z0-9_][A-Za-z0-9_.-]{0,255}$/.test(name) ? name : "" })),
    entries: unique(entries)
  }
}

// A one-colour icon to tint with the theme's text colour, known by the
// freedesktop -symbolic name, as an image://icon/ name or a file path.
function isSymbolic(source) {
  var text = String(source || "").split("?")[0]
  return /-symbolic$/.test(text) || text.indexOf("/symbolic/") >= 0 || /-symbolic\.[A-Za-z]+$/.test(text)
}
