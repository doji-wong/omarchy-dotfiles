import QtQuick
import Quickshell

Item {
    id: widget
    required property var root
    readonly property color contentColor: root.widgetContentColor("G19", root.ink)
    property var dataSource: root ? root.soundcoreService : null
    property var snapshot: dataSource ? dataSource.snapshot : ({
            connected: null,
            battery_percentage: null,
            message: "Reading headset…"
        })
    readonly property bool connected: snapshot.connected === true
    readonly property string deviceName: snapshot.name ? String(snapshot.name) : "Headphones"
    readonly property string shortName: {
        var n = deviceName.replace(/^soundcore\s+/i, "").trim();
        if (n.length <= 10) return n || "Audio";
        var parts = n.split(/\s+/);
        if (parts.length > 1) {
            var tail = parts.slice(-2).join(" ");
            if (tail.length <= 10) return tail;
            return parts[parts.length - 1].slice(0, 10);
        }
        return n.slice(0, 10);
    }
    readonly property var battery: connected && snapshot.battery_percentage !== undefined ? snapshot.battery_percentage : null
    readonly property string batteryText: battery === null ? "—" : (snapshot.battery_approximate ? "≈" : "") + battery + "%"
    readonly property bool shown: root ? root.modSoundcore : true
    readonly property bool iconOnly: root ? root.iconOnly("G19") : false

    visible: implicitWidth > 0.5
    implicitWidth: shown ? row.implicitWidth + 18 : 0
    implicitHeight: 28
    opacity: shown ? 1 : 0

    Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

    function refresh() {
        if (dataSource)
            dataSource.refresh();
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 4

        UiText {
            anchors.verticalCenter: parent.verticalCenter
            text: "󰋋"
            color: widget.connected
                ? (widget.root.widgetHasFill("G19") ? widget.contentColor : widget.root.seal)
                : Qt.rgba(widget.contentColor.r, widget.contentColor.g, widget.contentColor.b, 0.45)
            font.family: widget.root.mono
            font.pixelSize: 13
        }

        UiText {
            anchors.verticalCenter: parent.verticalCenter
            visible: !widget.iconOnly
            text: widget.shortName + " " + widget.batteryText
            color: widget.connected ? widget.contentColor : Qt.rgba(widget.contentColor.r, widget.contentColor.g, widget.contentColor.b, 0.55)
            font.family: widget.root.mono
            font.pixelSize: 11
        }
    }

    TooltipMixin {
        id: tip
        root: widget.root
        owner: widget
        text: widget.deviceName + " · " + (widget.connected ? widget.batteryText : widget.snapshot.connected === false ? "Disconnected" : "Status unavailable")
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onEntered: tip.show()
        onExited: tip.hide()
        onClicked: function (mouse) {
            tip.hide();
            if (mouse.button === Qt.RightButton) {
                widget.refresh();
            } else {
                widget.root.soundcoreVisible = !widget.root.soundcoreVisible;
            }
        }
    }
}
