import QtQuick
import QtQuick.Layouts
import ".."

Item {
    id: notifView

    required property var root
    required property var drawer

    readonly property var store: root.notifStore
    readonly property var pending: store ? store.pending : []
    readonly property int unreadCount: store ? store.unreadCount : 0

    ColumnLayout {
        anchors.fill: parent
        spacing: 10

        // ── Action Strip (DND Toggle + Unread Summary + Clear All) ──
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 32
            spacing: 8

            Rectangle {
                Layout.preferredWidth: Math.round(dndRow.implicitWidth) + 20
                Layout.preferredHeight: 30
                radius: 15
                color: root.notifSilenced
                    ? Qt.rgba(0.96, 0.62, 0.04, 0.18)
                    : (dndMouse.containsMouse ? drawer.pillHover : drawer.pillBg)
                border.width: 1
                border.color: root.notifSilenced ? Qt.rgba(0.96, 0.62, 0.04, 0.55) : drawer.pillRim

                Row {
                    id: dndRow
                    anchors.centerIn: parent
                    spacing: 6
                    IconText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.notifSilenced ? "\uE7F6" : "\uE7F4"
                        font.pixelSize: 13
                        color: root.notifSilenced ? drawer.tone("#F59E0B") : drawer.ink
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        textFormat: Text.PlainText
                        text: root.notifSilenced ? "Do Not Disturb: On" : "Do Not Disturb: Off"
                        color: root.notifSilenced ? drawer.tone("#F59E0B") : drawer.ink
                        font.family: "Adwaita Sans"
                        font.pixelSize: 11
                        font.weight: Font.Medium
                    }
                }
                MouseArea {
                    id: dndMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (notifView.store) notifView.store.toggleSilenced()
                }
            }

            Text {
                Layout.fillWidth: true
                textFormat: Text.PlainText
                text: notifView.unreadCount === 0
                    ? "No pending notifications"
                    : (notifView.unreadCount === 1 ? "1 unread notification" : notifView.unreadCount + " unread notifications")
                color: drawer.muted
                font.family: "Adwaita Sans"
                font.pixelSize: 11
                elide: Text.ElideRight
            }

            Rectangle {
                visible: notifView.unreadCount > 0
                Layout.preferredWidth: Math.round(clearLbl.implicitWidth) + 20
                Layout.preferredHeight: 30
                radius: 15
                color: clearMouse.containsMouse
                    ? (drawer.monoDark ? drawer.pillHover : Qt.rgba(0.94, 0.27, 0.27, 0.22))
                    : drawer.pillBg
                border.width: 1
                border.color: clearMouse.containsMouse
                    ? (drawer.monoDark ? drawer.hoverRim : Qt.rgba(0.94, 0.27, 0.27, 0.55))
                    : drawer.pillRim

                Text {
                    id: clearLbl
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: "Clear All"
                    color: clearMouse.containsMouse ? drawer.tone("#FCA5A5") : drawer.ink
                    font.family: "Adwaita Sans"
                    font.pixelSize: 11
                    font.weight: Font.Medium
                }
                MouseArea {
                    id: clearMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (notifView.store) notifView.store.dismissAll()
                }
            }
        }

        // ── Scrollable Notification List / Empty Card ──
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 15
            color: drawer.cardBg
            border.width: 1
            border.color: drawer.cardBorder
            clip: true

            Flickable {
                anchors.fill: parent
                anchors.margins: 10
                contentWidth: width
                contentHeight: notifListCol.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                clip: true
                visible: notifView.pending.length > 0

                Column {
                    id: notifListCol
                    width: parent.width
                    spacing: 7

                    Repeater {
                        model: notifView.pending

                        delegate: Rectangle {
                            id: notifCard
                            required property var modelData
                            width: notifListCol.width
                            height: notifContentCol.implicitHeight + 18
                            radius: 11
                            color: cardMouse.containsMouse ? drawer.cardHover : drawer.subtleBg
                            border.width: 1
                            border.color: cardMouse.containsMouse
                                ? drawer.hoverRim
                                : drawer.cardBorder

                            Behavior on color { ColorAnimation { duration: 120 } }

                            MouseArea {
                                id: cardMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (notifView.store)
                                        notifView.store.openNotification(notifCard.modelData)
                                }
                            }

                            ColumnLayout {
                                id: notifContentCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 10
                                anchors.rightMargin: 36
                                spacing: 3

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    Rectangle {
                                        Layout.preferredWidth: 6
                                        Layout.preferredHeight: 6
                                        radius: 3
                                        color: notifCard.modelData.active ? drawer.liveGreen : drawer.subMuted
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        textFormat: Text.PlainText
                                        text: notifCard.modelData.appName || "Notification"
                                        color: drawer.muted
                                        font.family: "Adwaita Sans"
                                        font.pixelSize: 10
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    visible: text !== ""
                                    textFormat: Text.PlainText
                                    text: notifCard.modelData.summary || ""
                                    color: drawer.ink
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }

                                Text {
                                    Layout.fillWidth: true
                                    visible: text !== ""
                                    textFormat: Text.PlainText
                                    text: notifCard.modelData.body || ""
                                    color: drawer.muted
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 11
                                    wrapMode: Text.WordWrap
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                }
                            }

                            Rectangle {
                                anchors.top: parent.top
                                anchors.right: parent.right
                                anchors.topMargin: 8
                                anchors.rightMargin: 8
                                width: 22; height: 22; radius: 11
                                color: dismissMouse.containsMouse ? drawer.pillHover : drawer.badgeBg

                                IconText {
                                    anchors.centerIn: parent
                                    text: "\uE5CD"
                                    font.pixelSize: 12
                                    color: dismissMouse.containsMouse ? drawer.ink : drawer.muted
                                }
                                MouseArea {
                                    id: dismissMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: if (notifView.store) notifView.store.dismissOne(notifCard.modelData)
                                }
                            }
                        }
                    }
                }
            }

            Column {
                anchors.centerIn: parent
                spacing: 6
                visible: notifView.pending.length === 0

                IconText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.notifSilenced ? "\uE7F6" : "\uE7F4"
                    font.pixelSize: 28
                    color: root.notifSilenced ? "#F59E0B" : drawer.subMuted
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    textFormat: Text.PlainText
                    text: root.notifSilenced ? "Do Not Disturb is active" : "All caught up"
                    color: drawer.ink
                    font.family: "Adwaita Sans"
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    textFormat: Text.PlainText
                    text: "New alerts will appear here"
                    color: drawer.subMuted
                    font.family: "Adwaita Sans"
                    font.pixelSize: 11
                }
            }
        }
    }
}
