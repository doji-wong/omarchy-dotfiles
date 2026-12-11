import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import ".."

Item {
    id: musicView

    required property var root
    required property var drawer

    MprisSelect { id: sel }
    readonly property var player: sel.player
    readonly property bool active: sel.active
    readonly property bool playing: sel.playing
    MprisArtwork { id: artwork; player: musicView.player }

    readonly property var allPlayers: {
        var list = Mpris.players ? Mpris.players.values : []
        var out = []
        for (var i = 0; i < list.length; i++) {
            var p = list[i]
            if (p && (p.trackTitle || p.trackArtist || p.isPlaying || p.canPlay))
                out.push(p)
        }
        return out
    }

    readonly property string playerName: {
        if (!player) return ""
        var n = player.identity || player.dbusName || ""
        return n.replace(/^org\.mpris\.MediaPlayer2\./, "")
    }

    // ── Live Position & Seek ──
    property real curPos: 0
    property real curLen: 0
    property real _lastRead: -1
    Timer {
        interval: 500
        repeat: true
        running: musicView.visible && musicView.active
        triggeredOnStart: true
        onTriggered: {
            if (!musicView.player) return
            var p = musicView.player.position || 0
            musicView.curLen = musicView.player.length || 0
            if (Math.abs(p - musicView._lastRead) > 0.05) {
                musicView.curPos = p
                musicView._lastRead = p
            } else if (musicView.playing) {
                var cap = musicView.curLen > 0 ? musicView.curLen : p + 1e9
                musicView.curPos = Math.min(cap, musicView.curPos + 0.5)
            }
        }
    }
    onPlayingChanged: _lastRead = -1

    // ── 16-band PipeWire CAVA Visualizer ──
    readonly property int bands: 16
    property var levels: []
    property real phase: 0

    Component.onCompleted: {
        var init = []
        for (var i = 0; i < bands; i++) init.push(0.08)
        levels = init
    }

    Process {
        id: cavaProc
        running: musicView.visible && musicView.playing
        command: ["bash", "-c",
            "command -v cava >/dev/null 2>&1 || exit 0; " +
            "exec cava -p <(printf '%s\\n' " +
            "'[general]' 'bars = 16' 'framerate = 30' 'autosens = 1' 'sleep_timer = 0' " +
            "'[input]' 'method = pipewire' 'source = auto' " +
            "'[output]' 'method = raw' 'raw_target = /dev/stdout' " +
            "'data_format = ascii' 'ascii_max_range = 100' " +
            "'[smoothing]' 'monstercat = 0' 'waves = 0' 'noise_reduction = 20')"
        ]
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: function(line) {
                if (!musicView.playing) return
                var parts = line.split(";")
                var prev = musicView.levels
                var out = []
                for (var i = 0; i < musicView.bands; i++) {
                    var v = parseInt(parts[i])
                    v = isNaN(v) ? 0 : Math.min(1, v / 100)
                    var cur = prev[i] === undefined ? 0 : prev[i]
                    out.push(cur + (v - cur) * (v >= cur ? 0.72 : 0.24))
                }
                musicView.levels = out
            }
        }
    }

    Timer {
        interval: 45
        repeat: true
        running: musicView.visible && !musicView.playing
        onTriggered: {
            musicView.phase += 0.10
            var out = []
            for (var i = 0; i < musicView.bands; i++) {
                var target = musicView.active
                    ? 0.08
                    : (0.12 + 0.10 * (0.5 + 0.5 * Math.sin(musicView.phase - i * 0.45)))
                var cur = musicView.levels[i] === undefined ? 0.08 : musicView.levels[i]
                out.push(cur + (target - cur) * 0.22)
            }
            musicView.levels = out
        }
    }

    Rectangle {
        id: viewCard
        anchors.fill: parent
        radius: 16
        color: drawer.cardBg
        border.width: 1
        border.color: drawer.cardBorder
        clip: true

        // Ambient blurred album-art backdrop (Pitch Black)
        Item {
            anchors.fill: parent
            visible: drawer.pitchBlack && artwork.source !== ""

            Rectangle {
                id: bgMask
                anchors.fill: parent
                radius: viewCard.radius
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
                    maskSource: bgMask
                    maskThresholdMin: 0.3
                    maskSpreadAtMin: 0.3
                }

                Image {
                    anchors.fill: parent
                    source: artwork.source
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    opacity: 0.26
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        blurEnabled: true
                        blurMax: 44
                        blur: 0.9
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: Qt.rgba(0.06, 0.06, 0.08, 0.30) }
                        GradientStop { position: 0.55; color: Qt.rgba(0.06, 0.06, 0.08, 0.80) }
                        GradientStop { position: 1.0; color: Qt.rgba(0.06, 0.06, 0.08, 0.92) }
                    }
                }
            }
        }

        RowLayout {
            anchors.fill: parent
            anchors.margins: 18
            spacing: 22

            // ── Left Column: Layered Album Sleeve Stack + Player Source Pill ──
            ColumnLayout {
                Layout.preferredWidth: 166
                Layout.fillHeight: true
                spacing: 10

                Item { Layout.fillHeight: true; Layout.preferredWidth: 1 }

                Item {
                    id: artStack
                    Layout.preferredWidth: 162
                    Layout.preferredHeight: 146
                    Layout.alignment: Qt.AlignHCenter

                    // Rear sleeve 2 (furthest left peek)
                    Rectangle {
                        x: 0
                        y: 14
                        width: 132
                        height: 118
                        radius: 14
                        color: drawer.pitchBlack ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(0, 0, 0, 0.08)
                        border.width: 1
                        border.color: drawer.pitchBlack ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(0, 0, 0, 0.06)
                    }

                    // Rear sleeve 1 (mid peek)
                    Rectangle {
                        x: 8
                        y: 7
                        width: 138
                        height: 132
                        radius: 16
                        color: drawer.pitchBlack ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(0, 0, 0, 0.13)
                        border.width: 1
                        border.color: drawer.pitchBlack ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.08)
                    }

                    // Front Album Cover
                    Item {
                        x: 16
                        y: 0
                        width: 146
                        height: 146

                        Rectangle {
                            id: bigArtMask
                            anchors.fill: parent
                            radius: 18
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
                                maskSource: bigArtMask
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
                                    visible: bigArtImg.status !== Image.Ready
                                    text: "\uE405"
                                    font.pixelSize: 48
                                    color: "#FFFFFF"
                                }
                            }

                            Image {
                                id: bigArtImg
                                anchors.fill: parent
                                source: artwork.source
                                visible: status === Image.Ready
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                            }
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: 18
                            color: "transparent"
                            border.width: 1
                            border.color: Qt.rgba(1, 1, 1, drawer.pitchBlack ? 0.16 : 0.10)
                        }
                    }
                }

                Rectangle {
                    visible: musicView.playerName !== ""
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: Math.min(156, Math.round(plNameLbl.implicitWidth) + 18)
                    Layout.preferredHeight: 22
                    radius: 11
                    color: drawer.badgeBg
                    border.width: 1
                    border.color: drawer.pillRim

                    Text {
                        id: plNameLbl
                        anchors.centerIn: parent
                        width: parent.width - 12
                        horizontalAlignment: Text.AlignHCenter
                        textFormat: Text.PlainText
                        text: musicView.playerName
                        color: drawer.muted
                        font.family: "Adwaita Sans"
                        font.pixelSize: 10
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                    }
                }

                Item { Layout.fillHeight: true; Layout.preferredWidth: 1 }
            }

            // ── Right Column: Centered Track Info, Waveform, Apple Scrubber, Full Transport ──
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 10

                Item { Layout.fillHeight: true; Layout.preferredWidth: 1 }

                // Centered Track Title / Artist · Album
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        textFormat: Text.PlainText
                        text: musicView.active && musicView.player
                            ? (musicView.player.trackTitle || "Unknown Title")
                            : "No media playing"
                        color: drawer.ink
                        font.family: "Adwaita Sans"
                        font.pixelSize: 20
                        font.weight: Font.Bold
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        textFormat: Text.PlainText
                        text: {
                            if (!musicView.active || !musicView.player)
                                return "Start a media player to control playback"
                            const artist = musicView.player.trackArtist || "Unknown Artist"
                            const album = musicView.player.trackAlbum || ""
                            return album !== "" ? (artist + " · " + album) : artist
                        }
                        color: drawer.muted
                        font.family: "Adwaita Sans"
                        font.pixelSize: 12
                        elide: Text.ElideRight
                    }
                }

                // Live CAVA Spectrum Strip
                Canvas {
                    id: specCanvas
                    Layout.fillWidth: true
                    Layout.preferredHeight: 34
                    opacity: musicView.playing ? 0.95 : 0.38

                    onPaint: {
                        var ctx = getContext("2d")
                        ctx.clearRect(0, 0, width, height)
                        var lv = musicView.levels
                        if (!lv || lv.length === 0) return
                        var n = lv.length
                        var bw = 5
                        var gap = (width - n * bw) / Math.max(1, n - 1)
                        var grad = ctx.createLinearGradient(0, height, width, 0)
                        grad.addColorStop(0.0, drawer.monoDark ? "#A1A1AA" : "#2DD4BF")
                        grad.addColorStop(1.0, drawer.monoDark ? "#FFFFFF" : "#60A5FA")
                        ctx.fillStyle = grad

                        for (var i = 0; i < n; i++) {
                            var bh = Math.max(4, lv[i] * (height - 4))
                            var bx = i * (bw + gap)
                            var by = (height - bh) / 2
                            var rad = 2.5
                            ctx.beginPath()
                            ctx.moveTo(bx + rad, by)
                            ctx.lineTo(bx + bw - rad, by)
                            ctx.arcTo(bx + bw, by, bx + bw, by + rad, rad)
                            ctx.lineTo(bx + bw, by + bh - rad)
                            ctx.arcTo(bx + bw, by + bh, bx + bw - rad, by + bh, rad)
                            ctx.lineTo(bx + rad, by + bh)
                            ctx.arcTo(bx, by + bh, bx, by + bh - rad, rad)
                            ctx.lineTo(bx, by + rad)
                            ctx.arcTo(bx, by, bx + rad, by, rad)
                            ctx.closePath()
                            ctx.fill()
                        }
                    }

                    Connections {
                        target: musicView
                        function onLevelsChanged() { specCanvas.requestPaint() }
                    }
                }

                // Apple-Style Thin Scrubber with Thumb Dot + Timestamps
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    visible: musicView.active && musicView.curLen > 0

                    readonly property real frac: musicView.curLen > 0
                        ? Math.max(0, Math.min(1, musicView.curPos / musicView.curLen))
                        : 0

                    Item {
                        id: seekBox
                        Layout.fillWidth: true
                        Layout.preferredHeight: 14

                        Rectangle {
                            id: seekTrack
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            height: 3
                            radius: 1.5
                            color: drawer.pitchBlack ? Qt.rgba(1, 1, 1, 0.16) : root.panelFillIdle

                            Rectangle {
                                height: parent.height
                                radius: 1.5
                                width: parent.width * parent.parent.parent.frac
                                color: drawer.ink
                                Behavior on width { NumberAnimation { duration: 220 } }
                            }
                        }

                        Rectangle {
                            width: seekMouse.containsMouse ? 11 : 9
                            height: width
                            radius: width / 2
                            anchors.verticalCenter: parent.verticalCenter
                            x: Math.max(0, Math.min(seekTrack.width - width, seekTrack.width * parent.parent.frac - width / 2))
                            color: drawer.ink
                            Behavior on width { NumberAnimation { duration: 120 } }
                        }

                        MouseArea {
                            id: seekMouse
                            anchors.fill: parent
                            anchors.topMargin: -4
                            anchors.bottomMargin: -4
                            hoverEnabled: true
                            enabled: !!musicView.player && musicView.player.canSeek && musicView.curLen > 0
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: function(mouse) {
                                if (!musicView.player || musicView.curLen <= 0) return
                                var frac = Math.max(0, Math.min(1, mouse.x / width))
                                var target = frac * musicView.curLen
                                musicView.curPos = target
                                musicView.player.position = target
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            textFormat: Text.PlainText
                            text: drawer.fmtTime(musicView.curPos)
                            color: drawer.subMuted
                            font.family: root.mono
                            font.pixelSize: 10
                        }
                        Item { Layout.fillWidth: true; Layout.preferredHeight: 1 }
                        Text {
                            textFormat: Text.PlainText
                            text: drawer.fmtTime(musicView.curLen)
                            color: drawer.subMuted
                            font.family: root.mono
                            font.pixelSize: 10
                        }
                    }
                }

                // Centered Full Transport Bar (Shuffle | Prev | Play/Pause | Next | Repeat)
                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 14
                    visible: musicView.active

                    // Shuffle
                    Rectangle {
                        visible: !!musicView.player && musicView.player.shuffleSupported
                        Layout.preferredWidth: 32; Layout.preferredHeight: 32; radius: 16
                        color: (musicView.player && musicView.player.shuffle)
                            ? Qt.rgba(drawer.accent.r, drawer.accent.g, drawer.accent.b, 0.22)
                            : (shufBtnM.containsMouse ? drawer.pillHover : "transparent")
                        IconText {
                            anchors.centerIn: parent
                            text: "shuffle"
                            font.pixelSize: 17
                            color: (musicView.player && musicView.player.shuffle) ? drawer.accent : drawer.muted
                        }
                        MouseArea {
                            id: shufBtnM; anchors.fill: parent; hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: drawer.toggleShuffle()
                        }
                    }

                    // Previous
                    Rectangle {
                        Layout.preferredWidth: 36; Layout.preferredHeight: 36; radius: 18
                        color: prevBtnM.containsMouse ? drawer.pillHover : drawer.pillBg
                        border.width: 1; border.color: drawer.pillRim
                        opacity: (musicView.player && musicView.player.canGoPrevious) ? 1.0 : 0.35
                        IconText {
                            anchors.centerIn: parent
                            text: "\uE045"
                            font.pixelSize: 20
                            color: drawer.ink
                        }
                        MouseArea {
                            id: prevBtnM; anchors.fill: parent; hoverEnabled: true
                            enabled: !!musicView.player && musicView.player.canGoPrevious
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: if (musicView.player) musicView.player.previous()
                        }
                    }

                    // Hero Play / Pause
                    Rectangle {
                        Layout.preferredWidth: 46; Layout.preferredHeight: 46; radius: 23
                        color: drawer.ink
                        scale: ppBtnM.pressed ? 0.94 : (ppBtnM.containsMouse ? 1.04 : 1.0)
                        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

                        IconText {
                            anchors.centerIn: parent
                            text: musicView.playing ? "\uE034" : "\uE037"
                            font.pixelSize: 25
                            color: drawer.pitchBlack ? "#09090B" : root.panelPaper
                        }
                        MouseArea {
                            id: ppBtnM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: if (musicView.player) musicView.player.togglePlaying()
                        }
                    }

                    // Next
                    Rectangle {
                        Layout.preferredWidth: 36; Layout.preferredHeight: 36; radius: 18
                        color: nextBtnM.containsMouse ? drawer.pillHover : drawer.pillBg
                        border.width: 1; border.color: drawer.pillRim
                        opacity: (musicView.player && musicView.player.canGoNext) ? 1.0 : 0.35
                        IconText {
                            anchors.centerIn: parent
                            text: "\uE044"
                            font.pixelSize: 20
                            color: drawer.ink
                        }
                        MouseArea {
                            id: nextBtnM; anchors.fill: parent; hoverEnabled: true
                            enabled: !!musicView.player && musicView.player.canGoNext
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: if (musicView.player) musicView.player.next()
                        }
                    }

                    // Repeat
                    Rectangle {
                        visible: !!musicView.player && musicView.player.loopSupported
                        readonly property bool loopOn: !!musicView.player && musicView.player.loopState !== MprisLoopState.None
                        Layout.preferredWidth: 32; Layout.preferredHeight: 32; radius: 16
                        color: loopOn
                            ? Qt.rgba(drawer.accent.r, drawer.accent.g, drawer.accent.b, 0.22)
                            : (repBtnM.containsMouse ? drawer.pillHover : "transparent")
                        IconText {
                            anchors.centerIn: parent
                            text: (musicView.player && musicView.player.loopState === MprisLoopState.Track) ? "repeat_one" : "repeat"
                            font.pixelSize: 17
                            color: parent.loopOn ? drawer.accent : drawer.muted
                        }
                        MouseArea {
                            id: repBtnM; anchors.fill: parent; hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: drawer.cycleLoopState()
                        }
                    }
                }

                Item { Layout.fillHeight: true; Layout.preferredWidth: 1 }
            }
        }
    }
}
