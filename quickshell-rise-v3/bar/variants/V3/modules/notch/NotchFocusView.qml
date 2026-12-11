import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."
import "FlightRoutes.js" as FlightRoutes

Item {
    id: focusView

    required property var root
    required property var drawer

    property string rightTab: "route" // "route" | "log"
    property string pickingEnd: "dest" // "origin" | "dest"
    property string regionFilter: "ALL" // "ALL" | "APAC" | "EMEA" | "AMER"
    property string searchQuery: ""

    readonly property string status: root.flightStatus || "ready"
    readonly property bool isFlying: status === "flying" && root.pomoRunning
    readonly property bool isPaused: status === "paused"
    readonly property bool isLanded: status === "landed"
    readonly property color landedColor: drawer.liveGreen
    readonly property color routeColor: isLanded ? landedColor : drawer.tone("#F97316")
    readonly property string depClock: {
        void(root.flightClockTick)
        var ms = root.flightDepartedAtMs > 0 ? root.flightDepartedAtMs : Date.now()
        return root.formatClockHm(ms)
    }
    readonly property string etaClock: {
        void(root.flightClockTick)
        var ms = isFlying && root.flightEtaMs > 0
            ? root.flightEtaMs
            : (Date.now() + root.pomoRemainingSec * 1000)
        return root.formatClockHm(ms)
    }
    readonly property var airportList: FlightRoutes.searchAirports(searchQuery, regionFilter)
    readonly property int loggedMinutes: {
        var list = Array.isArray(root.flightLog) ? root.flightLog : []
        var total = 0
        for (var i = 0; i < list.length; i++) total += Math.round((list[i].durationSec || 0) / 60)
        return total
    }

    Component.onDestruction: root.notchKeyboardInputActive = false

    component DeckPill: Rectangle {
        id: dp
        property string label: ""
        property bool active: false
        property bool enabledBtn: true
        signal triggered()

        height: 24
        radius: 12
        opacity: enabledBtn ? 1.0 : 0.42
        color: active
            ? drawer.accentTintBg
            : (dpMa.containsMouse && enabledBtn ? drawer.pillHover : drawer.pillBg)
        border.width: 1
        border.color: active ? drawer.accentTintRim : drawer.pillRim

        Text {
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: dp.label
            color: dp.active ? drawer.accent : drawer.ink
            font.family: "Adwaita Sans"
            font.pixelSize: 10
            font.weight: dp.active ? Font.Bold : Font.Medium
        }

        MouseArea {
            id: dpMa
            anchors.fill: parent
            enabled: dp.enabledBtn
            hoverEnabled: enabled
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: dp.triggered()
        }
    }

    RowLayout {
        anchors.fill: parent
        spacing: 12

        // ── LEFT PANE: LIVE BOARDING PASS + FLIGHT CONTROLS + ALERTS ──
        ColumnLayout {
            Layout.fillWidth: true
            Layout.preferredWidth: 54
            Layout.fillHeight: true
            spacing: 8

            // Boarding Pass Hero Card
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 16
                color: drawer.cardBg
                border.width: 1
                border.color: isLanded
                    ? Qt.rgba(0.13, 0.77, 0.37, 0.45)
                    : (isFlying ? Qt.rgba(0.98, 0.45, 0.09, 0.38) : drawer.cardBorder)

                Rectangle {
                    anchors.fill: parent
                    radius: parent.radius
                    visible: drawer.pitchBlack
                    opacity: 0.9
                    gradient: Gradient {
                        orientation: Gradient.Vertical
                        GradientStop {
                            position: 0.0
                            color: focusView.isLanded
                                ? Qt.rgba(0.13, 0.77, 0.37, 0.16)
                                : Qt.rgba(0.98, 0.45, 0.09, focusView.isFlying ? 0.16 : 0.08)
                        }
                        GradientStop { position: 0.65; color: "transparent" }
                    }
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 8

                    // Flight number & seat/distance
                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            textFormat: Text.PlainText
                            text: root.flightCode + " · " + root.flightAircraft
                            color: drawer.muted
                            font.family: root.mono
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            textFormat: Text.PlainText
                            text: root.flightSeat + " · " + FlightRoutes.formatDistanceKm(root.flightDistanceKm)
                            color: drawer.muted
                            font.family: root.mono
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                        }
                    }

                    // Status + big live countdown
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                textFormat: Text.PlainText
                                text: focusView.isLanded
                                    ? ("Arrived at " + root.flightDestCity)
                                    : (focusView.isFlying
                                        ? ("Landing in " + FlightRoutes.formatLandingEta(root.pomoRemainingSec))
                                        : (focusView.isPaused
                                            ? "Flight Holding"
                                            : ("Ready · " + Math.max(1, Math.round(root.pomoDurationSec / 60)) + "m Flight")))
                                color: focusView.isLanded ? focusView.landedColor : drawer.ink
                                font.family: "Adwaita Sans"
                                font.pixelSize: 14
                                font.weight: Font.Bold
                            }
                            Text {
                                textFormat: Text.PlainText
                                text: Math.round(root.flightProgress * 100) + "% flown · "
                                    + (focusView.isLanded ? "Destination reached" : (focusView.isPaused ? "Paused mid-air" : "On Time"))
                                color: focusView.isLanded ? focusView.landedColor : focusView.routeColor
                                font.family: "Adwaita Sans"
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                            }
                        }

                        Text {
                            textFormat: Text.PlainText
                            text: focusView.isLanded ? "0:00" : drawer.fmtTime(root.pomoRemainingSec)
                            color: focusView.isLanded ? "#22C55E" : drawer.ink
                            font.family: root.mono
                            font.pixelSize: 22
                            font.weight: Font.Bold
                        }
                    }

                    // Origin -> Flight Track -> Destination
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Column {
                            spacing: 1
                            Row {
                                spacing: 4
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    textFormat: Text.PlainText
                                    text: root.flightOriginCode
                                    color: drawer.ink
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 20
                                    font.weight: Font.Bold
                                }
                                Rectangle {
                                    width: 15; height: 15; radius: 7.5
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: drawer.pitchBlack ? "#FFFFFF" : drawer.ink
                                    IconText {
                                        anchors.centerIn: parent
                                        text: "flight_takeoff"
                                        font.pixelSize: 9
                                        color: drawer.pitchBlack ? "#09090B" : (drawer.lightSurface ? "#FFFFFF" : "#09090B")
                                    }
                                }
                            }
                            Text {
                                textFormat: Text.PlainText
                                text: root.flightOriginCity
                                color: drawer.muted
                                font.family: "Adwaita Sans"
                                font.pixelSize: 10
                            }
                            Text {
                                textFormat: Text.PlainText
                                text: focusView.depClock
                                color: focusView.routeColor
                                font.family: root.mono
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                            }
                        }

                        FlightProgressTrack {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 26
                            progress: root.flightProgress
                            active: focusView.isFlying
                            landed: focusView.isLanded
                            pitchBlack: drawer.pitchBlack
                            monochrome: drawer.monoDark
                            accentColor: focusView.routeColor
                            railHeight: 4
                            badgeSize: 22
                        }

                        Column {
                            spacing: 1
                            Row {
                                anchors.right: parent.right
                                spacing: 4
                                Rectangle {
                                    width: 15; height: 15; radius: 7.5
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: drawer.pitchBlack ? "#FFFFFF" : drawer.ink
                                    IconText {
                                        anchors.centerIn: parent
                                        text: "flight_land"
                                        font.pixelSize: 9
                                        color: drawer.pitchBlack ? "#09090B" : (drawer.lightSurface ? "#FFFFFF" : "#09090B")
                                    }
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    textFormat: Text.PlainText
                                    text: root.flightDestCode
                                    color: drawer.ink
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 20
                                    font.weight: Font.Bold
                                }
                            }
                            Text {
                                anchors.right: parent.right
                                textFormat: Text.PlainText
                                text: root.flightDestCity
                                color: drawer.muted
                                font.family: "Adwaita Sans"
                                font.pixelSize: 10
                            }
                            Text {
                                anchors.right: parent.right
                                textFormat: Text.PlainText
                                text: focusView.etaClock
                                color: focusView.isLanded ? focusView.landedColor : focusView.routeColor
                                font.family: root.mono
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                            }
                        }
                    }

                    Item { Layout.fillHeight: true; Layout.preferredWidth: 1 }

                    // Aircraft Silhouette + Duration Fine-tune
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        AircraftSilhouette {
                            Layout.preferredWidth: 82
                            Layout.preferredHeight: 30
                            bodyColor: (drawer.pitchBlack || drawer.monoDark) ? "#D4D4D8" : "#52525B"
                            wingColor: (drawer.pitchBlack || drawer.monoDark) ? "#A1A1AA" : "#71717A"
                            windowColor: (drawer.pitchBlack || drawer.monoDark) ? "#18181B" : "#FFFFFF"
                        }

                        Item { Layout.fillWidth: true }

                        Row {
                            spacing: 4
                            visible: !root.pomoRunning
                            DeckPill { width: 32; label: "-5m"; onTriggered: root.adjustFlightDurationMinutes(-5) }
                            DeckPill { width: 30; label: "-1m"; onTriggered: root.adjustFlightDurationMinutes(-1) }
                            DeckPill { width: 30; label: "+1m"; onTriggered: root.adjustFlightDurationMinutes(1) }
                            DeckPill { width: 32; label: "+5m"; onTriggered: root.adjustFlightDurationMinutes(5) }
                        }
                    }
                }
            }

            // Primary Flight Controls Row
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    Layout.fillWidth: true
                    height: 34
                    radius: 17
                    color: focusView.isFlying
                        ? focusView.routeColor
                        : (focusView.isLanded ? focusView.landedColor : drawer.accent)
                    scale: mainActMa.pressed ? 0.97 : 1.0
                    Behavior on scale { NumberAnimation { duration: 100 } }

                    Row {
                        anchors.centerIn: parent
                        spacing: 6
                        IconText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: focusView.isFlying ? "\uE034" : (focusView.isLanded ? "replay" : "flight_takeoff")
                            font.pixelSize: 16
                            color: "#09090B"
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            textFormat: Text.PlainText
                            text: focusView.isFlying
                                ? "Pause Flight"
                                : (focusView.isLanded ? "Fly Again" : (focusView.isPaused ? "Resume Flight" : "Takeoff"))
                            color: "#09090B"
                            font.family: "Adwaita Sans"
                            font.pixelSize: 12
                            font.weight: Font.Bold
                        }
                    }

                    MouseArea {
                        id: mainActMa
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.pomoToggle()
                    }
                }

                Rectangle {
                    width: 34
                    height: 34
                    radius: 17
                    color: rstBtnMa.containsMouse ? drawer.pillHover : drawer.pillBg
                    border.width: 1
                    border.color: drawer.pillRim
                    IconText { anchors.centerIn: parent; text: "restart_alt"; font.pixelSize: 16; color: drawer.ink }
                    TooltipMixin { id: rstTip; root: focusView.root; owner: parent; text: "Reset flight" }
                    MouseArea {
                        id: rstBtnMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: rstTip.show()
                        onExited: rstTip.hide()
                        onClicked: { rstTip.hide(); root.pomoReset() }
                    }
                }

                Rectangle {
                    width: 34
                    height: 34
                    radius: 17
                    opacity: root.pomoRunning ? 0.45 : 1.0
                    color: swpBtnMa.containsMouse && !root.pomoRunning ? drawer.pillHover : drawer.pillBg
                    border.width: 1
                    border.color: drawer.pillRim
                    IconText { anchors.centerIn: parent; text: "swap_horiz"; font.pixelSize: 16; color: drawer.ink }
                    TooltipMixin { id: swpTip; root: focusView.root; owner: parent; text: "Swap Origin & Destination" }
                    MouseArea {
                        id: swpBtnMa
                        anchors.fill: parent
                        enabled: !root.pomoRunning
                        hoverEnabled: enabled
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onEntered: swpTip.show()
                        onExited: swpTip.hide()
                        onClicked: { swpTip.hide(); root.swapFlightRoute() }
                    }
                }
            }

            // Arrival Announcement & Cabin Chime Bar
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 34
                radius: 11
                color: drawer.cardBg
                border.width: 1
                border.color: drawer.cardBorder

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 8
                    spacing: 6

                    DeckPill {
                        Layout.preferredWidth: 92
                        label: root.flightNotifyOnArrival ? "Announce: On" : "Announce: Off"
                        active: root.flightNotifyOnArrival
                        onTriggered: root.setFlightNotifyOnArrival(!root.flightNotifyOnArrival)
                    }

                    DeckPill {
                        Layout.preferredWidth: 86
                        label: root.flightSoundOnArrival ? "Chime: On" : "Chime: Off"
                        active: root.flightSoundOnArrival
                        onTriggered: root.setFlightSoundOnArrival(!root.flightSoundOnArrival)
                    }

                    Item { Layout.fillWidth: true }

                    DeckPill {
                        Layout.preferredWidth: 78
                        label: "Test Chime"
                        onTriggered: root.playCabinChime()
                    }
                }
            }
        }

        // ── RIGHT PANE: LOCATION PICKER & FLIGHT LOG ──
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredWidth: 46
            Layout.fillHeight: true
            clip: true
            radius: 16
            color: drawer.cardBg
            border.width: 1
            border.color: drawer.cardBorder

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 8

                // Top Tab Strip: Route Locations vs Flight Log
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    DeckPill {
                        Layout.fillWidth: true
                        label: "Locations & Duration"
                        active: focusView.rightTab === "route"
                        onTriggered: focusView.rightTab = "route"
                    }
                    DeckPill {
                        Layout.fillWidth: true
                        label: "Flight Log (" + (Array.isArray(root.flightLog) ? root.flightLog.length : 0) + ")"
                        active: focusView.rightTab === "log"
                        onTriggered: focusView.rightTab = "log"
                    }
                }

                // TAB 1: LOCATION PICKER (ORIGIN / DESTINATION)
                ColumnLayout {
                    visible: focusView.rightTab === "route"
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 7

                    // Origin / Destination selector pills
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Rectangle {
                            Layout.fillWidth: true
                            height: 36
                            radius: 10
                            color: focusView.pickingEnd === "origin" ? drawer.accentTintBg : drawer.subtleBg
                            border.width: 1
                            border.color: focusView.pickingEnd === "origin" ? drawer.accentTintRim : drawer.cardBorder

                            Column {
                                anchors.centerIn: parent
                                spacing: 0
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    textFormat: Text.PlainText
                                    text: "FROM · " + root.flightOriginCode
                                    color: focusView.pickingEnd === "origin" ? drawer.accent : drawer.ink
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 10
                                    font.weight: Font.Bold
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    textFormat: Text.PlainText
                                    text: root.flightOriginCity
                                    color: drawer.muted
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 9
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: focusView.pickingEnd = "origin"
                            }
                        }

                        IconText { text: "arrow_forward"; font.pixelSize: 14; color: drawer.muted }

                        Rectangle {
                            Layout.fillWidth: true
                            height: 36
                            radius: 10
                            color: focusView.pickingEnd === "dest" ? drawer.accentTintBg : drawer.subtleBg
                            border.width: 1
                            border.color: focusView.pickingEnd === "dest" ? drawer.accentTintRim : drawer.cardBorder

                            Column {
                                anchors.centerIn: parent
                                spacing: 0
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    textFormat: Text.PlainText
                                    text: "TO · " + root.flightDestCode
                                    color: focusView.pickingEnd === "dest" ? drawer.accent : drawer.ink
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 10
                                    font.weight: Font.Bold
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    textFormat: Text.PlainText
                                    text: root.flightDestCity
                                    color: drawer.muted
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 9
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: focusView.pickingEnd = "dest"
                            }
                        }
                    }

                    // Search + Region Chips
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Rectangle {
                            Layout.fillWidth: true
                            height: 28
                            radius: 9
                            color: drawer.subtleBg
                            border.width: 1
                            border.color: apSearchInput.activeFocus ? drawer.accent : drawer.cardBorder

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 6
                                spacing: 4

                                IconText { text: "search"; font.pixelSize: 13; color: drawer.muted }

                                TextInput {
                                    id: apSearchInput
                                    Layout.fillWidth: true
                                    color: drawer.ink
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 11
                                    clip: true
                                    selectByMouse: true
                                    onTextChanged: focusView.searchQuery = text
                                    onActiveFocusChanged: focusView.root.notchKeyboardInputActive = activeFocus && focusView.rightTab === "route"
                                    onVisibleChanged: if (!visible && activeFocus) { focus = false; focusView.root.notchKeyboardInputActive = false }
                                    Keys.onEscapePressed: {
                                        focus = false
                                        focusView.root.notchKeyboardInputActive = false
                                    }

                                    Text {
                                        visible: apSearchInput.text === ""
                                        anchors.fill: parent
                                        verticalAlignment: Text.AlignVCenter
                                        textFormat: Text.PlainText
                                        text: "Search city or IATA..."
                                        color: drawer.subMuted
                                        font.family: "Adwaita Sans"
                                        font.pixelSize: 10
                                    }
                                }

                                Item {
                                    visible: apSearchInput.text !== ""
                                    Layout.preferredWidth: 18
                                    Layout.preferredHeight: 18
                                    IconText {
                                        anchors.centerIn: parent
                                        text: "close"
                                        font.pixelSize: 12
                                        color: drawer.muted
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: apSearchInput.text = ""
                                    }
                                }
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        Repeater {
                            model: ["ALL", "APAC", "EMEA", "AMER"]
                            delegate: DeckPill {
                                required property string modelData
                                Layout.fillWidth: true
                                height: 22
                                label: modelData
                                active: focusView.regionFilter === modelData
                                onTriggered: focusView.regionFilter = modelData
                            }
                        }
                    }

                    // Airport List with live computed flight duration per location
                    ListView {
                        id: apListView
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        spacing: 4
                        model: focusView.airportList

                        delegate: Rectangle {
                            id: apRow
                            required property var modelData
                            readonly property string code: modelData.code
                            readonly property bool isCurrentEndpoint: (focusView.pickingEnd === "origin" && code === root.flightOriginCode)
                                || (focusView.pickingEnd === "dest" && code === root.flightDestCode)
                            readonly property bool isOppositeEndpoint: (focusView.pickingEnd === "origin" && code === root.flightDestCode)
                                || (focusView.pickingEnd === "dest" && code === root.flightOriginCode)
                            readonly property var previewPlan: isOppositeEndpoint
                                ? null
                                : (focusView.pickingEnd === "origin"
                                    ? FlightRoutes.computeFlightPlan(code, root.flightDestCode)
                                    : FlightRoutes.computeFlightPlan(root.flightOriginCode, code))

                            width: apListView.width
                            height: 34
                            radius: 9
                            opacity: isOppositeEndpoint ? 0.38 : 1.0
                            color: isCurrentEndpoint
                                ? drawer.accentTintBg
                                : (apMa.containsMouse && !isOppositeEndpoint ? drawer.pillHover : drawer.subtleBg)
                            border.width: 1
                            border.color: isCurrentEndpoint ? drawer.accentTintRim : drawer.cardBorder

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                spacing: 8

                                Rectangle {
                                    Layout.preferredWidth: 36
                                    Layout.preferredHeight: 20
                                    radius: 6
                                    color: isCurrentEndpoint ? drawer.accent : drawer.badgeBg
                                    Text {
                                        anchors.centerIn: parent
                                        textFormat: Text.PlainText
                                        text: apRow.code
                                        color: isCurrentEndpoint ? drawer.onAccent : drawer.ink
                                        font.family: root.mono
                                        font.pixelSize: 10
                                        font.weight: Font.Bold
                                    }
                                }

                                Column {
                                    Layout.fillWidth: true
                                    spacing: 0
                                    Text {
                                        textFormat: Text.PlainText
                                        text: apRow.modelData.city + ", " + apRow.modelData.country
                                        color: drawer.ink
                                        font.family: "Adwaita Sans"
                                        font.pixelSize: 11
                                        font.weight: Font.DemiBold
                                    }
                                    Text {
                                        textFormat: Text.PlainText
                                        text: apRow.previewPlan
                                            ? (FlightRoutes.formatDistanceKm(apRow.previewPlan.distanceKm) + " · " + apRow.previewPlan.aircraft)
                                            : "Active opposite airport"
                                        color: drawer.subMuted
                                        font.family: "Adwaita Sans"
                                        font.pixelSize: 9
                                    }
                                }

                                Text {
                                    visible: apRow.previewPlan !== null
                                    textFormat: Text.PlainText
                                    text: apRow.previewPlan ? (apRow.previewPlan.durationMin + "m") : ""
                                    color: isCurrentEndpoint ? drawer.accent : drawer.tone("#F97316")
                                    font.family: root.mono
                                    font.pixelSize: 11
                                    font.weight: Font.Bold
                                }
                            }

                            MouseArea {
                                id: apMa
                                anchors.fill: parent
                                enabled: !apRow.isOppositeEndpoint
                                hoverEnabled: enabled
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: {
                                    if (focusView.pickingEnd === "origin")
                                        root.setFlightRoute(apRow.code, root.flightDestCode)
                                    else
                                        root.setFlightRoute(root.flightOriginCode, apRow.code)
                                }
                            }
                        }
                    }
                }

                // TAB 2: COMPLETED FLIGHT LOG
                ColumnLayout {
                    visible: focusView.rightTab === "log"
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            textFormat: Text.PlainText
                            text: (Array.isArray(root.flightLog) ? root.flightLog.length : 0)
                                + " flights · " + focusView.loggedMinutes + "m total"
                            color: drawer.muted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                        }
                        Item { Layout.fillWidth: true }
                        DeckPill {
                            width: 56
                            label: "Clear"
                            enabledBtn: Array.isArray(root.flightLog) && root.flightLog.length > 0
                            onTriggered: root.clearFlightLog()
                        }
                    }

                    Item {
                        visible: !Array.isArray(root.flightLog) || root.flightLog.length === 0
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Column {
                            anchors.centerIn: parent
                            spacing: 6
                            IconText {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: "flight_land"
                                font.pixelSize: 26
                                color: drawer.subMuted
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                textFormat: Text.PlainText
                                text: "No completed flights yet"
                                color: drawer.muted
                                font.family: "Adwaita Sans"
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                textFormat: Text.PlainText
                                text: "Land a flight to log it here."
                                color: drawer.subMuted
                                font.family: "Adwaita Sans"
                                font.pixelSize: 10
                            }
                        }
                    }

                    ListView {
                        id: logListView
                        visible: Array.isArray(root.flightLog) && root.flightLog.length > 0
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        spacing: 5
                        model: root.flightLog

                        delegate: Rectangle {
                            required property var modelData
                            width: logListView.width
                            height: 38
                            radius: 9
                            color: drawer.subtleBg
                            border.width: 1
                            border.color: drawer.cardBorder

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                spacing: 8

                                IconText { text: "check_circle"; fill: 1; font.pixelSize: 14; color: focusView.landedColor }

                                Column {
                                    Layout.fillWidth: true
                                    spacing: 0
                                    Text {
                                        textFormat: Text.PlainText
                                        text: (modelData.flightCode || "FL") + " · " + modelData.originCode + " → " + modelData.destCode
                                        color: drawer.ink
                                        font.family: "Adwaita Sans"
                                        font.pixelSize: 11
                                        font.weight: Font.Bold
                                    }
                                    Text {
                                        textFormat: Text.PlainText
                                        text: (modelData.originCity || "") + " to " + (modelData.destCity || "")
                                            + " · " + root.formatClockHm(modelData.landedAtMs)
                                        color: drawer.subMuted
                                        font.family: "Adwaita Sans"
                                        font.pixelSize: 9
                                    }
                                }

                                Text {
                                    textFormat: Text.PlainText
                                    text: Math.max(1, Math.round((modelData.durationSec || 0) / 60)) + "m"
                                    color: focusView.landedColor
                                    font.family: root.mono
                                    font.pixelSize: 11
                                    font.weight: Font.Bold
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
