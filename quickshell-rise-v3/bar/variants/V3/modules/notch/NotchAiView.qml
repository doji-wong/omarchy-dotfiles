import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."

Item {
    id: aiView

    required property var root
    required property var drawer

    readonly property var aiData: drawer.aiData
    readonly property var providers: aiData ? (aiData.enabledProviders || []) : []
    property string selectedProviderId: "__overview__"
    property string sortMode: "all" // "all" | "session" | "weekly"
    property var antigravityProfiles: []
    property string activeAntigravityProfile: "primary"
    property string pendingLaunchProfile: ""
    property var promptedLimitKeys: ({})
    property bool switchPromptVisible: false
    property string switchPromptLimit: ""
    property string switchPromptTarget: ""

    readonly property bool isOverview: selectedProviderId === "__overview__"

    function loadAntigravityProfiles() {
        profileStatusProc.running = false
        profileStatusProc.running = true
    }

    function selectAntigravityProfile(id, launchIde) {
        if (!id) return
        pendingLaunchProfile = launchIde ? id : ""
        profileSelectProc.command = ["antigravity-profile", "select", id]
        profileSelectProc.running = false
        profileSelectProc.running = true
    }

    function activateAntigravityProfile(id) {
        selectAntigravityProfile(id, false)
    }

    function profileLabel(id) {
        for (var i = 0; i < antigravityProfiles.length; i++) {
            if (String(antigravityProfiles[i].id) === String(id))
                return String(antigravityProfiles[i].label || id)
        }
        return String(id)
    }

    function nextAntigravityProfile() {
        for (var i = 0; i < antigravityProfiles.length; i++) {
            var profile = antigravityProfiles[i]
            if (profile.enabled !== false && String(profile.id) !== activeAntigravityProfile)
                return String(profile.id)
        }
        return ""
    }

    function checkAntigravityLimits() {
        if (switchPromptVisible || !activeAntigravityProfile) return
        var target = nextAntigravityProfile()
        if (!target) return
        for (var i = 0; i < providers.length; i++) {
            var provider = providers[i]
            if (String(provider.providerId || "") !== "antigravity"
                || String(provider.accountId || "") !== activeAntigravityProfile) continue
            var limits = provider.limits || []
            for (var j = 0; j < limits.length; j++) {
                var limit = limits[j] || {}
                if (Number(limit.percent) < 1) continue
                var key = activeAntigravityProfile + "|" + String(limit.label || limit.title || j) + "|" + String(limit.resetsAt || "")
                if (promptedLimitKeys[key]) continue
                promptedLimitKeys[key] = true
                switchPromptLimit = String(limit.title || limit.label || "Antigravity allowance")
                switchPromptTarget = target
                switchPromptVisible = true
                return
            }
        }
    }

    onProvidersChanged: checkAntigravityLimits()
    onActiveAntigravityProfileChanged: checkAntigravityLimits()
    Component.onCompleted: loadAntigravityProfiles()

    Process {
        id: profileStatusProc
        command: ["antigravity-profile", "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var data = JSON.parse(this.text)
                    aiView.antigravityProfiles = data.profiles instanceof Array ? data.profiles : []
                    aiView.activeAntigravityProfile = String(data.activeProfile || "primary")
                } catch (e) {
                    aiView.antigravityProfiles = []
                }
            }
        }
    }

    Process {
        id: profileSelectProc
        command: []
        onExited: function(exitCode) {
            var launch = aiView.pendingLaunchProfile
            aiView.pendingLaunchProfile = ""
            if (exitCode !== 0) return
            aiView.loadAntigravityProfiles()
            if (launch) Quickshell.execDetached(["antigravity-profile", "ide", launch])
            if (aiView.aiData) aiView.aiData.refreshAll(true)
        }
    }

    readonly property color dojiKineticOrange: drawer.tone("#FF5500")
    readonly property color dojiHyperLime: drawer.tone("#D0FF00", "soft")
    readonly property color dojiTechnicalBlue: drawer.tone("#38BDF8")
    readonly property color dojiSolarAmber: drawer.tone("#FFAE00", "mid")

    function brandColor(p) {
        if (!p) return dojiKineticOrange
        var id = String(p.providerId || p.agentId || p.id || "").toLowerCase()
        if (id.indexOf("antigravity") >= 0) return dojiTechnicalBlue
        if (id.indexOf("claude") >= 0) return dojiKineticOrange
        if (id.indexOf("codex") >= 0) return dojiHyperLime
        if (id.indexOf("fireworks") >= 0) return dojiSolarAmber
        return dojiKineticOrange
    }

    function providerIcon(p) {
        if (!p) return Qt.resolvedUrl("../../assets/doji.svg")
        var id = String(p.providerId || p.agentId || p.id || "").toLowerCase()
        if (id.indexOf("antigravity") >= 0) return Qt.resolvedUrl("../../assets/antigravity.svg")
        if (id.indexOf("claude") >= 0) return Qt.resolvedUrl("../../assets/claude.svg")
        if (id.indexOf("codex") >= 0) return Qt.resolvedUrl("../../assets/codex.svg")
        if (id.indexOf("fireworks") >= 0) return Qt.resolvedUrl("../../assets/fireworks.svg")
        return Qt.resolvedUrl("../../assets/doji.svg")
    }

    function isAuthed(p) {
        if (!p || p.ready === false) return false
        var st = String(p.usageStatusText || "").toLowerCase()
        if (st.indexOf("auth") >= 0 || st.indexOf("login") >= 0 || st.indexOf("unavailable") >= 0) return false
        return (p.limits && p.limits.length > 0)
            || !!p.balance
            || Number(p.todayTotalTokens || 0) > 0
            || Number(p.totalPrompts || 0) > 0
    }

    function displayName(p) {
        var provider = String(p.providerName || p.name || p.id || "")
        var account = String(p.accountName || "")
        return String(p.providerId || "") === "antigravity" && account !== "" && antigravityProfiles.length > 1
            ? provider + " · " + account
            : provider
    }

    readonly property var navigationTabs: {
        var out = [{ providerId: "__overview__", label: "Overview", isOverview: true }]
        for (var i = 0; i < providers.length; i++) {
            var p = providers[i]
            var name = displayName(p)
            if (name === "Claude Code") name = "Claude"
            out.push({
                providerId: String(p.agentId || p.providerId || p.id || ""),
                label: name,
                isOverview: false
            })
        }
        return out
    }

    readonly property var authedAgents: {
        var list = []
        for (var i = 0; i < providers.length; i++) {
            var p = providers[i]
            if (!isAuthed(p)) continue
            var sLim = p.sessionLimit
            var wLim = p.weeklyLimit
            var sPct = (sLim && sLim.percent >= 0) ? sLim.percent : -1
            var wPct = (wLim && wLim.percent >= 0) ? wLim.percent : -1
            if (sortMode === "session" && sPct < 0) continue
            if (sortMode === "weekly" && wPct < 0) continue
            list.push({
                provider: p,
                id: String(p.agentId || p.providerId || p.id || ""),
                name: displayName(p),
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

    readonly property var currentProvider: {
        if (isOverview) return null
        for (var i = 0; i < providers.length; i++) {
            var p = providers[i]
            var id = String(p.agentId || p.providerId || p.id || "")
            if (id === selectedProviderId) return p
        }
        return providers.length > 0 ? providers[0] : null
    }

    component QuotaMeter: Column {
        id: qm
        property real value: 0
        property string label: ""
        property string resetText: ""
        property color accentColor: aiView.dojiKineticOrange

        width: parent ? parent.width : 0
        spacing: 4

        Item {
            width: parent.width
            height: 15
            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: qm.label
                color: drawer.muted
                font.family: "Adwaita Sans"
                font.pixelSize: 10
                font.weight: Font.Medium
            }
            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                Text {
                    visible: qm.resetText !== ""
                    textFormat: Text.PlainText
                    text: qm.resetText
                    color: drawer.subMuted
                    font.family: root.mono
                    font.pixelSize: 9
                }
                Text {
                    textFormat: Text.PlainText
                    text: Math.round(Math.max(0, Math.min(1, qm.value)) * 100) + "%"
                    color: drawer.ink
                    font.family: root.mono
                    font.pixelSize: 10
                    font.weight: Font.Bold
                }
            }
        }

        Rectangle {
            width: parent.width
            height: 6
            radius: 3
            color: drawer.pitchBlack ? Qt.rgba(1, 1, 1, 0.09) : root.panelFillIdle

            Rectangle {
                width: parent.width * Math.max(0, Math.min(1, qm.value))
                height: parent.height
                radius: 3
                color: qm.value >= 0.90 ? drawer.tone("#F97316") : qm.accentColor
                Behavior on width { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 10

        // ── Provider Tabs + Mode Filters + Refresh / Widget Toggle ──
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 30
            spacing: 8

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 30
                radius: 15
                color: drawer.segmentTrackBg
                border.width: 1
                border.color: drawer.cardBorder
                clip: true

                Flickable {
                    anchors.fill: parent
                    anchors.margins: 3
                    contentWidth: tabRow.implicitWidth
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    Row {
                        id: tabRow
                        spacing: 3

                        Repeater {
                            model: aiView.navigationTabs
                            delegate: Rectangle {
                                required property var modelData
                                readonly property bool active: aiView.selectedProviderId === modelData.providerId
                                height: 24
                                width: Math.round(aiTabLbl.implicitWidth) + 16
                                radius: 12
                                color: active
                                    ? drawer.segmentThumbBg
                                    : (atM.containsMouse ? Qt.rgba(drawer.ink.r, drawer.ink.g, drawer.ink.b, 0.08) : "transparent")
                                border.width: active ? 1 : 0
                                border.color: active ? drawer.hoverRim : "transparent"

                                Text {
                                    id: aiTabLbl
                                    anchors.centerIn: parent
                                    textFormat: Text.PlainText
                                    text: modelData.label
                                    color: active ? drawer.segmentThumbText : drawer.muted
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 10
                                    font.weight: active ? Font.DemiBold : Font.Medium
                                }
                                MouseArea {
                                    id: atM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        aiView.selectedProviderId = modelData.providerId
                                        if (!modelData.isOverview) root.aiTool = modelData.providerId
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Sort filter when in Overview
            Row {
                visible: aiView.isOverview
                spacing: 3
                Repeater {
                    model: [
                        { id: "all", label: "All" },
                        { id: "session", label: "5h" },
                        { id: "weekly", label: "7d" }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool active: aiView.sortMode === modelData.id
                        height: 26
                        width: Math.round(smLbl.implicitWidth) + 14
                        radius: 13
                        color: active ? drawer.segmentThumbBg : (smM.containsMouse ? drawer.pillHover : drawer.pillBg)
                        border.width: 1
                        border.color: active ? drawer.hoverRim : drawer.pillRim

                        Text {
                            id: smLbl
                            anchors.centerIn: parent
                            textFormat: Text.PlainText
                            text: modelData.label
                            color: active ? drawer.segmentThumbText : drawer.muted
                            font.family: root.mono
                            font.pixelSize: 10
                            font.weight: active ? Font.Bold : Font.Medium
                        }
                        MouseArea {
                            id: smM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: aiView.sortMode = modelData.id
                        }
                    }
                }
            }

            // Desktop Widget toggle
            Rectangle {
                Layout.preferredWidth: Math.round(dwLbl.implicitWidth) + 16
                Layout.preferredHeight: 26
                radius: 13
                color: root.aiDesktopWidgetVisible
                    ? Qt.rgba(drawer.liveGreen.r, drawer.liveGreen.g, drawer.liveGreen.b, 0.16)
                    : (dwM.containsMouse ? drawer.pillHover : drawer.pillBg)
                border.width: 1
                border.color: root.aiDesktopWidgetVisible
                    ? Qt.rgba(drawer.liveGreen.r, drawer.liveGreen.g, drawer.liveGreen.b, 0.45)
                    : drawer.pillRim

                Text {
                    id: dwLbl
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: root.aiDesktopWidgetVisible ? "Widget: On" : "Widget: Off"
                    color: root.aiDesktopWidgetVisible ? drawer.liveGreen : drawer.muted
                    font.family: "Adwaita Sans"
                    font.pixelSize: 10
                    font.weight: Font.Medium
                }
                MouseArea {
                    id: dwM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.toggleAiWidget()
                }
            }

            // Refresh button
            Rectangle {
                Layout.preferredWidth: 26
                Layout.preferredHeight: 26
                radius: 13
                color: refM.containsMouse ? drawer.pillHover : drawer.pillBg
                border.width: 1
                border.color: drawer.pillRim

                IconText {
                    anchors.centerIn: parent
                    text: "\uE5D5"
                    font.pixelSize: 14
                    color: drawer.ink
                }
                MouseArea {
                    id: refM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (aiView.aiData) aiView.aiData.refreshAll(true)
                }
            }
        }

        // ── Body Content ──
        Flickable {
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: width
            contentHeight: aiBodyCol.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            clip: true

            Column {
                id: aiBodyCol
                width: parent.width
                spacing: 10

                // 1) Overview 2-Column Bento Cards + Activity Cadence
                Column {
                    visible: aiView.isOverview
                    width: parent.width
                    spacing: 10

                    Rectangle {
                        visible: aiView.authedAgents.length === 0
                        width: parent.width
                        height: 68
                        radius: 14
                        color: drawer.cardBg
                        border.width: 1
                        border.color: drawer.cardBorder
                        Text {
                            anchors.centerIn: parent
                            textFormat: Text.PlainText
                            text: "No active AI agent records found. Run an agent to collect usage."
                            color: drawer.muted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 12
                        }
                    }

                    Grid {
                        width: parent.width
                        columns: 2
                        columnSpacing: 10
                        rowSpacing: 10
                        visible: aiView.authedAgents.length > 0

                        Repeater {
                            model: aiView.authedAgents

                            delegate: Rectangle {
                                id: agCard
                                required property var modelData
                                readonly property color bCol: aiView.brandColor(modelData.provider)
                                width: Math.floor((parent.width - 10) / 2)
                                height: agCol.implicitHeight + 22
                                radius: 14
                                color: agMouse.containsMouse ? drawer.cardHover : drawer.cardBg
                                border.width: 1
                                border.color: agMouse.containsMouse
                                    ? Qt.rgba(bCol.r, bCol.g, bCol.b, 0.45)
                                    : drawer.cardBorder

                                MouseArea {
                                    id: agMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        aiView.selectedProviderId = agCard.modelData.id
                                        root.aiTool = agCard.modelData.id
                                    }
                                }

                                Column {
                                    id: agCol
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    anchors.margins: 11
                                    spacing: 8

                                    Item {
                                        width: parent.width
                                        height: 20

                                        Row {
                                            anchors.left: parent.left
                                            anchors.verticalCenter: parent.verticalCenter
                                            spacing: 7

                                            Image {
                                                width: 16
                                                height: 16
                                                anchors.verticalCenter: parent.verticalCenter
                                                source: aiView.providerIcon(agCard.modelData.provider)
                                                sourceSize: Qt.size(32, 32)
                                                fillMode: Image.PreserveAspectFit
                                            }
                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                textFormat: Text.PlainText
                                                text: agCard.modelData.name
                                                color: drawer.ink
                                                font.family: "Adwaita Sans"
                                                font.pixelSize: 12
                                                font.weight: Font.Bold
                                            }
                                        }

                                        Rectangle {
                                            anchors.right: parent.right
                                            anchors.verticalCenter: parent.verticalCenter
                                            height: 18
                                            width: agTierLbl.implicitWidth + 10
                                            radius: 9
                                            color: Qt.rgba(agCard.bCol.r, agCard.bCol.g, agCard.bCol.b, 0.14)
                                            border.width: 1
                                            border.color: Qt.rgba(agCard.bCol.r, agCard.bCol.g, agCard.bCol.b, 0.35)

                                            Text {
                                                id: agTierLbl
                                                anchors.centerIn: parent
                                                textFormat: Text.PlainText
                                                text: agCard.modelData.tier
                                                color: agCard.bCol
                                                font.family: root.mono
                                                font.pixelSize: 9
                                                font.weight: Font.Bold
                                            }
                                        }
                                    }

                                    QuotaMeter {
                                        visible: agCard.modelData.sessionPercent >= 0
                                        value: Math.max(0, agCard.modelData.sessionPercent)
                                        label: "5h Session"
                                        resetText: (aiView.aiData && agCard.modelData.sessionLimit && agCard.modelData.sessionLimit.resetsAt)
                                            ? ("Reset " + aiView.aiData.formatTimeRemaining(agCard.modelData.sessionLimit.resetsAt))
                                            : ""
                                        accentColor: agCard.bCol
                                    }

                                    QuotaMeter {
                                        visible: agCard.modelData.weeklyPercent >= 0
                                        value: Math.max(0, agCard.modelData.weeklyPercent)
                                        label: "Weekly Allowance"
                                        resetText: (aiView.aiData && agCard.modelData.weeklyLimit && agCard.modelData.weeklyLimit.resetsAt)
                                            ? ("Reset " + aiView.aiData.formatTimeRemaining(agCard.modelData.weeklyLimit.resetsAt))
                                            : ""
                                        accentColor: aiView.dojiHyperLime
                                    }
                                }
                            }
                        }
                    }

                    AgentsContributionGrid {
                        width: parent.width
                        providers: aiView.providers
                        accentColor: aiView.dojiHyperLime
                        fontFamily: root.mono
                    }
                }

                // 2) Single Provider Detail View
                Column {
                    visible: !aiView.isOverview && aiView.currentProvider !== null
                    width: parent.width
                    spacing: 10

                    Rectangle {
                        width: parent.width
                        height: spCol.implicitHeight + 24
                        radius: 15
                        color: drawer.cardBg
                        border.width: 1
                        border.color: drawer.cardBorder

                        Column {
                            id: spCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 12
                            spacing: 10

                            Item {
                                width: parent.width
                                height: 26

                                Row {
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 8

                                    Image {
                                        width: 20; height: 20
                                        anchors.verticalCenter: parent.verticalCenter
                                        source: aiView.providerIcon(aiView.currentProvider)
                                        sourceSize: Qt.size(40, 40)
                                        fillMode: Image.PreserveAspectFit
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        textFormat: Text.PlainText
                                        text: aiView.currentProvider ? (aiView.currentProvider.providerName || aiView.currentProvider.name || "") : ""
                                        color: drawer.ink
                                        font.family: "Adwaita Sans"
                                        font.pixelSize: 14
                                        font.weight: Font.Bold
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        textFormat: Text.PlainText
                                        text: aiView.currentProvider ? ((aiView.currentProvider.tierLabel || "Pro") + (aiView.currentProvider.currentModel ? " · " + aiView.currentProvider.currentModel : "")) : ""
                                        color: drawer.muted
                                        font.family: root.mono
                                        font.pixelSize: 10
                                    }
                                }

                                Text {
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: !!aiView.currentProvider && aiView.currentProvider.todayTotalTokens > 0
                                    textFormat: Text.PlainText
                                    text: aiView.currentProvider ? ((aiView.currentProvider.todayTotalTokens / 1e6).toFixed(2) + "M today") : ""
                                    color: aiView.dojiHyperLime
                                    font.family: root.mono
                                    font.pixelSize: 11
                                    font.weight: Font.Bold
                                }
                            }

                            Repeater {
                                model: (aiView.currentProvider && aiView.currentProvider.limits) ? aiView.currentProvider.limits : []
                                delegate: QuotaMeter {
                                    required property var modelData
                                    value: modelData.percent >= 0 ? modelData.percent : 0
                                    label: String(modelData.title || modelData.label || "Limit")
                                    resetText: (aiView.aiData && modelData.resetsAt)
                                        ? ("Reset " + aiView.aiData.formatTimeRemaining(modelData.resetsAt))
                                        : ""
                                    accentColor: modelData.modelId === "argon"
                                        ? aiView.dojiHyperLime
                                        : aiView.brandColor(aiView.currentProvider)
                                }
                            }
                        }
                    }

                    AgentsContributionGrid {
                        width: parent.width
                        provider: aiView.currentProvider
                        accentColor: aiView.brandColor(aiView.currentProvider)
                        fontFamily: root.mono
                    }
                }
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        visible: switchPromptVisible
        z: 20
        radius: 14
        color: Qt.rgba(drawer.cardBg.r, drawer.cardBg.g, drawer.cardBg.b, 0.97)
        border.width: 1
        border.color: Qt.rgba(dojiTechnicalBlue.r, dojiTechnicalBlue.g, dojiTechnicalBlue.b, 0.55)

        Column {
            anchors.centerIn: parent
            width: Math.min(parent.width - 36, 360)
            spacing: 10
            Text { width: parent.width; textFormat: Text.PlainText; text: "Antigravity allowance reached"; color: drawer.ink; font.family: "Adwaita Sans"; font.pixelSize: 15; font.weight: Font.Bold; wrapMode: Text.Wrap }
            Text { width: parent.width; textFormat: Text.PlainText; text: switchPromptLimit + " is at 100%. Activate " + profileLabel(switchPromptTarget) + "?"; color: drawer.muted; font.family: "Adwaita Sans"; font.pixelSize: 11; wrapMode: Text.Wrap }
            Text { width: parent.width; textFormat: Text.PlainText; text: "New CLI, IDE, and ADE sessions will use this profile. Existing sessions remain unchanged."; color: drawer.subMuted; font.family: "Adwaita Sans"; font.pixelSize: 10; wrapMode: Text.Wrap }
            Row {
                spacing: 8
                Rectangle {
                    width: 68; height: 28; radius: 14; color: drawer.pillBg; border.width: 1; border.color: drawer.pillRim
                    Text { anchors.centerIn: parent; textFormat: Text.PlainText; text: "Later"; color: drawer.muted; font.family: "Adwaita Sans"; font.pixelSize: 10 }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: switchPromptVisible = false }
                }
                Rectangle {
                    width: 100; height: 28; radius: 14; color: dojiTechnicalBlue
                    Text { anchors.centerIn: parent; textFormat: Text.PlainText; text: "Switch"; color: drawer.pitchBlack ? "#000000" : "#FFFFFF"; font.family: "Adwaita Sans"; font.pixelSize: 10; font.weight: Font.DemiBold }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { var target = switchPromptTarget; switchPromptVisible = false; activateAntigravityProfile(target) } }
                }
            }
        }
    }
}
