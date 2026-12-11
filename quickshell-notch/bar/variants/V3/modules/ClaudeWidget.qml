import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io

// DOJI AI Agent Bar Widget: displays the active AI agent (Antigravity, Claude,
// Codex, Fireworks) with its brand mark, bottom-up limit fill, and usage percentage.
// Clicking toggles the full DOJI AI Agent Panel.
Item {
    id: rootMod
    required property var root

    AgentsData {
        id: usage
    }

    readonly property var providers: usage.enabledProviders || []

    // Select active provider: prefer selected tool, then antigravity, or first authed provider
    readonly property var activeProvider: {
        if (!providers || providers.length === 0) return null
        // If theme.aiTool matches one of the providers, pick it
        var tool = String(root.aiTool || "").toLowerCase()
        if (tool.length > 0) {
            for (var i = 0; i < providers.length; i++) {
                var pId = String(providers[i].providerId || providers[i].id || "").toLowerCase()
                if (pId === tool || pId.indexOf(tool) >= 0 || tool.indexOf(pId) >= 0) return providers[i]
            }
        }
        // Default to antigravity if available
        for (var j = 0; j < providers.length; j++) {
            var id = String(providers[j].providerId || providers[j].id || "").toLowerCase()
            if (id.indexOf("antigravity") >= 0) return providers[j]
        }
        return providers[0]
    }

    readonly property string providerId: {
        if (activeProvider) return String(activeProvider.providerId || activeProvider.id || "").toLowerCase()
        var tool = String(root.aiTool || "").toLowerCase()
        if (tool.length > 0) return tool
        return ""
    }
    readonly property string providerName: activeProvider ? String(activeProvider.providerName || activeProvider.name || "Agent") : "Agent"
    readonly property string tierLabel: activeProvider ? String(activeProvider.tierLabel || "") : ""

    // Limits
    readonly property var sessionLimit: {
        if (!activeProvider) return null
        if (activeProvider.sessionLimit) return activeProvider.sessionLimit
        var lims = activeProvider.limits
        if (Array.isArray(lims)) {
            for (var i = 0; i < lims.length; i++) {
                var lim = lims[i]
                if (!lim) continue
                var t = String(lim.title || lim.label || "").toLowerCase()
                if (!lim.modelId && (t.indexOf("session") >= 0 || t.indexOf("5h") >= 0 || t.indexOf("5-hour") >= 0)) return lim
            }
        }
        return null
    }

    readonly property var weeklyLimit: {
        if (!activeProvider) return null
        if (activeProvider.weeklyLimit) return activeProvider.weeklyLimit
        var lims = activeProvider.limits
        if (Array.isArray(lims)) {
            for (var i = 0; i < lims.length; i++) {
                var lim = lims[i]
                if (!lim) continue
                var t = String(lim.title || lim.label || "").toLowerCase()
                if (!lim.modelId && (t.indexOf("weekly") >= 0 || t.indexOf("7d") >= 0 || t.indexOf("7-day") >= 0)) return lim
            }
        }
        return null
    }

    readonly property var activeLimit: activeProvider ? (activeProvider.activeLimit || sessionLimit || weeklyLimit || (Array.isArray(activeProvider.limits) && activeProvider.limits[0])) : null

    readonly property int pct: {
        if (sessionLimit && sessionLimit.percent >= 0) return Math.round(sessionLimit.percent * 100)
        if (activeLimit && activeLimit.percent >= 0) return Math.round(activeLimit.percent * 100)
        return 0
    }
    readonly property int pctStep: Math.round(pct / 5) * 5

    readonly property bool hasSignal: providers.length > 0 || agActive || clActive || cxActive
    readonly property bool alarming: Boolean(
        (activeLimit && activeLimit.percent >= 0.9)
        || (sessionLimit && sessionLimit.percent >= 0.9)
        || (weeklyLimit && weeklyLimit.percent >= 0.9)
    )

    // Brand icon
    readonly property url logoSource: {
        if (providerId.indexOf("antigravity") >= 0) return Qt.resolvedUrl("../assets/antigravity.svg")
        if (providerId.indexOf("claude") >= 0) return Qt.resolvedUrl("../assets/claude.svg")
        if (providerId.indexOf("codex") >= 0) return Qt.resolvedUrl("../assets/codex.svg")
        if (providerId.indexOf("fireworks") >= 0) return Qt.resolvedUrl("../assets/fireworks.svg")
        return Qt.resolvedUrl("../assets/doji.svg")
    }

    // Brand color
    readonly property color brandColor: {
        if (root.styleDarkMode) return "#FFFFFF"
        if (alarming) return "#FF5500" // Kinetic Orange
        if (providerId.indexOf("antigravity") >= 0) return "#0066FF" // Technical Blue
        if (providerId.indexOf("claude") >= 0) return "#FF5500" // Kinetic Orange
        if (providerId.indexOf("codex") >= 0) return "#D0FF00" // Hyper Lime
        if (providerId.indexOf("fireworks") >= 0) return "#FFAE00" // Solar Amber
        return root.seal
    }

    // Active process detection
    property bool agActive: false
    property bool clActive: false
    property bool cxActive: false

    Process {
        id: detectProc
        command: ["bash", "-c", "pgrep -f '(antigravity|agy)' >/dev/null 2>&1 && echo -n '1' || echo -n '0'; pgrep -x claude >/dev/null 2>&1 && echo -n '1' || echo -n '0'; pgrep -xa codex 2>/dev/null | grep -vq app-server && echo -n '1' || echo -n '0'"]
        stdout: StdioCollector {
            onStreamFinished: {
                var s = this.text.trim()
                if (s.length >= 3) {
                    rootMod.agActive = s.charAt(0) === '1'
                    rootMod.clActive = s.charAt(1) === '1'
                    rootMod.cxActive = s.charAt(2) === '1'
                }
            }
        }
    }

    Timer {
        interval: 5000
        running: root.modClaude || root.aiUsageVisible
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            detectProc.running = false
            detectProc.running = true
        }
    }

    readonly property bool shown: hasSignal && root.modClaude

    readonly property string tooltipText: {
        var lines = ["DOJI AI Agents"]
        for (var i = 0; i < providers.length; i++) {
            var p = providers[i]
            var name = String(p.providerName || p.name || p.id)
            var tier = String(p.tierLabel || "")
            lines.push("── " + name + (tier ? " (" + tier + ")" : "") + " ──")

            if (p.sessionLimit && p.sessionLimit.percent >= 0) {
                var sp = Math.round(p.sessionLimit.percent * 100)
                var sr = usage.formatTimeRemaining(p.sessionLimit.resetsAt)
                lines.push("  5h session: " + sp + "%" + (sr ? " (reset in " + sr + ")" : ""))
            }
            if (p.weeklyLimit && p.weeklyLimit.percent >= 0) {
                var wp = Math.round(p.weeklyLimit.percent * 100)
                var wr = usage.formatTimeRemaining(p.weeklyLimit.resetsAt)
                lines.push("  Weekly: " + wp + "%" + (wr ? " (reset in " + wr + ")" : ""))
            }
            if (p.todayTotalTokens > 0) {
                lines.push("  Today: " + (p.todayTotalTokens / 1e6).toFixed(2) + "M tokens")
            }
            if (p.currentModel) {
                lines.push("  Model: " + p.currentModel)
            }
        }
        return lines.join("\n")
    }

    visible: implicitWidth > 0.5
    implicitWidth: shown ? row.implicitWidth + 18 : 0
    implicitHeight: 28
    opacity: shown ? 1 : 0

    Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

    // ── background pill ──
    Rectangle {
        x: 0
        anchors.verticalCenter: parent.verticalCenter
        width: Math.round(row.width) + 18
        height: root.pillH
        radius: root.pillRadius
        color: root.pill
        border.color: rootMod.alarming ? root.monoColor("#FF5500") : root.pillBorder
        border.width: rootMod.alarming ? 1.5 : root.pillBorderW
        PillShadow { theme: root }
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6

        // Logo with bottom-to-top usage fill
        Item {
            id: iconItem
            anchors.verticalCenter: parent.verticalCenter
            width: 15
            height: 15

            Image {
                id: iconBase
                anchors.fill: parent
                source: rootMod.logoSource
                sourceSize: Qt.size(30, 30)
                fillMode: Image.PreserveAspectFit
                opacity: 0.35
                layer.enabled: true
                layer.effect: ShaderEffect {
                    property color tintColor: root.widgetContentColor("G7", root.ink)
                    fragmentShader: Qt.resolvedUrl("../shaders/logo-tint.frag.qsb")
                }
            }

            Item {
                clip: true
                width: parent.width
                anchors.bottom: parent.bottom
                height: rootMod.pctStep > 0
                    ? Math.min(parent.height, Math.max(parent.height * rootMod.pctStep / 100, parent.height * 0.20))
                    : 0
                Behavior on height { NumberAnimation { duration: 600; easing.type: Easing.OutCubic } }

                Image {
                    width: iconItem.width
                    height: iconItem.height
                    anchors.bottom: parent.bottom
                    source: rootMod.logoSource
                    sourceSize: Qt.size(30, 30)
                    fillMode: Image.PreserveAspectFit
                    layer.enabled: true
                    layer.effect: ShaderEffect {
                        property color tintColor: rootMod.brandColor
                        fragmentShader: Qt.resolvedUrl("../shaders/logo-tint.frag.qsb")
                    }
                }
            }
        }

        UiText {
            anchors.verticalCenter: parent.verticalCenter
            text: rootMod.pct > 0 ? String(rootMod.pct).padStart(2, "0") + "%" : "··"
            readonly property color idleTint: root.widgetContentColor("G7", root.ink)
            color: rootMod.alarming ? root.monoColor("#FF5500") : (rootMod.pct > 0 ? rootMod.brandColor : Qt.rgba(idleTint.r, idleTint.g, idleTint.b, 0.75))
            font.family: root.mono
            font.pixelSize: 12
            font.weight: rootMod.pct > 0 ? Font.Medium : Font.Normal
            Behavior on color { ColorAnimation { duration: 200 } }
        }
    }

    TooltipMixin {
        id: tip
        root: rootMod.root
        owner: rootMod
        text: rootMod.tooltipText
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onEntered: if (shown) { usage.refreshLimits(); tip.show() }
        onExited: { tip.hide() }
        onClicked: function(mouse) {
            tip.hide()
            if (mouse.button === Qt.RightButton) {
                // Launch agent
                var cmd = "omarchy-agent --pick"
                if (rootMod.providerId.indexOf("antigravity") >= 0) cmd = "antigravity-ide"
                else if (rootMod.providerId.indexOf("claude") >= 0) cmd = "claude"
                else if (rootMod.providerId.indexOf("codex") >= 0) cmd = "codex"
                else if (rootMod.providerId.indexOf("fireworks") >= 0) cmd = "fireworks"
                Quickshell.execDetached(["bash", "-c", cmd])
            } else if (mouse.button === Qt.MiddleButton) {
                // Cycle through tools
                if (providers.length > 1) {
                    var curId = rootMod.providerId
                    var curIdx = -1
                    for (var i = 0; i < providers.length; i++) {
                        var pId = String(providers[i].providerId || providers[i].id || "").toLowerCase()
                        if (pId === curId || (curId.length > 0 && pId.indexOf(curId) >= 0)) { curIdx = i; break }
                    }
                    var nextP = providers[(curIdx + 1) % providers.length]
                    root.aiTool = String(nextP.providerId || nextP.id || "")
                }
            } else {
                root.aiUsageVisible = !root.aiUsageVisible
            }
        }
    }
}
