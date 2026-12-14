import QtQuick
import "../modules"
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: soundcorePanel
    required property var root

    screen: root.activePopupScreen

    color: "transparent"
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-soundcore-q20i"

    readonly property int barBottom: root.v2BarHeight
    readonly property int gap: 6

    readonly property var dataSource: root.soundcoreService
    readonly property var snapshot: dataSource ? dataSource.snapshot : ({
            connected: null,
            battery_percentage: null,
            message: "Reading headset…"
        })
    readonly property bool connected: snapshot.connected === true
    readonly property var battery: connected && snapshot.battery_percentage !== undefined ? snapshot.battery_percentage : null
    readonly property string batteryText: battery === null ? "—" : (snapshot.battery_approximate ? "≈" : "") + battery + "%"
    readonly property bool busy: dataSource ? dataSource.busy : false

    property bool expanded: root.soundcoreVisible
    onExpandedChanged: if (!expanded && root.soundcoreVisible) root.soundcoreVisible = false

    function refresh() { if (dataSource) dataSource.refresh() }
    function setMode(mode) { if (dataSource) dataSource.setMode(mode) }
    function setProfile(profile) { if (dataSource) dataSource.setProfile(profile) }

    function syncOpenState() {
        soundcorePanel.expanded = root.soundcoreVisible
        if (soundcorePanel.dataSource)
            soundcorePanel.dataSource.setPanelOpen(soundcorePanel, root.soundcoreVisible)
        if (root.soundcoreVisible) {
            soundcorePanel.refresh()
            Qt.callLater(function () { content.forceActiveFocus() })
        }
    }

    Component.onCompleted: syncOpenState()
    Component.onDestruction: {
        if (soundcorePanel.dataSource)
            soundcorePanel.dataSource.setPanelOpen(soundcorePanel, false)
    }

    Connections {
        target: root
        function onSoundcoreVisibleChanged() {
            soundcorePanel.syncOpenState()
        }
    }

    property real reveal: root.soundcoreVisible ? 1 : 0
    Behavior on reveal {
        NumberAnimation {
            duration: root.soundcoreVisible ? 160 : 120
            easing.type: root.soundcoreVisible ? Easing.OutCubic : Easing.InCubic
        }
    }
    visible: reveal > 0.001
    WlrLayershell.keyboardFocus: root.soundcoreVisible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    MouseArea { anchors.fill: parent; onClicked: root.soundcoreVisible = false }

    Rectangle {
        id: card
        width: Math.min(390, soundcorePanel.width - 16)
        height: Math.min(content.implicitHeight + 24, Math.max(120, soundcorePanel.height - 90))
        radius: reveal > 0.001 ? root.panelRadius : 0
        color: "transparent"
        border.color: root.panelBorder
        border.width: 0
        PillShadow { theme: root }
        ConnectedPanelSurface {
            root: soundcorePanel.root
            ownerActive: soundcorePanel.root.soundcoreVisible
            targetX: soundcorePanel.root.soundcoreBarX
            panelColor: soundcorePanel.root.panelBg
            reveal: soundcorePanel.reveal
        }

        x: Math.round(Math.max(6, Math.min(root.soundcoreBarX - width / 2, parent.width - width - 6)))
        y: root.barPosition === "bottom"
            ? (parent.height - barBottom - gap - height) + 2 * (1 - soundcorePanel.reveal)
            : (barBottom + gap) - 2 * (1 - soundcorePanel.reveal)
        opacity: soundcorePanel.reveal
        focus: root.soundcoreVisible

        MouseArea { anchors.fill: parent; onClicked: {} }

        Flickable {
            anchors.fill: parent
            anchors.margins: 12
            contentWidth: width
            contentHeight: content.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            SoundcoreContent {
                id: content
                width: parent.width
                root: soundcorePanel.root
                controller: soundcorePanel
            }
        }
    }
}
