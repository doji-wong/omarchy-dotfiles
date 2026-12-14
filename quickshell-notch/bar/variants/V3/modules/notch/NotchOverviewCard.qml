import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import ".."
import "../../IconMap.js" as IconMap
import "NotchOverviewCatalog.js" as NotchCatalog
import "FlightRoutes.js" as FlightRoutes

Rectangle {
    id: card

    required property var root
    required property var drawer
    required property string cardId
    property int gridCol: 0
    property int gridRow: 0
    property int colSpan: 1
    property int rowSpan: 1
    property bool editMode: false
    property bool isDragSource: false
    property bool isDropTarget: false
    property bool canExpandW: false
    property bool canExpandH: false
    property bool isGhost: false

    signal dragStarted(var sourceItem, real localX, real localY, string cardId)
    signal dragMoved(real localX, real localY)
    signal dragEnded()
    signal dragCanceled()
    signal toggleWidthSpanRequested(string cardId)
    signal toggleHeightSpanRequested(string cardId)
    signal removeRequested(string cardId)

    readonly property var meta: NotchCatalog.cardMeta(cardId)
    readonly property bool isWide: colSpan > 1
    readonly property bool isTall: rowSpan > 1

    readonly property var scSnapshot: (root && root.soundcoreService && root.soundcoreService.snapshot)
        ? root.soundcoreService.snapshot
        : ({ name: "Headphones", connected: false, battery_percentage: null, noise_mode: "", supports_noise_control: false })
    readonly property bool scConnected: scSnapshot.connected === true
    readonly property string scName: (scSnapshot && scSnapshot.name) ? String(scSnapshot.name) : "Headphones"

    readonly property string cardTitle: {
        if (cardId === "soundcore") return scName
        if (cardId === "clock_calendar") {
            if (root.notchClockCardMode === "clock") return "Local time"
            if (root.notchClockCardMode === "calendar") return Qt.formatDate(new Date(), "MMMM yyyy")
            return "Clock & Calendar"
        }
        return meta ? meta.title : cardId
    }
    readonly property string cardIcon: {
        if (cardId === "clock_calendar")
            return root.notchClockCardMode === "calendar" ? "calendar_month" : "schedule"
        if (cardId === "bluetooth") {
            return IconMap.icon(!drawer.btPowered
                ? "bluetooth_disabled"
                : (drawer.btConnectedCount > 0 ? "bluetooth_connected" : "bluetooth"))
        }
        if (cardId === "network" && drawer.netWidget) {
            return drawer.netWidget.mode === "wifi"
                ? IconMap.icon(drawer.netWidget.wifiIconName)
                : (drawer.netWidget.mode === "ethernet" ? IconMap.icon("lan") : IconMap.icon("wifi_off"))
        }
        return meta ? meta.iconGlyph : "\uE88E"
    }
    readonly property string badgeText: {
        if (cardId === "system") return "Live"
        if (cardId === "ai") return drawer.activeAiProvider ? drawer.aiProviderLabel : "Offline"
        if (cardId === "notification") return root.notifSilenced ? "Muted" : "Active"
        if (cardId === "music") return drawer.isPlaying ? "Playing" : (drawer.hasPlayer ? "Paused" : "")
        if (cardId === "bluetooth") return !drawer.btPowered
            ? "Off"
            : (drawer.btConnectedCount > 0 ? (drawer.btConnectedCount + " Linked") : "Idle")
        if (cardId === "network" && drawer.netWidget) return drawer.netWidget.mode === "none" ? "Offline" : "Connected"
        if (cardId === "focus") {
            if (root.flightStatus === "landed") return "Landed"
            if (root.flightStatus === "paused") return "Paused"
            if (root.pomoRunning) return "In Flight"
            return "Boarding"
        }
        if (cardId === "weather" && drawer.weatherWidget) return drawer.weatherWidget.weatherUnavailable ? "Stale" : (drawer.weatherWidget.weatherLoaded ? "Live" : "...")
        if (cardId === "clock_calendar") {
            if (root.notchClockCardMode === "clock")
                return root.notchClockDigital ? "Dots" : "Analog"
            void(root.notchCalendarEventsTick)
            var key = root.effectiveSelectedDateKey()
            var cnt = root.eventsForDate(key).length
            if (root.notchClockCardMode === "calendar")
                return cnt > 0 ? (cnt + (cnt === 1 ? " event" : " events")) : "Free"
            return cnt > 0 ? (cnt + (cnt === 1 ? " event" : " events")) : "Live"
        }
        if (cardId === "audio") return drawer.audioWidget ? (drawer.audioWidget.muted ? "Muted" : (drawer.audioWidget.volume + "%")) : ""
        if (cardId === "akko") return root.akkoConnected ? (root.akkoConnLabel || "Online") : "Offline"
        if (cardId === "soundcore") return scConnected ? "Connected" : "Offline"
        if (cardId === "plugins_strip") return "Dock"
        return ""
    }
    readonly property bool showBadgeDot: {
        if (cardId === "system") return true
        if (cardId === "ai") return drawer.activeAiProvider !== null
        if (cardId === "notification") return true
        if (cardId === "music") return drawer.isPlaying
        if (cardId === "bluetooth") return drawer.btPowered
        if (cardId === "network" && drawer.netWidget) return drawer.netWidget.mode !== "none"
        if (cardId === "focus") return root.pomoRunning || root.flightStatus === "landed"
        if (cardId === "weather" && drawer.weatherWidget) return drawer.weatherWidget.weatherLoaded && !drawer.weatherWidget.weatherUnavailable
        if (cardId === "clock_calendar") return true
        if (cardId === "akko") return root.akkoConnected
        if (cardId === "soundcore") return scConnected
        return false
    }
    readonly property color badgeColor: {
        if (cardId === "ai") return drawer.aiUsedPct >= 90 ? drawer.tone("#F97316", "mid") : drawer.liveGreen
        if (cardId === "notification") return root.notifSilenced ? drawer.tone("#F59E0B", "mid") : drawer.liveGreen
        if (cardId === "bluetooth") return drawer.btConnectedCount > 0 ? drawer.tone("#60A5FA") : drawer.liveGreen
        if (cardId === "soundcore") return scConnected ? drawer.tone("#60A5FA") : drawer.subMuted
        if (cardId === "focus") return root.flightStatus === "landed" ? drawer.liveGreen : (root.pomoRunning ? drawer.tone("#F97316") : drawer.accent)
        if (cardId === "clock_calendar") return root.notchClockCardMode === "clock" ? drawer.tone("#EF4444") : (drawer.pitchBlack ? "#E4F25B" : drawer.accent)
        return drawer.liveGreen
    }

    function activateCard() {
        if (editMode || isGhost) return
        if (cardId === "system") root.openNotchModule("system", "cpu")
        else if (cardId === "ai") root.openNotchModule("ai", "")
        else if (cardId === "notification") root.openNotchModule("notification", "")
        else if (cardId === "music") root.openNotchModule("music", "")
        else if (cardId === "bluetooth") root.openNotchModule("bluetooth", "")
        else if (cardId === "network") root.openNotchModule("network", "")
        else if (cardId === "focus") root.openNotchModule("focus", "")
        else if (cardId === "clock_calendar") root.openNotchModule("clock_calendar", "")
        else if (cardId === "weather") root.openNotchModule("weather", "")
        else if (cardId === "audio") root.openNotchModule("audio", "")
        else if (cardId === "akko") root.openNotchModule("bluetooth", "akko")
        else if (cardId === "soundcore") root.openNotchModule("bluetooth", "soundcore")
        else if (cardId === "plugins_strip") root.openNotchModule("updates", "")
    }

    radius: 15
    opacity: isDragSource ? 0.35 : 1.0
    color: (cardHoverArea.containsMouse && !editMode && !isGhost)
        ? drawer.cardHover
        : drawer.cardBg
    border.width: isDropTarget ? 2 : 1
    border.color: isDropTarget
        ? drawer.accent
        : (editMode
            ? Qt.rgba(drawer.accent.r, drawer.accent.g, drawer.accent.b, cardHoverArea.containsMouse ? 0.72 : 0.42)
            : ((cardHoverArea.containsMouse && !isGhost)
                ? drawer.hoverRim
                : drawer.cardBorder))

    Behavior on color { ColorAnimation { duration: 130 } }
    Behavior on border.color { ColorAnimation { duration: 130 } }
    Behavior on opacity { NumberAnimation { duration: 130 } }

    Rectangle {
        anchors.fill: parent
        radius: parent.radius
        visible: (card.cardId === "system" || card.cardId === "bluetooth" || card.cardId === "ai" || card.cardId === "focus" || card.cardId === "network" || card.cardId === "notification" || card.cardId === "audio" || card.cardId === "akko" || card.cardId === "soundcore" || card.cardId === "clock_calendar") && drawer.pitchBlack
        opacity: 0.9
        gradient: Gradient {
            orientation: Gradient.Vertical
            GradientStop {
                position: 0.0
                color: card.cardId === "clock_calendar"
                    ? Qt.rgba(0.23, 0.20, 0.72, 0.24)
                    : (card.cardId === "bluetooth"
                    ? (drawer.btPowered
                        ? Qt.rgba(0.23, 0.51, 0.96, drawer.btConnectedCount > 0 ? 0.16 : 0.10)
                        : Qt.rgba(1, 1, 1, 0.03))
                    : (card.cardId === "focus"
                        ? (card.root.flightStatus === "landed"
                            ? Qt.rgba(0.13, 0.77, 0.37, 0.16)
                            : Qt.rgba(0.98, 0.45, 0.09, card.root.pomoRunning ? 0.16 : 0.08))
                    : (card.cardId === "ai"
                        ? (!drawer.activeAiProvider
                            ? Qt.rgba(1, 1, 1, 0.03)
                            : (drawer.aiUsedPct >= 90
                                ? Qt.rgba(0.98, 0.45, 0.09, 0.15)
                                : (drawer.aiUsedPct >= 70
                                    ? Qt.rgba(0.96, 0.62, 0.04, 0.13)
                                    : Qt.rgba(0.13, 0.77, 0.37, 0.11))))
                    : (card.cardId === "network"
                        ? ((drawer.netWidget && drawer.netWidget.mode !== "none")
                            ? Qt.rgba(0.13, 0.77, 0.52, 0.12)
                            : Qt.rgba(1, 1, 1, 0.03))
                    : (card.cardId === "notification"
                        ? (card.root.notifSilenced
                            ? Qt.rgba(0.96, 0.62, 0.04, 0.14)
                            : (card.root.notifCount > 0
                                ? Qt.rgba(0.98, 0.45, 0.09, 0.13)
                                : Qt.rgba(1, 1, 1, 0.03)))
                    : (card.cardId === "audio"
                        ? ((drawer.audioWidget && drawer.audioWidget.muted)
                            ? Qt.rgba(0.98, 0.45, 0.09, 0.13)
                            : Qt.rgba(0.55, 0.36, 0.96, 0.12))
                    : (card.cardId === "akko"
                        ? (card.root.akkoConnected
                            ? (card.root.akkoBacklight && card.root.akkoBacklight.hex
                                ? Qt.tint(Qt.rgba(0, 0, 0, 0), Qt.alpha(card.root.akkoBacklight.hex, 0.16))
                                : Qt.rgba(0.13, 0.77, 0.37, 0.11))
                            : Qt.rgba(1, 1, 1, 0.03))
                    : (card.cardId === "soundcore"
                        ? (card.scConnected
                            ? Qt.rgba(0.23, 0.51, 0.96, 0.15)
                            : Qt.rgba(1, 1, 1, 0.03))
                        : ((card.root.barTemperatureC >= 80 || card.root.systemCpuPercent >= 80)
                            ? Qt.rgba(0.98, 0.45, 0.09, 0.14)
                            : Qt.rgba(0.13, 0.77, 0.37, 0.11))))))))))
            }
            GradientStop { position: 0.65; color: "transparent" }
        }
        z: 0
    }

    // Music card subtle ambient album-art glow (Pitch Black)
    Item {
        id: musicGlowWrap
        readonly property bool glowActive: card.cardId === "music" && drawer.pitchBlack && drawer.artUrl !== ""
        anchors.fill: parent
        visible: card.cardId === "music" && drawer.pitchBlack
        z: 0

        Rectangle {
            id: cardGlowMask
            anchors.fill: parent
            radius: card.radius
            color: "#FFFFFF"
            visible: false
            layer.enabled: musicGlowWrap.glowActive
        }

        Item {
            anchors.fill: parent
            layer.enabled: musicGlowWrap.glowActive
            layer.smooth: true
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: cardGlowMask
                maskThresholdMin: 0.3
                maskSpreadAtMin: 0.3
            }

            Image {
                anchors.fill: parent
                source: musicGlowWrap.glowActive ? drawer.artUrl : ""
                visible: musicGlowWrap.glowActive
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                opacity: 0.22
                layer.enabled: musicGlowWrap.glowActive
                layer.effect: MultiEffect {
                    blurEnabled: true
                    blurMax: 32
                    blur: 0.85
                }
            }

            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: Qt.rgba(0.07, 0.07, 0.08, 0.25) }
                    GradientStop { position: 0.65; color: Qt.rgba(0.07, 0.07, 0.08, 0.82) }
                    GradientStop { position: 1.0; color: Qt.rgba(0.07, 0.07, 0.08, 0.94) }
                }
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: parent.radius
        visible: card.isDropTarget
        color: Qt.rgba(drawer.accent.r, drawer.accent.g, drawer.accent.b, 0.14)
        z: 10
    }

    // Normal click or Edit-mode drag capture
    MouseArea {
        id: cardHoverArea
        anchors.fill: parent
        enabled: !card.isGhost
        hoverEnabled: true
        preventStealing: card.editMode
        cursorShape: card.editMode ? Qt.OpenHandCursor : Qt.PointingHandCursor
        property real pressX: 0
        property real pressY: 0
        property bool dragArmed: false

        onClicked: {
            if (!card.editMode) card.activateCard()
        }
        onPressed: function(mouse) {
            if (!card.editMode) return
            pressX = mouse.x
            pressY = mouse.y
            dragArmed = false
            cursorShape = Qt.ClosedHandCursor
        }
        onPositionChanged: function(mouse) {
            if (!card.editMode || !pressed) return
            if (!dragArmed && (Math.abs(mouse.x - pressX) > 5 || Math.abs(mouse.y - pressY) > 5)) {
                dragArmed = true
                card.dragStarted(card, pressX, pressY, card.cardId)
            }
            if (dragArmed) {
                card.dragMoved(mouse.x, mouse.y)
            }
        }
        onReleased: {
            if (!card.editMode) return
            cursorShape = Qt.OpenHandCursor
            if (dragArmed) card.dragEnded()
            dragArmed = false
        }
        onCanceled: {
            if (!card.editMode) return
            cursorShape = Qt.OpenHandCursor
            if (dragArmed) card.dragCanceled()
            dragArmed = false
        }
    }

    component OverviewRing: Item {
        id: ring
        property real fraction: 0
        property string valueText: "0%"
        property string labelText: "CPU"
        property color arcColor: "#FFFFFF"
        property int ringSize: 44
        signal ringClicked()

        Layout.fillWidth: true
        Layout.fillHeight: true

        onFractionChanged: ringCanvas.requestPaint()
        onArcColorChanged: ringCanvas.requestPaint()
        onRingSizeChanged: ringCanvas.requestPaint()

        Column {
            anchors.centerIn: parent
            spacing: 2

            Item {
                width: ring.ringSize
                height: ring.ringSize
                anchors.horizontalCenter: parent.horizontalCenter

                Canvas {
                    id: ringCanvas
                    anchors.fill: parent
                    antialiasing: true
                    Component.onCompleted: requestPaint()
                    onPaint: {
                        var ctx = getContext("2d")
                        ctx.reset()
                        var cx = width / 2
                        var cy = height / 2
                        var r = Math.min(cx, cy) - 4
                        var start = Math.PI * 0.75
                        var sweep = Math.PI * 1.5
                        var clamped = Math.max(0, Math.min(1, ring.fraction))

                        ctx.lineWidth = 4.5
                        ctx.lineCap = "round"

                        ctx.strokeStyle = drawer.pitchBlack ? "rgba(255,255,255,0.11)" : "rgba(128,128,128,0.20)"
                        ctx.beginPath()
                        ctx.arc(cx, cy, r, start, start + sweep, false)
                        ctx.stroke()

                        if (clamped > 0.005) {
                            const endA = start + sweep * clamped
                            ctx.strokeStyle = ring.arcColor
                            ctx.beginPath()
                            ctx.arc(cx, cy, r, start, endA, false)
                            ctx.stroke()

                            // Glowing end-cap indicator dot (Ref 2 Capacity dial motif)
                            const dx = cx + r * Math.cos(endA)
                            const dy = cy + r * Math.sin(endA)
                            ctx.fillStyle = drawer.ink
                            ctx.beginPath()
                            ctx.arc(dx, dy, 2.0, 0, Math.PI * 2, false)
                            ctx.fill()
                        }
                    }
                }

                Text {
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: ring.valueText
                    color: drawer.ink
                    font.family: card.root.mono
                    font.pixelSize: ring.ringSize >= 48 ? 11 : 10
                    font.weight: Font.Bold
                }
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                textFormat: Text.PlainText
                text: ring.labelText
                color: drawer.subMuted
                font.family: "Adwaita Sans"
                font.pixelSize: 9
                font.weight: Font.DemiBold
            }
        }

        MouseArea {
            anchors.fill: parent
            enabled: !card.editMode && !card.isGhost
            hoverEnabled: enabled
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: ring.ringClicked()
        }
    }

    component MiniTickBar: Row {
        id: tickBar
        property real fraction: 0
        property int count: 18
        property color lowColor: drawer.tone("#22C55E")
        property color midColor: drawer.tone("#F59E0B", "soft")
        property color highColor: drawer.tone("#F97316")

        spacing: 3
        readonly property int litCount: Math.round(Math.max(0, Math.min(1, fraction)) * count)

        Repeater {
            model: tickBar.count
            delegate: Rectangle {
                required property int index
                readonly property bool lit: index < tickBar.litCount
                readonly property real pos: tickBar.count > 1 ? index / (tickBar.count - 1) : 0
                width: Math.max(2, Math.floor((tickBar.width - (tickBar.count - 1) * tickBar.spacing) / tickBar.count))
                height: tickBar.height
                radius: Math.min(2, width / 2)
                color: lit
                    ? (pos >= 0.8 ? tickBar.highColor : (pos >= 0.55 ? tickBar.midColor : tickBar.lowColor))
                    : ((drawer.pitchBlack || drawer.monoDark) ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.12))

                Behavior on color { ColorAnimation { duration: 180 } }
            }
        }
    }

    component EditActionPill: Rectangle {
        id: ePill
        property string glyph: ""
        property bool active: false
        property bool canClick: true
        property bool destructive: false
        signal triggered()

        width: 20
        height: 20
        radius: 6
        opacity: canClick ? 1.0 : 0.35
        color: !canClick
            ? Qt.rgba(drawer.ink.r, drawer.ink.g, drawer.ink.b, 0.05)
            : (destructive
                ? (epMa.containsMouse ? "#EF4444" : Qt.rgba(239/255, 68/255, 68/255, 0.22))
                : (active
                    ? drawer.accent
                    : (epMa.containsMouse ? drawer.pillHover : drawer.pillBg)))
        border.width: 1
        border.color: active ? "transparent" : drawer.pillRim

        IconText {
            anchors.centerIn: parent
            text: ePill.glyph
            font.pixelSize: 12
            color: (ePill.active || (ePill.destructive && epMa.containsMouse)) ? drawer.onAccent : drawer.ink
        }

        MouseArea {
            id: epMa
            anchors.fill: parent
            enabled: ePill.canClick
            hoverEnabled: enabled
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: ePill.triggered()
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        // Card Header Row
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 24
            spacing: 8

            Rectangle {
                Layout.preferredWidth: 24
                Layout.preferredHeight: 24
                radius: 7
                color: drawer.badgeBg
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, drawer.pitchBlack ? 0.06 : 0.0)

                IconText {
                    anchors.centerIn: parent
                    text: card.cardIcon
                    font.pixelSize: 13
                    color: drawer.ink
                    opacity: 0.85
                }
            }

            Text {
                Layout.fillWidth: true
                textFormat: Text.PlainText
                text: card.cardTitle
                color: drawer.muted
                font.family: "Adwaita Sans"
                font.pixelSize: 11
                font.weight: Font.Medium
                elide: Text.ElideRight
            }

            Row {
                visible: !card.editMode && card.badgeText !== ""
                Layout.preferredHeight: 16
                spacing: 5

                Rectangle {
                    visible: card.showBadgeDot
                    width: 6
                    height: 6
                    radius: 3
                    anchors.verticalCenter: parent.verticalCenter
                    color: card.badgeColor
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    textFormat: Text.PlainText
                    text: card.badgeText
                    color: card.showBadgeDot ? card.badgeColor : drawer.subMuted
                    font.family: "Adwaita Sans"
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                }
            }

            Row {
                visible: card.editMode && !card.isGhost
                z: 5
                spacing: 4

                EditActionPill {
                    glyph: "swap_horiz"
                    active: card.colSpan > 1
                    canClick: card.colSpan > 1 || card.canExpandW
                    onTriggered: card.toggleWidthSpanRequested(card.cardId)
                }

                EditActionPill {
                    glyph: "swap_vert"
                    active: card.rowSpan > 1
                    canClick: card.rowSpan > 1 || card.canExpandH
                    onTriggered: card.toggleHeightSpanRequested(card.cardId)
                }

                EditActionPill {
                    glyph: "close"
                    destructive: true
                    canClick: true
                    onTriggered: card.removeRequested(card.cardId)
                }
            }
        }

        // Span-aware Body Slot
        Loader {
            id: bodyLoader
            Layout.fillWidth: true
            Layout.fillHeight: true
            sourceComponent: {
                if (card.cardId === "system") return systemComp
                if (card.cardId === "ai") return aiComp
                if (card.cardId === "notification") return notificationComp
                if (card.cardId === "music") return musicComp
                if (card.cardId === "bluetooth") return bluetoothComp
                if (card.cardId === "network") return networkComp
                if (card.cardId === "focus") return focusComp
                if (card.cardId === "clock_calendar") return clockCalendarComp
                if (card.cardId === "weather") return weatherComp
                if (card.cardId === "audio") return audioComp
                if (card.cardId === "akko") return akkoComp
                if (card.cardId === "soundcore") return soundcoreComp
                if (card.cardId === "plugins_strip") return pluginsStripComp
                return null
            }
        }
    }

    // ── 1. SYSTEM ──
    Component {
        id: systemComp
        Item {
            anchors.fill: parent

            readonly property string clkStr: card.root.cpuClockMHz > 0
                ? ((card.root.cpuClockMHz / 1000).toFixed(1) + "G")
                : "—"
            readonly property string loadStr: card.root.systemLoad1.toFixed(2)
            readonly property string diskStr: card.root.storageAvailable
                ? (card.root.storagePercent + "%")
                : "—"

            // 1x1 Compact Apple-Bento Telemetry: Hero CPU + Tick Equalizer + GPU/RAM/TEMP pills
            ColumnLayout {
                anchors.fill: parent
                visible: !card.isWide && !card.isTall
                spacing: 5

                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 22
                    spacing: 6

                    Text {
                        textFormat: Text.PlainText
                        text: card.root.systemCpuPercent + "%"
                        color: drawer.ink
                        font.family: "Adwaita Sans"
                        font.pixelSize: 20
                        font.weight: Font.Bold
                    }

                    Text {
                        Layout.alignment: Qt.AlignBottom
                        Layout.bottomMargin: 2
                        textFormat: Text.PlainText
                        text: "CPU"
                        color: drawer.subMuted
                        font.family: "Adwaita Sans"
                        font.pixelSize: 9
                        font.weight: Font.DemiBold
                    }

                    Rectangle {
                        visible: card.root.cpuClockMHz > 0
                        Layout.alignment: Qt.AlignVCenter
                        Layout.preferredWidth: clkPillTxt.implicitWidth + 10
                        Layout.preferredHeight: 16
                        radius: 8
                        color: drawer.badgeBg
                        Text {
                            id: clkPillTxt
                            anchors.centerIn: parent
                            textFormat: Text.PlainText
                            text: clkStr + "Hz"
                            color: drawer.muted
                            font.family: card.root.mono
                            font.pixelSize: 8
                            font.weight: Font.DemiBold
                        }
                    }

                    Item { Layout.fillWidth: true; Layout.preferredHeight: 1 }

                    Text {
                        Layout.alignment: Qt.AlignBottom
                        Layout.bottomMargin: 2
                        textFormat: Text.PlainText
                        text: "L " + loadStr
                        color: drawer.subMuted
                        font.family: card.root.mono
                        font.pixelSize: 9
                    }
                }

                MiniTickBar {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 11
                    count: 20
                    fraction: card.root.systemCpuPercent / 100
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 21
                    spacing: 4
                    z: 4

                    Repeater {
                        model: [
                            {
                                tab: "gpu",
                                dot: drawer.tone("#38BDF8", "soft"),
                                lbl: "GPU",
                                val: card.root.gpuAvailable ? (card.root.gpuPercent + "%") : "--"
                            },
                            {
                                tab: "memory",
                                dot: drawer.tone("#A78BFA", "mid"),
                                lbl: "RAM",
                                val: card.root.systemMemPercent + "%"
                            },
                            {
                                tab: "thermals",
                                dot: card.root.barTemperatureC >= 80 ? drawer.tone("#F97316") : drawer.liveGreen,
                                lbl: "T",
                                val: card.root.barTemperatureAvailable ? (card.root.barTemperatureC + "°") : "--"
                            }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 7
                            color: pillSubMa.containsMouse ? drawer.pillHover : drawer.badgeBg
                            border.width: 1
                            border.color: drawer.pitchBlack ? Qt.rgba(1, 1, 1, 0.05) : drawer.cardBorder

                            Row {
                                anchors.centerIn: parent
                                spacing: 4
                                Rectangle {
                                    width: 5; height: 5; radius: 2.5
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: modelData.dot
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    textFormat: Text.PlainText
                                    text: modelData.lbl
                                    color: drawer.subMuted
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 8
                                    font.weight: Font.DemiBold
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    textFormat: Text.PlainText
                                    text: modelData.val
                                    color: drawer.ink
                                    font.family: card.root.mono
                                    font.pixelSize: 9
                                    font.weight: Font.Bold
                                }
                            }

                            MouseArea {
                                id: pillSubMa
                                anchors.fill: parent
                                enabled: !card.editMode && !card.isGhost
                                hoverEnabled: enabled
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: card.root.openNotchModule("system", modelData.tab)
                            }
                        }
                    }
                }
            }

            // 2x1 Wide: Horizontal 270° dials + Tick Equalizer + Stats
            RowLayout {
                anchors.fill: parent
                visible: card.isWide
                spacing: 12

                GridLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    columns: 4
                    rows: 1
                    columnSpacing: 4

                    OverviewRing {
                        ringSize: card.isWide ? 46 : 44
                        fraction: card.root.systemCpuPercent / 100
                        valueText: card.root.systemCpuPercent + "%"
                        labelText: "CPU"
                        arcColor: drawer.ink
                        onRingClicked: card.root.openNotchModule("system", "cpu")
                    }
                    OverviewRing {
                        ringSize: card.isWide ? 46 : 44
                        fraction: card.root.gpuAvailable ? (card.root.gpuPercent / 100) : 0
                        valueText: card.root.gpuAvailable ? (card.root.gpuPercent + "%") : "--"
                        labelText: "GPU"
                        arcColor: drawer.tone("#38BDF8", "soft")
                        onRingClicked: card.root.openNotchModule("system", "gpu")
                    }
                    OverviewRing {
                        ringSize: card.isWide ? 46 : 44
                        fraction: card.root.systemMemPercent / 100
                        valueText: card.root.systemMemPercent + "%"
                        labelText: "RAM"
                        arcColor: drawer.tone("#A78BFA", "mid")
                        onRingClicked: card.root.openNotchModule("system", "memory")
                    }
                    OverviewRing {
                        ringSize: card.isWide ? 46 : 44
                        fraction: card.root.barTemperatureAvailable
                            ? Math.min(1, card.root.barTemperatureC / 100) : 0
                        valueText: card.root.barTemperatureAvailable
                            ? (card.root.barTemperatureC + "°") : "--"
                        labelText: "TEMP"
                        arcColor: card.root.barTemperatureC >= 80 ? drawer.tone("#F97316") : drawer.liveGreen
                        onRingClicked: card.root.openNotchModule("system", "thermals")
                    }
                }

                Rectangle {
                    visible: card.isWide
                    Layout.preferredWidth: 1
                    Layout.fillHeight: true
                    Layout.topMargin: 4
                    Layout.bottomMargin: 4
                    color: drawer.cardBorder
                }

                ColumnLayout {
                    visible: card.isWide
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        Text {
                            textFormat: Text.PlainText
                            text: "CPU LOAD"
                            color: drawer.subMuted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 9
                            font.weight: Font.DemiBold
                        }
                        Item { Layout.fillWidth: true; Layout.preferredHeight: 1 }
                        Text {
                            textFormat: Text.PlainText
                            text: card.root.systemCpuPercent + "%"
                            color: drawer.ink
                            font.family: card.root.mono
                            font.pixelSize: 10
                            font.weight: Font.Bold
                        }
                    }

                    MiniTickBar {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 14
                        count: 20
                        fraction: card.root.systemCpuPercent / 100
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        Repeater {
                            model: [
                                { lbl: "CLK",  val: clkStr,  tab: "cpu" },
                                { lbl: "LOAD", val: loadStr, tab: "cpu" },
                                { lbl: "DISK", val: diskStr, tab: "storage" }
                            ]
                            delegate: Item {
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.preferredHeight: 22
                                Column {
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 0
                                    Text {
                                        textFormat: Text.PlainText
                                        text: modelData.lbl
                                        color: drawer.subMuted
                                        font.family: "Adwaita Sans"
                                        font.pixelSize: 8
                                        font.weight: Font.DemiBold
                                    }
                                    Text {
                                        textFormat: Text.PlainText
                                        text: modelData.val
                                        color: drawer.ink
                                        font.family: card.root.mono
                                        font.pixelSize: 10
                                        font.weight: Font.Bold
                                    }
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    enabled: !card.editMode && !card.isGhost
                                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: card.root.openNotchModule("system", modelData.tab)
                                }
                            }
                        }
                    }
                }
            }

            // 1x2 Tall: 2x2 Dials + Tick Equalizer + Storage Capsule + Stats
            ColumnLayout {
                anchors.fill: parent
                visible: card.isTall && !card.isWide
                spacing: 8

                GridLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    columns: 2
                    rows: 2
                    columnSpacing: 6
                    rowSpacing: 4

                    OverviewRing {
                        ringSize: 48
                        fraction: card.root.systemCpuPercent / 100
                        valueText: card.root.systemCpuPercent + "%"
                        labelText: "CPU"
                        arcColor: drawer.ink
                        onRingClicked: card.root.openNotchModule("system", "cpu")
                    }
                    OverviewRing {
                        ringSize: 48
                        fraction: card.root.gpuAvailable ? (card.root.gpuPercent / 100) : 0
                        valueText: card.root.gpuAvailable ? (card.root.gpuPercent + "%") : "--"
                        labelText: "GPU"
                        arcColor: drawer.tone("#38BDF8", "soft")
                        onRingClicked: card.root.openNotchModule("system", "gpu")
                    }
                    OverviewRing {
                        ringSize: 48
                        fraction: card.root.systemMemPercent / 100
                        valueText: card.root.systemMemPercent + "%"
                        labelText: "RAM"
                        arcColor: drawer.tone("#A78BFA", "mid")
                        onRingClicked: card.root.openNotchModule("system", "memory")
                    }
                    OverviewRing {
                        ringSize: 48
                        fraction: card.root.barTemperatureAvailable
                            ? Math.min(1, card.root.barTemperatureC / 100) : 0
                        valueText: card.root.barTemperatureAvailable
                            ? (card.root.barTemperatureC + "°") : "--"
                        labelText: "TEMP"
                        arcColor: card.root.barTemperatureC >= 80 ? drawer.tone("#F97316") : drawer.liveGreen
                        onRingClicked: card.root.openNotchModule("system", "thermals")
                    }
                }

                MiniTickBar {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 12
                    count: 18
                    fraction: card.root.systemCpuPercent / 100
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 26
                    radius: 8
                    color: drawer.badgeBg
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 6
                        Text {
                            textFormat: Text.PlainText
                            text: "CLK " + clkStr
                            color: drawer.ink
                            font.family: card.root.mono
                            font.pixelSize: 9
                            font.weight: Font.Bold
                        }
                        Item { Layout.fillWidth: true; Layout.preferredHeight: 1 }
                        Text {
                            textFormat: Text.PlainText
                            text: "LOAD " + loadStr
                            color: drawer.muted
                            font.family: card.root.mono
                            font.pixelSize: 9
                        }
                        Item { Layout.fillWidth: true; Layout.preferredHeight: 1 }
                        Text {
                            textFormat: Text.PlainText
                            text: "DISK " + diskStr
                            color: drawer.liveGreen
                            font.family: card.root.mono
                            font.pixelSize: 9
                            font.weight: Font.Bold
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        enabled: !card.editMode && !card.isGhost
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: card.root.openNotchModule("system", "storage")
                    }
                }
            }
        }
    }

    // ── 2. AI AGENT USAGE ──
    Component {
        id: aiComp
        Item {
            id: aiBody
            anchors.fill: parent

            readonly property bool hasProv: drawer.activeAiProvider !== null
            readonly property string resetStr: (drawer.activeAiLimit && drawer.activeAiLimit.resetsAt)
                ? (drawer.aiData.formatTimeRemaining(drawer.activeAiLimit.resetsAt) || "")
                : ""
            readonly property int weeklyPct: (drawer.weeklyAiLimit && drawer.weeklyAiLimit.percent >= 0)
                ? Math.round(drawer.weeklyAiLimit.percent * 100)
                : -1
            readonly property string tokensStr: (drawer.activeAiProvider && drawer.activeAiProvider.todayTotalTokens > 0)
                ? ((drawer.activeAiProvider.todayTotalTokens / 1e6).toFixed(2) + "M")
                : ""
            readonly property string tierStr: (drawer.activeAiProvider && drawer.activeAiProvider.tierLabel)
                ? String(drawer.activeAiProvider.tierLabel)
                : "Session"
            readonly property color usageCol: drawer.aiUsedPct >= 90
                ? drawer.tone("#F97316")
                : (drawer.aiUsedPct >= 70 ? drawer.tone("#F59E0B", "soft") : drawer.liveGreen)

            function providerLimitPct(p) {
                if (!p) return 0
                const lim = p.sessionLimit || p.activeLimit || (Array.isArray(p.limits) && p.limits.length > 0 ? p.limits[0] : null)
                return (lim && lim.percent >= 0) ? Math.round(lim.percent * 100) : 0
            }

            component AiCapsuleMeter: Rectangle {
                id: acm
                property real fraction: 0
                property color barColor: aiBody.usageCol
                readonly property real clamped: Math.max(0, Math.min(1, fraction))

                radius: 6
                color: (drawer.pitchBlack || drawer.monoDark) ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.08)
                border.width: 1
                border.color: (drawer.pitchBlack || drawer.monoDark) ? Qt.rgba(1, 1, 1, 0.10) : drawer.cardBorder
                clip: true

                Rectangle {
                    visible: acm.clamped > 0.005
                    x: 2
                    y: 2
                    height: parent.height - 4
                    width: Math.max(10, Math.round((parent.width - 4) * acm.clamped))
                    radius: 4
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: Qt.rgba(acm.barColor.r, acm.barColor.g, acm.barColor.b, 0.55) }
                        GradientStop { position: 1.0; color: acm.barColor }
                    }
                    Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

                    Rectangle {
                        anchors.right: parent.right
                        anchors.rightMargin: 3
                        anchors.verticalCenter: parent.verticalCenter
                        width: 2
                        height: Math.max(5, parent.height - 4)
                        radius: 1
                        color: "#FFFFFF"
                        opacity: 0.85
                    }
                }
            }

            // 1x1 Compact Apple-Bento Layout
            ColumnLayout {
                anchors.fill: parent
                visible: !card.isWide && !card.isTall
                spacing: 5

                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 22
                    spacing: 6

                    Text {
                        textFormat: Text.PlainText
                        text: aiBody.hasProv ? (drawer.aiUsedPct + "%") : "--"
                        color: drawer.ink
                        font.family: "Adwaita Sans"
                        font.pixelSize: 20
                        font.weight: Font.Bold
                    }

                    Text {
                        Layout.alignment: Qt.AlignBottom
                        Layout.bottomMargin: 2
                        textFormat: Text.PlainText
                        text: "USED"
                        color: drawer.subMuted
                        font.family: "Adwaita Sans"
                        font.pixelSize: 9
                        font.weight: Font.DemiBold
                    }

                    Item { Layout.fillWidth: true; Layout.preferredHeight: 1 }

                    Rectangle {
                        visible: aiBody.resetStr !== ""
                        Layout.alignment: Qt.AlignVCenter
                        Layout.preferredWidth: resetChipTxt.implicitWidth + 10
                        Layout.preferredHeight: 16
                        radius: 8
                        color: drawer.badgeBg
                        Text {
                            id: resetChipTxt
                            anchors.centerIn: parent
                            textFormat: Text.PlainText
                            text: "↺ " + aiBody.resetStr
                            color: drawer.muted
                            font.family: card.root.mono
                            font.pixelSize: 8
                            font.weight: Font.DemiBold
                        }
                    }
                }

                AiCapsuleMeter {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 13
                    fraction: aiBody.hasProv ? (drawer.aiUsedPct / 100) : 0
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 21
                    spacing: 4

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 7
                        color: drawer.badgeBg
                        border.width: 1
                        border.color: drawer.pitchBlack ? Qt.rgba(1, 1, 1, 0.05) : drawer.cardBorder
                        clip: true

                        Row {
                            anchors.centerIn: parent
                            spacing: 4
                            Rectangle {
                                width: 5; height: 5; radius: 2.5
                                anchors.verticalCenter: parent.verticalCenter
                                color: drawer.tone("#A78BFA", "mid")
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                textFormat: Text.PlainText
                                text: aiBody.weeklyPct >= 0 ? "7d" : "Tier"
                                color: drawer.subMuted
                                font.family: "Adwaita Sans"
                                font.pixelSize: 8
                                font.weight: Font.DemiBold
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                textFormat: Text.PlainText
                                text: aiBody.weeklyPct >= 0 ? (aiBody.weeklyPct + "%") : aiBody.tierStr
                                color: drawer.ink
                                font.family: card.root.mono
                                font.pixelSize: 9
                                font.weight: Font.Bold
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 7
                        color: drawer.badgeBg
                        border.width: 1
                        border.color: drawer.pitchBlack ? Qt.rgba(1, 1, 1, 0.05) : drawer.cardBorder
                        clip: true

                        Row {
                            anchors.centerIn: parent
                            spacing: 4
                            Rectangle {
                                width: 5; height: 5; radius: 2.5
                                anchors.verticalCenter: parent.verticalCenter
                                color: aiBody.usageCol
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                textFormat: Text.PlainText
                                text: aiBody.tokensStr !== "" ? "Tok" : "Agents"
                                color: drawer.subMuted
                                font.family: "Adwaita Sans"
                                font.pixelSize: 8
                                font.weight: Font.DemiBold
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                textFormat: Text.PlainText
                                text: aiBody.tokensStr !== ""
                                    ? aiBody.tokensStr
                                    : String((drawer.aiProviders || []).length)
                                color: drawer.ink
                                font.family: card.root.mono
                                font.pixelSize: 9
                                font.weight: Font.Bold
                            }
                        }
                    }
                }
            }

            // 2x1 Wide Layout: Hero + Tick Bar on Left, Multi-Provider List on Right
            RowLayout {
                anchors.fill: parent
                visible: card.isWide
                spacing: 12

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 5

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        Text {
                            textFormat: Text.PlainText
                            text: aiBody.hasProv ? (drawer.aiUsedPct + "%") : "--"
                            color: drawer.ink
                            font.family: "Adwaita Sans"
                            font.pixelSize: 22
                            font.weight: Font.Bold
                        }
                        Text {
                            Layout.alignment: Qt.AlignBottom
                            Layout.bottomMargin: 3
                            textFormat: Text.PlainText
                            text: aiBody.tierStr
                            color: drawer.subMuted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 10
                        }
                        Item { Layout.fillWidth: true; Layout.preferredHeight: 1 }
                        Text {
                            visible: aiBody.resetStr !== ""
                            textFormat: Text.PlainText
                            text: "↺ " + aiBody.resetStr
                            color: drawer.muted
                            font.family: card.root.mono
                            font.pixelSize: 9
                        }
                    }

                    AiCapsuleMeter {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 14
                        fraction: aiBody.hasProv ? (drawer.aiUsedPct / 100) : 0
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        Text {
                            textFormat: Text.PlainText
                            text: aiBody.weeklyPct >= 0 ? ("7d " + aiBody.weeklyPct + "%") : "Session"
                            color: drawer.tone("#A78BFA", "soft")
                            font.family: card.root.mono
                            font.pixelSize: 9
                            font.weight: Font.Bold
                        }
                        Text {
                            visible: aiBody.tokensStr !== ""
                            textFormat: Text.PlainText
                            text: aiBody.tokensStr + " today"
                            color: drawer.muted
                            font.family: card.root.mono
                            font.pixelSize: 9
                        }
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 1
                    Layout.fillHeight: true
                    Layout.topMargin: 3
                    Layout.bottomMargin: 3
                    color: drawer.cardBorder
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 4

                    Repeater {
                        model: (drawer.aiProviders || []).slice(0, 3)
                        delegate: RowLayout {
                            required property var modelData
                            readonly property int pct: aiBody.providerLimitPct(modelData)
                            Layout.fillWidth: true
                            spacing: 6

                            Text {
                                Layout.preferredWidth: 64
                                textFormat: Text.PlainText
                                text: String(modelData.providerName || modelData.name || "Agent")
                                color: drawer.ink
                                font.family: "Adwaita Sans"
                                font.pixelSize: 10
                                font.weight: Font.Medium
                                elide: Text.ElideRight
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 6
                                radius: 3
                                color: (drawer.pitchBlack || drawer.monoDark) ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.12)
                                clip: true
                                Rectangle {
                                    height: parent.height
                                    width: Math.max(4, parent.width * Math.min(1, pct / 100))
                                    radius: 3
                                    color: pct >= 90 ? drawer.tone("#F97316") : drawer.liveGreen
                                }
                            }

                            Text {
                                textFormat: Text.PlainText
                                text: pct + "%"
                                color: drawer.muted
                                font.family: card.root.mono
                                font.pixelSize: 9
                                font.weight: Font.Bold
                            }
                        }
                    }

                    Item { Layout.fillHeight: true; Layout.preferredWidth: 1 }
                }
            }

            // 1x2 Tall Layout
            ColumnLayout {
                anchors.fill: parent
                visible: card.isTall && !card.isWide
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Text {
                        textFormat: Text.PlainText
                        text: aiBody.hasProv ? (drawer.aiUsedPct + "%") : "--"
                        color: drawer.ink
                        font.family: "Adwaita Sans"
                        font.pixelSize: 26
                        font.weight: Font.Bold
                    }
                    Text {
                        Layout.alignment: Qt.AlignBottom
                        Layout.bottomMargin: 4
                        textFormat: Text.PlainText
                        text: aiBody.resetStr !== "" ? ("Reset " + aiBody.resetStr) : aiBody.tierStr
                        color: drawer.muted
                        font.family: card.root.mono
                        font.pixelSize: 10
                    }
                    Item { Layout.fillWidth: true; Layout.preferredHeight: 1 }
                }

                AiCapsuleMeter {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 14
                    fraction: aiBody.hasProv ? (drawer.aiUsedPct / 100) : 0
                }

                Repeater {
                    model: (drawer.aiProviders || []).slice(0, 4)
                    delegate: Rectangle {
                        required property var modelData
                        readonly property int pct: aiBody.providerLimitPct(modelData)
                        Layout.fillWidth: true
                        Layout.preferredHeight: 26
                        radius: 8
                        color: drawer.badgeBg
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 6
                            Text {
                                Layout.fillWidth: true
                                textFormat: Text.PlainText
                                text: String(modelData.providerName || modelData.name || "Agent")
                                color: drawer.ink
                                font.family: "Adwaita Sans"
                                font.pixelSize: 10
                                font.weight: Font.Medium
                                elide: Text.ElideRight
                            }
                            Text {
                                textFormat: Text.PlainText
                                text: pct + "%"
                                color: pct >= 90 ? drawer.tone("#F97316") : drawer.liveGreen
                                font.family: card.root.mono
                                font.pixelSize: 10
                                font.weight: Font.Bold
                            }
                        }
                    }
                }

                Item { Layout.fillHeight: true; Layout.preferredWidth: 1 }
            }
        }
    }

    // ── 3. NOTIFICATION ──
    Component {
        id: notificationComp
        Item {
            id: notifBody
            anchors.fill: parent

            readonly property int unreadCount: card.root.notifCount
            readonly property bool silenced: card.root.notifSilenced
            readonly property string previewText: (unreadCount > 0 && card.root.notifLatestSummary !== "")
                ? ((card.root.notifLatestApp ? card.root.notifLatestApp + ": " : "") + card.root.notifLatestSummary)
                : (silenced ? "Do Not Disturb active" : "All caught up")

            ColumnLayout {
                anchors.fill: parent
                spacing: 4

                Item { Layout.fillHeight: true; Layout.preferredWidth: 1 }

                // Hero count + inline DND switch pill
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 5

                        Text {
                            textFormat: Text.PlainText
                            text: String(notifBody.unreadCount)
                            color: notifBody.silenced
                                ? drawer.tone("#F59E0B", "mid")
                                : (notifBody.unreadCount > 0 ? drawer.ink : drawer.muted)
                            font.family: "Adwaita Sans"
                            font.pixelSize: (card.isWide || card.isTall) ? 26 : 22
                            font.weight: Font.Bold
                        }

                        Text {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignBottom
                            Layout.bottomMargin: 3
                            textFormat: Text.PlainText
                            text: notifBody.unreadCount === 1 ? "alert" : (notifBody.unreadCount > 1 ? "alerts" : "clear")
                            color: drawer.subMuted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 10
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                        }
                    }

                    // Compact iOS-style DND switch pill
                    Rectangle {
                        id: dndTogglePill
                        Layout.preferredWidth: 34
                        Layout.preferredHeight: 19
                        radius: 10
                        z: 5
                        color: notifBody.silenced
                            ? drawer.tone("#F59E0B")
                            : (dndSwitchMa.containsMouse ? drawer.pillHover : drawer.pillBg)
                        border.width: 1
                        border.color: notifBody.silenced
                            ? (drawer.monoDark ? "transparent" : Qt.rgba(0.96, 0.62, 0.04, 0.8))
                            : drawer.pillRim

                        Behavior on color { ColorAnimation { duration: 150 } }

                        Rectangle {
                            width: 13
                            height: 13
                            radius: 7
                            anchors.verticalCenter: parent.verticalCenter
                            x: notifBody.silenced ? (parent.width - width - 3) : 3
                            color: notifBody.silenced ? "#111113" : drawer.ink
                            Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                        }

                        MouseArea {
                            id: dndSwitchMa
                            anchors.fill: parent
                            enabled: !card.editMode && !card.isGhost && !!card.root.notifStore
                            hoverEnabled: enabled
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: if (card.root.notifStore) card.root.notifStore.toggleSilenced()
                        }
                    }
                }

                // Tall extra metadata pill
                RowLayout {
                    visible: card.isTall
                    Layout.fillWidth: true
                    spacing: 6

                    Rectangle {
                        Layout.preferredHeight: 18
                        Layout.preferredWidth: dndTagText.implicitWidth + 14
                        radius: 6
                        color: notifBody.silenced
                            ? (drawer.monoDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0.96, 0.62, 0.04, 0.16))
                            : drawer.pillBg
                        border.width: 1
                        border.color: notifBody.silenced
                            ? (drawer.monoDark ? Qt.rgba(1, 1, 1, 0.35) : Qt.rgba(0.96, 0.62, 0.04, 0.45))
                            : drawer.pillRim

                        Text {
                            id: dndTagText
                            anchors.centerIn: parent
                            textFormat: Text.PlainText
                            text: notifBody.silenced ? "DND On" : "DND Off"
                            color: notifBody.silenced ? drawer.tone("#F59E0B") : drawer.subMuted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: notifBody.unreadCount > 0 ? "Tap card to triage" : "Center quiet"
                        color: drawer.subMuted
                        font.family: "Adwaita Sans"
                        font.pixelSize: 10
                        elide: Text.ElideRight
                    }
                }

                // Preview capsule pill
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: card.isTall ? 36 : 22
                    radius: 8
                    color: drawer.pillBg
                    border.width: 1
                    border.color: notifBody.silenced
                        ? (drawer.monoDark ? Qt.rgba(1, 1, 1, 0.24) : Qt.rgba(0.96, 0.62, 0.04, 0.28))
                        : (notifBody.unreadCount > 0 ? (drawer.monoDark ? Qt.rgba(1, 1, 1, 0.28) : Qt.rgba(0.98, 0.45, 0.09, 0.28)) : drawer.pillRim)

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 7
                        anchors.rightMargin: 7
                        spacing: 6

                        Rectangle {
                            Layout.preferredWidth: 6
                            Layout.preferredHeight: 6
                            radius: 3
                            color: notifBody.silenced
                                ? drawer.tone("#F59E0B", "mid")
                                : (notifBody.unreadCount > 0 ? drawer.tone("#F97316") : drawer.liveGreen)
                        }

                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: notifBody.previewText
                            color: notifBody.unreadCount > 0 ? drawer.ink : drawer.muted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 10
                            font.weight: notifBody.unreadCount > 0 ? Font.Medium : Font.Normal
                            elide: Text.ElideRight
                            wrapMode: card.isTall ? Text.WordWrap : Text.NoWrap
                            maximumLineCount: card.isTall ? 2 : 1
                        }
                    }
                }
            }
        }
    }

    // ── 4. MUSIC ──
    Component {
        id: musicComp
        Item {
            id: musicBody
            anchors.fill: parent

            property real curPos: 0
            property real curLen: 0
            property real _lastRead: -1

            function syncPos() {
                var p = drawer.activePlayer
                if (!p) { curPos = 0; curLen = 0; _lastRead = -1; return }
                var pos = p.position || 0
                curLen = p.length || 0
                if (Math.abs(pos - _lastRead) > 0.05) {
                    curPos = pos
                    _lastRead = pos
                } else if (drawer.isPlaying) {
                    curPos = curLen > 0 ? Math.min(curLen, curPos + 0.5) : (curPos + 0.5)
                }
            }

            Connections {
                target: drawer
                function onActivePlayerChanged() { musicBody._lastRead = -1; musicBody.syncPos() }
                function onIsPlayingChanged() { musicBody._lastRead = -1; musicBody.syncPos() }
                function onTrackTitleChanged() { musicBody._lastRead = -1; musicBody.syncPos() }
            }

            Timer {
                interval: 500
                repeat: true
                running: card.root.notchExpanded && drawer.hasPlayer
                triggeredOnStart: true
                onTriggered: musicBody.syncPos()
            }

            component LayeredCover: Item {
                id: lc
                property int coverSize: 48
                property int coverRadius: 10
                property int stepOffset: 4

                Layout.preferredWidth: coverSize + stepOffset * 2
                Layout.preferredHeight: coverSize

                // Rear sleeve 2 (furthest left peek)
                Rectangle {
                    x: 0
                    y: lc.stepOffset + 2
                    width: lc.coverSize - lc.stepOffset * 2
                    height: lc.coverSize - (lc.stepOffset + 2) * 2
                    radius: Math.max(4, lc.coverRadius - 3)
                    color: drawer.pitchBlack ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(0, 0, 0, 0.08)
                    border.width: 1
                    border.color: drawer.pitchBlack ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(0, 0, 0, 0.06)
                }

                // Rear sleeve 1 (mid peek)
                Rectangle {
                    x: lc.stepOffset
                    y: Math.max(2, Math.floor(lc.stepOffset * 0.75))
                    width: lc.coverSize - lc.stepOffset
                    height: lc.coverSize - Math.max(2, Math.floor(lc.stepOffset * 0.75)) * 2
                    radius: Math.max(5, lc.coverRadius - 2)
                    color: drawer.pitchBlack ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(0, 0, 0, 0.14)
                    border.width: 1
                    border.color: drawer.pitchBlack ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.08)
                }

                // Front Album Cover
                Item {
                    x: lc.stepOffset * 2
                    y: 0
                    width: lc.coverSize
                    height: lc.coverSize

                    Rectangle {
                        id: frontMask
                        anchors.fill: parent
                        radius: lc.coverRadius
                        color: "#FFFFFF"
                        visible: false
                        layer.enabled: true
                    }

                    Item {
                        anchors.fill: parent
                        layer.enabled: true
                        layer.smooth: true
                        layer.effect: MultiEffect {
                            maskEnabled: true
                            maskSource: frontMask
                            maskThresholdMin: 0.3
                            maskSpreadAtMin: 0.3
                        }

                        Rectangle {
                            anchors.fill: parent
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0.0; color: drawer.monoDark ? "#27272A" : "#2DD4BF" }
                                GradientStop { position: 1.0; color: drawer.monoDark ? "#18181B" : "#3B82F6" }
                            }
                            IconText {
                                anchors.centerIn: parent
                                visible: drawer.artUrl === ""
                                text: "\uE405"
                                font.pixelSize: Math.round(lc.coverSize * 0.42)
                                color: "#FFFFFF"
                            }
                        }

                        Image {
                            anchors.fill: parent
                            source: drawer.artUrl
                            visible: drawer.artUrl !== ""
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                        }
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: lc.coverRadius
                        color: "transparent"
                        border.width: 1
                        border.color: Qt.rgba(1, 1, 1, drawer.pitchBlack ? 0.14 : 0.10)
                    }
                }
            }

            component MiniScrubber: Item {
                id: ms
                property bool showTimes: true
                readonly property real frac: musicBody.curLen > 0
                    ? Math.max(0, Math.min(1, musicBody.curPos / musicBody.curLen))
                    : 0

                Layout.fillWidth: true
                Layout.preferredHeight: showTimes ? 22 : 10

                Item {
                    id: msTrackBox
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    height: 10

                    Rectangle {
                        id: msTrack
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        height: 2.5
                        radius: 1.25
                        color: drawer.pitchBlack ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.16)

                        Rectangle {
                            height: parent.height
                            width: parent.width * ms.frac
                            radius: 1.25
                            color: drawer.ink
                        }
                    }

                    Rectangle {
                        visible: musicBody.curLen > 0
                        width: 7
                        height: 7
                        radius: 3.5
                        anchors.verticalCenter: parent.verticalCenter
                        x: Math.max(0, Math.min(msTrack.width - width, msTrack.width * ms.frac - width / 2))
                        color: drawer.ink
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: !card.editMode && !card.isGhost
                            && !!drawer.activePlayer && drawer.activePlayer.canSeek && musicBody.curLen > 0
                        hoverEnabled: enabled
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: function(mouse) {
                            if (!drawer.activePlayer || musicBody.curLen <= 0) return
                            const target = Math.max(0, Math.min(1, mouse.x / width)) * musicBody.curLen
                            musicBody.curPos = target
                            drawer.activePlayer.position = target
                        }
                    }
                }

                RowLayout {
                    visible: ms.showTimes
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    Text {
                        textFormat: Text.PlainText
                        text: musicBody.curLen > 0 ? drawer.fmtTime(musicBody.curPos) : "0:00"
                        color: drawer.subMuted
                        font.family: card.root.mono
                        font.pixelSize: 9
                    }
                    Item { Layout.fillWidth: true; Layout.preferredHeight: 1 }
                    Text {
                        textFormat: Text.PlainText
                        text: musicBody.curLen > 0 ? drawer.fmtTime(musicBody.curLen) : "--:--"
                        color: drawer.subMuted
                        font.family: card.root.mono
                        font.pixelSize: 9
                    }
                }
            }

            component TransportRow: Row {
                property bool showExtended: false
                spacing: showExtended ? 8 : 3
                visible: drawer.hasPlayer

                // Shuffle (2x1 / 1x2)
                Rectangle {
                    visible: parent.showExtended && !!drawer.activePlayer && drawer.activePlayer.shuffleSupported
                    width: 24; height: 24; radius: 12
                    anchors.verticalCenter: parent.verticalCenter
                    color: (drawer.activePlayer && drawer.activePlayer.shuffle)
                        ? Qt.rgba(drawer.accent.r, drawer.accent.g, drawer.accent.b, 0.22)
                        : (shufM.containsMouse ? drawer.pillHover : "transparent")
                    IconText {
                        anchors.centerIn: parent
                        text: "shuffle"
                        font.pixelSize: 14
                        color: (drawer.activePlayer && drawer.activePlayer.shuffle) ? drawer.accent : drawer.muted
                    }
                    MouseArea {
                        id: shufM; anchors.fill: parent
                        enabled: !card.editMode && !card.isGhost
                        hoverEnabled: enabled; cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: drawer.toggleShuffle()
                    }
                }

                // Prev
                Rectangle {
                    width: 24; height: 24; radius: 12
                    anchors.verticalCenter: parent.verticalCenter
                    color: prevM.containsMouse ? drawer.pillHover : "transparent"
                    IconText {
                        anchors.centerIn: parent
                        text: "\uE045"
                        font.pixelSize: parent.parent.showExtended ? 17 : 15
                        color: drawer.ink
                    }
                    MouseArea {
                        id: prevM; anchors.fill: parent; enabled: !card.editMode && !card.isGhost
                        hoverEnabled: enabled; cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: drawer.prevTrack()
                    }
                }

                // Hero Play / Pause
                Rectangle {
                    width: parent.showExtended ? 30 : 26
                    height: parent.showExtended ? 30 : 26
                    radius: width / 2
                    anchors.verticalCenter: parent.verticalCenter
                    color: drawer.isPlaying ? drawer.ink : (playM.containsMouse ? drawer.pillHover : drawer.badgeBg)
                    IconText {
                        anchors.centerIn: parent
                        text: drawer.isPlaying ? "\uE034" : "\uE037"
                        font.pixelSize: parent.parent.showExtended ? 18 : 16
                        color: drawer.isPlaying
                            ? (drawer.pitchBlack ? "#09090B" : drawer.root.panelPaper)
                            : drawer.ink
                    }
                    MouseArea {
                        id: playM; anchors.fill: parent; enabled: !card.editMode && !card.isGhost
                        hoverEnabled: enabled; cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: drawer.togglePlayPause()
                    }
                }

                // Next
                Rectangle {
                    width: 24; height: 24; radius: 12
                    anchors.verticalCenter: parent.verticalCenter
                    color: nextM.containsMouse ? drawer.pillHover : "transparent"
                    IconText {
                        anchors.centerIn: parent
                        text: "\uE044"
                        font.pixelSize: parent.parent.showExtended ? 17 : 15
                        color: drawer.ink
                    }
                    MouseArea {
                        id: nextM; anchors.fill: parent; enabled: !card.editMode && !card.isGhost
                        hoverEnabled: enabled; cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: drawer.nextTrack()
                    }
                }

                // Repeat (2x1 / 1x2)
                Rectangle {
                    visible: parent.showExtended && !!drawer.activePlayer && drawer.activePlayer.loopSupported
                    readonly property bool loopActive: !!drawer.activePlayer && drawer.activePlayer.loopState !== MprisLoopState.None
                    width: 24; height: 24; radius: 12
                    anchors.verticalCenter: parent.verticalCenter
                    color: loopActive
                        ? Qt.rgba(drawer.accent.r, drawer.accent.g, drawer.accent.b, 0.22)
                        : (repM.containsMouse ? drawer.pillHover : "transparent")
                    IconText {
                        anchors.centerIn: parent
                        text: (drawer.activePlayer && drawer.activePlayer.loopState === MprisLoopState.Track) ? "repeat_one" : "repeat"
                        font.pixelSize: 14
                        color: parent.loopActive ? drawer.accent : drawer.muted
                    }
                    MouseArea {
                        id: repM; anchors.fill: parent
                        enabled: !card.editMode && !card.isGhost
                        hoverEnabled: enabled; cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: drawer.cycleLoopState()
                    }
                }
            }

            // 1x1 Compact Apple-Bento Layout
            RowLayout {
                anchors.fill: parent
                visible: !card.isWide && !card.isTall
                spacing: 10
                z: 4

                LayeredCover {
                    coverSize: 46
                    coverRadius: 10
                    stepOffset: 3
                    Layout.alignment: Qt.AlignVCenter
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            Text {
                                Layout.fillWidth: true
                                textFormat: Text.PlainText
                                text: drawer.trackTitle
                                color: drawer.ink
                                font.family: "Adwaita Sans"
                                font.pixelSize: 13
                                font.weight: Font.Bold
                                elide: Text.ElideRight
                            }

                            Text {
                                Layout.fillWidth: true
                                textFormat: Text.PlainText
                                text: drawer.trackSubtitle
                                color: drawer.muted
                                font.family: "Adwaita Sans"
                                font.pixelSize: 10
                                elide: Text.ElideRight
                            }
                        }

                        TransportRow {
                            Layout.alignment: Qt.AlignVCenter
                            showExtended: false
                        }
                    }

                    MiniScrubber {
                        visible: drawer.hasPlayer && musicBody.curLen > 0
                        showTimes: false
                    }
                }
            }

            // 2x1 Wide Layout (Apple Bento Music Card from attached reference)
            RowLayout {
                anchors.fill: parent
                visible: card.isWide
                spacing: 14
                z: 4

                LayeredCover {
                    coverSize: 64
                    coverRadius: 13
                    stepOffset: 5
                    Layout.alignment: Qt.AlignVCenter
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 3

                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        textFormat: Text.PlainText
                        text: drawer.trackTitle
                        color: drawer.ink
                        font.family: "Adwaita Sans"
                        font.pixelSize: 14
                        font.weight: Font.Bold
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        textFormat: Text.PlainText
                        text: drawer.trackAlbum !== ""
                            ? (drawer.trackSubtitle + " · " + drawer.trackAlbum)
                            : drawer.trackSubtitle
                        color: drawer.muted
                        font.family: "Adwaita Sans"
                        font.pixelSize: 10
                        elide: Text.ElideRight
                    }

                    MiniScrubber {
                        visible: drawer.hasPlayer
                        showTimes: true
                    }

                    Item { Layout.fillHeight: true; Layout.preferredWidth: 1 }

                    TransportRow {
                        Layout.alignment: Qt.AlignHCenter
                        showExtended: true
                    }
                }
            }

            // 1x2 Tall Layout
            ColumnLayout {
                anchors.fill: parent
                visible: card.isTall && !card.isWide
                spacing: 8
                z: 4

                LayeredCover {
                    coverSize: 78
                    coverRadius: 15
                    stepOffset: 6
                    Layout.alignment: Qt.AlignHCenter
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        textFormat: Text.PlainText
                        text: drawer.trackTitle
                        color: drawer.ink
                        font.family: "Adwaita Sans"
                        font.pixelSize: 14
                        font.weight: Font.Bold
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        textFormat: Text.PlainText
                        text: drawer.trackSubtitle
                        color: drawer.muted
                        font.family: "Adwaita Sans"
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }
                }

                MiniScrubber {
                    visible: drawer.hasPlayer
                    showTimes: true
                }

                Item { Layout.fillHeight: true; Layout.preferredWidth: 1 }

                TransportRow {
                    Layout.alignment: Qt.AlignHCenter
                    showExtended: true
                }
            }
        }
    }

    // ── 5. BLUETOOTH ──
    Component {
        id: bluetoothComp
        Item {
            id: btBody
            anchors.fill: parent

            readonly property int akkoBat: card.root.akkoBattery !== null && card.root.akkoBattery !== undefined
                ? Number(card.root.akkoBattery)
                : -1
            readonly property int scBat: card.scConnected
                && card.scSnapshot.battery_percentage !== null
                && card.scSnapshot.battery_percentage !== undefined
                ? Number(card.scSnapshot.battery_percentage)
                : -1
            readonly property int ds4Bat: card.root.ds4Battery !== null && card.root.ds4Battery !== undefined
                ? Number(card.root.ds4Battery)
                : -1
            readonly property string heroText: !drawer.btPowered
                ? "Radio Off"
                : (drawer.btConnectedCount > 0
                    ? (drawer.btDeviceNames !== "" ? drawer.btDeviceNames : (drawer.btConnectedCount + " Connected"))
                    : "No BT Link")
            readonly property string subText: !drawer.btPowered
                ? "Toggle switch to enable"
                : (drawer.btConnectedCount > 0
                    ? (drawer.btConnectedCount === 1 ? "1 active connection" : drawer.btConnectedCount + " active connections")
                    : (card.root.akkoConnected
                        ? ("AKKO via " + (card.root.akkoConnLabel || "HID"))
                        : (card.root.ds4Connected
                            ? ("DS4 via " + (card.root.ds4ConnLabel || "USB"))
                            : "No paired device active")))

            Process {
                id: btToggleProc
                onExited: {
                    drawer.refreshBluetoothBento()
                    card.root.refreshAkko()
                    card.root.refreshDs4()
                    if (card.root.soundcoreService) card.root.soundcoreService.refresh()
                }
            }

            component BtPowerSwitch: Rectangle {
                Layout.preferredWidth: 34
                Layout.preferredHeight: 19
                radius: 9.5
                color: drawer.btPowered
                    ? drawer.tone("#3B82F6")
                    : ((drawer.pitchBlack || drawer.monoDark) ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.16))
                Behavior on color { ColorAnimation { duration: 150 } }

                Rectangle {
                    width: 15
                    height: 15
                    radius: 7.5
                    anchors.verticalCenter: parent.verticalCenter
                    x: drawer.btPowered ? (parent.width - width - 2) : 2
                    color: (drawer.btPowered && drawer.monoDark) ? "#09090B" : "#FFFFFF"
                    Behavior on x { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: !card.editMode && !card.isGhost && !btToggleProc.running
                    hoverEnabled: enabled
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                        btToggleProc.command = ["bash", "-c", "bluetoothctl power " + (drawer.btPowered ? "off" : "on")]
                        btToggleProc.running = true
                    }
                }
            }

            component DriverBatteryChip: Rectangle {
                id: dChip
                property string label: ""
                property string glyph: ""
                property bool online: false
                property int battery: -1
                property bool charging: false
                property string subTab: "all"
                property color accentCol: drawer.tone("#60A5FA")
                property bool compact: true

                readonly property int blocks: 5
                readonly property int litBlocks: battery >= 0 ? Math.max(1, Math.round((battery / 100) * blocks)) : 0
                readonly property real batFrac: battery >= 0 ? Math.max(0.05, Math.min(1, battery / 100)) : 0
                readonly property color meterCol: !online
                    ? drawer.subMuted
                    : (battery >= 0 && battery <= 20 && !charging ? drawer.tone("#F97316", "mid") : drawer.tone(accentCol))

                radius: compact ? 9 : 10
                clip: true
                color: dChipMa.containsMouse ? drawer.pillHover : drawer.badgeBg
                border.width: 1
                border.color: online
                    ? Qt.rgba(meterCol.r, meterCol.g, meterCol.b, drawer.monoDark ? 0.22 : 0.24)
                    : ((drawer.pitchBlack || drawer.monoDark) ? Qt.rgba(1, 1, 1, 0.08) : drawer.cardBorder)

                // Compact 1x1 Mini Device Pill (icon + % above clean 3px rounded progress bar)
                ColumnLayout {
                    visible: dChip.compact
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    anchors.topMargin: 5
                    anchors.bottomMargin: 5
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        IconText {
                            text: dChip.glyph
                            font.pixelSize: 12
                            color: dChip.online ? dChip.meterCol : drawer.subMuted
                        }

                        Item { Layout.fillWidth: true }

                        Text {
                            textFormat: Text.PlainText
                            text: !dChip.online
                                ? "Off"
                                : (dChip.battery >= 0 ? (dChip.battery + "%" + (dChip.charging ? "⚡" : "")) : "On")
                            color: dChip.online ? drawer.ink : drawer.subMuted
                            font.family: card.root.mono
                            font.pixelSize: 10
                            font.weight: Font.Bold
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 3
                        radius: 1.5
                        color: drawer.pitchBlack ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.12)
                        clip: true

                        Rectangle {
                            visible: dChip.online && dChip.battery >= 0
                            height: parent.height
                            width: Math.max(4, Math.round(parent.width * dChip.batFrac))
                            radius: 1.5
                            color: dChip.meterCol
                        }
                    }
                }

                // Wide / Tall (2x1 / 1x2) Row with 5-block segmented charge meter
                RowLayout {
                    visible: !dChip.compact
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 8

                    IconText {
                        text: dChip.glyph
                        font.pixelSize: 14
                        color: dChip.online ? dChip.meterCol : drawer.subMuted
                    }

                    Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: dChip.label
                        color: dChip.online ? drawer.ink : drawer.muted
                        font.family: "Adwaita Sans"
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }

                    Row {
                        visible: dChip.online && dChip.battery >= 0
                        spacing: 2
                        Repeater {
                            model: dChip.blocks
                            delegate: Rectangle {
                                required property int index
                                width: 5
                                height: 11
                                radius: 1.5
                                color: index < dChip.litBlocks
                                    ? dChip.meterCol
                                    : (drawer.pitchBlack ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.14))
                            }
                        }
                    }

                    Text {
                        textFormat: Text.PlainText
                        text: !dChip.online
                            ? "Off"
                            : (dChip.battery >= 0 ? (dChip.battery + "%" + (dChip.charging ? "⚡" : "")) : "On")
                        color: dChip.online ? drawer.ink : drawer.subMuted
                        font.family: card.root.mono
                        font.pixelSize: 10
                        font.weight: Font.Bold
                    }
                }

                MouseArea {
                    id: dChipMa
                    anchors.fill: parent
                    enabled: !card.editMode && !card.isGhost
                    hoverEnabled: enabled
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: card.root.openNotchModule("bluetooth", dChip.subTab)
                }
            }

            // 1x1 Compact Apple-Bento Layout
            RowLayout {
                anchors.fill: parent
                visible: !card.isWide && !card.isTall
                spacing: 8
                z: 4

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 2

                    Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: btBody.heroText
                        color: drawer.btPowered && drawer.btConnectedCount > 0 ? drawer.ink : drawer.muted
                        font.family: "Adwaita Sans"
                        font.pixelSize: 15
                        font.weight: Font.Bold
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: btBody.subText
                        color: drawer.subMuted
                        font.family: "Adwaita Sans"
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }
                }

                BtPowerSwitch {
                    Layout.alignment: Qt.AlignVCenter
                }
            }

            // 2x1 Wide Layout
            RowLayout {
                anchors.fill: parent
                visible: card.isWide
                spacing: 12
                z: 4

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: btBody.heroText
                            color: drawer.btPowered && drawer.btConnectedCount > 0 ? drawer.ink : drawer.muted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 18
                            font.weight: Font.Bold
                            elide: Text.ElideRight
                        }
                        BtPowerSwitch {}
                    }

                    Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: btBody.subText
                        color: drawer.subMuted
                        font.family: "Adwaita Sans"
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }

                    Item { Layout.fillHeight: true; Layout.preferredWidth: 1 }
                }

                Rectangle {
                    Layout.preferredWidth: 1
                    Layout.fillHeight: true
                    Layout.topMargin: 3
                    Layout.bottomMargin: 3
                    color: drawer.cardBorder
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 5

                    DriverBatteryChip {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        label: "Akko 5075B"
                        glyph: "keyboard"
                        online: card.root.akkoConnected
                        battery: btBody.akkoBat
                        charging: card.root.akkoIsCharging
                        subTab: "akko"
                        accentCol: "#60A5FA"
                        compact: false
                    }

                    DriverBatteryChip {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        label: card.scName
                        glyph: "headphones"
                        online: card.scConnected
                        battery: btBody.scBat
                        subTab: "soundcore"
                        accentCol: "#38BDF8"
                        compact: false
                    }

                    DriverBatteryChip {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        label: "DualShock 4"
                        glyph: "sports_esports"
                        online: card.root.ds4Connected
                        battery: btBody.ds4Bat
                        charging: card.root.ds4IsCharging
                        subTab: "ds4"
                        accentCol: card.root.ds4EffectiveHex || "#818CF8"
                        compact: false
                    }
                }
            }

            // 1x2 Tall Layout
            ColumnLayout {
                anchors.fill: parent
                visible: card.isTall && !card.isWide
                spacing: 8
                z: 4

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: btBody.heroText
                        color: drawer.btPowered && drawer.btConnectedCount > 0 ? drawer.ink : drawer.muted
                        font.family: "Adwaita Sans"
                        font.pixelSize: 18
                        font.weight: Font.Bold
                        elide: Text.ElideRight
                    }

                    BtPowerSwitch {}
                }

                Text {
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                    text: btBody.subText
                    color: drawer.subMuted
                    font.family: "Adwaita Sans"
                    font.pixelSize: 11
                    wrapMode: Text.WordWrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }

                Item { Layout.fillHeight: true; Layout.preferredWidth: 1 }

                DriverBatteryChip {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 30
                    label: "Akko 5075B"
                    glyph: "keyboard"
                    online: card.root.akkoConnected
                    battery: btBody.akkoBat
                    charging: card.root.akkoIsCharging
                    subTab: "akko"
                    accentCol: "#60A5FA"
                    compact: false
                }

                DriverBatteryChip {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 30
                    label: card.scName
                    glyph: "headphones"
                    online: card.scConnected
                    battery: btBody.scBat
                    subTab: "soundcore"
                    accentCol: "#38BDF8"
                    compact: false
                }

                DriverBatteryChip {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 30
                    label: "DualShock 4"
                    glyph: "sports_esports"
                    online: card.root.ds4Connected
                    battery: btBody.ds4Bat
                    charging: card.root.ds4IsCharging
                    subTab: "ds4"
                    accentCol: card.root.ds4EffectiveHex || "#818CF8"
                    compact: false
                }
            }
        }
    }

    // ── 6. NETWORK ──
    Component {
        id: networkComp
        Item {
            id: netBody
            anchors.fill: parent

            readonly property var net: drawer.netWidget
            readonly property string mode: net ? net.mode : "none"
            readonly property bool isOnline: mode !== "none"
            readonly property bool isWifi: mode === "wifi"
            readonly property bool isEth: mode === "ethernet"
            readonly property int sigPct: isWifi && net ? Math.max(0, Math.min(100, net.signal)) : (isOnline ? 100 : 0)
            readonly property color netCol: isOnline
                ? (sigPct >= 45 || isEth ? drawer.tone("#34D399") : drawer.tone("#F59E0B", "mid"))
                : drawer.subMuted

            ColumnLayout {
                anchors.fill: parent
                spacing: 5

                Item { Layout.fillHeight: true; Layout.preferredWidth: 1 }

                // Top hero row: SSID / Interface + Signal Bars
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1

                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: !netBody.net
                                ? "Offline"
                                : (netBody.isWifi
                                    ? (netBody.net.ssid !== "" ? netBody.net.ssid : "Wi-Fi")
                                    : (netBody.isEth ? "Ethernet" : "Offline"))
                            color: netBody.isOnline ? drawer.ink : drawer.muted
                            font.family: "Adwaita Sans"
                            font.pixelSize: (card.isWide || card.isTall) ? 18 : 16
                            font.weight: Font.Bold
                            elide: Text.ElideRight
                        }

                        Text {
                            visible: card.isTall && netBody.net
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: !netBody.isOnline
                                ? "No active link"
                                : (netBody.isWifi
                                    ? (netBody.net.iface + " · Signal " + netBody.sigPct + "%")
                                    : (netBody.net.iface + " · Wired link"))
                            color: drawer.subMuted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 10
                            elide: Text.ElideRight
                        }
                    }

                    // Signal meter bars (4 ascending bars)
                    Rectangle {
                        Layout.preferredHeight: 22
                        Layout.preferredWidth: netBody.isWifi
                            ? (card.isWide ? 56 : 34)
                            : 32
                        radius: 7
                        color: drawer.pillBg
                        border.width: 1
                        border.color: drawer.pillRim

                        Row {
                            anchors.centerIn: parent
                            spacing: 3

                            Repeater {
                                model: netBody.isEth ? 1 : 4
                                delegate: Item {
                                    required property int index
                                    width: netBody.isEth ? 16 : 3
                                    height: 14

                                    IconText {
                                        visible: netBody.isEth
                                        anchors.centerIn: parent
                                        text: "lan"
                                        font.pixelSize: 13
                                        color: netBody.netCol
                                    }

                                    Rectangle {
                                        visible: !netBody.isEth
                                        anchors.bottom: parent.bottom
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        width: 3
                                        height: 4 + index * 3
                                        radius: 1.5
                                        color: {
                                            if (!netBody.isOnline) return Qt.rgba(drawer.subMuted.r, drawer.subMuted.g, drawer.subMuted.b, 0.25)
                                            var threshold = index === 0 ? 5 : (index === 1 ? 35 : (index === 2 ? 60 : 82))
                                            return netBody.sigPct >= threshold
                                                ? netBody.netCol
                                                : Qt.rgba(drawer.subMuted.r, drawer.subMuted.g, drawer.subMuted.b, 0.28)
                                        }
                                    }
                                }
                            }

                            Text {
                                visible: netBody.isWifi && card.isWide
                                anchors.verticalCenter: parent.verticalCenter
                                textFormat: Text.PlainText
                                text: netBody.sigPct + "%"
                                color: drawer.ink
                                font.family: "Adwaita Sans"
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                            }
                        }
                    }
                }

                // Bottom row: Down / Up live speed pill tiles
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 5

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 22
                        radius: 7
                        color: drawer.pillBg
                        border.width: 1
                        border.color: drawer.pillRim

                        Row {
                            anchors.centerIn: parent
                            spacing: 3
                            Text {
                                textFormat: Text.PlainText
                                text: "↓"
                                color: netBody.isOnline ? drawer.tone("#34D399") : drawer.subMuted
                                font.family: "Adwaita Sans"
                                font.pixelSize: 10
                                font.weight: Font.Bold
                            }
                            Text {
                                textFormat: Text.PlainText
                                text: (netBody.net && netBody.isOnline) ? netBody.net.formatBarRate(netBody.net.dlRate) : "--"
                                color: netBody.isOnline ? drawer.ink : drawer.subMuted
                                font.family: "Adwaita Sans"
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 22
                        radius: 7
                        color: drawer.pillBg
                        border.width: 1
                        border.color: drawer.pillRim

                        Row {
                            anchors.centerIn: parent
                            spacing: 3
                            Text {
                                textFormat: Text.PlainText
                                text: "↑"
                                color: netBody.isOnline ? drawer.tone("#38BDF8", "soft") : drawer.subMuted
                                font.family: "Adwaita Sans"
                                font.pixelSize: 10
                                font.weight: Font.Bold
                            }
                            Text {
                                textFormat: Text.PlainText
                                text: (netBody.net && netBody.isOnline) ? netBody.net.formatBarRate(netBody.net.ulRate) : "--"
                                color: netBody.isOnline ? drawer.ink : drawer.subMuted
                                font.family: "Adwaita Sans"
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                            }
                        }
                    }
                }
            }
        }
    }

    // ── 7. FOCUS (FLIGHT FOCUS — Origin -> Destination Live Flight Card) ──
    Component {
        id: focusComp
        Item {
            id: focusBody
            anchors.fill: parent

            readonly property string status: card.root.flightStatus || "ready"
            readonly property bool isFlying: status === "flying" && card.root.pomoRunning
            readonly property bool isPaused: status === "paused"
            readonly property bool isLanded: status === "landed"
            readonly property real progress: card.root.flightProgress
            readonly property color landedColor: drawer.liveGreen
            readonly property color routeColor: isLanded ? landedColor : drawer.tone("#F97316")
            readonly property string statusLabel: {
                if (isLanded) return "Arrived at " + card.root.flightDestCode
                if (isFlying) return "Landing in " + FlightRoutes.formatLandingEta(card.root.pomoRemainingSec)
                if (isPaused) return "Holding · " + FlightRoutes.formatLandingEta(card.root.pomoRemainingSec)
                return "Departs · " + Math.max(1, Math.round(card.root.pomoDurationSec / 60)) + "m leg"
            }
            readonly property string depClock: {
                void(card.root.flightClockTick)
                var ms = card.root.flightDepartedAtMs > 0 ? card.root.flightDepartedAtMs : Date.now()
                return card.root.formatClockHm(ms)
            }
            readonly property string etaClock: {
                void(card.root.flightClockTick)
                var ms = isFlying && card.root.flightEtaMs > 0
                    ? card.root.flightEtaMs
                    : (Date.now() + card.root.pomoRemainingSec * 1000)
                return card.root.formatClockHm(ms)
            }

            component FlightPlayBtn: Rectangle {
                id: fpb
                property int btnSize: 28
                width: btnSize
                height: btnSize
                radius: btnSize / 2
                color: focusBody.isFlying
                    ? focusBody.routeColor
                    : (focusBody.isLanded
                        ? focusBody.landedColor
                        : (fpbMa.containsMouse
                            ? Qt.rgba(focusBody.routeColor.r, focusBody.routeColor.g, focusBody.routeColor.b, 0.30)
                            : Qt.rgba(focusBody.routeColor.r, focusBody.routeColor.g, focusBody.routeColor.b, 0.16)))
                border.width: 1
                border.color: focusBody.isLanded
                    ? Qt.rgba(focusBody.landedColor.r, focusBody.landedColor.g, focusBody.landedColor.b, 0.65)
                    : Qt.rgba(focusBody.routeColor.r, focusBody.routeColor.g, focusBody.routeColor.b, 0.55)
                scale: fpbMa.pressed ? 0.92 : (fpbMa.containsMouse ? 1.05 : 1.0)
                Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: 140 } }

                IconText {
                    anchors.centerIn: parent
                    text: focusBody.isFlying ? "\uE034" : (focusBody.isLanded ? "replay" : "flight_takeoff")
                    font.pixelSize: Math.round(fpb.btnSize * 0.52)
                    color: (focusBody.isFlying || focusBody.isLanded) ? "#09090B" : focusBody.routeColor
                }

                MouseArea {
                    id: fpbMa
                    anchors.fill: parent
                    enabled: !card.editMode && !card.isGhost
                    hoverEnabled: enabled
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: card.root.pomoToggle()
                }
            }

            component FlightResetBtn: Rectangle {
                id: frb
                property int btnSize: 22
                width: btnSize
                height: btnSize
                radius: btnSize / 2
                color: frbMa.containsMouse ? drawer.pillHover : drawer.badgeBg
                border.width: 1
                border.color: drawer.pitchBlack ? Qt.rgba(1, 1, 1, 0.08) : drawer.cardBorder

                IconText {
                    anchors.centerIn: parent
                    text: "restart_alt"
                    font.pixelSize: Math.round(frb.btnSize * 0.58)
                    color: drawer.muted
                }

                MouseArea {
                    id: frbMa
                    anchors.fill: parent
                    enabled: !card.editMode && !card.isGhost
                    hoverEnabled: enabled
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: card.root.pomoReset()
                }
            }

            component AirportBadge: Rectangle {
                property bool isTakeoff: true
                width: 14
                height: 14
                radius: 7
                color: drawer.pitchBlack ? "#FFFFFF" : drawer.ink
                IconText {
                    anchors.centerIn: parent
                    text: parent.isTakeoff ? "flight_takeoff" : "flight_land"
                    font.pixelSize: 9
                    color: drawer.pitchBlack ? "#09090B" : (drawer.lightSurface ? "#FFFFFF" : "#09090B")
                }
            }

            // 1x1 Compact Flight Card
            ColumnLayout {
                anchors.fill: parent
                visible: !card.isWide && !card.isTall
                spacing: 4
                z: 4

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        textFormat: Text.PlainText
                        text: card.root.flightOriginCode
                        color: drawer.ink
                        font.family: "Adwaita Sans"
                        font.pixelSize: 13
                        font.weight: Font.Bold
                    }

                    FlightProgressTrack {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 18
                        progress: focusBody.progress
                        active: focusBody.isFlying
                        landed: focusBody.isLanded
                        pitchBlack: drawer.pitchBlack
                        accentColor: focusBody.routeColor
                        railHeight: 2.5
                        badgeSize: 14
                    }

                    Text {
                        textFormat: Text.PlainText
                        text: card.root.flightDestCode
                        color: drawer.ink
                        font.family: "Adwaita Sans"
                        font.pixelSize: 13
                        font.weight: Font.Bold
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0

                        Text {
                            textFormat: Text.PlainText
                            text: focusBody.isLanded ? "Landed" : drawer.fmtTime(card.root.pomoRemainingSec)
                            color: focusBody.isLanded ? focusBody.landedColor : drawer.ink
                            font.family: card.root.mono
                            font.pixelSize: 16
                            font.weight: Font.Bold
                        }

                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: card.root.flightCode + " · " + (focusBody.isLanded ? card.root.flightDestCity : card.root.flightAircraft)
                            color: drawer.subMuted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 9
                            elide: Text.ElideRight
                        }
                    }

                    FlightResetBtn {
                        visible: focusBody.status !== "ready"
                        btnSize: 22
                    }

                    FlightPlayBtn {
                        btnSize: 28
                    }
                }
            }

            // 2x1 Wide Boarding Strip (Ref Top-Left / Top-Right horizontal track)
            RowLayout {
                anchors.fill: parent
                visible: card.isWide && !card.isTall
                spacing: 12
                z: 4

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            textFormat: Text.PlainText
                            text: card.root.flightCode + " · " + card.root.flightAircraft
                            color: drawer.subMuted
                            font.family: card.root.mono
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                        }

                        Item { Layout.fillWidth: true; Layout.preferredHeight: 1 }

                        Text {
                            textFormat: Text.PlainText
                            text: focusBody.statusLabel
                            color: focusBody.isLanded ? focusBody.landedColor : (focusBody.isFlying ? focusBody.routeColor : drawer.ink)
                            font.family: "Adwaita Sans"
                            font.pixelSize: 11
                            font.weight: Font.Bold
                        }

                        Item { Layout.fillWidth: true; Layout.preferredHeight: 1 }

                        Text {
                            textFormat: Text.PlainText
                            text: focusBody.isLanded ? "Arrived" : (focusBody.isPaused ? "Holding" : "On Time")
                            color: focusBody.isLanded ? focusBody.landedColor : focusBody.routeColor
                            font.family: "Adwaita Sans"
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Column {
                            spacing: 0
                            Row {
                                spacing: 4
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    textFormat: Text.PlainText
                                    text: card.root.flightOriginCode
                                    color: drawer.ink
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 16
                                    font.weight: Font.Bold
                                }
                                AirportBadge { anchors.verticalCenter: parent.verticalCenter; isTakeoff: true }
                            }
                            Text {
                                textFormat: Text.PlainText
                                text: focusBody.depClock
                                color: focusBody.routeColor
                                font.family: card.root.mono
                                font.pixelSize: 9
                                font.weight: Font.DemiBold
                            }
                        }

                        FlightProgressTrack {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 22
                            progress: focusBody.progress
                            active: focusBody.isFlying
                            landed: focusBody.isLanded
                            pitchBlack: drawer.pitchBlack
                            monochrome: drawer.monoDark
                            accentColor: focusBody.routeColor
                            railHeight: 3
                            badgeSize: 18
                        }

                        Column {
                            spacing: 0
                            Row {
                                anchors.right: parent.right
                                spacing: 4
                                AirportBadge { anchors.verticalCenter: parent.verticalCenter; isTakeoff: false }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    textFormat: Text.PlainText
                                    text: card.root.flightDestCode
                                    color: drawer.ink
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 16
                                    font.weight: Font.Bold
                                }
                            }
                            Text {
                                anchors.right: parent.right
                                textFormat: Text.PlainText
                                text: focusBody.etaClock
                                color: focusBody.isLanded ? focusBody.landedColor : focusBody.routeColor
                                font.family: card.root.mono
                                font.pixelSize: 9
                                font.weight: Font.DemiBold
                            }
                        }
                    }
                }

                ColumnLayout {
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 4

                    FlightPlayBtn {
                        btnSize: 30
                        Layout.alignment: Qt.AlignHCenter
                    }

                    FlightResetBtn {
                        btnSize: 20
                        Layout.alignment: Qt.AlignHCenter
                    }
                }
            }

            // 1x2 Tall Vertical Route Timeline (Ref Top-Second dark vertical route card)
            ColumnLayout {
                anchors.fill: parent
                visible: card.isTall && !card.isWide
                spacing: 6
                z: 4

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        textFormat: Text.PlainText
                        text: card.root.flightCode + " · " + card.root.flightAircraft
                        color: drawer.subMuted
                        font.family: card.root.mono
                        font.pixelSize: 10
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        textFormat: Text.PlainText
                        text: focusBody.isLanded ? "Landed" : drawer.fmtTime(card.root.pomoRemainingSec)
                        color: focusBody.isLanded ? focusBody.landedColor : drawer.ink
                        font.family: card.root.mono
                        font.pixelSize: 15
                        font.weight: Font.Bold
                    }
                }

                // Vertical dotted route timeline
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    // Origin row
                    Row {
                        id: tallOrigRow
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        spacing: 8

                        Rectangle {
                            width: 10; height: 10; radius: 5
                            anchors.verticalCenter: parent.verticalCenter
                            color: focusBody.routeColor
                            border.width: 2
                            border.color: drawer.ink
                        }

                        Column {
                            spacing: 0
                            Text {
                                textFormat: Text.PlainText
                                text: card.root.flightOriginCity + " (" + card.root.flightOriginCode + ")"
                                color: drawer.ink
                                font.family: "Adwaita Sans"
                                font.pixelSize: 12
                                font.weight: Font.Bold
                            }
                            Text {
                                textFormat: Text.PlainText
                                text: "Departs " + focusBody.depClock
                                color: drawer.subMuted
                                font.family: "Adwaita Sans"
                                font.pixelSize: 9
                            }
                        }
                    }

                    // Vertical rail + moving blue plane marker
                    Item {
                        id: vTrack
                        anchors.top: tallOrigRow.bottom
                        anchors.bottom: tallDestRow.top
                        anchors.topMargin: 4
                        anchors.bottomMargin: 4
                        anchors.left: parent.left
                        width: 22

                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            width: 2
                            radius: 1
                            color: (drawer.pitchBlack || drawer.monoDark) ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0.5, 0.5, 0.55, 0.24)
                        }

                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.top: parent.top
                            width: 2
                            height: Math.max(0, parent.height * focusBody.progress)
                            radius: 1
                            color: focusBody.isLanded ? focusBody.landedColor : focusBody.routeColor
                            Behavior on height { NumberAnimation { duration: 240 } }
                        }

                        Rectangle {
                            width: 16; height: 16; radius: 8
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: Math.max(0, Math.min(parent.height - height, (parent.height - height) * focusBody.progress))
                            color: focusBody.isLanded ? focusBody.landedColor : drawer.tone("#2563EB", "soft")
                            border.width: 1
                            border.color: Qt.rgba(1, 1, 1, 0.45)
                            Behavior on y { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

                            IconText {
                                anchors.centerIn: parent
                                text: focusBody.isLanded ? "check" : "flight"
                                fill: 1
                                font.pixelSize: 10
                                rotation: focusBody.isLanded ? 0 : 180
                                color: drawer.monoDark ? "#09090B" : "#FFFFFF"
                            }
                        }
                    }

                    Column {
                        anchors.left: vTrack.right
                        anchors.leftMargin: 6
                        anchors.verticalCenter: vTrack.verticalCenter
                        spacing: 1
                        Text {
                            textFormat: Text.PlainText
                            text: focusBody.isLanded ? "Arrived" : (focusBody.isFlying ? "In Flight" : (focusBody.isPaused ? "Holding" : "Boarding"))
                            color: focusBody.isLanded ? focusBody.landedColor : focusBody.routeColor
                            font.family: "Adwaita Sans"
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                        }
                        Text {
                            textFormat: Text.PlainText
                            text: FlightRoutes.formatDistanceKm(card.root.flightDistanceKm)
                            color: drawer.subMuted
                            font.family: card.root.mono
                            font.pixelSize: 9
                        }
                    }

                    // Destination row
                    Row {
                        id: tallDestRow
                        anchors.bottom: parent.bottom
                        anchors.left: parent.left
                        anchors.right: parent.right
                        spacing: 8

                        Rectangle {
                            width: 10; height: 10; radius: 5
                            anchors.verticalCenter: parent.verticalCenter
                            color: focusBody.isLanded ? focusBody.landedColor : "transparent"
                            border.width: 2
                            border.color: focusBody.isLanded ? focusBody.landedColor : drawer.muted
                        }

                        Column {
                            spacing: 0
                            Text {
                                textFormat: Text.PlainText
                                text: card.root.flightDestCity + " (" + card.root.flightDestCode + ")"
                                color: drawer.ink
                                font.family: "Adwaita Sans"
                                font.pixelSize: 12
                                font.weight: Font.Bold
                            }
                            Text {
                                textFormat: Text.PlainText
                                text: "ETA " + focusBody.etaClock
                                color: drawer.subMuted
                                font.family: "Adwaita Sans"
                                font.pixelSize: 9
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Rectangle {
                        Layout.fillWidth: true
                        height: 26
                        radius: 13
                        color: focusBody.isFlying
                            ? focusBody.routeColor
                            : (focusBody.isLanded ? focusBody.landedColor : drawer.accentTintBg)
                        border.width: 1
                        border.color: (focusBody.isFlying || focusBody.isLanded) ? "transparent" : drawer.accentTintRim

                        Row {
                            anchors.centerIn: parent
                            spacing: 4
                            IconText {
                                anchors.verticalCenter: parent.verticalCenter
                                text: focusBody.isFlying ? "\uE034" : (focusBody.isLanded ? "replay" : "flight_takeoff")
                                font.pixelSize: 13
                                color: (focusBody.isFlying || focusBody.isLanded) ? "#09090B" : drawer.accent
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                textFormat: Text.PlainText
                                text: focusBody.isFlying ? "Pause" : (focusBody.isLanded ? "Fly Again" : (focusBody.isPaused ? "Resume" : "Takeoff"))
                                color: (focusBody.isFlying || focusBody.isLanded) ? "#09090B" : drawer.accent
                                font.family: "Adwaita Sans"
                                font.pixelSize: 10
                                font.weight: Font.Bold
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            enabled: !card.editMode && !card.isGhost
                            cursorShape: Qt.PointingHandCursor
                            onClicked: card.root.pomoToggle()
                        }
                    }

                    FlightResetBtn { btnSize: 26 }
                }
            }

            // 2x2 Full Boarding Pass Card (Ref Top-Left card)
            ColumnLayout {
                anchors.fill: parent
                visible: card.isWide && card.isTall
                spacing: 6
                z: 4

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        textFormat: Text.PlainText
                        text: card.root.flightCode
                        color: drawer.subMuted
                        font.family: "Adwaita Sans"
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        textFormat: Text.PlainText
                        text: card.root.flightSeat + " · " + FlightRoutes.formatDistanceKm(card.root.flightDistanceKm)
                        color: drawer.subMuted
                        font.family: "Adwaita Sans"
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                    }
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    textFormat: Text.PlainText
                    text: focusBody.statusLabel
                    color: focusBody.isLanded ? focusBody.landedColor : drawer.ink
                    font.family: "Adwaita Sans"
                    font.pixelSize: 15
                    font.weight: Font.Bold
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Column {
                        spacing: 1
                        Row {
                            spacing: 5
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                textFormat: Text.PlainText
                                text: card.root.flightOriginCode
                                color: drawer.ink
                                font.family: "Adwaita Sans"
                                font.pixelSize: 18
                                font.weight: Font.Bold
                            }
                            AirportBadge { anchors.verticalCenter: parent.verticalCenter; isTakeoff: true }
                        }
                        Text {
                            textFormat: Text.PlainText
                            text: focusBody.depClock
                            color: focusBody.routeColor
                            font.family: card.root.mono
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        FlightProgressTrack {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 22
                            progress: focusBody.progress
                            active: focusBody.isFlying
                            landed: focusBody.isLanded
                            pitchBlack: drawer.pitchBlack
                            monochrome: drawer.monoDark
                            accentColor: focusBody.routeColor
                            railHeight: 3.5
                            badgeSize: 20
                        }

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            textFormat: Text.PlainText
                            text: focusBody.isLanded ? "Landed" : (focusBody.isPaused ? "Holding" : "On Time")
                            color: focusBody.isLanded ? focusBody.landedColor : focusBody.routeColor
                            font.family: "Adwaita Sans"
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                        }
                    }

                    Column {
                        spacing: 1
                        Row {
                            anchors.right: parent.right
                            spacing: 5
                            AirportBadge { anchors.verticalCenter: parent.verticalCenter; isTakeoff: false }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                textFormat: Text.PlainText
                                text: card.root.flightDestCode
                                color: drawer.ink
                                font.family: "Adwaita Sans"
                                font.pixelSize: 18
                                font.weight: Font.Bold
                            }
                        }
                        Text {
                            anchors.right: parent.right
                            textFormat: Text.PlainText
                            text: focusBody.etaClock
                            color: focusBody.isLanded ? focusBody.landedColor : focusBody.routeColor
                            font.family: card.root.mono
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                        }
                    }
                }

                Item { Layout.fillHeight: true; Layout.preferredWidth: 1 }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    AircraftSilhouette {
                        Layout.preferredWidth: 72
                        Layout.preferredHeight: 28
                        bodyColor: (drawer.pitchBlack || drawer.monoDark) ? "#D4D4D8" : "#52525B"
                        wingColor: (drawer.pitchBlack || drawer.monoDark) ? "#A1A1AA" : "#71717A"
                        windowColor: (drawer.pitchBlack || drawer.monoDark) ? "#18181B" : "#FFFFFF"
                    }

                    Text {
                        textFormat: Text.PlainText
                        text: card.root.flightAircraft
                        color: drawer.muted
                        font.family: card.root.mono
                        font.pixelSize: 10
                        font.weight: Font.Bold
                    }

                    Item { Layout.fillWidth: true }

                    FlightResetBtn { btnSize: 26 }

                    Rectangle {
                        height: 26
                        width: bpBtnRow.implicitWidth + 18
                        radius: 13
                        color: focusBody.isFlying
                            ? focusBody.routeColor
                            : (focusBody.isLanded ? focusBody.landedColor : drawer.accent)

                        Row {
                            id: bpBtnRow
                            anchors.centerIn: parent
                            spacing: 4
                            IconText {
                                anchors.verticalCenter: parent.verticalCenter
                                text: focusBody.isFlying ? "\uE034" : (focusBody.isLanded ? "replay" : "flight_takeoff")
                                font.pixelSize: 13
                                color: "#09090B"
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                textFormat: Text.PlainText
                                text: focusBody.isFlying ? "Pause" : (focusBody.isLanded ? "Fly Again" : (focusBody.isPaused ? "Resume" : "Takeoff"))
                                color: "#09090B"
                                font.family: "Adwaita Sans"
                                font.pixelSize: 10
                                font.weight: Font.Bold
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            enabled: !card.editMode && !card.isGhost
                            cursorShape: Qt.PointingHandCursor
                            onClicked: card.root.pomoToggle()
                        }
                    }
                }
            }
        }
    }

    // ── 8. WEATHER (Editorial + Swiss Modular Bento) ──
    Component {
        id: weatherComp
        Item {
            id: wxBody
            anchors.fill: parent

            readonly property var w: drawer.weatherWidget
            readonly property bool ready: !!(w && w.weatherLoaded)
            readonly property var rawCTheme: w ? w.conditionTheme(w.weatherCode, w.weatherIsNight)
                : ({ bg: "#5BC0FF", fg: "#09090B", sub: "#0B2942", accent: "#E9B8FF" })
            readonly property var cTheme: drawer.monoDark
                ? ({ bg: "#FFFFFF", fg: "#09090B", sub: "#3F3F46", accent: "#FFFFFF" })
                : rawCTheme
            readonly property color cityHighlight: drawer.monoDark
                ? "#FFFFFF"
                : ((cTheme.bg === "#1E2238" || cTheme.bg === "#2B59FF")
                    ? "#E9B8FF"
                    : cTheme.accent)
            readonly property string tempText: ready ? (w.tNum(w.weatherTemp) + "°") : "--"
            readonly property string cityText: (w && w.weatherPlace) ? w.weatherPlace : "Local"
            readonly property string descText: (w && w.weatherDesc) ? w.weatherDesc : (ready ? "Clear" : "Loading")
            readonly property string moodText: (w && w.weatherTemp !== "") ? w.feelAdjective(w.weatherTemp) : ""
            readonly property string dayChip: Qt.formatDate(new Date(), "ddd d")
            readonly property string sunStr: (w && w.weatherSunset) ? w.formatSunClock(w.weatherSunset) : ""
            readonly property string windStr: (w && w.weatherWind !== "") ? w.wStr(w.weatherWind) : ""
            readonly property string rangeStr: (w && w.weatherMinC !== "" && w.weatherMaxC !== "")
                ? (w.tNum(w.weatherMinC) + "°/" + w.tNum(w.weatherMaxC) + "°")
                : ""
            readonly property string editorialRich: {
                if (!ready) {
                    var msg = (w && w.weatherUnavailable) ? "Weather offline right now." : "Fetching local forecast…"
                    return "<span style='color:" + drawer.muted + ";'>" + msg + "</span>"
                }
                var tEsc = w.escHtml(tempText)
                var cEsc = w.escHtml(cityText)
                var dEsc = w.escHtml(descText.toLowerCase())
                var mEsc = moodText !== "" ? (" and " + w.escHtml(moodText)) : ""
                return "<span style='color:" + drawer.muted + ";'>It's </span>"
                    + "<b style='color:" + drawer.ink + ";'>" + tEsc + "</b>"
                    + "<span style='color:" + drawer.muted + ";'> now in </span>"
                    + "<b style='color:" + cityHighlight + ";'>" + cEsc + ".</b>"
                    + "<span style='color:" + drawer.muted + ";'> Will be </span>"
                    + "<b style='color:" + drawer.ink + ";'>" + dEsc + mEsc + ".</b>"
            }

            // 1x1 Compact Hybrid (Color Block + Editorial + Modular Chips)
            RowLayout {
                anchors.fill: parent
                visible: !card.isWide && !card.isTall
                spacing: 8

                Rectangle {
                    Layout.preferredWidth: 74
                    Layout.fillHeight: true
                    radius: 11
                    color: wxBody.ready ? wxBody.cTheme.bg : drawer.badgeBg
                    border.width: wxBody.ready ? 0 : 1
                    border.color: drawer.cardBorder

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 7
                        spacing: 1

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 4
                            Text {
                                textFormat: Text.PlainText
                                text: wxBody.w ? wxBody.w.weatherIcon : "·"
                                color: wxBody.ready ? wxBody.cTheme.fg : drawer.muted
                                font.family: card.root.mono
                                font.pixelSize: 13
                            }
                            Item { Layout.fillWidth: true; Layout.preferredHeight: 1 }
                            Text {
                                visible: wxBody.ready
                                textFormat: Text.PlainText
                                text: card.root.weatherImperial ? "°F" : "°C"
                                color: wxBody.ready ? wxBody.cTheme.sub : drawer.subMuted
                                font.family: card.root.mono
                                font.pixelSize: 9
                                font.weight: Font.Bold
                            }
                        }

                        Item { Layout.fillHeight: true; Layout.preferredWidth: 1 }

                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: wxBody.tempText
                            color: wxBody.ready ? wxBody.cTheme.fg : drawer.ink
                            font.family: "Adwaita Sans"
                            font.pixelSize: 22
                            font.weight: Font.Bold
                            elide: Text.ElideRight
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 2

                    Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: wxBody.ready ? wxBody.cityText : "Weather"
                        color: wxBody.ready ? wxBody.cityHighlight : drawer.ink
                        font.family: "Adwaita Sans"
                        font.pixelSize: 12
                        font.weight: Font.Bold
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: {
                            if (!wxBody.ready)
                                return (wxBody.w && wxBody.w.weatherUnavailable) ? "Offline" : "Fetching…"
                            return wxBody.moodText !== ""
                                ? (wxBody.descText + " · " + wxBody.moodText)
                                : wxBody.descText
                        }
                        color: drawer.muted
                        font.family: "Adwaita Sans"
                        font.pixelSize: 10
                        elide: Text.ElideRight
                    }

                    Item { Layout.fillHeight: true; Layout.preferredWidth: 1 }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Rectangle {
                            Layout.preferredWidth: Math.round(wxDayTxt.implicitWidth) + 10
                            Layout.preferredHeight: 17
                            radius: 6
                            color: drawer.tone("#FF9F1C")
                            Text {
                                id: wxDayTxt
                                anchors.centerIn: parent
                                textFormat: Text.PlainText
                                text: wxBody.dayChip
                                color: "#09090B"
                                font.family: "Adwaita Sans"
                                font.pixelSize: 9
                                font.weight: Font.Bold
                            }
                        }

                        Rectangle {
                            visible: wxBody.rangeStr !== "" || wxBody.windStr !== ""
                            Layout.fillWidth: true
                            Layout.preferredHeight: 17
                            radius: 6
                            color: drawer.badgeBg
                            border.width: 1
                            border.color: drawer.cardBorder
                            Text {
                                anchors.centerIn: parent
                                width: parent.width - 8
                                horizontalAlignment: Text.AlignHCenter
                                textFormat: Text.PlainText
                                text: wxBody.rangeStr !== "" ? wxBody.rangeStr : wxBody.windStr
                                color: drawer.muted
                                font.family: card.root.mono
                                font.pixelSize: 9
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }
                        }
                    }
                }
            }

            // Wide (2x1) Modular Bar
            RowLayout {
                anchors.fill: parent
                visible: card.isWide && !card.isTall
                spacing: 8

                Rectangle {
                    Layout.preferredWidth: 148
                    Layout.fillHeight: true
                    radius: 11
                    color: wxBody.ready ? wxBody.cTheme.bg : drawer.badgeBg

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 9
                        spacing: 8

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            RowLayout {
                                spacing: 4
                                Text {
                                    textFormat: Text.PlainText
                                    text: wxBody.w ? wxBody.w.weatherIcon : "·"
                                    color: wxBody.ready ? wxBody.cTheme.fg : drawer.muted
                                    font.family: card.root.mono
                                    font.pixelSize: 13
                                }
                                Text {
                                    Layout.fillWidth: true
                                    textFormat: Text.PlainText
                                    text: wxBody.descText
                                    color: wxBody.ready ? wxBody.cTheme.sub : drawer.muted
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 10
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }
                            }
                            Item { Layout.fillHeight: true; Layout.preferredWidth: 1 }
                            Text {
                                Layout.fillWidth: true
                                textFormat: Text.PlainText
                                text: wxBody.cityText
                                color: wxBody.ready ? wxBody.cTheme.fg : drawer.ink
                                font.family: "Adwaita Sans"
                                font.pixelSize: 10
                                font.weight: Font.Bold
                                elide: Text.ElideRight
                            }
                        }

                        Text {
                            textFormat: Text.PlainText
                            text: wxBody.tempText
                            color: wxBody.ready ? wxBody.cTheme.fg : drawer.ink
                            font.family: "Adwaita Sans"
                            font.pixelSize: 24
                            font.weight: Font.Bold
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 11
                    color: drawer.subtleBg
                    border.width: 1
                    border.color: drawer.cardBorder

                    Text {
                        anchors.fill: parent
                        anchors.margins: 9
                        textFormat: Text.RichText
                        text: wxBody.editorialRich
                        font.family: "Adwaita Sans"
                        font.pixelSize: 11
                        wrapMode: Text.WordWrap
                        elide: Text.ElideRight
                        verticalAlignment: Text.AlignVCenter
                        maximumLineCount: 3
                    }
                }

                ColumnLayout {
                    Layout.preferredWidth: 96
                    Layout.fillHeight: true
                    spacing: 4

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 8
                        color: drawer.tone("#FF9F1C")
                        Text {
                            anchors.centerIn: parent
                            textFormat: Text.PlainText
                            text: wxBody.dayChip + (wxBody.sunStr !== "" ? (" · " + wxBody.sunStr) : "")
                            color: "#09090B"
                            font.family: "Adwaita Sans"
                            font.pixelSize: 9
                            font.weight: Font.Bold
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 8
                        color: drawer.badgeBg
                        border.width: 1
                        border.color: drawer.cardBorder
                        Text {
                            anchors.centerIn: parent
                            textFormat: Text.PlainText
                            text: wxBody.windStr !== "" ? wxBody.windStr : (wxBody.rangeStr !== "" ? wxBody.rangeStr : "Live")
                            color: drawer.ink
                            font.family: card.root.mono
                            font.pixelSize: 9
                            font.weight: Font.DemiBold
                        }
                    }
                }
            }

            // Tall (1x2) & Large (2x2) Editorial + Modular Showcase
            ColumnLayout {
                anchors.fill: parent
                visible: card.isTall
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 84
                    spacing: 8

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 12
                        color: wxBody.ready ? wxBody.cTheme.bg : drawer.badgeBg

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 10
                            spacing: 2

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 5
                                Text {
                                    textFormat: Text.PlainText
                                    text: wxBody.w ? wxBody.w.weatherIcon : "·"
                                    color: wxBody.ready ? wxBody.cTheme.fg : drawer.muted
                                    font.family: card.root.mono
                                    font.pixelSize: 15
                                }
                                Text {
                                    Layout.fillWidth: true
                                    textFormat: Text.PlainText
                                    text: wxBody.descText
                                    color: wxBody.ready ? wxBody.cTheme.sub : drawer.muted
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 10
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }
                            }

                            Item { Layout.fillHeight: true; Layout.preferredWidth: 1 }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6
                                Text {
                                    textFormat: Text.PlainText
                                    text: wxBody.tempText
                                    color: wxBody.ready ? wxBody.cTheme.fg : drawer.ink
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 28
                                    font.weight: Font.Bold
                                }
                                Text {
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignBottom
                                    Layout.bottomMargin: 4
                                    textFormat: Text.PlainText
                                    text: wxBody.cityText
                                    color: wxBody.ready ? wxBody.cTheme.sub : drawer.muted
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 11
                                    font.weight: Font.Bold
                                    elide: Text.ElideRight
                                }
                            }
                        }
                    }

                    ColumnLayout {
                        visible: card.isWide
                        Layout.preferredWidth: 112
                        Layout.fillHeight: true
                        spacing: 6

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 10
                            color: drawer.tone("#FF9F1C")
                            Text {
                                anchors.centerIn: parent
                                textFormat: Text.PlainText
                                text: wxBody.dayChip
                                color: "#09090B"
                                font.family: "Adwaita Sans"
                                font.pixelSize: 12
                                font.weight: Font.Bold
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 10
                            color: drawer.badgeBg
                            border.width: 1
                            border.color: drawer.cardBorder
                            Text {
                                anchors.centerIn: parent
                                textFormat: Text.PlainText
                                text: wxBody.sunStr !== "" ? ("☀ " + wxBody.sunStr) : (wxBody.windStr || "—")
                                color: drawer.ink
                                font.family: card.root.mono
                                font.pixelSize: 10
                                font.weight: Font.Bold
                            }
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 11
                    color: drawer.subtleBg
                    border.width: 1
                    border.color: drawer.cardBorder

                    Text {
                        anchors.fill: parent
                        anchors.margins: 10
                        textFormat: Text.RichText
                        text: wxBody.editorialRich
                        font.family: "Adwaita Sans"
                        font.pixelSize: card.isWide ? 14 : 12
                        wrapMode: Text.WordWrap
                        verticalAlignment: Text.AlignVCenter
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 24
                    spacing: 6

                    Rectangle {
                        visible: !card.isWide
                        Layout.preferredWidth: Math.round(tDayTxt.implicitWidth) + 12
                        Layout.fillHeight: true
                        radius: 8
                        color: drawer.tone("#FF9F1C")
                        Text {
                            id: tDayTxt
                            anchors.centerIn: parent
                            textFormat: Text.PlainText
                            text: wxBody.dayChip
                            color: "#09090B"
                            font.family: "Adwaita Sans"
                            font.pixelSize: 10
                            font.weight: Font.Bold
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 8
                        color: drawer.badgeBg
                        border.width: 1
                        border.color: drawer.cardBorder
                        Text {
                            anchors.centerIn: parent
                            textFormat: Text.PlainText
                            text: (wxBody.rangeStr !== "" ? wxBody.rangeStr : "")
                                + (wxBody.windStr !== "" ? ((wxBody.rangeStr !== "" ? " · " : "") + wxBody.windStr) : "")
                            color: drawer.muted
                            font.family: card.root.mono
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                        }
                    }
                }
            }
        }
    }

    // ── 8B. CLOCK & CALENDAR (Bloom Combined Card) ──
    Component {
        id: clockCalendarComp
        Item {
            id: ccBody
            anchors.fill: parent

            property date now: new Date()
            readonly property color limeAccent: drawer.tone("#E4F25B")
            readonly property string cardMode: card.root.notchClockCardMode || "clock"
            readonly property bool isDigital: card.root.notchClockDigital
            readonly property string selectedKey: {
                void(card.root.notchSelectedDateKey)
                return card.root.effectiveSelectedDateKey()
            }
            readonly property var selectedEvents: {
                void(card.root.notchCalendarEventsTick)
                return card.root.eventsForDate(selectedKey)
            }
            readonly property string tzShort: {
                var off = -now.getTimezoneOffset()
                var sgn = off >= 0 ? "+" : "−"
                var ah = Math.floor(Math.abs(off) / 60)
                return "UTC" + sgn + ah
            }
            readonly property string tzFull: card.root.notchTimeZoneCity
                ? (card.root.notchTimeZoneCity + " · " + tzShort)
                : tzShort
            function pad2(n) { return n < 10 ? ("0" + n) : String(n) }
            readonly property string dotTime: {
                var h = now.getHours()
                var m = now.getMinutes()
                if (card.root.clock12h) {
                    var h12 = h % 12
                    if (h12 === 0) h12 = 12
                    return pad2(h12) + ":" + pad2(m)
                }
                return pad2(h) + ":" + pad2(m)
            }
            readonly property string clockText: {
                var h = now.getHours()
                var m = now.getMinutes()
                if (card.root.clock12h) {
                    var h12 = h % 12
                    if (h12 === 0) h12 = 12
                    return h12 + ":" + pad2(m) + " " + (h < 12 ? "AM" : "PM")
                }
                return pad2(h) + ":" + pad2(m)
            }
            readonly property string dayChipText: Qt.formatDate(now, "ddd d")
            readonly property string monthTitle: Qt.formatDate(now, "MMMM yyyy")
            readonly property var weekDays: {
                var letters = ["M", "T", "W", "T", "F", "S", "S"]
                var d = new Date(now.getFullYear(), now.getMonth(), now.getDate())
                var dow = (d.getDay() + 6) % 7 // Mon=0..Sun=6
                var monday = new Date(d.getFullYear(), d.getMonth(), d.getDate() - dow)
                var out = []
                for (var i = 0; i < 7; i++) {
                    var cur = new Date(monday.getFullYear(), monday.getMonth(), monday.getDate() + i)
                    var key = card.root.dateKeyFor(cur)
                    out.push({
                        letter: letters[i],
                        num: cur.getDate(),
                        dateKey: key,
                        isToday: key === card.root.dateKeyFor(now)
                    })
                }
                return out
            }

            Timer {
                interval: 1000
                running: drawer.root.notchExpanded && !card.isGhost
                repeat: true
                triggeredOnStart: true
                onTriggered: ccBody.now = new Date()
            }

            // 1x1 Mode A: Clock Only (Borderless Nothing-OS × Bloom Analog / DotDigits)
            Item {
                anchors.fill: parent
                visible: !card.isWide && !card.isTall && ccBody.cardMode === "clock"

                // Digital (Dot-Matrix) Layout — inspired by Nothing OS date + bold dot digits
                ColumnLayout {
                    anchors.fill: parent
                    visible: ccBody.isDigital
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: Qt.formatDate(ccBody.now, "dddd").toUpperCase() + " · " + Qt.formatDate(ccBody.now, "dd MMM").toUpperCase()
                            color: drawer.muted
                            font.family: card.root.mono
                            font.pixelSize: 9
                            font.letterSpacing: 1.0
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                        }

                        Text {
                            textFormat: Text.PlainText
                            text: (card.root.notchTimeZoneCity || "LOCAL").toUpperCase()
                            color: drawer.subMuted
                            font.family: card.root.mono
                            font.pixelSize: 8
                            font.letterSpacing: 0.8
                        }
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        z: 4

                        RowLayout {
                            anchors.fill: parent
                            spacing: 10

                            BloomDotDigits {
                                Layout.alignment: Qt.AlignVCenter
                                value: ccBody.dotTime
                                pitch: 4.1
                                dotRadiusRatio: 0.42
                                showGhost: false
                                litColor: drawer.ink
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                                spacing: 1

                                RowLayout {
                                    spacing: 4
                                    Rectangle {
                                        width: 5
                                        height: 5
                                        radius: 2.5
                                        color: drawer.tone("#EF4444")
                                    }
                                    Text {
                                        textFormat: Text.PlainText
                                        text: card.root.clock12h ? (ccBody.now.getHours() < 12 ? "AM" : "PM") : "24H"
                                        color: drawer.ink
                                        font.family: card.root.mono
                                        font.pixelSize: 10
                                        font.weight: Font.Bold
                                        font.letterSpacing: 0.6
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    textFormat: Text.PlainText
                                    text: ":" + ccBody.pad2(ccBody.now.getSeconds()) + " · " + ccBody.tzShort
                                    color: drawer.subMuted
                                    font.family: card.root.mono
                                    font.pixelSize: 8
                                    elide: Text.ElideRight
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            enabled: !card.editMode && !card.isGhost
                            hoverEnabled: enabled
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: card.root.notchClockDigital = !card.root.notchClockDigital
                        }
                    }
                }

                // Analog Layout — borderless geometric dial + orbiting red second dot
                RowLayout {
                    anchors.fill: parent
                    visible: !ccBody.isDigital
                    spacing: 12

                    Item {
                        Layout.preferredWidth: 58
                        Layout.preferredHeight: 58
                        Layout.alignment: Qt.AlignVCenter
                        z: 4

                        BloomAnalogDial {
                            anchors.fill: parent
                            now: ccBody.now
                            dialStyle: "nothing"
                            faceColor: drawer.pitchBlack
                                ? Qt.rgba(1, 1, 1, 0.08)
                                : Qt.rgba(drawer.ink.r, drawer.ink.g, drawer.ink.b, 0.09)
                            handColor: drawer.ink
                            minuteHandColor: Qt.rgba(drawer.ink.r, drawer.ink.g, drawer.ink.b, 0.50)
                            secondColor: drawer.tone("#EF4444", "mid")
                        }

                        MouseArea {
                            anchors.fill: parent
                            enabled: !card.editMode && !card.isGhost
                            hoverEnabled: enabled
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: card.root.notchClockDigital = !card.root.notchClockDigital
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 1

                        Item { Layout.fillHeight: true }

                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: Qt.formatDate(ccBody.now, "dddd").toUpperCase()
                            color: drawer.subMuted
                            font.family: card.root.mono
                            font.pixelSize: 8
                            font.letterSpacing: 1.0
                            elide: Text.ElideRight
                        }

                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: ccBody.clockText
                            color: drawer.ink
                            font.family: "Adwaita Sans"
                            font.pixelSize: 17
                            font.weight: Font.Bold
                            elide: Text.ElideRight
                        }

                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: Qt.formatDate(ccBody.now, "dd MMM").toUpperCase() + " · " + ccBody.tzFull
                            color: drawer.muted
                            font.family: card.root.mono
                            font.pixelSize: 8
                            font.letterSpacing: 0.5
                            elide: Text.ElideRight
                        }

                        Item { Layout.fillHeight: true }
                    }
                }
            }

            // 1x1 Mode B: Calendar Only (Bloom Week Strip + Agenda)
            ColumnLayout {
                anchors.fill: parent
                visible: !card.isWide && !card.isTall && ccBody.cardMode === "calendar"
                spacing: 6

                Row {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 24
                    spacing: 4
                    z: 4

                    Repeater {
                        model: ccBody.weekDays
                        delegate: Item {
                            required property var modelData
                            readonly property bool active: modelData.dateKey === ccBody.selectedKey
                            readonly property bool hasEv: {
                                void(card.root.notchCalendarEventsTick)
                                return card.root.eventsForDate(modelData.dateKey).length > 0
                            }
                            width: Math.max(20, Math.floor((parent.width - 24) / 7))
                            height: 24

                            Rectangle {
                                anchors.centerIn: parent
                                width: Math.min(parent.width, 24)
                                height: 24
                                radius: 12
                                color: active
                                    ? (drawer.pitchBlack ? "#FFFFFF" : drawer.accent)
                                    : (calOnlyMa.containsMouse ? drawer.pillHover : "transparent")
                                border.width: active ? 0 : 1
                                border.color: modelData.isToday
                                    ? (drawer.pitchBlack ? ccBody.limeAccent : drawer.accent)
                                    : (drawer.pitchBlack ? Qt.rgba(1, 1, 1, 0.25) : drawer.cardBorder)

                                Text {
                                    anchors.centerIn: parent
                                    anchors.verticalCenterOffset: hasEv ? -1 : 0
                                    textFormat: Text.PlainText
                                    text: modelData.letter
                                    color: active
                                        ? (drawer.pitchBlack ? "#0B0B0D" : drawer.onAccent)
                                        : drawer.ink
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 10
                                    font.weight: (active || modelData.isToday) ? Font.Bold : Font.Medium
                                }

                                Rectangle {
                                    visible: hasEv
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.bottom: parent.bottom
                                    anchors.bottomMargin: 2.5
                                    width: 3
                                    height: 3
                                    radius: 1.5
                                    color: active
                                        ? (drawer.pitchBlack ? "#0B0B0D" : drawer.onAccent)
                                        : ccBody.limeAccent
                                }
                            }

                            MouseArea {
                                id: calOnlyMa
                                anchors.fill: parent
                                enabled: !card.editMode && !card.isGhost
                                hoverEnabled: enabled
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: card.root.notchSelectedDateKey = modelData.dateKey
                            }
                        }
                    }
                }

                Item { Layout.fillHeight: true }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Rectangle {
                        visible: ccBody.selectedEvents.length > 0
                        width: 3
                        height: 15
                        radius: 1.5
                        color: ccBody.selectedEvents.length > 0
                            ? (ccBody.selectedEvents[0].color || ccBody.limeAccent)
                            : ccBody.limeAccent
                    }

                    Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: ccBody.selectedEvents.length > 0
                            ? ((ccBody.selectedEvents[0].time || "") + "  " + (ccBody.selectedEvents[0].title || ""))
                            : (Qt.formatDate(ccBody.now, "ddd, MMM d") + " · Free day")
                        color: ccBody.selectedEvents.length > 0 ? drawer.ink : drawer.muted
                        font.family: "Adwaita Sans"
                        font.pixelSize: 11
                        font.weight: ccBody.selectedEvents.length > 0 ? Font.Medium : Font.Normal
                        elide: Text.ElideRight
                    }
                }
            }

            // 1x1 Mode C: Combined Bloom Clock + Week Strip
            RowLayout {
                anchors.fill: parent
                visible: !card.isWide && !card.isTall && ccBody.cardMode === "combined"
                spacing: 8

                // Left: Borderless Clock (tap to toggle Analog <-> DotDigits)
                Item {
                    Layout.preferredWidth: 64
                    Layout.fillHeight: true
                    z: 4

                    BloomAnalogDial {
                        anchors.centerIn: parent
                        width: 52
                        height: 52
                        visible: !ccBody.isDigital
                        now: ccBody.now
                        dialStyle: "nothing"
                        faceColor: drawer.pitchBlack
                            ? Qt.rgba(1, 1, 1, 0.08)
                            : Qt.rgba(drawer.ink.r, drawer.ink.g, drawer.ink.b, 0.09)
                        handColor: drawer.ink
                        minuteHandColor: Qt.rgba(drawer.ink.r, drawer.ink.g, drawer.ink.b, 0.50)
                        secondColor: "#EF4444"
                    }

                    Column {
                        anchors.centerIn: parent
                        visible: ccBody.isDigital
                        spacing: 3

                        BloomDotDigits {
                            anchors.horizontalCenter: parent.horizontalCenter
                            value: ccBody.dotTime
                            pitch: 2.4
                            dotRadiusRatio: 0.42
                            showGhost: false
                            litColor: drawer.ink
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            textFormat: Text.PlainText
                            text: card.root.clock12h ? (ccBody.now.getHours() < 12 ? "AM" : "PM") : ccBody.tzShort
                            color: drawer.tone("#EF4444")
                            font.family: card.root.mono
                            font.pixelSize: 8
                            font.weight: Font.Bold
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: !card.editMode && !card.isGhost
                        hoverEnabled: enabled
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: card.root.notchClockDigital = !card.root.notchClockDigital
                    }
                }

                // Right: Date chip + 7-day Bloom pills + agenda preview
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 3

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Rectangle {
                            Layout.preferredWidth: ccDayChipTxt.implicitWidth + 10
                            Layout.preferredHeight: 16
                            radius: 5
                            color: drawer.pitchBlack ? "#FFFFFF" : drawer.accent
                            Text {
                                id: ccDayChipTxt
                                anchors.centerIn: parent
                                textFormat: Text.PlainText
                                text: ccBody.dayChipText
                                color: drawer.pitchBlack ? "#0B0B0D" : drawer.onAccent
                                font.family: "Adwaita Sans"
                                font.pixelSize: 9
                                font.weight: Font.Bold
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: ccBody.isDigital ? ccBody.tzShort : ccBody.clockText
                            color: drawer.muted
                            font.family: card.root.mono
                            font.pixelSize: 9
                            font.weight: Font.DemiBold
                            horizontalAlignment: Text.AlignRight
                            elide: Text.ElideRight
                        }
                    }

                    // 7-Day M T W T F S S Bloom Strip
                    Row {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 20
                        spacing: 2
                        z: 4

                        Repeater {
                            model: ccBody.weekDays
                            delegate: Item {
                                required property var modelData
                                readonly property bool active: modelData.dateKey === ccBody.selectedKey
                                readonly property bool hasEv: {
                                    void(card.root.notchCalendarEventsTick)
                                    return card.root.eventsForDate(modelData.dateKey).length > 0
                                }
                                width: Math.max(15, Math.floor((parent.width - 12) / 7))
                                height: 20

                                Rectangle {
                                    anchors.centerIn: parent
                                    width: Math.min(parent.width, 18)
                                    height: 18
                                    radius: 9
                                    color: active
                                        ? (drawer.pitchBlack ? "#FFFFFF" : drawer.accent)
                                        : (wkMa.containsMouse ? drawer.pillHover : "transparent")
                                    border.width: active ? 0 : 1
                                    border.color: modelData.isToday
                                        ? (drawer.pitchBlack ? ccBody.limeAccent : drawer.accent)
                                        : (drawer.pitchBlack ? Qt.rgba(1, 1, 1, 0.22) : drawer.cardBorder)

                                    Text {
                                        anchors.centerIn: parent
                                        anchors.verticalCenterOffset: hasEv ? -1 : 0
                                        textFormat: Text.PlainText
                                        text: modelData.letter
                                        color: active
                                            ? (drawer.pitchBlack ? "#0B0B0D" : drawer.onAccent)
                                            : drawer.ink
                                        font.family: "Adwaita Sans"
                                        font.pixelSize: 8
                                        font.weight: (active || modelData.isToday) ? Font.Bold : Font.Medium
                                    }

                                    Rectangle {
                                        visible: hasEv
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        anchors.bottom: parent.bottom
                                        anchors.bottomMargin: 1.5
                                        width: 2.5
                                        height: 2.5
                                        radius: 1.25
                                        color: active
                                            ? (drawer.pitchBlack ? "#0B0B0D" : drawer.onAccent)
                                            : ccBody.limeAccent
                                    }
                                }

                                MouseArea {
                                    id: wkMa
                                    anchors.fill: parent
                                    enabled: !card.editMode && !card.isGhost
                                    hoverEnabled: enabled
                                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: card.root.notchSelectedDateKey = modelData.dateKey
                                }
                            }
                        }
                    }

                    // Bottom 1-line agenda preview
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Rectangle {
                            visible: ccBody.selectedEvents.length > 0
                            width: 3
                            height: 10
                            radius: 1.5
                            color: ccBody.selectedEvents.length > 0
                                ? (ccBody.selectedEvents[0].color || ccBody.limeAccent)
                                : ccBody.limeAccent
                        }

                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: ccBody.selectedEvents.length > 0
                                ? ((ccBody.selectedEvents[0].time || "") + " " + (ccBody.selectedEvents[0].title || ""))
                                : "Free day · Tap to plan"
                            color: ccBody.selectedEvents.length > 0 ? drawer.ink : drawer.subMuted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 9
                            font.weight: ccBody.selectedEvents.length > 0 ? Font.Medium : Font.Normal
                            elide: Text.ElideRight
                        }
                    }
                }
            }

            // 2x1 Wide Modular Split (Clock Left + Bloom Calendar & Agenda Right)
            RowLayout {
                anchors.fill: parent
                visible: card.isWide && !card.isTall
                spacing: 10

                Item {
                    Layout.preferredWidth: 132
                    Layout.fillHeight: true
                    z: 4

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 4
                        spacing: 8

                        BloomAnalogDial {
                            Layout.preferredWidth: 50
                            Layout.preferredHeight: 50
                            visible: !ccBody.isDigital
                            now: ccBody.now
                            dialStyle: "nothing"
                            faceColor: drawer.pitchBlack
                                ? Qt.rgba(1, 1, 1, 0.08)
                                : Qt.rgba(drawer.ink.r, drawer.ink.g, drawer.ink.b, 0.09)
                            handColor: drawer.ink
                            minuteHandColor: Qt.rgba(drawer.ink.r, drawer.ink.g, drawer.ink.b, 0.50)
                            secondColor: drawer.tone("#EF4444", "mid")
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            BloomDotDigits {
                                visible: ccBody.isDigital
                                value: ccBody.dotTime
                                pitch: 2.8
                                dotRadiusRatio: 0.42
                                showGhost: false
                                litColor: drawer.ink
                            }

                            Text {
                                visible: !ccBody.isDigital
                                textFormat: Text.PlainText
                                text: ccBody.clockText
                                color: drawer.ink
                                font.family: card.root.mono
                                font.pixelSize: 12
                                font.weight: Font.Bold
                            }

                            Text {
                                Layout.fillWidth: true
                                textFormat: Text.PlainText
                                text: ccBody.tzFull
                                color: drawer.subMuted
                                font.family: card.root.mono
                                font.pixelSize: 8
                                elide: Text.ElideRight
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: !card.editMode && !card.isGhost
                        hoverEnabled: enabled
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: card.root.notchClockDigital = !card.root.notchClockDigital
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            textFormat: Text.PlainText
                            text: ccBody.monthTitle
                            color: drawer.ink
                            font.family: "Adwaita Sans"
                            font.pixelSize: 11
                            font.weight: Font.Bold
                        }

                        Item { Layout.fillWidth: true }

                        Row {
                            spacing: 3
                            z: 4
                            Repeater {
                                model: ccBody.weekDays
                                delegate: Item {
                                    required property var modelData
                                    readonly property bool active: modelData.dateKey === ccBody.selectedKey
                                    readonly property bool hasEv: {
                                        void(card.root.notchCalendarEventsTick)
                                        return card.root.eventsForDate(modelData.dateKey).length > 0
                                    }
                                    width: 22
                                    height: 22

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 11
                                        color: active
                                            ? (drawer.pitchBlack ? "#FFFFFF" : drawer.accent)
                                            : (wkWideMa.containsMouse ? drawer.pillHover : "transparent")
                                        border.width: active ? 0 : 1
                                        border.color: modelData.isToday
                                            ? (drawer.pitchBlack ? ccBody.limeAccent : drawer.accent)
                                            : (drawer.pitchBlack ? Qt.rgba(1, 1, 1, 0.25) : drawer.cardBorder)

                                        Text {
                                            anchors.centerIn: parent
                                            anchors.verticalCenterOffset: hasEv ? -1 : 0
                                            textFormat: Text.PlainText
                                            text: modelData.letter
                                            color: active
                                                ? (drawer.pitchBlack ? "#0B0B0D" : drawer.onAccent)
                                                : drawer.ink
                                            font.family: "Adwaita Sans"
                                            font.pixelSize: 9
                                            font.weight: (active || modelData.isToday) ? Font.Bold : Font.Medium
                                        }

                                        Rectangle {
                                            visible: hasEv
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            anchors.bottom: parent.bottom
                                            anchors.bottomMargin: 2
                                            width: 2.5
                                            height: 2.5
                                            radius: 1.25
                                            color: active
                                                ? (drawer.pitchBlack ? "#0B0B0D" : drawer.onAccent)
                                                : ccBody.limeAccent
                                        }
                                    }

                                    MouseArea {
                                        id: wkWideMa
                                        anchors.fill: parent
                                        enabled: !card.editMode && !card.isGhost
                                        hoverEnabled: enabled
                                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onClicked: card.root.notchSelectedDateKey = modelData.dateKey
                                    }
                                }
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 9
                        color: drawer.subtleBg
                        border.width: 1
                        border.color: drawer.cardBorder

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 6

                            Rectangle {
                                visible: ccBody.selectedEvents.length > 0
                                width: 3
                                height: 14
                                radius: 1.5
                                color: ccBody.selectedEvents.length > 0
                                    ? (ccBody.selectedEvents[0].color || ccBody.limeAccent)
                                    : ccBody.limeAccent
                            }

                            Text {
                                Layout.fillWidth: true
                                textFormat: Text.PlainText
                                text: ccBody.selectedEvents.length > 0
                                    ? ((ccBody.selectedEvents[0].time || "") + " · " + (ccBody.selectedEvents[0].title || ""))
                                    : "Free day. Nothing scheduled."
                                color: ccBody.selectedEvents.length > 0 ? drawer.ink : drawer.muted
                                font.family: "Adwaita Sans"
                                font.pixelSize: 10
                                elide: Text.ElideRight
                            }
                        }
                    }
                }
            }

            // 1x2 Tall & 2x2 Large Bloom Clock + Calendar Showcase
            GridLayout {
                anchors.fill: parent
                visible: card.isTall
                columns: card.isWide ? 2 : 1
                rowSpacing: 8
                columnSpacing: 10

                // Borderless Clock Hero
                Item {
                    Layout.fillWidth: !card.isWide
                    Layout.preferredWidth: card.isWide ? 168 : -1
                    Layout.preferredHeight: card.isWide ? -1 : 86
                    Layout.fillHeight: card.isWide
                    z: 4

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 4
                        spacing: 4

                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            BloomAnalogDial {
                                anchors.centerIn: parent
                                width: card.isWide ? 96 : 62
                                height: card.isWide ? 96 : 62
                                visible: !ccBody.isDigital
                                now: ccBody.now
                                dialStyle: "nothing"
                                faceColor: drawer.pitchBlack
                                    ? Qt.rgba(1, 1, 1, 0.08)
                                    : Qt.rgba(drawer.ink.r, drawer.ink.g, drawer.ink.b, 0.09)
                                handColor: drawer.ink
                                minuteHandColor: Qt.rgba(drawer.ink.r, drawer.ink.g, drawer.ink.b, 0.50)
                                secondColor: drawer.tone("#EF4444", "mid")
                            }

                            BloomDotDigits {
                                anchors.centerIn: parent
                                visible: ccBody.isDigital
                                value: ccBody.dotTime
                                pitch: card.isWide ? 4.6 : 3.6
                                dotRadiusRatio: 0.42
                                showGhost: false
                                litColor: drawer.ink
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            textFormat: Text.PlainText
                            text: ccBody.clockText + " · " + ccBody.tzFull
                            color: drawer.muted
                            font.family: card.root.mono
                            font.pixelSize: 9
                            elide: Text.ElideRight
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: !card.editMode && !card.isGhost
                        hoverEnabled: enabled
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: card.root.notchClockDigital = !card.root.notchClockDigital
                    }
                }

                // Calendar + Agenda Box
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 12
                    color: drawer.pitchBlack ? "#08071E" : drawer.subtleBg
                    border.width: 1
                    border.color: drawer.pitchBlack ? Qt.rgba(0.43, 0.36, 1.0, 0.28) : drawer.cardBorder

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 9
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                Layout.fillWidth: true
                                textFormat: Text.PlainText
                                text: ccBody.monthTitle
                                color: drawer.ink
                                font.family: "Adwaita Sans"
                                font.pixelSize: 11
                                font.weight: Font.Bold
                                elide: Text.ElideRight
                            }
                            Text {
                                textFormat: Text.PlainText
                                text: ccBody.dayChipText
                                color: drawer.pitchBlack ? ccBody.limeAccent : drawer.accent
                                font.family: "Adwaita Sans"
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                            }
                        }

                        Row {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 24
                            spacing: 3
                            z: 4

                            Repeater {
                                model: ccBody.weekDays
                                delegate: Item {
                                    required property var modelData
                                    readonly property bool active: modelData.dateKey === ccBody.selectedKey
                                    readonly property bool hasEv: {
                                        void(card.root.notchCalendarEventsTick)
                                        return card.root.eventsForDate(modelData.dateKey).length > 0
                                    }
                                    width: Math.max(18, Math.floor((parent.width - 18) / 7))
                                    height: 24

                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: Math.min(parent.width, 24)
                                        height: 24
                                        radius: 12
                                        color: active
                                            ? (drawer.pitchBlack ? "#FFFFFF" : drawer.accent)
                                            : (wkTallMa.containsMouse ? drawer.pillHover : "transparent")
                                        border.width: active ? 0 : 1
                                        border.color: modelData.isToday
                                            ? (drawer.pitchBlack ? ccBody.limeAccent : drawer.accent)
                                            : (drawer.pitchBlack ? Qt.rgba(1, 1, 1, 0.25) : drawer.cardBorder)

                                        Text {
                                            anchors.centerIn: parent
                                            anchors.verticalCenterOffset: hasEv ? -1 : 0
                                            textFormat: Text.PlainText
                                            text: modelData.letter
                                            color: active
                                                ? (drawer.pitchBlack ? "#0B0B0D" : drawer.onAccent)
                                                : drawer.ink
                                            font.family: "Adwaita Sans"
                                            font.pixelSize: 9
                                            font.weight: (active || modelData.isToday) ? Font.Bold : Font.Medium
                                        }

                                        Rectangle {
                                            visible: hasEv
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            anchors.bottom: parent.bottom
                                            anchors.bottomMargin: 2.5
                                            width: 3
                                            height: 3
                                            radius: 1.5
                                            color: active
                                                ? (drawer.pitchBlack ? "#0B0B0D" : drawer.onAccent)
                                                : ccBody.limeAccent
                                        }
                                    }

                                    MouseArea {
                                        id: wkTallMa
                                        anchors.fill: parent
                                        enabled: !card.editMode && !card.isGhost
                                        hoverEnabled: enabled
                                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onClicked: card.root.notchSelectedDateKey = modelData.dateKey
                                    }
                                }
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 4

                            Text {
                                visible: ccBody.selectedEvents.length === 0
                                textFormat: Text.PlainText
                                text: "Free day. Nothing scheduled."
                                color: drawer.muted
                                font.family: "Adwaita Sans"
                                font.pixelSize: 10
                            }

                            Repeater {
                                model: ccBody.selectedEvents.slice(0, card.isWide ? 4 : 2)
                                delegate: RowLayout {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Rectangle {
                                        width: 3
                                        height: 13
                                        radius: 1.5
                                        color: modelData.color || ccBody.limeAccent
                                    }

                                    Text {
                                        textFormat: Text.PlainText
                                        text: modelData.time || "09:00"
                                        color: drawer.muted
                                        font.family: card.root.mono
                                        font.pixelSize: 9
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        textFormat: Text.PlainText
                                        text: modelData.title || ""
                                        color: drawer.ink
                                        font.family: "Adwaita Sans"
                                        font.pixelSize: 10
                                        elide: Text.ElideRight
                                    }
                                }
                            }

                            Item { Layout.fillHeight: true }
                        }
                    }
                }
            }
        }
    }

    // ── 9. AUDIO & DISPLAY ──
    Component {
        id: audioComp
        Item {
            id: audioBody
            anchors.fill: parent

            readonly property int volPct: drawer.audioWidget ? Math.max(0, Math.min(100, drawer.audioWidget.volume)) : 0
            readonly property bool isMuted: !!(drawer.audioWidget && drawer.audioWidget.muted)
            readonly property color volCol: isMuted ? drawer.tone("#F97316", "mid") : drawer.tone("#8B5CF6")
            readonly property bool hasBri: card.root.hasBacklight && !!drawer.brightnessWidget
            readonly property int briPct: hasBri ? Math.max(0, Math.min(100, drawer.brightnessWidget.percent)) : 0

            Process {
                id: audioActionProc
            }

            ColumnLayout {
                anchors.fill: parent
                spacing: 5

                Item { Layout.fillHeight: true; Layout.preferredWidth: 1 }

                // Hero row shown only when no backlight slider is needed (1x1 audio-only or tall cards)
                RowLayout {
                    visible: !audioBody.hasBri || card.isTall
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: drawer.audioWidget
                            ? (audioBody.isMuted ? "Muted" : (audioBody.volPct + "%"))
                            : "--"
                        color: audioBody.isMuted ? drawer.tone("#F97316", "mid") : drawer.ink
                        font.family: "Adwaita Sans"
                        font.pixelSize: 22
                        font.weight: Font.Bold
                        elide: Text.ElideRight
                    }

                    Text {
                        visible: card.isTall && audioBody.hasBri
                        textFormat: Text.PlainText
                        text: "Bri " + audioBody.briPct + "%"
                        color: drawer.tone("#F59E0B", "soft")
                        font.family: "Adwaita Sans"
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                    }
                }

                // Volume capsule slider with inline mute + step buttons
                Rectangle {
                    id: volCapsule
                    Layout.fillWidth: true
                    Layout.preferredHeight: audioBody.hasBri ? 27 : 26
                    radius: 9
                    color: drawer.pillBg
                    border.width: 1
                    border.color: audioBody.isMuted
                        ? (drawer.monoDark ? Qt.rgba(1, 1, 1, 0.35) : Qt.rgba(0.98, 0.45, 0.09, 0.45))
                        : drawer.pillRim
                    clip: true
                    z: 4

                    // Proportional capsule fill
                    Rectangle {
                        width: Math.max(0, parent.width * (audioBody.volPct / 100.0))
                        height: parent.height
                        color: Qt.rgba(audioBody.volCol.r, audioBody.volCol.g, audioBody.volCol.b, (drawer.pitchBlack || drawer.monoDark) ? 0.24 : 0.20)
                        Behavior on width { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                        Rectangle {
                            visible: parent.width >= 6
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.topMargin: 5
                            anchors.bottomMargin: 5
                            anchors.rightMargin: 2
                            width: 2
                            radius: 1
                            color: audioBody.volCol
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 4
                        anchors.rightMargin: 4
                        spacing: 4

                        Rectangle {
                            Layout.preferredWidth: 20
                            Layout.preferredHeight: 19
                            radius: 6
                            color: muteMa.containsMouse ? drawer.pillHover : Qt.rgba(0, 0, 0, (drawer.pitchBlack || drawer.monoDark) ? 0.35 : 0.08)
                            IconText {
                                anchors.centerIn: parent
                                text: audioBody.isMuted ? "volume_off" : "volume_up"
                                font.pixelSize: 13
                                color: audioBody.isMuted ? drawer.tone("#F97316", "mid") : drawer.ink
                            }
                            MouseArea {
                                id: muteMa
                                anchors.fill: parent
                                enabled: !card.editMode && !card.isGhost && !!drawer.audioWidget
                                hoverEnabled: enabled
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: {
                                    audioActionProc.command = ["bash", "-c", drawer.audioWidget.muteCommand]
                                    audioActionProc.running = false
                                    audioActionProc.running = true
                                }
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: drawer.audioWidget
                                ? (audioBody.isMuted ? ("Muted · " + audioBody.volPct + "%") : ("Vol " + audioBody.volPct + "%"))
                                : "Audio --"
                            color: drawer.ink
                            font.family: "Adwaita Sans"
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }

                        Rectangle {
                            Layout.preferredWidth: 19
                            Layout.preferredHeight: 19
                            radius: 6
                            color: volDnMa.containsMouse ? drawer.pillHover : Qt.rgba(0, 0, 0, drawer.pitchBlack ? 0.35 : 0.08)
                            Text { anchors.centerIn: parent; text: "-"; color: drawer.ink; font.pixelSize: 12; font.weight: Font.Bold }
                            MouseArea {
                                id: volDnMa
                                anchors.fill: parent
                                enabled: !card.editMode && !card.isGhost && !!drawer.audioWidget
                                hoverEnabled: enabled
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: {
                                    audioActionProc.command = ["bash", "-c", drawer.audioWidget.volumeCommand(-1)]
                                    audioActionProc.running = false
                                    audioActionProc.running = true
                                }
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 19
                            Layout.preferredHeight: 19
                            radius: 6
                            color: volUpMa.containsMouse ? drawer.pillHover : Qt.rgba(0, 0, 0, drawer.pitchBlack ? 0.35 : 0.08)
                            Text { anchors.centerIn: parent; text: "+"; color: drawer.ink; font.pixelSize: 12; font.weight: Font.Bold }
                            MouseArea {
                                id: volUpMa
                                anchors.fill: parent
                                enabled: !card.editMode && !card.isGhost && !!drawer.audioWidget
                                hoverEnabled: enabled
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: {
                                    audioActionProc.command = ["bash", "-c", drawer.audioWidget.volumeCommand(1)]
                                    audioActionProc.running = false
                                    audioActionProc.running = true
                                }
                            }
                        }
                    }
                }

                // Brightness capsule slider (shown when backlight exists)
                Rectangle {
                    visible: audioBody.hasBri
                    Layout.fillWidth: true
                    Layout.preferredHeight: 25
                    radius: 9
                    color: drawer.pillBg
                    border.width: 1
                    border.color: drawer.pillRim
                    clip: true
                    z: 4

                    Rectangle {
                        width: Math.max(0, parent.width * (audioBody.briPct / 100.0))
                        height: parent.height
                        color: drawer.monoDark ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(0.96, 0.62, 0.04, drawer.pitchBlack ? 0.25 : 0.18)
                        Behavior on width { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                        Rectangle {
                            visible: parent.width >= 6
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.topMargin: 5
                            anchors.bottomMargin: 5
                            anchors.rightMargin: 2
                            width: 2
                            radius: 1
                            color: drawer.tone("#F59E0B")
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 4
                        anchors.rightMargin: 4
                        spacing: 4

                        Rectangle {
                            Layout.preferredWidth: 20
                            Layout.preferredHeight: 18
                            radius: 6
                            color: Qt.rgba(0, 0, 0, (drawer.pitchBlack || drawer.monoDark) ? 0.35 : 0.08)
                            IconText {
                                anchors.centerIn: parent
                                text: "light_mode"
                                font.pixelSize: 12
                                color: drawer.tone("#F59E0B")
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: "Bri " + audioBody.briPct + "%"
                            color: drawer.ink
                            font.family: "Adwaita Sans"
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }

                        Rectangle {
                            Layout.preferredWidth: 19
                            Layout.preferredHeight: 18
                            radius: 6
                            color: briDnMa.containsMouse ? drawer.pillHover : Qt.rgba(0, 0, 0, drawer.pitchBlack ? 0.35 : 0.08)
                            Text { anchors.centerIn: parent; text: "-"; color: drawer.ink; font.pixelSize: 12; font.weight: Font.Bold }
                            MouseArea {
                                id: briDnMa
                                anchors.fill: parent
                                enabled: !card.editMode && !card.isGhost && !!drawer.brightnessWidget
                                hoverEnabled: enabled
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: drawer.brightnessWidget.runBrightnessStep(false)
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 19
                            Layout.preferredHeight: 18
                            radius: 6
                            color: briUpMa.containsMouse ? drawer.pillHover : Qt.rgba(0, 0, 0, drawer.pitchBlack ? 0.35 : 0.08)
                            Text { anchors.centerIn: parent; text: "+"; color: drawer.ink; font.pixelSize: 12; font.weight: Font.Bold }
                            MouseArea {
                                id: briUpMa
                                anchors.fill: parent
                                enabled: !card.editMode && !card.isGhost && !!drawer.brightnessWidget
                                hoverEnabled: enabled
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: drawer.brightnessWidget.runBrightnessStep(true)
                            }
                        }
                    }
                }
            }
        }
    }

    // ── 10. AKKO 5075B ──
    Component {
        id: akkoComp
        Item {
            id: akkoBody
            anchors.fill: parent

            readonly property bool online: card.root.akkoConnected
            readonly property bool hasBat: online && card.root.akkoBattery !== null
            readonly property int batPct: hasBat ? Math.max(0, Math.min(100, card.root.akkoBattery)) : 0
            readonly property color batCol: batPct <= 20 ? drawer.tone("#F97316", "mid") : drawer.tone("#22C55E")
            readonly property string rgbMode: (card.root.akkoBacklight && card.root.akkoBacklight.mode_name)
                ? card.root.akkoBacklight.mode_name
                : "Off"
            readonly property bool rgbRainbow: !!(card.root.akkoBacklight && card.root.akkoBacklight.is_rainbow)
            readonly property string rgbHex: (card.root.akkoBacklight && card.root.akkoBacklight.hex)
                ? card.root.akkoBacklight.hex
                : ""

            ColumnLayout {
                anchors.fill: parent
                spacing: 5

                Item { Layout.fillHeight: true; Layout.preferredWidth: 1 }

                // Hero percentage + 5-block segmented charge meter
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 3

                        Text {
                            textFormat: Text.PlainText
                            text: !akkoBody.online
                                ? "Offline"
                                : (akkoBody.hasBat
                                    ? (akkoBody.batPct + "%")
                                    : (card.root.akkoConnLabel || "Wired"))
                            color: akkoBody.online ? drawer.ink : drawer.muted
                            font.family: "Adwaita Sans"
                            font.pixelSize: akkoBody.online && akkoBody.hasBat ? 22 : 16
                            font.weight: Font.Bold
                            elide: Text.ElideRight
                        }

                        IconText {
                            visible: akkoBody.online && card.root.akkoIsCharging
                            text: "bolt"
                            font.pixelSize: 15
                            color: drawer.tone("#22C55E")
                        }
                    }

                    // 5-block segmented battery bar (Apple Bento style)
                    Row {
                        visible: akkoBody.online && akkoBody.hasBat
                        spacing: 3
                        Layout.alignment: Qt.AlignVCenter

                        Repeater {
                            model: 5
                            delegate: Rectangle {
                                required property int index
                                readonly property int filledBlocks: Math.ceil(akkoBody.batPct / 20.0)
                                width: card.isWide ? 7 : 5
                                height: 17
                                radius: 2.5
                                color: index < filledBlocks
                                    ? akkoBody.batCol
                                    : drawer.pillBg
                                border.width: index < filledBlocks ? 0 : 1
                                border.color: drawer.pillRim
                            }
                        }
                    }
                }

                // Bottom RGB color swatch & connection badge pill
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 22
                    radius: 8
                    color: drawer.pillBg
                    border.width: 1
                    border.color: drawer.pillRim

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 7
                        anchors.rightMargin: 7
                        spacing: 6

                        Rectangle {
                            Layout.preferredWidth: 8
                            Layout.preferredHeight: 8
                            radius: 4
                            color: !akkoBody.online
                                ? drawer.subMuted
                                : (akkoBody.rgbRainbow
                                    ? "#EC4899"
                                    : (akkoBody.rgbHex !== "" ? akkoBody.rgbHex : "#A1A1AA"))
                            border.width: akkoBody.online ? 1 : 0
                            border.color: Qt.rgba(1, 1, 1, 0.35)
                        }

                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: !akkoBody.online
                                ? "Tap to inspect"
                                : ("RGB " + akkoBody.rgbMode)
                            color: akkoBody.online ? drawer.ink : drawer.subMuted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 10
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                        }

                        Text {
                            visible: akkoBody.online && card.root.akkoConnLabel !== ""
                            textFormat: Text.PlainText
                            text: card.root.akkoConnLabel
                            color: drawer.subMuted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                        }
                    }
                }
            }
        }
    }

    // ── 11. SOUNDCORE Q20i ──
    Component {
        id: soundcoreComp
        Item {
            id: scBody
            anchors.fill: parent

            readonly property bool online: card.scConnected
            readonly property var snap: card.scSnapshot
            readonly property bool hasBat: online && snap && snap.battery_percentage !== undefined && snap.battery_percentage !== null
            readonly property int batPct: hasBat ? Math.max(0, Math.min(100, snap.battery_percentage)) : 0
            readonly property color batCol: batPct <= 20 ? drawer.tone("#F97316", "mid") : drawer.tone("#60A5FA")
            readonly property string noiseMode: (snap && snap.noise_mode) ? snap.noise_mode : ""
            readonly property bool supportsAnc: snap && (snap.supports_noise_control === true || (Array.isArray(snap.noise_modes) && snap.noise_modes.length > 0))
            readonly property var audioProfiles: (snap && Array.isArray(snap.audio_profiles)) ? snap.audio_profiles : []

            ColumnLayout {
                anchors.fill: parent
                spacing: 5

                Item { Layout.fillHeight: true; Layout.preferredWidth: 1 }

                // Hero battery % + 5-block charge bar
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: !scBody.online
                            ? "Offline"
                            : (scBody.hasBat
                                ? ((scBody.snap.battery_approximate ? "~" : "") + scBody.batPct + "%")
                                : "Online")
                        color: scBody.online ? drawer.ink : drawer.muted
                        font.family: "Adwaita Sans"
                        font.pixelSize: scBody.online ? 22 : 16
                        font.weight: Font.Bold
                        elide: Text.ElideRight
                    }

                    Row {
                        visible: scBody.online && scBody.hasBat
                        spacing: 3
                        Layout.alignment: Qt.AlignVCenter

                        Repeater {
                            model: 5
                            delegate: Rectangle {
                                required property int index
                                readonly property int filledBlocks: Math.ceil(scBody.batPct / 20.0)
                                width: card.isWide ? 7 : 5
                                height: 17
                                radius: 2.5
                                color: index < filledBlocks
                                    ? scBody.batCol
                                    : drawer.pillBg
                                border.width: index < filledBlocks ? 0 : 1
                                border.color: drawer.pillRim
                            }
                        }
                    }
                }

                // Inline clickable Noise Mode selector pills (when connected & supported)
                RowLayout {
                    visible: scBody.online && scBody.supportsAnc
                    Layout.fillWidth: true
                    spacing: 4
                    z: 5

                    Repeater {
                        model: [
                            { mode: "NoiseCanceling", cmd: "noise-canceling", label: "ANC" },
                            { mode: "Transparency", cmd: "transparency", label: "Trans" },
                            { mode: "Normal", cmd: "normal", label: "Off" }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool active: scBody.noiseMode === modelData.mode
                            Layout.fillWidth: true
                            Layout.preferredHeight: 22
                            radius: 7
                            color: active
                                ? (drawer.monoDark ? drawer.accent : Qt.rgba(0.23, 0.51, 0.96, 0.24))
                                : (scModeMa.containsMouse ? drawer.pillHover : drawer.pillBg)
                            border.width: 1
                            border.color: active
                                ? (drawer.monoDark ? "transparent" : Qt.rgba(0.38, 0.65, 0.98, 0.72))
                                : drawer.pillRim

                            Behavior on color { ColorAnimation { duration: 120 } }

                            Text {
                                anchors.centerIn: parent
                                textFormat: Text.PlainText
                                text: modelData.label
                                color: active ? (drawer.monoDark ? drawer.onAccent : "#93C5FD") : drawer.muted
                                font.family: "Adwaita Sans"
                                font.pixelSize: 10
                                font.weight: active ? Font.Bold : Font.Medium
                            }

                            MouseArea {
                                id: scModeMa
                                anchors.fill: parent
                                enabled: !card.editMode && !card.isGhost && !!card.root.soundcoreService
                                hoverEnabled: enabled
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: if (card.root.soundcoreService) card.root.soundcoreService.setMode(modelData.cmd)
                            }
                        }
                    }
                }

                // Inline clickable Audio Profile / Codec pills (when connected without ANC)
                RowLayout {
                    visible: scBody.online && !scBody.supportsAnc && scBody.audioProfiles.length > 0
                    Layout.fillWidth: true
                    spacing: 4
                    z: 5

                    Repeater {
                        model: scBody.audioProfiles
                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool active: modelData.active === true
                            Layout.fillWidth: true
                            Layout.preferredHeight: 22
                            radius: 7
                            color: active
                                ? (drawer.monoDark ? drawer.accent : Qt.rgba(0.23, 0.51, 0.96, 0.24))
                                : (scProfMa.containsMouse ? drawer.pillHover : drawer.pillBg)
                            border.width: 1
                            border.color: active
                                ? (drawer.monoDark ? "transparent" : Qt.rgba(0.38, 0.65, 0.98, 0.72))
                                : drawer.pillRim

                            Behavior on color { ColorAnimation { duration: 120 } }

                            Text {
                                anchors.centerIn: parent
                                textFormat: Text.PlainText
                                text: String(modelData.short_label || modelData.codec || modelData.id)
                                color: active ? (drawer.monoDark ? drawer.onAccent : "#93C5FD") : drawer.muted
                                font.family: "Adwaita Sans"
                                font.pixelSize: 10
                                font.weight: active ? Font.Bold : Font.Medium
                            }

                            MouseArea {
                                id: scProfMa
                                anchors.fill: parent
                                enabled: !card.editMode && !card.isGhost && !!card.root.soundcoreService
                                hoverEnabled: enabled
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: if (card.root.soundcoreService) card.root.soundcoreService.setProfile(modelData.id)
                            }
                        }
                    }
                }

                // Offline hint pill
                Rectangle {
                    visible: !scBody.online
                    Layout.fillWidth: true
                    Layout.preferredHeight: 22
                    radius: 8
                    color: drawer.pillBg
                    border.width: 1
                    border.color: drawer.pillRim

                    Text {
                        anchors.centerIn: parent
                        textFormat: Text.PlainText
                        text: "Tap to connect headset"
                        color: drawer.subMuted
                        font.family: "Adwaita Sans"
                        font.pixelSize: 10
                        font.weight: Font.Medium
                    }
                }
            }
        }
    }

    // ── 12. QUICK PLUGINS STRIP ──
    Component {
        id: pluginsStripComp
        Item {
            anchors.fill: parent
            clip: true

            Flow {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 5
                z: 4

                Rectangle {
                    height: 24
                    width: lRow.implicitWidth + 12
                    radius: 8
                    color: lMa.containsMouse ? drawer.pillHover : drawer.pillBg
                    border.width: 1; border.color: drawer.pillRim
                    Row {
                        id: lRow; anchors.centerIn: parent; spacing: 4
                        IconText { anchors.verticalCenter: parent.verticalCenter; text: "apps"; font.pixelSize: 13; color: drawer.ink }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: "Launcher"; color: drawer.ink; font.family: "Adwaita Sans"; font.pixelSize: 10; font.weight: Font.Medium }
                    }
                    MouseArea {
                        id: lMa; anchors.fill: parent; enabled: !card.editMode && !card.isGhost
                        hoverEnabled: enabled; cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: {
                            card.root.notchPinned = false
                            card.root.notchExpanded = false
                            Quickshell.execDetached(["omarchy-launch-walker"])
                        }
                    }
                }

                Rectangle {
                    height: 24
                    width: awakeRow.implicitWidth + 12
                    radius: 8
                    color: card.root.idleInhibited
                        ? drawer.accent
                        : (awakeMa.containsMouse ? drawer.pillHover : drawer.pillBg)
                    border.width: 1; border.color: card.root.idleInhibited ? "transparent" : drawer.pillRim
                    Row {
                        id: awakeRow; anchors.centerIn: parent; spacing: 4
                        IconText { anchors.verticalCenter: parent.verticalCenter; text: "coffee"; font.pixelSize: 13; color: card.root.idleInhibited ? drawer.onAccent : drawer.ink }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: "Awake"; color: card.root.idleInhibited ? drawer.onAccent : drawer.ink; font.family: "Adwaita Sans"; font.pixelSize: 10; font.weight: Font.Medium }
                    }
                    MouseArea {
                        id: awakeMa; anchors.fill: parent; enabled: !card.editMode && !card.isGhost
                        hoverEnabled: enabled; cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: card.root.idleInhibited = !card.root.idleInhibited
                    }
                }

                Rectangle {
                    height: 24
                    width: shotsRow.implicitWidth + 12
                    radius: 8
                    color: shotsMa.containsMouse ? drawer.pillHover : drawer.pillBg
                    border.width: 1; border.color: drawer.pillRim
                    Row {
                        id: shotsRow; anchors.centerIn: parent; spacing: 4
                        IconText { anchors.verticalCenter: parent.verticalCenter; text: "photo_library"; font.pixelSize: 13; color: drawer.ink }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: "Captures"; color: drawer.ink; font.family: "Adwaita Sans"; font.pixelSize: 10; font.weight: Font.Medium }
                    }
                    MouseArea {
                        id: shotsMa; anchors.fill: parent; enabled: !card.editMode && !card.isGhost
                        hoverEnabled: enabled; cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: {
                            card.root.notchPinned = false
                            card.root.notchExpanded = false
                            card.root.openMediaBrowser("screenshots")
                        }
                    }
                }

                Rectangle {
                    height: 24
                    width: wallRow.implicitWidth + 12
                    radius: 8
                    color: wallMa.containsMouse ? drawer.pillHover : drawer.pillBg
                    border.width: 1; border.color: drawer.pillRim
                    Row {
                        id: wallRow; anchors.centerIn: parent; spacing: 4
                        IconText { anchors.verticalCenter: parent.verticalCenter; text: "palette"; font.pixelSize: 13; color: drawer.ink }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: "Themes"; color: drawer.ink; font.family: "Adwaita Sans"; font.pixelSize: 10; font.weight: Font.Medium }
                    }
                    MouseArea {
                        id: wallMa; anchors.fill: parent; enabled: !card.editMode && !card.isGhost
                        hoverEnabled: enabled; cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: {
                            card.root.notchPinned = false
                            card.root.notchExpanded = false
                            card.root.openImagePicker("theme")
                        }
                    }
                }

                Rectangle {
                    height: 24
                    width: allRow.implicitWidth + 12
                    radius: 8
                    color: allMa.containsMouse ? drawer.pillHover : drawer.pillBg
                    border.width: 1; border.color: drawer.pillRim
                    Row {
                        id: allRow; anchors.centerIn: parent; spacing: 4
                        IconText { anchors.verticalCenter: parent.verticalCenter; text: "system_update_alt"; font.pixelSize: 13; color: drawer.muted }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: "Updates"; color: drawer.muted; font.family: "Adwaita Sans"; font.pixelSize: 10; font.weight: Font.Medium }
                    }
                    MouseArea {
                        id: allMa; anchors.fill: parent; enabled: !card.editMode && !card.isGhost
                        hoverEnabled: enabled; cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: card.root.openNotchModule("updates", "")
                    }
                }
            }
        }
    }
}
