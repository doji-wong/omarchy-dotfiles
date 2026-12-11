import QtQuick
import Quickshell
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
    property real grabOffsetX: 0
    property real grabOffsetY: 0
    property real dragX: 0
    property real dragY: 0

    readonly property real presetX: isRight
        ? Math.max(edgeMarginX, width - card.width - edgeMarginX)
        : edgeMarginX
    readonly property real presetY: isTop
        ? topAlignedY
        : Math.max(topAlignedY, height - card.height - bottomAlignedY)
    readonly property bool hasCustomPos: root.aiDesktopWidgetX >= 0 && root.aiDesktopWidgetY >= 0

    mask: Region {
        x: widgetWindow.dragging ? 0 : Math.round(card.x)
        y: widgetWindow.dragging ? 0 : Math.round(card.y)
        width: widgetWindow.dragging ? widgetWindow.width : card.width
        height: widgetWindow.dragging ? widgetWindow.height : card.height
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
        return root.aiDesktopWidgetUseBrandColors ? providerBrandColor(id) : root.panelAccent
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

    // ── Main Bento Card (Theme-Regulated & Draggable) ──
    Rectangle {
        id: card
        width: 316
        height: contentCol.implicitHeight + 28
        x: Math.round(widgetWindow.clamp(
            widgetWindow.dragging ? widgetWindow.dragX : (widgetWindow.hasCustomPos ? root.aiDesktopWidgetX : widgetWindow.presetX),
            0, Math.max(0, widgetWindow.width - width)))
        y: Math.round(widgetWindow.clamp(
            widgetWindow.dragging ? widgetWindow.dragY : (widgetWindow.hasCustomPos ? root.aiDesktopWidgetY : widgetWindow.presetY),
            0, Math.max(0, widgetWindow.height - height)))
        radius: 20
        color: {
            if (root.styleLiquidGlass) {
                var baseAlpha = root.styleDarkMode
                    ? Math.max(0.38, root.dockGlassOpacity + 0.18)
                    : Math.max(0.20, root.dockGlassOpacity)
                var a = widgetWindow.dragging ? Math.min(0.78, baseAlpha + 0.12) : baseAlpha
                return Qt.rgba(root.glassTint.r, root.glassTint.g, root.glassTint.b, a)
            }
            return widgetWindow.dragging ? Qt.lighter(root.panelBg, 1.06) : root.panelBg
        }
        border.color: root.styleLiquidGlass
            ? Qt.rgba(0, 0, 0, root.styleDarkMode ? 0.45 : 0.14)
            : root.panelBorder
        border.width: root.panelBorderW

        Behavior on height {
            NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
        }

        // Card-wide drag surface (behind interactive controls)
        MouseArea {
            id: dragArea
            anchors.fill: parent
            hoverEnabled: true
            preventStealing: true
            acceptedButtons: Qt.LeftButton
            cursorShape: widgetWindow.dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor

            onPressed: function(mouse) {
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
                widgetWindow.dragX = widgetWindow.clamp(
                    scenePos.x - widgetWindow.grabOffsetX,
                    0, Math.max(0, widgetWindow.width - card.width))
                widgetWindow.dragY = widgetWindow.clamp(
                    scenePos.y - widgetWindow.grabOffsetY,
                    0, Math.max(0, widgetWindow.height - card.height))
            }
            onReleased: {
                if (!widgetWindow.dragging) return
                widgetWindow.dragging = false
                root.aiDesktopWidgetX = Math.round(widgetWindow.dragX)
                root.aiDesktopWidgetY = Math.round(widgetWindow.dragY)
            }
            onCanceled: {
                widgetWindow.dragging = false
            }
        }

        // Liquid Glass specular sheen when Rise Bar's styleLiquidGlass is enabled
        Rectangle {
            anchors.fill: parent
            anchors.margins: 1
            radius: parent.radius - 1
            visible: root.styleLiquidGlass
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, root.glassLight ? 0.22 : 0.07) }
                GradientStop { position: 0.45; color: Qt.rgba(1, 1, 1, root.glassLight ? 0.05 : 0.0) }
                GradientStop { position: 1.0; color: root.glassLight ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0.05, 0.05, 0.07, 0.18) }
            }
        }

        // Crisp 1px specular inner rim in Liquid Glass mode
        Rectangle {
            anchors.fill: parent
            anchors.margins: 1
            radius: parent.radius - 1
            visible: root.styleLiquidGlass
            color: "transparent"
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, root.glassLight ? 0.42 : 0.16)
        }

        Column {
            id: contentCol
            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
                margins: 14
            }
            spacing: 12

            // ── Header Row ──
            Item {
                width: parent.width
                height: 24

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
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: widgetWindow.isHeroMode && widgetWindow.activeAgent
                            ? widgetWindow.activeAgent.name.toUpperCase()
                            : "AI USAGE"
                        color: root.panelInk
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
                        color: root.panelFillIdle
                        border.color: root.panelSep
                        border.width: 1

                        Text {
                            id: tierTxt
                            anchors.centerIn: parent
                            text: widgetWindow.activeAgent ? widgetWindow.activeAgent.tier : ""
                            color: root.panelMuted
                            font.family: root.mono
                            font.pixelSize: 9
                            font.bold: true
                        }
                    }
                }

                // Compact Action Chips: Mode Switch (Hero/Stack), Accent Mode, Refresh, Open Full Panel
                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4

                    // Layout mode switch: Hero <-> Stack
                    Rectangle {
                        width: modeLbl.implicitWidth + 10
                        height: 20
                        radius: 6
                        color: modeBtnMa.containsMouse ? root.panelFillHover : root.panelFillIdle
                        border.color: root.panelSep
                        border.width: 1

                        Text {
                            id: modeLbl
                            anchors.centerIn: parent
                            text: widgetWindow.isHeroMode ? "STACK" : "HERO"
                            color: root.panelInk
                            font.family: root.mono
                            font.pixelSize: 9
                            font.bold: true
                        }

                        MouseArea {
                            id: modeBtnMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.aiDesktopWidgetMode = widgetWindow.isHeroMode ? "stack" : "hero"
                        }
                    }

                    // Accent toggle: Theme (root.panelAccent) vs Brand
                    Rectangle {
                        width: 20
                        height: 20
                        radius: 6
                        color: accentMa.containsMouse ? root.panelFillHover : root.panelFillIdle
                        border.color: root.aiDesktopWidgetUseBrandColors ? widgetWindow.heroAccent : root.panelSep
                        border.width: 1

                        Rectangle {
                            anchors.centerIn: parent
                            width: 8
                            height: 8
                            radius: 4
                            color: widgetWindow.heroAccent
                        }

                        MouseArea {
                            id: accentMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.aiDesktopWidgetUseBrandColors = !root.aiDesktopWidgetUseBrandColors
                        }
                    }

                    // Cycle screen corner
                    Rectangle {
                        width: 20
                        height: 20
                        radius: 6
                        color: cornerMa.containsMouse ? root.panelFillHover : root.panelFillIdle
                        border.color: root.panelSep
                        border.width: 1

                        Text {
                            anchors.centerIn: parent
                            text: "⌖"
                            color: root.panelMuted
                            font.family: root.mono
                            font.pixelSize: 11
                        }

                        MouseArea {
                            id: cornerMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: widgetWindow.cycleCorner()
                        }
                    }

                    // Open full AiUsagePanel
                    Rectangle {
                        width: 20
                        height: 20
                        radius: 6
                        color: openMa.containsMouse ? root.panelFillHover : root.panelFillIdle
                        border.color: root.panelSep
                        border.width: 1

                        Text {
                            anchors.centerIn: parent
                            text: "↗"
                            color: root.panelInk
                            font.family: root.mono
                            font.pixelSize: 11
                            font.bold: true
                        }

                        MouseArea {
                            id: openMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (widgetWindow.targetScreen)
                                    root.openAiUsage(widgetWindow.targetScreen.name)
                                else
                                    root.toggleAiUsage()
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
                        color: root.panelMuted
                        font.family: root.mono
                        font.pixelSize: 11
                        font.bold: true
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "Click ↗ to inspect or refresh"
                        color: root.panelMuted
                        font.family: root.mono
                        font.pixelSize: 9
                    }
                }
            }

            // ── HERO MODE (Inspired by 68% / 45 MIN LEFT & 0-50-100 Tick-Bar Cards) ──
            Column {
                visible: widgetWindow.isHeroMode && widgetWindow.activeAgent !== null
                width: parent.width
                spacing: 10

                // Hero Metric + 5h/7d Window Pill + Tokens Today
                Item {
                    width: parent.width
                    height: 46

                    Column {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 1

                        Row {
                            spacing: 6
                            Text {
                                text: Math.round(widgetWindow.activePercentFor(widgetWindow.activeAgent)) + "%"
                                color: root.panelInk
                                font.family: root.mono
                                font.pixelSize: 30
                                font.bold: true
                            }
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
                                color: root.panelMuted
                                font.family: root.mono
                                font.pixelSize: 9
                            }
                        }
                    }

                    // Right side: 5h / 7d switcher + today's tokens
                    Column {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 5

                        Row {
                            anchors.right: parent.right
                            spacing: 4

                            Repeater {
                                model: [
                                    { id: "session", label: "5h" },
                                    { id: "weekly", label: "7d" }
                                ]

                                Rectangle {
                                    required property var modelData
                                    readonly property bool selected: widgetWindow.windowMode === modelData.id
                                    width: winTxt.implicitWidth + 10
                                    height: 18
                                    radius: 5
                                    color: selected
                                        ? widgetWindow.alpha(widgetWindow.heroAccent, 0.20)
                                        : (winMa.containsMouse ? root.panelFillHover : root.panelFillIdle)
                                    border.color: selected ? widgetWindow.heroAccent : root.panelSep
                                    border.width: 1

                                    Text {
                                        id: winTxt
                                        anchors.centerIn: parent
                                        text: parent.modelData.label
                                        color: parent.selected ? widgetWindow.heroAccent : root.panelMuted
                                        font.family: root.mono
                                        font.pixelSize: 9
                                        font.bold: parent.selected
                                    }

                                    MouseArea {
                                        id: winMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: widgetWindow.windowMode = parent.modelData.id
                                    }
                                }
                            }
                        }

                        Text {
                            anchors.right: parent.right
                            visible: widgetWindow.activeAgent && widgetWindow.activeAgent.todayTokens > 0
                            text: widgetWindow.activeAgent
                                ? (widgetWindow.formatTokens(widgetWindow.activeAgent.todayTokens) + " tok today")
                                : ""
                            color: root.panelMuted
                            font.family: root.mono
                            font.pixelSize: 9
                        }
                    }
                }

                // ── 0 - 50 - 100 Vertical Tick-Bar Gauge ──
                Column {
                    width: parent.width
                    spacing: 4

                    // Scale labels
                    Item {
                        width: parent.width
                        height: 12

                        Text {
                            anchors.left: parent.left
                            text: "0"
                            color: root.panelMuted
                            font.family: root.mono
                            font.pixelSize: 9
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "50"
                            color: root.panelMuted
                            font.family: root.mono
                            font.pixelSize: 9
                        }
                        Text {
                            anchors.right: parent.right
                            text: "100"
                            color: root.panelMuted
                            font.family: root.mono
                            font.pixelSize: 9
                        }
                    }

                    // Tick grid + indicator needle + bottom accent strip
                    Item {
                        id: tickGauge
                        width: parent.width
                        height: 44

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
                                        : root.panelFillIdle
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
                            color: root.panelFillIdle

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
                            color: root.panelInk
                            opacity: 0.9

                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.top: parent.top
                                anchors.topMargin: -2
                                width: 6
                                height: 6
                                radius: 3
                                color: root.panelInk
                            }
                        }
                    }
                }

                // ── Provider Switcher Pills ──
                Row {
                    visible: widgetWindow.authedAgents.length > 1
                    width: parent.width
                    spacing: 5

                    Repeater {
                        model: widgetWindow.authedAgents

                        Rectangle {
                            required property var modelData
                            readonly property bool selected: widgetWindow.activeAgent && widgetWindow.activeAgent.id === modelData.id
                            readonly property color chipAccent: widgetWindow.accentFor(modelData.id)

                            width: Math.floor((parent.width - (widgetWindow.authedAgents.length - 1) * 5) / widgetWindow.authedAgents.length)
                            height: 24
                            radius: 7
                            color: selected
                                ? widgetWindow.alpha(chipAccent, 0.18)
                                : (pillMa.containsMouse ? root.panelFillHover : root.panelFillIdle)
                            border.color: selected ? chipAccent : root.panelSep
                            border.width: 1

                            Row {
                                anchors.centerIn: parent
                                spacing: 4

                                Image {
                                    width: 11
                                    height: 11
                                    anchors.verticalCenter: parent.verticalCenter
                                    source: widgetWindow.providerIcon(parent.parent.modelData.id)
                                    sourceSize: Qt.size(22, 22)
                                    fillMode: Image.PreserveAspectFit
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: Math.round(widgetWindow.activePercentFor(parent.parent.modelData)) + "%"
                                    color: parent.parent.selected ? chipAccent : root.panelInk
                                    font.family: root.mono
                                    font.pixelSize: 9
                                    font.bold: true
                                }
                            }

                            MouseArea {
                                id: pillMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.aiTool = parent.modelData.id
                            }
                        }
                    }
                }
            }

            // ── STACK MODE (Inspired by Multi-Item List & Storage Bento Cards) ──
            Column {
                visible: !widgetWindow.isHeroMode && widgetWindow.authedAgents.length > 0
                width: parent.width
                spacing: 7

                Repeater {
                    model: widgetWindow.authedAgents

                    Rectangle {
                        id: stackRow
                        required property var modelData
                        readonly property color rowAccent: widgetWindow.accentFor(modelData.id)
                        readonly property real rowPct: widgetWindow.activePercentFor(modelData)
                        readonly property string rowReset: widgetWindow.activeResetTextFor(modelData)

                        width: parent.width
                        height: 44
                        radius: 10
                        color: rowMa.containsMouse ? root.panelFillHover : root.panelFillIdle
                        border.color: (widgetWindow.activeAgent && widgetWindow.activeAgent.id === modelData.id)
                            ? widgetWindow.alpha(rowAccent, 0.55)
                            : root.panelSep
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
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: stackRow.modelData.name
                                        color: root.panelInk
                                        font.family: root.mono
                                        font.pixelSize: 10
                                        font.bold: true
                                    }

                                    Text {
                                        visible: stackRow.rowReset !== ""
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "• " + stackRow.rowReset
                                        color: root.panelMuted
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
                                color: root.panelSep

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
    }
}
