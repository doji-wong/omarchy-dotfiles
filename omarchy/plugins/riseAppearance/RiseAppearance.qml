import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons as Commons

Scope {
  id: root

  readonly property string home: Quickshell.env("HOME")
  readonly property string stateHome: home + "/.local/state"
  readonly property string currentTheme: stateHome + "/omarchy/current"
  readonly property bool available: state !== null
  readonly property bool liquidGlass: available && state.liquidGlass
  readonly property bool darkMode: available && state.darkMode
  readonly property bool pitchBlack: available && state.pitchBlack

  property var state: null
  property var palette: ({})

  // V2 and V3 share the position of these fields in the widgets cache.
  function readState(raw) {
    const parts = raw.trim().split(/\s+/)
    const workspace = /^(5|10|active)$/.test(parts[4]) ? 4 : 5
    const slot = parts[workspace + 32]
    if (!/^(color0[1-7]|red|accent|foreground|#[0-9A-Fa-f]{6})$/.test(slot) || parts.length <= workspace + 48)
      return

    state = {
      slot: slot,
      resolvedAccent: parts[workspace + 52],
      liquidGlass: parts[workspace + 45] === "1",
      darkMode: parts[workspace + 48] === "1",
      pitchBlack: parts[workspace + 50] === "1"
    }
  }

  function isHexColor(value) {
    return /^#[0-9A-Fa-f]{6}(?:[0-9A-Fa-f]{2})?$/.test(value)
  }

  function readPalette(raw) {
    const colors = {}
    for (const line of raw.split("\n")) {
      const match = line.match(/^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=\s*"(#[0-9A-Fa-f]{6}(?:[0-9A-Fa-f]{2})?)"/)
      if (match) colors[match[1].toLowerCase()] = match[2]
    }
    palette = colors
  }

  readonly property color accent: {
    if (!available) return Commons.Color.accent
    if (isHexColor(state.resolvedAccent)) return state.resolvedAccent
    const slot = state.slot
    if (isHexColor(slot)) return slot
    if (slot === "foreground") {
      if (pitchBlack || darkMode) return "#ffffff"
      if (liquidGlass) return "#000000"
      const ink = Qt.color(palette.foreground || palette.fg || Commons.Color.foreground)
      const paper = Qt.color(palette.background || palette.bg || Commons.Color.background)
      return Qt.rgba(ink.r * 0.88 + paper.r * 0.12, ink.g * 0.88 + paper.g * 0.12, ink.b * 0.88 + paper.b * 0.12, 1)
    }
    if (slot === "accent") return palette.accent || palette.color1 || palette.red || Commons.Color.accent
    const index = slot === "red" ? 1 : Number(slot.slice(-1))
    const aliases = ["red", "green", "yellow", "blue", "magenta", "cyan", "bright_fg"]
    return palette["color" + index] || palette[aliases[index - 1]]
      || (index === 7 ? palette.light_fg : null) || Commons.Color.accent
  }

  function contrastInk(fill) {
    const r = fill.r <= 0.04045 ? fill.r / 12.92 : Math.pow((fill.r + 0.055) / 1.055, 2.4)
    const g = fill.g <= 0.04045 ? fill.g / 12.92 : Math.pow((fill.g + 0.055) / 1.055, 2.4)
    const b = fill.b <= 0.04045 ? fill.b / 12.92 : Math.pow((fill.b + 0.055) / 1.055, 2.4)
    return 0.2126 * r + 0.7152 * g + 0.0722 * b > 0.179 ? "#000000" : "#ffffff"
  }

  readonly property color onAccent: contrastInk(accent)

  FileView {
    path: root.home + "/.cache/quickshell_widgets_v2"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.readState(text())
    onLoadFailed: root.state = null
  }

  FileView {
    id: colorsFile
    path: root.currentTheme + "/theme/colors.toml"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.readPalette(text())
    onLoadFailed: root.readPalette(legacyColorsFile.text())
  }

  FileView {
    id: legacyColorsFile
    path: root.home + "/.config/omarchy/current/theme/colors.toml"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      if (!colorsFile.loaded) root.readPalette(text())
    }
  }

  // Omarchy may replace the entire theme directory during a theme switch.
  FileView {
    path: root.currentTheme + "/theme.generation"
    watchChanges: true
    printErrors: false
    onFileChanged: {
      reload()
      colorsFile.reload()
    }
  }
}
