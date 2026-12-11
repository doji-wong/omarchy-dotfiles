import QtQuick
import Quickshell
import Quickshell.Io
import qs.Ui as Ui
import qs.Commons
import qs.Commons as Commons

Ui.Panel {
    id: root
    moduleName: "doji.soundcore-q20i"
    ipcTarget: "doji.soundcore-q20i"

    property var snapshot: ({
            connected: null,
            battery_percentage: null,
            message: "Reading headset…"
        })
    property bool autoRefresh: true
    property var pendingResult: null
    readonly property bool connected: snapshot.connected === true
    readonly property var battery: connected && snapshot.battery_percentage !== undefined ? snapshot.battery_percentage : null
    readonly property string batteryText: battery === null ? "—" : (snapshot.battery_approximate ? "≈" : "") + battery + "%"
    readonly property color ink: Commons.Color.popups.text || Commons.Color.foreground
    readonly property color muted: Commons.Color.muted
    readonly property color accent: Commons.Color.accent
    readonly property string backend: decodeURIComponent(Qt.resolvedUrl("q20i.py").toString().replace(/^file:\/\//, ""))

    function run(args) {
        if (query.running)
            return;
        pendingResult = null;
        var command = ["/usr/bin/python", backend].concat(args);
        var mac = String(setting("macAddress", "")).trim();
        if (mac !== "")
            command = command.concat(["--mac", mac]);
        query.command = command;
        query.running = true;
    }
    function refresh() {
        run(["status"]);
    }
    function setMode(mode) {
        run(["mode", mode]);
    }
    function openBluetooth() {
        close();
        Quickshell.execDetached(["omarchy-shell", "shell", "toggle", "omarchy.bluetooth", "{}"]);
    }
    function modeLabel(mode) {
        return mode === "NoiseCanceling" ? "Noise canceling" : mode === "Transparency" ? "Transparency" : mode === "Normal" ? "Normal" : "Unknown";
    }

    implicitWidth: button.implicitWidth
    implicitHeight: button.implicitHeight
    onOpenedChanged: if (opened && autoRefresh)
        refresh()

    Process {
        id: query
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                try {
                    var result = JSON.parse(text);
                    if (result && result.schema_version === 1)
                        root.pendingResult = result;
                } catch (e) {
                    root.pendingResult = null;
                }
            }
        }
        onExited: function (exitCode, exitStatus) {
            root.snapshot = root.pendingResult || {
                connected: null,
                battery_percentage: null,
                message: "Headset query failed. Refresh to try again."
            };
        }
    }

    Timer {
        interval: 45000
        running: query.running
        onTriggered: query.signal(15)
    }
    Timer {
        interval: root.opened ? 20000 : 60000
        running: root.autoRefresh
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    Ui.WidgetButton {
        id: button
        anchors.fill: parent
        bar: root.bar
        text: "󰋋 " + (root.connected ? root.batteryText : "")
        dimmed: !root.connected
        tooltipText: "Soundcore Q20i · " + (root.connected ? root.batteryText + " · " + root.modeLabel(root.snapshot.noise_mode) : root.snapshot.connected === false ? "Disconnected" : "Status unavailable")
        onPressed: root.toggle()
    }

    Ui.KeyboardPanel {
        id: popup
        anchorItem: button
        bar: root.bar
        owner: root
        open: root.opened
        contentWidth: fittedContentWidth(Style.space(390))
        contentHeight: fittedContentHeight(content.implicitHeight)
        focusTarget: content

        Flickable {
            anchors.fill: parent
            contentWidth: width
            contentHeight: content.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: content
                width: parent.width
                spacing: Style.space(12)
                focus: true
                Keys.onEscapePressed: root.close()
                Keys.onPressed: function (event) {
                    if (event.text === "r") {
                        root.refresh();
                        event.accepted = true;
                    }
                }

                Row {
                    width: parent.width
                    spacing: Style.space(12)
                    Column {
                        width: parent.width - batteryHero.width - parent.spacing
                        spacing: Style.space(3)
                        Text {
                            text: "Soundcore Q20i"
                            textFormat: Text.PlainText
                            color: root.ink
                            font.family: Style.font.family
                            font.pixelSize: Style.font.title
                            font.bold: true
                        }
                        Text {
                            text: root.connected ? "Connected via Bluetooth" : root.snapshot.connected === false ? "Disconnected" : "Status unavailable"
                            textFormat: Text.PlainText
                            color: root.connected ? root.accent : root.muted
                            font.family: Style.font.family
                            font.pixelSize: Style.font.caption
                        }
                    }
                    Text {
                        id: batteryHero
                        text: root.batteryText
                        textFormat: Text.PlainText
                        color: root.battery !== null && root.battery <= 20 ? Commons.Color.urgent : root.ink
                        font.family: Style.font.family
                        font.pixelSize: Style.font.title
                        font.bold: true
                    }
                }

                Rectangle {
                    width: parent.width
                    height: Style.space(3)
                    color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.15)
                    Rectangle {
                        width: root.battery === null ? 0 : parent.width * Math.max(0, Math.min(100, root.battery)) / 100
                        height: parent.height
                        color: root.battery !== null && root.battery <= 20 ? Commons.Color.urgent : root.accent
                    }
                }

                Text {
                    width: parent.width
                    visible: root.connected && root.battery !== null
                    text: root.snapshot.battery_approximate ? "Battery estimate · " + root.snapshot.battery_level + "/5 levels" : "Battery reported by Bluetooth" + (root.snapshot.is_charging === true ? " · Charging" : "")
                    textFormat: Text.PlainText
                    color: root.muted
                    font.family: Style.font.family
                    font.pixelSize: Style.font.caption
                    wrapMode: Text.Wrap
                }

                Ui.PanelSectionHeader {
                    text: "NOISE CONTROL"
                }
                Row {
                    width: parent.width
                    spacing: Style.space(5)
                    Repeater {
                        model: [
                            {
                                name: "Normal",
                                value: "Normal",
                                command: "normal"
                            },
                            {
                                name: "Transparency",
                                value: "Transparency",
                                command: "transparency"
                            },
                            {
                                name: "ANC",
                                value: "NoiseCanceling",
                                command: "noise-canceling"
                            }
                        ]
                        delegate: Ui.Button {
                            required property var modelData
                            width: (parent.width - Style.space(10)) / 3
                            text: modelData.name
                            tooltipText: root.modeLabel(modelData.value)
                            foreground: root.ink
                            accent: root.accent
                            fontSize: Style.font.caption
                            bordered: true
                            focusable: true
                            enabled: root.connected && !query.running && root.snapshot.noise_modes !== undefined && root.snapshot.noise_modes.indexOf(modelData.value) >= 0
                            opacity: enabled ? 1 : 0.45
                            selected: root.connected && root.snapshot.noise_mode === modelData.value
                            onClicked: root.setMode(modelData.command)
                        }
                    }
                }

                Ui.PanelSeparator {
                    width: parent.width
                }
                Text {
                    text: "Firmware  " + (root.connected && root.snapshot.firmware_version ? root.snapshot.firmware_version : "Unknown")
                    textFormat: Text.PlainText
                    color: root.muted
                    font.family: Style.font.family
                    font.pixelSize: Style.font.caption
                }
                Text {
                    width: parent.width
                    visible: !!root.snapshot.message
                    text: root.snapshot.message || ""
                    textFormat: Text.PlainText
                    color: root.muted
                    font.family: Style.font.family
                    font.pixelSize: Style.font.caption
                    wrapMode: Text.Wrap
                }

                Row {
                    spacing: Style.space(8)
                    Ui.Button {
                        text: query.running ? "Reading…" : "Refresh"
                        foreground: root.ink
                        accent: root.accent
                        bordered: true
                        focusable: true
                        enabled: !query.running
                        onClicked: root.refresh()
                    }
                    Ui.Button {
                        text: "Bluetooth settings"
                        foreground: root.ink
                        accent: root.accent
                        bordered: true
                        focusable: true
                        onClicked: root.openBluetooth()
                    }
                }
            }
        }
    }
}
