import QtQuick
import QtQuick.Controls as Controls

Column {
    id: body
    required property var root
    required property var controller
    readonly property var reading: controller.snapshot
    readonly property string deviceName: (reading && reading.name) ? String(reading.name) : "Headphones"
    readonly property bool supportsNoiseControl: reading && (reading.supports_noise_control === true || (Array.isArray(reading.noise_modes) && reading.noise_modes.length > 0))
    spacing: 12
    focus: true
    Keys.onEscapePressed: controller.expanded = false
    Keys.onPressed: function (event) {
        if (event.text === "r") {
            controller.refresh();
            event.accepted = true;
        }
    }

    component Label: Text {
        textFormat: Text.PlainText
        color: body.root.panelInk
        font.family: body.root.mono
        font.pixelSize: 12
        wrapMode: Text.Wrap
    }
    component Action: Controls.Button {
        id: action
        property bool selected: false
        implicitHeight: 30
        implicitWidth: actionLabel.implicitWidth + 18
        opacity: enabled ? 1 : 0.45
        contentItem: Label {
            id: actionLabel
            text: action.text
            color: action.selected ? body.root.panelAccent : body.root.panelInk
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
        background: Rectangle {
            radius: body.root.pillRadius
            color: action.selected ? body.root.panelFillActive : (action.down || action.hovered ? body.root.panelFillHover : body.root.panelFillIdle)
            border.color: action.selected || action.activeFocus ? body.root.panelAccent : body.root.panelSep
            border.width: 1
        }
    }

    Row {
        width: parent.width
        Label {
            width: parent.width - batteryLabel.implicitWidth
            text: body.deviceName
            font.pixelSize: 16
            font.bold: true
        }
        Label {
            id: batteryLabel
            text: body.controller.batteryText
            color: body.root.panelAccent
            font.pixelSize: 16
            font.bold: true
        }
    }
    Label {
        width: parent.width
        objectName: "connection-status"
        text: body.controller.connected ? "Connected via Bluetooth" : body.reading.connected === false ? "Disconnected" : "Status unavailable"
        opacity: 0.7
    }
    Label {
        width: parent.width
        visible: body.controller.battery !== null
        text: body.reading.battery_approximate ? "Battery estimate · " + body.reading.battery_level + "/5 levels" : "Battery reported by Bluetooth"
        opacity: 0.7
    }
    Label {
        visible: !body.controller.connected || body.supportsNoiseControl
        text: "NOISE CONTROL"
        opacity: 0.6
        font.pixelSize: 10
    }
    Label {
        width: parent.width
        visible: body.controller.connected && body.supportsNoiseControl && body.reading.settings_available !== true
        text: body.controller.busy ? "Checking noise-control access…" : "Bluetooth audio is connected; noise-control access is unavailable."
        opacity: 0.7
    }
    Row {
        visible: !body.controller.connected || body.supportsNoiseControl
        width: parent.width
        spacing: 5
        Repeater {
            model: [
                {
                    label: "Normal",
                    value: "Normal",
                    command: "normal"
                },
                {
                    label: "Transparency",
                    value: "Transparency",
                    command: "transparency"
                },
                {
                    label: "ANC",
                    value: "NoiseCanceling",
                    command: "noise-canceling"
                }
            ]
            delegate: Action {
                required property var modelData
                objectName: "noise-" + modelData.command
                width: (body.width - 10) / 3
                text: modelData.label
                selected: body.controller.connected && body.reading.noise_mode === modelData.value
                enabled: body.controller.connected && !body.controller.busy && Array.isArray(body.reading.noise_modes) && body.reading.noise_modes.indexOf(modelData.value) >= 0
                onClicked: body.controller.setMode(modelData.command)
            }
        }
    }
    Label {
        visible: body.controller.connected && Array.isArray(body.reading.audio_profiles) && body.reading.audio_profiles.length > 0
        text: "AUDIO PROFILE"
        opacity: 0.6
        font.pixelSize: 10
    }
    Row {
        visible: body.controller.connected && Array.isArray(body.reading.audio_profiles) && body.reading.audio_profiles.length > 0
        width: parent.width
        spacing: 5
        Repeater {
            model: Array.isArray(body.reading.audio_profiles) ? body.reading.audio_profiles : []
            delegate: Action {
                required property var modelData
                width: (body.width - 5 * Math.max(0, body.reading.audio_profiles.length - 1)) / Math.max(1, body.reading.audio_profiles.length)
                text: String(modelData.short_label || modelData.codec || modelData.id)
                selected: modelData.active === true
                enabled: body.controller.connected && !body.controller.busy
                onClicked: if (body.controller.setProfile) body.controller.setProfile(modelData.id)
            }
        }
    }
    Label {
        width: parent.width
        visible: !body.controller.connected || body.supportsNoiseControl || !!body.reading.firmware_version
        text: "Firmware  " + (body.controller.connected && body.reading.firmware_version ? body.reading.firmware_version : "Unknown")
        opacity: 0.7
    }
    Label {
        width: parent.width
        visible: !!body.reading.message
        text: body.reading.message || ""
        opacity: 0.7
    }
    Row {
        spacing: 8
        Action {
            text: body.controller.busy ? "Reading…" : "Refresh"
            enabled: !body.controller.busy
            onClicked: body.controller.refresh()
        }
        Action {
            text: "Close"
            onClicked: body.controller.expanded = false
        }
    }
}
