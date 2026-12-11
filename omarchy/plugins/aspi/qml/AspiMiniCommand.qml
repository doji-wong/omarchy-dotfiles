import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons

// Compact floating orange "Ask Aspi..." pill matching the original macOS MiniAgentCommandController:
// 32px tall, 106px min width (grows dynamically as you type up to 520px), borderless #FF6A00,
// pure text with no dot or gear clutter (Ctrl+, opens Control Panel).
PanelWindow {
  id: miniWin

  property var service: null
  property bool shown: false
  property real anchorX: -1
  property real anchorY: -1
  property bool hasPointer: false
  property bool animateFollow: false

  visible: shown
  color: "transparent"

  WlrLayershell.namespace: "aspi-mini-command"
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.keyboardFocus: shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
  exclusionMode: ExclusionMode.Ignore

  anchors {
    top: true
    bottom: true
    left: true
    right: true
  }

  function applyPointerPosition(globalX, globalY, snap) {
    if (!service || !service.resolveCursorTarget) return
    var target = service.resolveCursorTarget(globalX, globalY)
    if (target.matched) {
      var switchedScreen = !!(target.screen && miniWin.screen !== target.screen)
      if (snap || switchedScreen) animateFollow = false
      if (switchedScreen) miniWin.screen = target.screen
      anchorX = target.localX
      anchorY = target.localY
      hasPointer = true
      if (switchedScreen && !snap) {
        Qt.callLater(function() { if (miniWin.shown) miniWin.animateFollow = true })
      }
    } else {
      anchorX = -1
      anchorY = -1
      hasPointer = false
    }
  }

  function openNearCursor(globalX, globalY) {
    animateFollow = false
    applyPointerPosition(globalX, globalY, true)
    shown = true
    Qt.callLater(function() {
      inputField.forceActiveFocus()
      inputField.selectAll()
      if (miniWin.shown) miniWin.animateFollow = true
    })
  }

  function close() {
    shown = false
    animateFollow = false
    hasPointer = false
    inputField.text = ""
  }

  function pollCursorNow() {
    if (!cursorProc.running) {
      cursorProc.command = ["hyprctl", "cursorpos", "-j"]
      cursorProc.running = true
    }
  }

  Timer {
    id: followTimer
    interval: 50
    running: miniWin.shown
    repeat: true
    onTriggered: miniWin.pollCursorNow()
  }

  Process {
    id: cursorProc
    stdout: StdioCollector {
      onStreamFinished: {
        if (!miniWin.shown) return
        try {
          var pos = JSON.parse(text || "{}")
          if (pos && pos.x !== undefined && pos.y !== undefined) {
            var gx = Number(pos.x)
            var gy = Number(pos.y)
            if (miniWin.service && miniWin.service.recordPointer) {
              miniWin.service.recordPointer(gx, gy)
            }
            miniWin.applyPointerPosition(gx, gy, false)
          }
        } catch (e) {}
      }
    }
  }

  // Click outside to dismiss
  MouseArea {
    anchors.fill: parent
    onClicked: miniWin.close()
  }

  // Hidden text measurer matching MiniCommandLayout.desiredBubbleWidth()
  Text {
    id: textMeasure
    visible: false
    textFormat: Text.PlainText
    text: inputField.text.length > 0 ? inputField.text : "Ask Aspi..."
    font.pixelSize: 14
    font.weight: Font.Medium
  }

  // Compact orange pill (MiniCommandLayout: height=32, radius=15, minWidth=106, maxWidth=520, padding=12)
  Rectangle {
    id: bubble
    readonly property int extraStopWidth: (miniWin.service && miniWin.service.activeRun) ? 48 : 0
    readonly property int desiredWidth: Math.max(106, Math.min(520, Math.ceil(textMeasure.implicitWidth) + 28 + extraStopWidth))
    width: desiredWidth
    height: 32
    radius: 15
    color: "#FF6A00"
    border.width: 0

    Behavior on width { NumberAnimation { duration: Style.duration(90); easing.type: Easing.OutCubic } }

    readonly property real surfaceW: miniWin.width > 0 ? miniWin.width : (miniWin.screen ? miniWin.screen.width : 1920)
    readonly property real surfaceH: miniWin.height > 0 ? miniWin.height : (miniWin.screen ? miniWin.screen.height : 1080)

    x: {
      if (miniWin.hasPointer && miniWin.anchorX >= 0)
        return Math.min(Math.max(10, miniWin.anchorX + 6), Math.max(10, surfaceW - width - 10))
      return Math.round((surfaceW - width) / 2)
    }
    y: {
      if (miniWin.hasPointer && miniWin.anchorY >= 0)
        return Math.min(Math.max(10, miniWin.anchorY + 8), Math.max(10, surfaceH - height - 10))
      return Math.round(surfaceH * 0.28)
    }

    Behavior on x { enabled: miniWin.animateFollow; NumberAnimation { duration: Style.duration(80); easing.type: Easing.OutCubic } }
    Behavior on y { enabled: miniWin.animateFollow; NumberAnimation { duration: Style.duration(80); easing.type: Easing.OutCubic } }

    // Subtle ambient floating motion matching applyFloatingLoop()
    property real floatOffset: 0
    transform: Translate { y: bubble.floatOffset }
    SequentialAnimation on floatOffset {
      running: miniWin.shown
      loops: Animation.Infinite
      NumberAnimation { from: -1.5; to: 2.0; duration: 2600; easing.type: Easing.InOutSine }
      NumberAnimation { from: 2.0; to: -1.5; duration: 2600; easing.type: Easing.InOutSine }
    }

    opacity: miniWin.shown ? 1.0 : 0.0
    scale: miniWin.shown ? 1.0 : 0.96
    Behavior on opacity { NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic } }

    // Absorb clicks inside pill
    MouseArea { anchors.fill: parent }

    RowLayout {
      anchors.fill: parent
      anchors.leftMargin: 12
      anchors.rightMargin: 12
      spacing: 6

      TextInput {
        id: inputField
        Layout.fillWidth: true
        color: "#FFFFFF"
        selectionColor: Qt.rgba(1, 1, 1, 0.28)
        selectedTextColor: "#FFFFFF"
        font.pixelSize: 14
        font.weight: Font.Medium
        clip: true

        Text {
          anchors.verticalCenter: parent.verticalCenter
          visible: !inputField.text
          textFormat: Text.PlainText
          text: "Ask Aspi..."
          color: Qt.rgba(1, 1, 1, 0.72)
          font: inputField.font
        }

        Keys.onEscapePressed: miniWin.close()
        Keys.onPressed: function(event) {
          if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_Comma) {
            event.accepted = true
            miniWin.close()
            if (miniWin.service) miniWin.service.openControlPanel()
          }
        }
        Keys.onReturnPressed: {
          var q = inputField.text.trim()
          if (!q || !miniWin.service) return
          miniWin.service.submitPrompt(q)
          miniWin.close()
        }
      }

      Rectangle {
        visible: !!(miniWin.service && miniWin.service.activeRun)
        width: 42
        height: 20
        radius: 10
        color: Qt.rgba(0, 0, 0, 0.24)

        Text {
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: "Stop"
          color: "#FFFFFF"
          font.pixelSize: 11
          font.weight: Font.Bold
        }

        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: if (miniWin.service) miniWin.service.cancelActiveRun()
        }
      }
    }
  }
}
