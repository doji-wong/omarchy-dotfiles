import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../modules"

// Persistent desktop widget for AI Usage, regulated by Omarchy Rise Bar Theme.qml.
// Sits on WlrLayer.Bottom (above wallpaper, below normal windows) and aligns
// symmetrically with the desktop widgets on the primary screen.
PanelWindow {
    id: widgetWindow
    required property var root

    readonly property var targetScreen: root.activePopupScreen || root.primaryScreen()
    screen: targetScreen

    visible: root.aiDesktopWidgetVisible && targetScreen !== null
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "omarchy-ai-usage-widget"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    readonly property string corner: root.aiDesktopWidgetCorner || "topRight"
    readonly property bool isTop: corner === "topRight" || corner === "topLeft"
    readonly property bool isRight: corner === "topRight" || corner === "bottomRight"
    readonly property int edgeMarginX: 11
    readonly property int topAlignedY: 62
    readonly property int bottomAlignedY: 16

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    property bool dragging: false
    property bool resizing: false
    property bool hasGuideX: false
    property int guideX: 0
    property bool hasGuideY: false
    property int guideY: 0
    property bool menuOpen: false
    property real menuX: 0
    property real menuY: 0
    property real grabOffsetX: 0
    property real grabOffsetY: 0
    property real dragX: 0
    property real dragY: 0
    readonly property real s: Math.max(0.75, Math.min(1.75, root.aiDesktopWidgetScale || 1.0))

    readonly property real presetX: isRight
        ? Math.max(edgeMarginX, width - card.width * s - edgeMarginX)
        : edgeMarginX
    readonly property real presetY: isTop
        ? topAlignedY
        : Math.max(topAlignedY, height - card.height * s - bottomAlignedY)
    readonly property bool hasCustomPos: root.aiDesktopWidgetX >= 0 && root.aiDesktopWidgetY >= 0

    mask: Region {
        x: (widgetWindow.dragging || widgetWindow.resizing || widgetWindow.menuOpen) ? 0 : Math.round(card.x)
        y: (widgetWindow.dragging || widgetWindow.resizing || widgetWindow.menuOpen) ? 0 : Math.round(card.y)
        width: (widgetWindow.dragging || widgetWindow.resizing || widgetWindow.menuOpen) ? widgetWindow.width : Math.round(card.width * widgetWindow.s)
        height: (widgetWindow.dragging || widgetWindow.resizing || widgetWindow.menuOpen) ? widgetWindow.height : Math.round(card.height * widgetWindow.s)
    }

    AgentsData {
        id: usage
    }

    readonly property var providers: usage.enabledProviders || []

    property string windowMode: "session" // "session" (5h) | "weekly" (7d)

    function alpha(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }
    function clamp(v, lo, hi) { return Math.max(lo, Math.min(hi, v)) }

    function isAgentAuthed(p) {
        if (!p || p.ready === false) return false
        var status = String(p.usageStatusText || "").toLowerCase()
        if (status.indexOf("auth") !== -1 || status.indexOf("login") !== -1 || status.indexOf("unavailable") !== -1) return false
        var hasLimits = p.limits && p.limits.length > 0
        var hasBalance = !!p.balance
        var hasStats = Number(p.todayTotalTokens || 0) > 0 || Number(p.totalPrompts || 0) > 0
        return hasLimits || hasBalance || hasStats
    }

    readonly property var authedAgents: {
        var list = []
        for (var i = 0; i < providers.length; i++) {
            var p = providers[i]
            if (!isAgentAuthed(p)) continue
            var sLim = p.sessionLimit
            var wLim = p.weeklyLimit
            var sPct = (sLim && sLim.percent >= 0) ? sLim.percent : -1
            var wPct = (wLim && wLim.percent >= 0) ? wLim.percent : -1
            list.push({
                provider: p,
                id: String(p.providerId || p.agentId || p.id || ""),
                name: shortProviderName(String(p.providerName || p.name || p.id || "")),
                tier: String(p.tierLabel || "Pro"),
                sessionLimit: sLim,
                weeklyLimit: wLim,
                sessionPercent: sPct,
                weeklyPercent: wPct,
                todayTokens: Number(p.todayTotalTokens || 0),
                todayPrompts: Number(p.todayPrompts || 0),
                balance: p.balance || ""
            })
        }
        return list
    }

    readonly property var activeAgent: {
        if (authedAgents.length === 0) return null
        var tool = String(root.aiTool || "").toLowerCase()
        if (tool !== "" && tool !== "__overview__") {
            for (var i = 0; i < authedAgents.length; i++) {
                var id = authedAgents[i].id.toLowerCase()
                if (id === tool || id.indexOf(tool) >= 0 || tool.indexOf(id) >= 0)
                    return authedAgents[i]
            }
        }
        return authedAgents[0]
    }

    function shortProviderName(name) {
        if (name === "Claude Code") return "Claude"
        return name
    }

    function providerIcon(id) {
        var s = String(id || "").toLowerCase()
        if (s.indexOf("antigravity") >= 0) return Qt.resolvedUrl("../assets/antigravity.svg")
        if (s.indexOf("claude") >= 0) return Qt.resolvedUrl("../assets/claude.svg")
        if (s.indexOf("codex") >= 0) return Qt.resolvedUrl("../assets/codex.svg")
        if (s.indexOf("fireworks") >= 0) return Qt.resolvedUrl("../assets/fireworks.svg")
        return Qt.resolvedUrl("../assets/doji.svg")
    }

    function providerBrandColor(id) {
        var s = String(id || "").toLowerCase()
        if (s.indexOf("antigravity") >= 0) return "#0066FF"
        if (s.indexOf("claude") >= 0) return "#FF5500"
        if (s.indexOf("codex") >= 0) return "#D0FF00"
        if (s.indexOf("fireworks") >= 0) return "#FFAE00"
        return root.panelAccent
    }

    function accentFor(id) {
        if (root.aiDesktopWidgetUseBrandColors) return providerBrandColor(id)
        if (widgetWindow.useDark || widgetWindow.useGlass) return "#FFFFFF"
        return root.panelAccent
    }

    function activeLimitFor(agent) {
        if (!agent) return null
        if (windowMode === "weekly" && agent.weeklyLimit && agent.weeklyPercent >= 0) return agent.weeklyLimit
        if (agent.sessionLimit && agent.sessionPercent >= 0) return agent.sessionLimit
        if (agent.weeklyLimit && agent.weeklyPercent >= 0) return agent.weeklyLimit
        return null
    }

    function activePercentFor(agent) {
        var lim = activeLimitFor(agent)
        if (!lim || lim.percent < 0) return 0
        var raw = Number(lim.percent)
        return clamp(raw <= 1.0 ? raw * 100.0 : raw, 0, 100)
    }

    function activeResetTextFor(agent) {
        var lim = activeLimitFor(agent)
        if (!lim || !lim.resetsAt) return ""
        return usage.formatTimeRemaining(lim.resetsAt)
    }

    function formatTokens(n) {
        var val = Number(n || 0)
        if (val >= 1000000) return (val / 1000000).toFixed(1) + "M"
        if (val >= 1000) return (val / 1000).toFixed(1) + "k"
        return String(Math.round(val))
    }

    function cycleCorner() {
        var order = ["topRight", "bottomRight", "bottomLeft", "topLeft"]
        var idx = order.indexOf(corner)
        root.aiDesktopWidgetX = -1
        root.aiDesktopWidgetY = -1
        root.aiDesktopWidgetCorner = order[(idx + 1) % order.length]
    }

    readonly property bool isHeroMode: root.aiDesktopWidgetMode !== "stack"
    readonly property color heroAccent: activeAgent ? accentFor(activeAgent.id) : root.panelAccent

    // Sync theme, radius, snap, & lock state from Desktop Widgets Control Panel (~/.local/state/omarchy/desktop-widgets.json)
    property string widgetGlassTheme: "auto" // "auto" | "dark" | "light"
    property bool widgetsLocked: false
    property int widgetCornerRadius: 24
    property bool snapAlign: true
    property var otherWidgetRects: []

    function clearSnapGuides() {
        hasGuideX = false
        hasGuideY = false
    }

    function snapPosition(rawX, rawY, w, h) {
        if (!snapAlign) {
            clearSnapGuides()
            return { x: rawX, y: rawY }
        }
        var threshold = 12
        var gap = 16
        var xCandidates = [
            { pos: 16, guide: 16 },
            { pos: 28, guide: 28 },
            { pos: widgetWindow.width - w - 16, guide: widgetWindow.width - 16 },
            { pos: widgetWindow.width - w - 28, guide: widgetWindow.width - 28 },
            { pos: (widgetWindow.width - w) / 2, guide: widgetWindow.width / 2 }
        ]
        var yCandidates = [
            { pos: 68, guide: 68 },
            { pos: 16, guide: 16 },
            { pos: widgetWindow.height - h - 16, guide: widgetWindow.height - 16 },
            { pos: widgetWindow.height - h - 28, guide: widgetWindow.height - 28 },
            { pos: (widgetWindow.height - h) / 2, guide: widgetWindow.height / 2 }
        ]
        for (var i = 0; i < otherWidgetRects.length; i++) {
            var o = otherWidgetRects[i]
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
        var bestX = rawX, bestDistX = threshold + 1, gx = 0, hx = false
        for (var xi = 0; xi < xCandidates.length; xi++) {
            var dx = Math.abs(rawX - xCandidates[xi].pos)
            if (dx < bestDistX) {
                bestDistX = dx
                bestX = xCandidates[xi].pos
                gx = Math.round(xCandidates[xi].guide)
                hx = true
            }
        }
        var bestY = rawY, bestDistY = threshold + 1, gy = 0, hy = false
        for (var yi = 0; yi < yCandidates.length; yi++) {
            var dy = Math.abs(rawY - yCandidates[yi].pos)
            if (dy < bestDistY) {
                bestDistY = dy
                bestY = yCandidates[yi].pos
                gy = Math.round(yCandidates[yi].guide)
                hy = true
            }
        }
        hasGuideX = hx
        guideX = gx
        hasGuideY = hy
        guideY = gy
        return { x: bestX, y: bestY }
    }

    Process { id: desktopWidgetsSaveProc }

    function setWidgetThemeMode(mode) {
        if (mode !== "auto" && mode !== "dark" && mode !== "light") return
        widgetWindow.widgetGlassTheme = mode
        var path = (Quickshell.env("HOME") || "") + "/.local/state/omarchy/desktop-widgets.json"
        var py = "import json, pathlib; p = pathlib.Path(" + JSON.stringify(path) + "); "
               + "data = json.loads(p.read_text()) if p.exists() else {}; "
               + "data['glassTheme'] = " + JSON.stringify(mode) + "; "
               + "p.parent.mkdir(parents=True, exist_ok=True); "
               + "p.write_text(json.dumps(data, indent=2) + '\\n')"
        desktopWidgetsSaveProc.command = ["python3", "-c", py]
        desktopWidgetsSaveProc.running = false
        desktopWidgetsSaveProc.running = true
    }

    FileView {
        id: desktopWidgetsStateFile
        path: (Quickshell.env("HOME") || "") + "/.local/state/omarchy/desktop-widgets.json"
        watchChanges: true
        printErrors: false
        onFileChanged: {
            reload()
            watchChanges = false
            watchChanges = true
        }
        onLoaded: {
            try {
                var parsed = JSON.parse(text())
                if (parsed.glassTheme === "auto" || parsed.glassTheme === "dark" || parsed.glassTheme === "light") {
                    widgetWindow.widgetGlassTheme = parsed.glassTheme
                }
                if (typeof parsed.widgetsLocked === "boolean") {
                    widgetWindow.widgetsLocked = parsed.widgetsLocked
                }
                if (typeof parsed.widgetRadius === "number" && isFinite(parsed.widgetRadius)) {
                    widgetWindow.widgetCornerRadius = Math.max(0, Math.min(36, Math.round(parsed.widgetRadius)))
                }
                if (typeof parsed.snapAlign === "boolean") {
                    widgetWindow.snapAlign = parsed.snapAlign
                }
                var rects = []
                var scrName = widgetWindow.targetScreen ? widgetWindow.targetScreen.name : ""
                if (parsed.clockVisible !== false && parsed.clock && (!scrName || parsed.clock.screen === scrName)) {
                    var cs = Number(parsed.clockScale) || 1.0
                    var cw = Math.round((parsed.clockStyle === "hybrid" ? 344 : 180) * cs)
                    rects.push({ x: parsed.clock.x, y: parsed.clock.y, w: cw, h: Math.round(180 * cs) })
                }
                if (parsed.calendarVisible !== false && parsed.calendar && (!scrName || parsed.calendar.screen === scrName)) {
                    var cals = Number(parsed.calendarScale) || 1.0
                    var calw = Math.round((parsed.calendarStyle === "extended" ? 344 : 180) * cals)
                    rects.push({ x: parsed.calendar.x, y: parsed.calendar.y, w: calw, h: Math.round(180 * cals) })
                }
                if (parsed.githubVisible !== false && parsed.github && (!scrName || parsed.github.screen === scrName)) {
                    var gs = Number(parsed.githubScale) || 1.0
                    var gw = Math.round((parsed.githubStyle === "minimal" ? 180 : 344) * gs)
                    rects.push({ x: parsed.github.x, y: parsed.github.y, w: gw, h: Math.round(180 * gs) })
                }
                if (parsed.weatherVisible !== false && parsed.weather && (!scrName || parsed.weather.screen === scrName)) {
                    var ws = Number(parsed.weatherScale) || 1.0
                    var ww = Math.round((parsed.weatherStyle === "extended" ? 344 : 180) * ws)
                    rects.push({ x: parsed.weather.x, y: parsed.weather.y, w: ww, h: Math.round(180 * ws) })
                }
                widgetWindow.otherWidgetRects = rects
            } catch (e) {}
        }
    }

    Timer {
        interval: 1500
        running: widgetWindow.visible
        repeat: true
        onTriggered: desktopWidgetsStateFile.reload()
    }

    readonly property bool useGlass: {
        if (widgetGlassTheme === "light") return true
        if (widgetGlassTheme === "dark") return false
        return root.styleLiquidGlass
    }
    readonly property bool useDark: {
        if (widgetGlassTheme === "dark") return true
        if (widgetGlassTheme === "light") return false
        return root.styleDarkMode
    }
    readonly property bool useLightGlass: useGlass && !useDark

    readonly property color wInk: widgetGlassTheme === "auto" ? root.panelInk : "#FFFFFF"
    readonly property color wMuted: widgetGlassTheme === "auto" ? root.panelMuted : Qt.rgba(1, 1, 1, 0.70)
    readonly property color wSep: widgetGlassTheme === "auto" ? root.panelSep : Qt.rgba(1, 1, 1, 0.20)
    readonly property color wFillIdle: widgetGlassTheme === "auto"
        ? root.panelFillIdle
        : (widgetGlassTheme === "light" ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.08))
    readonly property color wFillHover: widgetGlassTheme === "auto"
        ? root.panelFillHover
        : (widgetGlassTheme === "light" ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(1, 1, 1, 0.16))

    // ── Main Bento Card (Theme-Regulated, Draggable & Resizable) ──
    Rectangle {
        id: card
        width: 344
        height: 180
        clip: true
        transformOrigin: Item.TopLeft
        scale: widgetWindow.s
        x: Math.round(widgetWindow.clamp(
            widgetWindow.dragging ? widgetWindow.dragX : (widgetWindow.hasCustomPos ? root.aiDesktopWidgetX : widgetWindow.presetX),
            0, Math.max(0, widgetWindow.width - width * widgetWindow.s)))
        y: Math.round(widgetWindow.clamp(
            widgetWindow.dragging ? widgetWindow.dragY : (widgetWindow.hasCustomPos ? root.aiDesktopWidgetY : widgetWindow.presetY),
            0, Math.max(0, widgetWindow.height - height * widgetWindow.s)))
        radius: widgetWindow.widgetCornerRadius

        HoverHandler { id: cardHover }
        color: {
            if (widgetWindow.widgetGlassTheme === "light") {
                return Qt.rgba(1, 1, 1, widgetWindow.dragging ? 0.26 : 0.14)
            }
            if (widgetWindow.widgetGlassTheme === "dark") {
                return widgetWindow.dragging ? Qt.rgba(0.12, 0.12, 0.14, 0.78) : Qt.rgba(0.11, 0.11, 0.13, 0.62)
            }
            if (root.styleLiquidGlass) {
                var baseAlpha = root.styleDarkMode
                    ? Math.max(0.46, root.dockGlassOpacity + 0.22)
                    : Math.max(0.20, root.dockGlassOpacity)
                var a = widgetWindow.dragging ? Math.min(0.78, baseAlpha + 0.14) : baseAlpha
                return root.styleDarkMode
                    ? Qt.rgba(0.11, 0.11, 0.13, a)
                    : Qt.rgba(root.glassTint.r, root.glassTint.g, root.glassTint.b, a)
            }
            if (root.styleDarkMode) {
                return widgetWindow.dragging ? Qt.rgba(0.12, 0.12, 0.14, 0.78) : Qt.rgba(0.11, 0.11, 0.13, 0.62)
            }
            return widgetWindow.dragging ? Qt.lighter(root.panelBg, 1.06) : root.panelBg
        }
        border.color: widgetWindow.useDark
            ? Qt.rgba(1, 1, 1, 0.14)
            : (widgetWindow.useGlass ? Qt.rgba(0, 0, 0, 0.14) : root.panelBorder)
        border.width: widgetWindow.widgetGlassTheme === "auto" ? root.panelBorderW : 1

        Behavior on height {
            NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
        }

        // Card-wide drag surface (behind interactive controls)
        MouseArea {
            id: dragArea
            anchors.fill: parent
            hoverEnabled: true
            preventStealing: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: widgetWindow.widgetsLocked
                ? Qt.ArrowCursor
                : (widgetWindow.dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor)

            onPressed: function(mouse) {
                if (mouse.button === Qt.RightButton) {
                    var pt = mapToItem(null, mouse.x, mouse.y)
                    var mw = 204
                    var mh = 390
                    widgetWindow.menuX = widgetWindow.clamp(pt.x, 8, Math.max(8, widgetWindow.width - mw - 8))
                    widgetWindow.menuY = widgetWindow.clamp(pt.y, 8, Math.max(8, widgetWindow.height - mh - 8))
                    widgetWindow.menuOpen = true
                    return
                }
                if (widgetWindow.widgetsLocked) return
                var scenePos = mapToItem(null, mouse.x, mouse.y)
                widgetWindow.grabOffsetX = scenePos.x - card.x
                widgetWindow.grabOffsetY = scenePos.y - card.y
                widgetWindow.dragX = card.x
                widgetWindow.dragY = card.y
                widgetWindow.dragging = true
            }
            onPositionChanged: function(mouse) {
                if (!widgetWindow.dragging) return
                var scenePos = mapToItem(null, mouse.x, mouse.y)
                var sw = card.width * widgetWindow.s
                var sh = card.height * widgetWindow.s
                var snapped = widgetWindow.snapPosition(scenePos.x - widgetWindow.grabOffsetX, scenePos.y - widgetWindow.grabOffsetY, sw, sh)
                widgetWindow.dragX = widgetWindow.clamp(snapped.x, 0, Math.max(0, widgetWindow.width - sw))
                widgetWindow.dragY = widgetWindow.clamp(snapped.y, 0, Math.max(0, widgetWindow.height - sh))
            }
            onReleased: {
                if (!widgetWindow.dragging) return
                widgetWindow.dragging = false
                widgetWindow.clearSnapGuides()
                root.aiDesktopWidgetX = Math.round(widgetWindow.dragX)
                root.aiDesktopWidgetY = Math.round(widgetWindow.dragY)
            }
            onCanceled: {
                widgetWindow.dragging = false
                widgetWindow.clearSnapGuides()
            }
        }

        // Liquid Glass specular sheen
        Rectangle {
            anchors.fill: parent
            anchors.margins: 1
            radius: Math.max(0, parent.radius - 1)
            visible: widgetWindow.useGlass
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, widgetWindow.useLightGlass ? 0.22 : 0.06) }
                GradientStop { position: 0.45; color: Qt.rgba(1, 1, 1, widgetWindow.useLightGlass ? 0.05 : 0.0) }
                GradientStop { position: 1.0; color: widgetWindow.useLightGlass ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(1, 1, 1, 0.02) }
            }
        }

        // Crisp 1px specular inner rim in Liquid Glass mode
        Rectangle {
            anchors.fill: parent
            anchors.margins: 1
            radius: Math.max(0, parent.radius - 1)
            visible: widgetWindow.useGlass
            color: "transparent"
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, widgetWindow.useLightGlass ? 0.42 : 0.16)
        }

        Column {
            id: contentCol
            anchors {
                verticalCenter: parent.verticalCenter
                left: parent.left
                right: parent.right
                leftMargin: 16
                rightMargin: 16
            }
            spacing: widgetWindow.isHeroMode ? 8 : 6

            // ── Header Row ──
            Item {
                width: parent.width
                height: 22

                Row {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 7

                    Image {
                        width: 16
                        height: 16
                        anchors.verticalCenter: parent.verticalCenter
                        source: widgetWindow.isHeroMode && widgetWindow.activeAgent
                            ? widgetWindow.providerIcon(widgetWindow.activeAgent.id)
                            : Qt.resolvedUrl("../assets/doji.svg")
                        sourceSize: Qt.size(32, 32)
                        fillMode: Image.PreserveAspectFit
                        layer.enabled: !root.aiDesktopWidgetUseBrandColors
                        layer.effect: ShaderEffect {
                            property color tintColor: widgetWindow.wInk
                            fragmentShader: Qt.resolvedUrl("../shaders/logo-tint.frag.qsb")
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: widgetWindow.isHeroMode && widgetWindow.activeAgent
                            ? widgetWindow.activeAgent.name.toUpperCase()
                            : "AI USAGE"
                        color: widgetWindow.wInk
                        font.family: root.mono
                        font.pixelSize: 11
                        font.letterSpacing: 1.4
                        font.bold: true
                    }

                    Rectangle {
                        visible: widgetWindow.isHeroMode && widgetWindow.activeAgent && widgetWindow.activeAgent.tier !== ""
                        anchors.verticalCenter: parent.verticalCenter
                        width: tierTxt.implicitWidth + 8
                        height: 16
                        radius: 4
                        color: widgetWindow.wFillIdle
                        border.color: widgetWindow.wSep
                        border.width: 1

                        Text {
                            id: tierTxt
                            anchors.centerIn: parent
                            text: widgetWindow.activeAgent ? widgetWindow.activeAgent.tier : ""
                            color: widgetWindow.wMuted
                            font.family: root.mono
                            font.pixelSize: 9
                            font.bold: true
                        }
                    }
                }

                // Clean 5h / 7d window pills in the header right
                Row {
                    visible: widgetWindow.isHeroMode && widgetWindow.activeAgent !== null
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4

                    Repeater {
                        model: [
                            { id: "session", label: "5h" },
                            { id: "weekly", label: "7d" }
                        ]

                        Rectangle {
                            required property var modelData
                            readonly property bool selected: widgetWindow.windowMode === modelData.id
                            width: hdrWinTxt.implicitWidth + 12
                            height: 18
                            radius: 5
                            color: selected
                                ? widgetWindow.alpha(widgetWindow.heroAccent, 0.20)
                                : (hdrWinMa.containsMouse ? widgetWindow.wFillHover : widgetWindow.wFillIdle)
                            border.color: selected ? widgetWindow.heroAccent : widgetWindow.wSep
                            border.width: 1

                            Text {
                                id: hdrWinTxt
                                anchors.centerIn: parent
                                text: parent.modelData.label
                                color: parent.selected ? widgetWindow.heroAccent : widgetWindow.wMuted
                                font.family: root.mono
                                font.pixelSize: 9
                                font.bold: parent.selected
                            }

                            MouseArea {
                                id: hdrWinMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: widgetWindow.windowMode = parent.modelData.id
                            }
                        }
                    }
                }
            }

            // ── Empty State (if no authenticated providers) ──
            Item {
                visible: widgetWindow.authedAgents.length === 0
                width: parent.width
                height: 76

                Column {
                    anchors.centerIn: parent
                    spacing: 4

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "NO ACTIVE AI AGENTS"
                        color: widgetWindow.wMuted
                        font.family: root.mono
                        font.pixelSize: 11
                        font.bold: true
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "Click ↗ to inspect or refresh"
                        color: widgetWindow.wMuted
                        font.family: root.mono
                        font.pixelSize: 9
                    }
                }
            }

            // ── HERO MODE ──
            Column {
                visible: widgetWindow.isHeroMode && widgetWindow.activeAgent !== null
                width: parent.width
                spacing: 10

                // Hero Metric + Tokens Today
                Item {
                    width: parent.width
                    height: 48

                    Column {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 1

                        Text {
                            text: Math.round(widgetWindow.activePercentFor(widgetWindow.activeAgent)) + "%"
                            color: widgetWindow.wInk
                            font.family: root.mono
                            font.pixelSize: 32
                            font.bold: true
                        }

                        Row {
                            spacing: 5
                            Text {
                                text: widgetWindow.windowMode === "weekly" ? "WEEKLY" : "SESSION"
                                color: widgetWindow.heroAccent
                                font.family: root.mono
                                font.pixelSize: 9
                                font.letterSpacing: 0.8
                                font.bold: true
                            }
                            Text {
                                visible: widgetWindow.activeResetTextFor(widgetWindow.activeAgent) !== ""
                                text: "• " + widgetWindow.activeResetTextFor(widgetWindow.activeAgent)
                                color: widgetWindow.wMuted
                                font.family: root.mono
                                font.pixelSize: 9
                            }
                        }
                    }

                    Text {
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 2
                        visible: widgetWindow.activeAgent && widgetWindow.activeAgent.todayTokens > 0
                        text: widgetWindow.activeAgent
                            ? (widgetWindow.formatTokens(widgetWindow.activeAgent.todayTokens) + " tok today")
                            : ""
                        color: widgetWindow.wMuted
                        font.family: root.mono
                        font.pixelSize: 9
                    }
                }

                // ── 0 - 50 - 100 Vertical Tick-Bar Gauge ──
                Column {
                    width: parent.width
                    spacing: 2

                    // Scale labels
                    Item {
                        width: parent.width
                        height: 11

                        Text {
                            anchors.left: parent.left
                            text: "0"
                            color: widgetWindow.wMuted
                            font.family: root.mono
                            font.pixelSize: 9
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "50"
                            color: widgetWindow.wMuted
                            font.family: root.mono
                            font.pixelSize: 9
                        }
                        Text {
                            anchors.right: parent.right
                            text: "100"
                            color: widgetWindow.wMuted
                            font.family: root.mono
                            font.pixelSize: 9
                        }
                    }

                    // Tick grid + indicator needle + bottom accent strip
                    Item {
                        id: tickGauge
                        width: parent.width
                        height: 38

                        readonly property real pctRatio: widgetWindow.clamp(widgetWindow.activePercentFor(widgetWindow.activeAgent) / 100.0, 0, 1)
                        readonly property int tickCount: 25

                        Row {
                            anchors.fill: parent
                            anchors.bottomMargin: 6
                            spacing: (parent.width - tickGauge.tickCount * 4) / (tickGauge.tickCount - 1)

                            Repeater {
                                model: tickGauge.tickCount

                                Rectangle {
                                    required property int index
                                    readonly property real tickPos: (index + 0.5) / tickGauge.tickCount
                                    readonly property bool active: tickPos <= tickGauge.pctRatio && tickGauge.pctRatio > 0
                                    width: 4
                                    height: parent.height
                                    radius: 2
                                    color: active
                                        ? widgetWindow.heroAccent
                                        : widgetWindow.wFillIdle
                                    opacity: active ? (0.55 + 0.45 * (index / tickGauge.tickCount)) : 1.0

                                    Behavior on color { ColorAnimation { duration: 160 } }
                                }
                            }
                        }

                        // Leading-edge needle + bottom progress track
                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: 4
                            radius: 2
                            color: widgetWindow.wFillIdle

                            Rectangle {
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                radius: 2
                                width: parent.width * tickGauge.pctRatio
                                color: widgetWindow.heroAccent
                                Behavior on width { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                            }
                        }

                        // Crisp vertical needle at exact percentage
                        Rectangle {
                            visible: tickGauge.pctRatio > 0.01
                            x: Math.round(Math.max(0, Math.min(parent.width - 2, parent.width * tickGauge.pctRatio - 1)))
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            width: 2
                            radius: 1
                            color: widgetWindow.wInk
                            opacity: 0.9

                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.top: parent.top
                                anchors.topMargin: -2
                                width: 6
                                height: 6
                                radius: 3
                                color: widgetWindow.wInk
                            }
                        }
                    }
                }
            }

            // ── STACK MODE (Inspired by Multi-Item List & Storage Bento Cards) ──
            Column {
                visible: !widgetWindow.isHeroMode && widgetWindow.authedAgents.length > 0
                width: parent.width
                spacing: 5

                Repeater {
                    model: widgetWindow.authedAgents

                    Rectangle {
                        id: stackRow
                        required property var modelData
                        readonly property color rowAccent: widgetWindow.accentFor(modelData.id)
                        readonly property real rowPct: widgetWindow.activePercentFor(modelData)
                        readonly property string rowReset: widgetWindow.activeResetTextFor(modelData)

                        width: parent.width
                        height: Math.max(30, Math.min(44, Math.floor((128 - (widgetWindow.authedAgents.length - 1) * 5) / Math.max(1, widgetWindow.authedAgents.length))))
                        radius: 10
                        color: rowMa.containsMouse ? widgetWindow.wFillHover : widgetWindow.wFillIdle
                        border.color: (widgetWindow.activeAgent && widgetWindow.activeAgent.id === modelData.id)
                            ? widgetWindow.alpha(rowAccent, 0.55)
                            : widgetWindow.wSep
                        border.width: 1

                        Column {
                            anchors {
                                fill: parent
                                leftMargin: 10
                                rightMargin: 10
                                topMargin: 7
                                bottomMargin: 7
                            }
                            spacing: 5

                            Item {
                                width: parent.width
                                height: 16

                                Row {
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 6

                                    Image {
                                        width: 13
                                        height: 13
                                        anchors.verticalCenter: parent.verticalCenter
                                        source: widgetWindow.providerIcon(stackRow.modelData.id)
                                        sourceSize: Qt.size(26, 26)
                                        fillMode: Image.PreserveAspectFit
                                        layer.enabled: !root.aiDesktopWidgetUseBrandColors
                                        layer.effect: ShaderEffect {
                                            property color tintColor: widgetWindow.wInk
                                            fragmentShader: Qt.resolvedUrl("../shaders/logo-tint.frag.qsb")
                                        }
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: stackRow.modelData.name
                                        color: widgetWindow.wInk
                                        font.family: root.mono
                                        font.pixelSize: 10
                                        font.bold: true
                                    }

                                    Text {
                                        visible: stackRow.rowReset !== ""
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "• " + stackRow.rowReset
                                        color: widgetWindow.wMuted
                                        font.family: root.mono
                                        font.pixelSize: 9
                                    }
                                }

                                Text {
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: Math.round(stackRow.rowPct) + "%"
                                    color: stackRow.rowAccent
                                    font.family: root.mono
                                    font.pixelSize: 11
                                    font.bold: true
                                }
                            }

                            // Tactile track
                            Rectangle {
                                width: parent.width
                                height: 6
                                radius: 3
                                color: widgetWindow.wSep

                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.top: parent.top
                                    anchors.bottom: parent.bottom
                                    radius: 3
                                    width: parent.width * widgetWindow.clamp(stackRow.rowPct / 100.0, 0, 1)
                                    color: stackRow.rowAccent
                                    Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                                }
                            }
                        }

                        MouseArea {
                            id: rowMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.aiTool = stackRow.modelData.id
                                root.aiDesktopWidgetMode = "hero"
                            }
                        }
                    }
                }
            }
        }

        // Bottom-right drag-to-scale corner grip.
        Item {
            id: resizeHandle
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.rightMargin: 4
            anchors.bottomMargin: 4
            width: 18
            height: 18
            opacity: !widgetWindow.widgetsLocked && (cardHover.hovered || dragArea.containsMouse || resizeArea.containsMouse || widgetWindow.resizing) && !widgetWindow.dragging ? 0.72 : 0.0
            visible: !widgetWindow.widgetsLocked && opacity > 0.01

            Behavior on opacity { NumberAnimation { duration: 140 } }

            Canvas {
                id: resizeGripCanvas
                anchors.fill: parent
                property color ink: widgetWindow.wInk
                onInkChanged: requestPaint()
                onPaint: {
                    var ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    var c = widgetWindow.wInk
                    ctx.strokeStyle = "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + ",0.75)"
                    ctx.lineWidth = 1.6
                    ctx.lineCap = "round"
                    ctx.beginPath()
                    ctx.moveTo(6, 13)
                    ctx.lineTo(13, 6)
                    ctx.moveTo(10, 13)
                    ctx.lineTo(13, 10)
                    ctx.stroke()
                }
                Component.onCompleted: requestPaint()
            }

            MouseArea {
                id: resizeArea
                anchors.fill: parent
                hoverEnabled: true
                preventStealing: true
                cursorShape: Qt.SizeFDiagCursor

                property real startGlobalX: 0
                property real startGlobalY: 0
                property real startScale: 1.0

                onPressed: function(mouse) {
                    if (widgetWindow.widgetsLocked) return
                    widgetWindow.resizing = true
                    var pt = mapToItem(null, mouse.x, mouse.y)
                    startGlobalX = pt.x
                    startGlobalY = pt.y
                    startScale = widgetWindow.s
                }

                onPositionChanged: function(mouse) {
                    if (!widgetWindow.resizing) return
                    var pt = mapToItem(null, mouse.x, mouse.y)
                    var dx = pt.x - startGlobalX
                    var dy = pt.y - startGlobalY
                    var delta = Math.max(dx / Math.max(1, card.width), dy / Math.max(1, card.height))
                    var next = Math.max(0.75, Math.min(1.75, Math.round((startScale + delta) * 20) / 20))
                    root.aiDesktopWidgetScale = next
                }

                onReleased: {
                    if (widgetWindow.resizing) {
                        widgetWindow.resizing = false
                        root.saveAiWidgetState()
                    }
                }

                onCanceled: {
                    if (widgetWindow.resizing) {
                        widgetWindow.resizing = false
                        root.saveAiWidgetState()
                    }
                }
            }
        }
    }

    // Alignment snap guides during drag
    Rectangle {
        visible: widgetWindow.dragging && widgetWindow.hasGuideX
        x: widgetWindow.guideX
        y: 0
        width: 1
        height: widgetWindow.height
        color: Qt.rgba(widgetWindow.heroAccent.r, widgetWindow.heroAccent.g, widgetWindow.heroAccent.b, 0.75)
    }

    Rectangle {
        visible: widgetWindow.dragging && widgetWindow.hasGuideY
        x: 0
        y: widgetWindow.guideY
        width: widgetWindow.width
        height: 1
        color: Qt.rgba(widgetWindow.heroAccent.r, widgetWindow.heroAccent.g, widgetWindow.heroAccent.b, 0.75)
    }

    // Right-click context menu overlay
    MouseArea {
        visible: widgetWindow.menuOpen
        anchors.fill: parent
        onClicked: widgetWindow.menuOpen = false
    }

    Rectangle {
        visible: widgetWindow.menuOpen
        x: widgetWindow.menuX
        y: widgetWindow.menuY
        width: 204
        height: aiMenuCol.implicitHeight + 12
        radius: 14
        color: widgetWindow.useDark ? Qt.rgba(0.11, 0.11, 0.13, 0.94) : Qt.rgba(0.98, 0.99, 1.0, 0.90)
        border.width: 1
        border.color: widgetWindow.useDark ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(0, 0, 0, 0.12)

        property color mInk: widgetWindow.useDark ? "#FFFFFF" : "#1D1D1F"
        property color mMuted: Qt.rgba(mInk.r, mInk.g, mInk.b, 0.50)
        property color mSep: Qt.rgba(mInk.r, mInk.g, mInk.b, 0.12)
        property color mAccent: widgetWindow.useDark ? widgetWindow.heroAccent : "#007AFF"
        property color mHover: Qt.rgba(mAccent.r, mAccent.g, mAccent.b, 0.16)
        property color mDanger: "#FF3B30"
        id: aiMenuCard

        MouseArea {
            anchors.fill: parent
        }

        Column {
            id: aiMenuCol
            anchors.fill: parent
            anchors.margins: 6
            spacing: 2

            Text {
                visible: widgetWindow.authedAgents.length > 1
                leftPadding: 10
                topPadding: 4
                bottomPadding: 4
                text: "AGENT"
                color: aiMenuCard.mMuted
                font.family: root.sans
                font.pixelSize: 10
                font.weight: Font.Bold
                font.letterSpacing: 0.6
            }

            Repeater {
                model: widgetWindow.authedAgents.length > 1 ? widgetWindow.authedAgents : []
                delegate: Rectangle {
                    required property var modelData
                    width: aiMenuCol.width
                    height: 28
                    radius: 8
                    color: agentItemArea.containsMouse ? aiMenuCard.mHover : "transparent"

                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 8

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: (widgetWindow.activeAgent && widgetWindow.activeAgent.id === modelData.id) ? "✓" : " "
                            width: 12
                            color: aiMenuCard.mAccent
                            font.family: root.sans
                            font.pixelSize: 12
                            font.weight: Font.Bold
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.name + " (" + Math.round(widgetWindow.activePercentFor(modelData)) + "%)"
                            color: aiMenuCard.mInk
                            font.family: root.sans
                            font.pixelSize: 12
                            font.weight: Font.Medium
                        }
                    }

                    MouseArea {
                        id: agentItemArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.aiTool = modelData.id
                            root.aiDesktopWidgetMode = "hero"
                            widgetWindow.menuOpen = false
                        }
                    }
                }
            }

            Rectangle {
                visible: widgetWindow.authedAgents.length > 1
                width: aiMenuCol.width - 12
                height: 1
                anchors.horizontalCenter: parent.horizontalCenter
                color: aiMenuCard.mSep
            }

            Text {
                leftPadding: 10
                topPadding: 4
                bottomPadding: 4
                text: "AI WIDGET MODE"
                color: aiMenuCard.mMuted
                font.family: root.sans
                font.pixelSize: 10
                font.weight: Font.Bold
                font.letterSpacing: 0.6
            }

            Repeater {
                model: [
                    { id: "hero", label: "Hero (Single Agent)" },
                    { id: "stack", label: "Stack (All Agents)" }
                ]
                delegate: Rectangle {
                    required property var modelData
                    width: aiMenuCol.width
                    height: 28
                    radius: 8
                    color: modeItemArea.containsMouse ? aiMenuCard.mHover : "transparent"

                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 8

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.aiDesktopWidgetMode === modelData.id ? "✓" : " "
                            width: 12
                            color: aiMenuCard.mAccent
                            font.family: root.sans
                            font.pixelSize: 12
                            font.weight: Font.Bold
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.label
                            color: aiMenuCard.mInk
                            font.family: root.sans
                            font.pixelSize: 12
                            font.weight: Font.Medium
                        }
                    }

                    MouseArea {
                        id: modeItemArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.aiDesktopWidgetMode = modelData.id
                            widgetWindow.menuOpen = false
                        }
                    }
                }
            }

            Rectangle {
                width: aiMenuCol.width - 12
                height: 1
                anchors.horizontalCenter: parent.horizontalCenter
                color: aiMenuCard.mSep
            }

            Text {
                leftPadding: 10
                topPadding: 4
                bottomPadding: 4
                text: "THEME"
                color: aiMenuCard.mMuted
                font.family: root.sans
                font.pixelSize: 10
                font.weight: Font.Bold
                font.letterSpacing: 0.6
            }

            Repeater {
                model: [
                    { id: "auto", label: "Auto" },
                    { id: "dark", label: "Dark" },
                    { id: "light", label: "Liquid Glass" }
                ]
                delegate: Rectangle {
                    required property var modelData
                    width: aiMenuCol.width
                    height: 28
                    radius: 8
                    color: themeItemArea.containsMouse ? aiMenuCard.mHover : "transparent"

                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 8

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: widgetWindow.widgetGlassTheme === modelData.id ? "✓" : " "
                            width: 12
                            color: aiMenuCard.mAccent
                            font.family: root.sans
                            font.pixelSize: 12
                            font.weight: Font.Bold
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.label
                            color: aiMenuCard.mInk
                            font.family: root.sans
                            font.pixelSize: 12
                            font.weight: Font.Medium
                        }
                    }

                    MouseArea {
                        id: themeItemArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            widgetWindow.setWidgetThemeMode(modelData.id)
                            widgetWindow.menuOpen = false
                        }
                    }
                }
            }

            Rectangle {
                width: aiMenuCol.width - 12
                height: 1
                anchors.horizontalCenter: parent.horizontalCenter
                color: aiMenuCard.mSep
            }

            Rectangle {
                width: aiMenuCol.width
                height: 28
                radius: 8
                color: brandItemArea.containsMouse ? aiMenuCard.mHover : "transparent"

                Row {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 8

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.aiDesktopWidgetUseBrandColors ? "✓" : " "
                        width: 12
                        color: aiMenuCard.mAccent
                        font.family: root.sans
                        font.pixelSize: 12
                        font.weight: Font.Bold
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Brand Colors"
                        color: aiMenuCard.mInk
                        font.family: root.sans
                        font.pixelSize: 12
                        font.weight: Font.Medium
                    }
                }

                MouseArea {
                    id: brandItemArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.aiDesktopWidgetUseBrandColors = !root.aiDesktopWidgetUseBrandColors
                        widgetWindow.menuOpen = false
                    }
                }
            }

            Rectangle {
                width: aiMenuCol.width
                height: 28
                radius: 8
                color: openPanelArea.containsMouse ? aiMenuCard.mHover : "transparent"

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    text: "Open Full Panel"
                    color: aiMenuCard.mInk
                    font.family: root.sans
                    font.pixelSize: 12
                    font.weight: Font.Medium
                }

                MouseArea {
                    id: openPanelArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        widgetWindow.menuOpen = false
                        if (widgetWindow.targetScreen)
                            root.openAiUsage(widgetWindow.targetScreen.name)
                        else
                            root.toggleAiUsage()
                    }
                }
            }

            Rectangle {
                width: aiMenuCol.width
                height: 28
                radius: 8
                color: resetPosArea.containsMouse ? aiMenuCard.mHover : "transparent"

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    text: "Reset Position"
                    color: aiMenuCard.mInk
                    font.family: root.sans
                    font.pixelSize: 12
                    font.weight: Font.Medium
                }

                MouseArea {
                    id: resetPosArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.aiDesktopWidgetX = -1
                        root.aiDesktopWidgetY = -1
                        widgetWindow.menuOpen = false
                    }
                }
            }

            Rectangle {
                width: aiMenuCol.width
                height: 28
                radius: 8
                color: hideArea.containsMouse ? Qt.rgba(aiMenuCard.mDanger.r, aiMenuCard.mDanger.g, aiMenuCard.mDanger.b, 0.14) : "transparent"

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    text: "Hide Widget"
                    color: aiMenuCard.mDanger
                    font.family: root.sans
                    font.pixelSize: 12
                    font.weight: Font.Medium
                }

                MouseArea {
                    id: hideArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.aiDesktopWidgetVisible = false
                        widgetWindow.menuOpen = false
                    }
                }
            }
        }
    }
}
