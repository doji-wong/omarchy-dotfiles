import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."

Item {
    id: audioView

    required property var root
    required property var drawer

    AudioData { id: audio; poll: true }
    readonly property int volume: audio.volume
    readonly property bool muted: audio.muted

    property bool micMuted: false
    property real micLevel: 0
    property int dragOutputVol: -1
    readonly property int shownVolume: dragOutputVol >= 0 ? dragOutputVol : volume
    readonly property real micNoiseFloorDb: -55
    readonly property bool micMeterAvailable: micPeakLoader.status === Loader.Ready && micPeakLoader.item !== null
    readonly property real micPeakValue: micMeterAvailable ? micPeakLoader.item.peak : 0

    property var apps: []
    property var sinks: []
    property string defaultSink: ""
    property string _appsRaw: ""
    property string _sinksRaw: ""

    readonly property string outputMuteCommand:
        "(command -v omarchy-swayosd-client >/dev/null 2>&1 && omarchy-swayosd-client --output-volume mute-toggle) || " +
        "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle || " +
        "pamixer -t"

    readonly property string micMuteCommand:
        "if command -v omarchy-audio-input-mute >/dev/null 2>&1; then " +
        "omarchy-audio-input-mute; " +
        "else wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle || pamixer --default-source -t; fi"

    function shq(s) { return "'" + String(s).replace(/'/g, "'\\''") + "'" }

    function peakToMeter(peak) {
        if (!isFinite(peak) || peak <= 0) return 0
        var amplitude = peak * peak * peak
        var db = 20 * Math.log(amplitude) / Math.LN10
        if (db <= micNoiseFloorDb) return 0
        return Math.max(0, Math.min(1, (db - micNoiseFloorDb) / -micNoiseFloorDb))
    }

    function runCmd(cmd, refreshAfter) {
        actProc.running = false
        actProc.refreshAfterExit = refreshAfter === true
        actProc.command = ["bash", "-c", cmd]
        actProc.running = true
    }

    function setOutputVolume(pct) {
        var clamped = Math.max(0, Math.min(100, Math.round(pct)))
        runCmd("wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ " + clamped + "% || pactl set-sink-volume @DEFAULT_SINK@ " + clamped + "%", true)
    }

    function setDefaultSink(dev) {
        if (!dev || !dev.name) return
        var sinkName = shq(dev.name)
        var nodeId = (dev.index !== undefined && dev.index !== null) ? String(dev.index).replace(/[^0-9]/g, "") : ""
        var cmd = ""
        if (nodeId.length > 0)
            cmd += "timeout 2 wpctl set-default " + nodeId + " 2>/dev/null || true\n"
        cmd += "timeout 2 pactl set-default-sink " + sinkName + " 2>/dev/null || true\n"
        cmd += "timeout 2 pactl list short sink-inputs 2>/dev/null | awk '{ print $1 }' | while read -r input; do\n"
        cmd += "  [ -n \"$input\" ] && timeout 2 pactl move-sink-input \"$input\" " + sinkName + " 2>/dev/null || true\n"
        cmd += "done"
        defaultSink = dev.name
        runCmd(cmd, true)
    }

    function parseMicMuteState(text) {
        var match = String(text || "").trim().match(/^Mute:\s*(yes|no)$/i)
        if (!match) return -1
        return match[1].toLowerCase() === "yes" ? 1 : 0
    }

    function refreshAll() {
        audio.refresh()
        appsProc.running = false; appsProc.running = true
        sinksProc.running = false; sinksProc.running = true
        defSinkProc.running = false; defSinkProc.running = true
        micData.running = false; micData.running = true
    }

    Component.onCompleted: refreshAll()

    Loader {
        id: micPeakLoader
        active: true
        source: "../../panels/MicrophonePeakMonitor.qml"
        onLoaded: {
            item.panelOpen = Qt.binding(function() { return audioView.visible && drawer.root.notchExpanded })
            item.muted = Qt.binding(function() { return audioView.micMuted })
        }
    }

    Timer {
        interval: 45
        repeat: true
        running: audioView.visible && drawer.root.notchExpanded && audioView.micMeterAvailable
        onTriggered: {
            var sample = audioView.micMuted ? 0 : audioView.peakToMeter(audioView.micPeakValue)
            audioView.micLevel = sample >= audioView.micLevel
                ? sample : Math.max(sample, audioView.micLevel * 0.78)
        }
        onRunningChanged: if (!running) audioView.micLevel = 0
    }

    Timer {
        interval: 2000
        repeat: true
        running: audioView.visible && drawer.root.notchExpanded
        onTriggered: {
            appsProc.running = false; appsProc.running = true
            defSinkProc.running = false; defSinkProc.running = true
        }
    }

    Process {
        id: muteRunner
        command: ["bash", "-c", audioView.outputMuteCommand]
        onExited: audio.refresh()
    }
    Process {
        id: micMuteRunner
        command: ["bash", "-c", audioView.micMuteCommand]
        onExited: { micData.running = false; micData.running = true }
    }
    Process { id: audioLauncher; command: ["bash", "-c", "omarchy-launch-audio"] }
    Process {
        id: actProc
        property bool refreshAfterExit: false
        onExited: {
            if (refreshAfterExit) {
                refreshAfterExit = false
                audioView.refreshAll()
            }
        }
    }
    Process {
        id: micData
        command: ["env", "LC_ALL=C", "pactl", "get-source-mute", "@DEFAULT_SOURCE@"]
        stdout: StdioCollector { id: micDataOut }
        onExited: (code) => {
            var state = audioView.parseMicMuteState(micDataOut.text)
            if (code === 0 && state >= 0) audioView.micMuted = (state === 1)
        }
    }
    Process {
        id: appsProc
        command: ["bash", "-c", "pactl -f json list sink-inputs 2>/dev/null"]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                var raw = String(text || "[]")
                if (raw === audioView._appsRaw) return
                audioView._appsRaw = raw
                var out = []
                try {
                    var j = JSON.parse(raw)
                    for (var i = 0; i < j.length; i++) {
                        var s = j[i], p = s.properties || {}
                        var nm = p["application.name"] || p["media.name"] || p["application.process.binary"] || "App"
                        var vk = Object.keys(s.volume || {})
                        var vp = vk.length ? String(s.volume[vk[0]].value_percent) : "0%"
                        out.push({ idx: s.index, name: nm, vol: (parseInt(vp.replace("%", "")) || 0), muted: !!s.mute })
                    }
                } catch (e) {}
                audioView.apps = out
            }
        }
    }
    Process {
        id: sinksProc
        command: ["bash", "-c", "pactl -f json list sinks 2>/dev/null"]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                var raw = String(text || "[]")
                if (raw === audioView._sinksRaw) return
                audioView._sinksRaw = raw
                var out = []
                try {
                    var j = JSON.parse(raw)
                    for (var i = 0; i < j.length; i++) {
                        var d = j[i].description
                        if (!d || d === "(null)") {
                            var p = j[i].properties || {}
                            d = p["device.description"] || p["alsa.card_name"] || j[i].name
                        }
                        out.push({ index: j[i].index, name: j[i].name, desc: d })
                    }
                } catch (e) {}
                audioView.sinks = out
            }
        }
    }
    Process {
        id: defSinkProc
        command: ["bash", "-c", "pactl get-default-sink 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: { audioView.defaultSink = this.text.trim() }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 10

        // ── Top Row: Master Output Control + Microphone Input ──
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: false
            Layout.preferredHeight: 112
            Layout.minimumHeight: 112
            Layout.maximumHeight: 112
            spacing: 10

            // Master Output Card
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredWidth: 2
                Layout.fillHeight: true
                radius: 14
                color: drawer.cardBg
                border.width: 1
                border.color: drawer.cardBorder

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Rectangle {
                            Layout.preferredWidth: 32
                            Layout.preferredHeight: 32
                            radius: 9
                            color: audioView.muted
                                ? Qt.rgba(0.976, 0.451, 0.086, 0.16)
                                : Qt.rgba(0.376, 0.647, 0.980, 0.16)
                            border.width: 1
                            border.color: audioView.muted
                                ? Qt.rgba(0.976, 0.451, 0.086, 0.40)
                                : Qt.rgba(0.376, 0.647, 0.980, 0.40)

                            IconText {
                                anchors.centerIn: parent
                                text: audioView.muted ? "\uE04F" : "\uE050"
                                color: audioView.muted ? drawer.tone("#F97316", "mid") : drawer.accent
                                font.pixelSize: 16
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                textFormat: Text.PlainText
                                text: "Master Output"
                                color: drawer.ink
                                font.family: "Adwaita Sans"
                                font.pixelSize: 13
                                font.weight: Font.Bold
                            }
                            Text {
                                Layout.fillWidth: true
                                textFormat: Text.PlainText
                                text: {
                                    for (var i = 0; i < audioView.sinks.length; i++) {
                                        if (audioView.sinks[i].name === audioView.defaultSink)
                                            return audioView.sinks[i].desc
                                    }
                                    return audioView.defaultSink || "Default audio sink"
                                }
                                color: drawer.muted
                                font.family: "Adwaita Sans"
                                font.pixelSize: 10
                                elide: Text.ElideRight
                            }
                        }

                        Text {
                            textFormat: Text.PlainText
                            text: audioView.muted ? "Muted" : (audioView.shownVolume + "%")
                            color: audioView.muted ? drawer.tone("#F97316", "mid") : drawer.accent
                            font.family: root.mono
                            font.pixelSize: 15
                            font.weight: Font.Bold
                        }

                        Rectangle {
                            Layout.preferredWidth: Math.round(muteOutTxt.implicitWidth) + 16
                            Layout.preferredHeight: 24
                            radius: 12
                            color: audioView.muted
                                ? (drawer.monoDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0.976, 0.451, 0.086, 0.20))
                                : (muteOutM.containsMouse ? drawer.pillHover : drawer.pillBg)
                            border.width: 1
                            border.color: audioView.muted ? drawer.tone("#F97316", "mid") : drawer.pillRim
                            Text {
                                id: muteOutTxt
                                anchors.centerIn: parent
                                textFormat: Text.PlainText
                                text: audioView.muted ? "Unmute" : "Mute"
                                color: audioView.muted ? drawer.tone("#F97316", "mid") : drawer.ink
                                font.family: "Adwaita Sans"
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                            }
                            MouseArea {
                                id: muteOutM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: { if (!muteRunner.running) muteRunner.running = true }
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: Math.round(mixTxt.implicitWidth) + 16
                            Layout.preferredHeight: 24
                            radius: 12
                            color: mixM.containsMouse ? drawer.pillHover : drawer.pillBg
                            border.width: 1
                            border.color: drawer.pillRim
                            Text {
                                id: mixTxt
                                anchors.centerIn: parent
                                textFormat: Text.PlainText
                                text: "Mixer"
                                color: drawer.muted
                                font.family: "Adwaita Sans"
                                font.pixelSize: 10
                                font.weight: Font.Medium
                            }
                            MouseArea {
                                id: mixM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.notchPinned = false
                                    root.notchExpanded = false
                                    audioLauncher.running = false
                                    audioLauncher.running = true
                                }
                            }
                        }
                    }

                    Item { Layout.fillHeight: true; Layout.preferredWidth: 1 }

                    // Interactive Output Volume Track
                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 22

                        Rectangle {
                            id: outTrack
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            height: 10
                            radius: 5
                            color: drawer.pitchBlack ? Qt.rgba(1, 1, 1, 0.09) : root.panelFillIdle

                            Rectangle {
                                width: parent.width * (audioView.muted ? 0 : Math.max(0, Math.min(1, audioView.shownVolume / 100)))
                                height: parent.height
                                radius: 5
                                color: audioView.muted ? "#F97316" : drawer.accent
                                Behavior on width { enabled: audioView.dragOutputVol < 0; NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                            }

                            Rectangle {
                                visible: !audioView.muted
                                width: 14
                                height: 14
                                radius: 7
                                anchors.verticalCenter: parent.verticalCenter
                                x: Math.max(0, Math.min(parent.width - width, parent.width * (audioView.shownVolume / 100) - width / 2))
                                color: drawer.onAccent
                                border.width: 2
                                border.color: drawer.accent
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            function pctForX(mx) {
                                return Math.max(0, Math.min(100, Math.round(mx / outTrack.width * 100)))
                            }
                            onPressed: (m) => { audioView.dragOutputVol = pctForX(m.x) }
                            onPositionChanged: (m) => { if (pressed) audioView.dragOutputVol = pctForX(m.x) }
                            onReleased: {
                                if (audioView.dragOutputVol >= 0) {
                                    audioView.setOutputVolume(audioView.dragOutputVol)
                                    audioView.dragOutputVol = -1
                                }
                            }
                        }
                    }
                }
            }

            // Microphone Input Card
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.fillHeight: true
                radius: 14
                color: drawer.cardBg
                border.width: 1
                border.color: audioView.micMuted
                    ? Qt.rgba(0.976, 0.451, 0.086, 0.35)
                    : drawer.cardBorder

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Rectangle {
                            Layout.preferredWidth: 30
                            Layout.preferredHeight: 30
                            radius: 9
                            color: audioView.micMuted
                                ? Qt.rgba(0.976, 0.451, 0.086, 0.16)
                                : drawer.badgeBg

                            IconText {
                                anchors.centerIn: parent
                                text: audioView.micMuted ? "\uE02B" : "\uE029"
                                color: audioView.micMuted ? drawer.tone("#F97316", "mid") : drawer.liveGreen
                                font.pixelSize: 15
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                textFormat: Text.PlainText
                                text: "Microphone"
                                color: drawer.ink
                                font.family: "Adwaita Sans"
                                font.pixelSize: 12
                                font.weight: Font.Bold
                            }
                            Text {
                                textFormat: Text.PlainText
                                text: audioView.micMuted ? "Input muted" : "Input active"
                                color: audioView.micMuted ? drawer.tone("#F97316", "mid") : drawer.liveGreen
                                font.family: "Adwaita Sans"
                                font.pixelSize: 10
                            }
                        }
                    }

                    // Live Mic Peak Meter
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 6
                        radius: 3
                        color: (drawer.pitchBlack || drawer.monoDark) ? Qt.rgba(1, 1, 1, 0.09) : root.panelFillIdle

                        Rectangle {
                            width: parent.width * Math.max(0.02, Math.min(1, audioView.micLevel))
                            height: parent.height
                            radius: 3
                            color: audioView.micMuted ? drawer.tone("#F97316", "mid") : drawer.liveGreen
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 26
                        radius: 13
                        color: audioView.micMuted
                            ? (drawer.monoDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0.976, 0.451, 0.086, 0.18))
                            : (micBtnM.containsMouse ? drawer.pillHover : drawer.pillBg)
                        border.width: 1
                        border.color: audioView.micMuted ? drawer.tone("#F97316", "mid") : drawer.pillRim

                        Text {
                            anchors.centerIn: parent
                            textFormat: Text.PlainText
                            text: audioView.micMuted ? "Unmute Mic" : "Mute Mic"
                            color: audioView.micMuted ? drawer.tone("#F97316", "mid") : drawer.ink
                            font.family: "Adwaita Sans"
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                        }
                        MouseArea {
                            id: micBtnM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: { if (!micMuteRunner.running) micMuteRunner.running = true }
                        }
                    }
                }
            }
        }

        // ── Bottom Row: Output Devices + App Mixer ──
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10

            // Output Devices Card
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 15
                color: drawer.cardBg
                border.width: 1
                border.color: drawer.cardBorder
                clip: true

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 2
                        Layout.rightMargin: 2
                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: "OUTPUT DEVICES"
                            color: drawer.muted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                        }
                        Text {
                            textFormat: Text.PlainText
                            text: audioView.sinks.length + " available"
                            color: drawer.subMuted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 10
                        }
                    }

                    Flickable {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        contentWidth: width
                        contentHeight: sinksCol.implicitHeight
                        boundsBehavior: Flickable.StopAtBounds
                        clip: true

                        Column {
                            id: sinksCol
                            width: parent.width
                            spacing: 6

                            Repeater {
                                model: audioView.sinks
                                delegate: Rectangle {
                                    id: sinkTile
                                    required property var modelData
                                    readonly property bool isDef: modelData.name === audioView.defaultSink
                                    width: sinksCol.width
                                    height: 36
                                    radius: 10
                                    color: isDef
                                        ? drawer.accentTintBg
                                        : (sinkM.containsMouse ? drawer.cardHover : drawer.subtleBg)
                                    border.width: 1
                                    border.color: isDef
                                        ? drawer.accentTintRim
                                        : (sinkM.containsMouse ? drawer.hoverRim : drawer.cardBorder)

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 10
                                        spacing: 8

                                        Rectangle {
                                            width: 8; height: 8; radius: 4
                                            color: sinkTile.isDef ? drawer.accent : "transparent"
                                            border.width: sinkTile.isDef ? 0 : 1
                                            border.color: drawer.subMuted
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            textFormat: Text.PlainText
                                            text: sinkTile.modelData.desc
                                            color: sinkTile.isDef ? drawer.accent : drawer.ink
                                            font.family: "Adwaita Sans"
                                            font.pixelSize: 11
                                            font.weight: sinkTile.isDef ? Font.DemiBold : Font.Medium
                                            elide: Text.ElideRight
                                        }
                                    }

                                    MouseArea {
                                        id: sinkM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: audioView.setDefaultSink(sinkTile.modelData)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Per-App Mixer Card
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 15
                color: drawer.cardBg
                border.width: 1
                border.color: drawer.cardBorder
                clip: true

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 2
                        Layout.rightMargin: 2
                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: "APP MIXER"
                            color: drawer.muted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                        }
                        Text {
                            textFormat: Text.PlainText
                            text: audioView.apps.length === 0 ? "Idle" : (audioView.apps.length + (audioView.apps.length === 1 ? " stream" : " streams"))
                            color: drawer.subMuted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 10
                        }
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Flickable {
                            anchors.fill: parent
                            visible: audioView.apps.length > 0
                            contentWidth: width
                            contentHeight: appsCol.implicitHeight
                            boundsBehavior: Flickable.StopAtBounds
                            clip: true

                            Column {
                                id: appsCol
                                width: parent.width
                                spacing: 8

                                Repeater {
                                    model: audioView.apps
                                    delegate: Rectangle {
                                        id: appTile
                                        required property var modelData
                                        property int liveVol: modelData.vol
                                        width: appsCol.width
                                        height: 44
                                        radius: 10
                                        color: drawer.subtleBg
                                        border.width: 1
                                        border.color: drawer.cardBorder

                                        ColumnLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 10
                                            anchors.topMargin: 6
                                            anchors.bottomMargin: 6
                                            spacing: 4

                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 6

                                                IconText {
                                                    text: appTile.modelData.muted ? "\uE04F" : "\uE050"
                                                    font.pixelSize: 14
                                                    color: appTile.modelData.muted ? drawer.tone("#F97316", "mid") : drawer.accent
                                                    MouseArea {
                                                        anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor
                                                        onClicked: audioView.runCmd("pactl set-sink-input-mute " + appTile.modelData.idx + " toggle", true)
                                                    }
                                                }

                                                Text {
                                                    Layout.fillWidth: true
                                                    textFormat: Text.PlainText
                                                    text: appTile.modelData.name
                                                    color: appTile.modelData.muted ? drawer.muted : drawer.ink
                                                    font.family: "Adwaita Sans"
                                                    font.pixelSize: 11
                                                    font.weight: Font.Medium
                                                    elide: Text.ElideRight
                                                }

                                                Text {
                                                    textFormat: Text.PlainText
                                                    text: appTile.liveVol + "%"
                                                    color: drawer.muted
                                                    font.family: root.mono
                                                    font.pixelSize: 10
                                                    font.weight: Font.Bold
                                                }
                                            }

                                            Rectangle {
                                                id: appTrack
                                                Layout.fillWidth: true
                                                Layout.preferredHeight: 6
                                                radius: 3
                                                color: drawer.pitchBlack ? Qt.rgba(1, 1, 1, 0.09) : root.panelFillIdle

                                                Rectangle {
                                                    width: parent.width * Math.max(0, Math.min(1, appTile.liveVol / 100))
                                                    height: parent.height
                                                    radius: 3
                                                    color: appTile.modelData.muted ? drawer.tone("#F97316", "mid") : drawer.accent
                                                }

                                                MouseArea {
                                                    anchors.fill: parent
                                                    anchors.topMargin: -6
                                                    anchors.bottomMargin: -4
                                                    cursorShape: Qt.PointingHandCursor
                                                    function setFromX(mx) {
                                                        appTile.liveVol = Math.max(0, Math.min(100, Math.round(mx / appTrack.width * 100)))
                                                    }
                                                    onPressed: (m) => setFromX(m.x)
                                                    onPositionChanged: (m) => { if (pressed) setFromX(m.x) }
                                                    onReleased: audioView.runCmd("pactl set-sink-input-volume " + appTile.modelData.idx + " " + appTile.liveVol + "%", false)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: audioView.apps.length === 0
                            textFormat: Text.PlainText
                            text: "No active audio streams"
                            color: drawer.subMuted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 11
                        }
                    }
                }
            }
        }
    }
}
