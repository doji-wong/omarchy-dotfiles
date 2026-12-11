import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

Item {
    id: ccView

    required property var root
    required property var drawer

    property date now: new Date()
    property int monthOffset: 0
    property string newTime: "09:00"
    property string newTitle: ""
    property int colorIdx: 0
    property bool composerOpen: false

    readonly property var eventColors: drawer.monoDark
        ? ["#FFFFFF", "#D4D4D8", "#A1A1AA", "#E4E4E7", "#71717A"]
        : ["#E4F25B", "#8FB0FF", "#FF8FC3", "#FFB347", "#2FD6A0"]
    readonly property color limeAccent: drawer.tone("#E4F25B")
    readonly property string selectedDateKey: {
        void(root.notchSelectedDateKey)
        return root.effectiveSelectedDateKey()
    }
    readonly property var selectedEvents: {
        void(root.notchCalendarEventsTick)
        return root.eventsForDate(selectedDateKey)
    }

    readonly property var monthMeta: {
        var base = new Date(now.getFullYear(), now.getMonth() + monthOffset, 1)
        var year = base.getFullYear()
        var month = base.getMonth()
        var months = ["January", "February", "March", "April", "May", "June",
                      "July", "August", "September", "October", "November", "December"]
        var firstDow = (base.getDay() + 6) % 7 // Mon=0..Sun=6
        var daysInMonth = new Date(year, month + 1, 0).getDate()
        var todayKey = root.dateKeyFor(now)

        var cells = []
        for (var i = 0; i < firstDow; i++) {
            cells.push({ day: 0, dateKey: "", isToday: false })
        }
        for (var d = 1; d <= daysInMonth; d++) {
            var mStr = (month + 1) < 10 ? ("0" + (month + 1)) : String(month + 1)
            var dStr = d < 10 ? ("0" + d) : String(d)
            var key = year + "-" + mStr + "-" + dStr
            cells.push({ day: d, dateKey: key, isToday: key === todayKey })
        }
        while (cells.length < 42) {
            cells.push({ day: 0, dateKey: "", isToday: false })
        }
        return {
            title: months[month] + " " + year,
            cells: cells,
            isCurrentMonth: monthOffset === 0
        }
    }

    readonly property string selectedDayHeading: {
        var parts = selectedDateKey.split("-")
        if (parts.length !== 3) return "Selected day"
        var dt = new Date(Number(parts[0]), Number(parts[1]) - 1, Number(parts[2]))
        if (isNaN(dt.getTime())) return selectedDateKey
        var label = Qt.formatDate(dt, "ddd, MMM d")
        if (selectedDateKey === root.dateKeyFor(now)) return "Today · " + label
        return label
    }

    readonly property string tzLabel: {
        var offsetMin = -now.getTimezoneOffset()
        var sign = offsetMin >= 0 ? "+" : "−"
        var absMin = Math.abs(offsetMin)
        var oh = Math.floor(absMin / 60)
        var om = absMin % 60
        var utcStr = "UTC" + sign + oh + (om > 0 ? (":" + (om < 10 ? "0" + om : String(om))) : "")
        var zone = root.notchTimeZoneCity || Qt.formatDateTime(now, "t") || "Local"
        return (zone ? (zone + " · ") : "") + utcStr
    }

    function pad2(n) { return n < 10 ? ("0" + n) : String(n) }

    readonly property string dotClockText: {
        var h = now.getHours()
        var m = now.getMinutes()
        if (root.clock12h) {
            var h12 = h % 12
            if (h12 === 0) h12 = 12
            return pad2(h12) + ":" + pad2(m)
        }
        return pad2(h) + ":" + pad2(m)
    }
    readonly property string amPmText: now.getHours() < 12 ? "AM" : "PM"
    readonly property string fullClockText: {
        var h = now.getHours()
        var m = now.getMinutes()
        var s = now.getSeconds()
        if (root.clock12h) {
            var h12 = h % 12
            if (h12 === 0) h12 = 12
            return h12 + ":" + pad2(m) + ":" + pad2(s) + " " + amPmText
        }
        return pad2(h) + ":" + pad2(m) + ":" + pad2(s)
    }

    function jumpToToday() {
        monthOffset = 0
        root.notchSelectedDateKey = root.dateKeyFor(new Date())
    }

    function submitNewEvent() {
        if (root.addCalendarEvent(selectedDateKey, newTime, newTitle, eventColors[colorIdx])) {
            newTitle = ""
            composerOpen = false
            root.notchKeyboardInputActive = false
        }
    }

    Component.onCompleted: {
        if (!root.notchSelectedDateKey || root.notchSelectedDateKey.length !== 10)
            root.notchSelectedDateKey = root.todayDateKey()
    }
    Component.onDestruction: root.notchKeyboardInputActive = false

    Timer {
        interval: 1000
        running: root.notchExpanded && root.notchActiveModule === "clock_calendar"
        repeat: true
        triggeredOnStart: true
        onTriggered: ccView.now = new Date()
    }

    RowLayout {
        anchors.fill: parent
        spacing: 10

        // ── LEFT PANE: Bloom Clock (Graphite) ──
        Rectangle {
            Layout.preferredWidth: 224
            Layout.fillHeight: true
            radius: 16
            color: drawer.pitchBlack ? "#09090C" : drawer.cardBg
            border.width: 1
            border.color: drawer.pitchBlack ? Qt.rgba(1, 1, 1, 0.10) : drawer.cardBorder
            clip: true

            // Bloom ambient graphite rim & glow (Pitch Black)
            Rectangle {
                anchors.fill: parent
                visible: drawer.pitchBlack
                gradient: Gradient {
                    orientation: Gradient.Vertical
                    GradientStop { position: 0.0; color: Qt.rgba(0.17, 0.17, 0.21, 0.50) }
                    GradientStop { position: 0.45; color: Qt.rgba(0.03, 0.03, 0.04, 0.92) }
                    GradientStop { position: 1.0; color: Qt.rgba(0.35, 0.35, 0.45, 0.22) }
                }
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 13
                spacing: 8

                // Header row: Analog/Digital switch + 12h/24h toggle
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    Rectangle {
                        Layout.preferredWidth: modeRow.implicitWidth + 6
                        Layout.preferredHeight: 22
                        radius: 11
                        color: drawer.pitchBlack ? Qt.rgba(0, 0, 0, 0.42) : drawer.segmentTrackBg
                        border.width: 1
                        border.color: drawer.cardBorder

                        Row {
                            id: modeRow
                            anchors.centerIn: parent
                            spacing: 2

                            Repeater {
                                model: [
                                    { label: "Analog", digital: false },
                                    { label: "Dots", digital: true }
                                ]
                                delegate: Rectangle {
                                    required property var modelData
                                    readonly property bool active: root.notchClockDigital === modelData.digital
                                    width: mLbl.implicitWidth + 12
                                    height: 18
                                    radius: 9
                                    color: active ? (drawer.pitchBlack ? "#FFFFFF" : drawer.segmentThumbBg) : "transparent"

                                    Text {
                                        id: mLbl
                                        anchors.centerIn: parent
                                        textFormat: Text.PlainText
                                        text: modelData.label
                                        color: active ? (drawer.pitchBlack ? "#0B0B0D" : drawer.segmentThumbText) : drawer.muted
                                        font.family: "Adwaita Sans"
                                        font.pixelSize: 10
                                        font.weight: active ? Font.Bold : Font.Medium
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.notchClockDigital = modelData.digital
                                    }
                                }
                            }
                        }
                    }

                    Item { Layout.fillWidth: true }

                    Rectangle {
                        Layout.preferredWidth: hrFmtTxt.implicitWidth + 12
                        Layout.preferredHeight: 22
                        radius: 11
                        color: hrFmtMa.containsMouse ? drawer.pillHover : drawer.pillBg
                        border.width: 1
                        border.color: drawer.pillRim

                        Text {
                            id: hrFmtTxt
                            anchors.centerIn: parent
                            textFormat: Text.PlainText
                            text: root.clock12h ? "12H" : "24H"
                            color: drawer.ink
                            font.family: root.mono
                            font.pixelSize: 9
                            font.weight: Font.Bold
                        }

                        MouseArea {
                            id: hrFmtMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.clock12h = !root.clock12h
                        }
                    }
                }

                // Interactive Clock Face
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    BloomAnalogDial {
                        anchors.centerIn: parent
                        width: 112
                        height: 112
                        visible: !root.notchClockDigital
                        now: ccView.now
                        dialStyle: "nothing"
                        faceColor: drawer.pitchBlack
                            ? Qt.rgba(1, 1, 1, 0.08)
                            : Qt.rgba(drawer.ink.r, drawer.ink.g, drawer.ink.b, 0.09)
                        handColor: drawer.ink
                        minuteHandColor: Qt.rgba(drawer.ink.r, drawer.ink.g, drawer.ink.b, 0.50)
                        secondColor: drawer.tone("#EF4444", "mid")
                    }

                    Column {
                        anchors.centerIn: parent
                        visible: root.notchClockDigital
                        spacing: 8

                        BloomDotDigits {
                            anchors.horizontalCenter: parent.horizontalCenter
                            value: ccView.dotClockText
                            pitch: 5.4
                            dotRadiusRatio: 0.42
                            showGhost: false
                            litColor: drawer.ink
                        }

                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: 6

                            Rectangle {
                                visible: root.clock12h
                                width: ampmBadge.implicitWidth + 10
                                height: 16
                                radius: 8
                                color: drawer.pitchBlack ? Qt.rgba(0.89, 0.95, 0.36, 0.16) : drawer.badgeBg
                                Text {
                                    id: ampmBadge
                                    anchors.centerIn: parent
                                    textFormat: Text.PlainText
                                    text: ccView.amPmText
                                    color: drawer.pitchBlack ? ccView.limeAccent : drawer.accent
                                    font.family: root.mono
                                    font.pixelSize: 9
                                    font.weight: Font.Bold
                                }
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                textFormat: Text.PlainText
                                text: ":" + ccView.pad2(ccView.now.getSeconds())
                                color: drawer.muted
                                font.family: root.mono
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.notchClockDigital = !root.notchClockDigital
                    }
                }

                // Live readout + Date + Timezone footer
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        textFormat: Text.PlainText
                        text: ccView.fullClockText
                        color: drawer.ink
                        font.family: root.mono
                        font.pixelSize: 14
                        font.weight: Font.Bold
                    }

                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        textFormat: Text.PlainText
                        text: Qt.formatDate(ccView.now, "dddd, MMM d")
                        color: drawer.muted
                        font.family: "Adwaita Sans"
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        textFormat: Text.PlainText
                        text: ccView.tzLabel
                        color: drawer.subMuted
                        font.family: "Adwaita Sans"
                        font.pixelSize: 10
                        elide: Text.ElideRight
                    }
                }

                // Overview Card Display Selector (Clock | Calendar | Both)
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        textFormat: Text.PlainText
                        text: "Overview card"
                        color: drawer.subMuted
                        font.family: "Adwaita Sans"
                        font.pixelSize: 9
                        font.weight: Font.DemiBold
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 24
                        radius: 12
                        color: drawer.pitchBlack ? Qt.rgba(0, 0, 0, 0.42) : drawer.segmentTrackBg
                        border.width: 1
                        border.color: drawer.cardBorder

                        Row {
                            anchors.fill: parent
                            anchors.margins: 2
                            spacing: 2

                            Repeater {
                                model: [
                                    { id: "clock", label: "Clock" },
                                    { id: "calendar", label: "Calendar" },
                                    { id: "combined", label: "Both" }
                                ]
                                delegate: Rectangle {
                                    required property var modelData
                                    readonly property bool active: root.notchClockCardMode === modelData.id
                                    width: Math.floor((parent.width - 4) / 3)
                                    height: parent.height
                                    radius: 10
                                    color: active
                                        ? (drawer.pitchBlack ? "#FFFFFF" : drawer.segmentThumbBg)
                                        : (ovModeMa.containsMouse ? drawer.pillHover : "transparent")

                                    Text {
                                        anchors.centerIn: parent
                                        textFormat: Text.PlainText
                                        text: modelData.label
                                        color: active
                                            ? (drawer.pitchBlack ? "#0B0B0D" : drawer.segmentThumbText)
                                            : drawer.muted
                                        font.family: "Adwaita Sans"
                                        font.pixelSize: 9
                                        font.weight: active ? Font.Bold : Font.Medium
                                    }

                                    MouseArea {
                                        id: ovModeMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.notchClockCardMode = modelData.id
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // ── RIGHT PANE: Bloom Calendar + Day Agenda (Violet) ──
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 16
            color: drawer.pitchBlack ? "#06051A" : drawer.cardBg
            border.width: 1
            border.color: drawer.pitchBlack ? Qt.rgba(0.43, 0.36, 1.0, 0.36) : drawer.cardBorder
            clip: true

            // Bloom violet rim & bottom glow (Pitch Black)
            Rectangle {
                anchors.fill: parent
                visible: drawer.pitchBlack
                gradient: Gradient {
                    orientation: Gradient.Vertical
                    GradientStop { position: 0.0; color: Qt.rgba(0.23, 0.20, 0.72, 0.42) }
                    GradientStop { position: 0.45; color: Qt.rgba(0.02, 0.02, 0.10, 0.90) }
                    GradientStop { position: 1.0; color: Qt.rgba(0.43, 0.36, 1.0, 0.28) }
                }
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 13
                spacing: 8

                // Month Header + Navigation + Event Count
                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 24
                    spacing: 6

                    Text {
                        textFormat: Text.PlainText
                        text: ccView.monthMeta.title
                        color: drawer.ink
                        font.family: "Adwaita Sans"
                        font.pixelSize: 14
                        font.weight: Font.Bold
                    }

                    Rectangle {
                        Layout.preferredWidth: evCountTxt.implicitWidth + 12
                        Layout.preferredHeight: 18
                        radius: 9
                        color: ccView.selectedEvents.length > 0
                            ? (drawer.pitchBlack ? Qt.rgba(0.89, 0.95, 0.36, 0.16) : drawer.accentTintBg)
                            : drawer.badgeBg

                        Text {
                            id: evCountTxt
                            anchors.centerIn: parent
                            textFormat: Text.PlainText
                            text: ccView.selectedEvents.length > 0
                                ? (ccView.selectedEvents.length + (ccView.selectedEvents.length === 1 ? " event" : " events"))
                                : "Free"
                            color: ccView.selectedEvents.length > 0
                                ? (drawer.pitchBlack ? ccView.limeAccent : drawer.accent)
                                : drawer.muted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                        }
                    }

                    Item { Layout.fillWidth: true }

                    Rectangle {
                        visible: !ccView.monthMeta.isCurrentMonth || ccView.selectedDateKey !== root.dateKeyFor(ccView.now)
                        Layout.preferredWidth: todayBtnTxt.implicitWidth + 12
                        Layout.preferredHeight: 22
                        radius: 11
                        color: todayBtnMa.containsMouse ? drawer.pillHover : drawer.pillBg
                        border.width: 1
                        border.color: drawer.pillRim

                        Text {
                            id: todayBtnTxt
                            anchors.centerIn: parent
                            textFormat: Text.PlainText
                            text: "Today"
                            color: drawer.ink
                            font.family: "Adwaita Sans"
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                        }

                        MouseArea {
                            id: todayBtnMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: ccView.jumpToToday()
                        }
                    }

                    Rectangle {
                        width: 22
                        height: 22
                        radius: 11
                        color: prevMonMa.containsMouse ? drawer.pillHover : drawer.pillBg
                        border.width: 1
                        border.color: drawer.pillRim
                        Text {
                            anchors.centerIn: parent
                            textFormat: Text.PlainText
                            text: "‹"
                            color: drawer.ink
                            font.family: root.mono
                            font.pixelSize: 14
                        }
                        MouseArea {
                            id: prevMonMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: ccView.monthOffset--
                        }
                    }

                    Rectangle {
                        width: 22
                        height: 22
                        radius: 11
                        color: nextMonMa.containsMouse ? drawer.pillHover : drawer.pillBg
                        border.width: 1
                        border.color: drawer.pillRim
                        Text {
                            anchors.centerIn: parent
                            textFormat: Text.PlainText
                            text: "›"
                            color: drawer.ink
                            font.family: root.mono
                            font.pixelSize: 14
                        }
                        MouseArea {
                            id: nextMonMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: ccView.monthOffset++
                        }
                    }
                }

                // Weekday Column Headers
                Row {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 14
                    Repeater {
                        model: ["M", "T", "W", "T", "F", "S", "S"]
                        delegate: Item {
                            required property string modelData
                            required property int index
                            width: parent.width / 7
                            height: 14
                            Text {
                                anchors.centerIn: parent
                                textFormat: Text.PlainText
                                text: modelData
                                color: index >= 5 ? (drawer.pitchBlack ? "#A59BFF" : drawer.accent) : drawer.subMuted
                                font.family: "Adwaita Sans"
                                font.pixelSize: 9
                                font.weight: Font.Bold
                            }
                        }
                    }
                }

                // 6-row Month Grid
                Grid {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 146
                    columns: 7
                    rowSpacing: 2
                    columnSpacing: 0

                    Repeater {
                        model: ccView.monthMeta.cells
                        delegate: Item {
                            required property var modelData
                            readonly property bool valid: modelData.day > 0
                            readonly property bool isSelected: valid && modelData.dateKey === ccView.selectedDateKey
                            readonly property bool hasEvents: {
                                void(root.notchCalendarEventsTick)
                                return valid && root.eventsForDate(modelData.dateKey).length > 0
                            }

                            width: parent.width / 7
                            height: 23

                            Rectangle {
                                anchors.centerIn: parent
                                width: 24
                                height: 22
                                radius: 11
                                visible: valid
                                color: isSelected
                                    ? (drawer.pitchBlack ? "#FFFFFF" : drawer.accent)
                                    : (dayMa.containsMouse ? drawer.pillHover : "transparent")
                                border.width: (!isSelected && modelData.isToday) ? 1 : 0
                                border.color: drawer.pitchBlack ? ccView.limeAccent : drawer.accent

                                Text {
                                    anchors.centerIn: parent
                                    anchors.verticalCenterOffset: hasEvents ? -1 : 0
                                    textFormat: Text.PlainText
                                    text: valid ? String(modelData.day) : ""
                                    color: isSelected
                                        ? (drawer.pitchBlack ? "#0B0B0D" : drawer.onAccent)
                                        : (modelData.isToday
                                            ? (drawer.pitchBlack ? ccView.limeAccent : drawer.accent)
                                            : drawer.ink)
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 10
                                    font.weight: (isSelected || modelData.isToday) ? Font.Bold : Font.Medium
                                }

                                Rectangle {
                                    visible: hasEvents
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.bottom: parent.bottom
                                    anchors.bottomMargin: 2
                                    width: 3
                                    height: 3
                                    radius: 1.5
                                    color: isSelected
                                        ? (drawer.pitchBlack ? "#0B0B0D" : drawer.onAccent)
                                        : ccView.limeAccent
                                }
                            }

                            MouseArea {
                                id: dayMa
                                anchors.fill: parent
                                enabled: valid
                                hoverEnabled: valid
                                cursorShape: valid ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: root.notchSelectedDateKey = modelData.dateKey
                            }
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: drawer.cardBorder
                }

                // Selected Day Agenda Header + "+ Add" toggle
                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 22
                    spacing: 6

                    Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: ccView.selectedDayHeading
                        color: drawer.ink
                        font.family: "Adwaita Sans"
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        elide: Text.ElideRight
                    }

                    Rectangle {
                        Layout.preferredWidth: addToggleRow.implicitWidth + 12
                        Layout.preferredHeight: 20
                        radius: 10
                        color: ccView.composerOpen
                            ? drawer.accentTintBg
                            : (addToggleMa.containsMouse ? drawer.pillHover : drawer.pillBg)
                        border.width: 1
                        border.color: ccView.composerOpen ? drawer.accentTintRim : drawer.pillRim

                        Row {
                            id: addToggleRow
                            anchors.centerIn: parent
                            spacing: 3
                            IconText {
                                anchors.verticalCenter: parent.verticalCenter
                                text: ccView.composerOpen ? "close" : "add"
                                font.pixelSize: 11
                                color: ccView.composerOpen ? drawer.accent : drawer.ink
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                textFormat: Text.PlainText
                                text: ccView.composerOpen ? "Cancel" : "Event"
                                color: ccView.composerOpen ? drawer.accent : drawer.ink
                                font.family: "Adwaita Sans"
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                            }
                        }

                        MouseArea {
                            id: addToggleMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                ccView.composerOpen = !ccView.composerOpen
                                if (ccView.composerOpen) {
                                    titleInput.forceActiveFocus()
                                } else {
                                    root.notchKeyboardInputActive = false
                                }
                            }
                        }
                    }
                }

                // Inline Quick Event Composer
                RowLayout {
                    visible: ccView.composerOpen
                    Layout.fillWidth: true
                    Layout.preferredHeight: 26
                    spacing: 6

                    Rectangle {
                        width: 18
                        height: 18
                        radius: 9
                        color: ccView.eventColors[ccView.colorIdx]
                        border.width: 1
                        border.color: Qt.rgba(1, 1, 1, 0.35)
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: ccView.colorIdx = (ccView.colorIdx + 1) % ccView.eventColors.length
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: 52
                        Layout.fillHeight: true
                        radius: 8
                        color: drawer.subtleBg
                        border.width: 1
                        border.color: timeInput.activeFocus ? drawer.accent : drawer.cardBorder

                        TextInput {
                            id: timeInput
                            anchors.fill: parent
                            anchors.leftMargin: 6
                            anchors.rightMargin: 6
                            verticalAlignment: TextInput.AlignVCenter
                            horizontalAlignment: TextInput.AlignHCenter
                            text: ccView.newTime
                            color: drawer.ink
                            font.family: root.mono
                            font.pixelSize: 10
                            maximumLength: 5
                            onTextChanged: ccView.newTime = text
                            onActiveFocusChanged: root.notchKeyboardInputActive = activeFocus || titleInput.activeFocus
                            onAccepted: titleInput.forceActiveFocus()
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 8
                        color: drawer.subtleBg
                        border.width: 1
                        border.color: titleInput.activeFocus ? drawer.accent : drawer.cardBorder

                        Text {
                            visible: titleInput.text.length === 0
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            verticalAlignment: Text.AlignVCenter
                            textFormat: Text.PlainText
                            text: "Event title…"
                            color: drawer.subMuted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 10
                        }

                        TextInput {
                            id: titleInput
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            verticalAlignment: TextInput.AlignVCenter
                            text: ccView.newTitle
                            color: drawer.ink
                            font.family: "Adwaita Sans"
                            font.pixelSize: 10
                            clip: true
                            onTextChanged: ccView.newTitle = text
                            onActiveFocusChanged: root.notchKeyboardInputActive = activeFocus || timeInput.activeFocus
                            onAccepted: ccView.submitNewEvent()
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: 42
                        Layout.fillHeight: true
                        radius: 8
                        color: ccView.newTitle.trim().length > 0 ? drawer.accent : drawer.pillBg
                        opacity: ccView.newTitle.trim().length > 0 ? 1.0 : 0.45

                        Text {
                            anchors.centerIn: parent
                            textFormat: Text.PlainText
                            text: "Add"
                            color: ccView.newTitle.trim().length > 0 ? drawer.onAccent : drawer.muted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 10
                            font.weight: Font.Bold
                        }

                        MouseArea {
                            anchors.fill: parent
                            enabled: ccView.newTitle.trim().length > 0
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: ccView.submitNewEvent()
                        }
                    }
                }

                // Day Agenda List
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    Text {
                        visible: ccView.selectedEvents.length === 0
                        anchors.verticalCenter: parent.verticalCenter
                        textFormat: Text.PlainText
                        text: "Free day. Nothing scheduled."
                        color: drawer.muted
                        font.family: "Adwaita Sans"
                        font.pixelSize: 11
                    }

                    ListView {
                        anchors.fill: parent
                        visible: ccView.selectedEvents.length > 0
                        clip: true
                        spacing: 4
                        model: ccView.selectedEvents
                        delegate: Rectangle {
                            required property var modelData
                            width: ListView.view.width
                            height: 24
                            radius: 7
                            color: drawer.subtleBg

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 6
                                anchors.rightMargin: 6
                                spacing: 7

                                Rectangle {
                                    width: 3
                                    height: 14
                                    radius: 1.5
                                    color: modelData.color || ccView.limeAccent
                                    opacity: modelData.done ? 0.45 : 1.0
                                }

                                Text {
                                    textFormat: Text.PlainText
                                    text: modelData.time || "09:00"
                                    color: drawer.muted
                                    font.family: root.mono
                                    font.pixelSize: 10
                                    font.weight: Font.Medium
                                    opacity: modelData.done ? 0.55 : 1.0
                                }

                                Text {
                                    Layout.fillWidth: true
                                    textFormat: Text.PlainText
                                    text: modelData.title || ""
                                    color: modelData.done ? drawer.subMuted : drawer.ink
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 11
                                    font.strikeout: !!modelData.done
                                    elide: Text.ElideRight
                                }

                                IconText {
                                    text: modelData.done ? "check_circle" : "radio_button_unchecked"
                                    font.pixelSize: 13
                                    color: modelData.done ? ccView.limeAccent : drawer.subMuted
                                    MouseArea {
                                        anchors.fill: parent
                                        anchors.margins: -3
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.toggleCalendarEventDone(ccView.selectedDateKey, modelData.id)
                                    }
                                }

                                IconText {
                                    text: "close"
                                    font.pixelSize: 12
                                    color: delMa.containsMouse ? drawer.tone("#EF4444") : drawer.subMuted
                                    MouseArea {
                                        id: delMa
                                        anchors.fill: parent
                                        anchors.margins: -3
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.removeCalendarEvent(ccView.selectedDateKey, modelData.id)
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
