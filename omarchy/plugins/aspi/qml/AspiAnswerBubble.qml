import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons

// Floating orange Answer Bubble matching Aspi's original macOS AgentAnswerBubbleController:
// solid #FF6A00 pill-soft bubble, crisp white 14px medium text, hover-only close button.
PanelWindow {
  id: bubbleWin

  property var service: null
  property bool shown: false
  property string titleText: "Aspi"
  property string bodyText: ""
  property bool isError: false
  property bool hovered: false
  property real anchorX: -1
  property real anchorY: -1
  property bool animateFollow: false
  // Live mode: the answer streams in while the agent works.
  property bool busy: false
  property string statusText: ""
  property int elapsedSeconds: 0

  function formatElapsed(sec) {
    var s = Math.max(0, Math.floor(sec))
    var h = Math.floor(s / 3600)
    var m = Math.floor((s % 3600) / 60)
    var rem = s % 60
    if (h > 0) return h + "h " + (m < 10 ? "0" : "") + m + "m"
    if (m > 0) return m + "m " + (rem < 10 ? "0" : "") + rem + "s"
    return rem + "s"
  }

  visible: shown && (bodyText.length > 0 || busy)
  color: "transparent"

  WlrLayershell.namespace: "aspi-answer-bubble"
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
  exclusionMode: ExclusionMode.Ignore

  anchors {
    top: true
    bottom: true
    left: true
    right: true
  }

  // Only the bubble itself receives pointer events; the rest of the screen stays click-through.
  mask: Region {
    item: bubbleWin.visible ? bubbleContainer : null
  }

  function applyPointerPosition(globalX, globalY, snap) {
    if (!service || !service.resolveCursorTarget) return
    var target = service.resolveCursorTarget(globalX, globalY)
    if (!target.matched) return
    var switchedScreen = !!(target.screen && bubbleWin.screen !== target.screen)
    if (snap || switchedScreen) animateFollow = false
    if (switchedScreen) bubbleWin.screen = target.screen
    anchorX = target.localX
    anchorY = target.localY
    if (switchedScreen && !snap) {
      Qt.callLater(function() { if (bubbleWin.shown) bubbleWin.animateFollow = true })
    }
  }

  function seedFromServicePointer() {
    animateFollow = false
    if (service && service.hasLastPointer) {
      applyPointerPosition(service.lastPointerX, service.lastPointerY, true)
    }
  }

  function present(text, title, errorFlag) {
    var next = String(text || "").trim()
    if (!next) return
    // The same summary can arrive twice (cursor finish event + run result): don't re-pop it.
    if (shown && !busy && next === bodyText) {
      autoHideTimer.restart()
      return
    }
    titleText = title || "Aspi"
    bodyText = next
    isError = !!errorFlag
    busy = false
    statusText = ""
    if (!shown) seedFromServicePointer()
    shown = true
    pollCursorNow()
    Qt.callLater(function() { if (bubbleWin.shown) bubbleWin.animateFollow = true })
    autoHideTimer.restart()
  }

  function beginStream(title, status) {
    titleText = title || "Aspi"
    bodyText = ""
    isError = false
    statusText = status || "Thinking..."
    elapsedSeconds = 0
    busy = true
    if (!shown) seedFromServicePointer()
    shown = true
    autoHideTimer.stop()
    pollCursorNow()
    Qt.callLater(function() { if (bubbleWin.shown) bubbleWin.animateFollow = true })
  }

  function updateStream(text, status) {
    if (!busy) return
    if (text !== undefined && text !== null) bodyText = String(text).trim()
    if (status) statusText = status
  }

  function finishStream(text, title, errorFlag) {
    busy = false
    statusText = ""
    isError = !!errorFlag
    var finalText = String(text || "").trim()
    if (finalText) bodyText = finalText
    if (title) titleText = title
    if (!bodyText) {
      shown = false
      return
    }
    shown = true
    autoHideTimer.restart()
  }

  function dismiss() {
    autoHideTimer.stop()
    animateFollow = false
    shown = false
  }

  function pollCursorNow() {
    if (!cursorProc.running) {
      cursorProc.command = ["hyprctl", "cursorpos", "-j"]
      cursorProc.running = true
    }
  }

  Timer {
    id: followTimer
    interval: 70
    running: bubbleWin.visible && !bubbleWin.hovered
    repeat: true
    onTriggered: bubbleWin.pollCursorNow()
  }

  Process {
    id: cursorProc
    stdout: StdioCollector {
      onStreamFinished: {
        if (!bubbleWin.shown || bubbleWin.hovered) return
        try {
          var pos = JSON.parse(text || "{}")
          if (pos && pos.x !== undefined && pos.y !== undefined) {
            var gx = Number(pos.x)
            var gy = Number(pos.y)
            if (bubbleWin.service && bubbleWin.service.recordPointer) {
              bubbleWin.service.recordPointer(gx, gy)
            }
            var hadAnchor = bubbleWin.anchorX >= 0 && bubbleWin.anchorY >= 0
            bubbleWin.applyPointerPosition(gx, gy, !hadAnchor)
            if (!hadAnchor) {
              Qt.callLater(function() { if (bubbleWin.shown) bubbleWin.animateFollow = true })
            }
          }
        } catch (e) {}
      }
    }
  }

  Timer {
    id: elapsedTimer
    interval: 1000
    running: bubbleWin.busy
    repeat: true
    onTriggered: bubbleWin.elapsedSeconds += 1
  }

  Timer {
    id: autoHideTimer
    interval: 9000
    onTriggered: {
      if (!bubbleWin.hovered && !bubbleWin.busy) bubbleWin.shown = false
    }
  }

  Item {
    id: bubbleContainer
    readonly property int cardWidth: Math.max(200, Math.min(380, Math.max(answerMeasure.implicitWidth + 36, statusMeasure.implicitWidth + 52)))
    readonly property int cardHeight: Math.min(360, cardCol.implicitHeight + 24)
    width: cardWidth + 12
    height: cardHeight + 12

    readonly property real surfaceW: bubbleWin.width > 0 ? bubbleWin.width : (bubbleWin.screen ? bubbleWin.screen.width : 1920)
    readonly property real surfaceH: bubbleWin.height > 0 ? bubbleWin.height : (bubbleWin.screen ? bubbleWin.screen.height : 1080)

    x: {
      if (bubbleWin.anchorX >= 0)
        return Math.min(Math.max(14, bubbleWin.anchorX + 16), Math.max(14, surfaceW - width - 14))
      return Math.max(14, surfaceW - width - 20)
    }
    y: {
      if (bubbleWin.anchorY >= 0)
        return Math.min(Math.max(18, bubbleWin.anchorY + (bubbleWin.busy ? 44 : 16)), Math.max(18, surfaceH - height - 18))
      return 64
    }

    Behavior on x { enabled: bubbleWin.animateFollow; NumberAnimation { duration: Style.duration(90); easing.type: Easing.OutCubic } }
    Behavior on y { enabled: bubbleWin.animateFollow; NumberAnimation { duration: Style.duration(90); easing.type: Easing.OutCubic } }

    opacity: bubbleWin.visible ? 1.0 : 0.0
    scale: bubbleWin.visible ? 1.0 : 0.96
    Behavior on opacity { NumberAnimation { duration: Style.duration(150); easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: Style.duration(150); easing.type: Easing.OutCubic } }

    // Hidden single-line text measurers so short replies render as a tight orange pill/bubble.
    Text {
      id: answerMeasure
      visible: false
      textFormat: Text.PlainText
      text: bubbleWin.bodyText
      font.pixelSize: 14
      font.weight: Font.Medium
    }
    Text {
      id: statusMeasure
      visible: false
      textFormat: Text.PlainText
      text: bubbleWin.statusText
      font.pixelSize: 12
      font.weight: Font.Medium
    }

    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      onEntered: {
        bubbleWin.hovered = true
        autoHideTimer.stop()
      }
      onExited: {
        bubbleWin.hovered = false
        if (!bubbleWin.busy) autoHideTimer.restart()
      }
    }

    Rectangle {
      id: bubbleCard
      x: 0
      y: 8
      width: bubbleContainer.cardWidth
      height: bubbleContainer.cardHeight
      radius: 16
      color: bubbleWin.isError ? "#C84200" : "#FF6A00"
      border.width: 1
      border.color: Qt.rgba(1, 1, 1, 0.24)

      ColumnLayout {
        id: cardCol
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        anchors.topMargin: 12
        anchors.bottomMargin: 12
        spacing: 6

        RowLayout {
          Layout.fillWidth: true
          visible: bubbleWin.busy
          spacing: 8

          Rectangle {
            id: busyDot
            width: 8
            height: 8
            radius: 4
            color: "#FFFFFF"

            SequentialAnimation on opacity {
              running: bubbleWin.busy
              loops: Animation.Infinite
              NumberAnimation { to: 0.3; duration: 500; easing.type: Easing.InOutSine }
              NumberAnimation { to: 1.0; duration: 500; easing.type: Easing.InOutSine }
              onRunningChanged: if (!running) busyDot.opacity = 1.0
            }
          }

          Text {
            Layout.fillWidth: true
            textFormat: Text.PlainText
            text: (bubbleWin.statusText || "Thinking...")
              + (bubbleWin.elapsedSeconds >= 2 ? (" · " + bubbleWin.formatElapsed(bubbleWin.elapsedSeconds)) : "")
            color: Qt.rgba(1, 1, 1, 0.88)
            font.pixelSize: 12
            font.weight: Font.Medium
            elide: Text.ElideRight
          }
        }

        Flickable {
          id: answerFlick
          Layout.fillWidth: true
          visible: bubbleWin.bodyText.length > 0
          Layout.preferredHeight: Math.min(310, Math.max(20, answerBody.implicitHeight))
          contentWidth: width
          contentHeight: answerBody.implicitHeight
          clip: true

          Text {
            id: answerBody
            width: parent.width
            onImplicitHeightChanged: {
              if (bubbleWin.busy) answerFlick.contentY = Math.max(0, implicitHeight - answerFlick.height)
            }
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
            text: bubbleWin.bodyText
            color: "#FFFFFF"
            font.pixelSize: 14
            font.weight: Font.Medium
            lineHeight: 1.32
          }
        }
      }
    }

    // Hover-only close button tucked at the top-right corner, matching macOS AgentAnswerBubbleController.
    Rectangle {
      width: 22
      height: 22
      radius: 11
      x: bubbleCard.x + bubbleCard.width - 14
      y: bubbleCard.y - 6
      color: Qt.rgba(0, 0, 0, 0.38)
      border.width: 1
      border.color: Qt.rgba(1, 1, 1, 0.25)
      opacity: bubbleWin.hovered ? 1.0 : 0.0
      visible: opacity > 0.01
      Behavior on opacity { NumberAnimation { duration: Style.duration(120) } }

      Text {
        anchors.centerIn: parent
        textFormat: Text.PlainText
        text: "✕"
        color: "#FFFFFF"
        font.pixelSize: 10
        font.weight: Font.Bold
      }

      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: bubbleWin.dismiss()
      }
    }
  }
}
