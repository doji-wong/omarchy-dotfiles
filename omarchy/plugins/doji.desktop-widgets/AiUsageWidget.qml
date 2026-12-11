import QtQuick
import qs.Commons as Commons
import "MascotRenderer.js" as Mascot

WidgetCard {
  id: root

  property string aiMode: "hero" // "hero" | "ring" | "stack" | "mascot"
  property string displayMode: "used" // "used" | "left"
  property bool useBrandColors: false
  property bool notchPitchBlack: false
  property bool monochromeDark: false
  property bool riseBarDark: false
  property string mascotTheme: "auto" // "auto" | "ember" | "ultraviolet" | "emerald" | "obsidian"
  property string mascotStyle: "auto"
  property string mascotReadout: "percent" // "percent" | "timer"
  property string liveMood: "idle"
  property string liveVerb: ""
  property string activeTool: "antigravity"
  property var authedAgents: []

  property color accentColor: Commons.Color.accent
  property color mutedColor: Qt.rgba(1.0, 1.0, 1.0, 0.70)
  property color dividerColor: Qt.rgba(1.0, 1.0, 1.0, 0.20)
  property color pillBgColor: Qt.rgba(1.0, 1.0, 1.0, 0.14)
  property color pillBorderColor: Qt.rgba(1.0, 1.0, 1.0, 0.22)
  property color hoverBgColor: Qt.rgba(1.0, 1.0, 1.0, 0.22)

  signal toolSelected(string agentId)
  signal windowModeSelected(string mode)
  signal displayModeSelected(string mode)
  signal mascotThemeSelected(string theme)
  signal mascotStyleSelected(string style)
  signal mascotReadoutSelected(string readout)
  signal refreshRequested()
  signal overviewRingsRepaint()

  baseWidth: (isRingMode || isMascotMode) ? 180 : 344
  baseHeight: 180
  baseRadius: 24

  readonly property string uiFont: "Adwaita Sans"
  readonly property string displayFont: "iA Writer Quattro S"
  readonly property string monoFont: "JetBrainsMono Nerd Font"
  property string windowMode: "session" // "session" (5h) | "weekly" (7d)
  readonly property bool isRingMode: aiMode === "ring"
  readonly property bool isStackMode: aiMode === "stack" || aiMode === "overview"
  readonly property bool isMascotMode: aiMode === "mascot"
  readonly property bool isHeroMode: !isRingMode && !isStackMode && !isMascotMode
  readonly property bool isSingleAgentMode: !isStackMode
  readonly property bool isLeftMode: displayMode === "left"
  readonly property bool isDarkSurface: isMascotMode || ((inkColor.r * 0.299 + inkColor.g * 0.587 + inkColor.b * 0.114) > 0.5)
  readonly property color invertedInkColor: isDarkSurface ? "#111318" : "#FFFFFF"

  // Mascot mood & theme resolution (live-synced with Omarchy Rise Bar Dark Mode toggle)
  property string _mascotPreviewMood: ""
  property double _mascotMoodStartedMs: Date.now()
  readonly property bool useStealthMascot: root.riseBarDark
  readonly property string effectiveMascotMood: _mascotPreviewMood !== "" ? _mascotPreviewMood : (liveMood || "idle")

  onEffectiveMascotMoodChanged: _mascotMoodStartedMs = Date.now()

  Timer {
    id: mascotPreviewTimer
    interval: 10000
    repeat: false
    onTriggered: root._mascotPreviewMood = ""
  }

  function cycleMascotPreview() {
    var order = ["working", "waiting", "done", ""]
    var idx = order.indexOf(root._mascotPreviewMood)
    root._mascotPreviewMood = order[(idx + 1) % order.length]
    if (root._mascotPreviewMood !== "") mascotPreviewTimer.restart()
    else mascotPreviewTimer.stop()
  }

  readonly property string mascotAgentKey: {
    var id = activeAgent ? String(activeAgent.id || "").toLowerCase() : String(activeTool || "").toLowerCase()
    if (id.indexOf("claude") >= 0) return "claude"
    if (id.indexOf("codex") >= 0) return "codex"
    if (id.indexOf("cursor") >= 0) return "cursor"
    if (id.indexOf("opencode") >= 0) return "opencode"
    if (id.indexOf("windsurf") >= 0) return "windsurf"
    if (id.indexOf("aider") >= 0) return "aider"
    return "gemini"
  }

  readonly property string resolvedMascotTheme: {
    var t = String(root.mascotTheme || "auto").toLowerCase()
    if (t === "ember" || t === "ultraviolet" || t === "emerald" || t === "obsidian") return t
    if (root.riseBarDark) return "obsidian"
    var id = activeAgent ? String(activeAgent.id || "").toLowerCase() : String(activeTool || "").toLowerCase()
    if (id.indexOf("claude") >= 0 || id.indexOf("fireworks") >= 0) return "ember"
    if (id.indexOf("antigravity") >= 0 || id.indexOf("gemini") >= 0) return "ultraviolet"
    if (id.indexOf("codex") >= 0) return "emerald"
    return "obsidian"
  }

  readonly property var mascotPalette: {
    var th = root.resolvedMascotTheme
    if (th === "ember") {
      return {
        id: "ember",
        bg: "#120E0B",
        rim: Qt.rgba(1.0, 0.56, 0.28, 0.24),
        bottomGlow: "#EA580C",
        bottomGlowMid: "#F97316",
        haloInner: "#F97316",
        haloOuter: "#9A3412",
        dotColor: "#FF5E1A",
        showHeaderDot: true,
        headerMono: true,
        headerLeftColor: "#9E9187",
        headerRightColor: "#F5EDE6",
        recessedWell: true,
        recessedLed: true,
        ledCapsuleBg: "#090705",
        ledCapsuleBorder: Qt.rgba(1.0, 0.65, 0.38, 0.14),
        ledTop: "#FFF7ED",
        ledBottom: "#FFEEDD",
        ledUnlit: Qt.rgba(1.0, 0.78, 0.58, 0.085),
        ledGlow: Qt.rgba(1.0, 0.72, 0.45, 0.34),
        trayWrapped: true,
        trayBg: "#090706",
        trayBorder: Qt.rgba(1.0, 0.62, 0.35, 0.16),
        secBg: "#1D1B1A",
        secHover: "#282422",
        secBorder: Qt.rgba(1.0, 1.0, 1.0, 0.09),
        secText: "#F5EDE6",
        priBgTop: "#FFF9F2",
        priBgBot: "#F5E7D8",
        priHover: "#FFFFFF",
        priText: "#181310",
        priGlow: Qt.rgba(1.0, 0.72, 0.44, 0.32)
      }
    }
    if (th === "ultraviolet") {
      return {
        id: "ultraviolet",
        bg: "#111019",
        rim: Qt.rgba(0.77, 0.71, 0.99, 0.18),
        bottomGlow: "#7C3AED",
        bottomGlowMid: "#C084FC",
        haloInner: "#818CF8",
        haloOuter: "#C084FC",
        dotColor: "#A78BFA",
        showHeaderDot: false,
        headerMono: true,
        headerLeftColor: "#9D97B8",
        headerRightColor: "#D8D4EC",
        recessedWell: false,
        recessedLed: false,
        ledCapsuleBg: "transparent",
        ledCapsuleBorder: "transparent",
        ledTop: "#F8F7FF",
        ledBottom: "#ECE9FE",
        ledUnlit: Qt.rgba(0.78, 0.74, 1.0, 0.115),
        ledGlow: Qt.rgba(0.75, 0.66, 1.0, 0.32),
        trayWrapped: false,
        trayBg: "transparent",
        trayBorder: "transparent",
        secBg: Qt.rgba(1.0, 1.0, 1.0, 0.055),
        secHover: Qt.rgba(1.0, 1.0, 1.0, 0.11),
        secBorder: Qt.rgba(0.78, 0.73, 1.0, 0.22),
        secText: "#ECE9FE",
        priBgTop: "#F8FAFC",
        priBgBot: "#EAEFF7",
        priHover: "#FFFFFF",
        priText: "#141221",
        priGlow: Qt.rgba(0.76, 0.67, 1.0, 0.28)
      }
    }
    if (th === "emerald") {
      return {
        id: "emerald",
        bg: "#0B110E",
        rim: Qt.rgba(0.20, 0.83, 0.60, 0.24),
        bottomGlow: "#10B981",
        bottomGlowMid: "#34D399",
        haloInner: "#34D399",
        haloOuter: "#047857",
        dotColor: "#34D399",
        showHeaderDot: true,
        headerMono: true,
        headerLeftColor: "#8EA69B",
        headerRightColor: "#A6BEB3",
        recessedWell: false,
        recessedLed: false,
        ledCapsuleBg: "transparent",
        ledCapsuleBorder: "transparent",
        ledTop: "#ECFDF5",
        ledBottom: "#34D399",
        ledUnlit: Qt.rgba(0.20, 0.83, 0.60, 0.12),
        ledGlow: Qt.rgba(0.20, 0.83, 0.60, 0.36),
        trayWrapped: false,
        trayBg: "transparent",
        trayBorder: "transparent",
        secBg: "#16241E",
        secHover: "#1E3129",
        secBorder: Qt.rgba(0.43, 0.91, 0.72, 0.18),
        secText: "#E2F5EC",
        priBgTop: "#4ADE80",
        priBgBot: "#10B981",
        priHover: "#6EE7B7",
        priText: "#052E16",
        priGlow: Qt.rgba(0.20, 0.83, 0.60, 0.42)
      }
    }
    return {
      id: "obsidian",
      bg: "#0D0D0F",
      rim: Qt.rgba(1.0, 1.0, 1.0, 0.17),
      bottomGlow: "#D4D4D8",
      bottomGlowMid: "#71717A",
      haloInner: "#FFFFFF",
      haloOuter: "#52525B",
      dotColor: "#FFFFFF",
      showHeaderDot: false,
      headerMono: false,
      headerLeftColor: "#E4E4E7",
      headerRightColor: "#A1A1AA",
      recessedWell: false,
      recessedLed: false,
      ledCapsuleBg: "transparent",
      ledCapsuleBorder: "transparent",
      ledTop: "#FFFFFF",
      ledBottom: "#E4E4E7",
      ledUnlit: Qt.rgba(1.0, 1.0, 1.0, 0.11),
      ledGlow: Qt.rgba(1.0, 1.0, 1.0, 0.28),
      trayWrapped: false,
      trayBg: "transparent",
      trayBorder: "transparent",
      secBg: "#141417",
      secHover: "#1E1E22",
      secBorder: Qt.rgba(1.0, 1.0, 1.0, 0.14),
      secText: "#F4F4F5",
      priBgTop: "#FFFFFF",
      priBgBot: "#E4E4E7",
      priHover: "#FFFFFF",
      priText: "#09090B",
      priGlow: Qt.rgba(1.0, 1.0, 1.0, 0.30)
    }
  }

  function mascotLedText() {
    var info = resolvedLimitInfo(activeAgent)
    if (root.mascotReadout === "timer") {
      if (!info.available || !info.resetsAt) return "--:--"
      var target = new Date(info.resetsAt).getTime()
      if (!isFinite(target)) return "--:--"
      var ms = Math.max(0, target - Date.now())
      var totalMin = Math.floor(ms / 60000)
      var totalHrs = Math.floor(totalMin / 60)
      var days = Math.floor(totalHrs / 24)
      var a = days > 0 ? Math.min(99, days) : Math.min(99, totalHrs)
      var b = days > 0 ? (totalHrs % 24) : (totalMin % 60)
      return (a < 10 ? "0" : "") + a + ":" + (b < 10 ? "0" : "") + b
    }
    if (!info.available) return " --%"
    var pct = Math.round(displayPercentFromUsed(info.percent))
    var s = String(pct) + "%"
    while (s.length < 4) s = " " + s
    return s
  }

  function mascotHeaderLeftText() {
    var name = activeAgent ? String(activeAgent.name || activeAgent.id || "Agent") : "AI"
    var win = root.windowMode === "weekly" ? "7d" : "5h"
    if (root.mascotPalette.headerMono) {
      return name.toUpperCase() + " · " + win.toUpperCase()
    }
    return name + " · " + win
  }

  function mascotHeaderRightText() {
    if (root.effectiveMascotMood === "working") {
      var v = (root.liveVerb && root.liveVerb.length > 0 ? root.liveVerb : "Working") + "…"
      return root.mascotPalette.headerMono ? v.toUpperCase() : v
    }
    if (root.effectiveMascotMood === "waiting") {
      return root.mascotPalette.headerMono ? "NEEDS YOU" : "Needs you"
    }
    if (root.effectiveMascotMood === "done") {
      return root.mascotPalette.headerMono ? "DONE" : "Done"
    }
    var info = resolvedLimitInfo(activeAgent)
    if (root.mascotReadout === "timer") {
      if (!info.available) return root.mascotPalette.headerMono ? "NO QUOTA" : "No quota"
      var pctStr = Math.round(displayPercentFromUsed(info.percent)) + "% " + metricQualifierText()
      return root.mascotPalette.headerMono ? pctStr.toUpperCase() : pctStr
    }
    var rShort = shortResetTextFor(activeAgent)
    if (rShort !== "") {
      var resStr = rShort === "now" ? "Resets now" : ("In " + rShort)
      return root.mascotPalette.headerMono ? resStr.toUpperCase() : resStr
    }
    var qual = metricQualifierText()
    return root.mascotPalette.headerMono ? qual.toUpperCase() : (qual.charAt(0).toUpperCase() + qual.slice(1))
  }

  function mascotLeftPillText() {
    var winLabel = root.windowMode === "weekly" ? "7d" : "5h"
    var info = resolvedLimitInfo(activeAgent)
    if (!info.available) return winLabel + " · " + (info.emptyReason || "No data")
    if (root.mascotReadout === "timer") {
      return winLabel + " · " + Math.round(displayPercentFromUsed(info.percent)) + "% " + metricQualifierText()
    }
    var rShort = shortResetTextFor(activeAgent)
    return rShort !== "" ? (winLabel + " · " + (rShort === "now" ? "Now" : rShort)) : (winLabel + " · " + metricQualifierText())
  }

  function mascotRightPillText() {
    var list = root.authedAgents || []
    if (list.length <= 1) return "Sync"
    var nextIdx = (activeAgentIndex + 1) % list.length
    var nextAg = list[nextIdx]
    if (nextAg && nextAg.name) {
      var n = String(nextAg.name)
      return n.length <= 9 ? n : "Next"
    }
    return "Next"
  }

  function alpha(c, a) {
    return Qt.rgba(c.r, c.g, c.b, a)
  }

  function cssRgba(c, a) {
    return "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + "," + a + ")"
  }

  function clamp(v, lo, hi) {
    return Math.max(lo, Math.min(hi, v))
  }

  function providerIcon(id) {
    var s = String(id || "").toLowerCase()
    if (s.indexOf("antigravity") >= 0) return Qt.resolvedUrl("assets/antigravity.svg")
    if (s.indexOf("claude") >= 0) return Qt.resolvedUrl("assets/claude.svg")
    if (s.indexOf("codex") >= 0) return Qt.resolvedUrl("assets/codex.svg")
    if (s.indexOf("fireworks") >= 0) return Qt.resolvedUrl("assets/fireworks.svg")
    return Qt.resolvedUrl("assets/doji.svg")
  }

  function providerBrandColor(id) {
    var s = String(id || "").toLowerCase()
    if (s.indexOf("antigravity") >= 0) return "#2B7FFF"
    if (s.indexOf("claude") >= 0) return "#FF5E1A"
    if (s.indexOf("codex") >= 0) return "#C8F526"
    if (s.indexOf("fireworks") >= 0) return "#FFAE00"
    return root.accentColor
  }

  function pitchBlackColorForPct(pct) {
    if (pct >= 90) return "#FF4D38"
    if (pct >= 75) return "#FFB020"
    return "#22C55E"
  }

  function accentFor(id, pctOpt) {
    var c = root.accentColor
    if (root.useBrandColors) {
      c = providerBrandColor(id)
    } else if (root.monochromeDark) {
      return "#FFFFFF"
    } else if (root.notchPitchBlack) {
      c = (typeof pctOpt === "number" && isFinite(pctOpt) && pctOpt >= 0)
        ? pitchBlackColorForPct(pctOpt)
        : "#60A5FA"
    }
    // Helpers return either hex strings or QColor values. Normalize before
    // reading channels (Canvas gradients otherwise receive rgba(NaN,...)).
    c = Qt.color(c)
    if (!root.isDarkSurface) {
      // Keep bright neon accents legible on light translucent cards.
      var luma = c.r * 0.299 + c.g * 0.587 + c.b * 0.114
      if (luma > 0.65) return Qt.darker(c, 1.85)
    }
    return c
  }

  function statusDotColor(pct, fallbackColor) {
    if (root.monochromeDark && !root.useBrandColors) return "#FFFFFF"
    if (pct >= 90) return root.isDarkSurface ? "#FF4D38" : "#DC2626"
    if (pct >= 75) return root.isDarkSurface ? "#FFB020" : "#D97706"
    if (root.useBrandColors) return fallbackColor
    if (root.notchPitchBlack) return "#22C55E"
    return root.accentColor
  }

  readonly property var activeAgent: {
    var list = root.authedAgents || []
    if (list.length === 0) return null
    var tool = String(root.activeTool || "").toLowerCase()
    if (tool !== "" && tool !== "__overview__") {
      for (var i = 0; i < list.length; i++) {
        var id = String(list[i].id || "").toLowerCase()
        if (id === tool || id.indexOf(tool) >= 0 || tool.indexOf(id) >= 0) {
          return list[i]
        }
      }
    }
    return list[0]
  }

  readonly property int activeAgentIndex: {
    var list = root.authedAgents || []
    if (!activeAgent || list.length === 0) return 0
    for (var i = 0; i < list.length; i++) {
      if (list[i].id === activeAgent.id) return i
    }
    return 0
  }

  function cycleNextAgent() {
    var list = root.authedAgents || []
    if (list.length <= 1) return
    var nextIdx = (activeAgentIndex + 1) % list.length
    if (list[nextIdx] && list[nextIdx].id) {
      root.toolSelected(String(list[nextIdx].id))
    }
  }

  readonly property color heroAccent: {
    if (!activeAgent) return root.accentColor
    var info = resolvedLimitInfo(activeAgent)
    return accentFor(activeAgent.id, info.available ? info.percent : -1)
  }
  readonly property color ambientGlowColor: isSingleAgentMode
    ? heroAccent
    : root.accentColor

  function lerpRgba(c1, c2, t, a) {
    var k = clamp(t, 0, 1)
    var r = Math.round((c1.r + (c2.r - c1.r) * k) * 255)
    var g = Math.round((c1.g + (c2.g - c1.g) * k) * 255)
    var b = Math.round((c1.b + (c2.b - c1.b) * k) * 255)
    return "rgba(" + r + "," + g + "," + b + "," + a + ")"
  }

  function drawSegmentedArcGauge(ctx, w, h, animatedRatio, accent) {
    if (w <= 8 || h <= 8) return
    ctx.clearRect(0, 0, w, h)

    var cx = w * 0.5
    var cy = h * 0.52
    var segCount = 40
    var startAngle = Math.PI * 0.75       // 135° (bottom-left)
    var totalSweep = Math.PI * 1.50       // 270° clockwise to 45° (bottom-right)
    var stepAngle = totalSweep / segCount
    var segHalfSpan = stepAngle * 0.32    // ~64% duty cycle for crisp dark gaps

    var outerR = Math.min(w, h) * 0.455
    var innerR = outerR - Math.max(8.5, Math.min(12.5, w * 0.072))
    var midR = (innerR + outerR) * 0.5
    var thickness = outerR - innerR
    if (innerR <= 14) return

    var ratio = clamp(animatedRatio, 0, 1)
    var litExact = ratio * segCount
    var dark = root.isDarkSurface
    var mono = root.monochromeDark && !root.useBrandColors

    // Luminous 3-stop gradient along the 270° arc (mint-ice highlight -> vibrant accent -> rich accent)
    var startCol = mono
      ? Qt.rgba(1.0, 1.0, 1.0, 1.0)
      : (dark
        ? Qt.rgba(
            clamp(accent.r * 0.42 + 0.58, 0, 1),
            clamp(accent.g * 0.35 + 0.65, 0, 1),
            clamp(accent.b * 0.38 + 0.62, 0, 1),
            1.0
          )
        : Qt.lighter(accent, 1.18))
    var midCol = mono ? Qt.rgba(0.84, 0.84, 0.87, 1.0) : accent
    var endCol = mono ? Qt.rgba(0.54, 0.54, 0.58, 1.0) : Qt.darker(accent, dark ? 1.15 : 1.25)

    // Draw all 40 crisp radial tick bars (no muddy glow ribbon — clean dark hardware look)
    for (var i = 0; i < segCount; i++) {
      var centerA = startAngle + (i + 0.5) * stepAngle
      var a0 = centerA - segHalfSpan
      var a1 = centerA + segHalfSpan
      var t = segCount > 1 ? (i / (segCount - 1)) : 0

      // Compute segment lit intensity (1.0 full, 0..1 fractional leading edge, 0 unlit)
      var litAmt = clamp(litExact - i, 0, 1)

      ctx.beginPath()
      ctx.arc(cx, cy, outerR, a0, a1, false)
      ctx.arc(cx, cy, innerR, a1, a0, true)
      ctx.closePath()

      if (litAmt > 0.02) {
        var colStr = t < 0.52
          ? lerpRgba(startCol, midCol, t / 0.52, 0.25 + 0.75 * litAmt)
          : lerpRgba(midCol, endCol, (t - 0.52) / 0.48, 0.25 + 0.75 * litAmt)
        ctx.fillStyle = colStr
        ctx.fill()
      } else {
        // Dim recessed unlit tick (gently fading toward the bottom-right end like hardware OLED)
        var tailFade = 1.0 - Math.max(0, (t - 0.72) / 0.28) * 0.55
        ctx.fillStyle = cssRgba(root.inkColor, (dark ? 0.085 : 0.10) * tailFade)
        ctx.fill()
      }
    }
  }

  function drawRingGauge(ctx, w, h, animatedRatio, accent, compact) {
    if (w <= 8 || h <= 8) return
    ctx.clearRect(0, 0, w, h)

    var cx = w * 0.5
    var cy = h * 0.5
    var strokeW = compact
      ? Math.max(5.5, Math.min(8.5, w * 0.092))
      : Math.max(9.0, Math.min(13.0, w * 0.072))
    var pad = compact ? 3.0 : 4.0
    var r = Math.min(cx, cy) - strokeW * 0.5 - pad
    if (r <= 10) return

    var ratio = clamp(animatedRatio, 0, 1)
    var startAngle = -Math.PI / 2
    var sweep = ratio * Math.PI * 2
    var dark = root.isDarkSurface
    var mono = root.monochromeDark && !root.useBrandColors

    var startCol = mono ? Qt.rgba(0.55, 0.55, 0.58, 1.0) : Qt.darker(accent, 1.32)
    var midCol = mono ? Qt.rgba(0.84, 0.84, 0.87, 1.0) : accent
    var endCol = dark ? Qt.lighter(accent, 1.30) : Qt.lighter(accent, 1.10)

    // 1. Full 360° recessed circular track
    ctx.save()
    ctx.beginPath()
    ctx.arc(cx, cy, r, 0, Math.PI * 2)
    ctx.lineWidth = strokeW
    ctx.strokeStyle = cssRgba(root.inkColor, dark ? 0.11 : 0.12)
    ctx.stroke()
    ctx.restore()

    // 2. Soft ambient glow under active arc (dark surfaces)
    if (dark && sweep > 0.01) {
      ctx.save()
      ctx.beginPath()
      ctx.arc(cx, cy, r, startAngle, startAngle + sweep, false)
      ctx.lineWidth = strokeW + (compact ? 4.5 : 6.0)
      ctx.lineCap = "round"
      ctx.strokeStyle = cssRgba(accent, 0.16)
      ctx.stroke()
      ctx.restore()
    }

    // 3. Smooth multi-segment angular gradient progress arc
    if (sweep > 0.005) {
      var steps = Math.max(compact ? 14 : 18, Math.ceil((sweep / (Math.PI * 2)) * (compact ? 56 : 72)))
      var segStep = sweep / steps
      var overlap = Math.min(0.02, segStep * 0.35)

      // Start round cap at 12 o'clock
      ctx.save()
      ctx.beginPath()
      ctx.arc(cx + Math.cos(startAngle) * r, cy + Math.sin(startAngle) * r, strokeW * 0.5, 0, Math.PI * 2)
      ctx.fillStyle = cssRgba(startCol, 1.0)
      ctx.fill()
      ctx.restore()

      ctx.save()
      ctx.lineWidth = strokeW
      ctx.lineCap = "butt"
      for (var i = 0; i < steps; i++) {
        var t = (i + 0.5) / steps
        var a0 = startAngle + i * segStep
        var a1 = startAngle + (i + 1) * segStep + (i < steps - 1 ? overlap : 0)
        ctx.beginPath()
        ctx.arc(cx, cy, r, a0, a1, false)
        if (t < 0.55) {
          ctx.strokeStyle = lerpRgba(startCol, midCol, t / 0.55, 1.0)
        } else {
          ctx.strokeStyle = lerpRgba(midCol, endCol, (t - 0.55) / 0.45, 1.0)
        }
        ctx.stroke()
      }
      ctx.restore()

      // End round cap at leading edge
      var endAngleCap = startAngle + sweep
      ctx.save()
      ctx.beginPath()
      ctx.arc(cx + Math.cos(endAngleCap) * r, cy + Math.sin(endAngleCap) * r, strokeW * 0.5, 0, Math.PI * 2)
      ctx.fillStyle = cssRgba(endCol, 1.0)
      ctx.fill()
      ctx.restore()
    }

    // 4. Crisp 12 o'clock origin white bead
    var dotR = strokeW * 0.42
    var ox = cx + Math.cos(startAngle) * r
    var oy = cy + Math.sin(startAngle) * r
    ctx.save()
    ctx.beginPath()
    ctx.arc(ox, oy, dotR, 0, Math.PI * 2)
    if (ratio > 0.005) {
      ctx.fillStyle = "#FFFFFF"
      ctx.fill()
      if (!dark) {
        ctx.lineWidth = compact ? 1.0 : 1.2
        ctx.strokeStyle = cssRgba(startCol, 0.85)
        ctx.stroke()
      }
    } else {
      ctx.fillStyle = cssRgba(root.inkColor, dark ? 0.35 : 0.30)
      ctx.fill()
    }
    ctx.restore()

    // 5. Crisp leading-tip white bead (omitted only when overlapping 12 o'clock)
    if (ratio > 0.015 && ratio < 0.992) {
      var endAngle = startAngle + sweep
      var ex = cx + Math.cos(endAngle) * r
      var ey = cy + Math.sin(endAngle) * r

      if (dark) {
        ctx.save()
        ctx.beginPath()
        ctx.arc(ex, ey, dotR * 1.65, 0, Math.PI * 2)
        ctx.fillStyle = "rgba(255,255,255,0.24)"
        ctx.fill()
        ctx.restore()
      }

      ctx.save()
      ctx.beginPath()
      ctx.arc(ex, ey, dotR, 0, Math.PI * 2)
      ctx.fillStyle = "#FFFFFF"
      ctx.fill()
      if (!dark) {
        ctx.lineWidth = compact ? 1.0 : 1.2
        ctx.strokeStyle = cssRgba(endCol, 0.90)
        ctx.stroke()
      }
      ctx.restore()
    }
  }

  function repaintCanvases() {
    if (ambientGlowCanvas.visible) ambientGlowCanvas.requestPaint()
    if (ringLoader.item) ringLoader.item.repaintCanvases()
    if (mascotLoader.item) mascotLoader.item.repaintCanvases()
    if (root.isStackMode) root.overviewRingsRepaint()
  }

  onAmbientGlowColorChanged: repaintCanvases()
  onHeroAccentChanged: repaintCanvases()
  onInkColorChanged: repaintCanvases()
  onIsDarkSurfaceChanged: repaintCanvases()
  onAiModeChanged: repaintCanvases()
  onIsHeroModeChanged: repaintCanvases()
  onIsRingModeChanged: repaintCanvases()
  onIsStackModeChanged: repaintCanvases()
  onIsMascotModeChanged: repaintCanvases()
  onRiseBarDarkChanged: repaintCanvases()
  onMascotThemeChanged: repaintCanvases()
  onMascotStyleChanged: repaintCanvases()
  onResolvedMascotThemeChanged: repaintCanvases()
  onNotchPitchBlackChanged: repaintCanvases()
  onMonochromeDarkChanged: repaintCanvases()
  onUseBrandColorsChanged: repaintCanvases()
  onAccentColorChanged: repaintCanvases()
  onWindowModeChanged: repaintCanvases()
  onDisplayModeChanged: repaintCanvases()
  onActiveToolChanged: repaintCanvases()
  onAuthedAgentsChanged: repaintCanvases()

  function normalizePercent(raw) {
    var val = Number(raw)
    if (!isFinite(val) || val < 0) return 0
    return clamp(val <= 1.0 ? val * 100.0 : val, 0, 100)
  }

  function shortWindowTag(lim) {
    if (!lim) return ""
    var raw = String(lim.label || lim.title || "").toLowerCase()
    var match = raw.match(/(\d+\s*[hd])/)
    if (match && match[1]) return match[1].replace(/\s+/g, "")
    if (raw.indexOf("monthly") >= 0) return "30d"
    return ""
  }

  function resolvedLimitInfo(agent) {
    if (!agent) {
      return { available: false, limit: null, percent: 0, resetsAt: "", windowTag: "", emptyReason: "" }
    }
    if (windowMode === "weekly") {
      if (agent.weeklyLimit && agent.weeklyPercent >= 0) {
        return {
          available: true,
          limit: agent.weeklyLimit,
          percent: normalizePercent(agent.weeklyLimit.percent),
          resetsAt: String(agent.weeklyLimit.resetsAt || ""),
          windowTag: "",
          emptyReason: ""
        }
      }
      if (agent.extendedLimit && agent.extendedPercent >= 0) {
        return {
          available: true,
          limit: agent.extendedLimit,
          percent: normalizePercent(agent.extendedLimit.percent),
          resetsAt: String(agent.extendedLimit.resetsAt || ""),
          windowTag: shortWindowTag(agent.extendedLimit),
          emptyReason: ""
        }
      }
      return { available: false, limit: null, percent: 0, resetsAt: "", windowTag: "", emptyReason: "No weekly limit" }
    }
    if (agent.sessionLimit && agent.sessionPercent >= 0) {
      return {
        available: true,
        limit: agent.sessionLimit,
        percent: normalizePercent(agent.sessionLimit.percent),
        resetsAt: String(agent.sessionLimit.resetsAt || ""),
        windowTag: "",
        emptyReason: ""
      }
    }
    return { available: false, limit: null, percent: 0, resetsAt: "", windowTag: "", emptyReason: "No 5h limit" }
  }

  function hasActiveLimitFor(agent) {
    return resolvedLimitInfo(agent).available
  }

  function activeLimitFor(agent) {
    return resolvedLimitInfo(agent).limit
  }

  function activePercentFor(agent) {
    return resolvedLimitInfo(agent).percent
  }

  function displayPercentFromUsed(usedPct) {
    var clamped = clamp(Number(usedPct || 0), 0, 100)
    return isLeftMode ? clamp(100.0 - clamped, 0, 100) : clamped
  }

  function displayPercentFor(agent) {
    var info = resolvedLimitInfo(agent)
    return info.available ? displayPercentFromUsed(info.percent) : 0
  }

  function metricQualifierText() {
    return isLeftMode ? "left" : "used"
  }

  function toggleDisplayMode() {
    var next = isLeftMode ? "used" : "left"
    displayModeSelected(next)
  }

  function formatDuration(ms) {
    if (!(ms > 0)) return "now"
    var minutes = Math.floor(ms / 60000)
    var hours = Math.floor(minutes / 60)
    var days = Math.floor(hours / 24)
    if (days > 0) return days + "d " + (hours % 24) + "h"
    if (hours > 0) return hours + "h " + (minutes % 60) + "m"
    return Math.max(1, minutes) + "m"
  }

  function activeResetTextFor(agent) {
    var info = resolvedLimitInfo(agent)
    if (!info.available || !info.resetsAt) return ""
    var target = new Date(info.resetsAt).getTime()
    if (!isFinite(target)) return ""
    var ms = target - Date.now()
    if (ms <= 0) return "resets now"
    return "resets in " + formatDuration(ms)
  }

  function shortResetTextFor(agent) {
    var info = resolvedLimitInfo(agent)
    if (!info.available || !info.resetsAt) return ""
    var target = new Date(info.resetsAt).getTime()
    if (!isFinite(target)) return ""
    var ms = target - Date.now()
    if (ms <= 0) return "now"
    return formatDuration(ms)
  }

  function activeWindowLabelFor(agent) {
    var info = resolvedLimitInfo(agent)
    if (root.windowMode === "weekly") {
      if (info.windowTag !== "") return info.windowTag + " window"
      return "Weekly"
    }
    return "5h window"
  }

  function formatTokens(n) {
    var val = Number(n || 0)
    if (val >= 1000000) return (val / 1000000).toFixed(1) + "M"
    if (val >= 1000) return (val / 1000).toFixed(1) + "k"
    return String(Math.round(val))
  }

  Item {
    id: scaledBody
    anchors.centerIn: parent
    width: Math.max(root.isRingMode ? 160 : 240, Math.round(parent.width / root.sFit))
    height: Math.max(140, Math.round(parent.height / root.sFit))
    transformOrigin: Item.Center
    scale: root.sFit
    clip: true

    // Soft atmospheric radial glow clipped to card curvature (Notch V3 Pitch Black or Brand Colors).
    Canvas {
      id: ambientGlowCanvas
      visible: !root.isMascotMode && !root.isRingMode && (root.notchPitchBlack || root.useBrandColors)
      anchors.fill: parent
      onWidthChanged: if (visible) requestPaint()
      onHeightChanged: if (visible) requestPaint()
      onVisibleChanged: if (visible) requestPaint()
      onPaint: {
        if (!visible) return
        var ctx = getContext("2d")
        var w = width
        var h = height
        if (w <= 0 || h <= 0) return
        var r = Math.max(0, Math.min(root.baseRadius - 1, Math.min(w, h) / 2))
        ctx.clearRect(0, 0, w, h)

        ctx.save()
        ctx.beginPath()
        ctx.moveTo(r, 0)
        ctx.lineTo(w - r, 0)
        ctx.arcTo(w, 0, w, r, r)
        ctx.lineTo(w, h - r)
        ctx.arcTo(w, h, w - r, h, r)
        ctx.lineTo(r, h)
        ctx.arcTo(0, h, 0, h - r, r)
        ctx.lineTo(0, r)
        ctx.arcTo(0, 0, r, 0, r)
        ctx.closePath()
        ctx.clip()

        var g = root.ambientGlowColor
        var dark = root.isDarkSurface

        if (root.isRingMode) {
          // Bottom-center radial ambient wash + subtle center lift matching segmented arc hardware look.
          var span = Math.max(w, h)
          var gradBottom = ctx.createRadialGradient(w * 0.5, h * 1.06, 2, w * 0.5, h * 1.02, span * 0.66)
          gradBottom.addColorStop(0.0, root.cssRgba(g, dark ? 0.38 : 0.14))
          gradBottom.addColorStop(0.48, root.cssRgba(g, dark ? 0.14 : 0.05))
          gradBottom.addColorStop(1.0, root.cssRgba(g, 0.0))
          ctx.fillStyle = gradBottom
          ctx.fillRect(0, 0, w, h)

          var gradRing = ctx.createRadialGradient(w * 0.5, h * 0.48, 0, w * 0.5, h * 0.48, span * 0.58)
          gradRing.addColorStop(0.0, root.cssRgba(g, dark ? 0.12 : 0.05))
          gradRing.addColorStop(1.0, root.cssRgba(g, 0.0))
          ctx.fillStyle = gradRing
          ctx.fillRect(0, 0, w, h)
        } else if (root.isStackMode) {
          // Per-agent circular ambient auras behind each overview ring (or unified wash).
          var list = root.authedAgents || []
          if (list.length > 0 && (root.useBrandColors || root.notchPitchBlack)) {
            var cols = list.length <= 4 ? list.length : Math.ceil(list.length / 2)
            var rows = Math.max(1, Math.ceil(list.length / cols))
            var innerW = Math.max(1, w - 32)
            var innerH = Math.max(1, h - 56)
            var auraR = Math.max(54, Math.min(innerW / Math.max(1, cols), innerH / rows) * 0.92)
            for (var ai = 0; ai < list.length; ai++) {
              var ag = list[ai]
              var info = root.resolvedLimitInfo(ag)
              var agCol = root.accentFor(ag.id, info.available ? info.percent : -1)
              var colIdx = ai % cols
              var rowIdx = Math.floor(ai / cols)
              var gx = 16 + (colIdx + 0.5) * (innerW / cols)
              var gy = 42 + (rowIdx + 0.5) * (innerH / rows)
              var gradAg = ctx.createRadialGradient(gx, gy, 0, gx, gy, auraR)
              gradAg.addColorStop(0.0, root.cssRgba(agCol, dark ? 0.22 : 0.10))
              gradAg.addColorStop(0.55, root.cssRgba(agCol, dark ? 0.08 : 0.03))
              gradAg.addColorStop(1.0, root.cssRgba(agCol, 0.0))
              ctx.fillStyle = gradAg
              ctx.fillRect(0, 0, w, h)
            }
          } else {
            var spanOv = Math.max(w, h)
            var gradOv = ctx.createRadialGradient(w * 0.5, h * 0.62, 0, w * 0.5, h * 0.62, spanOv * 0.65)
            gradOv.addColorStop(0.0, root.cssRgba(g, dark ? 0.22 : 0.10))
            gradOv.addColorStop(0.55, root.cssRgba(g, dark ? 0.09 : 0.04))
            gradOv.addColorStop(1.0, root.cssRgba(g, 0.0))
            ctx.fillStyle = gradOv
            ctx.fillRect(0, 0, w, h)
          }
        } else {
          // Primary lower-right / bottom radial atmosphere.
          var grad1 = ctx.createRadialGradient(w * 0.68, h * 0.92, 0, w * 0.68, h * 0.92, w * 0.72)
          grad1.addColorStop(0.0, root.cssRgba(g, dark ? 0.28 : 0.12))
          grad1.addColorStop(0.5, root.cssRgba(g, dark ? 0.11 : 0.04))
          grad1.addColorStop(1.0, root.cssRgba(g, 0.0))
          ctx.fillStyle = grad1
          ctx.fillRect(0, 0, w, h)

          // Subtle secondary upper-left ambient wash.
          var grad2 = ctx.createRadialGradient(w * 0.14, h * 0.08, 0, w * 0.14, h * 0.08, w * 0.55)
          grad2.addColorStop(0.0, root.cssRgba(g, dark ? 0.14 : 0.06))
          grad2.addColorStop(1.0, root.cssRgba(g, 0.0))
          ctx.fillStyle = grad2
          ctx.fillRect(0, 0, w, h)
        }

        ctx.restore()
      }
      Component.onCompleted: requestPaint()
    }

    Item {
      id: innerFrame
      anchors.fill: parent
      anchors.leftMargin: root.isRingMode ? 0 : 16
      anchors.rightMargin: root.isRingMode ? 0 : 16
      anchors.topMargin: root.isRingMode ? 0 : 14
      anchors.bottomMargin: root.isRingMode ? 0 : 14

      // ── Header Row ──
      Item {
        id: headerBar
        visible: !root.isRingMode
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: 24

        // Left: Icon + Title + Tier / Switcher or Live count
        Item {
          id: headerLeft
          anchors.left: parent.left
          anchors.right: windowCapsule.left
          anchors.rightMargin: 8
          anchors.verticalCenter: parent.verticalCenter
          height: 24

          Row {
            id: headerLeftRow
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: 7

            Image {
              width: 15
              height: 15
              anchors.verticalCenter: parent.verticalCenter
              source: root.isHeroMode && root.activeAgent
                ? root.providerIcon(root.activeAgent.id)
                : Qt.resolvedUrl("assets/doji.svg")
              sourceSize: Qt.size(30, 30)
              fillMode: Image.PreserveAspectFit
              layer.enabled: !root.useBrandColors
              layer.effect: ShaderEffect {
                property color tintColor: root.inkColor
                fragmentShader: Qt.resolvedUrl("shaders/logo-tint.frag.qsb")
              }
            }

            Text {
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: root.isHeroMode && root.activeAgent
                ? String(root.activeAgent.name || "")
                : "AI Agents"
              color: root.inkColor
              font.family: root.uiFont
              font.pixelSize: 13
              font.weight: Font.DemiBold
              font.letterSpacing: 0
            }

            // Tier subtitle in Hero mode ("· Pro")
            Text {
              visible: root.isHeroMode && root.activeAgent !== null && String(root.activeAgent.tier || "") !== ""
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: root.activeAgent ? ("· " + String(root.activeAgent.tier || "")) : ""
              color: root.mutedColor
              font.family: root.uiFont
              font.pixelSize: 11
              font.weight: Font.Medium
            }

            // Multi-agent pager dots in Hero mode (click header to cycle)
            Row {
              visible: root.isHeroMode && (root.authedAgents || []).length > 1
              anchors.verticalCenter: parent.verticalCenter
              spacing: 3

              Repeater {
                model: Math.min(5, (root.authedAgents || []).length)
                Rectangle {
                  required property int index
                  readonly property bool isCurrent: index === root.activeAgentIndex
                  width: isCurrent ? 9 : 4
                  height: 4
                  radius: 2
                  color: isCurrent ? root.heroAccent : root.alpha(root.inkColor, 0.28)
                  Behavior on width { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                }
              }
            }

            // Live active badge in Overview mode ("• 3 active · used/left")
            Item {
              visible: !root.isHeroMode && (root.authedAgents || []).length > 0
              anchors.verticalCenter: parent.verticalCenter
              width: overviewActiveRow.implicitWidth
              height: 18

              Row {
                id: overviewActiveRow
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4

                Rectangle {
                  width: 6
                  height: 6
                  radius: 3
                  anchors.verticalCenter: parent.verticalCenter
                  color: (root.monochromeDark && !root.useBrandColors)
                    ? "#FFFFFF"
                    : (root.notchPitchBlack ? "#22C55E" : root.accentColor)
                }

                Text {
                  anchors.verticalCenter: parent.verticalCenter
                  textFormat: Text.PlainText
                  text: (root.authedAgents || []).length + " active · " + root.metricQualifierText()
                  color: overviewMetricMa.containsMouse ? root.inkColor : root.mutedColor
                  font.family: root.uiFont
                  font.pixelSize: 10
                  font.weight: Font.Medium
                  font.letterSpacing: 0
                }
              }

              MouseArea {
                id: overviewMetricMa
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton
                cursorShape: Qt.PointingHandCursor
                onClicked: root.toggleDisplayMode()
              }
            }
          }

          MouseArea {
            anchors.fill: headerLeftRow
            enabled: root.isHeroMode && (root.authedAgents || []).length > 1
            hoverEnabled: enabled
            acceptedButtons: Qt.LeftButton
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: root.cycleNextAgent()
          }
        }

        // Right: Unified segmented capsule switcher [ 5h | Weekly ]
        Rectangle {
          id: windowCapsule
          visible: (root.authedAgents || []).length > 0
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          width: capsuleRow.implicitWidth + 4
          height: 22
          radius: 11
          color: root.isDarkSurface
            ? Qt.rgba(0.0, 0.0, 0.0, 0.34)
            : Qt.rgba(0.0, 0.0, 0.0, 0.08)
          border.color: root.alpha(root.inkColor, root.isDarkSurface ? 0.14 : 0.12)
          border.width: 1

          Row {
            id: capsuleRow
            anchors.centerIn: parent
            spacing: 2

            Repeater {
              model: [
                { id: "session", label: "5h" },
                { id: "weekly", label: "Weekly" }
              ]

              Rectangle {
                required property var modelData
                readonly property bool selected: root.windowMode === modelData.id
                width: segTxt.implicitWidth + 14
                height: 18
                radius: 9
                color: selected
                  ? root.inkColor
                  : (segMa.containsMouse ? root.alpha(root.inkColor, 0.10) : "transparent")

                Behavior on color { ColorAnimation { duration: 140 } }

                Text {
                  id: segTxt
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: parent.modelData.label
                  color: parent.selected ? root.invertedInkColor : root.mutedColor
                  font.family: root.uiFont
                  font.pixelSize: 10
                  font.weight: parent.selected ? Font.Bold : Font.Medium
                  font.letterSpacing: 0
                }

                MouseArea {
                  id: segMa
                  anchors.fill: parent
                  hoverEnabled: true
                  acceptedButtons: Qt.LeftButton
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    root.windowModeSelected(parent.modelData.id)
                  }
                }
              }
            }
          }
        }
      }

      // ── Empty State ──
      Item {
        visible: (root.authedAgents || []).length === 0
        anchors.top: root.isRingMode ? parent.top : headerBar.bottom
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right

        Column {
          anchors.centerIn: parent
          spacing: 5

          Image {
            width: 22
            height: 22
            anchors.horizontalCenter: parent.horizontalCenter
            source: Qt.resolvedUrl("assets/doji.svg")
            sourceSize: Qt.size(44, 44)
            opacity: 0.6
            layer.enabled: true
            layer.effect: ShaderEffect {
              property color tintColor: root.inkColor
              fragmentShader: Qt.resolvedUrl("shaders/logo-tint.frag.qsb")
            }
          }

          Text {
            anchors.horizontalCenter: parent.horizontalCenter
            textFormat: Text.PlainText
            text: "No active AI agents"
            color: root.inkColor
            font.family: root.uiFont
            font.pixelSize: 12
            font.weight: Font.DemiBold
          }
          Text {
            anchors.horizontalCenter: parent.horizontalCenter
            textFormat: Text.PlainText
            text: "Click to refresh usage"
            color: root.mutedColor
            font.family: root.uiFont
            font.pixelSize: 10
          }
        }

        MouseArea {
          anchors.fill: parent
          acceptedButtons: Qt.LeftButton
          cursorShape: Qt.PointingHandCursor
          onClicked: root.refreshRequested()
        }
      }

      // ── HERO MODE ──
      // Release inactive display trees, delegates and effect textures.
      Loader {
        id: heroLoader
        objectName: "ai-hero-loader"
        active: root.visible && root.isHeroMode && root.activeAgent !== null
        anchors.top: headerBar.bottom
        anchors.topMargin: 10
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        sourceComponent: Item {
          id: heroView
          anchors.fill: parent
          readonly property var heroInfo: root.resolvedLimitInfo(root.activeAgent)
          readonly property string heroReset: root.activeResetTextFor(root.activeAgent)
          readonly property real heroDisplayPercent: heroInfo.available ? root.displayPercentFromUsed(heroInfo.percent) : 0
          readonly property string dotText: heroInfo.available ? (Math.round(heroDisplayPercent) + "%") : "—"
          readonly property real pctRatio: heroInfo.available ? root.clamp(heroDisplayPercent / 100.0, 0, 1) : 0
          readonly property color dotStatusColor: root.statusDotColor(heroInfo.percent, root.heroAccent)

          // Upper Telemetry Area: Dot-matrix Hero % + Status Pill + Token Readout
          Item {
            id: heroMetricArea
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 54

            // Left: Dot-matrix Percentage inside exact logical bounds
            Item {
              id: heroLeftGroup
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
              width: dotMatrixCanvas.logicalW
              height: dotMatrixCanvas.logicalH

              // 5x7 Circular Dot-Matrix LED Readout (native scene-graph dots)
              Item {
                id: dotMatrixCanvas
                x: 0
                y: 0
                readonly property string displayStr: heroView.dotText
                readonly property real pitch: 4.3
                readonly property real dotRadius: 1.58
                readonly property real charGap: 4.8
                readonly property var glyphs: ({
                  "0": ["01110", "10001", "10011", "10101", "11001", "10001", "01110"],
                  "1": ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
                  "2": ["01110", "10001", "00001", "00110", "01000", "10000", "11111"],
                  "3": ["01110", "10001", "00001", "00110", "00001", "10001", "01110"],
                  "4": ["00010", "00110", "01010", "10010", "11111", "00010", "00010"],
                  "5": ["11111", "10000", "11110", "00001", "00001", "10001", "01110"],
                  "6": ["01110", "10000", "10000", "11110", "10001", "10001", "01110"],
                  "7": ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
                  "8": ["01110", "10001", "10001", "01110", "10001", "10001", "01110"],
                  "9": ["01110", "10001", "10001", "01111", "00001", "00001", "01110"],
                  "%": ["11001", "11001", "00010", "00100", "01000", "10011", "10011"],
                  "—": ["00000", "00000", "00000", "11111", "00000", "00000", "00000"]
                })
                readonly property real logicalW: {
                  var n = Math.max(1, displayStr.length)
                  var cw = 4 * pitch + dotRadius * 2
                  return n * cw + (n - 1) * charGap + 4
                }
                readonly property real logicalH: 6 * pitch + dotRadius * 2 + 4
                readonly property color baseCol: heroView.heroInfo.available ? root.inkColor : root.mutedColor
                readonly property color glowCol: (root.monochromeDark && !root.useBrandColors) ? "#FFFFFF" : root.heroAccent
                readonly property var dots: {
                  var list = []
                  var str = displayStr
                  var cw = 4 * pitch + dotRadius * 2
                  var ox = 2 + dotRadius
                  var oy = 2 + dotRadius
                  for (var c = 0; c < str.length; c++) {
                    var ch = str.charAt(c)
                    var map = glyphs[ch] || glyphs["—"]
                    var isPct = (ch === "%")
                    for (var r = 0; r < 7; r++) {
                      var rowStr = map[r]
                      for (var col = 0; col < 5; col++) {
                        if (rowStr.charAt(col) !== "1") continue
                        list.push({
                          cx: ox + c * (cw + charGap) + col * pitch,
                          cy: oy + r * pitch,
                          dotAlpha: isPct ? 0.72 : 0.96,
                          glowAlpha: isPct ? 0.08 : 0.14
                        })
                      }
                    }
                  }
                  return list
                }

                width: logicalW
                height: logicalH

                Repeater {
                  model: dotMatrixCanvas.dots
                  delegate: Item {
                    x: modelData.cx - dotMatrixCanvas.dotRadius
                    y: modelData.cy - dotMatrixCanvas.dotRadius
                    width: dotMatrixCanvas.dotRadius * 2
                    height: dotMatrixCanvas.dotRadius * 2

                    Rectangle {
                      visible: root.isDarkSurface && heroView.heroInfo.available
                      anchors.centerIn: parent
                      width: dotMatrixCanvas.dotRadius * 3.7
                      height: dotMatrixCanvas.dotRadius * 3.7
                      radius: width / 2
                      color: root.alpha(dotMatrixCanvas.glowCol, modelData.glowAlpha)
                    }

                    Rectangle {
                      anchors.fill: parent
                      radius: dotMatrixCanvas.dotRadius
                      color: root.alpha(dotMatrixCanvas.baseCol, modelData.dotAlpha)
                    }
                  }
                }
              }

              MouseArea {
                anchors.fill: parent
                enabled: heroView.heroInfo.available
                hoverEnabled: enabled
                acceptedButtons: Qt.LeftButton
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: root.toggleDisplayMode()
              }
            }

            // Status / Reset Pill right beside Dot-Matrix Hero Number
            Rectangle {
              id: heroStatusPill
              anchors.left: heroLeftGroup.right
              anchors.leftMargin: 10
              anchors.bottom: heroLeftGroup.bottom
              anchors.bottomMargin: 2
              width: Math.min(parent.width - heroLeftGroup.width - heroTokensCol.width - 18, statusPillRow.implicitWidth + 14)
              height: 20
              radius: 10
              color: statusPillMa.containsMouse && heroView.heroInfo.available
                ? (root.isDarkSurface ? root.alpha(root.inkColor, 0.16) : root.alpha(root.inkColor, 0.12))
                : (root.isDarkSurface
                  ? root.alpha(root.inkColor, 0.10)
                  : root.alpha(root.inkColor, 0.07))
              border.color: root.alpha(root.inkColor, 0.14)
              border.width: 1

              Behavior on color { ColorAnimation { duration: 120 } }

              Row {
                id: statusPillRow
                anchors.centerIn: parent
                spacing: 5

                Rectangle {
                  width: 6
                  height: 6
                  radius: 3
                  anchors.verticalCenter: parent.verticalCenter
                  color: heroView.heroInfo.available ? heroView.dotStatusColor : root.mutedColor
                }

                Text {
                  anchors.verticalCenter: parent.verticalCenter
                  textFormat: Text.PlainText
                  text: heroView.heroInfo.available
                    ? (root.metricQualifierText() + " · " + (heroView.heroReset !== "" ? heroView.heroReset : root.activeWindowLabelFor(root.activeAgent)))
                    : heroView.heroInfo.emptyReason
                  color: root.inkColor
                  font.family: root.uiFont
                  font.pixelSize: 10
                  font.weight: Font.Medium
                  elide: Text.ElideRight
                }
              }

              MouseArea {
                id: statusPillMa
                anchors.fill: parent
                enabled: heroView.heroInfo.available
                hoverEnabled: enabled
                acceptedButtons: Qt.LeftButton
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: root.toggleDisplayMode()
              }
            }

            // Right: Secondary Telemetry (Tokens today / Balance)
            Column {
              id: heroTokensCol
              anchors.right: parent.right
              anchors.bottom: heroLeftGroup.bottom
              anchors.bottomMargin: 1
              spacing: 0

              readonly property real tokensToday: root.activeAgent ? Number(root.activeAgent.todayTokens || 0) : 0
              readonly property int promptsToday: root.activeAgent ? Number(root.activeAgent.todayPrompts || 0) : 0
              readonly property string bal: root.activeAgent ? String(root.activeAgent.balance || "") : ""

              Text {
                anchors.right: parent.right
                textFormat: Text.PlainText
                text: heroTokensCol.tokensToday > 0
                  ? (root.formatTokens(heroTokensCol.tokensToday) + " tok")
                  : (heroTokensCol.bal !== "" ? heroTokensCol.bal : root.activeWindowLabelFor(root.activeAgent))
                color: root.inkColor
                font.family: root.uiFont
                font.pixelSize: 12
                font.weight: Font.DemiBold
              }

              Text {
                anchors.right: parent.right
                textFormat: Text.PlainText
                text: heroTokensCol.tokensToday > 0
                  ? (heroTokensCol.promptsToday > 0 ? (heroTokensCol.promptsToday + " prompts") : "today")
                  : (heroTokensCol.bal !== "" ? "balance" : "limit window")
                color: root.mutedColor
                font.family: root.uiFont
                font.pixelSize: 10
              }
            }
          }

          // Bottom Visualization: Glowing Gradient Pill Bar with Tip Beacon (Mercedes-Benz / London inspired)
          Column {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            spacing: 5

            // Scale labels: 0 · 50 · 100
            Item {
              width: parent.width
              height: 11

              Text {
                anchors.left: parent.left
                textFormat: Text.PlainText
                text: "0"
                color: root.mutedColor
                opacity: 0.78
                font.family: root.uiFont
                font.pixelSize: 9
                font.weight: Font.Medium
              }
              Text {
                anchors.horizontalCenter: parent.horizontalCenter
                textFormat: Text.PlainText
                text: "50"
                color: root.mutedColor
                opacity: 0.78
                font.family: root.uiFont
                font.pixelSize: 9
                font.weight: Font.Medium
              }
              Text {
                anchors.right: parent.right
                textFormat: Text.PlainText
                text: "100"
                color: root.mutedColor
                opacity: 0.78
                font.family: root.uiFont
                font.pixelSize: 9
                font.weight: Font.Medium
              }
            }

            // Pill bar track + soft ambient aura + luminous gradient fill + tip beacon
            Item {
              id: heroBarContainer
              width: parent.width
              height: 16

              // Soft outer aura under active fill on dark surfaces
              Rectangle {
                visible: root.isDarkSurface && heroView.heroInfo.available && heroView.pctRatio > 0
                anchors.left: heroBarTrack.left
                anchors.verticalCenter: heroBarTrack.verticalCenter
                width: Math.min(heroBarTrack.width, heroBarFill.width + 4)
                height: 20
                radius: 10
                color: root.alpha(root.heroAccent, 0.22)
              }

              Rectangle {
                id: heroBarTrack
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                height: 14
                radius: 7
                color: root.alpha(root.inkColor, root.isDarkSurface ? 0.10 : 0.11)
                border.color: root.alpha(root.inkColor, root.isDarkSurface ? 0.08 : 0.09)
                border.width: 1

                // Subtle 50% midpoint hairline tick
                Rectangle {
                  anchors.horizontalCenter: parent.horizontalCenter
                  anchors.top: parent.top
                  anchors.bottom: parent.bottom
                  anchors.topMargin: 2
                  anchors.bottomMargin: 2
                  width: 1
                  color: root.alpha(root.inkColor, root.isDarkSurface ? 0.20 : 0.18)
                }

                // Luminous horizontal gradient fill
                Rectangle {
                  id: heroBarFill
                  visible: heroView.heroInfo.available && heroView.pctRatio > 0
                  anchors.left: parent.left
                  anchors.top: parent.top
                  anchors.bottom: parent.bottom
                  radius: height / 2
                  width: Math.max(height, parent.width * heroView.pctRatio)

                  gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: root.alpha(root.heroAccent, root.isDarkSurface ? 0.48 : 0.68) }
                    GradientStop { position: 0.68; color: root.heroAccent }
                    GradientStop {
                      position: 1.0
                      color: root.isDarkSurface
                        ? Qt.lighter(root.heroAccent, 1.28)
                        : root.heroAccent
                    }
                  }

                  Behavior on width { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

                  // Tip beacon outer soft halo
                  Rectangle {
                    visible: root.isDarkSurface && heroBarFill.width >= heroBarTrack.height
                    anchors.centerIn: heroTipDot
                    width: 12
                    height: 12
                    radius: 6
                    color: root.alpha(heroView.dotStatusColor, 0.34)
                  }

                  // Crisp circular tip bead at leading edge
                  Rectangle {
                    id: heroTipDot
                    visible: heroBarFill.width >= heroBarTrack.height
                    anchors.right: parent.right
                    anchors.rightMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    width: 6
                    height: 6
                    radius: 3
                    color: "#FFFFFF"
                    border.width: root.isDarkSurface ? 0 : 1
                    border.color: root.heroAccent
                  }
                }

                // Empty reason fallback when limit unavailable
                Text {
                  visible: !heroView.heroInfo.available
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: heroView.heroInfo.emptyReason
                  color: root.mutedColor
                  font.family: root.uiFont
                  font.pixelSize: 9
                }
              }
            }

            // Bottom metadata caption strip (Mercedes-Benz / London dual caption)
            Item {
              width: parent.width
              height: 12

              Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: root.activeWindowLabelFor(root.activeAgent)
                color: root.mutedColor
                opacity: 0.85
                font.family: root.uiFont
                font.pixelSize: 10
                font.weight: Font.Medium
              }

              Text {
                visible: heroView.heroInfo.available
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: Math.round(root.clamp(100 - heroView.heroDisplayPercent, 0, 100)) + "% " + (root.isLeftMode ? "used" : "left")
                color: root.mutedColor
                opacity: 0.85
                font.family: root.uiFont
                font.pixelSize: 10
                font.weight: Font.Medium
              }
            }
          }
        }
      }

      // ── SQUARE RING MODE (Segmented 270° Arc Gauge, 180×180) ──
      // Release inactive display trees, delegates and effect textures.
      Loader {
        id: ringLoader
        objectName: "ai-ring-loader"
        active: root.visible && root.isRingMode && root.activeAgent !== null
        anchors.fill: parent
        sourceComponent: Item {
          id: ringView
          anchors.fill: parent
          function repaintCanvases() {
            if (ringCanvas.visible) ringCanvas.requestPaint()
          }
          readonly property var ringInfo: root.resolvedLimitInfo(root.activeAgent)
          readonly property string ringResetShort: root.shortResetTextFor(root.activeAgent)
          readonly property real ringDisplayPercent: ringInfo.available ? root.displayPercentFromUsed(ringInfo.percent) : 0
          readonly property real pctRatio: ringInfo.available ? root.clamp(ringDisplayPercent / 100.0, 0, 1) : 0
          readonly property int ringSide: Math.max(132, Math.min(width, height) - 10)
          readonly property color heroNumColor: {
            if (!ringInfo.available) return root.mutedColor
            if (!root.isDarkSurface) return root.inkColor
            if (root.monochromeDark && !root.useBrandColors) return "#FFFFFF"
            var a = root.heroAccent
            return Qt.rgba(
              root.clamp(a.r * 0.18 + 0.82, 0, 1),
              root.clamp(a.g * 0.14 + 0.86, 0, 1),
              root.clamp(a.b * 0.14 + 0.86, 0, 1),
              1.0
            )
          }

          Canvas {
            id: ringCanvas
            anchors.centerIn: parent
            width: ringView.ringSide
            height: ringView.ringSide

            property real animatedRatio: ringView.pctRatio
            Behavior on animatedRatio { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }

            onAnimatedRatioChanged: if (visible) requestPaint()
            onWidthChanged: if (visible) requestPaint()
            onHeightChanged: if (visible) requestPaint()
            onVisibleChanged: if (visible) requestPaint()

            onPaint: {
              if (!visible) return
              root.drawSegmentedArcGauge(getContext("2d"), width, height, animatedRatio, root.heroAccent)
            }

            Component.onCompleted: requestPaint()
          }

          // Centered Hero Readout (large light numerals + superscript '%' + micro uppercase caption)
          Column {
            id: ringCenterCol
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: 2
            width: Math.max(96, ringView.ringSide - 34)
            spacing: 3

            // Hero tabular number + superscript '%' (click to toggle used / left)
            Item {
              anchors.horizontalCenter: parent.horizontalCenter
              width: ringNumRow.implicitWidth + 4
              height: ringNumRow.implicitHeight

              Row {
                id: ringNumRow
                anchors.centerIn: parent
                spacing: 1

                Text {
                  id: ringPctText
                  textFormat: Text.PlainText
                  text: ringView.ringInfo.available ? String(Math.round(ringView.ringDisplayPercent)) : "—"
                  color: ringView.heroNumColor
                  font.family: root.uiFont
                  font.pixelSize: 40
                  font.weight: Font.Light
                  font.letterSpacing: -1.4
                  font.features: ({ "tnum": 1 })
                }

                Text {
                  visible: ringView.ringInfo.available
                  anchors.top: ringPctText.top
                  anchors.topMargin: 8
                  textFormat: Text.PlainText
                  text: "%"
                  color: root.alpha(ringView.heroNumColor, 0.88)
                  font.family: root.uiFont
                  font.pixelSize: 15
                  font.weight: Font.Normal
                }
              }

              MouseArea {
                anchors.fill: parent
                enabled: ringView.ringInfo.available
                hoverEnabled: enabled
                acceptedButtons: Qt.LeftButton
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: root.toggleDisplayMode()
              }
            }

            // Micro uppercase monospace subtitle ("USED · 5H · 3H 25M", click to toggle 5h / Weekly)
            Item {
              anchors.horizontalCenter: parent.horizontalCenter
              width: Math.min(parent.width, ringSubText.implicitWidth + 6)
              height: 13

              Text {
                id: ringSubText
                anchors.centerIn: parent
                width: Math.min(implicitWidth, ringCenterCol.width)
                horizontalAlignment: Text.AlignHCenter
                textFormat: Text.PlainText
                text: {
                  if (!ringView.ringInfo.available) return String(ringView.ringInfo.emptyReason || "NO DATA").toUpperCase()
                  var qual = root.metricQualifierText().toUpperCase()
                  var win = root.windowMode === "weekly" ? "7D" : "5H"
                  var rst = ringView.ringResetShort !== "" ? (" · " + ringView.ringResetShort.toUpperCase()) : ""
                  return qual + " " + win + rst
                }
                color: ringSubMa.containsMouse ? root.inkColor : root.alpha(root.mutedColor, 0.85)
                font.family: root.monoFont
                font.pixelSize: 8
                font.weight: Font.Medium
                font.letterSpacing: 0.9
                elide: Text.ElideRight
              }

              MouseArea {
                id: ringSubMa
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  var nextWin = root.windowMode === "weekly" ? "session" : "weekly"
                  root.windowModeSelected(nextWin)
                }
              }
            }
          }

          // Bottom-gap Agent Identity & Pager (nestled cleanly in the open bottom of the 270° arc)
          Column {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 12
            spacing: 3

            Item {
              anchors.horizontalCenter: parent.horizontalCenter
              width: Math.min(130, ringAgentRow.implicitWidth + 8)
              height: 16

              Row {
                id: ringAgentRow
                anchors.centerIn: parent
                spacing: 4

                Image {
                  width: 11
                  height: 11
                  anchors.verticalCenter: parent.verticalCenter
                  source: root.activeAgent ? root.providerIcon(root.activeAgent.id) : Qt.resolvedUrl("assets/doji.svg")
                  sourceSize: Qt.size(22, 22)
                  fillMode: Image.PreserveAspectFit
                  layer.enabled: !root.useBrandColors
                  layer.effect: ShaderEffect {
                    property color tintColor: root.isDarkSurface ? root.heroAccent : root.inkColor
                    fragmentShader: Qt.resolvedUrl("shaders/logo-tint.frag.qsb")
                  }
                }

                Text {
                  anchors.verticalCenter: parent.verticalCenter
                  textFormat: Text.PlainText
                  text: root.activeAgent ? String(root.activeAgent.name || "") : ""
                  color: ringAgentMa.containsMouse
                    ? root.inkColor
                    : (root.isDarkSurface ? root.alpha(root.inkColor, 0.82) : root.inkColor)
                  font.family: root.uiFont
                  font.pixelSize: 10
                  font.weight: Font.DemiBold
                  elide: Text.ElideRight
                  maximumLineCount: 1
                  width: Math.min(implicitWidth, 108)
                }
              }

              MouseArea {
                id: ringAgentMa
                anchors.fill: parent
                enabled: (root.authedAgents || []).length > 1
                hoverEnabled: enabled
                acceptedButtons: Qt.LeftButton
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: root.cycleNextAgent()
              }
            }

            // Multi-agent pager dots
            Row {
              visible: (root.authedAgents || []).length > 1
              anchors.horizontalCenter: parent.horizontalCenter
              spacing: 3

              Repeater {
                model: Math.min(5, (root.authedAgents || []).length)
                Rectangle {
                  required property int index
                  readonly property bool isCurrent: index === root.activeAgentIndex
                  width: isCurrent ? 7 : 3.5
                  height: 3.5
                  radius: 1.75
                  color: isCurrent ? root.heroAccent : root.alpha(root.inkColor, 0.28)
                  Behavior on width { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                }
              }
            }
          }

          // Subtle hover-only top-right window switcher pill (5h / 7d)
          Rectangle {
            id: ringWindowPill
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.topMargin: 10
            anchors.rightMargin: 10
            width: ringWindowLabel.implicitWidth + 12
            height: 20
            radius: 10
            color: ringWinMa.containsMouse
              ? root.hoverBgColor
              : (root.isDarkSurface ? Qt.rgba(0.0, 0.0, 0.0, 0.42) : root.pillBgColor)
            border.width: 1
            border.color: root.alpha(root.inkColor, root.isDarkSurface ? 0.18 : 0.16)
            opacity: (root.hovered || ringWinMa.containsMouse) && !root.dragging && !root.resizing ? 1.0 : 0.0
            visible: opacity > 0.01

            Behavior on opacity { NumberAnimation { duration: 140 } }

            Text {
              id: ringWindowLabel
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: root.windowMode === "weekly" ? "7d" : "5h"
              color: root.inkColor
              font.family: root.uiFont
              font.pixelSize: 10
              font.weight: Font.DemiBold
            }

            MouseArea {
              id: ringWinMa
              anchors.fill: parent
              hoverEnabled: true
              acceptedButtons: Qt.LeftButton
              cursorShape: Qt.PointingHandCursor
              onClicked: {
                var nextWin = root.windowMode === "weekly" ? "session" : "weekly"
                root.windowModeSelected(nextWin)
              }
            }
          }
        }
      }

      // ── OVERVIEW / STACK MODE (Multi-Agent Ring Gauges adopting Ring Style) ──
      // Release inactive display trees, delegates and effect textures.
      Loader {
        id: stackLoader
        objectName: "ai-stack-loader"
        active: root.visible && root.isStackMode && (root.authedAgents || []).length > 0
        anchors.top: headerBar.bottom
        anchors.topMargin: 6
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        sourceComponent: Item {
          id: stackView
          anchors.fill: parent
          readonly property int agentCount: Math.max(1, (root.authedAgents || []).length)
          readonly property int gridCols: (agentCount <= 4 || width >= agentCount * 78)
            ? agentCount
            : Math.ceil(agentCount / 2)
          readonly property int gridRows: Math.max(1, Math.ceil(agentCount / Math.max(1, gridCols)))
          readonly property int cellGapX: gridCols >= 4 ? 4 : 8
          readonly property int cellGapY: gridRows > 1 ? 4 : 0
          readonly property real cellWidth: Math.max(56, Math.floor((width - (gridCols - 1) * cellGapX) / Math.max(1, gridCols)))
          readonly property real cellHeight: Math.max(54, Math.floor((height - (gridRows - 1) * cellGapY) / Math.max(1, gridRows)))
          readonly property bool showResetSubline: gridRows === 1 && cellHeight >= 96
          readonly property real captionReserve: showResetSubline ? 30 : 16
          readonly property real ringDiameter: Math.max(44, Math.min(cellWidth - 6, cellHeight - captionReserve))

          Grid {
            anchors.centerIn: parent
            columns: stackView.gridCols
            columnSpacing: stackView.cellGapX
            rowSpacing: stackView.cellGapY

            Repeater {
              model: root.authedAgents || []

              Rectangle {
                id: overviewCell
                required property int index
                required property var modelData
                readonly property var rowInfo: root.resolvedLimitInfo(modelData)
                readonly property bool rowAvailable: rowInfo.available
                readonly property real rowPct: rowInfo.percent
                readonly property real rowDisplayPct: rowAvailable ? root.displayPercentFromUsed(rowPct) : 0
                readonly property color rowAccent: root.accentFor(modelData.id, rowAvailable ? rowPct : -1)
                onRowAccentChanged: if (overviewRingCanvas.visible) overviewRingCanvas.requestPaint()
                readonly property real rowRatio: rowAvailable ? root.clamp(rowDisplayPct / 100.0, 0, 1) : 0
                readonly property string rowResetShort: root.shortResetTextFor(modelData)
                readonly property bool isSelected: root.activeAgent !== null && root.activeAgent.id === modelData.id

                width: stackView.cellWidth
                height: stackView.cellHeight
                radius: 12
                color: cellMa.containsMouse
                  ? root.alpha(root.inkColor, root.isDarkSurface ? 0.07 : 0.06)
                  : (isSelected ? root.alpha(rowAccent, root.isDarkSurface ? 0.08 : 0.06) : "transparent")
                border.width: isSelected ? 1 : 0
                border.color: root.alpha(rowAccent, root.isDarkSurface ? 0.28 : 0.22)

                Behavior on color { ColorAnimation { duration: 140 } }

                MouseArea {
                  id: cellMa
                  anchors.fill: parent
                  hoverEnabled: true
                  acceptedButtons: Qt.LeftButton
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.toolSelected(overviewCell.modelData.id)
                }

                Column {
                  anchors.centerIn: parent
                  width: parent.width - 4
                  spacing: stackView.showResetSubline ? 2 : 1

                  // Ring Gauge + Centered Icon & Tabular Percentage
                  Item {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: stackView.ringDiameter
                    height: stackView.ringDiameter

                    Canvas {
                      id: overviewRingCanvas
                      anchors.fill: parent

                      property real animatedRatio: overviewCell.rowRatio
                      Behavior on animatedRatio { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

                      onAnimatedRatioChanged: if (visible) requestPaint()
                      onWidthChanged: if (visible) requestPaint()
                      onHeightChanged: if (visible) requestPaint()
                      onVisibleChanged: if (visible) requestPaint()

                      Connections {
                        target: root
                        function onOverviewRingsRepaint() {
                          if (overviewRingCanvas.visible) overviewRingCanvas.requestPaint()
                        }
                      }

                      onPaint: {
                        if (!visible) return
                        root.drawRingGauge(getContext("2d"), width, height, animatedRatio, overviewCell.rowAccent, true)
                      }

                      Component.onCompleted: requestPaint()
                    }

                    // Centered inner ring readout: Provider Icon + Bold Tabular %
                    Column {
                      anchors.centerIn: parent
                      spacing: stackView.ringDiameter >= 80 ? 1 : 0

                      Image {
                        readonly property int iconPx: stackView.ringDiameter >= 84 ? 13 : (stackView.ringDiameter >= 66 ? 11 : 10)
                        width: iconPx
                        height: iconPx
                        anchors.horizontalCenter: parent.horizontalCenter
                        source: root.providerIcon(overviewCell.modelData.id)
                        sourceSize: Qt.size(iconPx * 2, iconPx * 2)
                        fillMode: Image.PreserveAspectFit
                        layer.enabled: !root.useBrandColors
                        layer.effect: ShaderEffect {
                          property color tintColor: root.isDarkSurface ? overviewCell.rowAccent : root.inkColor
                          fragmentShader: Qt.resolvedUrl("shaders/logo-tint.frag.qsb")
                        }
                      }

                      Item {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: overviewPctText.implicitWidth + 4
                        height: overviewPctText.implicitHeight

                        Text {
                          id: overviewPctText
                          anchors.centerIn: parent
                          textFormat: Text.PlainText
                          text: overviewCell.rowAvailable ? (Math.round(overviewCell.rowDisplayPct) + "%") : "—"
                          color: overviewCell.rowAvailable ? root.inkColor : root.mutedColor
                          font.family: root.uiFont
                          font.pixelSize: Math.max(12, Math.min(22, Math.round(stackView.ringDiameter * 0.22)))
                          font.weight: Font.Bold
                          font.letterSpacing: -0.4
                          font.features: ({ "tnum": 1 })
                        }

                        MouseArea {
                          anchors.fill: parent
                          enabled: overviewCell.rowAvailable
                          hoverEnabled: enabled
                          acceptedButtons: Qt.LeftButton
                          cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                          onClicked: root.toggleDisplayMode()
                        }
                      }
                    }
                  }

                  // Agent Name Caption
                  Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    textFormat: Text.PlainText
                    text: String(overviewCell.modelData.name || "")
                    color: cellMa.containsMouse
                      ? root.inkColor
                      : (overviewCell.isSelected && root.isDarkSurface ? overviewCell.rowAccent : root.inkColor)
                    font.family: root.uiFont
                    font.pixelSize: stackView.ringDiameter >= 80 ? 10 : 9
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    maximumLineCount: 1
                  }

                  // Compact Reset / Window Subline (1-row Overview)
                  Text {
                    visible: stackView.showResetSubline
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    textFormat: Text.PlainText
                    text: overviewCell.rowAvailable
                      ? (overviewCell.rowResetShort !== "" ? overviewCell.rowResetShort : (root.windowMode === "weekly" ? "7d" : "5h"))
                      : overviewCell.rowInfo.emptyReason
                    color: root.mutedColor
                    font.family: root.uiFont
                    font.pixelSize: 9
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                    maximumLineCount: 1
                  }
                }
              }
            }
          }
        }
      }
    }

    // --------------------------------------------------------- MASCOT MODE (344x344 Hardware Card)
    // Release inactive display trees, delegates and effect textures.
    Loader {
      id: mascotLoader
      objectName: "ai-mascot-loader"
      active: root.visible && root.isMascotMode
      anchors.fill: parent
      sourceComponent: Item {
        id: mascotView
        anchors.fill: parent
        function repaintCanvases() {
          if (mascotBackdropCanvas.visible) mascotBackdropCanvas.requestPaint()
          if (mascotAuraCanvas.visible) mascotAuraCanvas.requestPaint()
          if (mascotHeroCanvas.visible) mascotHeroCanvas.requestPaint()
        }
        // Self-contained dark hardware card backdrop (clipped to card radius)
        Canvas {
          id: mascotBackdropCanvas
          anchors.fill: parent
          visible: root.isMascotMode
          onWidthChanged: if (visible) requestPaint()
          onHeightChanged: if (visible) requestPaint()
          onVisibleChanged: if (visible) requestPaint()

          onPaint: {
            if (!visible) return
            var ctx = getContext("2d")
            if (!ctx) return
            var w = width
            var h = height
            if (w <= 4 || h <= 4) return
            var r = Math.max(0, Math.min(root.baseRadius - 1, Math.min(w, h) / 2))
            var pal = root.mascotPalette
            ctx.clearRect(0, 0, w, h)

            ctx.save()
            ctx.beginPath()
            ctx.moveTo(r, 0)
            ctx.lineTo(w - r, 0)
            ctx.arcTo(w, 0, w, r, r)
            ctx.lineTo(w, h - r)
            ctx.arcTo(w, h, w - r, h, r)
            ctx.lineTo(r, h)
            ctx.arcTo(0, h, 0, h - r, r)
            ctx.lineTo(0, r)
            ctx.arcTo(0, 0, r, 0, r)
            ctx.closePath()
            ctx.clip()

            // 1. Base dark surface
            ctx.fillStyle = pal.bg
            ctx.fillRect(0, 0, w, h)

            // 2. Theme-specific surface texture
            if (pal.id === "emerald") {
              ctx.fillStyle = "rgba(52, 211, 153, 0.055)"
              var step = 16
              for (var gy = 10; gy < h; gy += step) {
                for (var gx = 10; gx < w; gx += step) {
                  ctx.fillRect(gx, gy, 1.5, 1.5)
                }
              }
            } else if (pal.id === "obsidian") {
              var diag = ctx.createLinearGradient(0, 0, w, h)
              diag.addColorStop(0.0, "rgba(255,255,255,0.035)")
              diag.addColorStop(0.48, "rgba(255,255,255,0.0)")
              diag.addColorStop(0.54, "rgba(255,255,255,0.04)")
              diag.addColorStop(1.0, "rgba(255,255,255,0.01)")
              ctx.fillStyle = diag
              ctx.fillRect(0, 0, w, h)
            } else if (pal.id === "ultraviolet") {
              var uvWash = ctx.createRadialGradient(w * 0.5, h * 0.36, 0, w * 0.5, h * 0.36, w * 0.62)
              uvWash.addColorStop(0.0, "rgba(139, 92, 246, 0.11)")
              uvWash.addColorStop(1.0, "rgba(139, 92, 246, 0.0)")
              ctx.fillStyle = uvWash
              ctx.fillRect(0, 0, w, h)
            }

            // 3. Bottom-center radial ambient glow
            var bgCol = Qt.color(pal.bottomGlow)
            var midCol = Qt.color(pal.bottomGlowMid)
            var bGrad = ctx.createRadialGradient(w * 0.5, h * 1.06, 4, w * 0.5, h * 1.02, w * 0.72)
            bGrad.addColorStop(0.0, root.cssRgba(midCol, pal.id === "obsidian" ? 0.14 : 0.48))
            bGrad.addColorStop(0.42, root.cssRgba(bgCol, pal.id === "obsidian" ? 0.05 : 0.22))
            bGrad.addColorStop(1.0, root.cssRgba(bgCol, 0.0))
            ctx.fillStyle = bGrad
            ctx.fillRect(0, 0, w, h)

            // 4. Crisp inner perimeter rim
            ctx.beginPath()
            ctx.moveTo(r, 0.5)
            ctx.lineTo(w - r, 0.5)
            ctx.arcTo(w - 0.5, 0.5, w - 0.5, r, r)
            ctx.lineTo(w - 0.5, h - r)
            ctx.arcTo(w - 0.5, h - 0.5, w - r, h - 0.5, r)
            ctx.lineTo(r, h - 0.5)
            ctx.arcTo(0.5, h - 0.5, 0.5, h - r, r)
            ctx.lineTo(0.5, r)
            ctx.arcTo(0.5, 0.5, r, 0.5, r)
            ctx.closePath()
            ctx.lineWidth = 1.15
            ctx.strokeStyle = root.cssRgba(pal.rim, pal.rim.a)
            ctx.stroke()

            ctx.restore()
          }

          Component.onCompleted: if (visible) requestPaint()
        }

        // 1. Top Micro-Header Row (180×180 square widget scale)
        Item {
          id: mascotHeader
          anchors.top: parent.top
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.topMargin: 11
          anchors.leftMargin: 13
          anchors.rightMargin: 13
          height: 14

          Row {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: 5

            Rectangle {
              visible: root.mascotPalette.showHeaderDot || root.effectiveMascotMood !== "idle"
              width: 5
              height: 5
              radius: 2.5
              anchors.verticalCenter: parent.verticalCenter
              color: {
                var info = root.resolvedLimitInfo(root.activeAgent)
                if (info.available && info.percent >= 90 && !root.riseBarDark) return "#FF4D38"
                if (root.effectiveMascotMood === "waiting" && !root.riseBarDark) return "#FFB020"
                return root.mascotPalette.dotColor
              }
            }

            Text {
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: root.mascotHeaderLeftText()
              color: root.mascotPalette.headerLeftColor
              font.family: root.mascotPalette.headerMono ? root.monoFont : root.uiFont
              font.pixelSize: root.mascotPalette.headerMono ? 8.5 : 9.5
              font.weight: root.mascotPalette.headerMono ? Font.DemiBold : Font.Medium
              font.letterSpacing: root.mascotPalette.headerMono ? 0.6 : 0.0
              elide: Text.ElideRight
              maximumLineCount: 1
              width: Math.min(implicitWidth, 92)
            }
          }

          Text {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: root.mascotHeaderRightText()
            color: root.effectiveMascotMood !== "idle" ? root.mascotPalette.ledTop : root.mascotPalette.headerRightColor
            font.family: root.mascotPalette.headerMono ? root.monoFont : root.uiFont
            font.pixelSize: root.mascotPalette.headerMono ? 8.5 : 9.5
            font.weight: root.mascotPalette.headerMono ? Font.DemiBold : Font.Medium
            font.letterSpacing: root.mascotPalette.headerMono ? 0.5 : 0.0
            elide: Text.ElideRight
            maximumLineCount: 1
            width: Math.min(implicitWidth, 62)
            horizontalAlignment: Text.AlignRight
          }
        }

        // 2. Center Hero Mascot Housing (Recessed Well / Floating Aura + Touchbar Mascot)
        Item {
          id: mascotStage
          anchors.horizontalCenter: parent.horizontalCenter
          anchors.top: mascotHeader.bottom
          anchors.topMargin: 4
          width: 64
          height: 64

          Canvas {
            id: mascotAuraCanvas
            anchors.fill: parent
            visible: root.isMascotMode
            onWidthChanged: if (visible) requestPaint()
            onHeightChanged: if (visible) requestPaint()
            onVisibleChanged: if (visible) requestPaint()

            onPaint: {
              if (!visible) return
              var ctx = getContext("2d")
              if (!ctx) return
              var w = width
              var h = height
              if (w <= 4 || h <= 4) return
              var cx = w * 0.5
              var cy = h * 0.5
              var pal = root.mascotPalette
              var innerC = Qt.color(pal.haloInner)
              var outerC = Qt.color(pal.haloOuter)
              ctx.clearRect(0, 0, w, h)

              // Recessed dark circular well (Ember)
              if (pal.recessedWell) {
                var wellR = Math.min(w, h) * 0.44
                ctx.beginPath()
                ctx.arc(cx, cy, wellR, 0, Math.PI * 2)
                ctx.fillStyle = "rgba(6, 4, 3, 0.72)"
                ctx.fill()
                ctx.lineWidth = 1.0
                ctx.strokeStyle = "rgba(255, 160, 90, 0.16)"
                ctx.stroke()
              }

              // Soft radial mascot aura
              var auraR = Math.min(w, h) * 0.49
              var grad = ctx.createRadialGradient(cx, cy, 2, cx, cy, auraR)
              grad.addColorStop(0.0, root.cssRgba(innerC, pal.id === "obsidian" ? 0.24 : 0.36))
              grad.addColorStop(0.55, root.cssRgba(outerC, pal.id === "obsidian" ? 0.10 : 0.16))
              grad.addColorStop(1.0, root.cssRgba(outerC, 0.0))
              ctx.beginPath()
              ctx.arc(cx, cy, auraR, 0, Math.PI * 2)
              ctx.fillStyle = grad
              ctx.fill()
            }

            Component.onCompleted: if (visible) requestPaint()
          }

          Canvas {
            id: mascotHeroCanvas
            anchors.centerIn: parent
            width: 48
            height: 48
            antialiasing: true
            renderTarget: Canvas.FramebufferObject
            renderStrategy: Canvas.Cooperative

            property double animTime: 0

            onPaint: {
              var ctx = getContext("2d")
              if (!ctx) return
              Mascot.draw(ctx, width, height, {
                mood: root.effectiveMascotMood,
                t: animTime,
                style: root.mascotStyle,
                agent: root.mascotAgentKey,
                monochrome: root.useStealthMascot
              })
            }

            Component.onCompleted: if (root.isMascotMode) requestPaint()
          }

          Timer {
            id: mascotAnimTimer
            interval: root.effectiveMascotMood === "idle" ? 67 : 33
            repeat: true
            running: root.visible && root.isMascotMode
            onTriggered: {
              mascotHeroCanvas.animTime = (Date.now() - root._mascotMoodStartedMs) / 1000.0
              mascotHeroCanvas.requestPaint()
            }
          }

          MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
            cursorShape: Qt.PointingHandCursor
            onClicked: function(mouse) {
              if (mouse.button === Qt.MiddleButton) {
                root.cycleMascotPreview()
              } else {
                root.mascotStyleSelected(Mascot.nextStyle(root.mascotStyle))
              }
            }
          }
        }

        // 3. 4-Cell 5x7 Hardware Dot-Matrix LED Readout
        DotMatrixDisplay {
          id: mascotLed
          anchors.horizontalCenter: parent.horizontalCenter
          anchors.top: mascotStage.bottom
          anchors.topMargin: 5
          width: root.mascotPalette.recessedLed ? 154 : 148
          height: root.mascotPalette.recessedLed ? 42 : 36
          text: root.mascotLedText()
          litTopColor: root.mascotPalette.ledTop
          litBottomColor: root.mascotPalette.ledBottom
          unlitColor: root.mascotPalette.ledUnlit
          glowColor: root.mascotPalette.ledGlow
          recessedCapsule: root.mascotPalette.recessedLed
          capsuleColor: root.mascotPalette.ledCapsuleBg
          capsuleBorderColor: root.mascotPalette.ledCapsuleBorder
          capsuleRadius: 10
          onClicked: root.mascotReadoutSelected(root.mascotReadout === "percent" ? "timer" : "percent")
        }

        // 4. Bottom Dual-Pill Action Bar
        Rectangle {
          id: mascotActionTray
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.bottom: parent.bottom
          anchors.leftMargin: 10
          anchors.rightMargin: 10
          anchors.bottomMargin: 10
          height: root.mascotPalette.trayWrapped ? 28 : 25
          radius: height / 2
          color: root.mascotPalette.trayWrapped ? root.mascotPalette.trayBg : "transparent"
          border.width: root.mascotPalette.trayWrapped ? 1 : 0
          border.color: root.mascotPalette.trayBorder

          Row {
            anchors.fill: parent
            anchors.margins: root.mascotPalette.trayWrapped ? 2.5 : 0
            spacing: 5

            // Left wide secondary pill (Left-click: 5h <-> Weekly, Right-click: Used <-> Left)
            Rectangle {
              id: mascotSecPill
              width: Math.round((parent.width - parent.spacing) * 0.60)
              height: parent.height
              radius: height / 2
              color: secPillMa.containsMouse ? root.mascotPalette.secHover : root.mascotPalette.secBg
              border.width: 1
              border.color: root.mascotPalette.secBorder
              scale: secPillMa.pressed ? 0.97 : 1.0
              Behavior on scale { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }

              Text {
                anchors.centerIn: parent
                width: parent.width - 10
                horizontalAlignment: Text.AlignHCenter
                textFormat: Text.PlainText
                text: root.mascotLeftPillText()
                color: root.mascotPalette.secText
                font.family: root.uiFont
                font.pixelSize: 10
                font.weight: Font.Medium
                elide: Text.ElideRight
                maximumLineCount: 1
              }

              MouseArea {
                id: secPillMa
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor
                onClicked: function(mouse) {
                  if (mouse.button === Qt.RightButton) {
                    root.toggleDisplayMode()
                  } else {
                    root.windowModeSelected(root.windowMode === "weekly" ? "session" : "weekly")
                  }
                }
              }
            }

            // Right bright primary pill (Cycles next agent, or Syncs if 1 agent)
            Rectangle {
              id: mascotPriPill
              width: parent.width - parent.spacing - mascotSecPill.width
              height: parent.height
              radius: height / 2
              border.width: 0
              scale: priPillMa.pressed ? 0.96 : 1.0
              Behavior on scale { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }
              gradient: Gradient {
                GradientStop { position: 0.0; color: priPillMa.containsMouse ? root.mascotPalette.priHover : root.mascotPalette.priBgTop }
                GradientStop { position: 1.0; color: priPillMa.containsMouse ? root.mascotPalette.priHover : root.mascotPalette.priBgBot }
              }

              Text {
                anchors.centerIn: parent
                width: parent.width - 8
                horizontalAlignment: Text.AlignHCenter
                textFormat: Text.PlainText
                text: root.mascotRightPillText()
                color: root.mascotPalette.priText
                font.family: root.uiFont
                font.pixelSize: 10
                font.weight: Font.DemiBold
                elide: Text.ElideRight
                maximumLineCount: 1
              }

              MouseArea {
                id: priPillMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  if ((root.authedAgents || []).length > 1) {
                    root.cycleNextAgent()
                  } else {
                    root.refreshRequested()
                  }
                }
              }
            }
          }
        }
      }
    }
  }
}
