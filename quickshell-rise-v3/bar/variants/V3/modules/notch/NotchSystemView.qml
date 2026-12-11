import QtQuick
import QtQuick.Layouts
import ".."

Item {
    id: sysView

    required property var root
    required property var drawer

    readonly property string subTab: root.notchSystemSubTab

    function thermalStatus(val, maxV, critV) {
        if (critV > 0 && val >= critV * 0.9) return "HOT"
        if (maxV > 0 && val >= maxV * 0.8) return "WARM"
        return (maxV > 0 || critV > 0) ? "NORMAL" : "LIVE"
    }
    function thermalColor(val, maxV, critV) {
        var st = thermalStatus(val, maxV, critV)
        if (st === "HOT") return drawer.tone("#EF4444")
        if (st === "WARM") return drawer.tone("#F59E0B", "soft")
        return drawer.liveGreen
    }
    function gib(mib) {
        return (Math.max(0, mib) / 1024).toFixed(1) + " GiB"
    }
    function bytesToGiB(b) {
        if (b < 0 || !isFinite(b)) return "—"
        if (b >= 1099511627776) return (b / 1099511627776).toFixed(2) + " TiB"
        return (b / 1073741824).toFixed(1) + " GiB"
    }

    // ── Dark Bento Surface with Optional Ambient Semantic Glow ──
    component BentoSurface: Rectangle {
        id: bs
        property color glowColor: "transparent"
        property real glowAlpha: drawer.pitchBlack ? 0.14 : 0.06
        default property alias content: bsInner.data

        radius: 15
        color: drawer.cardBg
        border.width: 1
        border.color: drawer.cardBorder
        clip: true

        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            visible: bs.glowColor.a > 0
            gradient: Gradient {
                orientation: Gradient.Vertical
                GradientStop {
                    position: 0.0
                    color: Qt.rgba(bs.glowColor.r, bs.glowColor.g, bs.glowColor.b, bs.glowAlpha)
                }
                GradientStop { position: 0.65; color: "transparent" }
            }
        }

        Item {
            id: bsInner
            anchors.fill: parent
        }
    }

    // ── 270° Speedometer / Capacity Dial Gauge (Ref 1 & 2) ──
    component DialGauge: Item {
        id: g
        property real fraction: 0
        property string valueText: "0%"
        property string subLabel: ""
        property color arcColor: "#FFFFFF"
        property int ringSize: 118

        implicitWidth: ringSize
        implicitHeight: ringSize
        onFractionChanged: canvas.requestPaint()
        onArcColorChanged: canvas.requestPaint()

        Canvas {
            id: canvas
            anchors.fill: parent
            antialiasing: true
            Component.onCompleted: requestPaint()
            onPaint: {
                var ctx = getContext("2d")
                ctx.reset()
                var cx = width / 2
                var cy = height / 2
                var outerR = Math.min(cx, cy) - 3
                var r = outerR - 9
                var start = Math.PI * 0.75
                var sweep = Math.PI * 1.5
                var f = Math.max(0, Math.min(1, g.fraction))

                // Subtle outer radial ticks (Ref 1 dial motif)
                var tickCount = 17
                for (var t = 0; t < tickCount; t++) {
                    var tf = t / (tickCount - 1)
                    var ang = start + sweep * tf
                    var innerTick = outerR - 3
                    var outerTick = outerR
                    ctx.lineWidth = (t % 4 === 0) ? 1.5 : 1.0
                    ctx.strokeStyle = tf <= f
                        ? Qt.rgba(g.arcColor.r, g.arcColor.g, g.arcColor.b, 0.75)
                        : (drawer.pitchBlack ? "rgba(255,255,255,0.16)" : "rgba(128,128,128,0.28)")
                    ctx.beginPath()
                    ctx.moveTo(cx + innerTick * Math.cos(ang), cy + innerTick * Math.sin(ang))
                    ctx.lineTo(cx + outerTick * Math.cos(ang), cy + outerTick * Math.sin(ang))
                    ctx.stroke()
                }

                // Track arc
                ctx.lineWidth = 8
                ctx.lineCap = "round"
                ctx.strokeStyle = drawer.pitchBlack ? "rgba(255,255,255,0.10)" : "rgba(128,128,128,0.18)"
                ctx.beginPath()
                ctx.arc(cx, cy, r, start, start + sweep, false)
                ctx.stroke()

                // Active arc + glowing tip dot
                if (f > 0.005) {
                    var endA = start + sweep * f
                    ctx.strokeStyle = g.arcColor
                    ctx.beginPath()
                    ctx.arc(cx, cy, r, start, endA, false)
                    ctx.stroke()

                    var dx = cx + r * Math.cos(endA)
                    var dy = cy + r * Math.sin(endA)
                    ctx.fillStyle = "#FFFFFF"
                    ctx.beginPath()
                    ctx.arc(dx, dy, 2.6, 0, Math.PI * 2, false)
                    ctx.fill()
                }
            }
        }

        Column {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: 2
            spacing: 2

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                textFormat: Text.PlainText
                text: g.valueText
                color: drawer.ink
                font.family: "Adwaita Sans"
                font.pixelSize: 24
                font.weight: Font.Bold
            }

            Rectangle {
                visible: g.subLabel !== ""
                anchors.horizontalCenter: parent.horizontalCenter
                width: subLblTxt.implicitWidth + 12
                height: 17
                radius: 8.5
                color: drawer.badgeBg
                border.width: 1
                border.color: drawer.cardBorder

                Text {
                    id: subLblTxt
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: g.subLabel
                    color: drawer.muted
                    font.family: root.mono
                    font.pixelSize: 9
                    font.weight: Font.DemiBold
                }
            }
        }
    }

    // ── Segmented Tick Equalizer Meter (Ref 1 & 2 Bottom-Right Motif) ──
    component TickEqualizer: ColumnLayout {
        id: eq
        property real fraction: 0
        property int tickCount: 28
        property color lowColor: drawer.tone("#22C55E")
        property color midColor: drawer.tone("#F59E0B", "soft")
        property color highColor: drawer.tone("#F97316")
        property int barHeight: 24

        spacing: 4
        readonly property int litTicks: Math.round(Math.max(0, Math.min(1, fraction)) * tickCount)

        RowLayout {
            Layout.fillWidth: true
            Text {
                textFormat: Text.PlainText
                text: "0"
                color: drawer.subMuted
                font.family: root.mono
                font.pixelSize: 9
            }
            Item { Layout.fillWidth: true; Layout.preferredHeight: 1 }
            Text {
                textFormat: Text.PlainText
                text: "50"
                color: drawer.subMuted
                font.family: root.mono
                font.pixelSize: 9
            }
            Item { Layout.fillWidth: true; Layout.preferredHeight: 1 }
            Text {
                textFormat: Text.PlainText
                text: "100"
                color: drawer.subMuted
                font.family: root.mono
                font.pixelSize: 9
            }
        }

        Row {
            id: eqRow
            Layout.fillWidth: true
            Layout.preferredHeight: eq.barHeight
            spacing: 4

            Repeater {
                model: eq.tickCount
                delegate: Rectangle {
                    required property int index
                    readonly property bool lit: index < eq.litTicks
                    readonly property real pos: eq.tickCount > 1 ? index / (eq.tickCount - 1) : 0
                    width: Math.max(3, Math.floor((eqRow.width - (eq.tickCount - 1) * eqRow.spacing) / eq.tickCount))
                    height: eqRow.height
                    radius: Math.min(2.5, width / 2)
                    color: lit
                        ? (pos >= 0.80 ? eq.highColor : (pos >= 0.52 ? eq.midColor : eq.lowColor))
                        : ((drawer.pitchBlack || drawer.monoDark) ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(0, 0, 0, 0.12))

                    Behavior on color { ColorAnimation { duration: 160 } }
                }
            }
        }
    }

    // ── Chunky Capsule Slider Meter (Ref 1 & 2 Charging Motif) ──
    component CapsuleSliderMeter: ColumnLayout {
        id: csm
        property real fraction: 0
        property color fillColor: "#38BDF8"

        spacing: 5
        readonly property real clamped: Math.max(0, Math.min(1, fraction))

        RowLayout {
            Layout.fillWidth: true
            Text { textFormat: Text.PlainText; text: "0"; color: drawer.subMuted; font.family: root.mono; font.pixelSize: 9 }
            Item { Layout.fillWidth: true; Layout.preferredHeight: 1 }
            Text { textFormat: Text.PlainText; text: "50"; color: drawer.subMuted; font.family: root.mono; font.pixelSize: 9 }
            Item { Layout.fillWidth: true; Layout.preferredHeight: 1 }
            Text { textFormat: Text.PlainText; text: "100"; color: drawer.subMuted; font.family: root.mono; font.pixelSize: 9 }
        }

        Rectangle {
            id: csmTrack
            Layout.fillWidth: true
            Layout.preferredHeight: 28
            radius: 9
            color: drawer.pitchBlack ? Qt.rgba(1, 1, 1, 0.06) : root.panelFillIdle
            border.width: 1
            border.color: drawer.cardBorder
            clip: true

            Rectangle {
                visible: csm.clamped > 0.01
                x: 3
                y: 3
                height: parent.height - 6
                width: Math.max(14, (parent.width - 6) * csm.clamped)
                radius: 6
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: Qt.rgba(csm.fillColor.r, csm.fillColor.g, csm.fillColor.b, 0.55) }
                    GradientStop { position: 1.0; color: csm.fillColor }
                }
                Behavior on width { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

                Rectangle {
                    anchors.right: parent.right
                    anchors.rightMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    width: 2.5
                    height: Math.max(8, parent.height - 8)
                    radius: 1.25
                    color: "#FFFFFF"
                    opacity: 0.85
                }
            }
        }
    }

    component MetricTile: Rectangle {
        id: mt
        property string label: ""
        property string value: ""
        property string hint: ""
        property color accentColor: drawer.ink
        property color dotColor: "transparent"

        Layout.fillWidth: true
        Layout.fillHeight: true
        radius: 13
        color: drawer.cardBg
        border.width: 1
        border.color: drawer.cardBorder
        clip: true

        ColumnLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            anchors.topMargin: 10
            anchors.bottomMargin: 10
            spacing: 2

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                Rectangle {
                    visible: mt.dotColor.a > 0
                    Layout.preferredWidth: 7
                    Layout.preferredHeight: 7
                    radius: 3.5
                    color: mt.dotColor
                }
                Text {
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                    text: mt.label
                    color: drawer.muted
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
                text: mt.value !== "" ? mt.value : "—"
                color: mt.accentColor
                font.family: "Adwaita Sans"
                font.pixelSize: 16
                font.weight: Font.Bold
                elide: Text.ElideRight
            }
            Text {
                Layout.fillWidth: true
                visible: mt.hint !== ""
                textFormat: Text.PlainText
                text: mt.hint
                color: drawer.subMuted
                font.family: root.mono
                font.pixelSize: 10
                elide: Text.ElideRight
            }
        }
    }

    component SensorBar: Rectangle {
        id: sb
        property string label: ""
        property int value: 0
        property int maxVal: 0
        property int critVal: 0
        readonly property int scaleMax: critVal > 0 ? critVal : (maxVal > 0 ? maxVal : 100)
        readonly property real frac: Math.max(0, Math.min(1, value / scaleMax))
        readonly property color barCol: sysView.thermalColor(value, maxVal, critVal)
        readonly property int totalBlocks: 16
        readonly property int litBlocks: Math.round(frac * totalBlocks)

        visible: value > 0
        width: parent ? parent.width : 0
        height: 48
        radius: 12
        color: drawer.cardBg
        border.width: 1
        border.color: drawer.cardBorder

        ColumnLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            anchors.topMargin: 8
            anchors.bottomMargin: 8
            spacing: 6

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Text {
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                    text: sb.label
                    color: drawer.ink
                    font.family: "Adwaita Sans"
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                }
                Text {
                    visible: sb.maxVal > 0 || sb.critVal > 0
                    textFormat: Text.PlainText
                    text: (sb.maxVal > 0 ? ("Max " + sb.maxVal + "°") : "")
                        + (sb.maxVal > 0 && sb.critVal > 0 ? " · " : "")
                        + (sb.critVal > 0 ? ("Crit " + sb.critVal + "°") : "")
                    color: drawer.subMuted
                    font.family: root.mono
                    font.pixelSize: 9
                }
                Rectangle {
                    width: sbBadge.implicitWidth + 12
                    height: 18
                    radius: 9
                    color: Qt.rgba(sb.barCol.r, sb.barCol.g, sb.barCol.b, 0.16)
                    Text {
                        id: sbBadge
                        anchors.centerIn: parent
                        textFormat: Text.PlainText
                        text: sb.value + "°C · " + sysView.thermalStatus(sb.value, sb.maxVal, sb.critVal)
                        color: sb.barCol
                        font.family: root.mono
                        font.pixelSize: 9
                        font.weight: Font.Bold
                    }
                }
            }

            Row {
                id: sbSegRow
                Layout.fillWidth: true
                Layout.preferredHeight: 8
                spacing: 3

                Repeater {
                    model: sb.totalBlocks
                    delegate: Rectangle {
                        required property int index
                        readonly property bool lit: index < sb.litBlocks
                        width: Math.max(4, Math.floor((sbSegRow.width - (sb.totalBlocks - 1) * sbSegRow.spacing) / sb.totalBlocks))
                        height: sbSegRow.height
                        radius: 2.5
                        color: lit
                            ? sb.barCol
                            : (drawer.pitchBlack ? Qt.rgba(1, 1, 1, 0.09) : root.panelFillIdle)
                        Behavior on color { ColorAnimation { duration: 180 } }
                    }
                }
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 10

        // ── Sub-Tab Switcher (CPU | GPU | RAM | Thermals | Storage) ──
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 32
            spacing: 8

            Rectangle {
                Layout.preferredWidth: Math.round(subSegRow.implicitWidth) + 10
                Layout.preferredHeight: 30
                radius: 15
                color: drawer.segmentTrackBg
                border.width: 1
                border.color: drawer.cardBorder

                Row {
                    id: subSegRow
                    anchors.centerIn: parent
                    spacing: 3

                    Repeater {
                        model: [
                            { id: "cpu", label: "CPU", val: root.systemCpuPercent + "%" },
                            { id: "gpu", label: "GPU", val: root.gpuAvailable ? (root.gpuPercent + "%") : "--" },
                            { id: "memory", label: "RAM", val: root.systemMemPercent + "%" },
                            { id: "thermals", label: "Thermals", val: root.barTemperatureAvailable ? (root.barTemperatureC + "°C") : "--" },
                            { id: "storage", label: "Storage", val: root.storageAvailable ? (root.storagePercent + "%") : "--" }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool active: sysView.subTab === modelData.id
                            height: 24
                            width: Math.round(stRow.implicitWidth) + 16
                            radius: 12
                            color: active
                                ? drawer.segmentThumbBg
                                : (stMouse.containsMouse ? Qt.rgba(drawer.ink.r, drawer.ink.g, drawer.ink.b, 0.08) : "transparent")
                            border.width: active ? 1 : 0
                            border.color: active ? Qt.rgba(1, 1, 1, drawer.pitchBlack ? 0.14 : 0.0) : "transparent"

                            Row {
                                id: stRow
                                anchors.centerIn: parent
                                spacing: 5
                                Text {
                                    textFormat: Text.PlainText
                                    text: modelData.label
                                    color: active ? drawer.segmentThumbText : drawer.muted
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 11
                                    font.weight: active ? Font.DemiBold : Font.Medium
                                }
                                Text {
                                    textFormat: Text.PlainText
                                    text: modelData.val
                                    color: active ? drawer.segmentThumbText : drawer.subMuted
                                    opacity: active ? 0.85 : 1.0
                                    font.family: root.mono
                                    font.pixelSize: 10
                                    font.weight: Font.Bold
                                }
                            }
                            MouseArea {
                                id: stMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.notchSystemSubTab = modelData.id
                            }
                        }
                    }
                }
            }

            Item { Layout.fillWidth: true; Layout.preferredHeight: 1 }

            Text {
                visible: sysView.subTab === "cpu" && root.cpuCoreCount > 0
                textFormat: Text.PlainText
                text: root.cpuCoreCount + "C · " + root.cpuThreadCount + "T"
                    + (root.kernelRelease !== "" ? (" · " + root.kernelRelease.split("-")[0]) : "")
                color: drawer.subMuted
                font.family: root.mono
                font.pixelSize: 10
            }
            Text {
                visible: sysView.subTab === "gpu" && root.gpuName !== ""
                textFormat: Text.PlainText
                text: root.gpuName
                color: drawer.subMuted
                font.family: root.mono
                font.pixelSize: 10
                elide: Text.ElideRight
                Layout.maximumWidth: 230
            }
            Text {
                visible: sysView.subTab === "memory" && root.systemMemTotalMiB > 0
                textFormat: Text.PlainText
                text: sysView.gib(root.systemMemTotalMiB)
                    + (root.memoryType !== "" ? (" " + root.memoryType) : "")
                    + (root.memorySpeedMTs > 0 ? (" " + root.memorySpeedMTs) : "")
                color: drawer.subMuted
                font.family: root.mono
                font.pixelSize: 10
            }
            Text {
                visible: sysView.subTab === "storage" && root.storageInventoryAvailable
                textFormat: Text.PlainText
                text: root.storageDrives.length + (root.storageDrives.length === 1 ? " Drive" : " Drives")
                color: drawer.subMuted
                font.family: root.mono
                font.pixelSize: 10
            }
        }

        // ── 1. CPU VIEW ──
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10
            visible: sysView.subTab === "cpu"

            BentoSurface {
                Layout.preferredWidth: 196
                Layout.fillHeight: true
                glowColor: root.systemCpuPercent >= 80 ? drawer.tone("#F97316") : drawer.liveGreen

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 8

                    DialGauge {
                        Layout.alignment: Qt.AlignHCenter
                        fraction: root.systemCpuPercent / 100
                        valueText: root.systemCpuPercent + "%"
                        subLabel: root.cpuClockMHz > 0
                            ? ((root.cpuClockMHz / 1000).toFixed(2) + " GHz")
                            : "CPU LOAD"
                        arcColor: root.systemCpuPercent >= 85 ? drawer.tone("#F97316") : "#FFFFFF"
                    }

                    Item { Layout.fillHeight: true; Layout.preferredWidth: 1 }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        Repeater {
                            model: [
                                { lbl: "User", val: root.systemCpuUserPercent + "%" },
                                { lbl: "Sys", val: root.systemCpuSystemPercent + "%" },
                                { lbl: "I/O", val: root.systemCpuIoWaitPercent + "%" }
                            ]
                            delegate: Rectangle {
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.preferredHeight: 38
                                radius: 9
                                color: drawer.badgeBg
                                Column {
                                    anchors.centerIn: parent
                                    spacing: 1
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        textFormat: Text.PlainText
                                        text: modelData.val
                                        color: drawer.ink
                                        font.family: root.mono
                                        font.pixelSize: 11
                                        font.weight: Font.Bold
                                    }
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        textFormat: Text.PlainText
                                        text: modelData.lbl
                                        color: drawer.subMuted
                                        font.family: "Adwaita Sans"
                                        font.pixelSize: 9
                                    }
                                }
                            }
                        }
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 10

                // Right Top: Segmented Tick Equalizer Card (Ref 1 & 2 bottom-right)
                BentoSurface {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 114
                    glowColor: root.systemCpuPercent >= 80 ? drawer.tone("#F97316") : drawer.liveGreen
                    glowAlpha: drawer.pitchBlack ? 0.11 : 0.04

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                Layout.fillWidth: true
                                textFormat: Text.PlainText
                                text: root.cpuModelName !== "" ? root.cpuModelName : "CPU UTILIZATION"
                                color: drawer.ink
                                font.family: "Adwaita Sans"
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }

                            Rectangle {
                                width: loadChip.implicitWidth + 12
                                height: 19
                                radius: 9.5
                                color: drawer.badgeBg
                                Text {
                                    id: loadChip
                                    anchors.centerIn: parent
                                    textFormat: Text.PlainText
                                    text: "Load " + root.systemLoad1.toFixed(2)
                                    color: drawer.muted
                                    font.family: root.mono
                                    font.pixelSize: 9
                                    font.weight: Font.DemiBold
                                }
                            }

                            Rectangle {
                                visible: root.cpuMaxClockMHz > 0
                                width: boostChip.implicitWidth + 12
                                height: 19
                                radius: 9.5
                                color: drawer.badgeBg
                                Text {
                                    id: boostChip
                                    anchors.centerIn: parent
                                    textFormat: Text.PlainText
                                    text: "Max " + (root.cpuMaxClockMHz / 1000).toFixed(1) + "G"
                                    color: drawer.liveGreen
                                    font.family: root.mono
                                    font.pixelSize: 9
                                    font.weight: Font.Bold
                                }
                            }
                        }

                        TickEqualizer {
                            Layout.fillWidth: true
                            fraction: root.systemCpuPercent / 100
                            tickCount: 28
                            barHeight: 26
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                Layout.fillWidth: true
                                textFormat: Text.PlainText
                                text: "Governor: " + ((root.cpuEnergyPreference !== "" ? root.cpuEnergyPreference : root.cpuScalingGovernor).replace(/_/g, " ") || "—")
                                color: drawer.subMuted
                                font.family: root.mono
                                font.pixelSize: 9
                                elide: Text.ElideRight
                            }
                            Text {
                                visible: root.cpuThrottleCount > 0
                                textFormat: Text.PlainText
                                text: root.cpuThrottleCount + " throttles"
                                color: drawer.tone("#F59E0B", "soft")
                                font.family: root.mono
                                font.pixelSize: 9
                            }
                        }
                    }
                }

                // Right Bottom: Top Processes + Load & Thermal Tiles
                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 10

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 13
                        color: drawer.cardBg
                        border.width: 1
                        border.color: drawer.cardBorder
                        clip: true

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 11
                            spacing: 5

                            Text {
                                textFormat: Text.PlainText
                                text: "TOP PROCESSES"
                                color: drawer.muted
                                font.family: "Adwaita Sans"
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                            }

                            Item { Layout.fillHeight: true; Layout.preferredWidth: 1; visible: root.cpuTopProcesses.length === 0 }

                            Text {
                                visible: root.cpuTopProcesses.length === 0
                                textFormat: Text.PlainText
                                text: "Sampling processes…"
                                color: drawer.subMuted
                                font.family: "Adwaita Sans"
                                font.pixelSize: 11
                            }

                            Repeater {
                                model: root.cpuTopProcesses
                                delegate: RowLayout {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Rectangle {
                                        Layout.preferredWidth: 5
                                        Layout.preferredHeight: 5
                                        radius: 2.5
                                        color: modelData.percent >= 25 ? drawer.tone("#F97316") : drawer.liveGreen
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        textFormat: Text.PlainText
                                        text: modelData.name
                                        color: drawer.ink
                                        font.family: "Adwaita Sans"
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        textFormat: Text.PlainText
                                        text: modelData.percent.toFixed(1) + "%"
                                        color: drawer.muted
                                        font.family: root.mono
                                        font.pixelSize: 10
                                        font.weight: Font.Bold
                                    }
                                }
                            }

                            Item { Layout.fillHeight: true; Layout.preferredWidth: 1 }
                        }
                    }

                    ColumnLayout {
                        Layout.preferredWidth: 196
                        Layout.fillWidth: false
                        Layout.fillHeight: true
                        spacing: 10

                        MetricTile {
                            label: "PACKAGE TEMP"
                            value: root.cpuTemperatureAvailable ? (root.cpuTemperatureC + "°C") : "—"
                            accentColor: root.cpuTemperatureC >= 80 ? drawer.tone("#F97316") : drawer.liveGreen
                            hint: root.cpuCoreMaxTemperatureC > 0
                                ? ("Peak core " + root.cpuCoreMaxTemperatureC + "°C")
                                : ""
                        }

                        MetricTile {
                            label: "LOAD AVERAGE"
                            value: root.systemLoad1.toFixed(2)
                            hint: "5m " + root.systemLoad5.toFixed(2) + " · 15m " + root.systemLoad15.toFixed(2)
                        }
                    }
                }
            }
        }

        // ── 2. GPU VIEW ──
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10
            visible: sysView.subTab === "gpu"

            BentoSurface {
                Layout.preferredWidth: 196
                Layout.fillHeight: true
                glowColor: drawer.tone("#38BDF8")

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 8

                    DialGauge {
                        Layout.alignment: Qt.AlignHCenter
                        fraction: root.gpuAvailable ? (root.gpuPercent / 100) : 0
                        valueText: root.gpuAvailable ? (root.gpuPercent + "%") : "--"
                        subLabel: root.gpuAvailable ? "GPU UTIL" : "NO GPU"
                        arcColor: drawer.tone("#38BDF8")
                    }

                    Item { Layout.fillHeight: true; Layout.preferredWidth: 1 }

                    Column {
                        Layout.fillWidth: true
                        spacing: 2
                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            textFormat: Text.PlainText
                            text: root.gpuBackend !== "" ? root.gpuBackend.toUpperCase() : "Unavailable"
                            color: drawer.ink
                            font.family: root.mono
                            font.pixelSize: 11
                            font.weight: Font.Bold
                            elide: Text.ElideRight
                        }
                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            textFormat: Text.PlainText
                            text: root.gpuDriverVersion !== "" ? ("Driver " + root.gpuDriverVersion) : "Integrated / Offline"
                            color: drawer.subMuted
                            font.family: root.mono
                            font.pixelSize: 9
                            elide: Text.ElideRight
                        }
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 10

                // Chunky Capsule VRAM Meter (Ref 1 & 2 Charging card)
                BentoSurface {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 114
                    glowColor: drawer.tone("#38BDF8")
                    glowAlpha: drawer.pitchBlack ? 0.10 : 0.04

                    readonly property real vramFrac: root.gpuMemoryTotalMiB > 0
                        ? (root.gpuMemoryUsedMiB / root.gpuMemoryTotalMiB)
                        : 0

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            Text {
                                Layout.fillWidth: true
                                textFormat: Text.PlainText
                                text: "VRAM ALLOCATION"
                                color: drawer.muted
                                font.family: "Adwaita Sans"
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                            }
                            Text {
                                textFormat: Text.PlainText
                                text: root.gpuMemoryTotalMiB > 0
                                    ? (sysView.gib(root.gpuMemoryUsedMiB) + " / " + sysView.gib(root.gpuMemoryTotalMiB))
                                    : "—"
                                color: drawer.ink
                                font.family: root.mono
                                font.pixelSize: 12
                                font.weight: Font.Bold
                            }
                            Rectangle {
                                visible: root.gpuMemoryTotalMiB > 0
                                width: vramPctLbl.implicitWidth + 10
                                height: 18
                                radius: 9
                                color: drawer.monoDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(56/255, 189/255, 248/255, 0.16)
                                Text {
                                    id: vramPctLbl
                                    anchors.centerIn: parent
                                    textFormat: Text.PlainText
                                    text: Math.round(root.gpuMemoryUsedMiB * 100 / Math.max(1, root.gpuMemoryTotalMiB)) + "%"
                                    color: drawer.tone("#38BDF8")
                                    font.family: root.mono
                                    font.pixelSize: 9
                                    font.weight: Font.Bold
                                }
                            }
                        }

                        CapsuleSliderMeter {
                            Layout.fillWidth: true
                            fraction: root.gpuMemoryTotalMiB > 0
                                ? (root.gpuMemoryUsedMiB / root.gpuMemoryTotalMiB)
                                : 0
                            fillColor: drawer.tone("#38BDF8")
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 10

                    MetricTile {
                        label: "TEMPERATURE"
                        value: root.gpuTemperatureC > 0 ? (root.gpuTemperatureC + "°C") : "—"
                        accentColor: root.gpuTemperatureC >= 80 ? drawer.tone("#F97316") : drawer.liveGreen
                        hint: root.gpuFanPercent > 0 ? ("Fan " + root.gpuFanPercent + "%") : "Auto fan"
                    }
                    MetricTile {
                        label: "GRAPHICS CLOCK"
                        value: root.gpuClockMHz > 0 ? (root.gpuClockMHz + " MHz") : "—"
                        hint: root.gpuPerformanceState !== "" ? ("P-State " + root.gpuPerformanceState) : ""
                    }
                    MetricTile {
                        label: "BOARD POWER"
                        value: root.gpuPowerW > 0 ? (root.gpuPowerW.toFixed(1) + " W") : "—"
                        hint: root.gpuPowerLimitW > 0 ? ("Cap " + root.gpuPowerLimitW.toFixed(0) + " W") : ""
                    }
                }
            }
        }

        // ── 3. MEMORY (RAM) VIEW ──
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10
            visible: sysView.subTab === "memory"

            BentoSurface {
                Layout.preferredWidth: 196
                Layout.fillHeight: true
                glowColor: drawer.tone("#A78BFA")

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 8

                    DialGauge {
                        Layout.alignment: Qt.AlignHCenter
                        fraction: root.systemMemPercent / 100
                        valueText: root.systemMemPercent + "%"
                        subLabel: "RAM USED"
                        arcColor: drawer.tone("#A78BFA")
                    }

                    Item { Layout.fillHeight: true; Layout.preferredWidth: 1 }

                    Column {
                        Layout.fillWidth: true
                        spacing: 2
                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            textFormat: Text.PlainText
                            text: sysView.gib(root.systemMemUsedMiB)
                            color: drawer.ink
                            font.family: root.mono
                            font.pixelSize: 12
                            font.weight: Font.Bold
                        }
                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            textFormat: Text.PlainText
                            text: "of " + sysView.gib(root.systemMemTotalMiB)
                            color: drawer.subMuted
                            font.family: root.mono
                            font.pixelSize: 10
                        }
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 10

                // Multi-Segment Memory Breakdown Card (Ref 1 & 2 Device Storage motif)
                BentoSurface {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 114
                    glowColor: drawer.tone("#A78BFA")
                    glowAlpha: drawer.pitchBlack ? 0.10 : 0.04

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 8

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            Text {
                                textFormat: Text.PlainText
                                text: sysView.gib(root.systemMemUsedMiB)
                                color: drawer.ink
                                font.family: "Adwaita Sans"
                                font.pixelSize: 18
                                font.weight: Font.Bold
                            }
                            Text {
                                textFormat: Text.PlainText
                                text: "/ " + sysView.gib(root.systemMemTotalMiB)
                                color: drawer.subMuted
                                font.family: "Adwaita Sans"
                                font.pixelSize: 12
                            }
                            Item { Layout.fillWidth: true; Layout.preferredHeight: 1 }
                            Text {
                                textFormat: Text.PlainText
                                text: sysView.gib(root.systemMemAvailMiB) + " free"
                                color: drawer.liveGreen
                                font.family: root.mono
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                            }
                        }

                        // Segmented blocks with 3px gaps
                        RowLayout {
                            id: memSegs
                            Layout.fillWidth: true
                            Layout.preferredHeight: 22
                            spacing: 3

                            readonly property real total: Math.max(1, root.systemMemTotalMiB)
                            readonly property real usedFrac: Math.max(0.02, Math.min(1, root.systemMemUsedMiB / total))
                            readonly property real cacheFrac: Math.max(0, Math.min(1 - usedFrac, root.systemMemCachedMiB / total))
                            readonly property real bufFrac: Math.max(0, Math.min(1 - usedFrac - cacheFrac, root.systemMemBuffersMiB / total))
                            readonly property real freeFrac: Math.max(0, 1 - usedFrac - cacheFrac - bufFrac)

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredWidth: Math.max(1, Math.round(memSegs.usedFrac * 1000))
                                Layout.fillHeight: true
                                radius: 5
                                color: drawer.tone("#A78BFA")
                            }
                            Rectangle {
                                visible: memSegs.cacheFrac > 0.005
                                Layout.fillWidth: true
                                Layout.preferredWidth: Math.max(1, Math.round(memSegs.cacheFrac * 1000))
                                Layout.fillHeight: true
                                radius: 5
                                color: drawer.tone("#38BDF8", "soft")
                            }
                            Rectangle {
                                visible: memSegs.bufFrac > 0.005
                                Layout.fillWidth: true
                                Layout.preferredWidth: Math.max(1, Math.round(memSegs.bufFrac * 1000))
                                Layout.fillHeight: true
                                radius: 5
                                color: drawer.tone("#F59E0B", "mid")
                            }
                            Rectangle {
                                visible: memSegs.freeFrac > 0.01
                                Layout.fillWidth: true
                                Layout.preferredWidth: Math.max(1, Math.round(memSegs.freeFrac * 1000))
                                Layout.fillHeight: true
                                radius: 5
                                color: (drawer.pitchBlack || drawer.monoDark) ? Qt.rgba(1, 1, 1, 0.09) : root.panelFillIdle
                            }
                        }

                        // Dot legend
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 12
                            Repeater {
                                model: [
                                    { lbl: "Active", col: drawer.tone("#A78BFA") },
                                    { lbl: "Cache",  col: drawer.tone("#38BDF8", "soft") },
                                    { lbl: "Buffers", col: drawer.tone("#F59E0B", "mid") },
                                    { lbl: "Free",   col: (drawer.pitchBlack || drawer.monoDark) ? "#52525B" : "#9CA3AF" }
                                ]
                                delegate: Row {
                                    required property var modelData
                                    spacing: 5
                                    Rectangle {
                                        width: 6; height: 6; radius: 3
                                        anchors.verticalCenter: parent.verticalCenter
                                        color: modelData.col
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        textFormat: Text.PlainText
                                        text: modelData.lbl
                                        color: drawer.muted
                                        font.family: "Adwaita Sans"
                                        font.pixelSize: 10
                                    }
                                }
                            }
                            Item { Layout.fillWidth: true; Layout.preferredHeight: 1 }
                        }
                    }
                }

                GridLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    columns: 2
                    rows: 2
                    columnSpacing: 10
                    rowSpacing: 10

                    MetricTile {
                        label: "ACTIVE / USED"
                        dotColor: drawer.tone("#A78BFA")
                        value: sysView.gib(root.systemMemUsedMiB)
                        accentColor: drawer.tone("#A78BFA")
                    }
                    MetricTile {
                        label: "AVAILABLE"
                        dotColor: drawer.liveGreen
                        value: sysView.gib(root.systemMemAvailMiB)
                        accentColor: drawer.liveGreen
                    }
                    MetricTile {
                        label: "PAGE CACHE"
                        dotColor: drawer.tone("#38BDF8", "soft")
                        value: sysView.gib(root.systemMemCachedMiB)
                        accentColor: drawer.tone("#38BDF8", "soft")
                    }
                    MetricTile {
                        label: "BUFFERS + FREE"
                        dotColor: drawer.tone("#F59E0B", "mid")
                        value: sysView.gib(root.systemMemBuffersMiB + root.systemMemFreeMiB)
                    }
                }
            }
        }

        // ── 4. THERMALS VIEW ──
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10
            visible: sysView.subTab === "thermals"

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 38
                radius: 12
                color: drawer.cardBg
                border.width: 1
                border.color: drawer.cardBorder

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 10
                    spacing: 8

                    Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: "Primary Overview Sensor · " + root.barTemperatureSourceLabel(root.barTemperatureSource)
                        color: drawer.muted
                        font.family: "Adwaita Sans"
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }

                    Row {
                        spacing: 4
                        Repeater {
                            model: [
                                { id: "cpu", label: "CPU" },
                                { id: "core", label: "Core" },
                                { id: "gpu", label: "GPU" },
                                { id: "nvme", label: "NVMe" },
                                { id: "memory", label: "RAM" }
                            ]
                            delegate: Rectangle {
                                required property var modelData
                                readonly property bool selected: root.barTemperatureSource === modelData.id
                                readonly property bool avail: root.barTemperatureSourceAvailable(modelData.id)
                                height: 24
                                width: Math.round(tsLbl.implicitWidth) + 14
                                radius: 12
                                opacity: avail ? 1 : 0.35
                                color: selected
                                    ? drawer.segmentThumbBg
                                    : (tsMouse.containsMouse && avail ? drawer.pillHover : drawer.pillBg)
                                border.width: 1
                                border.color: selected ? Qt.rgba(1, 1, 1, 0.14) : drawer.pillRim

                                Text {
                                    id: tsLbl
                                    anchors.centerIn: parent
                                    textFormat: Text.PlainText
                                    text: modelData.label
                                    color: selected ? drawer.segmentThumbText : drawer.ink
                                    font.family: root.mono
                                    font.pixelSize: 10
                                    font.weight: selected ? Font.Bold : Font.Medium
                                }
                                MouseArea {
                                    id: tsMouse
                                    anchors.fill: parent
                                    enabled: avail
                                    hoverEnabled: true
                                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: root.barTemperatureSource = modelData.id
                                }
                            }
                        }
                    }
                }
            }

            Flickable {
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentWidth: width
                contentHeight: thermalCol.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                clip: true

                Column {
                    id: thermalCol
                    width: parent.width
                    spacing: 7

                    SensorBar {
                        label: "CPU Package"
                        value: root.cpuTemperatureC
                        maxVal: root.cpuTemperatureMaxC
                        critVal: root.cpuTemperatureCriticalC
                    }
                    SensorBar {
                        label: "Hottest CPU Core"
                        value: root.cpuCoreMaxTemperatureC
                        maxVal: root.cpuTemperatureMaxC
                        critVal: root.cpuTemperatureCriticalC
                    }
                    SensorBar {
                        label: root.gpuName !== "" ? ("GPU · " + root.gpuName) : "GPU"
                        value: root.gpuTemperatureC
                    }
                    SensorBar {
                        label: "NVMe Composite"
                        value: root.nvmeTemperatureC
                        maxVal: root.nvmeTemperatureMaxC
                        critVal: root.nvmeTemperatureCriticalC
                    }
                    SensorBar {
                        label: "Memory Sensor"
                        value: root.memoryTemperatureC
                    }
                }
            }
        }

        // ── 5. STORAGE VIEW (Ref 1 & 2 Device Storage Motif) ──
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10
            visible: sysView.subTab === "storage"

            BentoSurface {
                Layout.fillWidth: true
                Layout.preferredHeight: 112
                glowColor: root.storagePercent >= 85 ? drawer.tone("#F97316") : drawer.liveGreen
                glowAlpha: drawer.pitchBlack ? 0.10 : 0.04

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            textFormat: Text.PlainText
                            text: root.storageAvailable ? sysView.bytesToGiB(root.storageUsedBytes) : "—"
                            color: drawer.ink
                            font.family: "Adwaita Sans"
                            font.pixelSize: 20
                            font.weight: Font.Bold
                        }
                        Text {
                            textFormat: Text.PlainText
                            text: root.storageAvailable ? ("/ " + sysView.bytesToGiB(root.storageTotalBytes)) : ""
                            color: drawer.subMuted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 12
                        }
                        Item { Layout.fillWidth: true; Layout.preferredHeight: 1 }
                        Rectangle {
                            visible: root.storageAvailable
                            width: rootPctLbl.implicitWidth + 12
                            height: 20
                            radius: 10
                            color: drawer.monoDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(34/255, 197/255, 94/255, 0.16)
                            Text {
                                id: rootPctLbl
                                anchors.centerIn: parent
                                textFormat: Text.PlainText
                                text: root.storagePercent + "% Root Used"
                                color: root.storagePercent >= 85 ? drawer.tone("#F97316") : drawer.liveGreen
                                font.family: root.mono
                                font.pixelSize: 9
                                font.weight: Font.Bold
                            }
                        }
                    }

                    // Multi-segment capsule bar
                    RowLayout {
                        id: storSegs
                        Layout.fillWidth: true
                        Layout.preferredHeight: 22
                        spacing: 3

                        readonly property real usedFrac: root.storageAvailable
                            ? Math.max(0.02, Math.min(1, root.storagePercent / 100))
                            : 0.05
                        readonly property real sysSlice: usedFrac * 0.38
                        readonly property real dataSlice: usedFrac * 0.42
                        readonly property real cacheSlice: Math.max(0.01, usedFrac - sysSlice - dataSlice)
                        readonly property real freeFrac: Math.max(0, 1 - usedFrac)

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredWidth: Math.max(1, Math.round(storSegs.sysSlice * 1000))
                            Layout.fillHeight: true
                            radius: 5
                            color: drawer.tone("#F97316")
                        }
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredWidth: Math.max(1, Math.round(storSegs.dataSlice * 1000))
                            Layout.fillHeight: true
                            radius: 5
                            color: drawer.tone("#22C55E", "soft")
                        }
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredWidth: Math.max(1, Math.round(storSegs.cacheSlice * 1000))
                            Layout.fillHeight: true
                            radius: 5
                            color: drawer.tone("#F59E0B", "mid")
                        }
                        Rectangle {
                            visible: storSegs.freeFrac > 0.01
                            Layout.fillWidth: true
                            Layout.preferredWidth: Math.max(1, Math.round(storSegs.freeFrac * 1000))
                            Layout.fillHeight: true
                            radius: 5
                            color: (drawer.pitchBlack || drawer.monoDark) ? Qt.rgba(1, 1, 1, 0.09) : root.panelFillIdle
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 14
                        Repeater {
                            model: [
                                { lbl: "Used (" + (root.storageAvailable ? root.storagePercent + "%" : "--") + ")", col: drawer.liveGreen },
                                { lbl: "Free (" + (root.storageAvailable ? sysView.bytesToGiB(Math.max(0, root.storageTotalBytes - root.storageUsedBytes)) : "--") + ")", col: (drawer.pitchBlack || drawer.monoDark) ? "#52525B" : "#9CA3AF" }
                            ]
                            delegate: Row {
                                required property var modelData
                                spacing: 5
                                Rectangle {
                                    width: 6; height: 6; radius: 3
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: modelData.col
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    textFormat: Text.PlainText
                                    text: modelData.lbl
                                    color: drawer.muted
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 10
                                }
                            }
                        }
                        Item { Layout.fillWidth: true; Layout.preferredHeight: 1 }
                    }
                }
            }

            Flickable {
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentWidth: width
                contentHeight: driveCol.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                clip: true

                Column {
                    id: driveCol
                    width: parent.width
                    spacing: 7

                    Text {
                        visible: root.storageDrives.length === 0
                        textFormat: Text.PlainText
                        text: "Scanning block devices…"
                        color: drawer.subMuted
                        font.family: "Adwaita Sans"
                        font.pixelSize: 11
                    }

                    Repeater {
                        model: root.storageDrives
                        delegate: Rectangle {
                            required property var modelData
                            width: driveCol.width
                            height: 48
                            radius: 12
                            color: drawer.cardBg
                            border.width: 1
                            border.color: drawer.cardBorder

                            readonly property int pct: modelData.percent >= 0 ? modelData.percent : 0
                            readonly property color barCol: pct >= 85 ? drawer.tone("#F97316") : drawer.tone("#38BDF8")

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 12
                                anchors.topMargin: 7
                                anchors.bottomMargin: 7
                                spacing: 5

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8
                                    Text {
                                        Layout.fillWidth: true
                                        textFormat: Text.PlainText
                                        text: modelData.model + " · " + modelData.state
                                        color: drawer.ink
                                        font.family: "Adwaita Sans"
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                        elide: Text.ElideRight
                                    }
                                    Text {
                                        textFormat: Text.PlainText
                                        text: modelData.media + (modelData.fileSystems !== "" ? (" · " + modelData.fileSystems) : "")
                                        color: drawer.subMuted
                                        font.family: root.mono
                                        font.pixelSize: 9
                                    }
                                    Text {
                                        textFormat: Text.PlainText
                                        text: modelData.percent >= 0
                                            ? (modelData.percent + "% · " + sysView.bytesToGiB(modelData.size))
                                            : sysView.bytesToGiB(modelData.size)
                                        color: modelData.percent >= 0 ? barCol : drawer.muted
                                        font.family: root.mono
                                        font.pixelSize: 10
                                        font.weight: Font.Bold
                                    }
                                }

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 6
                                    radius: 3
                                    color: drawer.pitchBlack ? Qt.rgba(1, 1, 1, 0.08) : root.panelFillIdle
                                    clip: true

                                    Rectangle {
                                        visible: modelData.percent >= 0
                                        width: parent.width * Math.max(0.02, Math.min(1, pct / 100))
                                        height: parent.height
                                        radius: 3
                                        color: barCol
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
