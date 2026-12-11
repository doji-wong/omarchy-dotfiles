import "DockCompat.js" as DockCompat
import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons
import "IconResolver.js" as IconResolver

Item {
  id: root

  required property var itemData
  property int iconSize: 52
  property string dockSide: "bottom"
  // Targets driven by the panel's layout engine. Every change is animated so
  // nothing ever teleports.
  property real targetScale: 1
  property real targetLift: 0
  property real targetOpacity: 1
  property bool animationEnabled: true
  property bool draggable: true
  property bool isDragging: false
  property bool leftPressed: false
  property bool tooltipVisible: false
  property string iconSourceOverride: ""
  property bool glass: false
  property bool darkGlass: false
  property real tilt: 0
  // Running-dot color; the dock and Alt+Tab switcher pass the Rise bar accent.
  property color dotColor: Commons.Color.accent
  property point pressPosition: Qt.point(0, 0)
  // macOS-style launch bounce: isolated vertical offset added on top of the
  // hover lift so magnification/scale are never disturbed. Spring-like damped
  // motion (explicit decaying keyframes, ~950ms total, 3 upward impulses).
  property real launchBounceHeight: 28
  property real bounceOffset: 0
  signal launchBounceFinished()

  signal dragMoved(var itemData, point position)
  signal dragFinished(var itemData, point position)
  signal dragCanceled()
  signal itemLeftClicked(var itemData)
  signal itemRightClicked(var itemData, point position)
  signal tooltipRequested(var itemData, bool visible, point center)
  signal hoverPointerChanged(var itemData, bool inside, point position)

  width: iconSize + 8
  height: iconSize + 18

  function iconSource() {
    if (root.iconSourceOverride) return root.iconSourceOverride
    var name = IconResolver.resolveIcon(itemData)
    if (String(name) === "application-x-executable")
      return Qt.resolvedUrl("assets/" + IconResolver.DEFAULT_ICON_ASSET)
    if (String(name).indexOf("/") === 0) return Util.fileUrl(name)
    if (String(name).indexOf("file:") === 0 || String(name).indexOf("image:") === 0) return name
    return Quickshell.iconPath(name, true)
  }

  Behavior on scale {
    enabled: root.animationEnabled && DockCompat.duration(Style, 1) > 0
    SpringAnimation { spring: 4.5; damping: 0.95; mass: 1 }
  }
  scale: root.targetScale
  transformOrigin: {
    if (root.dockSide === "left") return Item.Left
    if (root.dockSide === "right") return Item.Right
    return Item.Bottom
  }

  // Launch bounce moves the whole delegate. Hover lift moves only the artwork.
  anchors.verticalCenterOffset: root.bounceOffset

  Behavior on opacity {
    enabled: root.animationEnabled
    NumberAnimation { duration: DockCompat.duration(Style, 150); easing.type: Easing.OutCubic }
  }
  opacity: root.targetOpacity

  // One-shot launch bounce. Runs to completion once started; never driven by
  // the running state, so a mid-animation state refresh cannot restart it.
  // Always finishes at exactly 0 so hover lift positioning is never corrupted.
  SequentialAnimation {
    id: launchBounceAnim
    NumberAnimation { target: root; property: "bounceOffset"; from: 0; to: -root.launchBounceHeight; duration: DockCompat.duration(Style, 180); easing.type: Easing.OutCubic }
    NumberAnimation { target: root; property: "bounceOffset"; from: -root.launchBounceHeight; to: 0; duration: DockCompat.duration(Style, 170); easing.type: Easing.InCubic }
    NumberAnimation { target: root; property: "bounceOffset"; from: 0; to: -root.launchBounceHeight * 0.55; duration: DockCompat.duration(Style, 150); easing.type: Easing.OutCubic }
    NumberAnimation { target: root; property: "bounceOffset"; from: -root.launchBounceHeight * 0.55; to: 0; duration: DockCompat.duration(Style, 150); easing.type: Easing.InCubic }
    NumberAnimation { target: root; property: "bounceOffset"; from: 0; to: -root.launchBounceHeight * 0.25; duration: DockCompat.duration(Style, 140); easing.type: Easing.OutCubic }
    NumberAnimation { target: root; property: "bounceOffset"; from: -root.launchBounceHeight * 0.25; to: 0; duration: DockCompat.duration(Style, 160); easing.type: Easing.InOutCubic }
    onFinished: {
      root.bounceOffset = 0
      root.launchBounceFinished()
    }
  }

  function playLaunchBounce() {
    if (!root.animationEnabled || root.isDragging || DockCompat.duration(Style, 1) === 0) return false
    if (launchBounceAnim.running) return false
    launchBounceAnim.restart()
    return true
  }

  function cancelLaunchBounce() {
    launchBounceAnim.stop()
    root.bounceOffset = 0
  }

  Item {
    id: iconSlot
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.top: parent.top
    width: root.iconSize
    height: root.iconSize

    DockIconFace {
      id: face
      property real lift: root.glass ? root.targetLift : 0
      width: parent.width
      height: parent.height
      x: root.dockSide === "left" ? lift : root.dockSide === "right" ? -lift : 0
      y: root.dockSide === "bottom" ? -lift : 0
      source: root.iconSource()
      glass: root.glass
      darkGlass: root.darkGlass
      fallbackInk: root.glass ? (root.darkGlass ? "#eef4ff" : "#26354a") : Commons.Color.foreground
      scale: root.glass && root.leftPressed && !root.isDragging ? 0.94 : 1
      transform: Rotation {
        origin.x: face.width / 2
        origin.y: face.height / 2
        axis.x: root.dockSide === "bottom" ? 0 : 1
        axis.y: root.dockSide === "bottom" ? 1 : 0
        axis.z: 0
        angle: root.glass ? root.tilt : 0
        Behavior on angle {
          enabled: root.animationEnabled
          NumberAnimation { duration: DockCompat.duration(Style, 100); easing.type: Easing.OutCubic }
        }
      }
      Behavior on lift {
        enabled: root.animationEnabled
        NumberAnimation { duration: DockCompat.duration(Style, 120); easing.type: Easing.OutCubic }
      }
      Behavior on scale {
        enabled: root.animationEnabled
        NumberAnimation { duration: DockCompat.duration(Style, 100); easing.type: Easing.OutCubic }
      }
    }
  }

  Rectangle {
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.top: iconSlot.bottom
    anchors.topMargin: 2
    width: 4
    height: 4
    radius: 2
    color: root.dotColor
    visible: !!root.itemData.running
  }

  MouseArea {
    id: mouse
    anchors.fill: parent
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor

    onEntered: {
      root.tooltipVisible = true
      root.tooltipRequested(root.itemData, true, root.mapToItem(null, root.width / 2, root.height / 2))
      root.hoverPointerChanged(root.itemData, true, root.mapToItem(null, mouseX, mouseY))
    }
    onExited: {
      root.tooltipVisible = false
      root.tooltipRequested(root.itemData, false, root.mapToItem(null, root.width / 2, root.height / 2))
      root.hoverPointerChanged(root.itemData, false, root.mapToItem(null, mouseX, mouseY))
    }
    onPressed: function(mouse) {
      root.leftPressed = mouse.button === Qt.LeftButton
      root.pressPosition = Qt.point(mouseX, mouseY)
    }
    onPositionChanged: {
      if (!pressed) {
        root.hoverPointerChanged(root.itemData, true, root.mapToItem(null, mouseX, mouseY))
        return
      }
      // Downloads and Trash stay fixed at the end of the dock.
      if (!root.draggable) return
      if (root.leftPressed && !root.isDragging && Math.hypot(mouseX - root.pressPosition.x, mouseY - root.pressPosition.y) >= 6)
        root.isDragging = true
      if (root.leftPressed && root.isDragging)
        root.dragMoved(root.itemData, Qt.point(mouseX, mouseY))
    }
    onReleased: function(mouse) {
      if (mouse.button === Qt.RightButton) {
        root.itemRightClicked(root.itemData, root.mapToItem(null, mouseX, mouseY))
      } else if (!root.isDragging) {
        root.itemLeftClicked(root.itemData)
      } else {
        root.dragFinished(root.itemData, Qt.point(mouseX, mouseY))
      }
      root.isDragging = false
      root.leftPressed = false
    }
    onCanceled: {
      if (root.isDragging) root.dragCanceled()
      root.isDragging = false
      root.leftPressed = false
    }
  }
}
