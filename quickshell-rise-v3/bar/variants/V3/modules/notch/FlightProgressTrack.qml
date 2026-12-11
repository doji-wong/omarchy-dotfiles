import QtQuick
import ".."

// Horizontal flight progress bar from Origin (0.0) to Destination (1.0)
// with a glowing circular blue airplane marker at the live aircraft position.
Item {
    id: track

    property real progress: 0.0
    property bool active: false
    property bool landed: false
    property bool pitchBlack: false
    property bool monochrome: false
    property color accentColor: "#F97316"
    property real railHeight: 3
    property int badgeSize: 18

    readonly property real clampedProgress: Math.max(0, Math.min(1, progress))
    readonly property color fillColor: landed ? (monochrome ? "#FFFFFF" : "#22C55E") : accentColor
    readonly property color markerColor: monochrome ? "#FFFFFF" : (landed ? "#22C55E" : "#2563EB")
    readonly property real planeCenterX: badgeSize / 2 + Math.max(0, width - badgeSize) * clampedProgress

    implicitHeight: Math.max(badgeSize + 4, 22)

    // Unflown background rail
    Rectangle {
        id: rail
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: track.railHeight
        radius: height / 2
        color: (track.pitchBlack || track.monochrome)
            ? Qt.rgba(1, 1, 1, 0.14)
            : Qt.rgba(0.5, 0.5, 0.55, 0.22)

        // Subtle endpoint dots
        Rectangle {
            width: track.railHeight + 2
            height: width
            radius: width / 2
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            color: track.clampedProgress > 0.01 ? track.fillColor : Qt.rgba(0.6, 0.6, 0.65, 0.45)
        }
        Rectangle {
            width: track.railHeight + 2
            height: width
            radius: width / 2
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            color: track.landed ? track.fillColor : Qt.rgba(0.6, 0.6, 0.65, 0.45)
        }

        // Flown amber/orange (or green on arrival) gradient fill
        Rectangle {
            height: parent.height
            width: Math.max(0, Math.min(parent.width, track.planeCenterX))
            radius: height / 2
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: Qt.lighter(track.fillColor, 1.18) }
                GradientStop { position: 1.0; color: track.fillColor }
            }
            Behavior on width { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
        }
    }

    // Soft halo around the plane marker while in flight
    Rectangle {
        visible: track.active || track.landed
        width: track.badgeSize + 6
        height: width
        radius: width / 2
        anchors.verticalCenter: parent.verticalCenter
        x: track.planeCenterX - width / 2
        color: Qt.rgba(track.markerColor.r, track.markerColor.g, track.markerColor.b, track.active ? 0.24 : 0.18)
        Behavior on x { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
    }

    // Circular Blue Plane Marker
    Rectangle {
        id: planeBadge
        width: track.badgeSize
        height: track.badgeSize
        radius: width / 2
        anchors.verticalCenter: parent.verticalCenter
        x: track.planeCenterX - width / 2
        color: track.markerColor
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.45)
        Behavior on x { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: 180 } }

        IconText {
            anchors.centerIn: parent
            text: track.landed ? "check" : "flight"
            fill: 1
            font.pixelSize: Math.round(track.badgeSize * 0.64)
            color: track.monochrome ? "#09090B" : "#FFFFFF"
            rotation: track.landed ? 0 : 90
        }
    }
}
