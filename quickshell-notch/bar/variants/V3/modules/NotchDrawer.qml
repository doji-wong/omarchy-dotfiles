import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import "../IconMap.js" as IconMap
import "notch" as NotchViews

Item {
    id: drawer

    required property var root
    property var screen: null
    property var mascotStatusService: null

    readonly property alias weatherWidget: drawerWeather
    readonly property alias netWidget: netSourceWidget
    readonly property alias audioWidget: audioSourceWidget
    readonly property alias brightnessWidget: brightnessSourceWidget

    readonly property bool pitchBlack: root.notchPitchBlack
    readonly property bool monoDark: !pitchBlack && root.styleDarkMode
    readonly property bool lightSurface: !pitchBlack && (root.panelInk.r * 0.299 + root.panelInk.g * 0.587 + root.panelInk.b * 0.114 < 0.5)
    readonly property color ink: pitchBlack ? "#FFFFFF" : root.panelInk
    readonly property color muted: pitchBlack ? Qt.rgba(1, 1, 1, 0.56) : root.panelMuted
    readonly property color subMuted: pitchBlack ? Qt.rgba(1, 1, 1, 0.38) : root.panelMuted
    readonly property color cardBg: pitchBlack
        ? "#121215"
        : (monoDark ? Qt.rgba(1, 1, 1, 0.055) : (lightSurface ? Qt.rgba(0, 0, 0, 0.055) : Qt.rgba(ink.r, ink.g, ink.b, 0.065)))
    readonly property color cardHover: pitchBlack
        ? "#1A1A1E"
        : (monoDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(accent.r, accent.g, accent.b, 0.13))
    readonly property color cardBorder: pitchBlack ? Qt.rgba(1, 1, 1, 0.085) : (monoDark ? Qt.rgba(1, 1, 1, 0.11) : root.panelSep)
    readonly property color badgeBg: pitchBlack ? Qt.rgba(1, 1, 1, 0.075) : Qt.rgba(ink.r, ink.g, ink.b, 0.075)
    readonly property color pillBg: pitchBlack ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(ink.r, ink.g, ink.b, 0.07)
    readonly property color pillHover: pitchBlack ? Qt.rgba(1, 1, 1, 0.14) : root.panelFillHover
    readonly property color pillRim: pitchBlack ? Qt.rgba(1, 1, 1, 0.08) : (monoDark ? Qt.rgba(1, 1, 1, 0.12) : root.panelSep)
    readonly property color segmentTrackBg: pitchBlack ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(ink.r, ink.g, ink.b, 0.07)
    readonly property color segmentThumbBg: pitchBlack ? Qt.rgba(1, 1, 1, 0.16) : root.panelAccent
    readonly property color segmentThumbText: pitchBlack ? "#FFFFFF" : root.panelOnAccent
    readonly property color subtleBg: pitchBlack ? Qt.rgba(1, 1, 1, 0.035) : Qt.rgba(ink.r, ink.g, ink.b, 0.045)
    readonly property color hoverRim: pitchBlack ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(ink.r, ink.g, ink.b, 0.22)
    readonly property color accent: pitchBlack ? "#60A5FA" : root.panelAccent
    readonly property color onAccent: pitchBlack ? "#09090B" : root.panelOnAccent
    readonly property color accentTintBg: Qt.rgba(accent.r, accent.g, accent.b, monoDark ? 0.16 : 0.20)
    readonly property color accentTintRim: Qt.rgba(accent.r, accent.g, accent.b, monoDark ? 0.36 : 0.45)
    readonly property color liveGreen: monoDark ? "#FFFFFF" : "#22C55E"

    function tone(fallback, level) {
        if (!monoDark) return fallback
        if (level === "soft") return Qt.color("#D4D4D8")
        if (level === "mid") return Qt.color("#A1A1AA")
        if (level === "dim") return Qt.color("#71717A")
        if (level === "dark") return Qt.color("#09090B")
        return Qt.color("#FFFFFF")
    }

    // ── Live Greeting & Date (refreshed dynamically; no digital clock) ──
    property int timeTick: 0
    readonly property string greetingText: {
        void(timeTick)
        var h = (new Date()).getHours()
        if (h >= 5 && h < 12) return "Good morning"
        if (h >= 12 && h < 17) return "Good afternoon"
        if (h >= 17 && h < 22) return "Good evening"
        return "Good night"
    }
    readonly property string dateText: {
        void(timeTick)
        return Qt.formatDate(new Date(), "dddd, MMMM d")
    }
    Timer {
        interval: 60000
        running: drawer.root.notchExpanded
        repeat: true
        onTriggered: drawer.timeTick++
    }
    function refreshExpandedState() {
        if (drawer.root.notchExpanded) {
            drawer.timeTick++
            btBentoProc.running = false
            btBentoProc.running = true
            if (drawer.root.hasBacklight)
                brightnessSourceWidget.refreshBrightness()
            if (!drawerWeather.weatherLoaded)
                drawerWeather.refresh(false)
        }
        drawer.syncModuleLoader()
    }

    Component.onCompleted: drawer.refreshExpandedState()

    Connections {
        target: drawer.root
        function onNotchExpandedChanged() {
            drawer.refreshExpandedState()
        }
    }

    onInModuleDetailChanged: syncModuleLoader()
    onActiveModuleSourceChanged: syncModuleLoader()
    function syncModuleLoader() {
        if (drawer.inModuleDetail && drawer.root.notchExpanded && drawer.activeModuleSource !== "") {
            moduleLoader.setSource(drawer.activeModuleSource, {
                root: drawer.root,
                drawer: drawer
            })
        } else {
            moduleLoader.source = ""
        }
    }

    // ── Local MPRIS Music State (for Music Bento Card only; idle notch stays clean) ──
    readonly property var mprisPlayers: Mpris.players ? Mpris.players.values : []
    readonly property var activePlayer: {
        var list = mprisPlayers || []
        if (list.length === 0) return null
        for (var i = 0; i < list.length; i++) {
            var p = list[i]
            if (p && p.isPlaying) return p
        }
        for (var j = 0; j < list.length; j++) {
            var tp = list[j]
            if (tp && (tp.trackTitle || tp.trackArtist || tp.trackArtUrl)) return tp
        }
        return list[0]
    }
    readonly property bool hasPlayer: activePlayer !== null
    readonly property string trackTitle: activePlayer && activePlayer.trackTitle
        ? activePlayer.trackTitle
        : (hasPlayer ? (activePlayer.identity || "Active Media") : "No media playing")
    readonly property string trackSubtitle: {
        if (!activePlayer) return "Idle"
        var artist = activePlayer.trackArtist || ""
        var state = activePlayer.isPlaying ? "Playing" : "Paused"
        return artist ? artist : state
    }
    MprisArtwork { id: drawerArtwork; player: drawer.activePlayer }
    readonly property string trackAlbum: activePlayer && activePlayer.trackAlbum
        ? String(activePlayer.trackAlbum) : ""
    readonly property string artUrl: drawerArtwork.source
    readonly property bool isPlaying: activePlayer ? !!activePlayer.isPlaying : false

    function togglePlayPause() {
        var p = activePlayer
        if (!p) return
        if (p.canTogglePlaying) p.togglePlaying()
        else if (p.isPlaying && p.canPause) p.pause()
        else if (!p.isPlaying && p.canPlay) p.play()
    }
    function nextTrack() {
        if (activePlayer && activePlayer.canGoNext) activePlayer.next()
    }
    function prevTrack() {
        if (activePlayer && activePlayer.canGoPrevious) activePlayer.previous()
    }
    function toggleShuffle() {
        if (activePlayer && activePlayer.shuffleSupported)
            activePlayer.shuffle = !activePlayer.shuffle
    }
    function cycleLoopState() {
        if (!activePlayer || !activePlayer.loopSupported) return
        if (activePlayer.loopState === MprisLoopState.None)
            activePlayer.loopState = MprisLoopState.Playlist
        else if (activePlayer.loopState === MprisLoopState.Playlist)
            activePlayer.loopState = MprisLoopState.Track
        else
            activePlayer.loopState = MprisLoopState.None
    }

    // ── Live AI Agents Data (for AI Agent Usage Bento Card & In-Notch AI View) ──
    readonly property alias aiData: bentoAiData
    AgentsData { id: bentoAiData }

    // ── In-Notch Detail View Metadata ──
    readonly property bool inModuleDetail: drawer.root.notchActiveTab === "home" && drawer.root.notchActiveModule !== ""
    readonly property string activeModuleTitle: {
        var m = drawer.root.notchActiveModule
        if (m === "system") return "System Telemetry"
        if (m === "ai") return "AI Agent Usage"
        if (m === "notification") return "Notifications"
        if (m === "music") return "Now Playing"
        if (m === "bluetooth") return "Bluetooth"
        if (m === "network") return "Network"
        if (m === "audio") return "Audio"
        if (m === "updates") return "System Updates"
        if (m === "weather") return "Weather"
        if (m === "clock_calendar") return "Clock & Calendar"
        if (m === "screenrecord") return "Screen Recorder"
        if (m === "settings") return "Settings"
        if (m === "focus") return "Flight Focus"
        return ""
    }
    readonly property string activeModuleGlyph: {
        var m = drawer.root.notchActiveModule
        if (m === "system") return "\uE322"
        if (m === "ai") return "\uE6E1"
        if (m === "notification") return root.notifSilenced ? "\uE7F6" : "\uE7F4"
        if (m === "music") return "\uE405"
        if (m === "bluetooth") return IconMap.icon(btPowered ? (btConnectedCount > 0 ? "bluetooth_connected" : "bluetooth") : "bluetooth_disabled")
        if (m === "network") return netSourceWidget.mode === "wifi"
            ? IconMap.icon(netSourceWidget.wifiIconName)
            : (netSourceWidget.mode === "ethernet" ? IconMap.icon("lan") : IconMap.icon("wifi_off"))
        if (m === "audio") return audioSourceWidget.muted ? "\uE04F" : "\uE050"
        if (m === "updates") return IconMap.icon("package_2")
        if (m === "weather") return "\uE2BD"
        if (m === "clock_calendar") return "schedule"
        if (m === "screenrecord") return drawer.root.screenRecording ? "\uE061" : "\uE04B"
        if (m === "settings") return "\uE8B8"
        if (m === "focus") return "flight"
        return ""
    }
    readonly property string activeModuleSource: {
        var m = drawer.root.notchActiveModule
        if (m === "system") return "notch/NotchSystemView.qml"
        if (m === "ai") return "notch/NotchAiView.qml"
        if (m === "notification") return "notch/NotchNotifView.qml"
        if (m === "music") return "notch/NotchMusicView.qml"
        if (m === "bluetooth") return "notch/NotchBluetoothView.qml"
        if (m === "network") return "notch/NotchNetworkView.qml"
        if (m === "audio") return "notch/NotchAudioView.qml"
        if (m === "updates") return "notch/NotchUpdatesView.qml"
        if (m === "weather") return "notch/NotchWeatherView.qml"
        if (m === "clock_calendar") return "notch/NotchClockCalendarView.qml"
        if (m === "screenrecord") return "notch/NotchScreenRecordView.qml"
        if (m === "settings") return "notch/NotchSettingsView.qml"
        if (m === "focus") return "notch/NotchFocusView.qml"
        return ""
    }
    readonly property var aiProviders: bentoAiData.enabledProviders || []
    readonly property var activeAiProvider: {
        var list = aiProviders
        if (!list || list.length === 0) return null
        var tool = String(drawer.root.aiTool || "").toLowerCase()
        if (tool.length > 0) {
            for (var i = 0; i < list.length; i++) {
                var pId = String(list[i].providerId || list[i].id || "").toLowerCase()
                if (pId === tool || pId.indexOf(tool) >= 0 || tool.indexOf(pId) >= 0) return list[i]
            }
        }
        return list[0]
    }
    readonly property var activeAiLimit: {
        if (!activeAiProvider) return null
        if (activeAiProvider.sessionLimit) return activeAiProvider.sessionLimit
        if (activeAiProvider.activeLimit) return activeAiProvider.activeLimit
        var lims = activeAiProvider.limits
        return (Array.isArray(lims) && lims.length > 0) ? lims[0] : null
    }
    readonly property var weeklyAiLimit: {
        if (!activeAiProvider) return null
        if (activeAiProvider.weeklyLimit) return activeAiProvider.weeklyLimit
        var lims = activeAiProvider.limits
        if (Array.isArray(lims)) {
            for (var i = 0; i < lims.length; i++) {
                var t = String((lims[i] && (lims[i].title || lims[i].label)) || "").toLowerCase()
                if (t.indexOf("week") >= 0 || t.indexOf("7d") >= 0) return lims[i]
            }
        }
        return null
    }
    readonly property int aiUsedPct: (activeAiLimit && activeAiLimit.percent >= 0)
        ? Math.round(activeAiLimit.percent * 100) : 0
    readonly property string aiProviderLabel: activeAiProvider
        ? String(activeAiProvider.providerName || activeAiProvider.name || "AI Agent")
        : "AI Agent"
    readonly property string aiSubtitleText: {
        if (!activeAiProvider) return "Click to configure agents"
        var parts = []
        if (weeklyAiLimit && weeklyAiLimit.percent >= 0)
            parts.push("Weekly " + Math.round(weeklyAiLimit.percent * 100) + "%")
        if (activeAiLimit && activeAiLimit.resetsAt) {
            var rem = bentoAiData.formatTimeRemaining(activeAiLimit.resetsAt)
            if (rem) parts.push("Reset " + rem)
        }
        if (parts.length === 0 && activeAiProvider.todayTotalTokens > 0)
            parts.push((activeAiProvider.todayTotalTokens / 1e6).toFixed(2) + "M today")
        return parts.length > 0 ? parts.join(" · ") : (activeAiProvider.tierLabel || "Session limit")
    }

    // ── Live Bluetooth Data (for Bluetooth Bento Card) ──
    property bool btPowered: false
    property int btConnectedCount: 0
    property string btDeviceNames: ""
    function refreshBluetoothBento() {
        btBentoProc.running = false
        btBentoProc.running = true
    }
    Process {
        id: btBentoProc
        command: ["bash", "-c",
            "if bluetoothctl show 2>/dev/null | grep -q 'Powered: yes'; then " +
            "  DEVS=$(bluetoothctl devices Connected 2>/dev/null | cut -d' ' -f3- | paste -sd ', ' -); " +
            "  COUNT=$(bluetoothctl devices Connected 2>/dev/null | wc -l); " +
            "  printf 'ON\\t%s\\t%s\\n' \"$COUNT\" \"$DEVS\"; " +
            "else echo OFF; fi"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                var raw = String(this.text || "").trim()
                if (raw === "OFF" || raw === "") {
                    drawer.btPowered = false
                    drawer.btConnectedCount = 0
                    drawer.btDeviceNames = ""
                } else {
                    var p = raw.split("\t")
                    drawer.btPowered = p[0] === "ON"
                    drawer.btConnectedCount = parseInt(p[1]) || 0
                    drawer.btDeviceNames = p.length >= 3 ? String(p[2] || "").trim() : ""
                }
            }
        }
    }
    Timer {
        interval: 4000
        running: drawer.root.notchExpanded
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            btBentoProc.running = false
            btBentoProc.running = true
        }
    }

    function fmtTime(sec) {
        if (typeof sec !== "number" || !isFinite(sec) || sec < 0) return "0:00"
        var total = Math.floor(sec)
        var m = Math.floor(total / 60)
        var s = total % 60
        return m + ":" + (s < 10 ? "0" + s : String(s))
    }

    // ── Background Plugin Data Providers (for Overview cards & Header pills) ──
    Item {
        visible: false
        width: 0
        height: 0
        NetworkWidget { id: netSourceWidget; root: drawer.root }
        AudioWidget { id: audioSourceWidget; root: drawer.root }
        BrightnessWidget { id: brightnessSourceWidget; root: drawer.root }
        WeatherWidget { id: drawerWeather; root: drawer.root }
        ArchUpdaterWidget { id: updaterSourceWidget; root: drawer.root }
    }

    Process {
        id: dndToggleProc
        command: ["bash", "-c", "if command -v omarchy-toggle-notification-silencing >/dev/null 2>&1; then exec omarchy-toggle-notification-silencing; fi; exec omarchy toggle notification silencing"]
        onExited: drawer.root.refreshStatusIndicators()
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 22
        anchors.rightMargin: 22
        anchors.topMargin: 14
        anchors.bottomMargin: 18
        spacing: 12

        // ── PRIMARY SECTION: Greetings Header + Status Badges + Switcher ──
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 44
            spacing: 10

            // Left: Dynamic Greeting + Date OR In-Notch Detail Backcrumb + Title
            ColumnLayout {
                visible: !drawer.inModuleDetail
                Layout.fillWidth: true
                Layout.preferredHeight: 44
                spacing: 1

                Text {
                    textFormat: Text.PlainText
                    text: drawer.greetingText
                    color: drawer.ink
                    font.family: "Adwaita Sans"
                    font.pixelSize: 22
                    font.weight: Font.Bold
                }

                Text {
                    textFormat: Text.PlainText
                    text: drawer.dateText
                    color: drawer.muted
                    font.family: "Adwaita Sans"
                    font.pixelSize: 11
                    font.weight: Font.Medium
                }
            }

            RowLayout {
                visible: drawer.inModuleDetail
                Layout.fillWidth: true
                Layout.preferredHeight: 44
                spacing: 10

                Rectangle {
                    Layout.preferredWidth: Math.round(backRow.implicitWidth) + 18
                    Layout.preferredHeight: 30
                    radius: 15
                    color: backMouse.containsMouse ? drawer.pillHover : drawer.pillBg
                    border.width: 1
                    border.color: drawer.pillRim

                    Row {
                        id: backRow
                        anchors.centerIn: parent
                        spacing: 4
                        IconText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "\uE5CB"
                            font.pixelSize: 15
                            color: drawer.ink
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            textFormat: Text.PlainText
                            text: "Overview"
                            color: drawer.ink
                            font.family: "Adwaita Sans"
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                        }
                    }

                    MouseArea {
                        id: backMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: drawer.root.closeNotchModule()
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    radius: 9
                    color: drawer.badgeBg
                    border.width: 1
                    border.color: drawer.cardBorder
                    IconText {
                        anchors.centerIn: parent
                        text: drawer.activeModuleGlyph
                        font.pixelSize: 15
                        color: drawer.ink
                    }
                }

                Text {
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                    text: drawer.activeModuleTitle
                    color: drawer.ink
                    font.family: "Adwaita Sans"
                    font.pixelSize: 17
                    font.weight: Font.Bold
                    elide: Text.ElideRight
                }
            }

            // Top Header Plugin Pill Bar (visible across Overview and detail views)
            Rectangle {
                id: headerStatusPill
                readonly property bool hasContent: headerStatusRow.implicitWidth > 0.5
                visible: hasContent
                Layout.preferredWidth: hasContent ? Math.round(headerStatusRow.implicitWidth) + 12 : 0
                Layout.preferredHeight: 28
                radius: 14
                color: drawer.cardBg
                border.width: 1
                border.color: drawer.cardBorder

                Row {
                    id: headerStatusRow
                    anchors.centerIn: parent
                    spacing: 4

                    // 1. Weather Plugin
                    Rectangle {
                        id: hdrWeatherBtn
                        visible: drawer.root.modWeather
                        readonly property bool activeMod: drawer.inModuleDetail && drawer.root.notchActiveModule === "weather"
                        width: 24
                        height: 22
                        radius: 11
                        anchors.verticalCenter: parent.verticalCenter
                        color: activeMod
                            ? drawer.accentTintBg
                            : (hdrWxM.containsMouse ? drawer.pillHover : "transparent")
                        border.width: activeMod ? 1 : 0
                        border.color: activeMod ? drawer.accentTintRim : "transparent"

                        Text {
                            anchors.centerIn: parent
                            textFormat: Text.PlainText
                            text: drawerWeather.weatherLoaded ? drawerWeather.weatherIcon : (drawerWeather.weatherUnavailable ? "?" : "·")
                            color: hdrWeatherBtn.activeMod
                                ? drawer.accent
                                : (drawerWeather.weatherUnavailable && !drawerWeather.weatherLoaded ? drawer.subMuted : drawer.ink)
                            font.family: drawer.root.mono
                            font.pixelSize: 13
                        }

                        TooltipMixin { id: hdrWxTip; root: drawer.root; owner: hdrWeatherBtn; text: drawerWeather.tooltipText }

                        MouseArea {
                            id: hdrWxM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onEntered: { if (drawerWeather.tooltipText) hdrWxTip.show() }
                            onExited: hdrWxTip.hide()
                            onClicked: (e) => {
                                hdrWxTip.hide()
                                if (e.button === Qt.RightButton) drawerWeather.refresh(true)
                                else drawer.root.openNotchModule("weather", "")
                            }
                        }
                    }

                    // 2. Audio Plugin
                    Rectangle {
                        id: hdrAudioBtn
                        visible: drawer.root.modVolume
                        readonly property bool activeMod: drawer.inModuleDetail && drawer.root.notchActiveModule === "audio"
                        width: 24
                        height: 22
                        radius: 11
                        anchors.verticalCenter: parent.verticalCenter
                        color: activeMod
                            ? drawer.accentTintBg
                            : (hdrAudM.containsMouse ? drawer.pillHover : "transparent")
                        border.width: activeMod ? 1 : 0
                        border.color: activeMod ? drawer.accentTintRim : "transparent"

                        IconText {
                            anchors.centerIn: parent
                            text: audioSourceWidget.muted ? "\uE04F" : "volume_up"
                            color: hdrAudioBtn.activeMod
                                ? drawer.accent
                                : (audioSourceWidget.muted ? drawer.tone("#F97316", "mid") : drawer.ink)
                            font.pixelSize: 14
                            fill: 1
                        }

                        TooltipMixin { id: hdrAudTip; root: drawer.root; owner: hdrAudioBtn; text: audioSourceWidget.tooltipText }

                        MouseArea {
                            id: hdrAudM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onEntered: hdrAudTip.show()
                            onExited: hdrAudTip.hide()
                            onWheel: (e) => audioSourceWidget.queueVolumeStep(e.angleDelta.y > 0 ? 1 : -1)
                            onClicked: (e) => {
                                hdrAudTip.hide()
                                if (e.button === Qt.RightButton) {
                                    hdrMuteProc.running = false
                                    hdrMuteProc.running = true
                                } else {
                                    drawer.root.openNotchModule("audio", "")
                                }
                            }
                        }

                        Process {
                            id: hdrMuteProc
                            command: ["bash", "-c", audioSourceWidget.muteCommand]
                            onExited: audioSourceWidget.queueVolumeStep(0)
                        }
                    }

                    // 3. Up to date / System Updates Plugin
                    Rectangle {
                        id: hdrUpdBtn
                        visible: drawer.root.modStatus
                        readonly property bool activeMod: drawer.inModuleDetail && drawer.root.notchActiveModule === "updates"
                        readonly property bool hasBadge: updaterSourceWidget.hasBadge && !updaterSourceWidget.refreshing
                        width: hasBadge ? Math.max(26, hdrUpdBadgeTxt.implicitWidth + 18) : 24
                        height: 22
                        radius: 11
                        anchors.verticalCenter: parent.verticalCenter
                        color: activeMod
                            ? drawer.accentTintBg
                            : (hdrUpdM.containsMouse ? drawer.pillHover : "transparent")
                        border.width: activeMod ? 1 : 0
                        border.color: activeMod ? drawer.accentTintRim : "transparent"

                        Item {
                            anchors.centerIn: parent
                            width: 18
                            height: 18

                            IconText {
                                id: hdrUpdIc
                                anchors.centerIn: parent
                                text: updaterSourceWidget.refreshing ? "\uE5D5" : IconMap.icon("package_2")
                                font.pixelSize: 14
                                color: hdrUpdBtn.activeMod
                                    ? drawer.accent
                                    : (updaterSourceWidget.hasNotice ? drawer.ink : drawer.muted)
                            }

                            Rectangle {
                                visible: hdrUpdBtn.hasBadge
                                anchors.verticalCenter: hdrUpdIc.verticalCenter
                                anchors.verticalCenterOffset: -5
                                anchors.horizontalCenter: hdrUpdIc.horizontalCenter
                                anchors.horizontalCenterOffset: 6
                                width: Math.max(11, hdrUpdBadgeTxt.implicitWidth + 5)
                                height: 11
                                radius: 5.5
                                color: drawer.accent

                                Text {
                                    id: hdrUpdBadgeTxt
                                    anchors.centerIn: parent
                                    textFormat: Text.PlainText
                                    text: updaterSourceWidget.badgeCount > 99 ? "99+" : String(updaterSourceWidget.badgeCount)
                                    color: drawer.onAccent
                                    font.family: drawer.root.mono
                                    font.pixelSize: 7
                                    font.weight: Font.Bold
                                }
                            }
                        }

                        TooltipMixin {
                            id: hdrUpdTip
                            root: drawer.root
                            owner: hdrUpdBtn
                            text: updaterSourceWidget.tooltipText !== "" ? updaterSourceWidget.tooltipText : "Checking updates…"
                        }

                        MouseArea {
                            id: hdrUpdM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onEntered: hdrUpdTip.show()
                            onExited: hdrUpdTip.hide()
                            onClicked: (e) => {
                                hdrUpdTip.hide()
                                if (e.button === Qt.RightButton) {
                                    drawer.root.archRefreshTick++
                                } else {
                                    var targetSub = (drawer.root.shellUpdateProgressVisible
                                        || (drawer.root.shellUpdateBehind > 0
                                            && !updaterSourceWidget.hasUpdates
                                            && !updaterSourceWidget.hasThemeUpdates
                                            && drawer.root.themeUpdLocalEdits <= 0))
                                        ? "shell"
                                        : "packages"
                                    drawer.root.openNotchModule("updates", targetSub)
                                }
                            }
                        }
                    }

                    // 5. Screen Recorder Plugin (always visible; pulses red + timer while recording)
                    Rectangle {
                        id: hdrScreenRecBtn
                        readonly property bool recording: drawer.root.screenRecording
                        readonly property bool activeMod: drawer.inModuleDetail && drawer.root.notchActiveModule === "screenrecord"
                        readonly property string elapsedStr: {
                            var sec = drawer.root.screenRecordingElapsed
                            var h = Math.floor(sec / 3600)
                            var m = Math.floor((sec % 3600) / 60)
                            var s = sec % 60
                            function pad(n) { return n < 10 ? "0" + n : String(n) }
                            return h > 0 ? (h + ":" + pad(m) + ":" + pad(s)) : (pad(m) + ":" + pad(s))
                        }

                        width: recording ? Math.round(hdrRecRow.implicitWidth) + 14 : 24
                        height: 22
                        radius: 11
                        anchors.verticalCenter: parent.verticalCenter
                        color: recording
                            ? Qt.rgba(0.937, 0.267, 0.267, 0.18)
                            : (activeMod
                                ? drawer.accentTintBg
                                : (hdrRecM.containsMouse ? drawer.pillHover : "transparent"))
                        border.width: (recording || activeMod) ? 1 : 0
                        border.color: recording
                            ? (drawer.monoDark ? Qt.rgba(1, 1, 1, 0.45) : Qt.rgba(0.937, 0.267, 0.267, 0.50))
                            : (activeMod ? drawer.accentTintRim : "transparent")

                        Row {
                            id: hdrRecRow
                            anchors.centerIn: parent
                            spacing: 4

                            IconText {
                                anchors.verticalCenter: parent.verticalCenter
                                text: hdrScreenRecBtn.recording ? "\uE061" : "\uE04B"
                                font.pixelSize: 14
                                color: hdrScreenRecBtn.recording
                                    ? drawer.tone("#EF4444")
                                    : (hdrScreenRecBtn.activeMod ? drawer.accent : drawer.ink)

                                SequentialAnimation on opacity {
                                    running: hdrScreenRecBtn.recording
                                    loops: Animation.Infinite
                                    NumberAnimation { to: 0.25; duration: 600; easing.type: Easing.InOutSine }
                                    NumberAnimation { to: 1.0; duration: 600; easing.type: Easing.InOutSine }
                                }
                                onVisibleChanged: if (!hdrScreenRecBtn.recording) opacity = 1.0
                            }

                            Text {
                                visible: hdrScreenRecBtn.recording
                                anchors.verticalCenter: parent.verticalCenter
                                textFormat: Text.PlainText
                                text: hdrScreenRecBtn.elapsedStr
                                color: drawer.tone("#EF4444")
                                font.family: drawer.root.mono
                                font.pixelSize: 10
                                font.weight: Font.Bold
                            }
                        }

                        TooltipMixin {
                            id: hdrRecTip
                            root: drawer.root
                            owner: hdrScreenRecBtn
                            text: hdrScreenRecBtn.recording
                                ? ("Recording · " + hdrScreenRecBtn.elapsedStr + "\nL: Controls · R: Stop")
                                : "Screen Recorder\nL: Options · R: Quick record"
                        }

                        Process {
                            id: hdrRecStopProc
                            command: ["bash", "-c", "omarchy-capture-screenrecording --stop-recording"]
                            onExited: drawer.root.refreshRecordingStatus()
                        }

                        MouseArea {
                            id: hdrRecM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onEntered: hdrRecTip.show()
                            onExited: hdrRecTip.hide()
                            onClicked: (e) => {
                                hdrRecTip.hide()
                                if (e.button === Qt.RightButton) {
                                    if (hdrScreenRecBtn.recording) {
                                        hdrRecStopProc.running = false
                                        hdrRecStopProc.running = true
                                    } else {
                                        var cmd = ["omarchy-capture-screenrecording"]
                                        if (drawer.root.screenRecFullscreen) cmd.push("--fullscreen")
                                        if (drawer.root.screenRecDesktopAudio) cmd.push("--with-desktop-audio")
                                        if (drawer.root.screenRecMicAudio) cmd.push("--with-microphone-audio")
                                        if (drawer.root.screenRecWebcam) cmd.push("--with-webcam")
                                        drawer.root.notchPinned = false
                                        drawer.root.notchExpanded = false
                                        Quickshell.execDetached(cmd)
                                    }
                                } else {
                                    drawer.root.openNotchModule("screenrecord", "")
                                }
                            }
                        }
                    }

                    // 5. Bluetooth Plugin
                    Rectangle {
                        id: hdrBluetoothBtn
                        readonly property bool activeMod: drawer.inModuleDetail && drawer.root.notchActiveModule === "bluetooth"
                        width: 24
                        height: 22
                        radius: 11
                        anchors.verticalCenter: parent.verticalCenter
                        color: activeMod
                            ? drawer.accentTintBg
                            : (hdrBtM.containsMouse ? drawer.pillHover : "transparent")
                        border.width: activeMod ? 1 : 0
                        border.color: activeMod ? drawer.accentTintRim : "transparent"

                        IconText {
                            anchors.centerIn: parent
                            text: !drawer.btPowered
                                ? "bluetooth_disabled"
                                : (drawer.btConnectedCount > 0 ? "bluetooth_connected" : "bluetooth")
                            font.pixelSize: 14
                            color: hdrBluetoothBtn.activeMod
                                ? drawer.accent
                                : (drawer.btPowered
                                    ? (drawer.btConnectedCount > 0 ? drawer.ink : drawer.muted)
                                    : drawer.subMuted)
                        }

                        TooltipMixin {
                            id: hdrBtTip
                            root: drawer.root
                            owner: hdrBluetoothBtn
                            text: (!drawer.btPowered
                                ? "Bluetooth · Off"
                                : (drawer.btConnectedCount > 0
                                    ? ("Bluetooth · " + (drawer.btDeviceNames !== "" ? drawer.btDeviceNames : (drawer.btConnectedCount + " connected")))
                                    : "Bluetooth · On"))
                                + "\nL: Devices · R: Toggle power"
                        }

                        Process {
                            id: hdrBtToggleProc
                            onExited: drawer.refreshBluetoothBento()
                        }

                        MouseArea {
                            id: hdrBtM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onEntered: hdrBtTip.show()
                            onExited: hdrBtTip.hide()
                            onClicked: (e) => {
                                hdrBtTip.hide()
                                if (e.button === Qt.RightButton) {
                                    hdrBtToggleProc.command = ["bash", "-c", "bluetoothctl power " + (drawer.btPowered ? "off" : "on")]
                                    hdrBtToggleProc.running = true
                                } else {
                                    drawer.root.openNotchModule("bluetooth", "")
                                }
                            }
                        }
                    }

                    // 6. Contextual Active Indicators (hidden when inactive)
                    VoxtypeWidget {
                        root: drawer.root
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    UpdateWidget {
                        root: drawer.root
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    // 6. Notification Plugin (pinned last on right side)
                    Rectangle {
                        id: hdrNotifBtn
                        readonly property bool activeMod: drawer.inModuleDetail && drawer.root.notchActiveModule === "notification"
                        readonly property bool hasUnread: drawer.root.notifCount > 0
                        width: hasUnread ? Math.max(26, hdrNotifBadgeTxt.implicitWidth + 18) : 24
                        height: 22
                        radius: 11
                        anchors.verticalCenter: parent.verticalCenter
                        color: activeMod
                            ? drawer.accentTintBg
                            : (hdrNotifM.containsMouse ? drawer.pillHover : "transparent")
                        border.width: activeMod ? 1 : 0
                        border.color: activeMod ? drawer.accentTintRim : "transparent"

                        Item {
                            anchors.centerIn: parent
                            width: 18
                            height: 18

                            IconText {
                                id: hdrBellIc
                                anchors.centerIn: parent
                                text: drawer.root.notifSilenced ? "\uE7F6" : "\uE7F4"
                                font.pixelSize: 14
                                color: hdrNotifBtn.activeMod
                                    ? drawer.accent
                                    : (drawer.root.notifSilenced ? drawer.tone("#F59E0B", "mid") : (hdrNotifBtn.hasUnread ? drawer.ink : drawer.muted))
                            }

                            Rectangle {
                                visible: hdrNotifBtn.hasUnread
                                anchors.verticalCenter: hdrBellIc.verticalCenter
                                anchors.verticalCenterOffset: -5
                                anchors.horizontalCenter: hdrBellIc.horizontalCenter
                                anchors.horizontalCenterOffset: 6
                                width: Math.max(11, hdrNotifBadgeTxt.implicitWidth + 5)
                                height: 11
                                radius: 5.5
                                color: drawer.accent

                                Text {
                                    id: hdrNotifBadgeTxt
                                    anchors.centerIn: parent
                                    textFormat: Text.PlainText
                                    text: drawer.root.notifCount > 99 ? "99+" : String(drawer.root.notifCount)
                                    color: drawer.onAccent
                                    font.family: drawer.root.mono
                                    font.pixelSize: 7
                                    font.weight: Font.Bold
                                }
                            }
                        }

                        TooltipMixin {
                            id: hdrNotifTip
                            root: drawer.root
                            owner: hdrNotifBtn
                            text: (drawer.root.notifSilenced ? "Do Not Disturb · " : "")
                                + (drawer.root.notifCount > 0
                                    ? (drawer.root.notifCount + (drawer.root.notifCount === 1 ? " notification" : " notifications"))
                                    : "No notifications")
                        }

                        MouseArea {
                            id: hdrNotifM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onEntered: hdrNotifTip.show()
                            onExited: hdrNotifTip.hide()
                            onClicked: (e) => {
                                hdrNotifTip.hide()
                                if (e.button === Qt.RightButton) {
                                    if (drawer.root.notifStore) drawer.root.notifStore.toggleSilenced()
                                    else { dndToggleProc.running = false; dndToggleProc.running = true }
                                } else {
                                    drawer.root.openNotchModule("notification", "")
                                }
                            }
                        }
                    }
                }
            }

            // Pin Button
            Rectangle {
                Layout.preferredWidth: Math.round(pinText.implicitWidth) + 16
                Layout.preferredHeight: 28
                radius: 14
                color: drawer.root.notchPinned
                    ? drawer.accent
                    : (pinMouse.containsMouse ? drawer.pillHover : drawer.pillBg)
                border.width: 1
                border.color: drawer.root.notchPinned ? "transparent" : drawer.pillRim

                Behavior on color { ColorAnimation { duration: 130 } }

                Text {
                    id: pinText
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: drawer.root.notchPinned ? "Pinned" : "Pin"
                    color: drawer.root.notchPinned ? drawer.onAccent : drawer.ink
                    font.family: "Adwaita Sans"
                    font.pixelSize: 10
                    font.weight: drawer.root.notchPinned ? Font.DemiBold : Font.Medium
                }

                MouseArea {
                    id: pinMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: drawer.root.notchPinned = !drawer.root.notchPinned
                }
            }

            // Overview Layout Edit Toggle
            Rectangle {
                visible: drawer.root.notchActiveTab === "home" && !drawer.inModuleDetail
                Layout.preferredWidth: drawer.root.notchOverviewEditMode
                    ? Math.round(editRow.implicitWidth) + 14
                    : 28
                Layout.preferredHeight: 28
                radius: 14
                color: drawer.root.notchOverviewEditMode
                    ? drawer.accent
                    : (editMouse.containsMouse ? drawer.pillHover : drawer.pillBg)
                border.width: 1
                border.color: drawer.root.notchOverviewEditMode ? "transparent" : drawer.pillRim

                Behavior on color { ColorAnimation { duration: 130 } }

                Row {
                    id: editRow
                    anchors.centerIn: parent
                    spacing: 4

                    IconText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: drawer.root.notchOverviewEditMode ? "check" : "edit"
                        font.pixelSize: 14
                        color: drawer.root.notchOverviewEditMode ? drawer.onAccent : drawer.ink
                    }

                    Text {
                        visible: drawer.root.notchOverviewEditMode
                        anchors.verticalCenter: parent.verticalCenter
                        textFormat: Text.PlainText
                        text: "Done"
                        color: drawer.onAccent
                        font.family: "Adwaita Sans"
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                    }
                }

                MouseArea {
                    id: editMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: drawer.root.setNotchOverviewEditMode(!drawer.root.notchOverviewEditMode)
                }
            }

            // Settings Button (opens redefined Settings inside the notch)
            Rectangle {
                id: hdrSettingsBtn
                readonly property bool activeMod: drawer.inModuleDetail && drawer.root.notchActiveModule === "settings"
                Layout.preferredWidth: 28
                Layout.preferredHeight: 28
                radius: 14
                color: activeMod
                    ? drawer.accentTintBg
                    : (gearMouse.containsMouse ? drawer.pillHover : drawer.pillBg)
                border.width: 1
                border.color: activeMod ? drawer.accentTintRim : drawer.pillRim

                Behavior on color { ColorAnimation { duration: 130 } }

                IconText {
                    anchors.centerIn: parent
                    text: "\uE8B8"
                    font.pixelSize: 14
                    color: hdrSettingsBtn.activeMod ? drawer.accent : drawer.ink
                }

                TooltipMixin {
                    id: hdrGearTip
                    root: drawer.root
                    owner: hdrSettingsBtn
                    text: hdrSettingsBtn.activeMod ? "Close Settings" : "Settings"
                }

                MouseArea {
                    id: gearMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: hdrGearTip.show()
                    onExited: hdrGearTip.hide()
                    onClicked: {
                        hdrGearTip.hide()
                        if (hdrSettingsBtn.activeMod)
                            drawer.root.closeNotchModule()
                        else
                            drawer.root.openNotchModule("settings", "")
                    }
                }
            }
        }

        // ── MAIN MODULE: Customizable Bento Grid (Overview) ──
        NotchViews.NotchOverviewGrid {
            Layout.fillWidth: true
            Layout.fillHeight: true
            root: drawer.root
            drawer: drawer
            visible: drawer.root.notchActiveTab === "home" && !drawer.inModuleDetail
        }

        // ── REDEFINED IN-NOTCH OVERVIEW MODULE HOST ──
        Loader {
            id: moduleLoader
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: drawer.inModuleDetail
        }
    }
}
