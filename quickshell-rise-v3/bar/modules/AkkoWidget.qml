import QtQuick
import Quickshell
import Quickshell.Io

// Akko 5075B Plus mechanical keyboard bar widget:
// Displays connection type (USB, 2.4G, Bluetooth), battery percentage,
// and charging indicator with DOJI Neo-Tactile styling.
// Left click toggles the Akko control panel; right click opens the web configurator.
Item {
    id: rootMod
    required property var root

    readonly property bool shown: root.modAkko
    readonly property bool connected: root.akkoConnected

    readonly property string kbdIcon: connected ? "󰌌" : "󰌐"

    readonly property string batteryText: {
        if (!connected) return ""
        if (root.akkoBattery !== null) {
            return root.akkoBattery + "%" + (root.akkoIsCharging ? " 󰂄" : "")
        }
        return root.akkoIsCharging ? "󰂄" : ""
    }

    readonly property string tooltipText: {
        if (!connected) return "Akko 5075B Plus · Disconnected"
        var t = "Akko 5075B Plus · " + root.akkoConnLabel
        if (root.akkoBattery !== null) {
            t += " (" + root.akkoBattery + "%" + (root.akkoIsCharging ? " Charging" : "") + ")"
        }
        if (root.akkoBacklight && root.akkoBacklight.mode_name) {
            t += "\nRGB: " + root.akkoBacklight.mode_name + (root.akkoBacklight.is_rainbow ? " (Rainbow)" : (" (" + root.akkoBacklight.hex + ")"))
        }
        return t
    }

    readonly property color iconColor: connected ? root.barAccent : Qt.rgba(root.barInk.r, root.barInk.g, root.barInk.b, 0.45)
    readonly property color textColor: connected
        ? ((root.akkoBattery !== null && root.akkoBattery <= 20 && !root.akkoIsCharging) ? "#FF5500" : root.barInk)
        : Qt.rgba(root.barInk.r, root.barInk.g, root.barInk.b, 0.45)

    visible: implicitWidth > 0.5
    implicitWidth: shown ? row.implicitWidth + 18 : 0
    implicitHeight: 28
    opacity: shown ? 1 : 0

    Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

    Rectangle {
        x: 0
        anchors.verticalCenter: parent.verticalCenter
        width: Math.round(row.width) + 18
        height: root.pillH
        radius: root.pillRadius
        color: root.pill
        border.color: root.pillBorder
        border.width: root.pillBorderW
        PillShadow { theme: root }
        GlassSheen { theme: root }
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 5

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: rootMod.kbdIcon
            color: rootMod.iconColor
            font.family: root.mono
            font.pixelSize: 13
        }

        UiText {
            anchors.verticalCenter: parent.verticalCenter
            visible: !root.compactAkko && rootMod.batteryText !== ""
            text: rootMod.batteryText
            color: rootMod.textColor
            font.family: root.mono
            font.pixelSize: 11
            font.weight: rootMod.connected ? Font.Medium : Font.Normal
        }
    }

    TooltipMixin {
        id: tip
        root: rootMod.root
        owner: rootMod
        text: rootMod.tooltipText
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onEntered: { root.refreshAkko(); tip.show() }
        onExited: tip.hide()
        onClicked: function(mouse) {
            tip.hide()
            if (mouse.button === Qt.RightButton) {
                Quickshell.execDetached(["xdg-open", "https://app.getsharkfin.com/"])
            } else if (mouse.button === Qt.MiddleButton) {
                root.refreshAkko()
            } else {
                root.akkoVisible = !root.akkoVisible
            }
        }
    }
}
