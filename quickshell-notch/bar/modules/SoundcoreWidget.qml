import QtQuick
import Quickshell

Item {
    id: widget
    required property var root
    property bool autoRefresh: true
    property bool expanded: false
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
    readonly property bool busy: dataSource ? dataSource.busy : false

    visible: implicitWidth > 0.5
    implicitWidth: shown ? label.implicitWidth + 20 : 0
    implicitHeight: 28
    opacity: shown ? 1 : 0

    function refresh() {
        if (dataSource)
            dataSource.refresh();
    }
    function setMode(mode) {
        if (dataSource)
            dataSource.setMode(mode);
    }
    function setProfile(profile) {
        if (dataSource)
            dataSource.setProfile(profile);
    }
    onExpandedChanged: if (dataSource)
        dataSource.setPanelOpen(widget, expanded)
    Component.onDestruction: if (dataSource)
        dataSource.setPanelOpen(widget, false)
    function toggle() {
        if (!expanded)
            root.closePopups();
        expanded = !expanded;
        if (expanded && autoRefresh)
            refresh();
    }

    Component.onCompleted: console.info("Soundcore Q20i widget ready in custom Quickshell bar")

    Rectangle {
        anchors.centerIn: parent
        width: parent.implicitWidth
        height: widget.root.pillH
        radius: widget.root.pillRadius
        color: widget.root.pill
        border.color: widget.root.pillBorder
        border.width: widget.root.pillBorderW
        PillShadow {
            theme: widget.root
        }
        GlassSheen { theme: widget.root }
    }
    UiText {
        id: label
        anchors.centerIn: parent
        text: (widget.root && widget.root.compactSoundcore) ? "󰋋" : (widget.shortName + " " + widget.batteryText)
        color: widget.connected ? widget.root.barAccent : widget.root.barInk
        font.family: widget.root.mono
        font.pixelSize: (widget.root && widget.root.compactSoundcore) ? 13 : 11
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
            if (mouse.button === Qt.RightButton)
                widget.refresh();
            else
                widget.toggle();
        }
    }
    Connections {
        target: widget.root
        function onAnyPopupVisibleChanged() {
            if (widget.root.anyPopupVisible)
                widget.expanded = false;
        }
        function onBarUnlockedChanged() {
            widget.expanded = false;
        }
    }
    SoundcorePopup {
        root: widget.root
        controller: widget
        anchorItem: widget
    }
}
