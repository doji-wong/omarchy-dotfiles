import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../modules"

// DOJI AI Agent Panel: Antigravity, Claude Code, Codex, and Fireworks
// Native Quickshell popup panel with DOJI Neo-Tactile Brand Identity,
// dual allowance meters, overview status board, model breakdown, and activity heatmap.
PanelWindow {
    id: aiPanel
    required property var root

    screen: root.activePopupScreen

    color: "transparent"
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "omarchy-ai-usage"

    readonly property int barBottom: 42
    readonly property int gap: 8

    // DOJI Neo-Tactile Brand Tokens (contrast-adapted for Liquid Glass)
    readonly property color dojiKineticOrange: "#FF5500"
    readonly property color dojiHyperLime: (root && root.glassLight) ? "#16A34A" : "#D0FF00"
    readonly property color dojiTechnicalBlue: "#0066FF"
    readonly property color dojiSolarAmber: (root && root.glassLight) ? "#D97706" : "#FFAE00"
    readonly property color dojiObsidian: "#0B0C0E"
    readonly property color dojiGraphite: "#14161A"

    AgentsData {
        id: usage
    }

    readonly property var providers: usage.enabledProviders || []

    property string selectedProviderId: (root && root.aiTool && root.aiTool !== "") ? root.aiTool : "__overview__"
    readonly property bool isOverview: selectedProviderId === "__overview__"

    Connections {
        target: root
        function onAiToolChanged() {
            if (root.aiTool && root.aiTool !== "" && root.aiTool !== "__overview__") {
                aiPanel.selectedProviderId = root.aiTool
            }
        }
        function onAiUsageVisibleChanged() {
            if (root.aiUsageVisible && root.aiTool && root.aiTool !== "" && root.aiTool !== "__overview__") {
                aiPanel.selectedProviderId = root.aiTool
            }
        }
    }

    readonly property var navigationTabs: {
        var tabs = [{
            providerId: "__overview__",
            providerName: "Overview",
            isOverview: true
        }]
        for (var i = 0; i < providers.length; i++) {
            var p = providers[i]
            var name = String(p.providerName || p.name || p.id || "")
            if (name === "Claude Code") name = "Claude"
            tabs.push({
                providerId: String(p.providerId || p.agentId || p.id || ""),
                providerName: name,
                isOverview: false,
                provider: p
            })
        }
        return tabs
    }

    readonly property int currentTabIndex: {
        for (var i = 0; i < navigationTabs.length; i++) {
            if (navigationTabs[i].providerId === selectedProviderId) return i
        }
        return 0
    }

    readonly property var currentProvider: {
        if (isOverview) return null
        for (var i = 0; i < providers.length; i++) {
            var p = providers[i]
            var id = String(p.providerId || p.agentId || p.id || "")
            if (id === selectedProviderId) return p
        }
        return providers.length > 0 ? providers[0] : null
    }

    property string overviewSortMode: "all" // "all", "session", "weekly"
    property var expandedInspects: ({})

    function toggleInspect(id) {
        var copy = Object.assign({}, expandedInspects)
        copy[id] = !copy[id]
        expandedInspects = copy
    }

    function isInspectExpanded(id) {
        return !!expandedInspects[id]
    }

    function alpha(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }
    function clamp(v, lo, hi) { return Math.max(lo, Math.min(hi, v)) }

    function providerBrandColor(p) {
        if (!p) return dojiKineticOrange
        var id = String(p.providerId || p.agentId || p.id || "").toLowerCase()
        if (id.indexOf("antigravity") >= 0) return dojiTechnicalBlue
        if (id.indexOf("claude") >= 0) return dojiKineticOrange
        if (id.indexOf("codex") >= 0) return dojiHyperLime
        if (id.indexOf("fireworks") >= 0) return dojiSolarAmber
        return dojiKineticOrange
    }

    function modelRowsFor(p) {
        if (!p) return []
        var rows = []
        var seen = {}
        function add(name, total) {
            var label = String(name || "").trim()
            if (!label) return
            var key = label.toLowerCase()
            if (seen[key]) return
            seen[key] = true
            rows.push({ name: label, total: Number(total || 0) })
        }
        var mUsage = p.modelUsage || ({})
        for (var k in mUsage) {
            var b = mUsage[k] || {}
            var tot = Number(b.totalTokens || b.total || 0)
            if (tot <= 0) {
                tot = Number(b.inputTokens || 0) + Number(b.outputTokens || 0)
                    + Number(b.cacheReadInputTokens || 0) + Number(b.cacheCreationInputTokens || 0)
            }
            add(k, tot)
        }
        var todayMap = p.todayTokensByModel || ({})
        for (var tk in todayMap) add(tk, todayMap[tk])
        var avail = Array.isArray(p.availableModels) ? p.availableModels : []
        for (var i = 0; i < avail.length; i++) add(avail[i], 0)
        if (p.currentModel) add(p.currentModel, 0)
        rows.sort(function(a, b) {
            if (b.total !== a.total) return b.total - a.total
            return a.name.localeCompare(b.name)
        })
        return rows
    }

    function providerIcon(p) {
        if (!p) return Qt.resolvedUrl("../assets/doji.svg")
        var id = String(p.providerId || p.agentId || p.id || "").toLowerCase()
        if (id.indexOf("antigravity") >= 0) return Qt.resolvedUrl("../assets/antigravity.svg")
        if (id.indexOf("claude") >= 0) return Qt.resolvedUrl("../assets/claude.svg")
        if (id.indexOf("codex") >= 0) return Qt.resolvedUrl("../assets/codex.svg")
        if (id.indexOf("fireworks") >= 0) return Qt.resolvedUrl("../assets/fireworks.svg")
        return Qt.resolvedUrl("../assets/doji.svg")
    }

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

            if (overviewSortMode === "session" && sPct < 0) continue
            if (overviewSortMode === "weekly" && wPct < 0) continue

            list.push({
                provider: p,
                id: String(p.providerId || p.agentId || p.id || ""),
                name: String(p.providerName || p.name || p.id || ""),
                tier: String(p.tierLabel || "Pro"),
                sessionLimit: sLim,
                weeklyLimit: wLim,
                sessionPercent: sPct,
                weeklyPercent: wPct,
                models: p.modelUsage || {}
            })
        }
        return list
    }

    property real reveal: root.aiUsageVisible ? 1 : 0
    Behavior on reveal {
        NumberAnimation {
            duration: root.aiUsageVisible ? 160 : 120
            easing.type: root.aiUsageVisible ? Easing.OutCubic : Easing.InCubic
        }
    }
    visible: reveal > 0.001
    WlrLayershell.keyboardFocus: root.aiUsageVisible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    MouseArea {
        anchors.fill: parent
        onClicked: root.aiUsageVisible = false
    }

    // ── Reusable Neo-Tactile Allowance Meter ──
    component TactileMeter: Item {
        id: meter
        property real value: 0
        property string label: ""
        property string resetTime: ""
        property color accentColor: aiPanel.dojiTechnicalBlue
        property bool alarming: value >= 0.9

        width: parent ? parent.width : 0
        implicitHeight: 36

        Column {
            anchors.fill: parent
            spacing: 5

            // Meter header: Label on left, % and reset countdown on right
            Item {
                width: parent.width
                height: 14

                Row {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6

                    Text {
                        text: meter.label
                        color: aiPanel.alpha(root.panelInk, 0.75)
                        font.family: root.mono
                        font.pixelSize: 10
                        font.letterSpacing: 1
                        font.bold: true
                    }
                    Text {
                        visible: !!meter.resetTime
                        text: "• " + meter.resetTime
                        color: root.panelMuted
                        font.family: root.mono
                        font.pixelSize: 9
                    }
                }

                // Percentage Badge
                Rectangle {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: pctLabel.implicitWidth + 10
                    height: 16
                    radius: 4
                    color: meter.alarming ? aiPanel.alpha(aiPanel.dojiKineticOrange, 0.20) : aiPanel.alpha(meter.accentColor, 0.15)
                    border.color: meter.alarming ? aiPanel.dojiKineticOrange : aiPanel.alpha(meter.accentColor, 0.40)
                    border.width: 1

                    Text {
                        id: pctLabel
                        anchors.centerIn: parent
                        text: Math.round(meter.value * 100) + "%"
                        color: meter.alarming ? aiPanel.dojiKineticOrange : meter.accentColor
                        font.family: root.mono
                        font.pixelSize: 10
                        font.bold: true
                    }
                }
            }

            // Meter Track with grooved bed and leading-edge bead
            Rectangle {
                width: parent.width
                height: 8
                radius: 4
                color: (root && root.styleLiquidGlass) ? aiPanel.alpha(root.panelInk, 0.12) : "#0B0C0E"
                border.color: aiPanel.alpha(root.panelInk, 0.12)
                border.width: 1

                Rectangle {
                    id: fillBar
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    height: parent.height
                    radius: 4
                    width: parent.width * aiPanel.clamp(meter.value, 0, 1)
                    color: meter.alarming ? aiPanel.dojiKineticOrange : meter.accentColor
                    Behavior on width { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }

                    // Tactile micro-indicator bead at leading edge
                    Rectangle {
                        visible: fillBar.width > 8
                        anchors.right: parent.right
                        anchors.rightMargin: 1
                        anchors.verticalCenter: parent.verticalCenter
                        width: 5
                        height: 5
                        radius: 2.5
                        color: (root && root.panelPaper) ? root.panelPaper : "#FFFFFF"
                        opacity: 0.90
                    }
                }
            }
        }
    }

    // ── Main Popup Card ──
    Rectangle {
        id: card
        width: 440
        height: Math.min(col.implicitHeight + 28, parent.height - 2 * (barBottom + gap))
        radius: root.pillRadius
        color: root.panelBg
        border.color: root.panelBorder
        border.width: root.pillBorderW
        PillShadow { theme: root }
        GlassSheen { theme: root }

        x: Math.round(Math.max(6, Math.min(root.aiBarX - width / 2, parent.width - width - 6)))
        y: root.barPosition === "bottom" ? (parent.height - barBottom - gap - height) : (barBottom + gap)
        opacity: aiPanel.reveal
        focus: root.aiUsageVisible

        Keys.onPressed: function(event) {
            if (event.key === Qt.Key_Escape) {
                root.aiUsageVisible = false
                event.accepted = true
            } else if (event.key === Qt.Key_5) {
                aiPanel.overviewSortMode = "session"
                event.accepted = true
            } else if (event.key === Qt.Key_W) {
                aiPanel.overviewSortMode = "weekly"
                event.accepted = true
            } else if (event.key === Qt.Key_A) {
                aiPanel.overviewSortMode = "all"
                event.accepted = true
            } else if (event.key === Qt.Key_R) {
                usage.refreshAll(true)
                event.accepted = true
            }
        }

        MouseArea { anchors.fill: parent; onClicked: {} }

        Flickable {
            id: scroller
            anchors.fill: parent
            anchors.margins: 14
            contentWidth: width
            contentHeight: col.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: col
                width: scroller.width
                spacing: 12

                // ── Top Header: Brand Mark, Title, Mode Switcher, and Actions ──
                Item {
                    width: parent.width
                    height: 28

                    Row {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        Image {
                            width: 18
                            height: 18
                            anchors.verticalCenter: parent.verticalCenter
                            source: aiPanel.providerIcon(aiPanel.currentProvider)
                            sourceSize: Qt.size(36, 36)
                            fillMode: Image.PreserveAspectFit
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: aiPanel.isOverview ? "AI AGENTS" : (aiPanel.currentProvider ? (aiPanel.currentProvider.providerName || aiPanel.currentProvider.name) : "AGENTS")
                            color: root.panelInk
                            font.family: root.mono
                            font.pixelSize: 13
                            font.letterSpacing: 2
                            font.bold: true
                        }
                    }

                    // Mode Switcher (5h / Weekly / All) when on Overview, plus refresh and close
                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6

                        Row {
                            visible: aiPanel.isOverview
                            spacing: 4
                            anchors.verticalCenter: parent.verticalCenter

                            Repeater {
                                model: [
                                    { id: "all", label: "All" },
                                    { id: "session", label: "5h" },
                                    { id: "weekly", label: "Weekly" }
                                ]

                                Rectangle {
                                    required property var modelData
                                    width: modeText.implicitWidth + 10
                                    height: 20
                                    radius: 4
                                    readonly property bool active: aiPanel.overviewSortMode === modelData.id
                                    color: active ? aiPanel.alpha(aiPanel.dojiKineticOrange, 0.20) : (modeMa.containsMouse ? root.panelFillHover : root.panelFillIdle)
                                    border.color: active ? aiPanel.dojiKineticOrange : root.panelSep
                                    border.width: 1

                                    Text {
                                        id: modeText
                                        anchors.centerIn: parent
                                        text: parent.modelData.label
                                        color: parent.active ? aiPanel.dojiKineticOrange : root.panelInk
                                        font.family: root.mono
                                        font.pixelSize: 9
                                        font.bold: parent.active
                                    }

                                    MouseArea {
                                        id: modeMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: aiPanel.overviewSortMode = parent.modelData.id
                                    }
                                }
                            }
                        }

                        // Desktop Widget toggle
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: widgetToggleTxt.implicitWidth + 10
                            height: 20
                            radius: 4
                            color: root.aiDesktopWidgetVisible
                                ? aiPanel.alpha(root.panelAccent, 0.20)
                                : (widgetToggleMa.containsMouse ? root.panelFillHover : root.panelFillIdle)
                            border.color: root.aiDesktopWidgetVisible ? root.panelAccent : root.panelSep
                            border.width: 1

                            Text {
                                id: widgetToggleTxt
                                anchors.centerIn: parent
                                text: "Widget"
                                color: root.aiDesktopWidgetVisible ? root.panelAccent : root.panelMuted
                                font.family: root.mono
                                font.pixelSize: 9
                                font.bold: root.aiDesktopWidgetVisible
                            }

                            MouseArea {
                                id: widgetToggleMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.toggleAiWidget()
                            }
                        }

                        // Refresh button
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "↻"
                            color: refMa.containsMouse ? root.panelAccent : root.panelMuted
                            font.pixelSize: 13
                            MouseArea {
                                id: refMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: usage.refreshAll(true)
                            }
                        }

                        // Close button
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "✕"
                            color: closeMa.containsMouse ? root.panelAccent : root.panelMuted
                            font.pixelSize: 12
                            MouseArea {
                                id: closeMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.aiUsageVisible = false
                            }
                        }
                    }
                }

                // ── Navigation Tabs (Flickable row for Overview and all providers) ──
                Flickable {
                    width: parent.width
                    height: 26
                    contentWidth: tabsRow.implicitWidth
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    Row {
                        id: tabsRow
                        spacing: 6

                        Repeater {
                            model: aiPanel.navigationTabs

                            Rectangle {
                                required property var modelData
                                width: tabText.implicitWidth + 16
                                height: 26
                                radius: 4
                                readonly property bool active: aiPanel.selectedProviderId === modelData.providerId
                                color: active ? aiPanel.alpha(aiPanel.dojiKineticOrange, 0.15) : (tabMa.containsMouse ? root.panelFillHover : root.panelFillIdle)
                                border.color: active ? aiPanel.dojiKineticOrange : root.panelSep
                                border.width: 1

                                Text {
                                    id: tabText
                                    anchors.centerIn: parent
                                    text: parent.modelData.providerName
                                    color: parent.active ? aiPanel.dojiKineticOrange : root.panelInk
                                    font.family: root.mono
                                    font.pixelSize: 11
                                    font.bold: parent.active
                                }

                                MouseArea {
                                    id: tabMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        aiPanel.selectedProviderId = parent.modelData.providerId
                                        if (!parent.modelData.isOverview) {
                                            root.aiTool = parent.modelData.providerId
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                Rectangle { width: parent.width; height: 1; color: root.panelSep }

                // ════════════════════════════════════════════════════════
                // VIEW 1: OVERVIEW STATUS BOARD
                // ════════════════════════════════════════════════════════
                Column {
                    visible: aiPanel.isOverview
                    width: parent.width
                    spacing: 12

                    Rectangle {
                        visible: aiPanel.authedAgents.length === 0
                        width: parent.width
                        height: visible ? 60 : 0
                        radius: 6
                        color: root.panelFillIdle
                        border.color: root.panelSep
                        border.width: 1

                        Text {
                            anchors.centerIn: parent
                            text: "No active AI agent records found.\nRun your agent to collect usage."
                            horizontalAlignment: Text.AlignHCenter
                            color: root.panelMuted
                            font.family: root.mono
                            font.pixelSize: 11
                        }
                    }

                    // Agent Cards
                    Repeater {
                        model: aiPanel.authedAgents

                        Rectangle {
                            id: agentCard
                            required property var modelData
                            width: parent.width
                            implicitHeight: cardCol.implicitHeight + 18
                            radius: 8
                            color: root.panelFillIdle
                            border.color: aiPanel.alpha(aiPanel.providerBrandColor(modelData.provider), 0.35)
                            border.width: 1

                            Column {
                                id: cardCol
                                width: parent.width - 20
                                x: 10
                                y: 9
                                spacing: 10

                                // Top row: Provider icon, names, tier, and Inspect action
                                Item {
                                    width: parent.width
                                    height: 20

                                    Row {
                                        id: headerRow
                                        anchors.left: parent.left
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 8

                                        Image {
                                            width: 16
                                            height: 16
                                            anchors.verticalCenter: parent.verticalCenter
                                            source: aiPanel.providerIcon(agentCard.modelData.provider)
                                            sourceSize: Qt.size(32, 32)
                                            fillMode: Image.PreserveAspectFit
                                        }

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: agentCard.modelData.name
                                            color: root.panelInk
                                            font.family: root.mono
                                            font.pixelSize: 12
                                            font.bold: true
                                        }

                                        // Tier badge
                                        Rectangle {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: tierTxt.implicitWidth + 8
                                            height: 16
                                            radius: 3
                                            color: aiPanel.alpha(aiPanel.providerBrandColor(agentCard.modelData.provider), 0.15)
                                            border.color: aiPanel.alpha(aiPanel.providerBrandColor(agentCard.modelData.provider), 0.40)
                                            border.width: 1

                                            Text {
                                                id: tierTxt
                                                anchors.centerIn: parent
                                                text: agentCard.modelData.tier
                                                color: aiPanel.providerBrandColor(agentCard.modelData.provider)
                                                font.family: root.mono
                                                font.pixelSize: 9
                                                font.bold: true
                                            }
                                        }
                                    }

                                    MouseArea {
                                        anchors.fill: headerRow
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            aiPanel.selectedProviderId = agentCard.modelData.id
                                            root.aiTool = agentCard.modelData.id
                                        }
                                    }

                                    // Inspect button
                                    Rectangle {
                                        id: inspBtn
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: inspectTxt.implicitWidth + 10
                                        height: 18
                                        radius: 3
                                        readonly property bool open: aiPanel.isInspectExpanded(agentCard.modelData.id)
                                        color: open ? aiPanel.alpha(root.panelAccent, 0.20) : (inspMa.containsMouse ? root.panelFillHover : "transparent")
                                        border.color: open ? root.panelAccent : root.panelSep
                                        border.width: 1

                                        Text {
                                            id: inspectTxt
                                            anchors.centerIn: parent
                                            text: parent.open ? "Hide ▴" : "Inspect ▾"
                                            color: parent.open ? root.panelAccent : root.panelMuted
                                            font.family: root.mono
                                            font.pixelSize: 9
                                        }

                                        MouseArea {
                                            id: inspMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: aiPanel.toggleInspect(agentCard.modelData.id)
                                        }
                                    }
                                }

                                // Dual Allowance Meters
                                TactileMeter {
                                    visible: agentCard.modelData.sessionPercent >= 0
                                    value: agentCard.modelData.sessionPercent >= 0 ? agentCard.modelData.sessionPercent : 0
                                    label: "5-HOUR SESSION"
                                    resetTime: usage.formatTimeRemaining(agentCard.modelData.sessionLimit ? agentCard.modelData.sessionLimit.resetsAt : "")
                                    accentColor: aiPanel.providerBrandColor(agentCard.modelData.provider)
                                }

                                TactileMeter {
                                    visible: agentCard.modelData.weeklyPercent >= 0
                                    value: agentCard.modelData.weeklyPercent >= 0 ? agentCard.modelData.weeklyPercent : 0
                                    label: "WEEKLY ALLOWANCE"
                                    resetTime: usage.formatTimeRemaining(agentCard.modelData.weeklyLimit ? agentCard.modelData.weeklyLimit.resetsAt : "")
                                    accentColor: aiPanel.dojiHyperLime
                                }

                                // Inspect Model Telemetry
                                Column {
                                    visible: aiPanel.isInspectExpanded(agentCard.modelData.id)
                                    width: parent.width
                                    spacing: 4

                                    Rectangle { width: parent.width; height: 1; color: root.panelSep }

                                    Text {
                                        text: "ACTIVE MODELS"
                                        color: root.panelMuted
                                        font.family: root.mono
                                        font.pixelSize: 9
                                        font.letterSpacing: 1
                                    }

                                    Repeater {
                                        model: Object.keys(agentCard.modelData.models)

                                        Item {
                                            required property var modelData
                                            readonly property var mInfo: agentCard.modelData.models[modelData] || {}
                                            readonly property int inTok: parseInt(mInfo.inputTokens) || 0
                                            readonly property int outTok: parseInt(mInfo.outputTokens) || 0
                                            readonly property int totalTok: inTok + outTok
                                            visible: totalTok > 0
                                            width: parent.width
                                            height: visible ? 16 : 0

                                            Text {
                                                anchors.left: parent.left
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: parent.modelData
                                                color: root.panelInk
                                                font.family: root.mono
                                                font.pixelSize: 10
                                            }

                                            Text {
                                                anchors.right: parent.right
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: (totalTok / 1e6).toFixed(2) + "M tok"
                                                color: root.panelMuted
                                                font.family: root.mono
                                                font.pixelSize: 10
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Combined Activity Cadence Heatmap
                    AgentsContributionGrid {
                        width: parent.width
                        providers: aiPanel.providers
                        accentColor: aiPanel.dojiHyperLime
                        foreground: root.panelInk
                        dim: root.panelMuted
                        surface: root.panelFillIdle
                        borderColor: root.panelBorder
                        emptyCellColor: root.panelFillActive
                        fontFamily: root.mono
                    }
                }

                // ════════════════════════════════════════════════════════
                // VIEW 2: INDIVIDUAL AGENT TAB
                // ════════════════════════════════════════════════════════
                Column {
                    visible: !aiPanel.isOverview && !!aiPanel.currentProvider
                    width: parent.width
                    spacing: 12

                    // Hero summary card
                    Rectangle {
                        width: parent.width
                        implicitHeight: pCardCol.implicitHeight + 18
                        radius: 8
                        color: root.panelFillIdle
                        border.color: aiPanel.currentProvider ? aiPanel.alpha(aiPanel.providerBrandColor(aiPanel.currentProvider), 0.35) : "transparent"
                        border.width: 1

                        Column {
                            id: pCardCol
                            width: parent.width - 20
                            x: 10
                            y: 9
                            spacing: 10

                            Row {
                                width: parent.width
                                spacing: 8

                                Image {
                                    width: 22
                                    height: 22
                                    anchors.verticalCenter: parent.verticalCenter
                                    source: aiPanel.providerIcon(aiPanel.currentProvider)
                                    sourceSize: Qt.size(44, 44)
                                    fillMode: Image.PreserveAspectFit
                                }

                                Column {
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 2

                                    Text {
                                        text: aiPanel.currentProvider ? (aiPanel.currentProvider.providerName || aiPanel.currentProvider.name) : ""
                                        color: root.panelInk
                                        font.family: root.mono
                                        font.pixelSize: 13
                                        font.bold: true
                                    }

                                    Text {
                                        text: aiPanel.currentProvider ? ((aiPanel.currentProvider.tierLabel || "Pro") + (aiPanel.currentProvider.currentModel ? " · " + aiPanel.currentProvider.currentModel : "")) : ""
                                        color: root.panelMuted
                                        font.family: root.mono
                                        font.pixelSize: 10
                                    }
                                }
                            }

                            // Rate Limit Meters
                            Repeater {
                                model: (aiPanel.currentProvider && aiPanel.currentProvider.limits) ? aiPanel.currentProvider.limits : []

                                TactileMeter {
                                    required property var modelData
                                    value: (modelData.percent >= 0) ? modelData.percent : 0
                                    label: String(modelData.title || modelData.label || "LIMIT").toUpperCase()
                                    resetTime: usage.formatTimeRemaining(modelData.resetsAt)
                                    accentColor: modelData.modelId === "argon" ? aiPanel.dojiHyperLime : (modelData.modelId === "claude" ? aiPanel.dojiKineticOrange : aiPanel.providerBrandColor(aiPanel.currentProvider))
                                }
                            }

                            // Today telemetry
                            Item {
                                visible: !!aiPanel.currentProvider && aiPanel.currentProvider.todayTotalTokens > 0
                                width: parent.width
                                height: 16
                                Text {
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "Today's Volume"
                                    color: root.panelMuted
                                    font.family: root.mono
                                    font.pixelSize: 10
                                }
                                Text {
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: aiPanel.currentProvider ? ((aiPanel.currentProvider.todayTotalTokens / 1e6).toFixed(2) + "M tokens") : ""
                                    color: aiPanel.dojiHyperLime
                                    font.family: root.mono
                                    font.pixelSize: 10
                                    font.bold: true
                                }
                            }
                        }
                    }

                    // Single Provider Contribution Heatmap
                    AgentsContributionGrid {
                        width: parent.width
                        provider: aiPanel.currentProvider
                        accentColor: aiPanel.providerBrandColor(aiPanel.currentProvider)
                        foreground: root.panelInk
                        dim: root.panelMuted
                        surface: root.panelFillIdle
                        borderColor: root.panelBorder
                        emptyCellColor: root.panelFillActive
                        fontFamily: root.mono
                    }

                    // Dynamic Models List (auto-updates as new models are discovered)
                    Rectangle {
                        readonly property var rows: aiPanel.modelRowsFor(aiPanel.currentProvider)
                        visible: rows.length > 0
                        width: parent.width
                        implicitHeight: modelListCol.implicitHeight + 16
                        radius: 8
                        color: root.panelFillIdle
                        border.color: root.panelBorder
                        border.width: 1

                        Column {
                            id: modelListCol
                            width: parent.width - 20
                            x: 10
                            y: 8
                            spacing: 6

                            Text {
                                text: "MODELS (" + parent.parent.rows.length + ")"
                                color: root.panelMuted
                                font.family: root.mono
                                font.pixelSize: 10
                                font.bold: true
                                font.letterSpacing: 1
                            }

                            Repeater {
                                model: parent.parent.rows

                                Item {
                                    required property var modelData
                                    width: modelListCol.width
                                    height: 16

                                    Text {
                                        anchors.left: parent.left
                                        anchors.right: modelTokText.left
                                        anchors.rightMargin: 8
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: modelData.name
                                        color: modelData.total > 0 ? root.panelInk : root.panelMuted
                                        font.family: root.mono
                                        font.pixelSize: 10
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        id: modelTokText
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: modelData.total > 0 ? usage.formatTokenCount(modelData.total) : "ready"
                                        color: modelData.total > 0 ? aiPanel.providerBrandColor(aiPanel.currentProvider) : root.panelMuted
                                        font.family: root.mono
                                        font.pixelSize: 10
                                        font.bold: modelData.total > 0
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
