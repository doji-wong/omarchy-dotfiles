import QtQuick
import qs.Commons as Commons

WidgetCard {
  id: root

  property string clockStyle: "analog" // "analog" | "digital" | "hybrid"
  property color accentColor: inkColor
  property bool useBrandColors: false
  readonly property color brandAccentColor: "#FF9F0A"
  showAmbientGlow: useBrandColors
  ambientGlowColor: brandAccentColor
  property date now: new Date()
  property color mutedColor: Qt.rgba(1.0, 1.0, 1.0, 0.72)
  property color dialFaceColor: Qt.rgba(1.0, 1.0, 1.0, 0.14)
  property color dialRingColor: Qt.rgba(1.0, 1.0, 1.0, 0.28)
  property color capCenterColor: Qt.rgba(0, 0, 0, 0.25)
  property color pillBgColor: Qt.rgba(1.0, 1.0, 1.0, 0.22)
  property color pillBorderColor: Qt.rgba(1.0, 1.0, 1.0, 0.38)

  readonly property var sfProFamilies: ["SF Pro Display", "SF Pro Text", "SF Pro", "San Francisco", "Adwaita Sans"]
  readonly property var sfRoundedFamilies: ["SF Pro Rounded", "SF Compact Rounded", "SF Rounded", "SF Pro Display", "SF Pro", "San Francisco", "Adwaita Sans"]

  function resolveFontFamily(candidates, fallback) {
    var available = Qt.fontFamilies()
    for (var i = 0; i < candidates.length; i++) {
      if (available.indexOf(candidates[i]) !== -1) return candidates[i]
    }
    return fallback
  }

  readonly property string sfProFont: resolveFontFamily(sfProFamilies, "Adwaita Sans")
  readonly property string sfRoundedFont: resolveFontFamily(sfRoundedFamilies, "Adwaita Sans")
  readonly property string sfCanvasFontStack: '"' + sfRoundedFont + '", "SF Pro Rounded", "SF Compact Rounded", "SF Rounded", "SF Pro Display", "SF Pro Text", "SF Pro", "San Francisco", "Adwaita Sans", sans-serif'

  signal styleCycleRequested()

  function cssRgba(c, alpha) {
    return "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + "," + alpha + ")"
  }

  function repaintVisibleCanvases() {
    if (analogDial.visible) analogDial.requestPaint()
    if (digitalTickRing.visible) digitalTickRing.requestPaint()
    if (hybridDial.visible) hybridDial.requestPaint()
  }

  onAccentColorChanged: repaintVisibleCanvases()
  onInkColorChanged: repaintVisibleCanvases()
  onUseBrandColorsChanged: repaintVisibleCanvases()
  onDialFaceColorChanged: repaintVisibleCanvases()
  onDialRingColorChanged: repaintVisibleCanvases()
  onSChanged: repaintVisibleCanvases()
  onSFitChanged: repaintVisibleCanvases()
  onCardWidthChanged: repaintVisibleCanvases()
  onCardHeightChanged: repaintVisibleCanvases()

  baseWidth: clockStyle === "hybrid" ? 344 : 180
  baseHeight: 180
  baseRadius: clockStyle === "digital" ? 36 : 24

  readonly property var activeLocale: Qt.locale(Commons.I18n.formatLocale)
  readonly property int hours24: now.getHours()
  readonly property int hours12: (hours24 % 12) === 0 ? 12 : (hours24 % 12)
  readonly property int minutes: now.getMinutes()
  readonly property int seconds: now.getSeconds()
  readonly property string amPm: hours24 >= 12 ? "PM" : "AM"

  function pad2(n) {
    return n < 10 ? "0" + n : String(n)
  }

  // Epoch-aligned 1-second timer to avoid DST drift.
  Timer {
    id: tickTimer
    interval: 1000
    repeat: false
    function arm() {
      var ms = Date.now()
      interval = Math.max(50, 1000 - (ms % 1000))
      restart()
    }
    onTriggered: root.updateClock()
  }

  function updateClock() {
    if (!visible) return
    now = new Date()
    if (analogDial.visible) analogDial.requestPaint()
    if (digitalTickRing.visible) digitalTickRing.requestPaint()
    if (hybridDial.visible) hybridDial.requestPaint()
    tickTimer.arm()
  }

  onVisibleChanged: {
    if (visible) updateClock()
    else tickTimer.stop()
  }
  Component.onCompleted: updateClock()

  onClockStyleChanged: {
    if (analogDial.visible) analogDial.requestPaint()
    if (digitalTickRing.visible) digitalTickRing.requestPaint()
    if (hybridDial.visible) hybridDial.requestPaint()
  }

  function paintAnalogDial(ctx, w, h, compact) {
    ctx.clearRect(0, 0, w, h)
    var s = Math.min(w, h) / (compact ? 132.0 : 152.0)
    var cx = w / 2
    var cy = h / 2
    var r = Math.min(cx, cy) - 2 * s

    // Translucent Liquid Glass dial face.
    ctx.beginPath()
    ctx.arc(cx, cy, r, 0, Math.PI * 2)
    ctx.fillStyle = root.cssRgba(root.dialFaceColor, root.dialFaceColor.a)
    ctx.fill()
    ctx.lineWidth = Math.max(0.8, 1 * s)
    ctx.strokeStyle = root.cssRgba(root.dialRingColor, root.dialRingColor.a)
    ctx.stroke()

    // 60 minute/second ticks.
    for (var i = 0; i < 60; i++) {
      var ang = (i * 6 - 90) * Math.PI / 180
      var isHour = (i % 5 === 0)
      var innerR = r - (isHour ? (compact ? 7 : 9) : (compact ? 4 : 5)) * s
      var outerR = r - 3 * s
      ctx.beginPath()
      ctx.moveTo(cx + Math.cos(ang) * innerR, cy + Math.sin(ang) * innerR)
      ctx.lineTo(cx + Math.cos(ang) * outerR, cy + Math.sin(ang) * outerR)
      ctx.lineWidth = isHour ? Math.max(1.0, (compact ? 1.5 : 1.8) * s) : Math.max(0.8, 1 * s)
      ctx.strokeStyle = isHour ? root.cssRgba(root.inkColor, 0.85) : root.cssRgba(root.inkColor, 0.34)
      ctx.stroke()
    }

    // Hour numerals.
    ctx.fillStyle = root.cssRgba(root.inkColor, 0.94)
    ctx.textAlign = "center"
    ctx.textBaseline = "middle"
    ctx.font = "600 " + Math.round((compact ? 10 : 13) * s) + "px " + root.sfCanvasFontStack
    var numR = r - (compact ? 16 : 21) * s
    for (var n = 1; n <= 12; n++) {
      if (compact && (n % 3 !== 0)) continue
      var nAng = (n * 30 - 90) * Math.PI / 180
      ctx.fillText(String(n), cx + Math.cos(nAng) * numR, cy + Math.sin(nAng) * numR + 0.5)
    }

    // Hand angles.
    var secVal = root.seconds
    var minVal = root.minutes + secVal / 60.0
    var hourVal = (root.hours24 % 12) + minVal / 60.0

    var hourAng = (hourVal * 30 - 90) * Math.PI / 180
    var minAng = (minVal * 6 - 90) * Math.PI / 180
    var secAng = (secVal * 6 - 90) * Math.PI / 180

    // Hour hand.
    ctx.save()
    ctx.beginPath()
    ctx.lineCap = "round"
    ctx.lineWidth = Math.max(2.0, (compact ? 3.0 : 3.8) * s)
    ctx.strokeStyle = root.cssRgba(root.inkColor, 0.95)
    ctx.moveTo(cx - Math.cos(hourAng) * 6 * s, cy - Math.sin(hourAng) * 6 * s)
    ctx.lineTo(cx + Math.cos(hourAng) * (r * 0.50), cy + Math.sin(hourAng) * (r * 0.50))
    ctx.stroke()
    ctx.restore()

    // Minute hand.
    ctx.save()
    ctx.beginPath()
    ctx.lineCap = "round"
    ctx.lineWidth = Math.max(1.5, (compact ? 2.2 : 2.6) * s)
    ctx.strokeStyle = root.cssRgba(root.inkColor, 0.95)
    ctx.moveTo(cx - Math.cos(minAng) * 8 * s, cy - Math.sin(minAng) * 8 * s)
    ctx.lineTo(cx + Math.cos(minAng) * (r * 0.74), cy + Math.sin(minAng) * (r * 0.74))
    ctx.stroke()
    ctx.restore()

    // Second hand.
    ctx.save()
    ctx.beginPath()
    ctx.lineCap = "round"
    ctx.lineWidth = Math.max(1.0, 1.4 * s)
    ctx.strokeStyle = root.useBrandColors
      ? root.cssRgba(root.brandAccentColor, 0.96)
      : root.cssRgba(root.accentColor, 0.75)
    ctx.moveTo(cx - Math.cos(secAng) * 11 * s, cy - Math.sin(secAng) * 11 * s)
    ctx.lineTo(cx + Math.cos(secAng) * (r * 0.82), cy + Math.sin(secAng) * (r * 0.82))
    ctx.stroke()
    ctx.restore()

    // Center cap.
    ctx.beginPath()
    ctx.arc(cx, cy, (compact ? 3.2 : 4) * s, 0, Math.PI * 2)
    ctx.fillStyle = root.useBrandColors
      ? root.cssRgba(root.brandAccentColor, 1.0)
      : root.cssRgba(root.accentColor, 1.0)
    ctx.fill()
    ctx.beginPath()
    ctx.arc(cx, cy, (compact ? 1.3 : 1.6) * s, 0, Math.PI * 2)
    ctx.fillStyle = root.cssRgba(root.capCenterColor, root.capCenterColor.a)
    ctx.fill()
  }

  // 1. Classic Analog layout
  Canvas {
    id: analogDial
    visible: root.clockStyle === "analog"
    anchors.centerIn: parent
    readonly property int dialSide: Math.max(80, Math.round(Math.min(parent.width, parent.height) - 28 * root.sFit))
    width: dialSide
    height: dialSide
    onWidthChanged: if (visible) requestPaint()
    onHeightChanged: if (visible) requestPaint()
    onPaint: {
      var ctx = getContext("2d")
      root.paintAnalogDial(ctx, width, height, false)
    }
    Component.onCompleted: requestPaint()
  }

  function paintRoundedTickRing(ctx, w, h) {
    ctx.clearRect(0, 0, w, h)
    var s = root.sFit
    var pad = 10 * s
    var W = w - 2 * pad
    var H = h - 2 * pad
    var R = Math.max(4 * s, Math.min(W / 2 - 1, H / 2 - 1, root.cardRadius - pad))
    var x0 = pad
    var y0 = pad
    var x1 = pad + W
    var y1 = pad + H
    var cx = w / 2

    var sTopHalf = W / 2 - R
    var sArc = 0.5 * Math.PI * R
    var sSide = H - 2 * R
    var sBottom = W - 2 * R
    var L = 2 * sBottom + 2 * sSide + 4 * sArc

    var tickLen = 8.5 * s
    ctx.lineCap = "round"
    ctx.lineWidth = Math.max(1.2, 2.0 * s)

    for (var i = 0; i < 60; i++) {
      var d = (i / 60.0) * L
      var px = 0
      var py = 0
      var nx = 0
      var ny = 0

      if (d < sTopHalf) {
        px = cx + d
        py = y0
        nx = 0; ny = 1
      } else if ((d -= sTopHalf) < sArc) {
        var t1 = -Math.PI / 2 + d / R
        px = (x1 - R) + R * Math.cos(t1)
        py = (y0 + R) + R * Math.sin(t1)
        nx = -Math.cos(t1); ny = -Math.sin(t1)
      } else if ((d -= sArc) < sSide) {
        px = x1
        py = y0 + R + d
        nx = -1; ny = 0
      } else if ((d -= sSide) < sArc) {
        var t2 = d / R
        px = (x1 - R) + R * Math.cos(t2)
        py = (y1 - R) + R * Math.sin(t2)
        nx = -Math.cos(t2); ny = -Math.sin(t2)
      } else if ((d -= sArc) < sBottom) {
        px = x1 - R - d
        py = y1
        nx = 0; ny = -1
      } else if ((d -= sBottom) < sArc) {
        var t3 = Math.PI / 2 + d / R
        px = (x0 + R) + R * Math.cos(t3)
        py = (y1 - R) + R * Math.sin(t3)
        nx = -Math.cos(t3); ny = -Math.sin(t3)
      } else if ((d -= sArc) < sSide) {
        px = x0
        py = y1 - R - d
        nx = 1; ny = 0
      } else if ((d -= sSide) < sArc) {
        var t4 = Math.PI + d / R
        px = (x0 + R) + R * Math.cos(t4)
        py = (y0 + R) + R * Math.sin(t4)
        nx = -Math.cos(t4); ny = -Math.sin(t4)
      } else {
        d -= sArc
        px = x0 + R + d
        py = y0
        nx = 0; ny = 1
      }

      ctx.beginPath()
      ctx.moveTo(px, py)
      ctx.lineTo(px + nx * tickLen, py + ny * tickLen)
      ctx.strokeStyle = i <= root.seconds
        ? (root.useBrandColors ? root.cssRgba(root.brandAccentColor, 0.96) : root.cssRgba(root.accentColor, 0.94))
        : root.cssRgba(root.inkColor, 0.26)
      ctx.stroke()
    }
  }

  // 2. Digital layout (rounded-square perimeter ticks + bold centered time)
  Item {
    id: digitalLayout
    visible: root.clockStyle === "digital"
    anchors.fill: parent

    Canvas {
      id: digitalTickRing
      anchors.fill: parent
      onWidthChanged: if (visible) requestPaint()
      onHeightChanged: if (visible) requestPaint()
      onPaint: {
        var ctx = getContext("2d")
        root.paintRoundedTickRing(ctx, width, height)
      }
      Component.onCompleted: requestPaint()
    }

    Text {
      anchors.centerIn: parent
      width: parent.width - Math.round(54 * root.sFit)
      textFormat: Text.PlainText
      text: root.hours12 + ":" + root.pad2(root.minutes)
      color: root.inkColor
      font.family: root.sfRoundedFont
      font.pixelSize: Math.round(44 * root.sFit)
      minimumPixelSize: Math.round(20 * root.sFit)
      fontSizeMode: Text.Fit
      font.weight: Font.Black
      font.letterSpacing: -1.0 * root.sFit
      font.features: ({ "tnum": 1 })
      horizontalAlignment: Text.AlignHCenter
      verticalAlignment: Text.AlignVCenter
    }
  }

  // 3. Hybrid layout (Compact Analog + Digital)
  Row {
    id: hybridLayout
    visible: root.clockStyle === "hybrid"
    anchors.centerIn: parent
    spacing: Math.round(14 * root.sFit)

    Canvas {
      id: hybridDial
      readonly property int dialSide: Math.max(64, Math.round(Math.min(132 * root.sFit, root.height - 32 * root.sFit, root.width * 0.45)))
      width: dialSide
      height: dialSide
      anchors.verticalCenter: parent.verticalCenter
      onWidthChanged: if (visible) requestPaint()
      onHeightChanged: if (visible) requestPaint()
      onPaint: {
        var ctx = getContext("2d")
        root.paintAnalogDial(ctx, width, height, true)
      }
      Component.onCompleted: requestPaint()
    }

    Column {
      anchors.verticalCenter: parent.verticalCenter
      spacing: Math.round(3 * root.sFit)
      width: Math.max(84, Math.round(root.width - hybridDial.width - 46 * root.sFit))

      Text {
        textFormat: Text.PlainText
        text: root.activeLocale.standaloneDayName(root.now.getDay(), Locale.ShortFormat).toUpperCase()
        color: Qt.rgba(root.inkColor.r, root.inkColor.g, root.inkColor.b, 0.78)
        font.family: root.sfProFont
        font.pixelSize: Math.round(11 * root.sFit)
        font.weight: Font.Bold
        font.letterSpacing: 0.8 * root.sFit
      }

      Text {
        textFormat: Text.PlainText
        text: root.pad2(root.hours24) + ":" + root.pad2(root.minutes)
        color: root.inkColor
        font.family: root.sfRoundedFont
        font.pixelSize: Math.round(30 * root.sFit)
        font.weight: Font.Bold
        font.letterSpacing: -0.6 * root.sFit
        font.features: ({ "tnum": 1 })
      }

      Text {
        textFormat: Text.PlainText
        text: ":" + root.pad2(root.seconds) + "  " + root.amPm
        color: root.mutedColor
        font.family: root.sfRoundedFont
        font.pixelSize: Math.round(12 * root.sFit)
        font.weight: Font.DemiBold
        font.features: ({ "tnum": 1 })
      }

      Text {
        textFormat: Text.PlainText
        text: root.activeLocale.standaloneMonthName(root.now.getMonth(), Locale.ShortFormat)
          + " " + root.now.getDate()
        color: Qt.rgba(root.mutedColor.r, root.mutedColor.g, root.mutedColor.b, 0.9)
        font.family: root.sfProFont
        font.pixelSize: Math.round(11 * root.sFit)
        font.weight: Font.Medium
      }
    }
  }

  // Subtle hover pill to cycle clock styles with one click.
  Rectangle {
    id: stylePill
    anchors.top: parent.top
    anchors.right: parent.right
    anchors.topMargin: 10
    anchors.rightMargin: 10
    width: styleLabel.implicitWidth + 14
    height: 20
    radius: 10
    color: root.pillBgColor
    border.width: 1
    border.color: root.pillBorderColor
    opacity: (root.hovered || pillArea.containsMouse) && !root.dragging && !root.resizing ? 1.0 : 0.0
    visible: opacity > 0.01

    Behavior on opacity { NumberAnimation { duration: 140 } }

    Text {
      id: styleLabel
      anchors.centerIn: parent
      textFormat: Text.PlainText
      text: root.clockStyle === "analog" ? "Analog" : (root.clockStyle === "digital" ? "Digital" : "Hybrid")
      color: root.inkColor
      font.family: root.sfProFont
      font.pixelSize: 10
      font.weight: Font.DemiBold
    }

    MouseArea {
      id: pillArea
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: root.styleCycleRequested()
    }
  }
}
