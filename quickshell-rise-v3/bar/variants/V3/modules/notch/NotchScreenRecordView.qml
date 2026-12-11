import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."

Item {
    id: recView

    required property var root
    required property var drawer

    readonly property bool recording: root.screenRecording
    readonly property int elapsed: root.screenRecordingElapsed
    readonly property string elapsedStr: {
        var h = Math.floor(elapsed / 3600)
        var m = Math.floor((elapsed % 3600) / 60)
        var s = elapsed % 60
        function pad(n) { return n < 10 ? "0" + n : String(n) }
        return h > 0 ? (h + ":" + pad(m) + ":" + pad(s)) : (pad(m) + ":" + pad(s))
    }

    function startRecording() {
        var cmd = ["omarchy-capture-screenrecording"]
        if (root.screenRecFullscreen) cmd.push("--fullscreen")
        if (root.screenRecDesktopAudio) cmd.push("--with-desktop-audio")
        if (root.screenRecMicAudio) cmd.push("--with-microphone-audio")
        if (root.screenRecWebcam) cmd.push("--with-webcam")
        root.notchPinned = false
        root.notchExpanded = false
        Quickshell.execDetached(cmd)
    }

    function stopRecording() {
        if (stopProc.running) return
        stopProc.running = true
    }

    Process {
        id: stopProc
        command: ["bash", "-c", "omarchy-capture-screenrecording --stop-recording"]
        onExited: root.refreshRecordingStatus()
    }

    component OptionCard: Rectangle {
        id: oc
        property string title: ""
        property string subtitle: ""
        property string iconGlyph: ""
        property bool active: false
        property bool interactive: true
        signal toggled()

        Layout.fillWidth: true
        Layout.fillHeight: true
        radius: 14
        opacity: interactive ? 1.0 : 0.50
        color: active
            ? drawer.accentTintBg
            : (ocM.containsMouse && interactive ? drawer.cardHover : drawer.cardBg)
        border.width: 1
        border.color: active
            ? drawer.accentTintRim
            : (ocM.containsMouse && interactive ? drawer.hoverRim : drawer.cardBorder)

        Behavior on color { ColorAnimation { duration: 120 } }

        MouseArea {
            id: ocM
            anchors.fill: parent
            hoverEnabled: true
            enabled: oc.interactive
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: oc.toggled()
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 12
            spacing: 6

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    Layout.preferredWidth: 30
                    Layout.preferredHeight: 30
                    radius: 9
                    color: oc.active
                        ? drawer.accentTintBg
                        : drawer.badgeBg

                    IconText {
                        anchors.centerIn: parent
                        text: oc.iconGlyph
                        font.pixelSize: 15
                        color: oc.active ? drawer.accent : drawer.muted
                    }
                }

                Item { Layout.fillWidth: true; Layout.preferredHeight: 1 }

                Rectangle {
                    Layout.preferredWidth: 8; Layout.preferredHeight: 8; radius: 4
                    color: oc.active ? drawer.accent : drawer.subMuted
                    opacity: oc.active ? 1.0 : 0.45
                }
            }

            Item { Layout.fillHeight: true; Layout.preferredWidth: 1 }

            Text {
                Layout.fillWidth: true
                textFormat: Text.PlainText
                text: oc.title
                color: drawer.ink
                font.family: "Adwaita Sans"
                font.pixelSize: 13
                font.weight: Font.Bold
                elide: Text.ElideRight
            }

            Text {
                Layout.fillWidth: true
                textFormat: Text.PlainText
                text: oc.subtitle
                color: oc.active ? drawer.accent : drawer.muted
                font.family: "Adwaita Sans"
                font.pixelSize: 10
                elide: Text.ElideRight
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 10

        // ── Hero Recording Status & Primary Actions ──
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: false
            Layout.preferredHeight: 82
            Layout.minimumHeight: 82
            Layout.maximumHeight: 82
            radius: 15
            color: drawer.cardBg
            border.width: 1
            border.color: recView.recording
                ? Qt.rgba(0.937, 0.267, 0.267, 0.55)
                : drawer.cardBorder

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 12

                Rectangle {
                    Layout.preferredWidth: 44
                    Layout.preferredHeight: 44
                    radius: 12
                    color: recView.recording
                        ? Qt.rgba(0.937, 0.267, 0.267, 0.18)
                        : Qt.rgba(0.376, 0.647, 0.980, 0.15)
                    border.width: 1
                    border.color: recView.recording
                        ? Qt.rgba(0.937, 0.267, 0.267, 0.45)
                        : Qt.rgba(0.376, 0.647, 0.980, 0.38)

                    IconText {
                        anchors.centerIn: parent
                        text: recView.recording ? "\uE061" : "\uE04B"
                        font.pixelSize: 20
                        color: recView.recording ? drawer.tone("#EF4444") : drawer.tone("#60A5FA")

                        SequentialAnimation on opacity {
                            running: recView.recording
                            loops: Animation.Infinite
                            NumberAnimation { to: 0.3; duration: 600; easing.type: Easing.InOutSine }
                            NumberAnimation { to: 1.0; duration: 600; easing.type: Easing.InOutSine }
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    RowLayout {
                        spacing: 8

                        Text {
                            textFormat: Text.PlainText
                            text: recView.recording ? "Recording Active" : "Screen Recorder"
                            color: drawer.ink
                            font.family: "Adwaita Sans"
                            font.pixelSize: 15
                            font.weight: Font.Bold
                        }

                        Rectangle {
                            visible: recView.recording
                            Layout.preferredWidth: Math.round(tmTxt.implicitWidth) + 14
                            Layout.preferredHeight: 20
                            radius: 10
                            color: drawer.monoDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0.937, 0.267, 0.267, 0.18)
                            border.width: 1
                            border.color: drawer.monoDark ? Qt.rgba(1, 1, 1, 0.35) : Qt.rgba(0.937, 0.267, 0.267, 0.45)

                            Text {
                                id: tmTxt
                                anchors.centerIn: parent
                                textFormat: Text.PlainText
                                text: recView.elapsedStr
                                color: drawer.tone("#EF4444")
                                font.family: root.mono
                                font.pixelSize: 10
                                font.weight: Font.Bold
                            }
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: {
                            if (recView.recording) return "Click Stop Recording to save and process video"
                            var parts = [root.screenRecFullscreen ? "Fullscreen" : "Region"]
                            if (root.screenRecDesktopAudio) parts.push("Desktop Audio")
                            if (root.screenRecMicAudio) parts.push("Mic")
                            if (root.screenRecWebcam) parts.push("Webcam")
                            return "Ready · " + parts.join(" · ")
                        }
                        color: recView.recording ? drawer.tone("#FCA5A5", "soft") : drawer.muted
                        font.family: "Adwaita Sans"
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }
                }

                RowLayout {
                    spacing: 8

                    Rectangle {
                        Layout.preferredWidth: Math.round(vidTxt.implicitWidth) + 18
                        Layout.preferredHeight: 32
                        radius: 16
                        color: vidM.containsMouse ? drawer.pillHover : drawer.pillBg
                        border.width: 1
                        border.color: drawer.pillRim

                        Text {
                            id: vidTxt
                            anchors.centerIn: parent
                            textFormat: Text.PlainText
                            text: "Videos"
                            color: drawer.ink
                            font.family: "Adwaita Sans"
                            font.pixelSize: 11
                            font.weight: Font.Medium
                        }

                        MouseArea {
                            id: vidM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.notchPinned = false
                                root.notchExpanded = false
                                root.openMediaBrowser("videos")
                            }
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: Math.round(ctaTxt.implicitWidth) + 24
                        Layout.preferredHeight: 32
                        radius: 16
                        color: recView.recording
                            ? (drawer.monoDark
                                ? (ctaM.containsMouse ? "#D4D4D8" : "#FFFFFF")
                                : (ctaM.containsMouse ? "#DC2626" : "#EF4444"))
                            : (ctaM.containsMouse ? root.fillPrimaryHover : drawer.accent)

                        Text {
                            id: ctaTxt
                            anchors.centerIn: parent
                            textFormat: Text.PlainText
                            text: recView.recording
                                ? (stopProc.running ? "Stopping…" : "Stop Recording")
                                : "Start Recording"
                            color: recView.recording ? (drawer.monoDark ? "#09090B" : "#FFFFFF") : drawer.onAccent
                            font.family: "Adwaita Sans"
                            font.pixelSize: 11
                            font.weight: Font.Bold
                        }

                        MouseArea {
                            id: ctaM
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: !stopProc.running
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: {
                                if (recView.recording) recView.stopRecording()
                                else recView.startRecording()
                            }
                        }
                    }
                }
            }
        }

        // ── Capture Options Bento Grid (4 Cards) ──
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10

            OptionCard {
                title: root.screenRecFullscreen ? "Fullscreen" : "Region Select"
                subtitle: root.screenRecFullscreen ? "Entire display" : "Pick window or area"
                iconGlyph: root.screenRecFullscreen ? "\uE5D0" : "\uE3BE"
                active: root.screenRecFullscreen
                interactive: !recView.recording
                onToggled: root.screenRecFullscreen = !root.screenRecFullscreen
            }

            OptionCard {
                title: "Desktop Audio"
                subtitle: root.screenRecDesktopAudio ? "System sound on" : "Video only"
                iconGlyph: root.screenRecDesktopAudio ? "\uE050" : "\uE04F"
                active: root.screenRecDesktopAudio
                interactive: !recView.recording
                onToggled: root.screenRecDesktopAudio = !root.screenRecDesktopAudio
            }

            OptionCard {
                title: "Microphone"
                subtitle: root.screenRecMicAudio ? "Voice capture on" : "Mic muted"
                iconGlyph: root.screenRecMicAudio ? "\uE029" : "\uE02B"
                active: root.screenRecMicAudio
                interactive: !recView.recording
                onToggled: root.screenRecMicAudio = !root.screenRecMicAudio
            }

            OptionCard {
                title: "Webcam PiP"
                subtitle: root.screenRecWebcam ? "Camera overlay on" : "No webcam"
                iconGlyph: root.screenRecWebcam ? "\uE04B" : "\uE04C"
                active: root.screenRecWebcam
                interactive: !recView.recording
                onToggled: root.screenRecWebcam = !root.screenRecWebcam
            }
        }
    }
}
