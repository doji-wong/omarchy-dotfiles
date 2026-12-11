import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: popup
    required property var root
    required property var controller
    required property Item anchorItem

    screen: anchorItem.QsWindow.window ? anchorItem.QsWindow.window.screen : null
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    visible: controller.expanded
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-soundcore-q20i"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    onVisibleChanged: if (visible) {
        card.anchorX = anchorItem.mapToItem(null, anchorItem.width / 2, 0).x;
        Qt.callLater(function () {
            content.forceActiveFocus();
        });
    }

    MouseArea {
        anchors.fill: parent
        onClicked: popup.controller.expanded = false
    }
    Rectangle {
        id: card
        width: Math.min(390, popup.width - 16)
        height: Math.min(content.implicitHeight + 24, Math.max(120, popup.height - 90))
        property real anchorX: 0
        x: Math.round(Math.max(8, Math.min(anchorX - width / 2, popup.width - width - 8)))
        y: popup.root.barPosition === "bottom" ? popup.height - 50 - height : 50
        radius: popup.root.pillRadius
        color: popup.root.panelBg
        border.color: popup.root.panelBorder
        border.width: popup.root.pillBorderW
        PillShadow { theme: popup.root }
        GlassSheen { theme: popup.root }
        MouseArea {
            anchors.fill: parent
            onClicked: {}
        }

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
                root: popup.root
                controller: popup.controller
            }
        }
    }
}
