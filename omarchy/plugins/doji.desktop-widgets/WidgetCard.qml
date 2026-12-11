import QtQuick

Item {
  id: root

  property int baseWidth: 180
  property int baseHeight: 180
  property int baseRadius: 24
  property real scaleFactor: 1.0
  property real minScale: 0.75
  property real maxScale: 1.75
  readonly property real s: Math.max(minScale, Math.min(maxScale, scaleFactor))

  // Custom width & height overrides (-1 = derive from baseWidth * s / baseHeight * s)
  property int customWidth: -1
  property int customHeight: -1
  property int minWidth: Math.max(120, Math.round(baseWidth * minScale))
  property int maxWidth: Math.max(720, Math.round(baseWidth * 2.5))
  property int minHeight: Math.max(120, Math.round(baseHeight * minScale))
  property int maxHeight: Math.max(640, Math.round(baseHeight * 2.5))

  property int cardWidth: customWidth > 0
    ? Math.max(minWidth, Math.min(maxWidth, customWidth))
    : Math.round(baseWidth * s)
  property int cardHeight: customHeight > 0
    ? Math.max(minHeight, Math.min(maxHeight, customHeight))
    : Math.round(baseHeight * s)
  readonly property real sx: baseWidth > 0 ? (cardWidth / baseWidth) : s
  readonly property real sy: baseHeight > 0 ? (cardHeight / baseHeight) : s
  readonly property real sFit: Math.max(0.5, Math.min(sx, sy))
  property int cardRadius: Math.min(Math.round(baseRadius * sFit), Math.floor(Math.min(cardWidth, cardHeight) / 2))
  property color inkColor: "#FFFFFF"
  property color surfaceColor: Qt.rgba(1.0, 1.0, 1.0, 0.14)
  property color dragSurfaceColor: Qt.rgba(1.0, 1.0, 1.0, 0.22)
  property color outerBorderColor: Qt.rgba(0, 0, 0, 0.14)
  property color innerRimColor: Qt.rgba(1.0, 1.0, 1.0, 0.42)
  property color sheenTopColor: Qt.rgba(1.0, 1.0, 1.0, 0.22)
  property color sheenMidColor: Qt.rgba(1.0, 1.0, 1.0, 0.05)
  property color sheenBottomColor: Qt.rgba(1.0, 1.0, 1.0, 0.10)
  property bool showGlassEffects: false
  property bool showAmbientGlow: false
  property color ambientGlowColor: "#FFFFFF"
  property bool resizable: true
  property bool locked: false
  property bool dragging: false
  property bool resizing: false
  property bool hovered: dragArea.containsMouse || cardHover.hovered

  default property alias contentData: contentLayer.data

  signal dragStarted(real sceneX, real sceneY)
  signal dragMoved(real sceneX, real sceneY)
  signal dragEnded()
  signal rightClicked(real localX, real localY)
  signal scaleUpdated(real nextScale)
  signal scaleCommitted()
  signal sizeUpdated(int nextWidth, int nextHeight)
  signal sizeCommitted()
  signal sizeResetRequested()

  onInkColorChanged: {
    resizeGripCanvas.requestPaint()
    if (ambientGlowCanvas.visible) ambientGlowCanvas.requestPaint()
  }
  onAmbientGlowColorChanged: if (ambientGlowCanvas.visible) ambientGlowCanvas.requestPaint()
  onShowAmbientGlowChanged: if (ambientGlowCanvas.visible) ambientGlowCanvas.requestPaint()
  onCardRadiusChanged: if (ambientGlowCanvas.visible) ambientGlowCanvas.requestPaint()

  HoverHandler { id: cardHover }

  width: cardWidth
  height: cardHeight

  // Outer soft ambient edge for subtle separation.
  Rectangle {
    anchors.fill: parent
    radius: root.cardRadius
    color: "transparent"
    border.width: 1
    border.color: root.outerBorderColor
  }

  // Main Liquid Glass frosted surface.
  Rectangle {
    id: glassSurface
    anchors.fill: parent
    anchors.margins: 1
    radius: root.cardRadius - 1
    color: root.dragging
      ? root.dragSurfaceColor
      : root.surfaceColor

    Behavior on color {
      ColorAnimation { duration: 140 }
    }

    // Soft atmospheric radial glow clipped to card curvature (Brand theme / Notch Pitch Black).
    Canvas {
      id: ambientGlowCanvas
      visible: root.showAmbientGlow
      anchors.fill: parent
      onWidthChanged: if (visible) requestPaint()
      onHeightChanged: if (visible) requestPaint()
      onVisibleChanged: if (visible) requestPaint()
      onPaint: {
        if (!visible) return
        var ctx = getContext("2d")
        var w = width
        var h = height
        if (w <= 0 || h <= 0) return
        var r = Math.max(0, Math.min(root.cardRadius - 1, Math.min(w, h) / 2))
        ctx.clearRect(0, 0, w, h)

        ctx.save()
        ctx.beginPath()
        ctx.moveTo(r, 0)
        ctx.lineTo(w - r, 0)
        ctx.arcTo(w, 0, w, r, r)
        ctx.lineTo(w, h - r)
        ctx.arcTo(w, h, w - r, h, r)
        ctx.lineTo(r, h)
        ctx.arcTo(0, h, 0, h - r, r)
        ctx.lineTo(0, r)
        ctx.arcTo(0, 0, r, 0, r)
        ctx.closePath()
        ctx.clip()

        var g = root.ambientGlowColor
        var dark = (root.inkColor.r * 0.299 + root.inkColor.g * 0.587 + root.inkColor.b * 0.114) > 0.5
        var gr = Math.round(g.r * 255)
        var gg = Math.round(g.g * 255)
        var gb = Math.round(g.b * 255)
        var span = Math.max(w, h)

        // Primary lower-right / bottom radial atmosphere.
        var grad1 = ctx.createRadialGradient(w * 0.68, h * 0.92, 0, w * 0.68, h * 0.92, span * 0.72)
        grad1.addColorStop(0.0, "rgba(" + gr + "," + gg + "," + gb + "," + (dark ? 0.28 : 0.12) + ")")
        grad1.addColorStop(0.5, "rgba(" + gr + "," + gg + "," + gb + "," + (dark ? 0.11 : 0.04) + ")")
        grad1.addColorStop(1.0, "rgba(" + gr + "," + gg + "," + gb + ",0.0)")
        ctx.fillStyle = grad1
        ctx.fillRect(0, 0, w, h)

        // Subtle secondary upper-left ambient wash.
        var grad2 = ctx.createRadialGradient(w * 0.14, h * 0.08, 0, w * 0.14, h * 0.08, span * 0.55)
        grad2.addColorStop(0.0, "rgba(" + gr + "," + gg + "," + gb + "," + (dark ? 0.14 : 0.06) + ")")
        grad2.addColorStop(1.0, "rgba(" + gr + "," + gg + "," + gb + ",0.0)")
        ctx.fillStyle = grad2
        ctx.fillRect(0, 0, w, h)

        ctx.restore()
      }
      Component.onCompleted: if (visible) requestPaint()
    }

    // Subtle top-to-bottom specular glass sheen (Liquid Glass only).
    Rectangle {
      anchors.fill: parent
      radius: parent.radius
      visible: root.showGlassEffects
      gradient: Gradient {
        GradientStop { position: 0.0; color: root.sheenTopColor }
        GradientStop { position: 0.45; color: root.sheenMidColor }
        GradientStop { position: 1.0; color: root.sheenBottomColor }
      }
    }

    // Crisp 1px specular inner rim (Liquid Glass only).
    Rectangle {
      anchors.fill: parent
      radius: parent.radius
      visible: root.showGlassEffects
      color: "transparent"
      border.width: 1
      border.color: root.innerRimColor
    }

    MouseArea {
      id: dragArea
      anchors.fill: parent
      hoverEnabled: true
      preventStealing: true
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      cursorShape: root.locked
        ? Qt.ArrowCursor
        : (root.dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor)

      onPressed: function(mouse) {
        if (mouse.button === Qt.RightButton) {
          root.rightClicked(mouse.x, mouse.y)
          return
        }
        if (mouse.button === Qt.LeftButton && !root.locked) {
          var pt = mapToItem(null, mouse.x, mouse.y)
          root.dragging = true
          root.dragStarted(pt.x, pt.y)
        }
      }

      onPositionChanged: function(mouse) {
        if (!root.dragging) return
        var pt = mapToItem(null, mouse.x, mouse.y)
        root.dragMoved(pt.x, pt.y)
      }

      onReleased: function(mouse) {
        if (root.dragging) {
          root.dragging = false
          root.dragEnded()
        }
      }

      onCanceled: {
        if (root.dragging) {
          root.dragging = false
          root.dragEnded()
        }
      }
    }

    Item {
      id: contentLayer
      anchors.fill: parent
    }

    // Right edge drag-to-resize-width handle.
    Item {
      id: rightResizeHandle
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.bottom: parent.bottom
      anchors.topMargin: Math.max(16, root.cardRadius)
      anchors.bottomMargin: Math.max(22, root.cardRadius)
      width: 10
      visible: !root.locked && root.resizable

      Rectangle {
        anchors.right: parent.right
        anchors.rightMargin: 2
        anchors.verticalCenter: parent.verticalCenter
        width: 3
        height: Math.min(32, Math.max(14, parent.height * 0.35))
        radius: 1.5
        color: Qt.rgba(root.inkColor.r, root.inkColor.g, root.inkColor.b, 0.72)
        opacity: !root.locked && root.resizable && (rightResizeArea.containsMouse || rightResizeArea.activeResize) && !root.dragging ? 0.85 : 0.0
        Behavior on opacity { NumberAnimation { duration: 120 } }
      }

      MouseArea {
        id: rightResizeArea
        anchors.fill: parent
        hoverEnabled: true
        preventStealing: true
        cursorShape: Qt.SizeHorCursor
        property bool activeResize: false
        property real startGlobalX: 0
        property int startW: 180
        property int startH: 180

        onPressed: function(mouse) {
          activeResize = true
          root.resizing = true
          var pt = mapToItem(null, mouse.x, mouse.y)
          startGlobalX = pt.x
          startW = root.cardWidth
          startH = root.cardHeight
        }

        onPositionChanged: function(mouse) {
          if (!activeResize) return
          var pt = mapToItem(null, mouse.x, mouse.y)
          var dx = pt.x - startGlobalX
          var nextW = Math.max(root.minWidth, Math.min(root.maxWidth, Math.round((startW + dx) / 4) * 4))
          var keepH = root.customHeight > 0 ? root.customHeight : startH
          root.sizeUpdated(nextW, keepH)
        }

        onReleased: {
          if (activeResize) {
            activeResize = false
            root.resizing = false
            root.sizeCommitted()
          }
        }

        onCanceled: {
          if (activeResize) {
            activeResize = false
            root.resizing = false
            root.sizeCommitted()
          }
        }

        onDoubleClicked: {
          root.sizeResetRequested()
        }
      }
    }

    // Bottom edge drag-to-resize-height handle.
    Item {
      id: bottomResizeHandle
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.bottom: parent.bottom
      anchors.leftMargin: Math.max(16, root.cardRadius)
      anchors.rightMargin: Math.max(22, root.cardRadius)
      height: 10
      visible: !root.locked && root.resizable

      Rectangle {
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 2
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(32, Math.max(14, parent.width * 0.35))
        height: 3
        radius: 1.5
        color: Qt.rgba(root.inkColor.r, root.inkColor.g, root.inkColor.b, 0.72)
        opacity: !root.locked && root.resizable && (bottomResizeArea.containsMouse || bottomResizeArea.activeResize) && !root.dragging ? 0.85 : 0.0
        Behavior on opacity { NumberAnimation { duration: 120 } }
      }

      MouseArea {
        id: bottomResizeArea
        anchors.fill: parent
        hoverEnabled: true
        preventStealing: true
        cursorShape: Qt.SizeVerCursor
        property bool activeResize: false
        property real startGlobalY: 0
        property int startW: 180
        property int startH: 180

        onPressed: function(mouse) {
          activeResize = true
          root.resizing = true
          var pt = mapToItem(null, mouse.x, mouse.y)
          startGlobalY = pt.y
          startW = root.cardWidth
          startH = root.cardHeight
        }

        onPositionChanged: function(mouse) {
          if (!activeResize) return
          var pt = mapToItem(null, mouse.x, mouse.y)
          var dy = pt.y - startGlobalY
          var keepW = root.customWidth > 0 ? root.customWidth : startW
          var nextH = Math.max(root.minHeight, Math.min(root.maxHeight, Math.round((startH + dy) / 4) * 4))
          root.sizeUpdated(keepW, nextH)
        }

        onReleased: {
          if (activeResize) {
            activeResize = false
            root.resizing = false
            root.sizeCommitted()
          }
        }

        onCanceled: {
          if (activeResize) {
            activeResize = false
            root.resizing = false
            root.sizeCommitted()
          }
        }

        onDoubleClicked: {
          root.sizeResetRequested()
        }
      }
    }

    // Bottom-right drag-to-resize (width & height freely, or Shift for proportional scale) corner grip.
    Item {
      id: resizeHandle
      anchors.right: parent.right
      anchors.bottom: parent.bottom
      anchors.rightMargin: 4
      anchors.bottomMargin: 4
      width: 20
      height: 20
      opacity: !root.locked && root.resizable && (root.hovered || resizeArea.containsMouse || root.resizing) && !root.dragging ? 0.78 : 0.0
      visible: !root.locked && root.resizable && opacity > 0.01

      Behavior on opacity { NumberAnimation { duration: 140 } }

      Canvas {
        id: resizeGripCanvas
        anchors.fill: parent
        onPaint: {
          var ctx = getContext("2d")
          ctx.clearRect(0, 0, width, height)
          var c = root.inkColor
          ctx.strokeStyle = "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + ",0.75)"
          ctx.lineWidth = 1.6
          ctx.lineCap = "round"
          ctx.beginPath()
          ctx.moveTo(7, 14)
          ctx.lineTo(14, 7)
          ctx.moveTo(11, 14)
          ctx.lineTo(14, 11)
          ctx.stroke()
        }
        Component.onCompleted: requestPaint()
      }

      MouseArea {
        id: resizeArea
        anchors.fill: parent
        hoverEnabled: true
        preventStealing: true
        cursorShape: Qt.SizeFDiagCursor

        property real startGlobalX: 0
        property real startGlobalY: 0
        property real startScale: 1.0
        property int startW: 180
        property int startH: 180

        onPressed: function(mouse) {
          root.resizing = true
          var pt = mapToItem(null, mouse.x, mouse.y)
          startGlobalX = pt.x
          startGlobalY = pt.y
          startScale = root.s
          startW = root.cardWidth
          startH = root.cardHeight
        }

        onPositionChanged: function(mouse) {
          if (!root.resizing) return
          var pt = mapToItem(null, mouse.x, mouse.y)
          var dx = pt.x - startGlobalX
          var dy = pt.y - startGlobalY
          if (mouse.modifiers & Qt.ShiftModifier) {
            var delta = Math.max(dx / root.baseWidth, dy / root.baseHeight)
            var next = Math.max(root.minScale, Math.min(root.maxScale, Math.round((startScale + delta) * 20) / 20))
            root.scaleUpdated(next)
          } else {
            var nextW = Math.max(root.minWidth, Math.min(root.maxWidth, Math.round((startW + dx) / 4) * 4))
            var nextH = Math.max(root.minHeight, Math.min(root.maxHeight, Math.round((startH + dy) / 4) * 4))
            root.sizeUpdated(nextW, nextH)
          }
        }

        onReleased: {
          if (root.resizing) {
            root.resizing = false
            root.sizeCommitted()
            root.scaleCommitted()
          }
        }

        onCanceled: {
          if (root.resizing) {
            root.resizing = false
            root.sizeCommitted()
            root.scaleCommitted()
          }
        }

        onDoubleClicked: {
          root.sizeResetRequested()
        }
      }
    }

    // Live dimension HUD pill while resizing width/height
    Rectangle {
      visible: root.resizing
      anchors.bottom: parent.bottom
      anchors.right: parent.right
      anchors.bottomMargin: 22
      anchors.rightMargin: 22
      width: sizeHudText.implicitWidth + 14
      height: 20
      radius: 10
      color: Qt.rgba(0.06, 0.06, 0.08, 0.78)
      border.width: 1
      border.color: Qt.rgba(root.inkColor.r, root.inkColor.g, root.inkColor.b, 0.25)

      Text {
        id: sizeHudText
        anchors.centerIn: parent
        textFormat: Text.PlainText
        text: root.cardWidth + " × " + root.cardHeight
        color: "#FFFFFF"
        font.family: "Adwaita Sans"
        font.pixelSize: 10
        font.weight: Font.Bold
      }
    }
  }
}
