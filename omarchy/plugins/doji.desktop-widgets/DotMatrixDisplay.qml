import QtQuick

// 4-cell 5x7 hardware dot-matrix LED display (supports " 68%", "100%", " --%", and "04:24" timer).
Item {
  id: root

  property string text: " 00%"
  property color litTopColor: "#FFFFFF"
  property color litBottomColor: "#FFFFFF"
  property color unlitColor: Qt.rgba(1.0, 1.0, 1.0, 0.10)
  property color glowColor: Qt.rgba(1.0, 1.0, 1.0, 0.32)
  property bool recessedCapsule: false
  property color capsuleColor: "#090705"
  property color capsuleBorderColor: Qt.rgba(1.0, 0.72, 0.45, 0.14)
  property real capsuleRadius: 16
  property bool interactive: true

  signal clicked()

  Accessible.role: Accessible.Button
  Accessible.name: "Usage readout " + String(text || "").trim()

  onTextChanged: ledCanvas.requestPaint()
  onLitTopColorChanged: ledCanvas.requestPaint()
  onLitBottomColorChanged: ledCanvas.requestPaint()
  onUnlitColorChanged: ledCanvas.requestPaint()
  onGlowColorChanged: ledCanvas.requestPaint()
  onRecessedCapsuleChanged: ledCanvas.requestPaint()
  onCapsuleColorChanged: ledCanvas.requestPaint()
  onCapsuleBorderColorChanged: ledCanvas.requestPaint()
  onWidthChanged: ledCanvas.requestPaint()
  onHeightChanged: ledCanvas.requestPaint()

  readonly property var glyphs: ({
    "0": [
      ".###.",
      "#...#",
      "#..##",
      "#.#.#",
      "##..#",
      "#...#",
      ".###."
    ],
    "1": [
      "..#..",
      ".##..",
      "..#..",
      "..#..",
      "..#..",
      "..#..",
      ".###."
    ],
    "2": [
      ".###.",
      "#...#",
      "....#",
      "..##.",
      ".#...",
      "#....",
      "#####"
    ],
    "3": [
      ".###.",
      "#...#",
      "....#",
      "..##.",
      "....#",
      "#...#",
      ".###."
    ],
    "4": [
      "...#.",
      "..##.",
      ".#.#.",
      "#..#.",
      "#####",
      "...#.",
      "...#."
    ],
    "5": [
      "#####",
      "#....",
      "####.",
      "....#",
      "....#",
      "#...#",
      ".###."
    ],
    "6": [
      ".###.",
      "#....",
      "####.",
      "#...#",
      "#...#",
      "#...#",
      ".###."
    ],
    "7": [
      "#####",
      "....#",
      "...#.",
      "..#..",
      ".#...",
      ".#...",
      ".#..."
    ],
    "8": [
      ".###.",
      "#...#",
      "#...#",
      ".###.",
      "#...#",
      "#...#",
      ".###."
    ],
    "9": [
      ".###.",
      "#...#",
      "#...#",
      ".####",
      "....#",
      "...#.",
      ".##.."
    ],
    "%": [
      "##...",
      "##..#",
      "...#.",
      "..#..",
      ".#...",
      "#..##",
      "...##"
    ],
    "-": [
      ".....",
      ".....",
      ".....",
      ".###.",
      ".....",
      ".....",
      "....."
    ],
    " ": [
      ".....",
      ".....",
      ".....",
      ".....",
      ".....",
      ".....",
      "....."
    ]
  })

  function lerpColorCss(c1, c2, t, alphaMul) {
    var k = Math.max(0, Math.min(1, t))
    var r = Math.round((c1.r + (c2.r - c1.r) * k) * 255)
    var g = Math.round((c1.g + (c2.g - c1.g) * k) * 255)
    var b = Math.round((c1.b + (c2.b - c1.b) * k) * 255)
    var a = Math.max(0, Math.min(1, (c1.a + (c2.a - c1.a) * k) * (alphaMul !== undefined ? alphaMul : 1.0)))
    return "rgba(" + r + "," + g + "," + b + "," + a.toFixed(3) + ")"
  }

  function cssColor(c) {
    return "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + "," + c.a.toFixed(3) + ")"
  }

  function roundRectPath(ctx, x, y, w, h, r) {
    var rr = Math.min(r, w / 2, h / 2)
    ctx.beginPath()
    ctx.moveTo(x + rr, y)
    ctx.lineTo(x + w - rr, y)
    ctx.quadraticCurveTo(x + w, y, x + w, y + rr)
    ctx.lineTo(x + w, y + h - rr)
    ctx.quadraticCurveTo(x + w, y + h, x + w - rr, y + h)
    ctx.lineTo(x + rr, y + h)
    ctx.quadraticCurveTo(x, y + h, x, y + h - rr)
    ctx.lineTo(x, y + rr)
    ctx.quadraticCurveTo(x, y, x + rr, y)
    ctx.closePath()
  }

  Canvas {
    id: ledCanvas
    anchors.fill: parent
    antialiasing: true
    renderTarget: Canvas.FramebufferObject
    renderStrategy: Canvas.Cooperative

    onPaint: {
      var ctx = getContext("2d")
      if (!ctx) return
      var w = width
      var h = height
      if (w <= 8 || h <= 8) return
      ctx.clearRect(0, 0, w, h)

      // Optional recessed hardware bezel (Ember colorway)
      if (root.recessedCapsule) {
        ctx.save()
        roundRectPath(ctx, 0.5, 0.5, w - 1, h - 1, root.capsuleRadius)
        ctx.fillStyle = root.cssColor(root.capsuleColor)
        ctx.fill()
        ctx.lineWidth = 1
        ctx.strokeStyle = root.cssColor(root.capsuleBorderColor)
        ctx.stroke()

        // Subtle inner top depth gradient
        ctx.clip()
        var innerShade = ctx.createLinearGradient(0, 0, 0, h * 0.45)
        innerShade.addColorStop(0.0, "rgba(0,0,0,0.42)")
        innerShade.addColorStop(1.0, "rgba(0,0,0,0.0)")
        ctx.fillStyle = innerShade
        ctx.fillRect(0, 0, w, h * 0.45)
        ctx.restore()
      }

      // Parse 4 character cells + optional center colon ("04:24" vs " 68%")
      var raw = String(root.text || " --%")
      var hasColon = raw.length === 5 && raw.charAt(2) === ":"
      var cells = hasColon
        ? [raw.charAt(0), raw.charAt(1), raw.charAt(3), raw.charAt(4)]
        : [
            raw.length >= 4 ? raw.charAt(0) : " ",
            raw.length >= 4 ? raw.charAt(1) : (raw.length === 3 ? raw.charAt(0) : " "),
            raw.length >= 4 ? raw.charAt(2) : (raw.length === 3 ? raw.charAt(1) : (raw.length === 2 ? raw.charAt(0) : " ")),
            raw.length >= 1 ? raw.charAt(raw.length - 1) : " "
          ]

      var padX = root.recessedCapsule ? 16 : 6
      var padY = root.recessedCapsule ? 12 : 4
      var availW = Math.max(10, w - padX * 2)
      var availH = Math.max(10, h - padY * 2)

      // Grid geometry in dot-pitch units:
      // 4 cells of 5 cols = 20 cols; 3 inter-cell gaps; optional colon slot between cell 1 and 2
      var cellCols = 5
      var rows = 7
      var outerGapUnits = hasColon ? 1.05 : 1.15
      var colonUnits = hasColon ? 2.15 : 0.0
      var totalUnitsX = (cellCols * 4) + (hasColon ? (outerGapUnits * 2 + colonUnits) : (outerGapUnits * 3))
      var pitch = Math.min(availW / totalUnitsX, availH / rows)
      var dotR = Math.max(1.35, pitch * 0.345)
      var glowR = dotR * 2.05

      var gridW = totalUnitsX * pitch
      var gridH = rows * pitch
      var originX = (w - gridW) * 0.5
      var originY = (h - gridH) * 0.5

      var unlitCss = root.cssColor(root.unlitColor)
      var glowBase = root.glowColor
      var glowRCh = Math.round(glowBase.r * 255)
      var glowGCh = Math.round(glowBase.g * 255)
      var glowBCh = Math.round(glowBase.b * 255)
      var glowA = glowBase.a

      function drawDot(cx, cy, lit, rowIndex) {
        if (!lit) {
          ctx.beginPath()
          ctx.arc(cx, cy, dotR, 0, Math.PI * 2)
          ctx.fillStyle = unlitCss
          ctx.fill()
          return
        }
        // Soft LED bloom
        if (glowA > 0.01) {
          var g = ctx.createRadialGradient(cx, cy, dotR * 0.3, cx, cy, glowR)
          g.addColorStop(0.0, "rgba(" + glowRCh + "," + glowGCh + "," + glowBCh + "," + (glowA * 0.85).toFixed(3) + ")")
          g.addColorStop(1.0, "rgba(" + glowRCh + "," + glowGCh + "," + glowBCh + ",0.0)")
          ctx.beginPath()
          ctx.arc(cx, cy, glowR, 0, Math.PI * 2)
          ctx.fillStyle = g
          ctx.fill()
        }
        // Crisp lit LED dot
        ctx.beginPath()
        ctx.arc(cx, cy, dotR, 0, Math.PI * 2)
        ctx.fillStyle = root.lerpColorCss(root.litTopColor, root.litBottomColor, rowIndex / (rows - 1), 1.0)
        ctx.fill()
      }

      var curX = originX
      for (var ci = 0; ci < 4; ci++) {
        var ch = cells[ci]
        var bmp = root.glyphs[ch] || root.glyphs[" "]
        for (var r = 0; r < rows; r++) {
          var rowStr = bmp[r]
          for (var c = 0; c < cellCols; c++) {
            var cx = curX + (c + 0.5) * pitch
            var cy = originY + (r + 0.5) * pitch
            drawDot(cx, cy, rowStr.charAt(c) === "#", r)
          }
        }
        curX += cellCols * pitch
        if (ci === 1 && hasColon) {
          var colonX = curX + (colonUnits * 0.5) * pitch
          drawDot(colonX, originY + 2.5 * pitch, true, 2)
          drawDot(colonX, originY + 4.5 * pitch, true, 4)
          curX += colonUnits * pitch
        } else if (ci < 3) {
          curX += outerGapUnits * pitch
        }
      }
    }

    Component.onCompleted: requestPaint()
  }

  MouseArea {
    anchors.fill: parent
    enabled: root.interactive
    hoverEnabled: true
    cursorShape: root.interactive ? Qt.PointingHandCursor : Qt.ArrowCursor
    onClicked: root.clicked()
  }
}
