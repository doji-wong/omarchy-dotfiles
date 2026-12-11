import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.Commons

// "Want a next move?" floating follow-up suggestion card after multi-step Aspi runs.
PanelWindow {
  id: followWin

  property var service: null
  property bool shown: false
  property string summaryText: ""
  property var actionsModel: []

  visible: shown && actionsModel.length > 0
  color: "transparent"

  WlrLayershell.namespace: "aspi-follow-up"
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
  exclusionMode: ExclusionMode.Ignore

  anchors {
    bottom: true
    right: true
  }
  margins {
    bottom: 24
    right: 22
  }
  implicitWidth: 340
  implicitHeight: contentCol.implicitHeight + 28

  function present(actions, summary) {
    if (!actions || !actions.length) return
    actionsModel = actions.slice(0, 4)
    summaryText = String(summary || "")
    shown = true
    hideTimer.restart()
  }

  function dismiss() {
    hideTimer.stop()
    shown = false
  }

  Timer {
    id: hideTimer
    interval: 16000
    onTriggered: followWin.shown = false
  }

  Rectangle {
    anchors.fill: parent
    radius: 14
    color: "#1B1918"
    border.width: 1
    border.color: Qt.rgba(1, 1, 1, 0.16)

    ColumnLayout {
      id: contentCol
      anchors.fill: parent
      anchors.margins: 14
      spacing: 8

      RowLayout {
        Layout.fillWidth: true
        Text {
          Layout.fillWidth: true
          textFormat: Text.PlainText
          text: "Want a next move?"
          color: "#FFFFFF"
          font.pixelSize: 13
          font.weight: Font.Bold
        }
        Text {
          textFormat: Text.PlainText
          text: "✕"
          color: "#AFA69E"
          font.pixelSize: 12
          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: followWin.dismiss()
          }
        }
      }

      Text {
        visible: followWin.summaryText.length > 0
        Layout.fillWidth: true
        textFormat: Text.PlainText
        text: followWin.summaryText
        color: "#AFA69E"
        font.pixelSize: 12
        maximumLineCount: 2
        elide: Text.ElideRight
        wrapMode: Text.Wrap
      }

      Repeater {
        model: followWin.actionsModel

        Rectangle {
          required property var modelData
          Layout.fillWidth: true
          height: 32
          radius: 8
          color: itemMa.containsMouse ? "#FF6A00" : "#2A2624"

          Text {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            textFormat: Text.PlainText
            text: String(modelData.title || "")
            color: "#FFFFFF"
            font.pixelSize: 13
            font.weight: Font.Medium
            elide: Text.ElideRight
          }

          MouseArea {
            id: itemMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              var prompt = String(modelData.prompt || "")
              followWin.dismiss()
              if (prompt && followWin.service) followWin.service.submitPrompt(prompt)
            }
          }
        }
      }
    }
  }
}
