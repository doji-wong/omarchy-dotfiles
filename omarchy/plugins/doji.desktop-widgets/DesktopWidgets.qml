import "../riseAppearance" as Rise
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Wayland
import qs.Commons as Commons

Item {
  id: root

  Rise.RiseAppearance { id: riseAppearance }

  property var shell: null
  readonly property string home: Quickshell.env("HOME")
  readonly property string statePath: home + "/.local/state/omarchy/desktop-widgets.json"
  readonly property string aiWidgetStatePath: (Quickshell.env("XDG_STATE_HOME") || (home + "/.local/state")) + "/quickshell-rise/ai-widget.json"
  readonly property string githubCachePath: home + "/.cache/omarchy/github-contributions.json"
  readonly property string weatherCachePath: home + "/.cache/omarchy/weather-widget.json"

  property string clockStyle: "digital"
  property real clockScale: 1.0
  property int clockCustomWidth: -1
  property int clockCustomHeight: -1
  property bool clockVisible: true
  property string calendarStyle: "extended"
  property real calendarScale: 1.0
  property int calendarCustomWidth: -1
  property int calendarCustomHeight: -1
  property bool calendarVisible: true
  property string githubStyle: "compact" // "minimal" | "compact" | "full"
  property real githubScale: 1.0
  property int githubCustomWidth: -1
  property int githubCustomHeight: -1
  property bool githubVisible: true
  property string githubColorMode: "green" // "green" | "accent"
  property string githubUsername: ""
  property string weatherStyle: "compact" // "compact" | "extended"
  property real weatherScale: 1.0
  property int weatherCustomWidth: -1
  property int weatherCustomHeight: -1
  property bool weatherVisible: true
  property string weatherUnit: "c"        // "c" | "f"
  property string weatherLocation: ""     // "" = auto-detect via IP
  property string musicStyle: "artwork"   // "artwork" | "wide"
  property string musicLinkedApp: "spotify" // "auto" | "spotify" | "youtube-music"
  property real musicScale: 1.0
  property int musicCustomWidth: -1
  property int musicCustomHeight: -1
  property bool musicVisible: true
  property var musicLikedTracks: ({})
  property string musicPreferredPlayerKey: ""
  property real musicPositionSec: 0
  property string obsidianStyle: "compact" // "minimal" | "compact" | "full"
  property string obsidianColorMode: "amber" // "amber" | "theme"
  property real obsidianScale: 1.0
  property int obsidianCustomWidth: -1
  property int obsidianCustomHeight: -1
  property bool obsidianVisible: true
  property string obsidianVaultPath: ""
  property string obsidianPinnedNote: "Inbox.md"
  property string obsidianCaptureTarget: "Inbox.md"
  property int widgetRadius: 24
  property real uniformScale: 1.0
  property bool snapAlign: true
  property var activeSnapGuides: ({ screen: null, hasX: false, guideX: 0, hasY: false, guideY: 0 })
  property bool widgetsLocked: false
  property string glassTheme: "auto" // "auto" | "dark" | "light" | "brand"
  property bool stateLoaded: false
  property bool backgroundRefreshReady: false

  // GitHub contribution data (fetched via `gh api graphql` and cached)
  property string githubLoadedLogin: ""
  property int githubTotal: 0
  property int githubToday: 0
  property int githubCurrentStreak: 0
  property int githubLongestStreak: 0
  property int githubCommits: 0
  property int githubReviews: 0
  property int githubIssues: 0
  property int githubPRs: 0
  property var githubWeeks: []
  property bool githubLoading: false
  property string githubError: ""

  // Weather data (fetched via Open-Meteo + optional IP/city geocoding and cached)
  property string weatherCity: "Chicago"
  property real weatherTempC: 28
  property real weatherFeelsLikeC: 38
  property int weatherCode: 1
  property bool weatherIsDay: true
  property string weatherCondition: "sunny"
  property int weatherNextHours: 4
  property real weatherHighC: 30
  property real weatherLowC: 21
  property int weatherHumidity: 62
  property real weatherWindKmh: 14
  property var weatherHourly: []
  property bool weatherHasData: false
  property bool weatherLoading: false
  property string weatherError: ""
  property string weatherResolvedCity: ""
  property real weatherLat: NaN
  property real weatherLon: NaN

  // AI Usage desktop widget state (synced with quickshell-rise/ai-widget.json)
  property bool aiVisible: true
  property string aiMode: "hero" // "hero" | "ring" | "stack" | "mascot"
  property string aiWindowMode: "session" // "session" | "weekly"
  property string aiDisplayMode: "used" // "used" | "left"
  property string aiMascotTheme: "auto" // "auto" | "ember" | "ultraviolet" | "emerald" | "obsidian"
  property string aiMascotStyle: "auto"
  property string aiMascotReadout: "percent" // "percent" | "timer"
  property string aiCorner: "topRight" // "topRight" | "bottomRight" | "topLeft" | "bottomLeft"
  property bool aiUseBrandColors: false
  property real aiX: -1
  property real aiY: -1
  property real aiScale: 1.0
  property int aiCustomWidth: -1
  property int aiCustomHeight: -1
  property string aiScreen: ""
  property string aiTool: "antigravity"
  property bool aiStateLoaded: false
  property bool _aiSaving: false
  property bool _stateSaving: false

  // Additional duplicated AI desktop widgets (persisted in desktop-widgets.json)
  readonly property int maxAiExtras: 12
  property int _aiExtrasEpoch: 0
  property int _nextAiExtraSeq: 1
  property alias aiExtrasModel: aiExtrasModel

  ListModel {
    id: aiExtrasModel
  }

  AgentsData {
    id: aiAgentsData
    startAutomatically: root.backgroundRefreshReady && root.aiStateLoaded
  }

  readonly property bool anyMascotAiVisible: {
    void(root._aiExtrasEpoch)
    if (root.aiVisible && root.aiMode === "mascot") return true
    for (var i = 0; i < aiExtrasModel.count; i++) {
      var item = aiExtrasModel.get(i)
      if (item && item.wVisible && item.wMode === "mascot") return true
    }
    return false
  }

  MascotStatusBridge {
    id: aiMascotStatus
    active: root.backgroundRefreshReady && root.anyMascotAiVisible
  }

  ObsidianData {
    id: obsidianData
    active: root.backgroundRefreshReady && root.obsidianVisible
    configuredVaultPath: root.obsidianVaultPath
    pinnedNotePath: root.obsidianPinnedNote
    captureTargetPath: root.obsidianCaptureTarget
  }

  readonly property var obsidianVaults: obsidianData.vaults
  readonly property string obsidianActiveVaultPath: obsidianData.activeVaultPath
  readonly property string obsidianActiveVaultName: obsidianData.activeVaultName
  readonly property int obsidianVaultNoteCount: obsidianData.vaultNoteCount
  readonly property var obsidianRecentNotes: obsidianData.recentNotes
  readonly property string obsidianActiveNoteRelPath: obsidianData.activeNoteRelPath
  readonly property string obsidianActiveNoteName: obsidianData.activeNoteName
  readonly property string obsidianActiveNoteTitle: obsidianData.activeNoteTitle
  readonly property string obsidianActiveNoteContent: obsidianData.activeNoteContent
  readonly property string obsidianActiveNotePreview: obsidianData.activeNotePreview
  readonly property var obsidianActiveNoteBodyLines: obsidianData.activeNoteBodyLines
  readonly property var obsidianActiveNoteTags: obsidianData.activeNoteTags
  readonly property var obsidianActiveNoteTasks: obsidianData.activeNoteTasks
  readonly property int obsidianActiveNoteOpenTasks: obsidianData.activeNoteOpenTasks
  readonly property int obsidianActiveNoteDoneTasks: obsidianData.activeNoteDoneTasks
  readonly property bool obsidianActiveNoteExists: obsidianData.activeNoteExists
  readonly property string obsidianActiveNoteDateText: obsidianData.activeNoteDateText
  readonly property string obsidianActiveNoteTimeText: obsidianData.activeNoteTimeText
  readonly property bool obsidianLoading: obsidianData.loading
  readonly property bool obsidianSaving: obsidianData.saving
  readonly property string obsidianError: obsidianData.errorText
  readonly property string obsidianStatusToast: obsidianData.statusToast

  function _isAiAgentAuthed(p) {
    if (!p || p.ready === false) return false
    var status = String(p.usageStatusText || "").toLowerCase()
    if (status.indexOf("auth") !== -1 || status.indexOf("login") !== -1 || status.indexOf("unavailable") !== -1) return false
    var hasLimits = p.limits && p.limits.length > 0
    var hasBalance = !!p.balance
    var hasStats = Number(p.todayTotalTokens || 0) > 0 || Number(p.totalPrompts || 0) > 0
    return hasLimits || hasBalance || hasStats
  }

  readonly property var aiAuthedAgents: {
    var rev = aiAgentsData.dataRevision
    var providers = aiAgentsData.enabledProviders || []
    var list = []
    for (var i = 0; i < providers.length; i++) {
      var p = providers[i]
      if (!_isAiAgentAuthed(p)) continue
      var sLim = p.sessionLimit
      var wLim = p.weeklyLimit
      var eLim = p.extendedLimit || null
      var sPct = (sLim && sLim.percent >= 0) ? sLim.percent : -1
      var wPct = (wLim && wLim.percent >= 0) ? wLim.percent : -1
      var ePct = (eLim && eLim.percent >= 0) ? eLim.percent : -1
      var pname = String(p.providerName || p.name || p.id || "")
      if (pname === "Claude Code") pname = "Claude"
      list.push({
        provider: p,
        id: String(p.providerId || p.agentId || p.id || ""),
        name: pname,
        tier: String(p.tierLabel || "Pro"),
        sessionLimit: sLim,
        weeklyLimit: wLim,
        extendedLimit: eLim,
        sessionPercent: sPct,
        weeklyPercent: wPct,
        extendedPercent: ePct,
        todayTokens: Number(p.todayTotalTokens || 0),
        todayPrompts: Number(p.todayPrompts || 0),
        balance: p.balance || ""
      })
    }
    return list
  }

  function openAiFullPanel(screenName) {
    menuOpen = false
    if (screenName && screenName.length > 0) {
      Quickshell.execDetached(["qs", "-p", root.home + "/.config/quickshell/bar/shell.qml", "ipc", "call", "panel", "openAi", screenName])
    } else {
      Quickshell.execDetached(["qs", "-p", root.home + "/.config/quickshell/bar/shell.qml", "ipc", "call", "panel", "ai"])
    }
  }

  // Rise bar / Notch V3 / ArcDock live state for "auto" mode.
  property string dockGlassTheme: "light"
  property real dockGlassOpacity: 0.25
  property bool dockGlassEnabled: false
  property bool riseLiquidGlass: false
  property bool riseDarkMode: false
  property bool risePitchBlack: false
  property bool riseFrost: false
  property bool _hasRiseV2Cache: false

  function _linearChannel(v) {
    return v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4)
  }
  function _luminance(c) {
    return 0.2126 * _linearChannel(c.r) + 0.7152 * _linearChannel(c.g) + 0.0722 * _linearChannel(c.b)
  }
  function _contrastRatio(a, b) {
    var la = _luminance(a)
    var lb = _luminance(b)
    return (Math.max(la, lb) + 0.05) / (Math.min(la, lb) + 0.05)
  }

  readonly property bool isBrandTheme: glassTheme === "brand"
  readonly property bool isNotchPitchBlack: glassTheme === "auto" && risePitchBlack
  readonly property bool isMonochromeDark: glassTheme === "auto" && !risePitchBlack && riseDarkMode
  readonly property bool isRiseBarDark: riseAppearance.available ? riseAppearance.darkMode : root.riseDarkMode

  readonly property bool useLiquidGlass: {
    if (glassTheme === "light") return true
    if (glassTheme === "dark" || glassTheme === "brand") return false
    return riseLiquidGlass || dockGlassEnabled
  }

  readonly property bool isDarkMode: {
    if (glassTheme === "dark" || glassTheme === "brand") return true
    if (glassTheme === "light") return false
    if (risePitchBlack || riseDarkMode) return true
    if (useLiquidGlass) return dockGlassTheme === "dark"
    return _luminance(Commons.Color.background) < 0.35
  }

  readonly property color surfaceTint: {
    if (glassTheme === "light") return "#ffffff"
    if (glassTheme === "brand") return "#121215"
    if (glassTheme === "dark") return _luminance(Commons.Color.background) < 0.35 ? Commons.Color.background : "#1c1c20"
    if (isNotchPitchBlack) return useLiquidGlass ? "#09090B" : "#121215"
    if (useLiquidGlass) return isDarkMode ? "#09090B" : "#ffffff"
    if (isMonochromeDark) return "#09090B"
    if (isDarkMode) return _luminance(Commons.Color.background) < 0.35 ? Commons.Color.background : "#1c1c20"
    return Commons.Color.background
  }

  readonly property real surfaceAlpha: {
    if (glassTheme === "light") return 0.14
    if (glassTheme === "dark" || glassTheme === "brand") return 0.94
    if (useLiquidGlass) return dockGlassOpacity
    return riseFrost ? 0.68 : 0.94
  }
  readonly property real dragAlpha: useLiquidGlass ? Math.min(0.78, surfaceAlpha + 0.12) : Math.min(1.0, surfaceAlpha + 0.04)

  readonly property color widgetInkColor: {
    if (glassTheme === "brand") return "#FFFFFF"
    if (glassTheme === "auto") {
      if (isNotchPitchBlack || isMonochromeDark) return "#FFFFFF"
      if (useLiquidGlass && !isDarkMode) return "#000000"
      if (isDarkMode) return _luminance(Commons.Color.foreground) > 0.35 ? Commons.Color.foreground : "#ffffff"
      return Commons.Color.foreground
    }
    if (glassTheme === "dark") return _luminance(Commons.Color.foreground) > 0.35 ? Commons.Color.foreground : "#ffffff"
    return "#FFFFFF"
  }

  readonly property bool followsBarAccent: riseAppearance.available
  readonly property color barAccentColor: riseAppearance.accent
  readonly property color aiAccentColor: riseAppearance.available ? barAccentColor : isMonochromeDark
    ? "#FFFFFF"
    : (isNotchPitchBlack ? "#60A5FA" : Commons.Color.accent)

  readonly property color riseIslandBorder: Qt.rgba(
    surfaceTint.r * 0.84 + widgetInkColor.r * 0.16,
    surfaceTint.g * 0.84 + widgetInkColor.g * 0.16,
    surfaceTint.b * 0.84 + widgetInkColor.b * 0.16,
    1.0
  )

  readonly property color widgetSurfaceColor: Qt.rgba(surfaceTint.r, surfaceTint.g, surfaceTint.b, surfaceAlpha)
  readonly property color widgetDragSurfaceColor: Qt.rgba(surfaceTint.r, surfaceTint.g, surfaceTint.b, dragAlpha)
  readonly property color widgetOuterBorderColor: useLiquidGlass
    ? (isDarkMode ? Qt.rgba(0, 0, 0, 0.38) : Qt.rgba(0, 0, 0, 0.14))
    : ((isNotchPitchBlack || isBrandTheme) ? Qt.rgba(1.0, 1.0, 1.0, 0.085) : (isMonochromeDark ? Qt.rgba(1.0, 1.0, 1.0, 0.14) : riseIslandBorder))
  readonly property color widgetInnerRimColor: isDarkMode ? Qt.rgba(1.0, 1.0, 1.0, 0.22) : Qt.rgba(1.0, 1.0, 1.0, 0.42)
  readonly property color widgetSheenTopColor: isDarkMode ? Qt.rgba(1.0, 1.0, 1.0, 0.16) : Qt.rgba(1.0, 1.0, 1.0, 0.22)
  readonly property color widgetSheenMidColor: isDarkMode ? Qt.rgba(1.0, 1.0, 1.0, 0.0) : Qt.rgba(1.0, 1.0, 1.0, 0.05)
  readonly property color widgetSheenBottomColor: isDarkMode ? Qt.rgba(0.09, 0.09, 0.10, 0.14) : Qt.rgba(1.0, 1.0, 1.0, 0.10)

  readonly property color widgetMutedColor: Qt.rgba(widgetInkColor.r, widgetInkColor.g, widgetInkColor.b, 0.70)
  readonly property color widgetSubtleColor: Qt.rgba(widgetInkColor.r, widgetInkColor.g, widgetInkColor.b, 0.34)
  readonly property color widgetDividerColor: Qt.rgba(widgetInkColor.r, widgetInkColor.g, widgetInkColor.b, 0.20)
  readonly property color widgetDialFaceColor: useLiquidGlass
    ? (isDarkMode ? Qt.rgba(0.0, 0.0, 0.0, 0.20) : Qt.rgba(1.0, 1.0, 1.0, 0.14))
    : Qt.rgba(widgetInkColor.r, widgetInkColor.g, widgetInkColor.b, 0.06)
  readonly property color widgetDialRingColor: useLiquidGlass
    ? (isDarkMode ? Qt.rgba(1.0, 1.0, 1.0, 0.18) : Qt.rgba(1.0, 1.0, 1.0, 0.28))
    : Qt.rgba(widgetInkColor.r, widgetInkColor.g, widgetInkColor.b, 0.16)
  readonly property color widgetPillBgColor: useLiquidGlass
    ? (isDarkMode ? Qt.rgba(1.0, 1.0, 1.0, 0.14) : Qt.rgba(1.0, 1.0, 1.0, 0.22))
    : Qt.rgba(widgetInkColor.r, widgetInkColor.g, widgetInkColor.b, 0.10)
  readonly property color widgetPillBorderColor: useLiquidGlass
    ? (isDarkMode ? Qt.rgba(1.0, 1.0, 1.0, 0.24) : Qt.rgba(1.0, 1.0, 1.0, 0.38))
    : riseIslandBorder
  readonly property color widgetHoverBgColor: useLiquidGlass
    ? (isDarkMode ? Qt.rgba(1.0, 1.0, 1.0, 0.16) : Qt.rgba(1.0, 1.0, 1.0, 0.22))
    : Qt.rgba(widgetInkColor.r, widgetInkColor.g, widgetInkColor.b, 0.12)
  readonly property color widgetTodayBgColor: riseAppearance.available ? barAccentColor : widgetInkColor
  readonly property color widgetTodayFgColor: riseAppearance.contrastInk(widgetTodayBgColor)

  // Context menu tokens (adopt Rise bar / Omarchy theme when dark, Light Liquid Glass when light).
  readonly property color menuBgColor: isDarkMode
    ? Qt.rgba(surfaceTint.r, surfaceTint.g, surfaceTint.b, useLiquidGlass ? 0.84 : 0.96)
    : Qt.rgba(0.98, 0.99, 1.0, 0.86)
  readonly property color menuBorderColor: isDarkMode
    ? (useLiquidGlass ? Qt.rgba(1.0, 1.0, 1.0, 0.22) : riseIslandBorder)
    : Qt.rgba(0, 0, 0, 0.10)
  readonly property color menuInkColor: isDarkMode ? widgetInkColor : "#1D1D1F"
  readonly property color menuMutedColor: Qt.rgba(menuInkColor.r, menuInkColor.g, menuInkColor.b, 0.50)
  readonly property color menuSepColor: Qt.rgba(menuInkColor.r, menuInkColor.g, menuInkColor.b, 0.12)
  readonly property color menuAccentColor: riseAppearance.available ? barAccentColor : isDarkMode
    ? (_contrastRatio(Commons.Color.accent, menuBgColor) >= 3.0 ? Commons.Color.accent : widgetInkColor)
    : "#007AFF"
  readonly property color menuHoverColor: Qt.rgba(menuAccentColor.r, menuAccentColor.g, menuAccentColor.b, 0.16)
  readonly property color menuDangerColor: isDarkMode ? Commons.Color.urgent : "#FF3B30"

  // Persisted positions per widget: { screen: string, x: int, y: int }
  property var clockPos: ({ screen: "", x: -1, y: -1 })
  property var calendarPos: ({ screen: "", x: -1, y: -1 })
  property var githubPos: ({ screen: "", x: -1, y: -1 })
  property var weatherPos: ({ screen: "", x: -1, y: -1 })
  property var musicPos: ({ screen: "", x: -1, y: -1 })
  property var obsidianPos: ({ screen: "", x: -1, y: -1 })

  // Context menu state
  property bool menuOpen: false
  property string menuTarget: "clock" // "clock" | "calendar"
  property var menuScreen: null
  property int menuX: 0
  property int menuY: 0

  function primaryScreen() {
    var screens = Quickshell.screens || []
    var best = null
    for (var i = 0; i < screens.length; i++) {
      var s = screens[i]
      if (!s || !s.name || s.width <= 0 || s.height <= 0) continue
      if (!best || (s.width * s.height > best.width * best.height)) {
        best = s
      }
    }
    return best
  }

  function findScreenByName(name) {
    if (!name) return null
    var screens = Quickshell.screens || []
    for (var i = 0; i < screens.length; i++) {
      if (screens[i] && screens[i].name === name) return screens[i]
    }
    return null
  }

  function monitorGeometry(screen) {
    if (!screen) return { x: 0, y: 0, width: 1920, height: 1080 }
    var mon = Hyprland.monitorFor(screen)
    if (mon && mon.width > 0 && mon.height > 0) {
      return { x: mon.x, y: mon.y, width: mon.width, height: mon.height }
    }
    return { x: 0, y: 0, width: screen.width, height: screen.height }
  }

  function screenAtGlobalPoint(gx, gy) {
    var screens = Quickshell.screens || []
    for (var i = 0; i < screens.length; i++) {
      var s = screens[i]
      if (!s) continue
      var g = monitorGeometry(s)
      if (gx >= g.x && gx < g.x + g.width && gy >= g.y && gy < g.y + g.height) {
        return s
      }
    }
    return null
  }

  function defaultClockPos(screen) {
    var w = Math.round((clockStyle === "hybrid" ? 344 : 180) * clockScale)
    var sw = screen ? screen.width : 1920
    return {
      screen: screen ? screen.name : "",
      x: Math.max(24, sw - w - 28),
      y: 68
    }
  }

  function defaultCalendarPos(screen) {
    var w = Math.round((calendarStyle === "extended" ? 344 : 180) * calendarScale)
    var ch = Math.round(180 * clockScale)
    var sw = screen ? screen.width : 1920
    return {
      screen: screen ? screen.name : "",
      x: Math.max(24, sw - w - 28),
      y: 68 + ch + 16
    }
  }

  function defaultGithubPos(screen) {
    var w = Math.round((githubStyle === "minimal" ? 180 : 344) * githubScale)
    var sw = screen ? screen.width : 1920
    return {
      screen: screen ? screen.name : "",
      x: Math.max(24, sw - w - 28),
      y: 68 + Math.round(180 * clockScale) + 16 + Math.round(180 * calendarScale) + 16
    }
  }

  function defaultWeatherPos(screen) {
    var w = Math.round((weatherStyle === "extended" ? 344 : 180) * weatherScale)
    var cw = Math.round((clockStyle === "hybrid" ? 284 : 180) * clockScale)
    var sw = screen ? screen.width : 1920
    return {
      screen: screen ? screen.name : "",
      x: Math.max(24, sw - cw - w - 44),
      y: 68
    }
  }

  function defaultMusicPos(screen) {
    var w = Math.round((musicStyle === "wide" ? 344 : 180) * musicScale)
    var sw = screen ? screen.width : 1920
    return {
      screen: screen ? screen.name : "",
      x: Math.max(24, sw - w - 28),
      y: 68 + Math.round(180 * clockScale) + 16 + Math.round(180 * calendarScale) + 16 + Math.round(180 * githubScale) + 16
    }
  }

  function defaultObsidianPos(screen) {
    var w = Math.round((obsidianStyle === "minimal" ? 180 : 344) * obsidianScale)
    var cw = Math.round((clockStyle === "hybrid" ? 344 : 180) * clockScale)
    var sw = screen ? screen.width : 1920
    return {
      screen: screen ? screen.name : "",
      x: Math.max(24, sw - cw - w - 44),
      y: 68 + Math.round(180 * weatherScale) + 16
    }
  }

  function aiBaseWidthForMode(mode) {
    return (mode === "ring" || mode === "mascot") ? 180 : 344
  }

  function aiBaseHeightForMode(mode) {
    return 180
  }

  function defaultAiPos(screen) {
    var w = Math.round(aiBaseWidthForMode(aiMode) * aiScale)
    var h = Math.round(aiBaseHeightForMode(aiMode) * aiScale)
    var sw = screen ? screen.width : 1920
    var sh = screen ? screen.height : 1080
    var edgeMarginX = 11
    var topAlignedY = 62
    var bottomAlignedY = 16
    var isRight = (aiCorner === "topRight" || aiCorner === "bottomRight")
    var isTop = (aiCorner === "topRight" || aiCorner === "topLeft")
    return {
      screen: screen ? screen.name : "",
      x: isRight ? Math.max(edgeMarginX, sw - w - edgeMarginX) : edgeMarginX,
      y: isTop ? topAlignedY : Math.max(topAlignedY, sh - h - bottomAlignedY)
    }
  }

  function applyAiPositionFromState() {
    var prim = primaryScreen()
    if (!prim) return
    var aScreen = findScreenByName(aiScreen) || prim
    var hasCustom = aiX >= 0 && aiY >= 0
    var aPos = hasCustom ? { x: aiX, y: aiY } : defaultAiPos(aScreen)
    aiWindow.screen = aScreen
    aiWidget.x = clampLocal(aPos.x, 4, Math.max(4, aScreen.width - aiWidget.cardWidth - 4))
    aiWidget.y = clampLocal(aPos.y, 4, Math.max(4, aScreen.height - aiWidget.cardHeight - 4))
  }

  function clampLocal(val, minVal, maxVal) {
    return Math.max(minVal, Math.min(maxVal, Math.round(val)))
  }

  function clampWidgetWindow(win, widget) {
    var s = win.screen || primaryScreen()
    if (!s) return
    widget.x = clampLocal(widget.x, 8, Math.max(8, s.width - widget.cardWidth - 8))
    widget.y = clampLocal(widget.y, 8, Math.max(8, s.height - widget.cardHeight - 8))
  }

  function applyPositionsFromState() {
    var prim = primaryScreen()
    if (!prim) return

    var cScreen = findScreenByName(clockPos.screen) || prim
    var cPos = (clockPos.x >= 0 && clockPos.y >= 0) ? clockPos : defaultClockPos(cScreen)
    clockWindow.screen = cScreen
    clockWidget.x = clampLocal(cPos.x, 8, Math.max(8, cScreen.width - clockWidget.cardWidth - 8))
    clockWidget.y = clampLocal(cPos.y, 8, Math.max(8, cScreen.height - clockWidget.cardHeight - 8))

    var calScreen = findScreenByName(calendarPos.screen) || prim
    var calP = (calendarPos.x >= 0 && calendarPos.y >= 0) ? calendarPos : defaultCalendarPos(calScreen)
    calendarWindow.screen = calScreen
    calendarWidget.x = clampLocal(calP.x, 8, Math.max(8, calScreen.width - calendarWidget.cardWidth - 8))
    calendarWidget.y = clampLocal(calP.y, 8, Math.max(8, calScreen.height - calendarWidget.cardHeight - 8))

    var ghScreen = findScreenByName(githubPos.screen) || prim
    var ghP = (githubPos.x >= 0 && githubPos.y >= 0) ? githubPos : defaultGithubPos(ghScreen)
    githubWindow.screen = ghScreen
    githubWidget.x = clampLocal(ghP.x, 8, Math.max(8, ghScreen.width - githubWidget.cardWidth - 8))
    githubWidget.y = clampLocal(ghP.y, 8, Math.max(8, ghScreen.height - githubWidget.cardHeight - 8))

    var wScreen = findScreenByName(weatherPos.screen) || prim
    var wP = (weatherPos.x >= 0 && weatherPos.y >= 0) ? weatherPos : defaultWeatherPos(wScreen)
    weatherWindow.screen = wScreen
    weatherWidget.x = clampLocal(wP.x, 8, Math.max(8, wScreen.width - weatherWidget.cardWidth - 8))
    weatherWidget.y = clampLocal(wP.y, 8, Math.max(8, wScreen.height - weatherWidget.cardHeight - 8))

    var mScreen = findScreenByName(musicPos.screen) || prim
    var mP = (musicPos.x >= 0 && musicPos.y >= 0) ? musicPos : defaultMusicPos(mScreen)
    musicWindow.screen = mScreen
    musicWidget.x = clampLocal(mP.x, 8, Math.max(8, mScreen.width - musicWidget.cardWidth - 8))
    musicWidget.y = clampLocal(mP.y, 8, Math.max(8, mScreen.height - musicWidget.cardHeight - 8))

    var obScreen = findScreenByName(obsidianPos.screen) || prim
    var obP = (obsidianPos.x >= 0 && obsidianPos.y >= 0) ? obsidianPos : defaultObsidianPos(obScreen)
    obsidianWindow.screen = obScreen
    obsidianWidget.x = clampLocal(obP.x, 8, Math.max(8, obScreen.width - obsidianWidget.cardWidth - 8))
    obsidianWidget.y = clampLocal(obP.y, 8, Math.max(8, obScreen.height - obsidianWidget.cardHeight - 8))

    applyAiPositionFromState()
    applyAllExtraAiPositions()
  }

  function loadState(raw) {
    try {
      if (raw && raw.trim().length > 0) {
        var parsed = JSON.parse(raw)
        if (parsed.clockStyle === "analog" || parsed.clockStyle === "digital" || parsed.clockStyle === "hybrid") {
          root.clockStyle = parsed.clockStyle
        }
        if (typeof parsed.clockScale === "number" && !isNaN(parsed.clockScale)) {
          root.clockScale = Math.max(0.75, Math.min(1.75, parsed.clockScale))
        }
        if (typeof parsed.clockCustomWidth === "number" && isFinite(parsed.clockCustomWidth)) {
          root.clockCustomWidth = parsed.clockCustomWidth > 0 ? Math.round(parsed.clockCustomWidth) : -1
        }
        if (typeof parsed.clockCustomHeight === "number" && isFinite(parsed.clockCustomHeight)) {
          root.clockCustomHeight = parsed.clockCustomHeight > 0 ? Math.round(parsed.clockCustomHeight) : -1
        }
        if (parsed.calendarStyle === "today" || parsed.calendarStyle === "month" || parsed.calendarStyle === "extended") {
          root.calendarStyle = parsed.calendarStyle
        }
        if (typeof parsed.calendarScale === "number" && !isNaN(parsed.calendarScale)) {
          root.calendarScale = Math.max(0.75, Math.min(1.75, parsed.calendarScale))
        }
        if (typeof parsed.calendarCustomWidth === "number" && isFinite(parsed.calendarCustomWidth)) {
          root.calendarCustomWidth = parsed.calendarCustomWidth > 0 ? Math.round(parsed.calendarCustomWidth) : -1
        }
        if (typeof parsed.calendarCustomHeight === "number" && isFinite(parsed.calendarCustomHeight)) {
          root.calendarCustomHeight = parsed.calendarCustomHeight > 0 ? Math.round(parsed.calendarCustomHeight) : -1
        }
        if (parsed.glassTheme === "auto" || parsed.glassTheme === "dark" || parsed.glassTheme === "light" || parsed.glassTheme === "brand") {
          root.glassTheme = parsed.glassTheme
        }
        if (typeof parsed.clockVisible === "boolean") {
          root.clockVisible = parsed.clockVisible
        }
        if (typeof parsed.calendarVisible === "boolean") {
          root.calendarVisible = parsed.calendarVisible
        }
        if (parsed.githubStyle === "minimal" || parsed.githubStyle === "compact" || parsed.githubStyle === "full") {
          root.githubStyle = parsed.githubStyle
        }
        if (typeof parsed.githubScale === "number" && !isNaN(parsed.githubScale)) {
          root.githubScale = Math.max(0.75, Math.min(1.75, parsed.githubScale))
        }
        if (typeof parsed.githubCustomWidth === "number" && isFinite(parsed.githubCustomWidth)) {
          root.githubCustomWidth = parsed.githubCustomWidth > 0 ? Math.round(parsed.githubCustomWidth) : -1
        }
        if (typeof parsed.githubCustomHeight === "number" && isFinite(parsed.githubCustomHeight)) {
          root.githubCustomHeight = parsed.githubCustomHeight > 0 ? Math.round(parsed.githubCustomHeight) : -1
        }
        if (typeof parsed.githubVisible === "boolean") {
          root.githubVisible = parsed.githubVisible
        }
        if (parsed.githubColorMode === "green" || parsed.githubColorMode === "accent") {
          root.githubColorMode = parsed.githubColorMode
        }
        if (typeof parsed.githubUsername === "string") {
          root.githubUsername = parsed.githubUsername.trim()
        }
        if (parsed.weatherStyle === "compact" || parsed.weatherStyle === "extended") {
          root.weatherStyle = parsed.weatherStyle
        }
        if (typeof parsed.weatherScale === "number" && !isNaN(parsed.weatherScale)) {
          root.weatherScale = Math.max(0.75, Math.min(1.75, parsed.weatherScale))
        }
        if (typeof parsed.weatherCustomWidth === "number" && isFinite(parsed.weatherCustomWidth)) {
          root.weatherCustomWidth = parsed.weatherCustomWidth > 0 ? Math.round(parsed.weatherCustomWidth) : -1
        }
        if (typeof parsed.weatherCustomHeight === "number" && isFinite(parsed.weatherCustomHeight)) {
          root.weatherCustomHeight = parsed.weatherCustomHeight > 0 ? Math.round(parsed.weatherCustomHeight) : -1
        }
        if (typeof parsed.weatherVisible === "boolean") {
          root.weatherVisible = parsed.weatherVisible
        }
        if (parsed.weatherUnit === "c" || parsed.weatherUnit === "f") {
          root.weatherUnit = parsed.weatherUnit
        }
        if (typeof parsed.weatherLocation === "string") {
          root.weatherLocation = parsed.weatherLocation.trim().slice(0, 80)
        }
        if (parsed.musicStyle === "artwork" || parsed.musicStyle === "wide") {
          root.musicStyle = parsed.musicStyle
        }
        if (parsed.musicLinkedApp === "spotify" || parsed.musicLinkedApp === "youtube-music" || parsed.musicLinkedApp === "auto") {
          root.musicLinkedApp = parsed.musicLinkedApp
        }
        if (typeof parsed.musicScale === "number" && !isNaN(parsed.musicScale)) {
          root.musicScale = Math.max(0.75, Math.min(1.75, parsed.musicScale))
        }
        if (typeof parsed.musicCustomWidth === "number" && isFinite(parsed.musicCustomWidth)) {
          root.musicCustomWidth = parsed.musicCustomWidth > 0 ? Math.round(parsed.musicCustomWidth) : -1
        }
        if (typeof parsed.musicCustomHeight === "number" && isFinite(parsed.musicCustomHeight)) {
          root.musicCustomHeight = parsed.musicCustomHeight > 0 ? Math.round(parsed.musicCustomHeight) : -1
        }
        if (typeof parsed.musicVisible === "boolean") {
          root.musicVisible = parsed.musicVisible
        }
        if (parsed.musicLikedTracks && typeof parsed.musicLikedTracks === "object") {
          root.musicLikedTracks = parsed.musicLikedTracks
        }
        if (parsed.obsidianStyle === "minimal" || parsed.obsidianStyle === "compact" || parsed.obsidianStyle === "full") {
          root.obsidianStyle = parsed.obsidianStyle
        }
        if (parsed.obsidianColorMode === "amber" || parsed.obsidianColorMode === "theme") {
          root.obsidianColorMode = parsed.obsidianColorMode
        }
        if (typeof parsed.obsidianScale === "number" && !isNaN(parsed.obsidianScale)) {
          root.obsidianScale = Math.max(0.75, Math.min(1.75, parsed.obsidianScale))
        }
        if (typeof parsed.obsidianCustomWidth === "number" && isFinite(parsed.obsidianCustomWidth)) {
          root.obsidianCustomWidth = parsed.obsidianCustomWidth > 0 ? Math.round(parsed.obsidianCustomWidth) : -1
        }
        if (typeof parsed.obsidianCustomHeight === "number" && isFinite(parsed.obsidianCustomHeight)) {
          root.obsidianCustomHeight = parsed.obsidianCustomHeight > 0 ? Math.round(parsed.obsidianCustomHeight) : -1
        }
        if (typeof parsed.obsidianVisible === "boolean") {
          root.obsidianVisible = parsed.obsidianVisible
        }
        if (typeof parsed.obsidianVaultPath === "string") {
          root.obsidianVaultPath = parsed.obsidianVaultPath.trim()
        }
        if (typeof parsed.obsidianPinnedNote === "string" && parsed.obsidianPinnedNote.trim().length > 0) {
          root.obsidianPinnedNote = root.dailyPinFor(parsed.obsidianPinnedNote.trim())
        }
        if (typeof parsed.obsidianCaptureTarget === "string" && parsed.obsidianCaptureTarget.trim().length > 0) {
          root.obsidianCaptureTarget = parsed.obsidianCaptureTarget.trim()
        }
        if (typeof parsed.widgetRadius === "number" && isFinite(parsed.widgetRadius)) {
          root.widgetRadius = Math.max(0, Math.min(36, Math.round(parsed.widgetRadius)))
        }
        if (typeof parsed.uniformScale === "number" && isFinite(parsed.uniformScale)) {
          root.uniformScale = Math.max(0.75, Math.min(1.75, parsed.uniformScale))
        }
        if (typeof parsed.snapAlign === "boolean") {
          root.snapAlign = parsed.snapAlign
        }
        if (typeof parsed.widgetsLocked === "boolean") {
          root.widgetsLocked = parsed.widgetsLocked
        }
        if (parsed.clock && typeof parsed.clock.x === "number" && typeof parsed.clock.y === "number") {
          root.clockPos = {
            screen: String(parsed.clock.screen || ""),
            x: parsed.clock.x,
            y: parsed.clock.y
          }
        }
        if (parsed.calendar && typeof parsed.calendar.x === "number" && typeof parsed.calendar.y === "number") {
          root.calendarPos = {
            screen: String(parsed.calendar.screen || ""),
            x: parsed.calendar.x,
            y: parsed.calendar.y
          }
        }
        if (parsed.github && typeof parsed.github.x === "number" && typeof parsed.github.y === "number") {
          root.githubPos = {
            screen: String(parsed.github.screen || ""),
            x: parsed.github.x,
            y: parsed.github.y
          }
        }
        if (parsed.weather && typeof parsed.weather.x === "number" && typeof parsed.weather.y === "number") {
          root.weatherPos = {
            screen: String(parsed.weather.screen || ""),
            x: parsed.weather.x,
            y: parsed.weather.y
          }
        }
        if (parsed.music && typeof parsed.music.x === "number" && typeof parsed.music.y === "number") {
          root.musicPos = {
            screen: String(parsed.music.screen || ""),
            x: parsed.music.x,
            y: parsed.music.y
          }
        }
        if (parsed.obsidian && typeof parsed.obsidian.x === "number" && typeof parsed.obsidian.y === "number") {
          root.obsidianPos = {
            screen: String(parsed.obsidian.screen || ""),
            x: parsed.obsidian.x,
            y: parsed.obsidian.y
          }
        }
        if (typeof parsed.aiScreen === "string") {
          root.aiScreen = parsed.aiScreen
        }
        if (typeof parsed.aiTool === "string" && parsed.aiTool.length > 0) {
          root.aiTool = parsed.aiTool
        }
        if (parsed.aiWindowMode === "session" || parsed.aiWindowMode === "weekly") {
          root.aiWindowMode = parsed.aiWindowMode
        }
        if (parsed.aiDisplayMode === "used" || parsed.aiDisplayMode === "left") {
          root.aiDisplayMode = parsed.aiDisplayMode
        }
        if (parsed.aiMascotTheme === "auto" || parsed.aiMascotTheme === "ember" || parsed.aiMascotTheme === "ultraviolet" || parsed.aiMascotTheme === "emerald" || parsed.aiMascotTheme === "obsidian") {
          root.aiMascotTheme = parsed.aiMascotTheme
        }
        if (typeof parsed.aiMascotStyle === "string" && parsed.aiMascotStyle.length > 0) {
          root.aiMascotStyle = parsed.aiMascotStyle
        }
        if (parsed.aiMascotReadout === "percent" || parsed.aiMascotReadout === "timer") {
          root.aiMascotReadout = parsed.aiMascotReadout
        }
        if (typeof parsed.aiCustomWidth === "number" && isFinite(parsed.aiCustomWidth)) {
          root.aiCustomWidth = parsed.aiCustomWidth > 0 ? Math.round(parsed.aiCustomWidth) : -1
        }
        if (typeof parsed.aiCustomHeight === "number" && isFinite(parsed.aiCustomHeight)) {
          root.aiCustomHeight = parsed.aiCustomHeight > 0 ? Math.round(parsed.aiCustomHeight) : -1
        }
        if (Array.isArray(parsed.aiExtras)) {
          root.syncAiExtrasFromArray(parsed.aiExtras)
        }
      }
    } catch (e) {
      // Ignore malformed state and fall back to defaults.
    }
    applyPositionsFromState()
    root.stateLoaded = true
  }

  function saveState() {
    var payload = {
      clockStyle: root.clockStyle,
      clockScale: root.clockScale,
      clockCustomWidth: root.clockCustomWidth,
      clockCustomHeight: root.clockCustomHeight,
      clockVisible: root.clockVisible,
      calendarStyle: root.calendarStyle,
      calendarScale: root.calendarScale,
      calendarCustomWidth: root.calendarCustomWidth,
      calendarCustomHeight: root.calendarCustomHeight,
      calendarVisible: root.calendarVisible,
      githubStyle: root.githubStyle,
      githubScale: root.githubScale,
      githubCustomWidth: root.githubCustomWidth,
      githubCustomHeight: root.githubCustomHeight,
      githubVisible: root.githubVisible,
      githubColorMode: root.githubColorMode,
      githubUsername: root.githubUsername,
      weatherStyle: root.weatherStyle,
      weatherScale: root.weatherScale,
      weatherCustomWidth: root.weatherCustomWidth,
      weatherCustomHeight: root.weatherCustomHeight,
      weatherVisible: root.weatherVisible,
      weatherUnit: root.weatherUnit,
      weatherLocation: root.weatherLocation,
      musicStyle: root.musicStyle,
      musicLinkedApp: root.musicLinkedApp,
      musicScale: root.musicScale,
      musicCustomWidth: root.musicCustomWidth,
      musicCustomHeight: root.musicCustomHeight,
      musicVisible: root.musicVisible,
      musicLikedTracks: root.musicLikedTracks,
      obsidianStyle: root.obsidianStyle,
      obsidianColorMode: root.obsidianColorMode,
      obsidianScale: root.obsidianScale,
      obsidianCustomWidth: root.obsidianCustomWidth,
      obsidianCustomHeight: root.obsidianCustomHeight,
      obsidianVisible: root.obsidianVisible,
      obsidianVaultPath: root.obsidianVaultPath,
      obsidianPinnedNote: root.obsidianPinnedNote,
      obsidianCaptureTarget: root.obsidianCaptureTarget,
      widgetRadius: root.widgetRadius,
      uniformScale: root.uniformScale,
      snapAlign: root.snapAlign,
      widgetsLocked: root.widgetsLocked,
      glassTheme: root.glassTheme,
      aiScreen: root.aiScreen,
      aiTool: root.aiTool,
      aiWindowMode: root.aiWindowMode,
      aiDisplayMode: root.aiDisplayMode,
      aiMascotTheme: root.aiMascotTheme,
      aiMascotStyle: root.aiMascotStyle,
      aiMascotReadout: root.aiMascotReadout,
      aiCustomWidth: root.aiCustomWidth,
      aiCustomHeight: root.aiCustomHeight,
      aiExtras: root.serializeAiExtras(),
      clock: {
        screen: clockWindow.screen ? clockWindow.screen.name : "",
        x: Math.round(clockWidget.x),
        y: Math.round(clockWidget.y)
      },
      calendar: {
        screen: calendarWindow.screen ? calendarWindow.screen.name : "",
        x: Math.round(calendarWidget.x),
        y: Math.round(calendarWidget.y)
      },
      github: {
        screen: githubWindow.screen ? githubWindow.screen.name : "",
        x: Math.round(githubWidget.x),
        y: Math.round(githubWidget.y)
      },
      weather: {
        screen: weatherWindow.screen ? weatherWindow.screen.name : "",
        x: Math.round(weatherWidget.x),
        y: Math.round(weatherWidget.y)
      },
      music: {
        screen: musicWindow.screen ? musicWindow.screen.name : "",
        x: Math.round(musicWidget.x),
        y: Math.round(musicWidget.y)
      },
      obsidian: {
        screen: obsidianWindow.screen ? obsidianWindow.screen.name : "",
        x: Math.round(obsidianWidget.x),
        y: Math.round(obsidianWidget.y)
      }
    }
    root._stateSaving = true
    stateFile.setText(JSON.stringify(payload, null, 2) + "\n")
    Qt.callLater(function() { root._stateSaving = false })
  }

  function cycleObsidianStyle() {
    if (obsidianStyle === "minimal") obsidianStyle = "compact"
    else if (obsidianStyle === "compact") obsidianStyle = "full"
    else obsidianStyle = "minimal"
    obsidianCustomWidth = -1
    obsidianCustomHeight = -1
    clampWidgetWindow(obsidianWindow, obsidianWidget)
    saveState()
  }

  function setObsidianStyle(style) {
    if (style !== "minimal" && style !== "compact" && style !== "full") return
    obsidianStyle = style
    obsidianCustomWidth = -1
    obsidianCustomHeight = -1
    menuOpen = false
    clampWidgetWindow(obsidianWindow, obsidianWidget)
    saveState()
  }

  function setObsidianColorMode(mode) {
    if (mode !== "amber" && mode !== "theme") return
    obsidianColorMode = mode
    menuOpen = false
    saveState()
  }

  function setObsidianVaultPath(vaultPath) {
    var cleaned = String(vaultPath || "").trim()
    obsidianVaultPath = cleaned
    if (cleaned !== "") {
      obsidianData.selectVault(cleaned)
    } else {
      obsidianData.refreshVaults()
    }
    menuOpen = false
    saveState()
  }

  function cycleObsidianVault() {
    obsidianData.cycleVault()
    if (obsidianData.activeVaultPath !== "") {
      obsidianVaultPath = obsidianData.activeVaultPath
      saveState()
    }
  }

  // A dated note ("to-do/2026-11-27.md") is a daily list: pin its folder's pattern
  // ("to-do/{{date}}.md") so the card follows the calendar instead of freezing on one day.
  function dailyPinFor(notePath) {
    var p = String(notePath || "").trim()
    var m = p.match(/^(.*?)(\d{4}-\d{2}-\d{2})(\.md)$/)
    return m ? m[1] + "{{date}}" + m[3] : p
  }

  function setObsidianPinnedNote(notePath) {
    var cleaned = dailyPinFor(notePath)
    if (cleaned === "") cleaned = "Inbox.md"
    obsidianPinnedNote = cleaned
    obsidianData.loadNote(cleaned)
    saveState()
  }

  function setObsidianCaptureTarget(notePath) {
    var cleaned = String(notePath || "").trim()
    if (cleaned === "") cleaned = "Inbox.md"
    obsidianCaptureTarget = cleaned
    saveState()
  }

  function refreshObsidian() {
    obsidianData.refreshAll(true)
  }

  function prepareObsidianControls() {
    if (!obsidianData.active) obsidianData.refreshVaults()
  }

  function cycleClockStyle() {
    if (clockStyle === "analog") clockStyle = "digital"
    else if (clockStyle === "digital") clockStyle = "hybrid"
    else clockStyle = "analog"
    clockCustomWidth = -1
    clockCustomHeight = -1
    clampWidgetWindow(clockWindow, clockWidget)
    saveState()
  }

  function setClockStyle(style) {
    clockStyle = style
    clockCustomWidth = -1
    clockCustomHeight = -1
    menuOpen = false
    clampWidgetWindow(clockWindow, clockWidget)
    saveState()
  }

  function cycleCalendarStyle() {
    if (calendarStyle === "today") calendarStyle = "month"
    else if (calendarStyle === "month") calendarStyle = "extended"
    else calendarStyle = "today"
    calendarCustomWidth = -1
    calendarCustomHeight = -1
    clampWidgetWindow(calendarWindow, calendarWidget)
    saveState()
  }

  function setCalendarStyle(style) {
    calendarStyle = style
    calendarCustomWidth = -1
    calendarCustomHeight = -1
    menuOpen = false
    clampWidgetWindow(calendarWindow, calendarWidget)
    saveState()
  }

  function cycleMusicStyle() {
    musicStyle = musicStyle === "artwork" ? "wide" : "artwork"
    musicCustomWidth = -1
    musicCustomHeight = -1
    clampWidgetWindow(musicWindow, musicWidget)
    saveState()
  }

  function setMusicStyle(style) {
    if (style !== "artwork" && style !== "wide") return
    musicStyle = style
    musicCustomWidth = -1
    musicCustomHeight = -1
    menuOpen = false
    clampWidgetWindow(musicWindow, musicWidget)
    saveState()
  }

  function setMusicLinkedApp(app) {
    if (app !== "spotify" && app !== "youtube-music" && app !== "auto") return
    musicLinkedApp = app
    musicPreferredPlayerKey = ""
    saveState()
  }

  function _matchesLinkedApp(player, app) {
    if (!player || !app || app === "auto") return false
    var info = (String(player.dbusName || "") + " " + String(player.desktopEntry || "") + " " + String(player.identity || "")).toLowerCase()
    if (app === "spotify") return info.indexOf("spotify") !== -1
    if (app === "youtube-music") {
      return info.indexOf("youtube") !== -1
        || info.indexOf("ytmdesktop") !== -1
        || info.indexOf("chromium") !== -1
        || info.indexOf("chrome") !== -1
        || info.indexOf("brave") !== -1
        || info.indexOf("edge") !== -1
    }
    return false
  }

  function musicLaunchLinkedApp() {
    if (musicLinkedApp === "youtube-music") {
      Quickshell.execDetached(["bash", "-c", "exec omarchy-launch-webapp 'https://music.youtube.com/'"])
    } else {
      Quickshell.execDetached(["bash", "-c", "exec omarchy-launch-or-focus spotify spotify-launcher"])
    }
  }

  // MPRIS active player selection and playback helpers
  readonly property var mprisPlayers: Mpris.players ? Mpris.players.values : []
  readonly property var musicActivePlayer: selectMusicPlayer()

  function musicPlayerKey(player) {
    if (!player) return ""
    return String(player.uniqueId || player.dbusName || player.identity || player.desktopEntry || "")
  }

  function _isProxyMpris(player) {
    var dbus = String(player && player.dbusName || "").toLowerCase()
    var de = String(player && player.desktopEntry || "").toLowerCase()
    return dbus.indexOf("playerctld") !== -1 || de === "playerctld"
  }

  function selectMusicPlayer() {
    var list = mprisPlayers || []
    if (list.length === 0) return null

    var preferred = null
    if (musicPreferredPlayerKey.length > 0) {
      for (var i = 0; i < list.length; i++) {
        if (musicPlayerKey(list[i]) === musicPreferredPlayerKey) {
          preferred = list[i]
          break
        }
      }
    }

    // Prefer actively playing non-proxy player, or preferred if playing
    if (preferred && preferred.isPlaying) return preferred
    var playingProxy = null
    for (var j = 0; j < list.length; j++) {
      var p = list[j]
      if (p && p.isPlaying) {
        if (!_isProxyMpris(p)) return p
        if (!playingProxy) playingProxy = p
      }
    }
    if (playingProxy) return playingProxy
    if (preferred) return preferred

    // Prefer the linked app if present
    if (musicLinkedApp !== "auto") {
      for (var l = 0; l < list.length; l++) {
        var lp = list[l]
        if (lp && !_isProxyMpris(lp) && _matchesLinkedApp(lp, musicLinkedApp)) return lp
      }
    }

    // Otherwise prefer one with track metadata
    for (var k = 0; k < list.length; k++) {
      var tp = list[k]
      if (tp && (tp.trackTitle || tp.trackArtist || tp.trackArtUrl) && !_isProxyMpris(tp)) return tp
    }
    for (var m = 0; m < list.length; m++) {
      if (list[m] && (list[m].trackTitle || list[m].trackArtist)) return list[m]
    }
    return list[0]
  }

  function musicAvailableSources() {
    var list = mprisPlayers || []
    var out = []
    for (var i = 0; i < list.length; i++) {
      var p = list[i]
      if (!p) continue
      if (_isProxyMpris(p) && list.length > 1) continue
      if (p.trackTitle || p.trackArtist || p.identity || p.desktopEntry || p.canControl) {
        out.push(p)
      }
    }
    return out
  }

  function musicCyclePlayer() {
    var sources = musicAvailableSources()
    if (sources.length <= 1) return
    var curKey = musicPlayerKey(musicActivePlayer)
    var idx = -1
    for (var i = 0; i < sources.length; i++) {
      if (musicPlayerKey(sources[i]) === curKey) { idx = i; break }
    }
    var next = sources[(idx + 1) % sources.length]
    musicPreferredPlayerKey = musicPlayerKey(next)
    musicPositionSec = next && next.positionSupported ? next.position : 0
  }

  function musicRaiseOrCycle() {
    var p = musicActivePlayer
    if (!p) {
      musicLaunchLinkedApp()
    } else if (p.canRaise) {
      p.raise()
    } else {
      musicCyclePlayer()
    }
  }

  function musicTogglePlayPause() {
    var p = musicActivePlayer
    if (!p) {
      musicLaunchLinkedApp()
      return
    }
    if (p.canTogglePlaying) p.togglePlaying()
    else if (p.isPlaying && p.canPause) p.pause()
    else if (!p.isPlaying && p.canPlay) p.play()
  }

  function musicNext() {
    var p = musicActivePlayer
    if (p && p.canGoNext) p.next()
  }

  function musicPrevious() {
    var p = musicActivePlayer
    if (p && p.canGoPrevious) p.previous()
  }

  function musicSeekTo(targetSeconds) {
    var p = musicActivePlayer
    if (!p || !p.canSeek) return
    var cur = p.positionSupported ? p.position : musicPositionSec
    var delta = targetSeconds - cur
    p.seek(delta)
    musicPositionSec = Math.max(0, targetSeconds)
  }

  function musicCurrentTrackKey() {
    var p = musicActivePlayer
    if (!p) return ""
    var t = String(p.trackTitle || "").trim()
    var a = String(p.trackArtist || "").trim()
    if (!t && !a) return ""
    return t + "||" + a
  }

  function musicIsCurrentLiked() {
    var k = musicCurrentTrackKey()
    return k.length > 0 && !!musicLikedTracks[k]
  }

  function musicToggleLike() {
    var k = musicCurrentTrackKey()
    if (!k) return
    var copy = Object.assign({}, musicLikedTracks || {})
    if (copy[k]) delete copy[k]
    else copy[k] = true
    musicLikedTracks = copy
    saveState()
  }

  onMusicActivePlayerChanged: {
    var p = musicActivePlayer
    musicPositionSec = (p && p.positionSupported) ? p.position : 0
  }

  Connections {
    target: root.musicActivePlayer
    ignoreUnknownSignals: true
    function onPositionChanged() {
      if (root.musicActivePlayer && root.musicActivePlayer.positionSupported) {
        root.musicPositionSec = root.musicActivePlayer.position
      }
    }
    function onTrackChanged() {
      if (root.musicActivePlayer && root.musicActivePlayer.positionSupported) {
        root.musicPositionSec = root.musicActivePlayer.position
      } else {
        root.musicPositionSec = 0
      }
    }
  }

  Timer {
    id: musicPositionTimer
    interval: 500
    repeat: true
    running: root.musicVisible && root.musicActivePlayer !== null && root.musicActivePlayer.isPlaying
    onTriggered: {
      var p = root.musicActivePlayer
      if (!p) return
      if (p.positionSupported) {
        root.musicPositionSec = p.position
      } else if (p.lengthSupported && p.length > 0) {
        root.musicPositionSec = Math.min(p.length, root.musicPositionSec + 0.5)
      }
    }
  }

  function cycleGithubStyle() {
    if (githubStyle === "minimal") githubStyle = "compact"
    else if (githubStyle === "compact") githubStyle = "full"
    else githubStyle = "minimal"
    githubCustomWidth = -1
    githubCustomHeight = -1
    clampWidgetWindow(githubWindow, githubWidget)
    saveState()
  }

  function setGithubStyle(style) {
    if (style !== "minimal" && style !== "compact" && style !== "full") return
    githubStyle = style
    githubCustomWidth = -1
    githubCustomHeight = -1
    menuOpen = false
    clampWidgetWindow(githubWindow, githubWidget)
    saveState()
  }

  function setGithubColorMode(mode) {
    if (mode !== "green" && mode !== "accent") return
    githubColorMode = mode
    saveState()
  }

  function setGithubUsername(name) {
    var trimmed = String(name || "").trim().replace(/^@/, "")
    if (trimmed === githubUsername) return
    githubUsername = trimmed
    saveState()
    refreshGithub()
  }

  function cycleWeatherStyle() {
    weatherStyle = weatherStyle === "compact" ? "extended" : "compact"
    weatherCustomWidth = -1
    weatherCustomHeight = -1
    clampWidgetWindow(weatherWindow, weatherWidget)
    saveState()
  }

  function setWeatherStyle(style) {
    if (style !== "compact" && style !== "extended") return
    weatherStyle = style
    weatherCustomWidth = -1
    weatherCustomHeight = -1
    menuOpen = false
    clampWidgetWindow(weatherWindow, weatherWidget)
    saveState()
  }

  function setWeatherUnit(u) {
    if (u !== "c" && u !== "f") return
    weatherUnit = u
    menuOpen = false
    saveState()
  }

  function setWeatherLocation(loc) {
    var trimmed = String(loc || "").trim().slice(0, 80)
    if (trimmed === weatherLocation) return
    weatherLocation = trimmed
    weatherLat = NaN
    weatherLon = NaN
    weatherResolvedCity = ""
    saveState()
    refreshWeather()
  }

  function _weatherCategory(code) {
    if (code === 0) return "clear"
    if (code === 1 || code === 2) return "partly"
    if (code === 3) return "cloudy"
    if (code === 45 || code === 48) return "fog"
    if (code >= 51 && code <= 57) return "drizzle"
    if ((code >= 61 && code <= 67) || (code >= 80 && code <= 82)) return "rain"
    if ((code >= 71 && code <= 77) || (code >= 85 && code <= 86)) return "snow"
    if (code >= 95) return "storm"
    return "partly"
  }

  function _weatherLabel(code, isDayFlag) {
    var cat = _weatherCategory(code)
    if (cat === "clear") return isDayFlag ? "sunny" : "clear"
    if (cat === "partly") return isDayFlag ? "sunny" : "partly"
    if (cat === "cloudy") return "cloudy"
    if (cat === "fog") return "foggy"
    if (cat === "drizzle") return "drizzle"
    if (cat === "rain") return "rainy"
    if (cat === "snow") return "snowy"
    if (cat === "storm") return "stormy"
    return "clear"
  }

  function _applyWeatherSnapshot(snap) {
    if (!snap || typeof snap !== "object") return false
    if (typeof snap.tempC !== "number" || !isFinite(snap.tempC)) return false
    root.weatherCity = String(snap.city || "Local").slice(0, 40)
    root.weatherTempC = snap.tempC
    root.weatherFeelsLikeC = (typeof snap.feelsLikeC === "number" && isFinite(snap.feelsLikeC)) ? snap.feelsLikeC : snap.tempC
    root.weatherCode = (typeof snap.code === "number" && isFinite(snap.code)) ? Math.round(snap.code) : 0
    root.weatherIsDay = snap.isDay !== false
    root.weatherCondition = String(snap.condition || root._weatherLabel(root.weatherCode, root.weatherIsDay)).slice(0, 24)
    root.weatherNextHours = (typeof snap.nextHours === "number" && isFinite(snap.nextHours)) ? Math.max(1, Math.min(12, Math.round(snap.nextHours))) : 4
    root.weatherHighC = (typeof snap.highC === "number" && isFinite(snap.highC)) ? snap.highC : snap.tempC
    root.weatherLowC = (typeof snap.lowC === "number" && isFinite(snap.lowC)) ? snap.lowC : snap.tempC
    root.weatherHumidity = (typeof snap.humidity === "number" && isFinite(snap.humidity)) ? Math.max(0, Math.min(100, Math.round(snap.humidity))) : 0
    root.weatherWindKmh = (typeof snap.windKmh === "number" && isFinite(snap.windKmh)) ? Math.max(0, snap.windKmh) : 0
    root.weatherHourly = Array.isArray(snap.hourly) ? snap.hourly.slice(0, 4) : []
    root.weatherHasData = true
    root.weatherError = ""
    return true
  }

  function parseWeatherCache(raw) {
    try {
      if (!raw || raw.trim().length === 0) return false
      var parsed = JSON.parse(raw)
      return _applyWeatherSnapshot(parsed)
    } catch (e) {
      return false
    }
  }

  function parseWeatherForecast(raw, cityName) {
    try {
      if (!raw || raw.trim().length === 0) return null
      var parsed = JSON.parse(raw)
      var cur = parsed && parsed.current
      if (!cur || typeof cur.temperature_2m !== "number" || !isFinite(cur.temperature_2m)) return null

      var code = typeof cur.weather_code === "number" ? Math.round(cur.weather_code) : 0
      var isDayFlag = cur.is_day !== 0
      var curCat = _weatherCategory(code)

      var hourly = parsed.hourly || {}
      var hTimes = Array.isArray(hourly.time) ? hourly.time : []
      var hTemps = Array.isArray(hourly.temperature_2m) ? hourly.temperature_2m : []
      var hCodes = Array.isArray(hourly.weather_code) ? hourly.weather_code : []
      var hPrecip = Array.isArray(hourly.precipitation_probability) ? hourly.precipitation_probability : []

      var curTimeStr = String(cur.time || "").slice(0, 13)
      var startIdx = 0
      for (var i = 0; i < hTimes.length; i++) {
        if (String(hTimes[i]).slice(0, 13) >= curTimeStr) {
          startIdx = i
          break
        }
      }

      var steadyHours = 1
      for (var k = startIdx + 1; k < Math.min(hTimes.length, startIdx + 12); k++) {
        var hc = typeof hCodes[k] === "number" ? Math.round(hCodes[k]) : code
        if (_weatherCategory(hc) === curCat) steadyHours++
        else break
      }

      var upcoming = []
      for (var j = startIdx + 1; j < Math.min(hTimes.length, startIdx + 5); j++) {
        var tStr = String(hTimes[j] || "")
        var hh = tStr.length >= 13 ? tStr.slice(11, 13) : ""
        var hrNum = parseInt(hh, 10)
        var hourDay = !isNaN(hrNum) ? (hrNum >= 6 && hrNum < 19) : isDayFlag
        upcoming.push({
          label: hh !== "" ? (hh + ":00") : ("+" + (j - startIdx) + "h"),
          tempC: typeof hTemps[j] === "number" && isFinite(hTemps[j]) ? hTemps[j] : cur.temperature_2m,
          code: typeof hCodes[j] === "number" && isFinite(hCodes[j]) ? Math.round(hCodes[j]) : code,
          isDay: hourDay,
          precip: typeof hPrecip[j] === "number" && isFinite(hPrecip[j]) ? hPrecip[j] : 0
        })
      }

      var daily = parsed.daily || {}
      var highArr = Array.isArray(daily.temperature_2m_max) ? daily.temperature_2m_max : []
      var lowArr = Array.isArray(daily.temperature_2m_min) ? daily.temperature_2m_min : []

      return {
        city: String(cityName || root.weatherResolvedCity || root.weatherCity || "Local").slice(0, 40),
        tempC: cur.temperature_2m,
        feelsLikeC: typeof cur.apparent_temperature === "number" && isFinite(cur.apparent_temperature) ? cur.apparent_temperature : cur.temperature_2m,
        code: code,
        isDay: isDayFlag,
        condition: _weatherLabel(code, isDayFlag),
        nextHours: steadyHours,
        highC: (highArr.length > 0 && typeof highArr[0] === "number" && isFinite(highArr[0])) ? highArr[0] : cur.temperature_2m,
        lowC: (lowArr.length > 0 && typeof lowArr[0] === "number" && isFinite(lowArr[0])) ? lowArr[0] : cur.temperature_2m,
        humidity: typeof cur.relative_humidity_2m === "number" && isFinite(cur.relative_humidity_2m) ? Math.round(cur.relative_humidity_2m) : 0,
        windKmh: typeof cur.wind_speed_10m === "number" && isFinite(cur.wind_speed_10m) ? cur.wind_speed_10m : 0,
        hourly: upcoming
      }
    } catch (e) {
      return null
    }
  }

  function _fetchWeatherForecast(lat, lon, cityName) {
    if (weatherForecastProc.running) return
    var url = "https://api.open-meteo.com/v1/forecast?latitude=" + encodeURIComponent(String(lat))
      + "&longitude=" + encodeURIComponent(String(lon))
      + "&current=temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,wind_speed_10m,is_day"
      + "&hourly=temperature_2m,weather_code,precipitation_probability"
      + "&daily=temperature_2m_max,temperature_2m_min"
      + "&timezone=auto&forecast_days=2"
    weatherForecastProc.targetCity = cityName
    weatherForecastProc.stdoutBuf = ""
    weatherForecastProc.command = ["curl", "-fsSL", "--max-time", "10", "--max-filesize", "262144", url]
    weatherForecastProc.running = true
  }

  function refreshWeather() {
    if (weatherGeoProc.running || weatherForecastProc.running) return
    weatherLoading = true
    weatherError = ""
    var loc = root.weatherLocation.trim()
    if (loc === "" && isFinite(root.weatherLat) && isFinite(root.weatherLon) && root.weatherResolvedCity !== "") {
      _fetchWeatherForecast(root.weatherLat, root.weatherLon, root.weatherResolvedCity)
      return
    }
    weatherGeoProc.stdoutBuf = ""
    if (loc !== "") {
      weatherGeoProc.mode = "geocode"
      var geoUrl = "https://geocoding-api.open-meteo.com/v1/search?name=" + encodeURIComponent(loc) + "&count=1&language=en&format=json"
      weatherGeoProc.command = ["curl", "-fsSL", "--max-time", "10", "--max-filesize", "65536", geoUrl]
    } else {
      weatherGeoProc.mode = "ip"
      weatherGeoProc.command = ["curl", "-fsSL", "--max-time", "10", "--max-filesize", "65536", "https://ipwho.is/"]
    }
    weatherGeoProc.running = true
  }

  function _levelNum(levelStr) {
    if (levelStr === "FOURTH_QUARTILE") return 4
    if (levelStr === "THIRD_QUARTILE") return 3
    if (levelStr === "SECOND_QUARTILE") return 2
    if (levelStr === "FIRST_QUARTILE") return 1
    return 0
  }

  function parseGithubData(raw) {
    try {
      if (!raw || raw.trim().length === 0) return false
      var doc = JSON.parse(raw)
      var userObj = doc && doc.data ? (doc.data.user || doc.data.viewer) : null
      if (!userObj || !userObj.contributionsCollection || !userObj.contributionsCollection.contributionCalendar) {
        return false
      }
      var cal = userObj.contributionsCollection.contributionCalendar
      var weeksRaw = cal.weeks || []
      var parsedWeeks = []
      var flatDays = []
      for (var w = 0; w < weeksRaw.length; w++) {
        var daysRaw = weeksRaw[w].contributionDays || []
        var weekArr = []
        for (var d = 0; d < daysRaw.length; d++) {
          var item = daysRaw[d]
          var entry = {
            date: String(item.date || ""),
            count: Number(item.contributionCount || 0),
            level: _levelNum(String(item.contributionLevel || ""))
          }
          weekArr.push(entry)
          flatDays.push(entry)
        }
        parsedWeeks.push(weekArr)
      }

      var curStreak = 0
      var bestStreak = 0
      var running = 0
      for (var i = 0; i < flatDays.length; i++) {
        if (flatDays[i].count > 0) {
          running++
          if (running > bestStreak) bestStreak = running
        } else {
          running = 0
        }
      }
      // Current streak: count backwards from today (allow today == 0 if yesterday > 0)
      var idx = flatDays.length - 1
      if (idx >= 0 && flatDays[idx].count === 0) idx--
      while (idx >= 0 && flatDays[idx].count > 0) {
        curStreak++
        idx--
      }

      root.githubLoadedLogin = String(userObj.login || root.githubUsername || "")
      root.githubTotal = Number(cal.totalContributions || 0)
      root.githubToday = flatDays.length > 0 ? flatDays[flatDays.length - 1].count : 0
      root.githubCurrentStreak = curStreak
      root.githubLongestStreak = bestStreak
      root.githubCommits = Number(userObj.contributionsCollection.totalCommitContributions || 0)
      root.githubReviews = Number(userObj.contributionsCollection.totalPullRequestReviewContributions || 0)
      root.githubIssues = Number(userObj.contributionsCollection.totalIssueContributions || 0)
      root.githubPRs = Number(userObj.contributionsCollection.totalPullRequestContributions || 0)
      root.githubWeeks = parsedWeeks
      root.githubError = ""
      return true
    } catch (e) {
      return false
    }
  }

  function refreshGithub() {
    if (githubFetchProc.running) return
    githubLoading = true
    var u = root.githubUsername.trim()
    var fields = "login contributionsCollection{totalCommitContributions totalPullRequestReviewContributions totalIssueContributions totalPullRequestContributions contributionCalendar{totalContributions weeks{contributionDays{date contributionCount contributionLevel}}}}"
    var query = u !== ""
      ? ("query($login:String!){user(login:$login){" + fields + "}}")
      : ("query{viewer{" + fields + "}}")
    var args = ["gh", "api", "graphql", "-f", "query=" + query]
    if (u !== "") {
      args.push("-F")
      args.push("login=" + u)
    }
    githubFetchProc.stdoutBuf = ""
    githubFetchProc.command = args
    githubFetchProc.running = true
  }

  function setWidgetScale(target, nextScale, shouldSave) {
    var clamped = Math.max(0.75, Math.min(1.75, nextScale))
    if (target === "clock") {
      clockScale = clamped
      clockCustomWidth = -1
      clockCustomHeight = -1
      clampWidgetWindow(clockWindow, clockWidget)
    } else if (target === "calendar") {
      calendarScale = clamped
      calendarCustomWidth = -1
      calendarCustomHeight = -1
      clampWidgetWindow(calendarWindow, calendarWidget)
    } else if (target === "github") {
      githubScale = clamped
      githubCustomWidth = -1
      githubCustomHeight = -1
      clampWidgetWindow(githubWindow, githubWidget)
    } else if (target === "weather") {
      weatherScale = clamped
      weatherCustomWidth = -1
      weatherCustomHeight = -1
      clampWidgetWindow(weatherWindow, weatherWidget)
    } else if (target === "music") {
      musicScale = clamped
      musicCustomWidth = -1
      musicCustomHeight = -1
      clampWidgetWindow(musicWindow, musicWidget)
    } else if (target === "obsidian") {
      obsidianScale = clamped
      obsidianCustomWidth = -1
      obsidianCustomHeight = -1
      clampWidgetWindow(obsidianWindow, obsidianWidget)
    } else if (target === "ai") {
      aiScale = Math.max(0.75, Math.min(1.75, Math.round(clamped * 20) / 20))
      aiCustomWidth = -1
      aiCustomHeight = -1
      applyAiPositionFromState()
      menuOpen = false
      if (shouldSave !== false) {
        saveState()
        saveAiState()
      }
      return
    } else if (isAiExtraTarget(target)) {
      var uidS = aiTargetUid(target)
      var idxS = findAiExtraIndex(uidS)
      if (idxS >= 0) {
        var roundedS = Math.max(0.75, Math.min(1.75, Math.round(clamped * 20) / 20))
        aiExtrasModel.setProperty(idxS, "wScale", roundedS)
        aiExtrasModel.setProperty(idxS, "wCustomWidth", -1)
        aiExtrasModel.setProperty(idxS, "wCustomHeight", -1)
        var wObjS = aiExtraInstantiator.objectAt(idxS)
        if (wObjS && wObjS.winState) clampWidgetWindow(wObjS.winState, wObjS)
        root._aiExtrasEpoch++
      }
    }
    menuOpen = false
    if (shouldSave !== false) {
      saveState()
    }
  }

  function setWidgetSize(target, nextW, nextH, shouldSave) {
    var w = (typeof nextW === "number" && isFinite(nextW) && nextW > 0) ? Math.round(nextW) : -1
    var h = (typeof nextH === "number" && isFinite(nextH) && nextH > 0) ? Math.round(nextH) : -1
    if (target === "clock") {
      clockCustomWidth = w
      clockCustomHeight = h
      clampWidgetWindow(clockWindow, clockWidget)
    } else if (target === "calendar") {
      calendarCustomWidth = w
      calendarCustomHeight = h
      clampWidgetWindow(calendarWindow, calendarWidget)
    } else if (target === "github") {
      githubCustomWidth = w
      githubCustomHeight = h
      clampWidgetWindow(githubWindow, githubWidget)
    } else if (target === "weather") {
      weatherCustomWidth = w
      weatherCustomHeight = h
      clampWidgetWindow(weatherWindow, weatherWidget)
    } else if (target === "music") {
      musicCustomWidth = w
      musicCustomHeight = h
      clampWidgetWindow(musicWindow, musicWidget)
    } else if (target === "obsidian") {
      obsidianCustomWidth = w
      obsidianCustomHeight = h
      clampWidgetWindow(obsidianWindow, obsidianWidget)
    } else if (target === "ai") {
      aiCustomWidth = w
      aiCustomHeight = h
      clampWidgetWindow(aiWindow, aiWidget)
      if (shouldSave !== false) {
        saveState()
        saveAiState()
      }
      return
    } else if (isAiExtraTarget(target)) {
      var uidSz = aiTargetUid(target)
      var idxSz = findAiExtraIndex(uidSz)
      if (idxSz >= 0) {
        aiExtrasModel.setProperty(idxSz, "wCustomWidth", w)
        aiExtrasModel.setProperty(idxSz, "wCustomHeight", h)
        var wObjSz = aiExtraInstantiator.objectAt(idxSz)
        if (wObjSz && wObjSz.winState) clampWidgetWindow(wObjSz.winState, wObjSz)
        root._aiExtrasEpoch++
      }
    }
    if (shouldSave !== false) {
      saveState()
    }
  }

  function resetWidgetSize(target) {
    menuOpen = false
    setWidgetSize(target, -1, -1, true)
  }

  function setGlassTheme(mode) {
    glassTheme = mode
    menuOpen = false
    saveState()
  }

  function setWidgetVisible(target, visible) {
    if (target === "clock") clockVisible = !!visible
    else if (target === "calendar") calendarVisible = !!visible
    else if (target === "github") githubVisible = !!visible
    else if (target === "weather") weatherVisible = !!visible
    else if (target === "music") musicVisible = !!visible
    else if (target === "obsidian") obsidianVisible = !!visible
    else if (target === "ai") {
      setAiVisible(visible)
      return
    }
    saveState()
  }

  function setWidgetsLocked(locked) {
    widgetsLocked = !!locked
    saveState()
  }

  function setWidgetRadius(r) {
    widgetRadius = Math.max(0, Math.min(36, Math.round(r)))
    clampWidgetWindow(clockWindow, clockWidget)
    clampWidgetWindow(calendarWindow, calendarWidget)
    clampWidgetWindow(githubWindow, githubWidget)
    clampWidgetWindow(weatherWindow, weatherWidget)
    clampWidgetWindow(musicWindow, musicWidget)
    clampWidgetWindow(obsidianWindow, obsidianWidget)
    clampWidgetWindow(aiWindow, aiWidget)
    for (var ri = 0; ri < aiExtraInstantiator.count; ri++) {
      var rw = aiExtraInstantiator.objectAt(ri)
      if (rw && rw.winState) clampWidgetWindow(rw.winState, rw)
    }
    saveState()
  }

  function setAllWidgetsScale(nextScale) {
    var clamped = Math.max(0.75, Math.min(1.75, Math.round(nextScale * 20) / 20))
    uniformScale = clamped
    clockScale = clamped
    clockCustomWidth = -1
    clockCustomHeight = -1
    calendarScale = clamped
    calendarCustomWidth = -1
    calendarCustomHeight = -1
    githubScale = clamped
    githubCustomWidth = -1
    githubCustomHeight = -1
    weatherScale = clamped
    weatherCustomWidth = -1
    weatherCustomHeight = -1
    musicScale = clamped
    musicCustomWidth = -1
    musicCustomHeight = -1
    obsidianScale = clamped
    obsidianCustomWidth = -1
    obsidianCustomHeight = -1
    aiScale = clamped
    aiCustomWidth = -1
    aiCustomHeight = -1
    for (var si = 0; si < aiExtrasModel.count; si++) {
      aiExtrasModel.setProperty(si, "wScale", clamped)
      aiExtrasModel.setProperty(si, "wCustomWidth", -1)
      aiExtrasModel.setProperty(si, "wCustomHeight", -1)
    }
    clampWidgetWindow(clockWindow, clockWidget)
    clampWidgetWindow(calendarWindow, calendarWidget)
    clampWidgetWindow(githubWindow, githubWidget)
    clampWidgetWindow(weatherWindow, weatherWidget)
    clampWidgetWindow(musicWindow, musicWidget)
    clampWidgetWindow(obsidianWindow, obsidianWidget)
    applyAiPositionFromState()
    applyAllExtraAiPositions()
    root._aiExtrasEpoch++
    saveState()
    saveAiState()
  }

  function setSnapAlign(enabled) {
    snapAlign = !!enabled
    if (!snapAlign) clearSnapGuides()
    saveState()
  }

  function setAiScale(nextScale) {
    aiScale = Math.max(0.75, Math.min(1.75, Math.round(nextScale * 20) / 20))
    aiCustomWidth = -1
    aiCustomHeight = -1
    applyAiPositionFromState()
    saveState()
    saveAiState()
  }

  function setWidgetScreen(target, screenName) {
    var s = findScreenByName(screenName) || primaryScreen()
    if (!s) return
    if (target === "clock") {
      clockWindow.screen = s
      clampWidgetWindow(clockWindow, clockWidget)
      clockPos = { screen: s.name, x: Math.round(clockWidget.x), y: Math.round(clockWidget.y) }
    } else if (target === "calendar") {
      calendarWindow.screen = s
      clampWidgetWindow(calendarWindow, calendarWidget)
      calendarPos = { screen: s.name, x: Math.round(calendarWidget.x), y: Math.round(calendarWidget.y) }
    } else if (target === "github") {
      githubWindow.screen = s
      clampWidgetWindow(githubWindow, githubWidget)
      githubPos = { screen: s.name, x: Math.round(githubWidget.x), y: Math.round(githubWidget.y) }
    } else if (target === "weather") {
      weatherWindow.screen = s
      clampWidgetWindow(weatherWindow, weatherWidget)
      weatherPos = { screen: s.name, x: Math.round(weatherWidget.x), y: Math.round(weatherWidget.y) }
    } else if (target === "music") {
      musicWindow.screen = s
      clampWidgetWindow(musicWindow, musicWidget)
      musicPos = { screen: s.name, x: Math.round(musicWidget.x), y: Math.round(musicWidget.y) }
    } else if (target === "obsidian") {
      obsidianWindow.screen = s
      clampWidgetWindow(obsidianWindow, obsidianWidget)
      obsidianPos = { screen: s.name, x: Math.round(obsidianWidget.x), y: Math.round(obsidianWidget.y) }
    } else if (target === "ai") {
      aiScreen = s.name
      applyAiPositionFromState()
      if (aiX >= 0 && aiY >= 0) {
        aiX = Math.round(aiWidget.x)
        aiY = Math.round(aiWidget.y)
        saveAiState()
      }
    } else if (isAiExtraTarget(target)) {
      var uidSc = aiTargetUid(target)
      var idxSc = findAiExtraIndex(uidSc)
      if (idxSc >= 0) {
        aiExtrasModel.setProperty(idxSc, "wScreen", s.name)
        var wObjSc = aiExtraInstantiator.objectAt(idxSc)
        if (wObjSc && wObjSc.winState) {
          wObjSc.winState.screen = s
          clampWidgetWindow(wObjSc.winState, wObjSc)
          aiExtrasModel.setProperty(idxSc, "wX", Math.round(wObjSc.x))
          aiExtrasModel.setProperty(idxSc, "wY", Math.round(wObjSc.y))
        }
        root._aiExtrasEpoch++
      }
    }
    saveState()
  }

  function loadAiState(raw) {
    if (root._aiSaving) return
    var shapeChanged = false
    try {
      if (raw && raw.trim().length > 0) {
        var parsed = JSON.parse(raw)
        var prevMode = root.aiMode
        var prevCustomW = root.aiCustomWidth
        var prevCustomH = root.aiCustomHeight
        if (typeof parsed.visible === "boolean") root.aiVisible = parsed.visible
        if (parsed.mode === "hero" || parsed.mode === "ring" || parsed.mode === "stack" || parsed.mode === "mascot") root.aiMode = parsed.mode
        else if (parsed.mode === "overview") root.aiMode = "stack"
        shapeChanged = root.aiStateLoaded && (aiBaseWidthForMode(prevMode) !== aiBaseWidthForMode(root.aiMode) || aiBaseHeightForMode(prevMode) !== aiBaseHeightForMode(root.aiMode))
        if (parsed.corner === "topRight" || parsed.corner === "bottomRight" || parsed.corner === "topLeft" || parsed.corner === "bottomLeft") {
          root.aiCorner = parsed.corner
        }
        if (typeof parsed.useBrandColors === "boolean") root.aiUseBrandColors = parsed.useBrandColors
        if (typeof parsed.x === "number" && isFinite(parsed.x)) root.aiX = parsed.x
        if (typeof parsed.y === "number" && isFinite(parsed.y)) root.aiY = parsed.y
        if (typeof parsed.scale === "number" && isFinite(parsed.scale)) root.aiScale = Math.max(0.75, Math.min(1.75, parsed.scale))
        if (typeof parsed.customWidth === "number" && isFinite(parsed.customWidth)) root.aiCustomWidth = parsed.customWidth > 0 ? Math.round(parsed.customWidth) : -1
        if (typeof parsed.customHeight === "number" && isFinite(parsed.customHeight)) root.aiCustomHeight = parsed.customHeight > 0 ? Math.round(parsed.customHeight) : -1
        if (shapeChanged && root.aiCustomWidth === prevCustomW && root.aiCustomHeight === prevCustomH) {
          root.aiCustomWidth = -1
          root.aiCustomHeight = -1
        }
      }
    } catch (e) {}
    applyAiPositionFromState()
    root.aiStateLoaded = true
    if (shapeChanged) saveState()
  }

  function saveAiState() {
    var payload = {
      visible: root.aiVisible,
      mode: root.aiMode,
      corner: root.aiCorner,
      useBrandColors: root.aiUseBrandColors,
      x: root.aiX,
      y: root.aiY,
      scale: root.aiScale,
      customWidth: root.aiCustomWidth,
      customHeight: root.aiCustomHeight
    }
    root._aiSaving = true
    aiWidgetStateFile.setText(JSON.stringify(payload, null, 2) + "\n")
    Qt.callLater(function() { root._aiSaving = false })
  }

  function setAiVisible(visible) {
    aiVisible = !!visible
    saveAiState()
  }

  function setAiMode(mode) {
    var normalized = mode === "overview" ? "stack" : mode
    if (normalized !== "hero" && normalized !== "ring" && normalized !== "stack" && normalized !== "mascot") return
    var modeChanged = aiMode !== normalized
    aiMode = normalized
    if (modeChanged) {
      aiCustomWidth = -1
      aiCustomHeight = -1
    }
    menuOpen = false
    applyAiPositionFromState()
    saveState()
    saveAiState()
  }

  function setAiMascotTheme(theme) {
    if (theme !== "auto" && theme !== "ember" && theme !== "ultraviolet" && theme !== "emerald" && theme !== "obsidian") return
    aiMascotTheme = theme
    menuOpen = false
    saveState()
  }

  function setAiMascotStyle(style) {
    if (!style) return
    aiMascotStyle = String(style)
    saveState()
  }

  function setAiMascotReadout(readout) {
    if (readout !== "percent" && readout !== "timer") return
    aiMascotReadout = readout
    saveState()
  }

  function setAiWindowMode(mode) {
    if (mode !== "session" && mode !== "weekly") return
    aiWindowMode = mode
    menuOpen = false
    saveState()
  }

  function setAiDisplayMode(mode) {
    if (mode !== "used" && mode !== "left") return
    aiDisplayMode = mode
    menuOpen = false
    saveState()
  }

  function setAiCorner(corner) {
    if (corner !== "topRight" && corner !== "bottomRight" && corner !== "topLeft" && corner !== "bottomLeft") return
    aiCorner = corner
    aiX = -1
    aiY = -1
    applyAiPositionFromState()
    saveAiState()
  }

  function setAiUseBrandColors(enabled) {
    aiUseBrandColors = !!enabled
    saveAiState()
  }

  function setAiTool(toolId, switchToHero) {
    if (!toolId) return
    aiTool = String(toolId)
    if (switchToHero === true && aiMode === "stack") aiMode = "hero"
    menuOpen = false
    saveState()
    saveAiState()
  }

  function resetAiPosition() {
    aiX = -1
    aiY = -1
    applyAiPositionFromState()
    menuOpen = false
    saveAiState()
  }

  // ── Multi-instance AI Desktop Widget Duplication ──

  function isAiExtraTarget(target) {
    return String(target || "").indexOf("ai:") === 0
  }

  function isAiTarget(target) {
    return target === "ai" || isAiExtraTarget(target)
  }

  function aiTargetUid(target) {
    return isAiExtraTarget(target) ? String(target).slice(3) : ""
  }

  function findAiExtraIndex(uid) {
    if (!uid) return -1
    for (var i = 0; i < aiExtrasModel.count; i++) {
      if (aiExtrasModel.get(i).uid === uid) return i
    }
    return -1
  }

  function findAiExtraWidget(uid) {
    var idx = findAiExtraIndex(uid)
    if (idx < 0 || idx >= aiExtraInstantiator.count) return null
    return aiExtraInstantiator.objectAt(idx)
  }

  function aiTargetWidget(target) {
    void(root._aiExtrasEpoch)
    if (isAiExtraTarget(target)) {
      return findAiExtraWidget(aiTargetUid(target)) || aiWidget
    }
    return aiWidget
  }

  function aiTargetScreenName(target) {
    void(root._aiExtrasEpoch)
    if (isAiExtraTarget(target)) {
      var w = findAiExtraWidget(aiTargetUid(target))
      if (w && w.winState && w.winState.screen) return w.winState.screen.name
      var idx = findAiExtraIndex(aiTargetUid(target))
      return idx >= 0 ? String(aiExtrasModel.get(idx).wScreen || "") : ""
    }
    return aiWindow.screen ? aiWindow.screen.name : root.aiScreen
  }

  function aiTargetMode(target) {
    void(root._aiExtrasEpoch)
    if (isAiExtraTarget(target)) {
      var idx = findAiExtraIndex(aiTargetUid(target))
      return idx >= 0 ? String(aiExtrasModel.get(idx).wMode || "ring") : "ring"
    }
    return root.aiMode
  }

  function aiTargetWindowMode(target) {
    void(root._aiExtrasEpoch)
    if (isAiExtraTarget(target)) {
      var idx = findAiExtraIndex(aiTargetUid(target))
      return idx >= 0 ? String(aiExtrasModel.get(idx).wWindowMode || "session") : "session"
    }
    return root.aiWindowMode
  }

  function aiTargetDisplayMode(target) {
    void(root._aiExtrasEpoch)
    if (isAiExtraTarget(target)) {
      var idx = findAiExtraIndex(aiTargetUid(target))
      return idx >= 0 ? String(aiExtrasModel.get(idx).wDisplayMode || "used") : "used"
    }
    return root.aiDisplayMode
  }

  function aiTargetMascotTheme(target) {
    void(root._aiExtrasEpoch)
    if (isAiExtraTarget(target)) {
      var idx = findAiExtraIndex(aiTargetUid(target))
      return idx >= 0 ? String(aiExtrasModel.get(idx).wMascotTheme || "auto") : "auto"
    }
    return root.aiMascotTheme
  }

  function aiTargetMascotStyle(target) {
    void(root._aiExtrasEpoch)
    if (isAiExtraTarget(target)) {
      var idx = findAiExtraIndex(aiTargetUid(target))
      return idx >= 0 ? String(aiExtrasModel.get(idx).wMascotStyle || "auto") : "auto"
    }
    return root.aiMascotStyle
  }

  function aiTargetUseBrandColors(target) {
    void(root._aiExtrasEpoch)
    if (isAiExtraTarget(target)) {
      var idx = findAiExtraIndex(aiTargetUid(target))
      return idx >= 0 ? !!aiExtrasModel.get(idx).wUseBrandColors : false
    }
    return root.aiUseBrandColors
  }

  function aiTargetScale(target) {
    void(root._aiExtrasEpoch)
    if (isAiExtraTarget(target)) {
      var idx = findAiExtraIndex(aiTargetUid(target))
      return idx >= 0 ? Number(aiExtrasModel.get(idx).wScale || 1.0) : 1.0
    }
    return root.aiScale
  }

  function aiTargetHasCustomDims(target) {
    void(root._aiExtrasEpoch)
    if (isAiExtraTarget(target)) {
      var idx = findAiExtraIndex(aiTargetUid(target))
      if (idx < 0) return false
      var entry = aiExtrasModel.get(idx)
      return entry.wCustomWidth > 0 || entry.wCustomHeight > 0
    }
    return root.aiCustomWidth > 0 || root.aiCustomHeight > 0
  }

  function aiTargetCardSizeText(target) {
    void(root._aiExtrasEpoch)
    var w = aiTargetWidget(target)
    return w ? (w.cardWidth + "×" + w.cardHeight) : ""
  }

  function aiExtraCardWidth(uid) {
    void(root._aiExtrasEpoch)
    var w = findAiExtraWidget(uid)
    return w ? w.cardWidth : 180
  }

  function aiExtraCardHeight(uid) {
    void(root._aiExtrasEpoch)
    var w = findAiExtraWidget(uid)
    return w ? w.cardHeight : 180
  }

  function setAiTargetMode(target, mode) {
    if (!isAiExtraTarget(target)) {
      setAiMode(mode)
      return
    }
    var normalized = mode === "overview" ? "stack" : mode
    if (normalized !== "hero" && normalized !== "ring" && normalized !== "stack" && normalized !== "mascot") return
    var idx = findAiExtraIndex(aiTargetUid(target))
    if (idx < 0) return
    var prevMode = aiExtrasModel.get(idx).wMode
    aiExtrasModel.setProperty(idx, "wMode", normalized)
    if (prevMode !== normalized) {
      aiExtrasModel.setProperty(idx, "wCustomWidth", -1)
      aiExtrasModel.setProperty(idx, "wCustomHeight", -1)
    }
    menuOpen = false
    root._aiExtrasEpoch++
    Qt.callLater(function() { root.applyExtraAiPosition(idx) })
    saveState()
  }

  function setAiTargetWindowMode(target, mode) {
    if (!isAiExtraTarget(target)) {
      setAiWindowMode(mode)
      return
    }
    if (mode !== "session" && mode !== "weekly") return
    var idx = findAiExtraIndex(aiTargetUid(target))
    if (idx < 0) return
    aiExtrasModel.setProperty(idx, "wWindowMode", mode)
    menuOpen = false
    root._aiExtrasEpoch++
    saveState()
  }

  function setAiTargetDisplayMode(target, mode) {
    if (!isAiExtraTarget(target)) {
      setAiDisplayMode(mode)
      return
    }
    if (mode !== "used" && mode !== "left") return
    var idx = findAiExtraIndex(aiTargetUid(target))
    if (idx < 0) return
    aiExtrasModel.setProperty(idx, "wDisplayMode", mode)
    menuOpen = false
    root._aiExtrasEpoch++
    saveState()
  }

  function setAiTargetMascotTheme(target, theme) {
    if (!isAiExtraTarget(target)) {
      setAiMascotTheme(theme)
      return
    }
    if (theme !== "auto" && theme !== "ember" && theme !== "ultraviolet" && theme !== "emerald" && theme !== "obsidian") return
    var idx = findAiExtraIndex(aiTargetUid(target))
    if (idx < 0) return
    aiExtrasModel.setProperty(idx, "wMascotTheme", theme)
    menuOpen = false
    root._aiExtrasEpoch++
    saveState()
  }

  function setAiTargetMascotStyle(target, style) {
    if (!isAiExtraTarget(target)) {
      setAiMascotStyle(style)
      return
    }
    if (!style) return
    var idx = findAiExtraIndex(aiTargetUid(target))
    if (idx < 0) return
    aiExtrasModel.setProperty(idx, "wMascotStyle", String(style))
    root._aiExtrasEpoch++
    saveState()
  }

  function setAiTargetMascotReadout(target, readout) {
    if (!isAiExtraTarget(target)) {
      setAiMascotReadout(readout)
      return
    }
    if (readout !== "percent" && readout !== "timer") return
    var idx = findAiExtraIndex(aiTargetUid(target))
    if (idx < 0) return
    aiExtrasModel.setProperty(idx, "wMascotReadout", readout)
    root._aiExtrasEpoch++
    saveState()
  }

  function setAiTargetUseBrandColors(target, enabled) {
    if (!isAiExtraTarget(target)) {
      setAiUseBrandColors(enabled)
      return
    }
    var idx = findAiExtraIndex(aiTargetUid(target))
    if (idx < 0) return
    aiExtrasModel.setProperty(idx, "wUseBrandColors", !!enabled)
    root._aiExtrasEpoch++
    saveState()
  }

  function setAiTargetTool(target, toolId, switchToHero) {
    if (!toolId) return
    if (!isAiExtraTarget(target)) {
      setAiTool(toolId, switchToHero)
      return
    }
    var idx = findAiExtraIndex(aiTargetUid(target))
    if (idx < 0) return
    aiExtrasModel.setProperty(idx, "wTool", String(toolId))
    if (switchToHero === true && aiExtrasModel.get(idx).wMode === "stack") {
      aiExtrasModel.setProperty(idx, "wMode", "hero")
    }
    menuOpen = false
    root._aiExtrasEpoch++
    saveState()
  }

  function setAiExtraVisible(uid, visible) {
    var idx = findAiExtraIndex(uid)
    if (idx < 0) return
    aiExtrasModel.setProperty(idx, "wVisible", !!visible)
    root._aiExtrasEpoch++
    saveState()
  }

  function serializeAiExtras() {
    var out = []
    for (var i = 0; i < aiExtrasModel.count; i++) {
      var item = aiExtrasModel.get(i)
      var wObj = (i < aiExtraInstantiator.count) ? aiExtraInstantiator.objectAt(i) : null
      var scrName = (wObj && wObj.winState && wObj.winState.screen) ? wObj.winState.screen.name : String(item.wScreen || "")
      var px = wObj ? Math.round(wObj.x) : Math.round(item.wX)
      var py = wObj ? Math.round(wObj.y) : Math.round(item.wY)
      out.push({
        uid: String(item.uid || ("ai-" + (i + 1))),
        visible: !!item.wVisible,
        mode: String(item.wMode || "ring"),
        windowMode: String(item.wWindowMode || "session"),
        displayMode: String(item.wDisplayMode || "used"),
        mascotTheme: String(item.wMascotTheme || "auto"),
        mascotStyle: String(item.wMascotStyle || "auto"),
        mascotReadout: String(item.wMascotReadout || "percent"),
        useBrandColors: !!item.wUseBrandColors,
        tool: String(item.wTool || "antigravity"),
        scale: Number(item.wScale || 1.0),
        customWidth: Math.round(Number(item.wCustomWidth || -1)),
        customHeight: Math.round(Number(item.wCustomHeight || -1)),
        screen: scrName,
        x: px,
        y: py
      })
    }
    return out
  }

  function syncAiExtrasFromArray(arr) {
    if (!Array.isArray(arr)) return
    var normalized = []
    var seenUids = {}
    for (var i = 0; i < arr.length && normalized.length < root.maxAiExtras; i++) {
      var raw = arr[i]
      if (!raw || typeof raw !== "object") continue
      var uid = (typeof raw.uid === "string" && raw.uid.trim().length > 0)
        ? raw.uid.trim()
        : ("ai-" + (root._nextAiExtraSeq++))
      if (seenUids[uid]) continue
      seenUids[uid] = true
      var mMatch = uid.match(/^ai-(\d+)$/)
      if (mMatch && mMatch[1]) {
        root._nextAiExtraSeq = Math.max(root._nextAiExtraSeq, parseInt(mMatch[1], 10) + 1)
      }
      var mode = raw.mode === "overview" ? "stack" : String(raw.mode || "ring")
      if (mode !== "hero" && mode !== "ring" && mode !== "stack" && mode !== "mascot") mode = "ring"
      var winMode = (raw.windowMode === "weekly") ? "weekly" : "session"
      var dispMode = (raw.displayMode === "left") ? "left" : "used"
      var mTheme = String(raw.mascotTheme || "auto")
      if (mTheme !== "auto" && mTheme !== "ember" && mTheme !== "ultraviolet" && mTheme !== "emerald" && mTheme !== "obsidian") mTheme = "auto"
      var mStyle = (typeof raw.mascotStyle === "string" && raw.mascotStyle.length > 0) ? raw.mascotStyle : "auto"
      var mReadout = (raw.mascotReadout === "timer") ? "timer" : "percent"
      var sc = (typeof raw.scale === "number" && isFinite(raw.scale))
        ? Math.max(0.75, Math.min(1.75, raw.scale))
        : 1.0
      var cw = (typeof raw.customWidth === "number" && isFinite(raw.customWidth) && raw.customWidth > 0)
        ? Math.round(raw.customWidth) : -1
      var ch = (typeof raw.customHeight === "number" && isFinite(raw.customHeight) && raw.customHeight > 0)
        ? Math.round(raw.customHeight) : -1
      var px = (typeof raw.x === "number" && isFinite(raw.x)) ? Math.round(raw.x) : -1
      var py = (typeof raw.y === "number" && isFinite(raw.y)) ? Math.round(raw.y) : -1
      normalized.push({
        uid: uid,
        wVisible: raw.visible !== false,
        wMode: mode,
        wWindowMode: winMode,
        wDisplayMode: dispMode,
        wMascotTheme: mTheme,
        wMascotStyle: mStyle,
        wMascotReadout: mReadout,
        wUseBrandColors: !!raw.useBrandColors,
        wTool: (typeof raw.tool === "string" && raw.tool.length > 0) ? raw.tool : "antigravity",
        wScale: sc,
        wCustomWidth: cw,
        wCustomHeight: ch,
        wScreen: typeof raw.screen === "string" ? raw.screen : "",
        wX: px,
        wY: py
      })
    }

    // Remove entries no longer present
    for (var ri = aiExtrasModel.count - 1; ri >= 0; ri--) {
      if (!seenUids[aiExtrasModel.get(ri).uid]) {
        aiExtrasModel.remove(ri)
      }
    }

    // Update existing in place or append new
    for (var ni = 0; ni < normalized.length; ni++) {
      var rec = normalized[ni]
      var existingIdx = findAiExtraIndex(rec.uid)
      if (existingIdx >= 0) {
        var cur = aiExtrasModel.get(existingIdx)
        if (cur.wVisible !== rec.wVisible) aiExtrasModel.setProperty(existingIdx, "wVisible", rec.wVisible)
        if (cur.wMode !== rec.wMode) aiExtrasModel.setProperty(existingIdx, "wMode", rec.wMode)
        if (cur.wWindowMode !== rec.wWindowMode) aiExtrasModel.setProperty(existingIdx, "wWindowMode", rec.wWindowMode)
        if (cur.wDisplayMode !== rec.wDisplayMode) aiExtrasModel.setProperty(existingIdx, "wDisplayMode", rec.wDisplayMode)
        if (cur.wMascotTheme !== rec.wMascotTheme) aiExtrasModel.setProperty(existingIdx, "wMascotTheme", rec.wMascotTheme)
        if (cur.wMascotStyle !== rec.wMascotStyle) aiExtrasModel.setProperty(existingIdx, "wMascotStyle", rec.wMascotStyle)
        if (cur.wMascotReadout !== rec.wMascotReadout) aiExtrasModel.setProperty(existingIdx, "wMascotReadout", rec.wMascotReadout)
        if (cur.wUseBrandColors !== rec.wUseBrandColors) aiExtrasModel.setProperty(existingIdx, "wUseBrandColors", rec.wUseBrandColors)
        if (cur.wTool !== rec.wTool) aiExtrasModel.setProperty(existingIdx, "wTool", rec.wTool)
        if (Math.abs(cur.wScale - rec.wScale) > 0.001) aiExtrasModel.setProperty(existingIdx, "wScale", rec.wScale)
        if (cur.wCustomWidth !== rec.wCustomWidth) aiExtrasModel.setProperty(existingIdx, "wCustomWidth", rec.wCustomWidth)
        if (cur.wCustomHeight !== rec.wCustomHeight) aiExtrasModel.setProperty(existingIdx, "wCustomHeight", rec.wCustomHeight)
        if (cur.wScreen !== rec.wScreen) aiExtrasModel.setProperty(existingIdx, "wScreen", rec.wScreen)
        if (cur.wX !== rec.wX) aiExtrasModel.setProperty(existingIdx, "wX", rec.wX)
        if (cur.wY !== rec.wY) aiExtrasModel.setProperty(existingIdx, "wY", rec.wY)
      } else {
        aiExtrasModel.append(rec)
      }
    }
    root._aiExtrasEpoch++
  }

  function applyExtraAiPosition(idx) {
    if (idx < 0 || idx >= aiExtrasModel.count || idx >= aiExtraInstantiator.count) return
    var prim = primaryScreen()
    if (!prim) return
    var entry = aiExtrasModel.get(idx)
    var wObj = aiExtraInstantiator.objectAt(idx)
    if (!entry || !wObj || !wObj.winState) return
    var s = findScreenByName(entry.wScreen) || prim
    wObj.winState.screen = s
    var hasCustom = entry.wX >= 0 && entry.wY >= 0
    var fallback = defaultAiPos(s)
    var tx = hasCustom ? entry.wX : (fallback.x - (idx + 1) * 24)
    var ty = hasCustom ? entry.wY : (fallback.y + (idx + 1) * 24)
    wObj.x = clampLocal(tx, 4, Math.max(4, s.width - wObj.cardWidth - 4))
    wObj.y = clampLocal(ty, 4, Math.max(4, s.height - wObj.cardHeight - 4))
    root._aiExtrasEpoch++
  }

  function applyAllExtraAiPositions() {
    for (var i = 0; i < aiExtrasModel.count; i++) {
      applyExtraAiPosition(i)
    }
  }

  function _rectsOverlap(ax, ay, aw, ah, bx, by, bw, bh) {
    var pad = 4
    return ax < (bx + bw + pad) && (ax + aw + pad) > bx
      && ay < (by + bh + pad) && (ay + ah + pad) > by
  }

  function _isRectFreeOnScreen(screen, x, y, w, h) {
    if (!screen) return false
    if (x < 4 || y < 4 || x + w > screen.width - 4 || y + h > screen.height - 4) return false
    var others = _otherWidgetRects("", screen)
    for (var i = 0; i < others.length; i++) {
      var o = others[i]
      if (_rectsOverlap(x, y, w, h, o.x, o.y, o.w, o.h)) return false
    }
    return true
  }

  function duplicateAiWidget(sourceTarget) {
    if (aiExtrasModel.count >= root.maxAiExtras) return ""
    var prim = primaryScreen()
    if (!prim) return ""

    var srcKey = isAiTarget(sourceTarget) ? sourceTarget : "ai"
    var srcIsExtra = isAiExtraTarget(srcKey)
    var srcIdx = srcIsExtra ? findAiExtraIndex(aiTargetUid(srcKey)) : -1
    var srcWidget = srcIsExtra ? findAiExtraWidget(aiTargetUid(srcKey)) : aiWidget
    var srcScreen = (srcWidget && srcWidget.winState && srcWidget.winState.screen)
      ? srcWidget.winState.screen
      : (aiWindow.screen || prim)

    var srcMode = srcIsExtra && srcIdx >= 0 ? String(aiExtrasModel.get(srcIdx).wMode || "ring") : root.aiMode
    var srcWinMode = srcIsExtra && srcIdx >= 0 ? String(aiExtrasModel.get(srcIdx).wWindowMode || "session") : root.aiWindowMode
    var srcDispMode = srcIsExtra && srcIdx >= 0 ? String(aiExtrasModel.get(srcIdx).wDisplayMode || "used") : root.aiDisplayMode
    var srcBrand = srcIsExtra && srcIdx >= 0 ? !!aiExtrasModel.get(srcIdx).wUseBrandColors : root.aiUseBrandColors
    var srcScale = srcIsExtra && srcIdx >= 0 ? Number(aiExtrasModel.get(srcIdx).wScale || 1.0) : root.aiScale
    var srcCustomW = srcIsExtra && srcIdx >= 0 ? Math.round(Number(aiExtrasModel.get(srcIdx).wCustomWidth || -1)) : root.aiCustomWidth
    var srcCustomH = srcIsExtra && srcIdx >= 0 ? Math.round(Number(aiExtrasModel.get(srcIdx).wCustomHeight || -1)) : root.aiCustomHeight
    var srcTool = (srcWidget && srcWidget.activeAgent && srcWidget.activeAgent.id)
      ? String(srcWidget.activeAgent.id)
      : (srcIsExtra && srcIdx >= 0 ? String(aiExtrasModel.get(srcIdx).wTool || "antigravity") : root.aiTool)

    // Pick a different agent (or alternate window) so the duplicate immediately displays distinct usage.
    var usedTools = {}
    var usedPairs = {}
    if (root.aiVisible) {
      var pId = (aiWidget.activeAgent && aiWidget.activeAgent.id) ? String(aiWidget.activeAgent.id).toLowerCase() : String(root.aiTool || "").toLowerCase()
      if (pId) {
        usedTools[pId] = true
        usedPairs[pId + ":" + root.aiWindowMode] = true
      }
    }
    for (var ei = 0; ei < aiExtrasModel.count; ei++) {
      var ex = aiExtrasModel.get(ei)
      if (!ex.wVisible) continue
      var ew = (ei < aiExtraInstantiator.count) ? aiExtraInstantiator.objectAt(ei) : null
      var eId = (ew && ew.activeAgent && ew.activeAgent.id) ? String(ew.activeAgent.id).toLowerCase() : String(ex.wTool || "").toLowerCase()
      if (eId) {
        usedTools[eId] = true
        usedPairs[eId + ":" + ex.wWindowMode] = true
      }
    }

    var nextTool = srcTool
    var nextWinMode = srcWinMode
    var agents = root.aiAuthedAgents || []
    var picked = false
    for (var a1 = 0; a1 < agents.length; a1++) {
      var aid1 = String(agents[a1].id || "")
      if (aid1 && !usedTools[aid1.toLowerCase()]) {
        nextTool = aid1
        picked = true
        break
      }
    }
    if (!picked && agents.length > 0) {
      var altWin = srcWinMode === "weekly" ? "session" : "weekly"
      for (var a2 = 0; a2 < agents.length; a2++) {
        var aid2 = String(agents[a2].id || "")
        if (aid2 && !usedPairs[aid2.toLowerCase() + ":" + altWin]) {
          nextTool = aid2
          nextWinMode = altWin
          picked = true
          break
        }
      }
    }
    if (!picked && agents.length > 1) {
      var srcAgentIdx = 0
      for (var a3 = 0; a3 < agents.length; a3++) {
        if (String(agents[a3].id || "").toLowerCase() === srcTool.toLowerCase()) {
          srcAgentIdx = a3
          break
        }
      }
      nextTool = String(agents[(srcAgentIdx + 1) % agents.length].id || srcTool)
    }

    // Choose a clean non-overlapping adjacent position on the source screen.
    var newW = srcCustomW > 0 ? srcCustomW : Math.round(aiBaseWidthForMode(srcMode) * srcScale)
    var newH = srcCustomH > 0 ? srcCustomH : Math.round(aiBaseHeightForMode(srcMode) * srcScale)
    var srcX = srcWidget ? Math.round(srcWidget.x) : defaultAiPos(srcScreen).x
    var srcY = srcWidget ? Math.round(srcWidget.y) : defaultAiPos(srcScreen).y
    var srcW = srcWidget ? srcWidget.cardWidth : newW
    var srcH = srcWidget ? srcWidget.cardHeight : newH
    var gap = 16

    var candidates = [
      { x: srcX - newW - gap, y: srcY },
      { x: srcX, y: srcY + srcH + gap },
      { x: srcX + srcW + gap, y: srcY },
      { x: srcX, y: srcY - newH - gap },
      { x: srcX - newW - gap, y: srcY + srcH + gap },
      { x: srcX + srcW + gap, y: srcY + srcH + gap }
    ]
    var chosenX = clampLocal(srcX + 24, 4, Math.max(4, srcScreen.width - newW - 4))
    var chosenY = clampLocal(srcY + 24, 4, Math.max(4, srcScreen.height - newH - 4))
    for (var ci = 0; ci < candidates.length; ci++) {
      var cand = candidates[ci]
      if (_isRectFreeOnScreen(srcScreen, cand.x, cand.y, newW, newH)) {
        chosenX = Math.round(cand.x)
        chosenY = Math.round(cand.y)
        break
      }
    }

    var uid = "ai-" + (root._nextAiExtraSeq++)
    aiExtrasModel.append({
      uid: uid,
      wVisible: true,
      wMode: srcMode,
      wWindowMode: nextWinMode,
      wDisplayMode: srcDispMode,
      wMascotTheme: "auto",
      wMascotStyle: "auto",
      wMascotReadout: srcIsExtra && srcIdx >= 0 ? String(aiExtrasModel.get(srcIdx).wMascotReadout || "percent") : root.aiMascotReadout,
      wUseBrandColors: srcBrand,
      wTool: nextTool,
      wScale: srcScale,
      wCustomWidth: srcCustomW,
      wCustomHeight: srcCustomH,
      wScreen: srcScreen.name,
      wX: chosenX,
      wY: chosenY
    })
    root._aiExtrasEpoch++
    menuOpen = false
    saveState()
    return uid
  }

  function removeAiExtra(uid) {
    var idx = findAiExtraIndex(uid)
    if (idx < 0) return
    if (menuTarget === ("ai:" + uid)) menuOpen = false
    aiExtrasModel.remove(idx)
    root._aiExtrasEpoch++
    saveState()
  }

  function hasInteractiveAiExtraOnScreen(scr) {
    void(root._aiExtrasEpoch)
    if (!scr) return false
    for (var i = 0; i < aiExtraInstantiator.count; i++) {
      var w = aiExtraInstantiator.objectAt(i)
      if (w && w.winState && w.winState.screen === scr && (w.dragging || w.resizing)) return true
    }
    return false
  }

  function hasVisibleAiExtraOnScreen(scr) {
    void(root._aiExtrasEpoch)
    if (!root.stateLoaded || !root.aiStateLoaded || !scr) return false
    for (var i = 0; i < aiExtraInstantiator.count; i++) {
      var w = aiExtraInstantiator.objectAt(i)
      if (w && w.visible && w.winState && w.winState.screen === scr) return true
    }
    return false
  }

  function extraAiMaskItem(slotIndex, scr) {
    void(root._aiExtrasEpoch)
    if (!root.stateLoaded || !root.aiStateLoaded || !scr) return null
    if (slotIndex < 0 || slotIndex >= aiExtraInstantiator.count) return null
    var w = aiExtraInstantiator.objectAt(slotIndex)
    if (!w || !w.visible || !w.winState || w.winState.screen !== scr) return null
    return w
  }

  readonly property int clockCardWidth: clockWidget.cardWidth
  readonly property int clockCardHeight: clockWidget.cardHeight
  readonly property int calendarCardWidth: calendarWidget.cardWidth
  readonly property int calendarCardHeight: calendarWidget.cardHeight
  readonly property int githubCardWidth: githubWidget.cardWidth
  readonly property int githubCardHeight: githubWidget.cardHeight
  readonly property int weatherCardWidth: weatherWidget.cardWidth
  readonly property int weatherCardHeight: weatherWidget.cardHeight
  readonly property int musicCardWidth: musicWidget.cardWidth
  readonly property int musicCardHeight: musicWidget.cardHeight
  readonly property int obsidianCardWidth: obsidianWidget.cardWidth
  readonly property int obsidianCardHeight: obsidianWidget.cardHeight
  readonly property int aiCardWidth: aiWidget.cardWidth
  readonly property int aiCardHeight: aiWidget.cardHeight

  function placeWidgetAt(target, screenName, localX, localY) {
    var s = findScreenByName(screenName) || primaryScreen()
    if (!s) return
    if (target === "clock") {
      clockVisible = true
      clockWindow.screen = s
      clockWidget.x = clampLocal(localX, 8, Math.max(8, s.width - clockWidget.cardWidth - 8))
      clockWidget.y = clampLocal(localY, 8, Math.max(8, s.height - clockWidget.cardHeight - 8))
      clockPos = { screen: s.name, x: Math.round(clockWidget.x), y: Math.round(clockWidget.y) }
      saveState()
    } else if (target === "calendar") {
      calendarVisible = true
      calendarWindow.screen = s
      calendarWidget.x = clampLocal(localX, 8, Math.max(8, s.width - calendarWidget.cardWidth - 8))
      calendarWidget.y = clampLocal(localY, 8, Math.max(8, s.height - calendarWidget.cardHeight - 8))
      calendarPos = { screen: s.name, x: Math.round(calendarWidget.x), y: Math.round(calendarWidget.y) }
      saveState()
    } else if (target === "github") {
      githubVisible = true
      githubWindow.screen = s
      githubWidget.x = clampLocal(localX, 8, Math.max(8, s.width - githubWidget.cardWidth - 8))
      githubWidget.y = clampLocal(localY, 8, Math.max(8, s.height - githubWidget.cardHeight - 8))
      githubPos = { screen: s.name, x: Math.round(githubWidget.x), y: Math.round(githubWidget.y) }
      saveState()
    } else if (target === "weather") {
      weatherVisible = true
      weatherWindow.screen = s
      weatherWidget.x = clampLocal(localX, 8, Math.max(8, s.width - weatherWidget.cardWidth - 8))
      weatherWidget.y = clampLocal(localY, 8, Math.max(8, s.height - weatherWidget.cardHeight - 8))
      weatherPos = { screen: s.name, x: Math.round(weatherWidget.x), y: Math.round(weatherWidget.y) }
      saveState()
    } else if (target === "music") {
      musicVisible = true
      musicWindow.screen = s
      musicWidget.x = clampLocal(localX, 8, Math.max(8, s.width - musicWidget.cardWidth - 8))
      musicWidget.y = clampLocal(localY, 8, Math.max(8, s.height - musicWidget.cardHeight - 8))
      musicPos = { screen: s.name, x: Math.round(musicWidget.x), y: Math.round(musicWidget.y) }
      saveState()
    } else if (target === "obsidian") {
      obsidianVisible = true
      obsidianWindow.screen = s
      obsidianWidget.x = clampLocal(localX, 8, Math.max(8, s.width - obsidianWidget.cardWidth - 8))
      obsidianWidget.y = clampLocal(localY, 8, Math.max(8, s.height - obsidianWidget.cardHeight - 8))
      obsidianPos = { screen: s.name, x: Math.round(obsidianWidget.x), y: Math.round(obsidianWidget.y) }
      saveState()
    } else if (target === "ai") {
      aiVisible = true
      aiScreen = s.name
      aiWindow.screen = s
      aiWidget.x = clampLocal(localX, 4, Math.max(4, s.width - aiWidget.cardWidth - 4))
      aiWidget.y = clampLocal(localY, 4, Math.max(4, s.height - aiWidget.cardHeight - 4))
      aiX = Math.round(aiWidget.x)
      aiY = Math.round(aiWidget.y)
      saveState()
      saveAiState()
    }
  }

  function resetToPrimary() {
    var prim = primaryScreen()
    if (!prim) return
    clockPos = defaultClockPos(prim)
    calendarPos = defaultCalendarPos(prim)
    githubPos = defaultGithubPos(prim)
    weatherPos = defaultWeatherPos(prim)
    musicPos = defaultMusicPos(prim)
    obsidianPos = defaultObsidianPos(prim)
    aiScreen = prim.name
    for (var pi = 0; pi < aiExtrasModel.count; pi++) {
      aiExtrasModel.setProperty(pi, "wScreen", prim.name)
    }
    applyPositionsFromState()
    menuOpen = false
    saveState()
  }

  function resetAllToDefaults() {
    clockStyle = "digital"
    clockScale = 1.0
    clockCustomWidth = -1
    clockCustomHeight = -1
    clockVisible = true
    calendarStyle = "extended"
    calendarScale = 1.0
    calendarCustomWidth = -1
    calendarCustomHeight = -1
    calendarVisible = true
    githubStyle = "compact"
    githubScale = 1.0
    githubCustomWidth = -1
    githubCustomHeight = -1
    githubVisible = true
    githubColorMode = "green"
    weatherStyle = "compact"
    weatherScale = 1.0
    weatherCustomWidth = -1
    weatherCustomHeight = -1
    weatherVisible = true
    weatherUnit = "c"
    musicStyle = "artwork"
    musicLinkedApp = "spotify"
    musicScale = 1.0
    musicCustomWidth = -1
    musicCustomHeight = -1
    musicVisible = true
    obsidianStyle = "compact"
    obsidianColorMode = "amber"
    obsidianScale = 1.0
    obsidianCustomWidth = -1
    obsidianCustomHeight = -1
    obsidianVisible = true
    obsidianVaultPath = ""
    obsidianPinnedNote = "Inbox.md"
    obsidianCaptureTarget = "Inbox.md"
    githubUsername = ""
    widgetRadius = 24
    uniformScale = 1.0
    snapAlign = true
    widgetsLocked = false
    glassTheme = "auto"
    aiVisible = true
    aiMode = "hero"
    aiCorner = "topRight"
    aiUseBrandColors = false
    aiX = -1
    aiY = -1
    aiScale = 1.0
    aiCustomWidth = -1
    aiCustomHeight = -1
    aiScreen = ""
    aiTool = "antigravity"
    aiWindowMode = "session"
    aiDisplayMode = "used"
    aiExtrasModel.clear()
    root._aiExtrasEpoch++
    saveAiState()
    resetToPrimary()
    refreshGithub()
  }

  function openControlPanel() {
    menuOpen = false
    if (root.shell && typeof root.shell.summon === "function") {
      root.shell.summon("doji.desktop-widgets")
    }
  }

  function openMenu(targetName, win, widget, localX, localY) {
    menuTarget = targetName
    menuScreen = win.screen
    var mw = 204
    var mh = 442
    menuX = clampLocal(widget.x + localX, 8, Math.max(8, win.screen.width - mw - 8))
    menuY = clampLocal(widget.y + localY, 8, Math.max(8, win.screen.height - mh - 8))
    menuOpen = true
  }

  function clearSnapGuides() {
    if (activeSnapGuides.hasX || activeSnapGuides.hasY || activeSnapGuides.screen !== null) {
      activeSnapGuides = { screen: null, hasX: false, guideX: 0, hasY: false, guideY: 0 }
    }
  }

  function _otherWidgetRects(excludeTarget, screen) {
    var out = []
    if (!screen) return out
    if (excludeTarget !== "clock" && clockVisible && clockWindow.screen === screen) {
      out.push({ x: clockWidget.x, y: clockWidget.y, w: clockWidget.cardWidth, h: clockWidget.cardHeight })
    }
    if (excludeTarget !== "calendar" && calendarVisible && calendarWindow.screen === screen) {
      out.push({ x: calendarWidget.x, y: calendarWidget.y, w: calendarWidget.cardWidth, h: calendarWidget.cardHeight })
    }
    if (excludeTarget !== "github" && githubVisible && githubWindow.screen === screen) {
      out.push({ x: githubWidget.x, y: githubWidget.y, w: githubWidget.cardWidth, h: githubWidget.cardHeight })
    }
    if (excludeTarget !== "weather" && weatherVisible && weatherWindow.screen === screen) {
      out.push({ x: weatherWidget.x, y: weatherWidget.y, w: weatherWidget.cardWidth, h: weatherWidget.cardHeight })
    }
    if (excludeTarget !== "music" && musicVisible && musicWindow.screen === screen) {
      out.push({ x: musicWidget.x, y: musicWidget.y, w: musicWidget.cardWidth, h: musicWidget.cardHeight })
    }
    if (excludeTarget !== "obsidian" && obsidianVisible && obsidianWindow.screen === screen) {
      out.push({ x: obsidianWidget.x, y: obsidianWidget.y, w: obsidianWidget.cardWidth, h: obsidianWidget.cardHeight })
    }
    if (excludeTarget !== "ai" && aiVisible && aiWindow.screen === screen) {
      out.push({ x: aiWidget.x, y: aiWidget.y, w: aiWidget.cardWidth, h: aiWidget.cardHeight })
    }
    for (var ei = 0; ei < aiExtraInstantiator.count; ei++) {
      var ew = aiExtraInstantiator.objectAt(ei)
      if (!ew || !ew.visible || !ew.winState || ew.winState.screen !== screen) continue
      if (excludeTarget === ew.targetKey) continue
      out.push({ x: ew.x, y: ew.y, w: ew.cardWidth, h: ew.cardHeight })
    }
    return out
  }

  function computeSnapPosition(target, screen, rawX, rawY, w, h) {
    if (!snapAlign || !screen) {
      clearSnapGuides()
      return { x: rawX, y: rawY }
    }
    var threshold = 12
    var gap = 16
    var xCandidates = [
      { pos: 16, guide: 16 },
      { pos: 28, guide: 28 },
      { pos: screen.width - w - 16, guide: screen.width - 16 },
      { pos: screen.width - w - 28, guide: screen.width - 28 },
      { pos: (screen.width - w) / 2, guide: screen.width / 2 }
    ]
    var yCandidates = [
      { pos: 68, guide: 68 },
      { pos: 16, guide: 16 },
      { pos: screen.height - h - 16, guide: screen.height - 16 },
      { pos: screen.height - h - 28, guide: screen.height - 28 },
      { pos: (screen.height - h) / 2, guide: screen.height / 2 }
    ]

    var others = _otherWidgetRects(target, screen)
    for (var i = 0; i < others.length; i++) {
      var o = others[i]
      xCandidates.push({ pos: o.x, guide: o.x })
      xCandidates.push({ pos: o.x + o.w - w, guide: o.x + o.w })
      xCandidates.push({ pos: o.x + (o.w - w) / 2, guide: o.x + o.w / 2 })
      xCandidates.push({ pos: o.x + o.w + gap, guide: o.x + o.w + gap / 2 })
      xCandidates.push({ pos: o.x - w - gap, guide: o.x - gap / 2 })

      yCandidates.push({ pos: o.y, guide: o.y })
      yCandidates.push({ pos: o.y + o.h - h, guide: o.y + o.h })
      yCandidates.push({ pos: o.y + (o.h - h) / 2, guide: o.y + o.h / 2 })
      yCandidates.push({ pos: o.y + o.h + gap, guide: o.y + o.h + gap / 2 })
      yCandidates.push({ pos: o.y - h - gap, guide: o.y - gap / 2 })
    }

    var bestX = rawX
    var bestDistX = threshold + 1
    var hasGuideX = false
    var guideX = 0
    for (var xi = 0; xi < xCandidates.length; xi++) {
      var dx = Math.abs(rawX - xCandidates[xi].pos)
      if (dx < bestDistX) {
        bestDistX = dx
        bestX = xCandidates[xi].pos
        hasGuideX = true
        guideX = Math.round(xCandidates[xi].guide)
      }
    }

    var bestY = rawY
    var bestDistY = threshold + 1
    var hasGuideY = false
    var guideY = 0
    for (var yi = 0; yi < yCandidates.length; yi++) {
      var dy = Math.abs(rawY - yCandidates[yi].pos)
      if (dy < bestDistY) {
        bestDistY = dy
        bestY = yCandidates[yi].pos
        hasGuideY = true
        guideY = Math.round(yCandidates[yi].guide)
      }
    }

    activeSnapGuides = {
      screen: (hasGuideX || hasGuideY) ? screen : null,
      hasX: hasGuideX,
      guideX: guideX,
      hasY: hasGuideY,
      guideY: guideY
    }
    return { x: bestX, y: bestY }
  }

  function handleDragMove(win, widget, grabOffsetX, grabOffsetY, sceneX, sceneY, targetName) {
    var curScreen = win.screen || primaryScreen()
    if (!curScreen) return

    var curGeo = monitorGeometry(curScreen)
    var nextX = sceneX - grabOffsetX
    var nextY = sceneY - grabOffsetY
    var targetGlobalX = curGeo.x + nextX
    var targetGlobalY = curGeo.y + nextY

    var centerX = targetGlobalX + widget.cardWidth / 2
    var centerY = targetGlobalY + widget.cardHeight / 2
    var targetScreen = screenAtGlobalPoint(centerX, centerY) || curScreen
    var targetGeo = monitorGeometry(targetScreen)

    if (targetScreen !== curScreen) {
      win.screen = targetScreen
      nextX = targetGlobalX - targetGeo.x
      nextY = targetGlobalY - targetGeo.y
    }

    var snapped = computeSnapPosition(targetName || "", targetScreen, nextX, nextY, widget.cardWidth, widget.cardHeight)
    widget.x = clampLocal(snapped.x, 4, Math.max(4, targetScreen.width - widget.cardWidth - 4))
    widget.y = clampLocal(snapped.y, 4, Math.max(4, targetScreen.height - widget.cardHeight - 4))
  }

  FileView {
    id: stateFile
    path: root.statePath
    watchChanges: true
    printErrors: false
    onFileChanged: {
      if (!root._stateSaving) reload()
      watchChanges = false
      watchChanges = true
    }
    onLoaded: root.loadState(text())
    onLoadFailed: root.loadState("")
  }

  FileView {
    id: aiWidgetStateFile
    path: root.aiWidgetStatePath
    watchChanges: true
    printErrors: false
    onFileChanged: {
      if (!root._aiSaving) reload()
      watchChanges = false
      watchChanges = true
    }
    onLoaded: root.loadAiState(text())
    onLoadFailed: root.loadAiState("")
  }

  FileView {
    id: githubCacheFile
    path: root.githubCachePath
    printErrors: false
    onLoaded: root.parseGithubData(text())
  }

  Process {
    id: githubFetchProc
    property string stdoutBuf: ""
    stdout: SplitParser {
      splitMarker: ""
      onRead: data => { githubFetchProc.stdoutBuf += data }
    }
    onExited: function(exitCode) {
      root.githubLoading = false
      if (exitCode === 0 && root.parseGithubData(githubFetchProc.stdoutBuf)) {
        githubCacheFile.setText(githubFetchProc.stdoutBuf)
      } else if (root.githubWeeks.length === 0) {
        root.githubError = "gh fetch failed"
      }
      githubFetchProc.stdoutBuf = ""
    }
  }

  Timer {
    interval: 15 * 60 * 1000
    running: root.backgroundRefreshReady && root.githubVisible
    repeat: true
    triggeredOnStart: true
    onTriggered: root.refreshGithub()
  }

  FileView {
    id: weatherCacheFile
    path: root.weatherCachePath
    printErrors: false
    onLoaded: root.parseWeatherCache(text())
  }

  Process {
    id: weatherGeoProc
    property string mode: "ip" // "ip" | "geocode"
    property string stdoutBuf: ""
    stdout: SplitParser {
      splitMarker: ""
      onRead: data => { weatherGeoProc.stdoutBuf += data }
    }
    onExited: function(exitCode) {
      var response = weatherGeoProc.stdoutBuf
      weatherGeoProc.stdoutBuf = ""
      if (exitCode !== 0) {
        root.weatherLoading = false
        if (!root.weatherHasData) root.weatherError = "location failed"
        return
      }
      try {
        var parsed = JSON.parse(response)
        if (weatherGeoProc.mode === "geocode") {
          var first = parsed && Array.isArray(parsed.results) && parsed.results.length > 0 ? parsed.results[0] : null
          if (!first || typeof first.latitude !== "number" || typeof first.longitude !== "number") {
            root.weatherLoading = false
            if (!root.weatherHasData) root.weatherError = "city not found"
            return
          }
          root.weatherLat = first.latitude
          root.weatherLon = first.longitude
          root.weatherResolvedCity = String(first.name || root.weatherLocation).slice(0, 40)
          root._fetchWeatherForecast(root.weatherLat, root.weatherLon, root.weatherResolvedCity)
        } else {
          if (!parsed || parsed.success === false || typeof parsed.latitude !== "number" || typeof parsed.longitude !== "number") {
            root.weatherLoading = false
            if (!root.weatherHasData) root.weatherError = "ip locate failed"
            return
          }
          root.weatherLat = parsed.latitude
          root.weatherLon = parsed.longitude
          root.weatherResolvedCity = String(parsed.city || "Local").slice(0, 40)
          root._fetchWeatherForecast(root.weatherLat, root.weatherLon, root.weatherResolvedCity)
        }
      } catch (e) {
        root.weatherLoading = false
        if (!root.weatherHasData) root.weatherError = "location parse error"
      }
    }
  }

  Process {
    id: weatherForecastProc
    property string targetCity: ""
    property string stdoutBuf: ""
    stdout: SplitParser {
      splitMarker: ""
      onRead: data => { weatherForecastProc.stdoutBuf += data }
    }
    onExited: function(exitCode) {
      var response = weatherForecastProc.stdoutBuf
      weatherForecastProc.stdoutBuf = ""
      root.weatherLoading = false
      if (exitCode !== 0) {
        if (!root.weatherHasData) root.weatherError = "weather fetch failed"
        return
      }
      var snap = root.parseWeatherForecast(response, weatherForecastProc.targetCity)
      if (snap && root._applyWeatherSnapshot(snap)) {
        weatherCacheFile.setText(JSON.stringify(snap, null, 2) + "\n")
      } else if (!root.weatherHasData) {
        root.weatherError = "weather parse error"
      }
    }
  }

  Timer {
    interval: 15 * 60 * 1000
    running: root.backgroundRefreshReady && root.weatherVisible
    repeat: true
    triggeredOnStart: true
    onTriggered: root.refreshWeather()
  }

  // Follow Rise bar's ArcDock glass tint/opacity when in "auto" mode.
  FileView {
    id: arcDockConfigFile
    path: root.home + "/.config/omarchy/arc-dock.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try {
        var settings = JSON.parse(text()).settings || {}
        root.dockGlassTheme = settings.dockTheme === "dark" ? "dark" : "light"
        root.dockGlassEnabled = settings.glass === true
        var opacity = Number(settings.glassOpacity)
        root.dockGlassOpacity = isFinite(opacity) ? Math.max(0.15, Math.min(0.5, opacity / 100)) : 0.25
      } catch (e) {
        root.dockGlassTheme = "light"
        root.dockGlassEnabled = false
        root.dockGlassOpacity = 0.25
      }
    }
  }

  function applyRiseWidgetsLine(raw, isV2) {
    var trimmed = String(raw || "").trim()
    if (!trimmed) return false
    var parts = trimmed.split(" ")
    var wsField = -1
    if (parts.length >= 5) {
      wsField = (parts[4] === "5" || parts[4] === "active" || parts[4] === "10") ? 4 : 5
    }
    if (wsField < 0) return false
    if (isV2) {
      root._hasRiseV2Cache = true
      root.riseFrost = false
      root.riseLiquidGlass = (parts.length > wsField + 45) && (parts[wsField + 45] === "1")
      root.riseDarkMode = (parts.length > wsField + 48) && (parts[wsField + 48] === "1")
      root.risePitchBlack = (parts.length > wsField + 50) && (parts[wsField + 50] === "1")
      return true
    }
    if (root._hasRiseV2Cache) return false
    root.riseFrost = (parts.length > wsField + 17) && (parts[wsField + 17] === "1")
    root.riseLiquidGlass = (parts.length > wsField + 33) && (parts[wsField + 33] === "1")
    root.riseDarkMode = (parts.length > wsField + 38) && (parts[wsField + 38] === "1")
    root.risePitchBlack = false
    return true
  }

  // Follow Rise bar V2 / Notch V3 style toggles from ~/.cache/quickshell_widgets_v2.
  FileView {
    id: riseWidgetsV2File
    path: root.home + "/.cache/quickshell_widgets_v2"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.applyRiseWidgetsLine(text(), true)
    onLoadFailed: root._hasRiseV2Cache = false
  }

  // Legacy fallback: Follow Rise bar V1 toggles from ~/.cache/quickshell_widgets.
  FileView {
    id: riseWidgetsFile
    path: root.home + "/.cache/quickshell_widgets"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.applyRiseWidgetsLine(text(), false)
  }

  Connections {
    target: Quickshell
    function onScreensChanged() {
      if (root.stateLoaded) root.applyPositionsFromState()
    }
  }

  function enableBackgroundRefresh() {
    root.backgroundRefreshReady = true
  }

  // All cards may be hidden, or the shell may have no renderable output yet.
  Timer {
    interval: 750
    running: root.stateLoaded && !root.backgroundRefreshReady
    onTriggered: root.enableBackgroundRefresh()
  }

  // Consolidated per-screen desktop widget layer-shell canvas:
  // Replaces 8 separate full-screen PanelWindows (7 widgets + snapGuideWindow)
  // with a single shared PanelWindow per screen that has at least one visible widget.
  property int _canvasEpoch: 0

  Item {
    id: fallbackHiddenCanvas
    visible: false
    width: 0
    height: 0
  }

  function canvasForScreen(scr) {
    void(root._canvasEpoch)
    if (!scr) return fallbackHiddenCanvas
    var list = screenCanvases.instances || []
    for (var i = 0; i < list.length; i++) {
      if (list[i] && list[i].screen === scr) return list[i].canvasRoot
    }
    return fallbackHiddenCanvas
  }

  Variants {
    id: screenCanvases
    model: Quickshell.screens

    PanelWindow {
      id: screenCanvas
      required property var modelData
      screen: modelData
      color: "transparent"

      property alias canvasRoot: screenCanvasRoot

      readonly property bool anyInteractiveFullMask:
        (clockWindow.screen === screenCanvas.screen && (clockWidget.dragging || clockWidget.resizing))
        || (calendarWindow.screen === screenCanvas.screen && (calendarWidget.dragging || calendarWidget.resizing))
        || (githubWindow.screen === screenCanvas.screen && (githubWidget.dragging || githubWidget.resizing))
        || (weatherWindow.screen === screenCanvas.screen && (weatherWidget.dragging || weatherWidget.resizing))
        || (musicWindow.screen === screenCanvas.screen && (musicWidget.dragging || musicWidget.resizing))
        || (aiWindow.screen === screenCanvas.screen && (aiWidget.dragging || aiWidget.resizing))
        || root.hasInteractiveAiExtraOnScreen(screenCanvas.screen)
        || (obsidianWindow.screen === screenCanvas.screen && (obsidianWidget.dragging || obsidianWidget.resizing))

      readonly property bool hasVisibleWidget:
        root.stateLoaded && (
          (root.clockVisible && clockWindow.screen === screenCanvas.screen)
          || (root.calendarVisible && calendarWindow.screen === screenCanvas.screen)
          || (root.githubVisible && githubWindow.screen === screenCanvas.screen)
          || (root.weatherVisible && weatherWindow.screen === screenCanvas.screen)
          || (root.musicVisible && musicWindow.screen === screenCanvas.screen)
          || (root.aiStateLoaded && root.aiVisible && aiWindow.screen === screenCanvas.screen)
          || root.hasVisibleAiExtraOnScreen(screenCanvas.screen)
          || (root.obsidianVisible && obsidianWindow.screen === screenCanvas.screen)
        )

      visible: hasVisibleWidget

      WlrLayershell.namespace: "omarchy-desktop-widgets"
      WlrLayershell.layer: WlrLayer.Bottom
      WlrLayershell.keyboardFocus: (root.obsidianVisible && obsidianWindow.screen === screenCanvas.screen && obsidianWidget.inputActive)
        ? WlrKeyboardFocus.OnDemand
        : WlrKeyboardFocus.None
      exclusionMode: ExclusionMode.Ignore

      anchors {
        top: true
        bottom: true
        left: true
        right: true
      }

      mask: Region {
        item: screenCanvas.anyInteractiveFullMask ? screenCanvasRoot : null
        Region { item: (root.clockVisible && clockWindow.screen === screenCanvas.screen) ? clockWidget : null }
        Region { item: (root.calendarVisible && calendarWindow.screen === screenCanvas.screen) ? calendarWidget : null }
        Region { item: (root.githubVisible && githubWindow.screen === screenCanvas.screen) ? githubWidget : null }
        Region { item: (root.weatherVisible && weatherWindow.screen === screenCanvas.screen) ? weatherWidget : null }
        Region { item: (root.musicVisible && musicWindow.screen === screenCanvas.screen) ? musicWidget : null }
        Region { item: (root.aiStateLoaded && root.aiVisible && aiWindow.screen === screenCanvas.screen) ? aiWidget : null }
        Region { item: root.extraAiMaskItem(0, screenCanvas.screen) }
        Region { item: root.extraAiMaskItem(1, screenCanvas.screen) }
        Region { item: root.extraAiMaskItem(2, screenCanvas.screen) }
        Region { item: root.extraAiMaskItem(3, screenCanvas.screen) }
        Region { item: root.extraAiMaskItem(4, screenCanvas.screen) }
        Region { item: root.extraAiMaskItem(5, screenCanvas.screen) }
        Region { item: root.extraAiMaskItem(6, screenCanvas.screen) }
        Region { item: root.extraAiMaskItem(7, screenCanvas.screen) }
        Region { item: root.extraAiMaskItem(8, screenCanvas.screen) }
        Region { item: root.extraAiMaskItem(9, screenCanvas.screen) }
        Region { item: root.extraAiMaskItem(10, screenCanvas.screen) }
        Region { item: root.extraAiMaskItem(11, screenCanvas.screen) }
        Region { item: (root.obsidianVisible && obsidianWindow.screen === screenCanvas.screen) ? obsidianWidget : null }
      }

      Component.onCompleted: root._canvasEpoch++
      Component.onDestruction: root._canvasEpoch++

      Item {
        id: screenCanvasRoot
        anchors.fill: parent

        FrameAnimation {
          running: screenCanvas.hasVisibleWidget && !root.backgroundRefreshReady
          onTriggered: Qt.callLater(root.enableBackgroundRefresh)
        }

        // Alignment snap guides during drag (rendered in-canvas instead of a separate PanelWindow)
        Rectangle {
          z: 100
          visible: root.activeSnapGuides.screen === screenCanvas.screen && root.activeSnapGuides.hasX
          x: root.activeSnapGuides.guideX
          y: 0
          width: 1
          height: parent.height
          color: Qt.rgba(root.barAccentColor.r, root.barAccentColor.g, root.barAccentColor.b, 0.72)
        }

        Rectangle {
          z: 100
          visible: root.activeSnapGuides.screen === screenCanvas.screen && root.activeSnapGuides.hasY
          x: 0
          y: root.activeSnapGuides.guideY
          width: parent.width
          height: 1
          color: Qt.rgba(root.barAccentColor.r, root.barAccentColor.g, root.barAccentColor.b, 0.72)
        }
      }
    }
  }

  // Lightweight state holders preserving exact window.screen / grabOffset API for each widget
  QtObject {
    id: clockWindow
    property var screen: null
    property real grabOffsetX: 0
    property real grabOffsetY: 0
  }

  ClockWidget {
    accentColor: riseAppearance.available ? root.barAccentColor : inkColor
    id: clockWidget
    parent: root.canvasForScreen(clockWindow.screen)
    visible: root.stateLoaded && root.clockVisible && clockWindow.screen !== null
    baseRadius: root.widgetRadius
    clockStyle: root.clockStyle
    scaleFactor: root.clockScale
    customWidth: root.clockCustomWidth
    customHeight: root.clockCustomHeight
    locked: root.widgetsLocked
    surfaceColor: root.widgetSurfaceColor
    dragSurfaceColor: root.widgetDragSurfaceColor
    outerBorderColor: root.widgetOuterBorderColor
    innerRimColor: root.widgetInnerRimColor
    sheenTopColor: root.widgetSheenTopColor
    sheenMidColor: root.widgetSheenMidColor
    sheenBottomColor: root.widgetSheenBottomColor
    showGlassEffects: root.useLiquidGlass
    useBrandColors: root.isBrandTheme
    inkColor: root.widgetInkColor
    mutedColor: root.widgetMutedColor
    dialFaceColor: root.widgetDialFaceColor
    dialRingColor: root.widgetDialRingColor
    pillBgColor: root.widgetPillBgColor
    pillBorderColor: root.widgetPillBorderColor
    onStyleCycleRequested: root.cycleClockStyle()
    onScaleUpdated: function(nextScale) {
      root.clockScale = nextScale
      root.clockCustomWidth = -1
      root.clockCustomHeight = -1
      root.clampWidgetWindow(clockWindow, clockWidget)
    }
    onScaleCommitted: root.saveState()
    onSizeUpdated: function(nextW, nextH) {
      root.setWidgetSize("clock", nextW, nextH, false)
    }
    onSizeCommitted: root.saveState()
    onSizeResetRequested: root.resetWidgetSize("clock")
    onRightClicked: function(lx, ly) { root.openMenu("clock", clockWindow, clockWidget, lx, ly) }
    onDragStarted: function(sx, sy) {
      clockWindow.grabOffsetX = sx - clockWidget.x
      clockWindow.grabOffsetY = sy - clockWidget.y
    }
    onDragMoved: function(sx, sy) {
      root.handleDragMove(clockWindow, clockWidget, clockWindow.grabOffsetX, clockWindow.grabOffsetY, sx, sy, "clock")
    }
    onDragEnded: {
      root.clearSnapGuides()
      root.saveState()
    }
  }

  QtObject {
    id: calendarWindow
    property var screen: null
    property real grabOffsetX: 0
    property real grabOffsetY: 0
  }

  CalendarWidget {
    id: calendarWidget
    parent: root.canvasForScreen(calendarWindow.screen)
    visible: root.stateLoaded && root.calendarVisible && calendarWindow.screen !== null
    baseRadius: root.widgetRadius
    calendarStyle: root.calendarStyle
    scaleFactor: root.calendarScale
    customWidth: root.calendarCustomWidth
    customHeight: root.calendarCustomHeight
    locked: root.widgetsLocked
    surfaceColor: root.widgetSurfaceColor
    dragSurfaceColor: root.widgetDragSurfaceColor
    outerBorderColor: root.widgetOuterBorderColor
    innerRimColor: root.widgetInnerRimColor
    sheenTopColor: root.widgetSheenTopColor
    sheenMidColor: root.widgetSheenMidColor
    sheenBottomColor: root.widgetSheenBottomColor
    showGlassEffects: root.useLiquidGlass
    useBrandColors: root.isBrandTheme
    inkColor: root.widgetInkColor
    mutedColor: root.widgetMutedColor
    subtleColor: root.widgetSubtleColor
    dividerColor: root.widgetDividerColor
    todayBgColor: root.widgetTodayBgColor
    todayFgColor: root.widgetTodayFgColor
    pillBgColor: root.widgetPillBgColor
    pillBorderColor: root.widgetPillBorderColor
    hoverBgColor: root.widgetHoverBgColor
    onStyleCycleRequested: root.cycleCalendarStyle()
    onScaleUpdated: function(nextScale) {
      root.calendarScale = nextScale
      root.calendarCustomWidth = -1
      root.calendarCustomHeight = -1
      root.clampWidgetWindow(calendarWindow, calendarWidget)
    }
    onScaleCommitted: root.saveState()
    onSizeUpdated: function(nextW, nextH) {
      root.setWidgetSize("calendar", nextW, nextH, false)
    }
    onSizeCommitted: root.saveState()
    onSizeResetRequested: root.resetWidgetSize("calendar")
    onRightClicked: function(lx, ly) { root.openMenu("calendar", calendarWindow, calendarWidget, lx, ly) }
    onDragStarted: function(sx, sy) {
      calendarWindow.grabOffsetX = sx - calendarWidget.x
      calendarWindow.grabOffsetY = sy - calendarWidget.y
    }
    onDragMoved: function(sx, sy) {
      root.handleDragMove(calendarWindow, calendarWidget, calendarWindow.grabOffsetX, calendarWindow.grabOffsetY, sx, sy, "calendar")
    }
    onDragEnded: {
      root.clearSnapGuides()
      root.saveState()
    }
  }

  QtObject {
    id: githubWindow
    property var screen: null
    property real grabOffsetX: 0
    property real grabOffsetY: 0
  }

  GithubWidget {
    id: githubWidget
    parent: root.canvasForScreen(githubWindow.screen)
    visible: root.stateLoaded && root.githubVisible && githubWindow.screen !== null
    baseRadius: root.widgetRadius
    githubStyle: root.githubStyle
    scaleFactor: root.githubScale
    customWidth: root.githubCustomWidth
    customHeight: root.githubCustomHeight
    locked: root.widgetsLocked
    colorMode: root.githubColorMode
    useBrandColors: root.isBrandTheme
    accentColor: root.barAccentColor
    surfaceColor: root.widgetSurfaceColor
    dragSurfaceColor: root.widgetDragSurfaceColor
    outerBorderColor: root.widgetOuterBorderColor
    innerRimColor: root.widgetInnerRimColor
    sheenTopColor: root.widgetSheenTopColor
    sheenMidColor: root.widgetSheenMidColor
    sheenBottomColor: root.widgetSheenBottomColor
    showGlassEffects: root.useLiquidGlass
    inkColor: root.widgetInkColor
    mutedColor: root.widgetMutedColor
    subtleColor: root.widgetSubtleColor
    dividerColor: root.widgetDividerColor
    pillBgColor: root.widgetPillBgColor
    pillBorderColor: root.widgetPillBorderColor
    username: root.githubLoadedLogin
    totalContributions: root.githubTotal
    todayContributions: root.githubToday
    currentStreak: root.githubCurrentStreak
    longestStreak: root.githubLongestStreak
    commitsCount: root.githubCommits
    reviewsCount: root.githubReviews
    issuesCount: root.githubIssues
    prsCount: root.githubPRs
    weeks: root.githubWeeks
    loading: root.githubLoading
    errorText: root.githubError
    onStyleCycleRequested: root.cycleGithubStyle()
    onRefreshRequested: root.refreshGithub()
    onScaleUpdated: function(nextScale) {
      root.githubScale = nextScale
      root.githubCustomWidth = -1
      root.githubCustomHeight = -1
      root.clampWidgetWindow(githubWindow, githubWidget)
    }
    onScaleCommitted: root.saveState()
    onSizeUpdated: function(nextW, nextH) {
      root.setWidgetSize("github", nextW, nextH, false)
    }
    onSizeCommitted: root.saveState()
    onSizeResetRequested: root.resetWidgetSize("github")
    onRightClicked: function(lx, ly) { root.openMenu("github", githubWindow, githubWidget, lx, ly) }
    onDragStarted: function(sx, sy) {
      githubWindow.grabOffsetX = sx - githubWidget.x
      githubWindow.grabOffsetY = sy - githubWidget.y
    }
    onDragMoved: function(sx, sy) {
      root.handleDragMove(githubWindow, githubWidget, githubWindow.grabOffsetX, githubWindow.grabOffsetY, sx, sy, "github")
    }
    onDragEnded: {
      root.clearSnapGuides()
      root.saveState()
    }
  }

  QtObject {
    id: weatherWindow
    property var screen: null
    property real grabOffsetX: 0
    property real grabOffsetY: 0
  }

  WeatherWidget {
    id: weatherWidget
    parent: root.canvasForScreen(weatherWindow.screen)
    visible: root.stateLoaded && root.weatherVisible && weatherWindow.screen !== null
    baseRadius: root.widgetRadius
    weatherStyle: root.weatherStyle
    scaleFactor: root.weatherScale
    customWidth: root.weatherCustomWidth
    customHeight: root.weatherCustomHeight
    locked: root.widgetsLocked
    unit: root.weatherUnit
    useBrandColors: root.isBrandTheme
    accentColor: root.followsBarAccent ? root.barAccentColor : "#60A5FA"
    surfaceColor: root.widgetSurfaceColor
    dragSurfaceColor: root.widgetDragSurfaceColor
    outerBorderColor: root.widgetOuterBorderColor
    innerRimColor: root.widgetInnerRimColor
    sheenTopColor: root.widgetSheenTopColor
    sheenMidColor: root.widgetSheenMidColor
    sheenBottomColor: root.widgetSheenBottomColor
    showGlassEffects: root.useLiquidGlass
    inkColor: root.widgetInkColor
    mutedColor: root.widgetMutedColor
    subtleColor: root.widgetSubtleColor
    dividerColor: root.widgetDividerColor
    pillBgColor: root.widgetPillBgColor
    pillBorderColor: root.widgetPillBorderColor
    city: root.weatherCity
    tempC: root.weatherTempC
    feelsLikeC: root.weatherFeelsLikeC
    weatherCode: root.weatherCode
    isDay: root.weatherIsDay
    conditionLabel: root.weatherCondition
    nextHours: root.weatherNextHours
    highC: root.weatherHighC
    lowC: root.weatherLowC
    humidity: root.weatherHumidity
    windKmh: root.weatherWindKmh
    hourlyItems: root.weatherHourly
    hasData: root.weatherHasData
    loading: root.weatherLoading
    errorText: root.weatherError
    onStyleCycleRequested: root.cycleWeatherStyle()
    onRefreshRequested: root.refreshWeather()
    onScaleUpdated: function(nextScale) {
      root.weatherScale = nextScale
      root.weatherCustomWidth = -1
      root.weatherCustomHeight = -1
      root.clampWidgetWindow(weatherWindow, weatherWidget)
    }
    onScaleCommitted: root.saveState()
    onSizeUpdated: function(nextW, nextH) {
      root.setWidgetSize("weather", nextW, nextH, false)
    }
    onSizeCommitted: root.saveState()
    onSizeResetRequested: root.resetWidgetSize("weather")
    onRightClicked: function(lx, ly) { root.openMenu("weather", weatherWindow, weatherWidget, lx, ly) }
    onDragStarted: function(sx, sy) {
      weatherWindow.grabOffsetX = sx - weatherWidget.x
      weatherWindow.grabOffsetY = sy - weatherWidget.y
    }
    onDragMoved: function(sx, sy) {
      root.handleDragMove(weatherWindow, weatherWidget, weatherWindow.grabOffsetX, weatherWindow.grabOffsetY, sx, sy, "weather")
    }
    onDragEnded: {
      root.clearSnapGuides()
      root.saveState()
    }
  }

  QtObject {
    id: musicWindow
    property var screen: null
    property real grabOffsetX: 0
    property real grabOffsetY: 0
  }

  MusicWidget {
    id: musicWidget
    parent: root.canvasForScreen(musicWindow.screen)
    visible: root.stateLoaded && root.musicVisible && musicWindow.screen !== null
    baseRadius: root.widgetRadius
    musicStyle: root.musicStyle
    linkedApp: root.musicLinkedApp
    useBrandColors: root.isBrandTheme
    scaleFactor: root.musicScale
    customWidth: root.musicCustomWidth
    customHeight: root.musicCustomHeight
    locked: root.widgetsLocked
    accentColor: root.followsBarAccent ? root.barAccentColor : inkColor
    surfaceColor: root.widgetSurfaceColor
    dragSurfaceColor: root.widgetDragSurfaceColor
    outerBorderColor: root.widgetOuterBorderColor
    innerRimColor: root.widgetInnerRimColor
    sheenTopColor: root.widgetSheenTopColor
    sheenMidColor: root.widgetSheenMidColor
    sheenBottomColor: root.widgetSheenBottomColor
    showGlassEffects: root.useLiquidGlass
    inkColor: root.widgetInkColor
    mutedColor: root.widgetMutedColor
    pillBgColor: root.widgetPillBgColor
    pillBorderColor: root.widgetPillBorderColor

    hasPlayer: root.musicActivePlayer !== null
    trackTitle: root.musicActivePlayer ? (root.musicActivePlayer.trackTitle || "") : ""
    trackArtist: root.musicActivePlayer ? (root.musicActivePlayer.trackArtist || "") : ""
    trackAlbum: root.musicActivePlayer ? (root.musicActivePlayer.trackAlbum || "") : ""
    trackArtUrl: root.musicActivePlayer ? (root.musicActivePlayer.trackArtUrl || "") : ""
    playerName: root.musicActivePlayer ? (root.musicActivePlayer.identity || root.musicActivePlayer.desktopEntry || "") : ""
    isPlaying: root.musicActivePlayer ? !!root.musicActivePlayer.isPlaying : false
    canPlayPause: root.musicActivePlayer ? !!(root.musicActivePlayer.canTogglePlaying || root.musicActivePlayer.canPlay || root.musicActivePlayer.canPause) : false
    canGoNext: root.musicActivePlayer ? !!root.musicActivePlayer.canGoNext : false
    canGoPrevious: root.musicActivePlayer ? !!root.musicActivePlayer.canGoPrevious : false
    canSeek: root.musicActivePlayer ? !!root.musicActivePlayer.canSeek : false
    canRaise: root.musicActivePlayer ? !!root.musicActivePlayer.canRaise : false
    hasMultiplePlayers: root.musicAvailableSources().length > 1
    positionSec: root.musicPositionSec
    durationSec: (root.musicActivePlayer && root.musicActivePlayer.lengthSupported) ? root.musicActivePlayer.length : 0
    liked: root.musicIsCurrentLiked()

    onPlayPauseRequested: root.musicTogglePlayPause()
    onNextRequested: root.musicNext()
    onPreviousRequested: root.musicPrevious()
    onSeekRequested: function(targetSeconds) { root.musicSeekTo(targetSeconds) }
    onRaiseOrCycleRequested: root.musicRaiseOrCycle()
    onLikeToggled: root.musicToggleLike()
    onStyleCycleRequested: root.cycleMusicStyle()
    onScaleUpdated: function(nextScale) {
      root.musicScale = nextScale
      root.musicCustomWidth = -1
      root.musicCustomHeight = -1
      root.clampWidgetWindow(musicWindow, musicWidget)
    }
    onScaleCommitted: root.saveState()
    onSizeUpdated: function(nextW, nextH) {
      root.setWidgetSize("music", nextW, nextH, false)
    }
    onSizeCommitted: root.saveState()
    onSizeResetRequested: root.resetWidgetSize("music")
    onRightClicked: function(lx, ly) { root.openMenu("music", musicWindow, musicWidget, lx, ly) }
    onDragStarted: function(sx, sy) {
      musicWindow.grabOffsetX = sx - musicWidget.x
      musicWindow.grabOffsetY = sy - musicWidget.y
    }
    onDragMoved: function(sx, sy) {
      root.handleDragMove(musicWindow, musicWidget, musicWindow.grabOffsetX, musicWindow.grabOffsetY, sx, sy, "music")
    }
    onDragEnded: {
      root.clearSnapGuides()
      root.saveState()
    }
  }

  QtObject {
    id: aiWindow
    property var screen: null
    property real grabOffsetX: 0
    property real grabOffsetY: 0
  }

  AiUsageWidget {
    id: aiWidget
    parent: root.canvasForScreen(aiWindow.screen)
    visible: root.stateLoaded && root.aiStateLoaded && root.aiVisible && aiWindow.screen !== null
    baseRadius: root.widgetRadius
    aiMode: root.aiMode
    windowMode: root.aiWindowMode
    displayMode: root.aiDisplayMode
    riseBarDark: root.isRiseBarDark
    mascotTheme: root.aiMascotTheme
    mascotStyle: root.aiMascotStyle
    mascotReadout: root.aiMascotReadout
    liveMood: aiMascotStatus.moodFor(root.aiTool)
    liveVerb: aiMascotStatus.verbFor(root.aiTool)
    useBrandColors: root.isBrandTheme || root.aiUseBrandColors
    activeTool: root.aiTool
    authedAgents: root.aiAuthedAgents
    scaleFactor: root.aiScale
    customWidth: root.aiCustomWidth
    customHeight: root.aiCustomHeight
    locked: root.widgetsLocked
    notchPitchBlack: root.isNotchPitchBlack
    monochromeDark: root.isMonochromeDark
    accentColor: root.aiAccentColor
    surfaceColor: root.widgetSurfaceColor
    dragSurfaceColor: root.widgetDragSurfaceColor
    outerBorderColor: root.widgetOuterBorderColor
    innerRimColor: root.widgetInnerRimColor
    sheenTopColor: root.widgetSheenTopColor
    sheenMidColor: root.widgetSheenMidColor
    sheenBottomColor: root.widgetSheenBottomColor
    showGlassEffects: root.aiMode === "mascot" ? false : root.useLiquidGlass
    inkColor: root.widgetInkColor
    mutedColor: root.widgetMutedColor
    dividerColor: root.widgetDividerColor
    pillBgColor: root.widgetPillBgColor
    pillBorderColor: root.widgetPillBorderColor
    hoverBgColor: root.widgetHoverBgColor

    onToolSelected: function(agentId) { root.setAiTool(agentId, false) }
    onWindowModeSelected: function(mode) { root.setAiWindowMode(mode) }
    onDisplayModeSelected: function(mode) { root.setAiDisplayMode(mode) }
    onMascotThemeSelected: function(theme) { root.setAiMascotTheme(theme) }
    onMascotStyleSelected: function(style) { root.setAiMascotStyle(style) }
    onMascotReadoutSelected: function(readout) { root.setAiMascotReadout(readout) }
    onRefreshRequested: aiAgentsData.refreshAll(true)
    onScaleUpdated: function(nextScale) {
      root.aiScale = nextScale
      root.aiCustomWidth = -1
      root.aiCustomHeight = -1
      root.clampWidgetWindow(aiWindow, aiWidget)
    }
    onScaleCommitted: {
      root.saveState()
      root.saveAiState()
    }
    onSizeUpdated: function(nextW, nextH) {
      root.setWidgetSize("ai", nextW, nextH, false)
    }
    onSizeCommitted: {
      root.saveState()
      root.saveAiState()
    }
    onSizeResetRequested: root.resetWidgetSize("ai")
    onRightClicked: function(lx, ly) { root.openMenu("ai", aiWindow, aiWidget, lx, ly) }
    onDragStarted: function(sx, sy) {
      aiWindow.grabOffsetX = sx - aiWidget.x
      aiWindow.grabOffsetY = sy - aiWidget.y
    }
    onDragMoved: function(sx, sy) {
      root.handleDragMove(aiWindow, aiWidget, aiWindow.grabOffsetX, aiWindow.grabOffsetY, sx, sy, "ai")
    }
    onDragEnded: {
      root.clearSnapGuides()
      root.aiScreen = aiWindow.screen ? aiWindow.screen.name : ""
      root.aiX = Math.round(aiWidget.x)
      root.aiY = Math.round(aiWidget.y)
      root.saveState()
      root.saveAiState()
    }
  }

  // Duplicated independent AI desktop widget instances
  Instantiator {
    id: aiExtraInstantiator
    model: aiExtrasModel

    onObjectAdded: function(index, object) {
      root._aiExtrasEpoch++
      Qt.callLater(function() { root.applyExtraAiPosition(index) })
    }
    onObjectRemoved: function(index, object) {
      root._aiExtrasEpoch++
    }

    delegate: AiUsageWidget {
      id: dupAiWidget
      required property int index
      required property string uid
      required property bool wVisible
      required property string wMode
      required property string wWindowMode
      required property string wDisplayMode
      required property string wMascotTheme
      required property string wMascotStyle
      required property string wMascotReadout
      required property bool wUseBrandColors
      required property string wTool
      required property real wScale
      required property int wCustomWidth
      required property int wCustomHeight
      required property string wScreen
      required property int wX
      required property int wY

      readonly property string targetKey: "ai:" + uid
      property alias winState: dupWinState

      QtObject {
        id: dupWinState
        property var screen: null
        property real grabOffsetX: 0
        property real grabOffsetY: 0
        onScreenChanged: root._aiExtrasEpoch++
      }

      parent: root.canvasForScreen(winState.screen)
      visible: root.stateLoaded && root.aiStateLoaded && wVisible && winState.screen !== null
      onVisibleChanged: root._aiExtrasEpoch++
      onDraggingChanged: root._aiExtrasEpoch++
      onResizingChanged: root._aiExtrasEpoch++

      baseRadius: root.widgetRadius
      aiMode: wMode
      windowMode: wWindowMode
      displayMode: wDisplayMode
      riseBarDark: root.isRiseBarDark
      mascotTheme: wMascotTheme
      mascotStyle: wMascotStyle
      mascotReadout: wMascotReadout
      liveMood: aiMascotStatus.moodFor(wTool)
      liveVerb: aiMascotStatus.verbFor(wTool)
      useBrandColors: root.isBrandTheme || wUseBrandColors
      activeTool: wTool
      authedAgents: root.aiAuthedAgents
      scaleFactor: wScale
      customWidth: wCustomWidth
      customHeight: wCustomHeight
      locked: root.widgetsLocked
      notchPitchBlack: root.isNotchPitchBlack
      monochromeDark: root.isMonochromeDark
      accentColor: root.aiAccentColor
      surfaceColor: root.widgetSurfaceColor
      dragSurfaceColor: root.widgetDragSurfaceColor
      outerBorderColor: root.widgetOuterBorderColor
      innerRimColor: root.widgetInnerRimColor
      sheenTopColor: root.widgetSheenTopColor
      sheenMidColor: root.widgetSheenMidColor
      sheenBottomColor: root.widgetSheenBottomColor
      showGlassEffects: wMode === "mascot" ? false : root.useLiquidGlass
      inkColor: root.widgetInkColor
      mutedColor: root.widgetMutedColor
      dividerColor: root.widgetDividerColor
      pillBgColor: root.widgetPillBgColor
      pillBorderColor: root.widgetPillBorderColor
      hoverBgColor: root.widgetHoverBgColor

      Component.onCompleted: {
        var s = root.findScreenByName(wScreen) || root.primaryScreen()
        winState.screen = s
        if (s) {
          var tx = wX >= 0 ? wX : root.defaultAiPos(s).x
          var ty = wY >= 0 ? wY : root.defaultAiPos(s).y
          x = root.clampLocal(tx, 4, Math.max(4, s.width - cardWidth - 4))
          y = root.clampLocal(ty, 4, Math.max(4, s.height - cardHeight - 4))
        }
        root._aiExtrasEpoch++
      }

      onToolSelected: function(agentId) { root.setAiTargetTool(dupAiWidget.targetKey, agentId, false) }
      onWindowModeSelected: function(mode) { root.setAiTargetWindowMode(dupAiWidget.targetKey, mode) }
      onDisplayModeSelected: function(mode) { root.setAiTargetDisplayMode(dupAiWidget.targetKey, mode) }
      onMascotThemeSelected: function(theme) { root.setAiTargetMascotTheme(dupAiWidget.targetKey, theme) }
      onMascotStyleSelected: function(style) { root.setAiTargetMascotStyle(dupAiWidget.targetKey, style) }
      onMascotReadoutSelected: function(readout) { root.setAiTargetMascotReadout(dupAiWidget.targetKey, readout) }
      onRefreshRequested: aiAgentsData.refreshAll(true)
      onScaleUpdated: function(nextScale) {
        var idx = root.findAiExtraIndex(dupAiWidget.uid)
        if (idx >= 0) {
          aiExtrasModel.setProperty(idx, "wScale", nextScale)
          aiExtrasModel.setProperty(idx, "wCustomWidth", -1)
          aiExtrasModel.setProperty(idx, "wCustomHeight", -1)
          root.clampWidgetWindow(dupAiWidget.winState, dupAiWidget)
          root._aiExtrasEpoch++
        }
      }
      onScaleCommitted: root.saveState()
      onSizeUpdated: function(nextW, nextH) {
        root.setWidgetSize(dupAiWidget.targetKey, nextW, nextH, false)
      }
      onSizeCommitted: root.saveState()
      onSizeResetRequested: root.resetWidgetSize(dupAiWidget.targetKey)
      onRightClicked: function(lx, ly) { root.openMenu(dupAiWidget.targetKey, dupAiWidget.winState, dupAiWidget, lx, ly) }
      onDragStarted: function(sx, sy) {
        dupAiWidget.winState.grabOffsetX = sx - dupAiWidget.x
        dupAiWidget.winState.grabOffsetY = sy - dupAiWidget.y
      }
      onDragMoved: function(sx, sy) {
        root.handleDragMove(dupAiWidget.winState, dupAiWidget, dupAiWidget.winState.grabOffsetX, dupAiWidget.winState.grabOffsetY, sx, sy, dupAiWidget.targetKey)
      }
      onDragEnded: {
        root.clearSnapGuides()
        var idx = root.findAiExtraIndex(dupAiWidget.uid)
        if (idx >= 0) {
          aiExtrasModel.setProperty(idx, "wScreen", dupAiWidget.winState.screen ? dupAiWidget.winState.screen.name : "")
          aiExtrasModel.setProperty(idx, "wX", Math.round(dupAiWidget.x))
          aiExtrasModel.setProperty(idx, "wY", Math.round(dupAiWidget.y))
          root._aiExtrasEpoch++
        }
        root.saveState()
      }
    }
  }

  QtObject {
    id: obsidianWindow
    property var screen: null
    property real grabOffsetX: 0
    property real grabOffsetY: 0
  }

  ObsidianWidget {
    id: obsidianWidget
    parent: root.canvasForScreen(obsidianWindow.screen)
    visible: root.stateLoaded && root.obsidianVisible && obsidianWindow.screen !== null
    baseRadius: root.widgetRadius
    obsidianStyle: root.obsidianStyle
    colorMode: root.obsidianColorMode
    useBrandColors: root.isBrandTheme
    scaleFactor: root.obsidianScale
    customWidth: root.obsidianCustomWidth
    customHeight: root.obsidianCustomHeight
    locked: root.widgetsLocked
    accentColor: root.barAccentColor
    surfaceColor: root.widgetSurfaceColor
    dragSurfaceColor: root.widgetDragSurfaceColor
    outerBorderColor: root.widgetOuterBorderColor
    innerRimColor: root.widgetInnerRimColor
    sheenTopColor: root.widgetSheenTopColor
    sheenMidColor: root.widgetSheenMidColor
    sheenBottomColor: root.widgetSheenBottomColor
    showGlassEffects: root.useLiquidGlass
    inkColor: root.widgetInkColor
    mutedColor: root.widgetMutedColor
    subtleColor: root.widgetSubtleColor
    dividerColor: root.widgetDividerColor
    pillBgColor: root.widgetPillBgColor
    pillBorderColor: root.widgetPillBorderColor
    hoverBgColor: root.widgetHoverBgColor

    vaults: obsidianData.vaults
    activeVaultPath: obsidianData.activeVaultPath
    activeVaultName: obsidianData.activeVaultName
    vaultNoteCount: obsidianData.vaultNoteCount
    recentNotes: obsidianData.recentNotes
    activeNoteRelPath: obsidianData.activeNoteRelPath
    activeNoteName: obsidianData.activeNoteName
    activeNoteTitle: obsidianData.activeNoteTitle
    activeNoteContent: obsidianData.activeNoteContent
    activeNotePreview: obsidianData.activeNotePreview
    activeNoteBodyLines: obsidianData.activeNoteBodyLines
    activeNoteTags: obsidianData.activeNoteTags
    activeNoteTasks: obsidianData.activeNoteTasks
    activeNoteOpenTasks: obsidianData.activeNoteOpenTasks
    activeNoteDoneTasks: obsidianData.activeNoteDoneTasks
    activeNoteExists: obsidianData.activeNoteExists
    activeNoteDateText: obsidianData.activeNoteDateText
    activeNoteTimeText: obsidianData.activeNoteTimeText
    dailyMode: obsidianData.dailyMode
    dailyStale: obsidianData.dailyStale
    dailySourceDate: obsidianData.dailySourceDate
    captureTargetPath: root.obsidianCaptureTarget
    loading: obsidianData.loading
    saving: obsidianData.saving
    errorText: obsidianData.errorText
    statusToast: obsidianData.statusToast

    onVaultCycleRequested: root.cycleObsidianVault()
    onVaultSelected: function(vPath) { root.setObsidianVaultPath(vPath) }
    onNoteSelected: function(relPath) {
      root.obsidianPinnedNote = root.dailyPinFor(relPath)
      obsidianData.loadNote(root.obsidianPinnedNote)
      root.saveState()
    }
    onTaskToggled: function(lineIdx) { obsidianData.toggleTask(lineIdx) }
    onNoteSaved: function(newContent) { obsidianData.saveActiveNote(newContent) }
    onQuickCaptureSubmitted: function(txt, mode) {
      // Daily cards always capture into today (the bridge carries a stale day over first).
      var target = obsidianData.dailyMode ? obsidianData.pinnedNotePath : obsidianData.activeNoteRelPath
      obsidianData.quickCapture(txt, mode, target || root.obsidianCaptureTarget)
    }
    onStartTodayRequested: obsidianData.startToday()
    onOpenInObsidianRequested: function(relPath) { obsidianData.openInObsidian(relPath) }
    onRefreshRequested: root.refreshObsidian()
    onStyleCycleRequested: root.cycleObsidianStyle()
    onScaleUpdated: function(nextScale) {
      root.obsidianScale = nextScale
      root.obsidianCustomWidth = -1
      root.obsidianCustomHeight = -1
      root.clampWidgetWindow(obsidianWindow, obsidianWidget)
    }
    onScaleCommitted: root.saveState()
    onSizeUpdated: function(nextW, nextH) {
      root.setWidgetSize("obsidian", nextW, nextH, false)
    }
    onSizeCommitted: root.saveState()
    onSizeResetRequested: root.resetWidgetSize("obsidian")
    onRightClicked: function(lx, ly) {
      obsidianWidget.clearAllFocus()
      root.openMenu("obsidian", obsidianWindow, obsidianWidget, lx, ly)
    }
    onDragStarted: function(sx, sy) {
      obsidianWidget.clearAllFocus()
      obsidianWindow.grabOffsetX = sx - obsidianWidget.x
      obsidianWindow.grabOffsetY = sy - obsidianWidget.y
    }
    onDragMoved: function(sx, sy) {
      root.handleDragMove(obsidianWindow, obsidianWidget, obsidianWindow.grabOffsetX, obsidianWindow.grabOffsetY, sx, sy, "obsidian")
    }
    onDragEnded: {
      root.clearSnapGuides()
      root.obsidianPos = {
        screen: obsidianWindow.screen ? obsidianWindow.screen.name : "",
        x: Math.round(obsidianWidget.x),
        y: Math.round(obsidianWidget.y)
      }
      root.saveState()
    }
  }

  // Right-click context menu overlay (macOS Light Liquid Glass)
  PanelWindow {
    id: menuOverlay
    visible: root.menuOpen && root.menuScreen !== null
    screen: root.menuScreen
    color: "transparent"

    WlrLayershell.namespace: "omarchy-desktop-widgets"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore

    anchors {
      top: true
      bottom: true
      left: true
      right: true
    }

    MouseArea {
      anchors.fill: parent
      onClicked: root.menuOpen = false
    }

    Rectangle {
      x: root.menuX
      y: Math.max(8, Math.min(parent.height - height - 8, root.menuY))
      width: 204
      height: menuCol.implicitHeight + 12
      radius: 14
      color: root.menuBgColor
      border.width: 1
      border.color: root.menuBorderColor

      MouseArea {
        anchors.fill: parent
        // Absorb clicks inside the menu card.
      }

      Column {
        id: menuCol
        anchors.fill: parent
        anchors.margins: 6
        spacing: 2

        Text {
          visible: root.menuTarget === "music"
          leftPadding: 10
          topPadding: 4
          bottomPadding: 4
          textFormat: Text.PlainText
          text: "MUSIC STYLE"
          color: root.menuMutedColor
          font.family: "Adwaita Sans"
          font.pixelSize: 10
          font.weight: Font.Bold
          font.letterSpacing: 0.6
        }

        Repeater {
          model: root.menuTarget === "music"
            ? [
                { id: "artwork", label: "Compact (180×180)" },
                { id: "wide", label: "Wide Card (344×180)" }
              ]
            : []
          delegate: Rectangle {
            required property var modelData
            width: menuCol.width
            height: 28
            radius: 8
            color: musicStyleArea.containsMouse ? root.menuHoverColor : "transparent"

            Row {
              anchors.fill: parent
              anchors.leftMargin: 10
              anchors.rightMargin: 10
              spacing: 8

              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: root.musicStyle === modelData.id ? "✓" : " "
                width: 12
                color: root.menuAccentColor
                font.family: "Adwaita Sans"
                font.pixelSize: 12
                font.weight: Font.Bold
              }

              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: modelData.label
                color: root.menuInkColor
                font.family: "Adwaita Sans"
                font.pixelSize: 12
                font.weight: Font.Medium
              }
            }

            MouseArea {
              id: musicStyleArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.setMusicStyle(modelData.id)
            }
          }
        }

        Rectangle {
          visible: root.menuTarget === "music" && root.musicAvailableSources().length > 1
          width: menuCol.width
          height: 28
          radius: 8
          color: musicSwitchArea.containsMouse ? root.menuHoverColor : "transparent"

          Text {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.leftMargin: 10
            textFormat: Text.PlainText
            text: "Switch Player Source"
            color: root.menuInkColor
            font.family: "Adwaita Sans"
            font.pixelSize: 12
            font.weight: Font.Medium
          }

          MouseArea {
            id: musicSwitchArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              root.menuOpen = false
              root.musicCyclePlayer()
            }
          }
        }

        Rectangle {
          visible: root.menuTarget === "music"
          width: menuCol.width
          height: 1
          color: root.menuSepColor
        }

        Text {
          visible: root.menuTarget === "music"
          leftPadding: 10
          topPadding: 4
          bottomPadding: 4
          textFormat: Text.PlainText
          text: "LINKED APP"
          color: root.menuMutedColor
          font.family: "Adwaita Sans"
          font.pixelSize: 10
          font.weight: Font.Bold
          font.letterSpacing: 0.6
        }

        Repeater {
          model: root.menuTarget === "music"
            ? [
                { id: "auto", label: "Auto (Active Player)" },
                { id: "spotify", label: "Spotify" },
                { id: "youtube-music", label: "YouTube Music" }
              ]
            : []
          delegate: Rectangle {
            required property var modelData
            width: menuCol.width
            height: 28
            radius: 8
            color: musicAppArea.containsMouse ? root.menuHoverColor : "transparent"

            Row {
              anchors.fill: parent
              anchors.leftMargin: 10
              anchors.rightMargin: 10
              spacing: 8

              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: root.musicLinkedApp === modelData.id ? "✓" : " "
                width: 12
                color: root.menuAccentColor
                font.family: "Adwaita Sans"
                font.pixelSize: 12
                font.weight: Font.Bold
              }

              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: modelData.label
                color: root.menuInkColor
                font.family: "Adwaita Sans"
                font.pixelSize: 12
                font.weight: Font.Medium
              }
            }

            MouseArea {
              id: musicAppArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: {
                root.setMusicLinkedApp(modelData.id)
                root.menuOpen = false
              }
            }
          }
        }

        Rectangle {
          visible: root.menuTarget === "music" && root.musicLinkedApp !== "auto"
          width: menuCol.width
          height: 28
          radius: 8
          color: musicOpenAppArea.containsMouse ? root.menuHoverColor : "transparent"

          Text {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.leftMargin: 10
            textFormat: Text.PlainText
            text: root.musicLinkedApp === "youtube-music" ? "Open YouTube Music" : "Open Spotify"
            color: root.menuInkColor
            font.family: "Adwaita Sans"
            font.pixelSize: 12
            font.weight: Font.Medium
          }

          MouseArea {
            id: musicOpenAppArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              root.menuOpen = false
              root.musicLaunchLinkedApp()
            }
          }
        }

        Text {
          visible: root.menuTarget === "weather"
          leftPadding: 10
          topPadding: 4
          bottomPadding: 4
          textFormat: Text.PlainText
          text: "WEATHER STYLE"
          color: root.menuMutedColor
          font.family: "Adwaita Sans"
          font.pixelSize: 10
          font.weight: Font.Bold
          font.letterSpacing: 0.6
        }

        Repeater {
          model: root.menuTarget === "weather"
            ? [
                { id: "compact", label: "Compact (180×180)" },
                { id: "extended", label: "Extended (+4h)" }
              ]
            : []
          delegate: Rectangle {
            required property var modelData
            width: menuCol.width
            height: 28
            radius: 8
            color: weatherStyleArea.containsMouse ? root.menuHoverColor : "transparent"

            Row {
              anchors.fill: parent
              anchors.leftMargin: 10
              anchors.rightMargin: 10
              spacing: 8

              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: root.weatherStyle === modelData.id ? "✓" : " "
                width: 12
                color: root.menuAccentColor
                font.family: "Adwaita Sans"
                font.pixelSize: 12
                font.weight: Font.Bold
              }

              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: modelData.label
                color: root.menuInkColor
                font.family: "Adwaita Sans"
                font.pixelSize: 12
                font.weight: Font.Medium
              }
            }

            MouseArea {
              id: weatherStyleArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.setWeatherStyle(modelData.id)
            }
          }
        }

        Text {
          visible: root.menuTarget === "clock"
          leftPadding: 10
          topPadding: 4
          bottomPadding: 4
          textFormat: Text.PlainText
          text: "CLOCK STYLE"
          color: root.menuMutedColor
          font.family: "Adwaita Sans"
          font.pixelSize: 10
          font.weight: Font.Bold
          font.letterSpacing: 0.6
        }

        Repeater {
          model: root.menuTarget === "clock"
            ? [
                { id: "analog", label: "Classic Analog" },
                { id: "digital", label: "Digital" },
                { id: "hybrid", label: "Hybrid" }
              ]
            : []
          delegate: Rectangle {
            required property var modelData
            width: menuCol.width
            height: 28
            radius: 8
            color: itemArea.containsMouse ? root.menuHoverColor : "transparent"

            Row {
              anchors.fill: parent
              anchors.leftMargin: 10
              anchors.rightMargin: 10
              spacing: 8

              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: root.clockStyle === modelData.id ? "✓" : " "
                width: 12
                color: root.menuAccentColor
                font.family: "Adwaita Sans"
                font.pixelSize: 12
                font.weight: Font.Bold
              }

              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: modelData.label
                color: root.menuInkColor
                font.family: "Adwaita Sans"
                font.pixelSize: 12
                font.weight: Font.Medium
              }
            }

            MouseArea {
              id: itemArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.setClockStyle(modelData.id)
            }
          }
        }

        Text {
          visible: root.menuTarget === "calendar"
          leftPadding: 10
          topPadding: 4
          bottomPadding: 4
          textFormat: Text.PlainText
          text: "CALENDAR STYLE"
          color: root.menuMutedColor
          font.family: "Adwaita Sans"
          font.pixelSize: 10
          font.weight: Font.Bold
          font.letterSpacing: 0.6
        }

        Repeater {
          model: root.menuTarget === "calendar"
            ? [
                { id: "today", label: "Today (Digital)" },
                { id: "month", label: "Month Grid" },
                { id: "extended", label: "Extended (Today + Month)" }
              ]
            : []
          delegate: Rectangle {
            required property var modelData
            width: menuCol.width
            height: 28
            radius: 8
            color: calStyleArea.containsMouse ? root.menuHoverColor : "transparent"

            Row {
              anchors.fill: parent
              anchors.leftMargin: 10
              anchors.rightMargin: 10
              spacing: 8

              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: root.calendarStyle === modelData.id ? "✓" : " "
                width: 12
                color: root.menuAccentColor
                font.family: "Adwaita Sans"
                font.pixelSize: 12
                font.weight: Font.Bold
              }

              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: modelData.label
                color: root.menuInkColor
                font.family: "Adwaita Sans"
                font.pixelSize: 12
                font.weight: Font.Medium
              }
            }

            MouseArea {
              id: calStyleArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.setCalendarStyle(modelData.id)
            }
          }
        }

        Text {
          visible: root.menuTarget === "obsidian"
          leftPadding: 10
          topPadding: 4
          bottomPadding: 4
          textFormat: Text.PlainText
          text: "OBSIDIAN STYLE"
          color: root.menuMutedColor
          font.family: "Adwaita Sans"
          font.pixelSize: 10
          font.weight: Font.Bold
          font.letterSpacing: 0.6
        }

        Repeater {
          model: root.menuTarget === "obsidian"
            ? [
                { id: "minimal", label: "Minimal — Task Card (180×180)" },
                { id: "compact", label: "Compact — Dual Split (344×180)" },
                { id: "full", label: "Full — Notepad Memo (344×344)" }
              ]
            : []
          delegate: Rectangle {
            required property var modelData
            width: menuCol.width
            height: 28
            radius: 8
            color: obStyleArea.containsMouse ? root.menuHoverColor : "transparent"

            Row {
              anchors.fill: parent
              anchors.leftMargin: 10
              anchors.rightMargin: 10
              spacing: 8

              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: root.obsidianStyle === modelData.id ? "✓" : " "
                width: 12
                color: root.menuAccentColor
                font.family: "Adwaita Sans"
                font.pixelSize: 12
                font.weight: Font.Bold
              }

              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: modelData.label
                color: root.menuInkColor
                font.family: "Adwaita Sans"
                font.pixelSize: 12
                font.weight: Font.Medium
              }
            }

            MouseArea {
              id: obStyleArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.setObsidianStyle(modelData.id)
            }
          }
        }

        Rectangle {
          visible: root.menuTarget === "obsidian"
          width: menuCol.width - 12
          height: 1
          anchors.horizontalCenter: parent.horizontalCenter
          color: root.menuSepColor
        }

        Text {
          visible: root.menuTarget === "obsidian"
          leftPadding: 10
          topPadding: 4
          bottomPadding: 4
          textFormat: Text.PlainText
          text: "OBSIDIAN PALETTE"
          color: root.menuMutedColor
          font.family: "Adwaita Sans"
          font.pixelSize: 10
          font.weight: Font.Bold
          font.letterSpacing: 0.6
        }

        Repeater {
          model: root.menuTarget === "obsidian"
            ? [
                { id: "amber", label: "Warm Amber & Gold" },
                { id: "theme", label: "Theme Adaptive" }
              ]
            : []
          delegate: Rectangle {
            required property var modelData
            width: menuCol.width
            height: 28
            radius: 8
            color: obColorArea.containsMouse ? root.menuHoverColor : "transparent"

            Row {
              anchors.fill: parent
              anchors.leftMargin: 10
              anchors.rightMargin: 10
              spacing: 8

              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: root.obsidianColorMode === modelData.id ? "✓" : " "
                width: 12
                color: root.menuAccentColor
                font.family: "Adwaita Sans"
                font.pixelSize: 12
                font.weight: Font.Bold
              }

              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: modelData.label
                color: root.menuInkColor
                font.family: "Adwaita Sans"
                font.pixelSize: 12
                font.weight: Font.Medium
              }
            }

            MouseArea {
              id: obColorArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.setObsidianColorMode(modelData.id)
            }
          }
        }

        Rectangle {
          visible: root.menuTarget === "obsidian" && obsidianData.vaults.length > 0
          width: menuCol.width - 12
          height: 1
          anchors.horizontalCenter: parent.horizontalCenter
          color: root.menuSepColor
        }

        Text {
          visible: root.menuTarget === "obsidian" && obsidianData.vaults.length > 0
          leftPadding: 10
          topPadding: 4
          bottomPadding: 4
          textFormat: Text.PlainText
          text: "VAULT"
          color: root.menuMutedColor
          font.family: "Adwaita Sans"
          font.pixelSize: 10
          font.weight: Font.Bold
          font.letterSpacing: 0.6
        }

        Repeater {
          model: root.menuTarget === "obsidian" ? obsidianData.vaults : []
          delegate: Rectangle {
            required property var modelData
            width: menuCol.width
            height: 26
            radius: 8
            color: obVaultArea.containsMouse ? root.menuHoverColor : "transparent"

            Row {
              anchors.fill: parent
              anchors.leftMargin: 10
              anchors.rightMargin: 10
              spacing: 8

              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: obsidianData.activeVaultPath === modelData.path ? "✓" : " "
                width: 12
                color: root.menuAccentColor
                font.family: "Adwaita Sans"
                font.pixelSize: 12
                font.weight: Font.Bold
              }

              Text {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 24
                textFormat: Text.PlainText
                text: String(modelData.name || "Vault")
                color: root.menuInkColor
                font.family: "Adwaita Sans"
                font.pixelSize: 12
                font.weight: Font.Medium
                elide: Text.ElideRight
              }
            }

            MouseArea {
              id: obVaultArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.setObsidianVaultPath(modelData.path)
            }
          }
        }

        Text {
          visible: root.menuTarget === "github"
          leftPadding: 10
          topPadding: 4
          bottomPadding: 4
          textFormat: Text.PlainText
          text: "GITHUB STYLE"
          color: root.menuMutedColor
          font.family: "Adwaita Sans"
          font.pixelSize: 10
          font.weight: Font.Bold
          font.letterSpacing: 0.6
        }

        Repeater {
          model: root.menuTarget === "github"
            ? [
                { id: "minimal", label: "Minimal (7w)" },
                { id: "compact", label: "Compact (18w)" },
                { id: "full", label: "Full Year (53w)" }
              ]
            : []
          delegate: Rectangle {
            required property var modelData
            width: menuCol.width
            height: 28
            radius: 8
            color: ghStyleArea.containsMouse ? root.menuHoverColor : "transparent"

            Row {
              anchors.fill: parent
              anchors.leftMargin: 10
              anchors.rightMargin: 10
              spacing: 8

              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: root.githubStyle === modelData.id ? "✓" : " "
                width: 12
                color: root.menuAccentColor
                font.family: "Adwaita Sans"
                font.pixelSize: 12
                font.weight: Font.Bold
              }

              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: modelData.label
                color: root.menuInkColor
                font.family: "Adwaita Sans"
                font.pixelSize: 12
                font.weight: Font.Medium
              }
            }

            MouseArea {
              id: ghStyleArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.setGithubStyle(modelData.id)
            }
          }
        }

        Text {
          visible: root.isAiTarget(root.menuTarget) && root.aiAuthedAgents.length > 1
          leftPadding: 10
          topPadding: 4
          bottomPadding: 4
          textFormat: Text.PlainText
          text: "AGENT"
          color: root.menuMutedColor
          font.family: "Adwaita Sans"
          font.pixelSize: 10
          font.weight: Font.Bold
          font.letterSpacing: 0.6
        }

        Repeater {
          model: (root.isAiTarget(root.menuTarget) && root.aiAuthedAgents.length > 1) ? root.aiAuthedAgents : []
          delegate: Rectangle {
            required property var modelData
            readonly property var targetAiWidget: root.aiTargetWidget(root.menuTarget)
            readonly property bool selected: targetAiWidget && targetAiWidget.activeAgent && targetAiWidget.activeAgent.id === modelData.id
            width: menuCol.width
            height: 28
            radius: 8
            color: aiAgentArea.containsMouse ? root.menuHoverColor : "transparent"

            Row {
              anchors.fill: parent
              anchors.leftMargin: 10
              anchors.rightMargin: 10
              spacing: 8

              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: selected ? "✓" : " "
                width: 12
                color: root.menuAccentColor
                font.family: "Adwaita Sans"
                font.pixelSize: 12
                font.weight: Font.Bold
              }

              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: String(modelData.name || "") + " (" + (targetAiWidget && targetAiWidget.hasActiveLimitFor(modelData) ? Math.round(targetAiWidget.displayPercentFor(modelData)) + (root.aiTargetDisplayMode(root.menuTarget) === "left" ? "% left" : "%") : "—") + ")"
                color: root.menuInkColor
                font.family: "Adwaita Sans"
                font.pixelSize: 12
                font.weight: Font.Medium
              }
            }

            MouseArea {
              id: aiAgentArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.setAiTargetTool(root.menuTarget, modelData.id, true)
            }
          }
        }

        Rectangle {
          visible: root.isAiTarget(root.menuTarget) && root.aiAuthedAgents.length > 1
          width: menuCol.width - 12
          height: 1
          anchors.horizontalCenter: parent.horizontalCenter
          color: root.menuSepColor
        }

        Text {
          visible: root.isAiTarget(root.menuTarget)
          leftPadding: 10
          topPadding: 4
          bottomPadding: 4
          textFormat: Text.PlainText
          text: "AI WIDGET MODE"
          color: root.menuMutedColor
          font.family: "Adwaita Sans"
          font.pixelSize: 10
          font.weight: Font.Bold
          font.letterSpacing: 0.6
        }

        Repeater {
          model: root.isAiTarget(root.menuTarget)
            ? [
                { id: "hero", label: "Hero (Wide)" },
                { id: "ring", label: "Ring (Square)" },
                { id: "mascot", label: "Mascot (Square)" },
                { id: "stack", label: "Overview (All Agents)" }
              ]
            : []
          delegate: Rectangle {
            required property var modelData
            width: menuCol.width
            height: 28
            radius: 8
            color: aiModeArea.containsMouse ? root.menuHoverColor : "transparent"

            Row {
              anchors.fill: parent
              anchors.leftMargin: 10
              anchors.rightMargin: 10
              spacing: 8

              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: root.aiTargetMode(root.menuTarget) === modelData.id ? "✓" : " "
                width: 12
                color: root.menuAccentColor
                font.family: "Adwaita Sans"
                font.pixelSize: 12
                font.weight: Font.Bold
              }

              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: modelData.label
                color: root.menuInkColor
                font.family: "Adwaita Sans"
                font.pixelSize: 12
                font.weight: Font.Medium
              }
            }

            MouseArea {
              id: aiModeArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.setAiTargetMode(root.menuTarget, modelData.id)
            }
          }
        }

        Rectangle {
          visible: root.isAiTarget(root.menuTarget) && root.aiTargetMode(root.menuTarget) === "mascot"
          width: menuCol.width - 12
          height: 1
          anchors.horizontalCenter: parent.horizontalCenter
          color: root.menuSepColor
        }

        Text {
          visible: root.isAiTarget(root.menuTarget) && root.aiTargetMode(root.menuTarget) === "mascot"
          leftPadding: 10
          topPadding: 4
          bottomPadding: 4
          textFormat: Text.PlainText
          text: "MASCOT COLORWAY"
          color: root.menuMutedColor
          font.family: "Adwaita Sans"
          font.pixelSize: 10
          font.weight: Font.Bold
          font.letterSpacing: 0.6
        }

        Repeater {
          model: (root.isAiTarget(root.menuTarget) && root.aiTargetMode(root.menuTarget) === "mascot")
            ? [
                { id: "auto", label: "Auto (Follows Rise Bar / Agent)" },
                { id: "ember", label: "Ember (Warm Orange)" },
                { id: "ultraviolet", label: "Ultraviolet (Cosmic Violet)" },
                { id: "emerald", label: "Emerald (Matrix Green)" },
                { id: "obsidian", label: "Obsidian (Carbon Mono)" }
              ]
            : []
          delegate: Rectangle {
            required property var modelData
            width: menuCol.width
            height: 28
            radius: 8
            color: aiMascotThemeArea.containsMouse ? root.menuHoverColor : "transparent"

            Row {
              anchors.fill: parent
              anchors.leftMargin: 10
              anchors.rightMargin: 10
              spacing: 8

              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: root.aiTargetMascotTheme(root.menuTarget) === modelData.id ? "✓" : " "
                width: 12
                color: root.menuAccentColor
                font.family: "Adwaita Sans"
                font.pixelSize: 12
                font.weight: Font.Bold
              }

              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: modelData.label
                color: root.menuInkColor
                font.family: "Adwaita Sans"
                font.pixelSize: 12
                font.weight: Font.Medium
              }
            }

            MouseArea {
              id: aiMascotThemeArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.setAiTargetMascotTheme(root.menuTarget, modelData.id)
            }
          }
        }

        Rectangle {
          visible: root.isAiTarget(root.menuTarget)
          width: menuCol.width - 12
          height: 1
          anchors.horizontalCenter: parent.horizontalCenter
          color: root.menuSepColor
        }

        Text {
          visible: root.isAiTarget(root.menuTarget)
          leftPadding: 10
          topPadding: 4
          bottomPadding: 4
          textFormat: Text.PlainText
          text: "USAGE WINDOW"
          color: root.menuMutedColor
          font.family: "Adwaita Sans"
          font.pixelSize: 10
          font.weight: Font.Bold
          font.letterSpacing: 0.6
        }

        Repeater {
          model: root.isAiTarget(root.menuTarget)
            ? [
                { id: "session", label: "5h Session" },
                { id: "weekly", label: "Weekly" }
              ]
            : []
          delegate: Rectangle {
            required property var modelData
            width: menuCol.width
            height: 28
            radius: 8
            color: aiWindowArea.containsMouse ? root.menuHoverColor : "transparent"

            Row {
              anchors.fill: parent
              anchors.leftMargin: 10
              anchors.rightMargin: 10
              spacing: 8

              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: root.aiTargetWindowMode(root.menuTarget) === modelData.id ? "✓" : " "
                width: 12
                color: root.menuAccentColor
                font.family: "Adwaita Sans"
                font.pixelSize: 12
                font.weight: Font.Bold
              }

              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: modelData.label
                color: root.menuInkColor
                font.family: "Adwaita Sans"
                font.pixelSize: 12
                font.weight: Font.Medium
              }
            }

            MouseArea {
              id: aiWindowArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.setAiTargetWindowMode(root.menuTarget, modelData.id)
            }
          }
        }

        Rectangle {
          visible: root.isAiTarget(root.menuTarget)
          width: menuCol.width - 12
          height: 1
          anchors.horizontalCenter: parent.horizontalCenter
          color: root.menuSepColor
        }

        Text {
          visible: root.isAiTarget(root.menuTarget)
          leftPadding: 10
          topPadding: 4
          bottomPadding: 4
          textFormat: Text.PlainText
          text: "USAGE METRIC"
          color: root.menuMutedColor
          font.family: "Adwaita Sans"
          font.pixelSize: 10
          font.weight: Font.Bold
          font.letterSpacing: 0.6
        }

        Repeater {
          model: root.isAiTarget(root.menuTarget)
            ? [
                { id: "used", label: "Current Used" },
                { id: "left", label: "What's Left" }
              ]
            : []
          delegate: Rectangle {
            required property var modelData
            width: menuCol.width
            height: 28
            radius: 8
            color: aiMetricArea.containsMouse ? root.menuHoverColor : "transparent"

            Row {
              anchors.fill: parent
              anchors.leftMargin: 10
              anchors.rightMargin: 10
              spacing: 8

              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: root.aiTargetDisplayMode(root.menuTarget) === modelData.id ? "✓" : " "
                width: 12
                color: root.menuAccentColor
                font.family: "Adwaita Sans"
                font.pixelSize: 12
                font.weight: Font.Bold
              }

              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: modelData.label
                color: root.menuInkColor
                font.family: "Adwaita Sans"
                font.pixelSize: 12
                font.weight: Font.Medium
              }
            }

            MouseArea {
              id: aiMetricArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.setAiTargetDisplayMode(root.menuTarget, modelData.id)
            }
          }
        }

        Rectangle {
          width: menuCol.width - 12
          height: 1
          anchors.horizontalCenter: parent.horizontalCenter
          color: root.menuSepColor
        }

        Text {
          leftPadding: 10
          topPadding: 4
          bottomPadding: 4
          textFormat: Text.PlainText
          text: root.menuTarget === "clock"
            ? "CLOCK SCALE"
            : (root.menuTarget === "calendar"
              ? "CALENDAR SCALE"
              : (root.menuTarget === "weather"
                ? "WEATHER SCALE"
                : (root.menuTarget === "music"
                  ? "MUSIC SCALE"
                  : (root.menuTarget === "obsidian"
                    ? "OBSIDIAN SCALE"
                    : (root.isAiTarget(root.menuTarget) ? "AI WIDGET SCALE" : "GITHUB SCALE")))))
          color: root.menuMutedColor
          font.family: "Adwaita Sans"
          font.pixelSize: 10
          font.weight: Font.Bold
          font.letterSpacing: 0.6
        }

        Repeater {
          model: [
            { val: 0.85, label: "Compact (0.85×)" },
            { val: 1.0, label: "Default (1.0×)" },
            { val: 1.25, label: "Large (1.25×)" },
            { val: 1.5, label: "Extra Large (1.5×)" }
          ]
          delegate: Rectangle {
            required property var modelData
            width: menuCol.width
            height: 26
            radius: 8
            color: scaleItemArea.containsMouse ? root.menuHoverColor : "transparent"

            readonly property real activeScale: root.menuTarget === "clock"
              ? root.clockScale
              : (root.menuTarget === "calendar"
                ? root.calendarScale
                : (root.menuTarget === "weather"
                  ? root.weatherScale
                  : (root.menuTarget === "music"
                    ? root.musicScale
                    : (root.menuTarget === "obsidian"
                      ? root.obsidianScale
                      : (root.isAiTarget(root.menuTarget) ? root.aiTargetScale(root.menuTarget) : root.githubScale)))))

            Row {
              anchors.fill: parent
              anchors.leftMargin: 10
              anchors.rightMargin: 10
              spacing: 8

              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: Math.abs(activeScale - modelData.val) < 0.03 ? "✓" : " "
                width: 12
                color: root.menuAccentColor
                font.family: "Adwaita Sans"
                font.pixelSize: 12
                font.weight: Font.Bold
              }

              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: modelData.label
                color: root.menuInkColor
                font.family: "Adwaita Sans"
                font.pixelSize: 12
                font.weight: Font.Medium
              }
            }

            MouseArea {
              id: scaleItemArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.setWidgetScale(root.menuTarget, modelData.val)
            }
          }
        }

        Rectangle {
          readonly property bool hasCustomDims: root.menuTarget === "clock"
            ? (root.clockCustomWidth > 0 || root.clockCustomHeight > 0)
            : (root.menuTarget === "calendar"
              ? (root.calendarCustomWidth > 0 || root.calendarCustomHeight > 0)
              : (root.menuTarget === "weather"
                ? (root.weatherCustomWidth > 0 || root.weatherCustomHeight > 0)
                : (root.menuTarget === "music"
                  ? (root.musicCustomWidth > 0 || root.musicCustomHeight > 0)
                  : (root.menuTarget === "obsidian"
                    ? (root.obsidianCustomWidth > 0 || root.obsidianCustomHeight > 0)
                    : (root.isAiTarget(root.menuTarget)
                      ? root.aiTargetHasCustomDims(root.menuTarget)
                      : (root.githubCustomWidth > 0 || root.githubCustomHeight > 0))))))
          visible: hasCustomDims
          width: menuCol.width
          height: 26
          radius: 8
          color: resetSizeItemArea.containsMouse ? root.menuHoverColor : "transparent"

          Text {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.leftMargin: 10
            textFormat: Text.PlainText
            text: "Reset Custom Size (" + (
              root.menuTarget === "clock" ? (root.clockCardWidth + "×" + root.clockCardHeight) :
              root.menuTarget === "calendar" ? (root.calendarCardWidth + "×" + root.calendarCardHeight) :
              root.menuTarget === "weather" ? (root.weatherCardWidth + "×" + root.weatherCardHeight) :
              root.menuTarget === "music" ? (root.musicCardWidth + "×" + root.musicCardHeight) :
              root.menuTarget === "obsidian" ? (root.obsidianCardWidth + "×" + root.obsidianCardHeight) :
              root.isAiTarget(root.menuTarget) ? root.aiTargetCardSizeText(root.menuTarget) :
              (root.githubCardWidth + "×" + root.githubCardHeight)
            ) + ")"
            color: root.menuAccentColor
            font.family: "Adwaita Sans"
            font.pixelSize: 12
            font.weight: Font.Medium
          }

          MouseArea {
            id: resetSizeItemArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.resetWidgetSize(root.menuTarget)
          }
        }

        Rectangle {
          width: menuCol.width - 12
          height: 1
          anchors.horizontalCenter: parent.horizontalCenter
          color: root.menuSepColor
        }

        Text {
          leftPadding: 10
          topPadding: 4
          bottomPadding: 4
          textFormat: Text.PlainText
          text: "THEME"
          color: root.menuMutedColor
          font.family: "Adwaita Sans"
          font.pixelSize: 10
          font.weight: Font.Bold
          font.letterSpacing: 0.6
        }

        Repeater {
          model: [
            { id: "auto", label: "Auto (Rise Bar)" },
            { id: "dark", label: "Dark (Omarchy)" },
            { id: "light", label: "Light Liquid Glass" },
            { id: "brand", label: "Brand Colors" }
          ]
          delegate: Rectangle {
            required property var modelData
            width: menuCol.width
            height: 26
            radius: 8
            color: glassThemeArea.containsMouse ? root.menuHoverColor : "transparent"

            Row {
              anchors.fill: parent
              anchors.leftMargin: 10
              anchors.rightMargin: 10
              spacing: 8

              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: root.glassTheme === modelData.id ? "✓" : " "
                width: 12
                color: root.menuAccentColor
                font.family: "Adwaita Sans"
                font.pixelSize: 12
                font.weight: Font.Bold
              }

              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: modelData.label
                color: root.menuInkColor
                font.family: "Adwaita Sans"
                font.pixelSize: 12
                font.weight: Font.Medium
              }
            }

            MouseArea {
              id: glassThemeArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.setGlassTheme(modelData.id)
            }
          }
        }

        Rectangle {
          width: menuCol.width - 12
          height: 1
          anchors.horizontalCenter: parent.horizontalCenter
          color: root.menuSepColor
        }

        Rectangle {
          visible: root.menuTarget === "obsidian"
          width: menuCol.width
          height: 28
          radius: 8
          color: obOpenAppArea.containsMouse ? root.menuHoverColor : "transparent"

          Text {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.leftMargin: 10
            textFormat: Text.PlainText
            text: "Open Note in Obsidian"
            color: root.menuInkColor
            font.family: "Adwaita Sans"
            font.pixelSize: 12
            font.weight: Font.Medium
          }

          MouseArea {
            id: obOpenAppArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              root.menuOpen = false
              obsidianData.openInObsidian(obsidianData.activeNoteRelPath)
            }
          }
        }

        Rectangle {
          visible: root.menuTarget === "obsidian"
          width: menuCol.width
          height: 28
          radius: 8
          color: obRefreshArea.containsMouse ? root.menuHoverColor : "transparent"

          Text {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.leftMargin: 10
            textFormat: Text.PlainText
            text: "Refresh Vault Notes"
            color: root.menuInkColor
            font.family: "Adwaita Sans"
            font.pixelSize: 12
            font.weight: Font.Medium
          }

          MouseArea {
            id: obRefreshArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              root.menuOpen = false
              root.refreshObsidian()
            }
          }
        }

        Rectangle {
          visible: root.menuTarget === "github"
          width: menuCol.width
          height: 28
          radius: 8
          color: ghColorModeArea.containsMouse ? root.menuHoverColor : "transparent"

          Row {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            spacing: 8

            Text {
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: root.githubColorMode === "accent" ? "✓" : " "
              width: 12
              color: root.menuAccentColor
              font.family: "Adwaita Sans"
              font.pixelSize: 12
              font.weight: Font.Bold
            }

            Text {
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: "Monochrome (White)"
              color: root.menuInkColor
              font.family: "Adwaita Sans"
              font.pixelSize: 12
              font.weight: Font.Medium
            }
          }

          MouseArea {
            id: ghColorModeArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              root.setGithubColorMode(root.githubColorMode === "accent" ? "green" : "accent")
              root.menuOpen = false
            }
          }
        }

        Rectangle {
          visible: root.menuTarget === "github"
          width: menuCol.width
          height: 28
          radius: 8
          color: refreshItemArea.containsMouse ? root.menuHoverColor : "transparent"

          Text {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.leftMargin: 10
            textFormat: Text.PlainText
            text: "Refresh Contributions"
            color: root.menuInkColor
            font.family: "Adwaita Sans"
            font.pixelSize: 12
            font.weight: Font.Medium
          }

          MouseArea {
            id: refreshItemArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              root.menuOpen = false
              root.refreshGithub()
            }
          }
        }

        Rectangle {
          visible: root.menuTarget === "weather"
          width: menuCol.width
          height: 28
          radius: 8
          color: weatherUnitArea.containsMouse ? root.menuHoverColor : "transparent"

          Text {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.leftMargin: 10
            textFormat: Text.PlainText
            text: root.weatherUnit === "c" ? "Switch to °F" : "Switch to °C"
            color: root.menuInkColor
            font.family: "Adwaita Sans"
            font.pixelSize: 12
            font.weight: Font.Medium
          }

          MouseArea {
            id: weatherUnitArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.setWeatherUnit(root.weatherUnit === "c" ? "f" : "c")
          }
        }

        Rectangle {
          visible: root.menuTarget === "weather"
          width: menuCol.width
          height: 28
          radius: 8
          color: weatherRefreshArea.containsMouse ? root.menuHoverColor : "transparent"

          Text {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.leftMargin: 10
            textFormat: Text.PlainText
            text: "Refresh Weather"
            color: root.menuInkColor
            font.family: "Adwaita Sans"
            font.pixelSize: 12
            font.weight: Font.Medium
          }

          MouseArea {
            id: weatherRefreshArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              root.menuOpen = false
              root.refreshWeather()
            }
          }
        }

        Rectangle {
          visible: root.isAiTarget(root.menuTarget)
          width: menuCol.width
          height: 28
          radius: 8
          color: aiBrandArea.containsMouse ? root.menuHoverColor : "transparent"

          Row {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            spacing: 8

            Text {
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: root.aiTargetUseBrandColors(root.menuTarget) ? "✓" : " "
              width: 12
              color: root.menuAccentColor
              font.family: "Adwaita Sans"
              font.pixelSize: 12
              font.weight: Font.Bold
            }

            Text {
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: "Brand Colors"
              color: root.menuInkColor
              font.family: "Adwaita Sans"
              font.pixelSize: 12
              font.weight: Font.Medium
            }
          }

          MouseArea {
            id: aiBrandArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              root.setAiTargetUseBrandColors(root.menuTarget, !root.aiTargetUseBrandColors(root.menuTarget))
              root.menuOpen = false
            }
          }
        }

        Rectangle {
          visible: root.isAiTarget(root.menuTarget) && aiExtrasModel.count < root.maxAiExtras
          width: menuCol.width
          height: 28
          radius: 8
          color: aiDupArea.containsMouse ? root.menuHoverColor : "transparent"

          Text {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.leftMargin: 10
            textFormat: Text.PlainText
            text: "Duplicate Widget"
            color: root.menuAccentColor
            font.family: "Adwaita Sans"
            font.pixelSize: 12
            font.weight: Font.DemiBold
          }

          MouseArea {
            id: aiDupArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.duplicateAiWidget(root.menuTarget)
          }
        }

        Rectangle {
          visible: root.isAiTarget(root.menuTarget)
          width: menuCol.width
          height: 28
          radius: 8
          color: aiPanelArea.containsMouse ? root.menuHoverColor : "transparent"

          Text {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.leftMargin: 10
            textFormat: Text.PlainText
            text: "Open Full Panel"
            color: root.menuInkColor
            font.family: "Adwaita Sans"
            font.pixelSize: 12
            font.weight: Font.Medium
          }

          MouseArea {
            id: aiPanelArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.openAiFullPanel(root.aiTargetScreenName(root.menuTarget))
          }
        }

        Rectangle {
          visible: root.menuTarget === "ai"
          width: menuCol.width
          height: 28
          radius: 8
          color: aiResetPosArea.containsMouse ? root.menuHoverColor : "transparent"

          Text {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.leftMargin: 10
            textFormat: Text.PlainText
            text: "Reset AI Position"
            color: root.menuInkColor
            font.family: "Adwaita Sans"
            font.pixelSize: 12
            font.weight: Font.Medium
          }

          MouseArea {
            id: aiResetPosArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.resetAiPosition()
          }
        }

        Rectangle {
          visible: root.menuTarget === "ai"
          width: menuCol.width
          height: 28
          radius: 8
          color: aiHideArea.containsMouse ? Qt.rgba(root.menuDangerColor.r, root.menuDangerColor.g, root.menuDangerColor.b, 0.14) : "transparent"

          Text {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.leftMargin: 10
            textFormat: Text.PlainText
            text: "Hide AI Widget"
            color: root.menuDangerColor
            font.family: "Adwaita Sans"
            font.pixelSize: 12
            font.weight: Font.Medium
          }

          MouseArea {
            id: aiHideArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              root.menuOpen = false
              root.setAiVisible(false)
            }
          }
        }

        Rectangle {
          visible: root.isAiExtraTarget(root.menuTarget)
          width: menuCol.width
          height: 28
          radius: 8
          color: aiRemoveDupArea.containsMouse ? Qt.rgba(root.menuDangerColor.r, root.menuDangerColor.g, root.menuDangerColor.b, 0.14) : "transparent"

          Text {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.leftMargin: 10
            textFormat: Text.PlainText
            text: "Remove Duplicate"
            color: root.menuDangerColor
            font.family: "Adwaita Sans"
            font.pixelSize: 12
            font.weight: Font.Medium
          }

          MouseArea {
            id: aiRemoveDupArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.removeAiExtra(root.aiTargetUid(root.menuTarget))
          }
        }

        Rectangle {
          width: menuCol.width
          height: 28
          radius: 8
          color: panelItemArea.containsMouse ? root.menuHoverColor : "transparent"

          Text {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.leftMargin: 10
            textFormat: Text.PlainText
            text: "Control Panel..."
            color: root.menuInkColor
            font.family: "Adwaita Sans"
            font.pixelSize: 12
            font.weight: Font.Medium
          }

          MouseArea {
            id: panelItemArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.openControlPanel()
          }
        }

        Rectangle {
          width: menuCol.width
          height: 28
          radius: 8
          color: resetArea.containsMouse ? Qt.rgba(root.menuDangerColor.r, root.menuDangerColor.g, root.menuDangerColor.b, 0.14) : "transparent"

          Text {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.leftMargin: 10
            textFormat: Text.PlainText
            text: "Reset to Primary Monitor"
            color: root.menuDangerColor
            font.family: "Adwaita Sans"
            font.pixelSize: 12
            font.weight: Font.Medium
          }

          MouseArea {
            id: resetArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.resetToPrimary()
          }
        }
      }
    }
  }
}
