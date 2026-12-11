import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons

// Click-through per-monitor Wayland overlay rendering Aspi's animated orange cursor,
// trail, highlight box, and shimmer step/thinking status badge.
Item {
  id: overlayRoot

  property var service: null

  Variants {
    model: Quickshell.screens

    PanelWindow {
      id: win
      required property var modelData
      screen: modelData
      color: "transparent"

      readonly property var hyprMon: {
        var list = Hyprland.monitors.values
        for (var i = 0; i < list.length; i++) {
          if (list[i].name === win.screen.name) return list[i]
        }
        return null
      }
      readonly property real monX: hyprMon ? hyprMon.x : 0
      readonly property real monY: hyprMon ? hyprMon.y : 0
      readonly property real monW: {
        if (win.screen && win.screen.width > 0) return win.screen.width
        if (!hyprMon) return 1920
        var scale = (hyprMon.scale && hyprMon.scale > 0) ? hyprMon.scale : 1.0
        var transform = (hyprMon.lastIpcObject && hyprMon.lastIpcObject.transform !== undefined) ? Number(hyprMon.lastIpcObject.transform) : 0
        return ((transform % 2) === 1 ? hyprMon.height : hyprMon.width) / scale
      }
      readonly property real monH: {
        if (win.screen && win.screen.height > 0) return win.screen.height
        if (!hyprMon) return 1080
        var scale = (hyprMon.scale && hyprMon.scale > 0) ? hyprMon.scale : 1.0
        var transform = (hyprMon.lastIpcObject && hyprMon.lastIpcObject.transform !== undefined) ? Number(hyprMon.lastIpcObject.transform) : 0
        return ((transform % 2) === 1 ? hyprMon.width : hyprMon.height) / scale
      }
      readonly property bool cursorOnThisScreen: !!(overlayRoot.service
        && overlayRoot.service.cursorX >= monX
        && overlayRoot.service.cursorX < monX + monW
        && overlayRoot.service.cursorY >= monY
        && overlayRoot.service.cursorY < monY + monH)

      readonly property bool active: !!(overlayRoot.service && overlayRoot.service.cursorVisible && cursorOnThisScreen)
      visible: active || !!(overlayRoot.service && overlayRoot.service.highlightVisible)

      WlrLayershell.namespace: "aspi-cursor-overlay"
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
      exclusionMode: ExclusionMode.Ignore

      anchors {
        top: true
        bottom: true
        left: true
        right: true
      }

      // Empty region mask makes the entire cursor overlay 100% click-through.
      mask: Region {}

      property real targetLocalX: overlayRoot.service ? (overlayRoot.service.cursorX - win.monX) : 0
      property real targetLocalY: overlayRoot.service ? (overlayRoot.service.cursorY - win.monY) : 0
      property real renderX: targetLocalX
      property real renderY: targetLocalY
      property var trailPoints: []
      property real shimmerPhase: 0
      property real pulsePhase: 0

      Behavior on renderX {
        NumberAnimation {
          duration: Style.duration(260)
          easing.type: Easing.OutCubic
        }
      }

      Behavior on renderY {
        NumberAnimation {
          duration: Style.duration(260)
          easing.type: Easing.OutCubic
        }
      }

      Timer {
        interval: 24
        running: win.active
        repeat: true
        onTriggered: {
          win.shimmerPhase = (win.shimmerPhase + 0.045) % 1.0
          win.pulsePhase = (win.pulsePhase + 0.08) % (Math.PI * 2)
          var pts = win.trailPoints.slice()
          pts.push({ x: win.renderX, y: win.renderY })
          if (pts.length > 14) pts.shift()
          win.trailPoints = pts
          cursorCanvas.requestPaint()
        }
      }

      // Window highlight glow rectangle when Aspi highlights a target window
      Rectangle {
        visible: !!(overlayRoot.service && overlayRoot.service.highlightVisible)
        x: overlayRoot.service ? (overlayRoot.service.highlightX - win.monX) : 0
        y: overlayRoot.service ? (overlayRoot.service.highlightY - win.monY) : 0
        width: overlayRoot.service ? overlayRoot.service.highlightW : 0
        height: overlayRoot.service ? overlayRoot.service.highlightH : 0
        radius: 10
        color: Qt.rgba(1.0, 0.415, 0.0, 0.08)
        border.width: 2.5
        border.color: overlayRoot.service ? overlayRoot.service.cursorColor : "#FF6A00"
      }

      Canvas {
        id: cursorCanvas
        anchors.fill: parent
        renderStrategy: Canvas.Cooperative

        onPaint: {
          var ctx = getContext("2d")
          ctx.clearRect(0, 0, width, height)
          if (!win.active) return

          var accent = overlayRoot.service.cursorColor || "#FF6A00"
          var glyph = overlayRoot.service.cursorGlyph || "arrow"
          var pts = win.trailPoints

          // Smooth glowing cursor trail
          if (pts.length > 2) {
            for (var i = 1; i < pts.length; i++) {
              var frac = i / pts.length
              ctx.beginPath()
              ctx.moveTo(pts[i - 1].x, pts[i - 1].y)
              ctx.lineTo(pts[i].x, pts[i].y)
              ctx.strokeStyle = accent
              ctx.globalAlpha = frac * 0.32
              ctx.lineWidth = 1.2 + frac * 3.0
              ctx.lineCap = "round"
              ctx.stroke()
            }
          }

          ctx.save()
          ctx.globalAlpha = 1.0
          ctx.translate(win.renderX, win.renderY)

          if (glyph === "spinner") {
            // Animated thinking ring
            ctx.beginPath()
            ctx.arc(0, 0, 11, win.pulsePhase, win.pulsePhase + Math.PI * 1.35)
            ctx.strokeStyle = accent
            ctx.lineWidth = 3.2
            ctx.lineCap = "round"
            ctx.stroke()
            ctx.beginPath()
            ctx.arc(0, 0, 4, 0, Math.PI * 2)
            ctx.fillStyle = "#FFFFFF"
            ctx.fill()
          } else if (glyph === "caret") {
            // Text typing caret
            ctx.fillStyle = accent
            ctx.fillRect(-1.5, -11, 3, 22)
            ctx.fillRect(-5, -11, 10, 2)
            ctx.fillRect(-5, 9, 10, 2)
          } else {
            // Signature Aspi orange pointer arrow with crisp white outline
            ctx.beginPath()
            ctx.moveTo(0, 0)
            ctx.lineTo(0, 22)
            ctx.lineTo(5.8, 17.2)
            ctx.lineTo(10.2, 25.5)
            ctx.lineTo(13.8, 23.6)
            ctx.lineTo(9.4, 15.2)
            ctx.lineTo(16.8, 15.0)
            ctx.closePath()
            ctx.fillStyle = accent
            ctx.fill()
            ctx.lineWidth = 1.8
            ctx.strokeStyle = "#FFFFFF"
            ctx.lineJoin = "round"
            ctx.stroke()
          }
          ctx.restore()
        }
      }

      // Aspi name + live status pill beside cursor
      Rectangle {
        id: badge
        readonly property string labelText: {
          var raw = overlayRoot.service ? (overlayRoot.service.cursorStatus || overlayRoot.service.cursorName || "Aspi") : "Aspi"
          return String(raw).replace(/\s+/g, " ").trim()
        }
        visible: win.active && labelText.length > 0
        x: Math.min(Math.max(12, win.renderX + 18), win.width - width - 12)
        y: Math.min(Math.max(12, win.renderY + 18), win.height - height - 12)
        height: 28
        width: Math.min(340, badgeText.implicitWidth + 22)
        radius: 14
        clip: true
        color: overlayRoot.service && overlayRoot.service.cursorFailed
          ? "#C83214"
          : (overlayRoot.service ? overlayRoot.service.cursorColor : "#FF6A00")
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.35)

        Text {
          id: badgeText
          anchors.centerIn: parent
          width: Math.min(implicitWidth, 316)
          maximumLineCount: 1
          elide: Text.ElideRight
          textFormat: Text.PlainText
          text: badge.labelText
          color: "#FFFFFF"
          font.pixelSize: 12
          font.weight: Font.DemiBold
        }
      }
    }
  }
}
