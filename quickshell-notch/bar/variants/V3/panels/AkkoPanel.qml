import QtQuick
import "../modules"
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Akko 5075B Plus Mechanical Keyboard Control Panel
// Status telemetry, tri-mode connection, RGB backlights, and side light strips
PanelWindow {
    id: akkoPanel
    required property var root

    screen: root.activePopupScreen

    color: "transparent"
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "omarchy-akko"

    readonly property int barBottom: root.v2BarHeight
    readonly property int gap: 6

    readonly property var kbd: root.akkoData
    readonly property bool connected: root.akkoConnected
    readonly property string connType: root.akkoConnType
    readonly property string connLabel: root.akkoConnLabel
    readonly property var battery: root.akkoBattery
    readonly property string batteryIcon: root.akkoBatteryIcon
    readonly property bool isCharging: root.akkoIsCharging
    readonly property var backlight: root.akkoBacklight
    readonly property var sideLed: root.akkoSideLed
    readonly property var interfaces: root.akkoInterfaces

    Process {
        id: actionProc
        onExited: {
            root.refreshAkko()
        }
    }

    Process {
        id: btProc
        onExited: {
            root.refreshAkko()
        }
    }

    function setRgb(mode, color, brightness, speed, rainbow) {
        if (actionProc.running) return
        var cmd = [Quickshell.env("HOME") + "/.local/bin/akko", "rgb"]
        if (mode !== undefined && mode !== null) { cmd.push("-m"); cmd.push(String(mode)) }
        if (color !== undefined && color !== null) { cmd.push("-c"); cmd.push(String(color)) }
        if (brightness !== undefined && brightness !== null) { cmd.push("-b"); cmd.push(String(brightness)) }
        if (speed !== undefined && speed !== null) { cmd.push("-s"); cmd.push(String(speed)) }
        if (rainbow) cmd.push("-r")
        actionProc.command = cmd
        actionProc.running = true
    }

    function setSide(mode, color, brightness, speed, rainbow) {
        if (actionProc.running) return
        var cmd = [Quickshell.env("HOME") + "/.local/bin/akko", "side"]
        if (mode !== undefined && mode !== null) { cmd.push("-m"); cmd.push(String(mode)) }
        if (color !== undefined && color !== null) { cmd.push("-c"); cmd.push(String(color)) }
        if (brightness !== undefined && brightness !== null) { cmd.push("-b"); cmd.push(String(brightness)) }
        if (speed !== undefined && speed !== null) { cmd.push("-s"); cmd.push(String(speed)) }
        if (rainbow) cmd.push("-r")
        actionProc.command = cmd
        actionProc.running = true
    }

    function connectBluetooth(mac) {
        if (btProc.running || !mac) return
        btProc.command = ["bluetoothctl", "connect", mac]
        btProc.running = true
    }

    function alpha(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }

    property real reveal: root.akkoVisible ? 1 : 0
    Behavior on reveal {
        NumberAnimation {
            duration: root.akkoVisible ? 160 : 120
            easing.type: root.akkoVisible ? Easing.OutCubic : Easing.InCubic
        }
    }
    visible: reveal > 0.001
    WlrLayershell.keyboardFocus: root.akkoVisible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    MouseArea { anchors.fill: parent; onClicked: root.akkoVisible = false }

    Rectangle {
        id: card
        width: 350
        height: Math.min(parent.height - 70, scroller.implicitHeight + 24)
        radius: reveal > 0.001 ? root.panelRadius : 0
        color: "transparent"
        border.color: root.panelBorder
        border.width: 0
        PillShadow { theme: root }
        ConnectedPanelSurface {
            root: akkoPanel.root
            ownerActive: akkoPanel.root.akkoVisible
            targetX: akkoPanel.root.akkoBarX
            panelColor: akkoPanel.root.panelBg
            reveal: akkoPanel.reveal
        }

        x: Math.round(Math.max(6, Math.min(root.akkoBarX - width / 2, parent.width - width - 6)))
        y: root.barPosition === "bottom"
            ? (parent.height - barBottom - gap - height) + 2 * (1 - akkoPanel.reveal)
            : (barBottom + gap) - 2 * (1 - akkoPanel.reveal)
        opacity: akkoPanel.reveal
        focus: root.akkoVisible

        Keys.onPressed: function(event) {
            if (event.key === Qt.Key_Escape) { root.akkoVisible = false; event.accepted = true }
        }

        MouseArea { anchors.fill: parent; onClicked: {} }

        Flickable {
            id: scroller
            anchors.fill: parent
            anchors.margins: 12
            contentWidth: col.width
            contentHeight: col.implicitHeight
            implicitHeight: col.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: col
                width: scroller.width
                spacing: 10

                // ── Header: Title, Connection Status, Battery, and Close ──
                Item {
                    width: parent.width
                    height: 28

                    Row {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: connType === "bluetooth" ? "󰂯" : (connType === "2.4g" ? "󰖩" : "󰌌")
                            color: connected ? root.panelAccent : root.panelMuted
                            font.family: root.mono
                            font.pixelSize: 16
                        }

                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 1

                            Text {
                                text: "Akko 5075B Plus"
                                color: root.panelInk
                                font.family: root.mono
                                font.pixelSize: 13
                                font.bold: true
                            }

                            Text {
                                text: connected
                                    ? (connLabel + " • FW " + (kbd && kbd.firmware ? kbd.firmware : "112.0"))
                                    : "Disconnected"
                                color: connected ? root.panelAccent : root.panelMuted
                                font.family: root.mono
                                font.pixelSize: 10
                            }
                        }
                    }

                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        // Battery indicator
                        Rectangle {
                            visible: battery !== null || isCharging
                            anchors.verticalCenter: parent.verticalCenter
                            width: battTxt.implicitWidth + 10
                            height: 20
                            radius: 3
                            color: akkoPanel.alpha(root.panelAccent, 0.15)
                            border.color: akkoPanel.alpha(root.panelAccent, 0.40)
                            border.width: 1

                            Text {
                                id: battTxt
                                anchors.centerIn: parent
                                text: (battery !== null ? (battery + "% ") : "") + (isCharging ? "󰂄 Charging" : batteryIcon)
                                color: root.panelAccent
                                font.family: root.mono
                                font.pixelSize: 10
                                font.bold: true
                            }
                        }

                        // Close button
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "✕"
                            color: closeMa.containsMouse ? root.panelAccent : root.panelMuted
                            font.pixelSize: 12
                            MouseArea {
                                id: closeMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.akkoVisible = false
                            }
                        }
                    }
                }

                Rectangle { width: parent.width; height: 1; color: root.panelSep }

                // ── Tri-Mode Connectivity Cards ──
                UiText {
                    text: "TRI-MODE CONNECTIVITY"
                    color: root.panelSumiHi
                    font.family: root.mono
                    font.pixelSize: 10
                    font.letterSpacing: 1
                }

                Row {
                    width: parent.width
                    spacing: 6

                    // 1. USB-C Wired
                    Rectangle {
                        width: (parent.width - 12) / 3
                        height: 52
                        radius: 4
                        readonly property bool active: connType === "wired"
                        color: active ? akkoPanel.alpha(root.panelAccent, 0.18) : root.panelFillIdle
                        border.color: active ? root.panelAccent : root.panelSep
                        border.width: 1

                        Column {
                            anchors.centerIn: parent
                            spacing: 2
                            Row {
                                anchors.horizontalCenter: parent.horizontalCenter
                                spacing: 4
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "󰌢"
                                    color: parent.parent.parent.active ? root.panelAccent : root.panelMuted
                                    font.family: root.mono
                                    font.pixelSize: 12
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "USB-C"
                                    color: root.panelInk
                                    font.family: root.mono
                                    font.pixelSize: 11
                                    font.bold: true
                                }
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: (interfaces && interfaces.wired && interfaces.wired.present)
                                    ? (connType === "wired" ? "Active" : "Plugged")
                                    : "Unplugged"
                                color: parent.parent.active ? root.panelAccent : root.panelMuted
                                font.family: root.mono
                                font.pixelSize: 9
                            }
                        }
                    }

                    // 2. 2.4GHz Wireless
                    Rectangle {
                        width: (parent.width - 12) / 3
                        height: 52
                        radius: 4
                        readonly property bool active: connType === "2.4g"
                        color: active ? akkoPanel.alpha(root.panelAccent, 0.18) : root.panelFillIdle
                        border.color: active ? root.panelAccent : root.panelSep
                        border.width: 1

                        Column {
                            anchors.centerIn: parent
                            spacing: 2
                            Row {
                                anchors.horizontalCenter: parent.horizontalCenter
                                spacing: 4
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "󰖩"
                                    color: parent.parent.parent.active ? root.panelAccent : root.panelMuted
                                    font.family: root.mono
                                    font.pixelSize: 12
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "2.4GHz"
                                    color: root.panelInk
                                    font.family: root.mono
                                    font.pixelSize: 11
                                    font.bold: true
                                }
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: {
                                    if (!interfaces || !interfaces.wireless_24g || !interfaces.wireless_24g.present) return "No Dongle"
                                    if (interfaces.wireless_24g.online) return "Active (" + interfaces.wireless_24g.battery + "%)"
                                    return "Dongle In"
                                }
                                color: parent.parent.active ? root.panelAccent : root.panelMuted
                                font.family: root.mono
                                font.pixelSize: 9
                            }
                        }
                    }

                    // 3. Bluetooth
                    Rectangle {
                        width: (parent.width - 12) / 3
                        height: 52
                        radius: 4
                        readonly property bool active: connType === "bluetooth"
                        color: active ? akkoPanel.alpha(root.panelAccent, 0.18) : (btMa.containsMouse ? root.panelFillHover : root.panelFillIdle)
                        border.color: active ? root.panelAccent : root.panelSep
                        border.width: 1

                        Column {
                            anchors.centerIn: parent
                            spacing: 2
                            Row {
                                anchors.horizontalCenter: parent.horizontalCenter
                                spacing: 4
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "󰂯"
                                    color: parent.parent.parent.active ? root.panelAccent : root.panelMuted
                                    font.family: root.mono
                                    font.pixelSize: 12
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "Bluetooth"
                                    color: root.panelInk
                                    font.family: root.mono
                                    font.pixelSize: 11
                                    font.bold: true
                                }
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: {
                                    if (!interfaces || !interfaces.bluetooth || !interfaces.bluetooth.paired) return "Not Paired"
                                    if (interfaces.bluetooth.connected) return "Connected"
                                    return "Click Connect"
                                }
                                color: parent.parent.active ? root.panelAccent : root.panelMuted
                                font.family: root.mono
                                font.pixelSize: 9
                            }
                        }

                        MouseArea {
                            id: btMa
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            enabled: interfaces && interfaces.bluetooth && interfaces.bluetooth.paired && !interfaces.bluetooth.connected
                            onClicked: {
                                if (interfaces.bluetooth.mac) {
                                    akkoPanel.connectBluetooth(interfaces.bluetooth.mac)
                                }
                            }
                        }
                    }
                }

                Rectangle { width: parent.width; height: 1; color: root.panelSep }

                // ── Actions: Web Configurator & Refresh ──
                Row {
                    width: parent.width
                    spacing: 8

                    Rectangle {
                        width: (parent.width - 8) / 2
                        height: 28
                        radius: 4
                        color: webMa.containsMouse ? root.panelFillHover : root.panelFillIdle
                        border.color: root.panelSep
                        border.width: 1

                        Text {
                            anchors.centerIn: parent
                            text: "🌐 Web Driver"
                            color: root.panelInk
                            font.family: root.mono
                            font.pixelSize: 11
                        }

                        MouseArea {
                            id: webMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Quickshell.execDetached(["xdg-open", "https://app.getsharkfin.com/"])
                        }
                    }

                    Rectangle {
                        width: (parent.width - 8) / 2
                        height: 28
                        radius: 4
                        color: refMa.containsMouse ? root.panelFillHover : root.panelFillIdle
                        border.color: root.panelSep
                        border.width: 1

                        Text {
                            anchors.centerIn: parent
                            text: "↻ Refresh"
                            color: root.panelInk
                            font.family: root.mono
                            font.pixelSize: 11
                        }

                        MouseArea {
                            id: refMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.refreshAkko()
                        }
                    }
                }
            }
        }
    }
}
