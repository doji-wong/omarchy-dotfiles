import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons
import "DockModel.js" as DockModel

// macOS-style app switcher HUD. The UI is the dock itself at 1x, centered on
// screen: the same glass pill, the same DockItem icons with their running
// dots, and the dock's own tooltip naming the selected app above it. Only the
// cursor magnification is dropped: a flat row of equally sized icons, with a
// soft highlight square behind the selection. Selection is keyboard-driven
// while the dock's own mouse semantics (hover to select, click to activate)
// still apply.
//
// Keyboard contract: Hyprland consumes the ALT+GRAVE global binds (exec
// omarchy-shell ... altTabNext/altTabPrev), so the bound key never reaches
// this window. While visible it grabs the keyboard exclusively and receives
// the unbound keys: Alt release activates, Escape cancels, Enter activates,
// arrows move the selection.
PanelWindow {
  id: root

  property bool active: false
  property var apps: []
  property int selectedIndex: -1
  property var placements: ({})
  property real surfaceWidth: 0
  property var iconSourceFor: function(app) { return "" }

  // The dock's layout constants. DockPanelBase binds these to its own values
  // so the switcher always matches the dock; the defaults mirror them.
  property int iconSize: 50
  property int slotWidth: 58
  property int slotSpacing: 8
  property int sidePadding: 18
  property int separatorWidth: 14
  property int surfaceHeight: 101

  readonly property var selectedApp: root.selectedIndex >= 0 && root.selectedIndex < root.apps.length
    ? root.apps[root.selectedIndex] : null

  signal activated(string appId, string appName)

  required property var appearance
  readonly property bool riseAvailable: appearance.available
  readonly property bool glassMode: appearance.liquidGlass
  readonly property bool darkMode: appearance.darkMode
  readonly property color paper: Color.background
  readonly property color ink: Color.foreground
  readonly property color glassTint: darkMode ? "#09090B" : "#ffffff"

  function mix(a, b, t) {
    return Qt.rgba(a.r * (1 - t) + b.r * t, a.g * (1 - t) + b.g * t, a.b * (1 - t) + b.b * t, 1)
  }

  // The bar's panelBg / panelInk / islandBorder / panelFillActive tokens.
  readonly property color surfaceColor: !riseAvailable
    ? Util.alpha(paper, 0.50)
    : (glassMode ? Util.alpha(glassTint, darkMode ? 0.86 : 0.72)
      : Util.alpha(darkMode ? "#09090B" : paper, 0.94))
  readonly property color inkColor: darkMode ? "#FFFFFF" : (glassMode ? "#000000" : ink)
  readonly property color borderColor: !riseAvailable
    ? Util.alpha(ink, 0.04)
    : (darkMode ? Util.alpha("#FFFFFF", glassMode ? 0.16 : 0.14)
      : (glassMode ? Util.alpha("#FFFFFF", 0.48) : mix(paper, ink, 0.16)))
  readonly property color highlightColor: riseAvailable
    ? Util.alpha(appearance.accent, darkMode ? 0.22 : 0.18)
    : Util.alpha(ink, 0.10)
  readonly property color dotColor: appearance.accent
  readonly property color tooltipColor: riseAvailable ? surfaceColor : Util.alpha(paper, 0.88)
  readonly property color tooltipBorderColor: riseAvailable ? borderColor : Util.alpha(ink, 0.08)

  // Flat layout: the dock's slot geometry, no cursor magnification.
  function relayout() {
    if (root.apps.length === 0) {
      root.surfaceWidth = 0
      root.placements = {}
      return
    }
    var flow = []
    for (var i = 0; i < root.apps.length; i++)
      flow.push({ id: root.apps[i].id })
    var opts = {
      slotWidth: root.slotWidth,
      spacing: root.slotSpacing,
      iconSize: root.iconSize,
      hoverScale: 1,
      radius: 1,
      sidePadding: root.sidePadding,
      separatorWidth: root.separatorWidth
    }
    var result = DockModel.computeLayout(flow, -1, opts)
    root.placements = result.placements
    root.surfaceWidth = result.totalWidth
  }

  onAppsChanged: root.relayout()

  function open(list, initialIndex) {
    root.apps = list || []
    root.selectedIndex = initialIndex >= 0 && initialIndex < root.apps.length ? initialIndex : 0
    root.active = true
    Qt.callLater(function() { keyCatcher.forceActiveFocus() })
  }

  function next() {
    if (root.apps.length === 0) return
    root.selectedIndex = (root.selectedIndex + 1) % root.apps.length
  }

  function prev() {
    if (root.apps.length === 0) return
    root.selectedIndex = (root.selectedIndex - 1 + root.apps.length) % root.apps.length
  }

  function cancel() {
    root.active = false
    root.apps = []
    root.selectedIndex = -1
  }

  function activateSelected() {
    if (root.selectedIndex < 0 || root.selectedIndex >= root.apps.length) {
      root.cancel()
      return
    }
    var app = root.apps[root.selectedIndex]
    var id = app.id
    var name = app.name
    root.cancel()
    root.activated(id, name)
  }

  visible: root.active
  color: "transparent"
  exclusionMode: ExclusionMode.Ignore
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.namespace: "macos-dock-alt-tab"
  WlrLayershell.keyboardFocus: root.active ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
  anchors { top: true; bottom: true; left: true; right: true }
  mask: Region { item: dockSurface }

  // The dock's own glass surface (same radius, tint and border), centered on
  // screen instead of edge-anchored.
  Rectangle {
    id: dockSurface
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.verticalCenter: parent.verticalCenter
    width: root.surfaceWidth
    height: root.surfaceHeight
    radius: 18
    color: root.surfaceColor
    border.color: root.borderColor
    border.width: 1

    // Same row geometry as the dock: the +6 offset centers the icon plus its
    // running dot inside the pill.
    Item {
      id: dockRow
      anchors.centerIn: parent
      anchors.verticalCenterOffset: 6
      width: root.surfaceWidth - 2 * root.sidePadding
      height: 70

      Repeater {
        model: root.apps

        delegate: Item {
          id: slot
          required property var modelData
          required property int index

          // The slot spans the full slot width so the centered icon sits at
          // the slot's visual center — a single app icon stays centered.
          width: root.slotWidth
          height: 70
          x: root.placements[modelData.id] ? root.placements[modelData.id].x : 0

          // Soft highlight behind the selected icon (not its dot), with the
          // same corner rounding as the dock's drag ghost.
          Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: dockItem.y - 5
            width: root.iconSize + 10
            height: root.iconSize + 10
            radius: Math.round(root.iconSize * 0.26)
            color: root.highlightColor
            visible: root.selectedIndex === slot.index
          }

          DockItem {
            id: dockItem
            anchors.centerIn: parent
            itemData: ({ id: slot.modelData.id, name: slot.modelData.name, running: true })
            iconSize: root.iconSize
            dotColor: root.dotColor
            iconSourceOverride: root.iconSourceFor(slot.modelData)
            draggable: false
            animationEnabled: false
            onTooltipRequested: function(hoveredItem, isVisible, center) {
              if (isVisible) root.selectedIndex = slot.index
            }
            onItemLeftClicked: function(clickedItem) {
              root.selectedIndex = slot.index
              root.activateSelected()
            }
          }
        }
      }
    }

    Item {
      id: keyCatcher
      anchors.fill: parent
      focus: true
      Keys.priority: Keys.BeforeItem
      Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Escape) {
          root.cancel(); event.accepted = true; return
        }
        if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
          // Bound via Hyprland (omarchy-shell altTabNext/Prev) — compositor
          // consumes the key, so ignore here to avoid double-step when both
          // paths fire. Keep fallback only if the bind is missing: check by
          // seeing if the HUD was opened (active). When active, IPC drives
          // navigation; Tab reaching the panel means the bind was not consumed.
          // To avoid double-step, do not advance here when active.
          if (root.active) { event.accepted = true; return }
          if (event.key === Qt.Key_Backtab) root.prev(); else root.next()
          event.accepted = true; return
        }
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
          root.activateSelected(); event.accepted = true; return
        }
        var rKey = (typeof Util !== "undefined" && typeof Util.readingKey === "function") ? Util.readingKey(event) : event.key
        if (rKey === Qt.Key_Left) {
          root.prev(); event.accepted = true; return
        }
        if (rKey === Qt.Key_Right) {
          root.next(); event.accepted = true; return
        }
      }
      Keys.onReleased: function(event) {
        // Hyprland delivers the Alt release (pressed before this surface
        // gained keyboard focus) with an unmapped keysym: Qt reports key 0,
        // but the native scan code is intact (64 = Alt_L, 108 = Alt_R).
        // Match by scan code so "release Alt to activate" works even for the
        // modifier that was held before the HUD appeared.
        var scan = event.nativeScanCode
        if (event.key === Qt.Key_Alt || scan === 64 || scan === 108) {
          root.activateSelected(); event.accepted = true
        }
      }
    }
  }

  // The dock's tooltip, naming the selected app above its icon. Outside the
  // input mask on purpose: it is display-only, like the dock's own tooltip.
  Rectangle {
    id: nameTooltip
    visible: root.active && root.selectedApp !== null
    z: 20
    readonly property real slotCenterX: {
      var app = root.selectedApp
      var p = app ? root.placements[app.id] : null
      return dockSurface.x + dockRow.x + (p ? p.x : 0) + root.slotWidth / 2
    }
    x: Math.max(12, Math.min(slotCenterX - width / 2, root.width - width - 12))
    y: dockSurface.y - height - 8
    width: tooltipText.implicitWidth + 20
    height: 24
    radius: 8
    color: root.tooltipColor
    border.color: root.tooltipBorderColor
    border.width: 1

    Text {
      id: tooltipText
      textFormat: Text.PlainText
      anchors.centerIn: parent
      text: root.selectedApp ? (root.selectedApp.name || root.selectedApp.id) : ""
      color: root.inkColor
      font.family: Style.font.family
      font.pixelSize: Style.font.bodySmall
    }

    // Subtle stem pointing down at the selected icon.
    Rectangle {
      x: nameTooltip.slotCenterX - nameTooltip.x - 4
      y: parent.height - 5
      width: 8
      height: 8
      radius: 1
      color: parent.color
      border.color: parent.border.color
      border.width: 1
      rotation: 45
    }
  }
}
