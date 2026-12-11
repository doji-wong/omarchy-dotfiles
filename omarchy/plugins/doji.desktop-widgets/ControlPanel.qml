import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.Commons
import qs.Ui

Item {
  id: root

  property var shell: null
  property var manifest: null
  property var service: null
  readonly property color barAccentColor: service ? service.barAccentColor : Color.accent

  readonly property string pluginId: (manifest && manifest.id) ? String(manifest.id) : "doji.desktop-widgets"
  property bool opened: false
  property string expandedWidget: ""
  onExpandedWidgetChanged: {
    if (expandedWidget === "obsidian" && service) service.prepareObsidianControls()
  }

  // Draggable Control Panel position (-1 = centered)
  property real cardX: -1
  property real cardY: -1
  property bool cardDragging: false
  property real cardGrabX: 0
  property real cardGrabY: 0

  // Drag-and-drop widget placement state
  property string dragWidgetTarget: "" // "" | "clock" | "calendar" | "ai"
  property real dragCursorX: 0
  property real dragCursorY: 0
  readonly property bool isDraggingWidget: dragWidgetTarget !== ""
  readonly property int ghostWidth: {
    if (!root.service) return 180
    if (dragWidgetTarget === "clock") return root.service.clockCardWidth || 180
    if (dragWidgetTarget === "calendar") return root.service.calendarCardWidth || 344
    if (dragWidgetTarget === "github") return root.service.githubCardWidth || 344
    if (dragWidgetTarget === "weather") return root.service.weatherCardWidth || 180
    if (dragWidgetTarget === "music") return root.service.musicCardWidth || 180
    if (dragWidgetTarget === "obsidian") return root.service.obsidianCardWidth || 344
    return root.service.aiCardWidth || Math.round(344 * (root.service.aiScale || 1.0))
  }
  readonly property int ghostHeight: {
    if (!root.service) return 180
    if (dragWidgetTarget === "clock") return root.service.clockCardHeight || 180
    if (dragWidgetTarget === "calendar") return root.service.calendarCardHeight || 180
    if (dragWidgetTarget === "github") return root.service.githubCardHeight || 180
    if (dragWidgetTarget === "weather") return root.service.weatherCardHeight || 180
    if (dragWidgetTarget === "music") return root.service.musicCardHeight || 180
    if (dragWidgetTarget === "obsidian") return root.service.obsidianCardHeight || 180
    return root.service.aiCardHeight || Math.round(180 * (root.service.aiScale || 1.0))
  }
  readonly property bool dropInsideCard: {
    if (!isDraggingWidget) return false
    return dragCursorX >= card.x && dragCursorX <= card.x + card.width
      && dragCursorY >= card.y && dragCursorY <= card.y + card.height
  }

  function startWidgetDrag(target, sceneX, sceneY) {
    dragWidgetTarget = target
    dragCursorX = sceneX
    dragCursorY = sceneY
  }

  function moveWidgetDrag(sceneX, sceneY) {
    if (!isDraggingWidget) return
    dragCursorX = sceneX
    dragCursorY = sceneY
  }

  function finishWidgetDrag() {
    if (!isDraggingWidget) return
    var target = dragWidgetTarget
    var inside = dropInsideCard
    var dropX = Math.round(dragCursorX - ghostWidth / 2)
    var dropY = Math.round(dragCursorY - ghostHeight / 2)
    dragWidgetTarget = ""
    if (!inside && root.service && typeof root.service.placeWidgetAt === "function") {
      var sName = panelWindow.screen ? panelWindow.screen.name : ""
      root.service.placeWidgetAt(target, sName, dropX, dropY)
    }
  }

  function resolveService() {
    if (root.service) return
    if (root.shell && typeof root.shell.serviceFor === "function") {
      root.service = root.shell.serviceFor(root.pluginId)
    }
  }

  function open(payloadJson) {
    root.resolveService()
    root.opened = true
    Qt.callLater(function() {
      panelFocus.forceActiveFocus()
    })
  }

  function close() {
    root.opened = false
  }

  function dismiss() {
    if (root.shell && typeof root.shell.hide === "function") {
      root.shell.hide(root.pluginId)
    } else {
      root.close()
    }
  }

  readonly property var screenOptions: {
    var list = []
    var screens = Quickshell.screens || []
    for (var i = 0; i < screens.length; i++) {
      var s = screens[i]
      if (!s || !s.name) continue
      list.push({
        value: s.name,
        label: s.name + " (" + s.width + "×" + s.height + ")"
      })
    }
    return list
  }

  readonly property var obsidianVaultOptions: {
    var list = [{ value: "", label: "Auto (Open Vault)" }]
    var vs = (root.service && root.service.obsidianVaults) ? root.service.obsidianVaults : []
    for (var i = 0; i < vs.length; i++) {
      var v = vs[i]
      if (!v || !v.path) continue
      list.push({
        value: String(v.path),
        label: String(v.name || "Vault") + (v.open ? " (Open)" : "")
      })
    }
    return list
  }

  readonly property var aiAgentOptions: {
    var list = []
    var agents = (root.service && root.service.aiAuthedAgents) ? root.service.aiAuthedAgents : []
    for (var i = 0; i < agents.length; i++) {
      var a = agents[i]
      if (!a || !a.id) continue
      list.push({
        value: String(a.id),
        label: String(a.name || a.id)
      })
    }
    return list
  }

  function aiAgentLabel(toolId) {
    var target = String(toolId || "").toLowerCase()
    var agents = (root.service && root.service.aiAuthedAgents) ? root.service.aiAuthedAgents : []
    for (var i = 0; i < agents.length; i++) {
      var aid = String(agents[i].id || "").toLowerCase()
      if (aid === target || aid.indexOf(target) >= 0 || target.indexOf(aid) >= 0) {
        return String(agents[i].name || agents[i].id)
      }
    }
    return toolId ? String(toolId) : "AI"
  }

  function aiModeLabel(mode) {
    if (mode === "ring") return "Ring"
    if (mode === "mascot") return "Mascot"
    if (mode === "stack" || mode === "overview") return "Overview"
    return "Hero"
  }

  readonly property var mascotStyleOptions: [
    { value: "auto", label: "Auto (Per Agent)" },
    { value: "gemini_sparkle", label: "Sparkle" },
    { value: "pixel_mascot", label: "Gemini Pixel" },
    { value: "pixel_claude", label: "Claude Pixel" },
    { value: "codex_mascot", label: "Codex Blossom" },
    { value: "cursor_mascot", label: "Cursor Cube" },
    { value: "gemini_minimal", label: "Minimal" }
  ]

  readonly property string resolvedThemeStatus: {
    if (!root.service) return ""
    var mode = root.service.glassTheme
    var glass = root.service.useLiquidGlass ? "Liquid Glass" : "Solid"
    var tone = root.service.isDarkMode ? "Dark" : "Light"
    if (mode === "auto") return "Auto · " + tone + " " + glass
    if (mode === "dark") return "Dark · Omarchy"
    if (mode === "brand") return "Brand · Gradient"
    return "Light · Liquid Glass"
  }

  function formatScale(val) {
    return Number(val).toFixed(2) + "×"
  }

  PanelWindow {
    id: panelWindow
    visible: root.opened
    color: "transparent"

    WlrLayershell.namespace: "omarchy-desktop-widgets-panel"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    exclusionMode: ExclusionMode.Ignore

    anchors {
      top: true
      bottom: true
      left: true
      right: true
    }

    Item {
      id: panelFocus
      anchors.fill: parent
      focus: true

      Keys.onEscapePressed: root.dismiss()

      // Dimmed backdrop; click outside card to close.
      Rectangle {
        anchors.fill: parent
        color: root.isDraggingWidget ? Qt.rgba(0, 0, 0, 0.14) : Qt.rgba(0, 0, 0, 0.36)

        Behavior on color { ColorAnimation { duration: 140 } }

        MouseArea {
          anchors.fill: parent
          onClicked: if (!root.isDraggingWidget) root.dismiss()
        }
      }

      // Main Control Panel card (draggable by header).
      Rectangle {
        id: card
        x: root.cardX >= 0
          ? Math.max(12, Math.min(parent.width - width - 12, root.cardX))
          : Math.round((parent.width - width) / 2)
        y: root.cardY >= 0
          ? Math.max(12, Math.min(parent.height - height - 12, root.cardY))
          : Math.round((parent.height - height) / 2)
        width: Math.min(580, Math.max(400, parent.width - Style.space(48)))
        height: Math.min(parent.height - Style.space(48), contentCol.implicitHeight + Style.space(36))
        radius: Style.cornerRadius > 0 ? Math.max(Style.cornerRadius, Style.space(14)) : 0
        color: Color.popups.background
        border.width: Math.max(1, Style.normalBorderWidth)
        border.color: Color.popups.border
        opacity: root.isDraggingWidget && !root.dropInsideCard ? 0.55 : 1.0

        Behavior on opacity { NumberAnimation { duration: 120 } }

        MouseArea {
          anchors.fill: parent
          // Absorb clicks inside the card so they don't dismiss the backdrop.
        }

        Flickable {
          anchors.fill: parent
          anchors.margins: Style.space(18)
          contentWidth: width
          contentHeight: contentCol.implicitHeight
          clip: true
          boundsBehavior: Flickable.StopAtBounds

          ColumnLayout {
            id: contentCol
            width: parent.width
            spacing: Style.space(12)

            // Header (drag to move panel)
            Item {
              Layout.fillWidth: true
              implicitHeight: headerRow.implicitHeight

              MouseArea {
                anchors.fill: parent
                cursorShape: root.cardDragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                onPressed: function(mouse) {
                  var pt = mapToItem(panelFocus, mouse.x, mouse.y)
                  root.cardGrabX = pt.x - card.x
                  root.cardGrabY = pt.y - card.y
                  root.cardDragging = true
                }
                onPositionChanged: function(mouse) {
                  if (!root.cardDragging) return
                  var pt = mapToItem(panelFocus, mouse.x, mouse.y)
                  root.cardX = pt.x - root.cardGrabX
                  root.cardY = pt.y - root.cardGrabY
                }
                onReleased: root.cardDragging = false
                onCanceled: root.cardDragging = false
              }

              RowLayout {
                id: headerRow
                anchors.fill: parent
                spacing: Style.space(10)

                ColumnLayout {
                  Layout.fillWidth: true
                  spacing: Style.space(2)

                  Text {
                    text: "Desktop Widgets"
                    textFormat: Text.PlainText
                    color: Color.popups.text
                    font.family: Style.font.family
                    font.pixelSize: Style.font.title
                    font.bold: true
                  }

                  Text {
                    visible: root.resolvedThemeStatus.length > 0
                    text: root.resolvedThemeStatus + " · Drag header to move"
                    textFormat: Text.PlainText
                    color: Qt.rgba(Color.popups.text.r, Color.popups.text.g, Color.popups.text.b, 0.62)
                    font.family: Style.font.family
                    font.pixelSize: Style.font.caption
                  }
                }

                Button {
                  text: "Close"
                  bordered: true
                  foreground: Color.popups.text
                  onClicked: root.dismiss()
                }
              }
            }

            PanelSeparator {
              Layout.fillWidth: true
              foreground: Color.popups.text
            }

            // Drag-and-Drop Widget Palette
            PanelSectionHeader {
              text: "Drag onto Desktop"
              foreground: Color.popups.text
            }

            Flow {
              Layout.fillWidth: true
              spacing: Style.space(12)

              // Clock draggable preview card
              Rectangle {
                width: Style.space(80)
                height: Style.space(102)
                radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(12)) : 0
                color: clockTileMouse.containsMouse || root.dragWidgetTarget === "clock"
                  ? Style.hoverFillFor(Color.popups.text, root.barAccentColor)
                  : "transparent"
                border.width: 0
                border.color: root.dragWidgetTarget === "clock"
                  ? root.barAccentColor
                  : "transparent"

                ColumnLayout {
                  anchors.fill: parent
                  anchors.margins: 0
                  spacing: Style.space(4)

                  Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true

                    ClockWidget {
                      accentColor: root.service && root.service.followsBarAccent ? root.barAccentColor : inkColor
                      enabled: false
                      anchors.centerIn: parent
                      clockStyle: root.service ? root.service.clockStyle : "digital"
                      useBrandColors: root.service ? root.service.isBrandTheme : false
                      scaleFactor: 1.0
                      transformOrigin: Item.Center
                      scale: Math.min(0.42, (parent.width - 4) / Math.max(1, width), (parent.height - 4) / Math.max(1, height))
                      surfaceColor: root.service ? root.service.widgetSurfaceColor : Qt.rgba(1, 1, 1, 0.14)
                      dragSurfaceColor: root.service ? root.service.widgetDragSurfaceColor : Qt.rgba(1, 1, 1, 0.22)
                      outerBorderColor: root.service ? root.service.widgetOuterBorderColor : Qt.rgba(0, 0, 0, 0.14)
                      innerRimColor: root.service ? root.service.widgetInnerRimColor : Qt.rgba(1, 1, 1, 0.42)
                      sheenTopColor: root.service ? root.service.widgetSheenTopColor : Qt.rgba(1, 1, 1, 0.22)
                      sheenMidColor: root.service ? root.service.widgetSheenMidColor : Qt.rgba(1, 1, 1, 0.05)
                      sheenBottomColor: root.service ? root.service.widgetSheenBottomColor : Qt.rgba(1, 1, 1, 0.10)
                      showGlassEffects: root.service ? root.service.useLiquidGlass : true
                      inkColor: root.service ? root.service.widgetInkColor : "#FFFFFF"
                      mutedColor: root.service ? root.service.widgetMutedColor : Qt.rgba(1, 1, 1, 0.70)
                      dialFaceColor: root.service ? root.service.widgetDialFaceColor : Qt.rgba(1, 1, 1, 0.14)
                      dialRingColor: root.service ? root.service.widgetDialRingColor : Qt.rgba(1, 1, 1, 0.28)
                      pillBgColor: root.service ? root.service.widgetPillBgColor : Qt.rgba(1, 1, 1, 0.22)
                      pillBorderColor: root.service ? root.service.widgetPillBorderColor : Qt.rgba(1, 1, 1, 0.38)
                    }
                  }

                  RowLayout {
                    Layout.fillWidth: true
                    Text {
                      Layout.fillWidth: true
                      text: "Clock"
                      horizontalAlignment: Text.AlignHCenter
                      textFormat: Text.PlainText
                      color: Color.popups.text
                      font.family: Style.font.family
                      font.pixelSize: Style.font.body
                      font.bold: true
                    }
                  }
                }

                MouseArea {
                  id: clockTileMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  preventStealing: true
                  cursorShape: root.dragWidgetTarget === "clock" ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                  onPressed: function(mouse) {
                    var pt = mapToItem(panelFocus, mouse.x, mouse.y)
                    root.startWidgetDrag("clock", pt.x, pt.y)
                  }
                  onPositionChanged: function(mouse) {
                    if (root.dragWidgetTarget !== "clock") return
                    var pt = mapToItem(panelFocus, mouse.x, mouse.y)
                    root.moveWidgetDrag(pt.x, pt.y)
                  }
                  onReleased: root.finishWidgetDrag()
                  onCanceled: root.dragWidgetTarget = ""
                }
              }

              // Calendar draggable preview card
              Rectangle {
                width: Style.space(80)
                height: Style.space(102)
                radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(12)) : 0
                color: calTileMouse.containsMouse || root.dragWidgetTarget === "calendar"
                  ? Style.hoverFillFor(Color.popups.text, root.barAccentColor)
                  : "transparent"
                border.width: 0
                border.color: root.dragWidgetTarget === "calendar"
                  ? root.barAccentColor
                  : "transparent"

                ColumnLayout {
                  anchors.fill: parent
                  anchors.margins: 0
                  spacing: Style.space(4)

                  Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true

                    CalendarWidget {
                      enabled: false
                      anchors.centerIn: parent
                      calendarStyle: root.service ? root.service.calendarStyle : "extended"
                      useBrandColors: root.service ? root.service.isBrandTheme : false
                      scaleFactor: 1.0
                      transformOrigin: Item.Center
                      scale: Math.min(0.42, (parent.width - 4) / Math.max(1, width), (parent.height - 4) / Math.max(1, height))
                      surfaceColor: root.service ? root.service.widgetSurfaceColor : Qt.rgba(1, 1, 1, 0.14)
                      dragSurfaceColor: root.service ? root.service.widgetDragSurfaceColor : Qt.rgba(1, 1, 1, 0.22)
                      outerBorderColor: root.service ? root.service.widgetOuterBorderColor : Qt.rgba(0, 0, 0, 0.14)
                      innerRimColor: root.service ? root.service.widgetInnerRimColor : Qt.rgba(1, 1, 1, 0.42)
                      sheenTopColor: root.service ? root.service.widgetSheenTopColor : Qt.rgba(1, 1, 1, 0.22)
                      sheenMidColor: root.service ? root.service.widgetSheenMidColor : Qt.rgba(1, 1, 1, 0.05)
                      sheenBottomColor: root.service ? root.service.widgetSheenBottomColor : Qt.rgba(1, 1, 1, 0.10)
                      showGlassEffects: root.service ? root.service.useLiquidGlass : true
                      inkColor: root.service ? root.service.widgetInkColor : "#FFFFFF"
                      mutedColor: root.service ? root.service.widgetMutedColor : Qt.rgba(1, 1, 1, 0.70)
                      subtleColor: root.service ? root.service.widgetSubtleColor : Qt.rgba(1, 1, 1, 0.34)
                      dividerColor: root.service ? root.service.widgetDividerColor : Qt.rgba(1, 1, 1, 0.20)
                      todayBgColor: root.service ? root.service.widgetTodayBgColor : "#FFFFFF"
                      todayFgColor: root.service ? root.service.widgetTodayFgColor : "#1D1D1F"
                      pillBgColor: root.service ? root.service.widgetPillBgColor : Qt.rgba(1, 1, 1, 0.22)
                      pillBorderColor: root.service ? root.service.widgetPillBorderColor : Qt.rgba(1, 1, 1, 0.38)
                      hoverBgColor: root.service ? root.service.widgetHoverBgColor : Qt.rgba(1, 1, 1, 0.22)
                    }
                  }

                  RowLayout {
                    Layout.fillWidth: true
                    Text {
                      Layout.fillWidth: true
                      text: "Calendar"
                      horizontalAlignment: Text.AlignHCenter
                      textFormat: Text.PlainText
                      color: Color.popups.text
                      font.family: Style.font.family
                      font.pixelSize: Style.font.body
                      font.bold: true
                    }
                  }
                }

                MouseArea {
                  id: calTileMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  preventStealing: true
                  cursorShape: root.dragWidgetTarget === "calendar" ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                  onPressed: function(mouse) {
                    var pt = mapToItem(panelFocus, mouse.x, mouse.y)
                    root.startWidgetDrag("calendar", pt.x, pt.y)
                  }
                  onPositionChanged: function(mouse) {
                    if (root.dragWidgetTarget !== "calendar") return
                    var pt = mapToItem(panelFocus, mouse.x, mouse.y)
                    root.moveWidgetDrag(pt.x, pt.y)
                  }
                  onReleased: root.finishWidgetDrag()
                  onCanceled: root.dragWidgetTarget = ""
                }
              }

              // GitHub Contributions draggable preview card
              Rectangle {
                width: Style.space(152)
                height: Style.space(102)
                radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(12)) : 0
                color: ghTileMouse.containsMouse || root.dragWidgetTarget === "github"
                  ? Style.hoverFillFor(Color.popups.text, root.barAccentColor)
                  : "transparent"
                border.width: 0
                border.color: root.dragWidgetTarget === "github"
                  ? root.barAccentColor
                  : "transparent"

                ColumnLayout {
                  anchors.fill: parent
                  anchors.margins: 0
                  spacing: Style.space(4)

                  Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true

                    GithubWidget {
                      enabled: false
                      anchors.centerIn: parent
                      githubStyle: root.service ? root.service.githubStyle : "compact"
                      useBrandColors: root.service ? root.service.isBrandTheme : false
                      scaleFactor: 1.0
                      transformOrigin: Item.Center
                      scale: Math.min(0.42, (parent.width - 4) / Math.max(1, width), (parent.height - 4) / Math.max(1, height))
                      colorMode: root.service ? root.service.githubColorMode : "green"
                      accentColor: root.barAccentColor
                      surfaceColor: root.service ? root.service.widgetSurfaceColor : Qt.rgba(1, 1, 1, 0.14)
                      dragSurfaceColor: root.service ? root.service.widgetDragSurfaceColor : Qt.rgba(1, 1, 1, 0.22)
                      outerBorderColor: root.service ? root.service.widgetOuterBorderColor : Qt.rgba(0, 0, 0, 0.14)
                      innerRimColor: root.service ? root.service.widgetInnerRimColor : Qt.rgba(1, 1, 1, 0.42)
                      sheenTopColor: root.service ? root.service.widgetSheenTopColor : Qt.rgba(1, 1, 1, 0.22)
                      sheenMidColor: root.service ? root.service.widgetSheenMidColor : Qt.rgba(1, 1, 1, 0.05)
                      sheenBottomColor: root.service ? root.service.widgetSheenBottomColor : Qt.rgba(1, 1, 1, 0.10)
                      showGlassEffects: root.service ? root.service.useLiquidGlass : true
                      inkColor: root.service ? root.service.widgetInkColor : "#FFFFFF"
                      mutedColor: root.service ? root.service.widgetMutedColor : Qt.rgba(1, 1, 1, 0.70)
                      subtleColor: root.service ? root.service.widgetSubtleColor : Qt.rgba(1, 1, 1, 0.34)
                      dividerColor: root.service ? root.service.widgetDividerColor : Qt.rgba(1, 1, 1, 0.20)
                      pillBgColor: root.service ? root.service.widgetPillBgColor : Qt.rgba(1, 1, 1, 0.22)
                      pillBorderColor: root.service ? root.service.widgetPillBorderColor : Qt.rgba(1, 1, 1, 0.38)
                      username: root.service ? root.service.githubLoadedLogin : ""
                      totalContributions: root.service ? root.service.githubTotal : 0
                      todayContributions: root.service ? root.service.githubToday : 0
                      currentStreak: root.service ? root.service.githubCurrentStreak : 0
                      longestStreak: root.service ? root.service.githubLongestStreak : 0
                      commitsCount: root.service ? root.service.githubCommits : 0
                      reviewsCount: root.service ? root.service.githubReviews : 0
                      issuesCount: root.service ? root.service.githubIssues : 0
                      prsCount: root.service ? root.service.githubPRs : 0
                      weeks: root.service ? root.service.githubWeeks : []
                    }
                  }

                  RowLayout {
                    Layout.fillWidth: true
                    Text {
                      Layout.fillWidth: true
                      text: "GitHub"
                      horizontalAlignment: Text.AlignHCenter
                      textFormat: Text.PlainText
                      color: Color.popups.text
                      font.family: Style.font.family
                      font.pixelSize: Style.font.body
                      font.bold: true
                    }
                  }
                }

                MouseArea {
                  id: ghTileMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  preventStealing: true
                  cursorShape: root.dragWidgetTarget === "github" ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                  onPressed: function(mouse) {
                    var pt = mapToItem(panelFocus, mouse.x, mouse.y)
                    root.startWidgetDrag("github", pt.x, pt.y)
                  }
                  onPositionChanged: function(mouse) {
                    if (root.dragWidgetTarget !== "github") return
                    var pt = mapToItem(panelFocus, mouse.x, mouse.y)
                    root.moveWidgetDrag(pt.x, pt.y)
                  }
                  onReleased: root.finishWidgetDrag()
                  onCanceled: root.dragWidgetTarget = ""
                }
              }

              // Weather draggable preview card
              Rectangle {
                width: Style.space(80)
                height: Style.space(102)
                radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(12)) : 0
                color: weatherTileMouse.containsMouse || root.dragWidgetTarget === "weather"
                  ? Style.hoverFillFor(Color.popups.text, root.barAccentColor)
                  : "transparent"
                border.width: 0
                border.color: root.dragWidgetTarget === "weather"
                  ? root.barAccentColor
                  : "transparent"

                ColumnLayout {
                  anchors.fill: parent
                  anchors.margins: 0
                  spacing: Style.space(4)

                  Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true

                    WeatherWidget {
                      enabled: false
                      anchors.centerIn: parent
                      weatherStyle: root.service ? root.service.weatherStyle : "compact"
                      useBrandColors: root.service ? root.service.isBrandTheme : false
                      scaleFactor: 1.0
                      transformOrigin: Item.Center
                      scale: Math.min(0.42, (parent.width - 4) / Math.max(1, width), (parent.height - 4) / Math.max(1, height))
                      unit: root.service ? root.service.weatherUnit : "c"
                      accentColor: root.service && root.service.followsBarAccent ? root.barAccentColor : "#60A5FA"
                      surfaceColor: root.service ? root.service.widgetSurfaceColor : Qt.rgba(1, 1, 1, 0.14)
                      dragSurfaceColor: root.service ? root.service.widgetDragSurfaceColor : Qt.rgba(1, 1, 1, 0.22)
                      outerBorderColor: root.service ? root.service.widgetOuterBorderColor : Qt.rgba(0, 0, 0, 0.14)
                      innerRimColor: root.service ? root.service.widgetInnerRimColor : Qt.rgba(1, 1, 1, 0.42)
                      sheenTopColor: root.service ? root.service.widgetSheenTopColor : Qt.rgba(1, 1, 1, 0.22)
                      sheenMidColor: root.service ? root.service.widgetSheenMidColor : Qt.rgba(1, 1, 1, 0.05)
                      sheenBottomColor: root.service ? root.service.widgetSheenBottomColor : Qt.rgba(1, 1, 1, 0.10)
                      showGlassEffects: root.service ? root.service.useLiquidGlass : true
                      inkColor: root.service ? root.service.widgetInkColor : "#FFFFFF"
                      mutedColor: root.service ? root.service.widgetMutedColor : Qt.rgba(1, 1, 1, 0.70)
                      subtleColor: root.service ? root.service.widgetSubtleColor : Qt.rgba(1, 1, 1, 0.34)
                      dividerColor: root.service ? root.service.widgetDividerColor : Qt.rgba(1, 1, 1, 0.20)
                      pillBgColor: root.service ? root.service.widgetPillBgColor : Qt.rgba(1, 1, 1, 0.22)
                      pillBorderColor: root.service ? root.service.widgetPillBorderColor : Qt.rgba(1, 1, 1, 0.38)
                      city: root.service ? root.service.weatherCity : "Chicago"
                      tempC: root.service ? root.service.weatherTempC : 28
                      feelsLikeC: root.service ? root.service.weatherFeelsLikeC : 38
                      weatherCode: root.service ? root.service.weatherCode : 1
                      isDay: root.service ? root.service.weatherIsDay : true
                      conditionLabel: root.service ? root.service.weatherCondition : "sunny"
                      nextHours: root.service ? root.service.weatherNextHours : 4
                      highC: root.service ? root.service.weatherHighC : 30
                      lowC: root.service ? root.service.weatherLowC : 21
                      humidity: root.service ? root.service.weatherHumidity : 62
                      windKmh: root.service ? root.service.weatherWindKmh : 14
                      hourlyItems: root.service ? root.service.weatherHourly : []
                      hasData: root.service ? root.service.weatherHasData : true
                    }
                  }

                  RowLayout {
                    Layout.fillWidth: true
                    Text {
                      Layout.fillWidth: true
                      text: "Weather"
                      horizontalAlignment: Text.AlignHCenter
                      textFormat: Text.PlainText
                      color: Color.popups.text
                      font.family: Style.font.family
                      font.pixelSize: Style.font.body
                      font.bold: true
                    }
                  }
                }

                MouseArea {
                  id: weatherTileMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  preventStealing: true
                  cursorShape: root.dragWidgetTarget === "weather" ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                  onPressed: function(mouse) {
                    var pt = mapToItem(panelFocus, mouse.x, mouse.y)
                    root.startWidgetDrag("weather", pt.x, pt.y)
                  }
                  onPositionChanged: function(mouse) {
                    if (root.dragWidgetTarget !== "weather") return
                    var pt = mapToItem(panelFocus, mouse.x, mouse.y)
                    root.moveWidgetDrag(pt.x, pt.y)
                  }
                  onReleased: root.finishWidgetDrag()
                  onCanceled: root.dragWidgetTarget = ""
                }
              }

              // Music draggable preview card
              Rectangle {
                width: Style.space(80)
                height: Style.space(102)
                radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(12)) : 0
                color: musicTileMouse.containsMouse || root.dragWidgetTarget === "music"
                  ? Style.hoverFillFor(Color.popups.text, root.barAccentColor)
                  : "transparent"
                border.width: 0
                border.color: root.dragWidgetTarget === "music"
                  ? root.barAccentColor
                  : "transparent"

                ColumnLayout {
                  anchors.fill: parent
                  anchors.margins: 0
                  spacing: Style.space(4)

                  Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true

                    MusicWidget {
                      id: galleryMusic
                      enabled: false
                      anchors.centerIn: parent
                      musicStyle: root.service ? root.service.musicStyle : "artwork"
                      linkedApp: root.service ? root.service.musicLinkedApp : "auto"
                      useBrandColors: root.service ? root.service.isBrandTheme : false
                      scaleFactor: 1.0
                      scale: Math.min(
                        (parent.width - 4) / width,
                        (parent.height - 4) / height,
                        0.45
                      )
                      accentColor: root.service && root.service.followsBarAccent ? root.barAccentColor : inkColor
                      surfaceColor: root.service ? root.service.widgetSurfaceColor : Qt.rgba(1, 1, 1, 0.14)
                      outerBorderColor: root.service ? root.service.widgetOuterBorderColor : Qt.rgba(0, 0, 0, 0.14)
                      innerRimColor: root.service ? root.service.widgetInnerRimColor : Qt.rgba(1, 1, 1, 0.42)
                      sheenTopColor: root.service ? root.service.widgetSheenTopColor : Qt.rgba(1, 1, 1, 0.22)
                      sheenMidColor: root.service ? root.service.widgetSheenMidColor : Qt.rgba(1, 1, 1, 0.05)
                      sheenBottomColor: root.service ? root.service.widgetSheenBottomColor : Qt.rgba(1, 1, 1, 0.10)
                      showGlassEffects: root.service ? root.service.useLiquidGlass : true
                      inkColor: root.service ? root.service.widgetInkColor : "#FFFFFF"
                      mutedColor: root.service ? root.service.widgetMutedColor : Qt.rgba(1, 1, 1, 0.72)
                      pillBgColor: root.service ? root.service.widgetPillBgColor : Qt.rgba(0.08, 0.08, 0.10, 0.48)
                      pillBorderColor: root.service ? root.service.widgetPillBorderColor : Qt.rgba(1, 1, 1, 0.18)
                      hasPlayer: root.service ? (root.service.musicActivePlayer !== null) : false
                      trackTitle: (root.service && root.service.musicActivePlayer && root.service.musicActivePlayer.trackTitle)
                        ? root.service.musicActivePlayer.trackTitle
                        : "Now Playing"
                      trackArtist: (root.service && root.service.musicActivePlayer && root.service.musicActivePlayer.trackArtist)
                        ? root.service.musicActivePlayer.trackArtist
                        : "Music Player"
                      trackArtUrl: (root.service && root.service.musicActivePlayer && root.service.musicActivePlayer.trackArtUrl)
                        ? root.service.musicActivePlayer.trackArtUrl
                        : ""
                      isPlaying: (root.service && root.service.musicActivePlayer) ? !!root.service.musicActivePlayer.isPlaying : false
                      positionSec: root.service ? root.service.musicPositionSec : 52
                      durationSec: (root.service && root.service.musicActivePlayer && root.service.musicActivePlayer.lengthSupported)
                        ? root.service.musicActivePlayer.length
                        : 133
                      liked: root.service ? root.service.musicIsCurrentLiked() : true
                    }
                  }

                  RowLayout {
                    Layout.fillWidth: true
                    Text {
                      Layout.fillWidth: true
                      text: "Music"
                      horizontalAlignment: Text.AlignHCenter
                      textFormat: Text.PlainText
                      color: Color.popups.text
                      font.family: Style.font.family
                      font.pixelSize: Style.font.body
                      font.bold: true
                    }
                  }
                }

                MouseArea {
                  id: musicTileMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  preventStealing: true
                  cursorShape: root.dragWidgetTarget === "music" ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                  onPressed: function(mouse) {
                    var pt = mapToItem(panelFocus, mouse.x, mouse.y)
                    root.startWidgetDrag("music", pt.x, pt.y)
                  }
                  onPositionChanged: function(mouse) {
                    if (root.dragWidgetTarget !== "music") return
                    var pt = mapToItem(panelFocus, mouse.x, mouse.y)
                    root.moveWidgetDrag(pt.x, pt.y)
                  }
                  onReleased: root.finishWidgetDrag()
                  onCanceled: root.dragWidgetTarget = ""
                }
              }

              // AI Usage draggable preview card
              Rectangle {
                width: (root.service && (root.service.aiMode === "ring" || root.service.aiMode === "mascot")) ? Style.space(80) : Style.space(152)
                height: Style.space(102)
                radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(12)) : 0
                color: aiTileMouse.containsMouse || root.dragWidgetTarget === "ai"
                  ? Style.hoverFillFor(Color.popups.text, root.barAccentColor)
                  : "transparent"
                border.width: 0
                border.color: root.dragWidgetTarget === "ai"
                  ? root.barAccentColor
                  : "transparent"

                ColumnLayout {
                  anchors.fill: parent
                  anchors.margins: 0
                  spacing: Style.space(4)

                  Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true

                    AiUsageWidget {
                      enabled: false
                      anchors.centerIn: parent
                      aiMode: root.service ? root.service.aiMode : "hero"
                      windowMode: root.service ? root.service.aiWindowMode : "session"
                      displayMode: root.service ? root.service.aiDisplayMode : "used"
                      riseBarDark: root.service ? root.service.isRiseBarDark : false
                      mascotTheme: root.service ? root.service.aiMascotTheme : "auto"
                      mascotStyle: root.service ? root.service.aiMascotStyle : "auto"
                      mascotReadout: root.service ? root.service.aiMascotReadout : "percent"
                      useBrandColors: root.service ? (root.service.isBrandTheme || root.service.aiUseBrandColors) : false
                      activeTool: root.service ? root.service.aiTool : "antigravity"
                      authedAgents: root.service ? root.service.aiAuthedAgents : []
                      scaleFactor: 1.0
                      transformOrigin: Item.Center
                      scale: Math.min(0.42, (parent.width - 4) / Math.max(1, width), (parent.height - 4) / Math.max(1, height))
                      notchPitchBlack: root.service ? root.service.isNotchPitchBlack : false
                      monochromeDark: root.service ? root.service.isMonochromeDark : false
                      accentColor: root.service ? root.service.aiAccentColor : root.barAccentColor
                      surfaceColor: root.service ? root.service.widgetSurfaceColor : Qt.rgba(1, 1, 1, 0.14)
                      dragSurfaceColor: root.service ? root.service.widgetDragSurfaceColor : Qt.rgba(1, 1, 1, 0.22)
                      outerBorderColor: root.service ? root.service.widgetOuterBorderColor : Qt.rgba(0, 0, 0, 0.14)
                      innerRimColor: root.service ? root.service.widgetInnerRimColor : Qt.rgba(1, 1, 1, 0.42)
                      sheenTopColor: root.service ? root.service.widgetSheenTopColor : Qt.rgba(1, 1, 1, 0.22)
                      sheenMidColor: root.service ? root.service.widgetSheenMidColor : Qt.rgba(1, 1, 1, 0.05)
                      sheenBottomColor: root.service ? root.service.widgetSheenBottomColor : Qt.rgba(1, 1, 1, 0.10)
                      showGlassEffects: (root.service && root.service.aiMode === "mascot") ? false : (root.service ? root.service.useLiquidGlass : true)
                      inkColor: root.service ? root.service.widgetInkColor : "#FFFFFF"
                      mutedColor: root.service ? root.service.widgetMutedColor : Qt.rgba(1, 1, 1, 0.70)
                      dividerColor: root.service ? root.service.widgetDividerColor : Qt.rgba(1, 1, 1, 0.20)
                      pillBgColor: root.service ? root.service.widgetPillBgColor : Qt.rgba(1, 1, 1, 0.22)
                      pillBorderColor: root.service ? root.service.widgetPillBorderColor : Qt.rgba(1, 1, 1, 0.38)
                      hoverBgColor: root.service ? root.service.widgetHoverBgColor : Qt.rgba(1, 1, 1, 0.22)
                    }
                  }

                  RowLayout {
                    Layout.fillWidth: true
                    Text {
                      Layout.fillWidth: true
                      text: "AI Usage"
                      horizontalAlignment: Text.AlignHCenter
                      textFormat: Text.PlainText
                      color: Color.popups.text
                      font.family: Style.font.family
                      font.pixelSize: Style.font.body
                      font.bold: true
                    }
                  }
                }

                MouseArea {
                  id: aiTileMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  preventStealing: true
                  cursorShape: root.dragWidgetTarget === "ai" ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                  onPressed: function(mouse) {
                    var pt = mapToItem(panelFocus, mouse.x, mouse.y)
                    root.startWidgetDrag("ai", pt.x, pt.y)
                  }
                  onPositionChanged: function(mouse) {
                    if (root.dragWidgetTarget !== "ai") return
                    var pt = mapToItem(panelFocus, mouse.x, mouse.y)
                    root.moveWidgetDrag(pt.x, pt.y)
                  }
                  onReleased: root.finishWidgetDrag()
                  onCanceled: root.dragWidgetTarget = ""
                }
              }

              // Obsidian Notes draggable preview card
              Rectangle {
                width: Style.space(152)
                height: Style.space(102)
                radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, Style.space(12)) : 0
                color: obTileMouse.containsMouse || root.dragWidgetTarget === "obsidian"
                  ? Style.hoverFillFor(Color.popups.text, root.barAccentColor)
                  : "transparent"
                border.width: 0
                border.color: root.dragWidgetTarget === "obsidian"
                  ? root.barAccentColor
                  : "transparent"

                ColumnLayout {
                  anchors.fill: parent
                  anchors.margins: 0
                  spacing: Style.space(4)

                  Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true

                    ObsidianWidget {
                      enabled: false
                      anchors.centerIn: parent
                      obsidianStyle: root.service ? root.service.obsidianStyle : "compact"
                      useBrandColors: root.service ? root.service.isBrandTheme : false
                      scaleFactor: 1.0
                      transformOrigin: Item.Center
                      scale: Math.min(0.42, (parent.width - 4) / Math.max(1, width), (parent.height - 4) / Math.max(1, height))
                      accentColor: root.barAccentColor
                      surfaceColor: root.service ? root.service.widgetSurfaceColor : Qt.rgba(1, 1, 1, 0.14)
                      dragSurfaceColor: root.service ? root.service.widgetDragSurfaceColor : Qt.rgba(1, 1, 1, 0.22)
                      outerBorderColor: root.service ? root.service.widgetOuterBorderColor : Qt.rgba(0, 0, 0, 0.14)
                      innerRimColor: root.service ? root.service.widgetInnerRimColor : Qt.rgba(1, 1, 1, 0.42)
                      sheenTopColor: root.service ? root.service.widgetSheenTopColor : Qt.rgba(1, 1, 1, 0.22)
                      sheenMidColor: root.service ? root.service.widgetSheenMidColor : Qt.rgba(1, 1, 1, 0.05)
                      sheenBottomColor: root.service ? root.service.widgetSheenBottomColor : Qt.rgba(1, 1, 1, 0.10)
                      showGlassEffects: root.service ? root.service.useLiquidGlass : true
                      inkColor: root.service ? root.service.widgetInkColor : "#FFFFFF"
                      mutedColor: root.service ? root.service.widgetMutedColor : Qt.rgba(1, 1, 1, 0.70)
                      subtleColor: root.service ? root.service.widgetSubtleColor : Qt.rgba(1, 1, 1, 0.38)
                      dividerColor: root.service ? root.service.widgetDividerColor : Qt.rgba(1, 1, 1, 0.20)
                      pillBgColor: root.service ? root.service.widgetPillBgColor : Qt.rgba(1, 1, 1, 0.22)
                      pillBorderColor: root.service ? root.service.widgetPillBorderColor : Qt.rgba(1, 1, 1, 0.38)
                      hoverBgColor: root.service ? root.service.widgetHoverBgColor : Qt.rgba(1, 1, 1, 0.22)
                      activeVaultName: root.service ? root.service.obsidianActiveVaultName : "Vault"
                      activeNoteTitle: root.service ? root.service.obsidianActiveNoteTitle : "Inbox"
                      activeNotePreview: root.service ? root.service.obsidianActiveNotePreview : ""
                      activeNoteTasks: root.service ? root.service.obsidianActiveNoteTasks : []
                      activeNoteOpenTasks: root.service ? root.service.obsidianActiveNoteOpenTasks : 0
                      activeNoteDoneTasks: root.service ? root.service.obsidianActiveNoteDoneTasks : 0
                    }
                  }

                  RowLayout {
                    Layout.fillWidth: true
                    Text {
                      Layout.fillWidth: true
                      text: "Obsidian"
                      horizontalAlignment: Text.AlignHCenter
                      textFormat: Text.PlainText
                      color: Color.popups.text
                      font.family: Style.font.family
                      font.pixelSize: Style.font.body
                      font.bold: true
                    }
                  }
                }

                MouseArea {
                  id: obTileMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  preventStealing: true
                  cursorShape: root.dragWidgetTarget === "obsidian" ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                  onPressed: function(mouse) {
                    var pt = mapToItem(panelFocus, mouse.x, mouse.y)
                    root.startWidgetDrag("obsidian", pt.x, pt.y)
                  }
                  onPositionChanged: function(mouse) {
                    if (root.dragWidgetTarget !== "obsidian") return
                    var pt = mapToItem(panelFocus, mouse.x, mouse.y)
                    root.moveWidgetDrag(pt.x, pt.y)
                  }
                  onReleased: root.finishWidgetDrag()
                  onCanceled: root.dragWidgetTarget = ""
                }
              }
            }

            PanelSeparator {
              Layout.fillWidth: true
              foreground: Color.popups.text
            }

            // General section
            PanelSectionHeader {
              text: "General"
              foreground: Color.popups.text
            }

            RowLayout {
              Layout.fillWidth: true
              spacing: Style.space(12)

              ColumnLayout {
                Layout.fillWidth: true
                spacing: Style.space(1)

                Text {
                  text: "Lock positions & size"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                }

                Text {
                  text: "Prevent accidental dragging or corner resizing"
                  textFormat: Text.PlainText
                  color: Qt.rgba(Color.popups.text.r, Color.popups.text.g, Color.popups.text.b, 0.58)
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                }
              }

              ToggleSwitch {
                checked: root.service ? root.service.widgetsLocked : false
                onToggled: if (root.service) root.service.setWidgetsLocked(!root.service.widgetsLocked)
              }
            }

            RowLayout {
              Layout.fillWidth: true
              spacing: Style.space(12)

              ColumnLayout {
                Layout.fillWidth: true
                spacing: Style.space(1)

                Text {
                  text: "Auto-align on drag"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                }

                Text {
                  text: "Snap edges and spacing to screen and other widgets"
                  textFormat: Text.PlainText
                  color: Qt.rgba(Color.popups.text.r, Color.popups.text.g, Color.popups.text.b, 0.58)
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                }
              }

              ToggleSwitch {
                checked: root.service ? root.service.snapAlign : true
                onToggled: if (root.service) root.service.setSnapAlign(!root.service.snapAlign)
              }
            }

            RowLayout {
              Layout.fillWidth: true
              spacing: Style.space(12)

              Text {
                text: "Corner radius"
                textFormat: Text.PlainText
                color: Color.popups.text
                font.family: Style.font.family
                font.pixelSize: Style.font.body
                Layout.preferredWidth: Style.space(96)
              }

              PanelSlider {
                Layout.fillWidth: true
                minimum: 0
                maximum: 36
                step: 2
                value: root.service ? root.service.widgetRadius : 24
                fillColor: root.barAccentColor
                knobColor: Color.popups.text
                tickColor: Color.popups.background
                onMoved: function(val) {
                  if (root.service) root.service.widgetRadius = Math.round(val)
                }
                onReleased: function(val) {
                  if (root.service) root.service.setWidgetRadius(val)
                }
              }

              Text {
                text: (root.service ? root.service.widgetRadius : 24) + "px"
                textFormat: Text.PlainText
                color: Qt.rgba(Color.popups.text.r, Color.popups.text.g, Color.popups.text.b, 0.78)
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
                horizontalAlignment: Text.AlignRight
                Layout.preferredWidth: Style.space(44)
              }
            }

            RowLayout {
              Layout.fillWidth: true
              spacing: Style.space(12)

              Text {
                text: "Uniform size"
                textFormat: Text.PlainText
                color: Color.popups.text
                font.family: Style.font.family
                font.pixelSize: Style.font.body
                Layout.preferredWidth: Style.space(96)
              }

              PanelSlider {
                Layout.fillWidth: true
                minimum: 0.75
                maximum: 1.75
                step: 0.05
                value: root.service ? root.service.uniformScale : 1.0
                fillColor: root.barAccentColor
                knobColor: Color.popups.text
                tickColor: Color.popups.background
                onMoved: function(val) {
                  if (root.service) root.service.setAllWidgetsScale(val)
                }
                onReleased: function(val) {
                  if (root.service) root.service.setAllWidgetsScale(val)
                }
              }

              Text {
                text: root.formatScale(root.service ? root.service.uniformScale : 1.0)
                textFormat: Text.PlainText
                color: Qt.rgba(Color.popups.text.r, Color.popups.text.g, Color.popups.text.b, 0.78)
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
                horizontalAlignment: Text.AlignRight
                Layout.preferredWidth: Style.space(44)
              }
            }

            RowLayout {
              Layout.fillWidth: true
              spacing: Style.space(12)

              Text {
                Layout.fillWidth: true
                text: "Theme"
                textFormat: Text.PlainText
                color: Color.popups.text
                font.family: Style.font.family
                font.pixelSize: Style.font.body
              }

              ButtonGroup {
                foreground: Color.popups.text
                background: Color.popups.background
                value: root.service ? root.service.glassTheme : "auto"
                options: [
                  { value: "auto", label: "Auto" },
                  { value: "dark", label: "Dark" },
                  { value: "light", label: "Light" },
                  { value: "brand", label: "Brand" }
                ]
                onChanged: function(val) {
                  if (root.service) root.service.setGlassTheme(val)
                }
              }
            }

            PanelSeparator {
              Layout.fillWidth: true
              foreground: Color.popups.text
            }

            // Clock Widget section
            RowLayout {
              Layout.fillWidth: true
              spacing: Style.space(12)

              Item {
                Layout.fillWidth: true
                implicitHeight: clockHdrRow.implicitHeight + Style.space(8)

                RowLayout {
                  id: clockHdrRow
                  anchors.fill: parent
                  spacing: Style.space(8)

                  Text {
                    text: root.expandedWidget === "clock" ? "▾" : "▸"
                    textFormat: Text.PlainText
                    color: root.expandedWidget === "clock" ? root.barAccentColor : Qt.rgba(Color.popups.text.r, Color.popups.text.g, Color.popups.text.b, 0.6)
                    font.family: Style.font.family
                    font.pixelSize: Style.font.body
                  }

                  PanelSectionHeader {
                    Layout.fillWidth: true
                    text: "Clock Widget"
                    foreground: Color.popups.text
                  }
                }

                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.expandedWidget = (root.expandedWidget === "clock" ? "" : "clock")
                }
              }

              ToggleSwitch {
                checked: root.service ? root.service.clockVisible : true
                onToggled: if (root.service) root.service.setWidgetVisible("clock", !root.service.clockVisible)
              }
            }

            ColumnLayout {
              Layout.fillWidth: true
              visible: root.expandedWidget === "clock"
              spacing: Style.space(10)
              enabled: !root.service || root.service.clockVisible
              opacity: enabled ? 1.0 : 0.45

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)

                Text {
                  Layout.fillWidth: true
                  text: "Style"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                }

                ButtonGroup {
                  foreground: Color.popups.text
                  background: Color.popups.background
                  value: root.service ? root.service.clockStyle : "digital"
                  options: [
                    { value: "analog", label: "Analog" },
                    { value: "digital", label: "Digital" },
                    { value: "hybrid", label: "Hybrid" }
                  ]
                  onChanged: function(val) {
                    if (root.service) root.service.setClockStyle(val)
                  }
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)

                Text {
                  text: "Scale"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                  Layout.preferredWidth: Style.space(64)
                }

                PanelSlider {
                  Layout.fillWidth: true
                  minimum: 0.75
                  maximum: 1.75
                  step: 0.05
                  value: root.service ? root.service.clockScale : 1.0
                  fillColor: root.barAccentColor
                  knobColor: Color.popups.text
                  tickColor: Color.popups.background
                  onMoved: function(val) {
                    if (root.service) {
                      root.service.clockScale = val
                    }
                  }
                  onReleased: function(val) {
                    if (root.service) root.service.setWidgetScale("clock", val)
                  }
                }

                Text {
                  text: root.formatScale(root.service ? root.service.clockScale : 1.0)
                  textFormat: Text.PlainText
                  color: Qt.rgba(Color.popups.text.r, Color.popups.text.g, Color.popups.text.b, 0.78)
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                  horizontalAlignment: Text.AlignRight
                  Layout.preferredWidth: Style.space(44)
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)

                Text {
                  text: "Width"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                  Layout.preferredWidth: Style.space(64)
                }

                PanelSlider {
                  Layout.fillWidth: true
                  minimum: 135
                  maximum: 640
                  step: 4
                  value: root.service ? root.service.clockCardWidth : 180
                  fillColor: root.barAccentColor
                  knobColor: Color.popups.text
                  tickColor: Color.popups.background
                  onMoved: function(val) {
                    if (root.service) root.service.setWidgetSize("clock", val, root.service.clockCardHeight, false)
                  }
                  onReleased: function(val) {
                    if (root.service) root.service.setWidgetSize("clock", val, root.service.clockCardHeight, true)
                  }
                }

                Text {
                  text: (root.service ? root.service.clockCardWidth : 180) + "px"
                  textFormat: Text.PlainText
                  color: Qt.rgba(Color.popups.text.r, Color.popups.text.g, Color.popups.text.b, 0.78)
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                  horizontalAlignment: Text.AlignRight
                  Layout.preferredWidth: Style.space(44)
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)

                Text {
                  text: "Height"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                  Layout.preferredWidth: Style.space(64)
                }

                PanelSlider {
                  Layout.fillWidth: true
                  minimum: 135
                  maximum: 540
                  step: 4
                  value: root.service ? root.service.clockCardHeight : 180
                  fillColor: root.barAccentColor
                  knobColor: Color.popups.text
                  tickColor: Color.popups.background
                  onMoved: function(val) {
                    if (root.service) root.service.setWidgetSize("clock", root.service.clockCardWidth, val, false)
                  }
                  onReleased: function(val) {
                    if (root.service) root.service.setWidgetSize("clock", root.service.clockCardWidth, val, true)
                  }
                }

                Text {
                  text: (root.service ? root.service.clockCardHeight : 180) + "px"
                  textFormat: Text.PlainText
                  color: Qt.rgba(Color.popups.text.r, Color.popups.text.g, Color.popups.text.b, 0.78)
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                  horizontalAlignment: Text.AlignRight
                  Layout.preferredWidth: Style.space(44)
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)
                visible: root.screenOptions.length > 0

                Text {
                  Layout.fillWidth: true
                  text: "Monitor"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                }

                Dropdown {
                  Layout.preferredWidth: Style.space(210)
                  showLabel: false
                  options: root.screenOptions
                  value: root.service && root.service.clockPos ? root.service.clockPos.screen : ""
                  onChanged: function(val) {
                    if (root.service) root.service.setWidgetScreen("clock", val)
                  }
                }
              }
            }

            PanelSeparator {
              Layout.fillWidth: true
              foreground: Color.popups.text
            }

            // Calendar Widget section
            RowLayout {
              Layout.fillWidth: true
              spacing: Style.space(12)

              Item {
                Layout.fillWidth: true
                implicitHeight: calHdrRow.implicitHeight + Style.space(8)

                RowLayout {
                  id: calHdrRow
                  anchors.fill: parent
                  spacing: Style.space(8)

                  Text {
                    text: root.expandedWidget === "calendar" ? "▾" : "▸"
                    textFormat: Text.PlainText
                    color: root.expandedWidget === "calendar" ? root.barAccentColor : Qt.rgba(Color.popups.text.r, Color.popups.text.g, Color.popups.text.b, 0.6)
                    font.family: Style.font.family
                    font.pixelSize: Style.font.body
                  }

                  PanelSectionHeader {
                    Layout.fillWidth: true
                    text: "Calendar Widget"
                    foreground: Color.popups.text
                  }
                }

                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.expandedWidget = (root.expandedWidget === "calendar" ? "" : "calendar")
                }
              }

              ToggleSwitch {
                checked: root.service ? root.service.calendarVisible : true
                onToggled: if (root.service) root.service.setWidgetVisible("calendar", !root.service.calendarVisible)
              }
            }

            ColumnLayout {
              Layout.fillWidth: true
              visible: root.expandedWidget === "calendar"
              spacing: Style.space(10)
              enabled: !root.service || root.service.calendarVisible
              opacity: enabled ? 1.0 : 0.45

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)

                Text {
                  Layout.fillWidth: true
                  text: "Style"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                }

                ButtonGroup {
                  foreground: Color.popups.text
                  background: Color.popups.background
                  value: root.service ? root.service.calendarStyle : "extended"
                  options: [
                    { value: "today", label: "Today" },
                    { value: "month", label: "Month" },
                    { value: "extended", label: "Extended" }
                  ]
                  onChanged: function(val) {
                    if (root.service) root.service.setCalendarStyle(val)
                  }
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)

                Text {
                  text: "Scale"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                  Layout.preferredWidth: Style.space(64)
                }

                PanelSlider {
                  Layout.fillWidth: true
                  minimum: 0.75
                  maximum: 1.75
                  step: 0.05
                  value: root.service ? root.service.calendarScale : 1.0
                  fillColor: root.barAccentColor
                  knobColor: Color.popups.text
                  tickColor: Color.popups.background
                  onMoved: function(val) {
                    if (root.service) {
                      root.service.calendarScale = val
                    }
                  }
                  onReleased: function(val) {
                    if (root.service) root.service.setWidgetScale("calendar", val)
                  }
                }

                Text {
                  text: root.formatScale(root.service ? root.service.calendarScale : 1.0)
                  textFormat: Text.PlainText
                  color: Qt.rgba(Color.popups.text.r, Color.popups.text.g, Color.popups.text.b, 0.78)
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                  horizontalAlignment: Text.AlignRight
                  Layout.preferredWidth: Style.space(44)
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)

                Text {
                  text: "Width"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                  Layout.preferredWidth: Style.space(64)
                }

                PanelSlider {
                  Layout.fillWidth: true
                  minimum: 135
                  maximum: 680
                  step: 4
                  value: root.service ? root.service.calendarCardWidth : 344
                  fillColor: root.barAccentColor
                  knobColor: Color.popups.text
                  tickColor: Color.popups.background
                  onMoved: function(val) {
                    if (root.service) root.service.setWidgetSize("calendar", val, root.service.calendarCardHeight, false)
                  }
                  onReleased: function(val) {
                    if (root.service) root.service.setWidgetSize("calendar", val, root.service.calendarCardHeight, true)
                  }
                }

                Text {
                  text: (root.service ? root.service.calendarCardWidth : 344) + "px"
                  textFormat: Text.PlainText
                  color: Qt.rgba(Color.popups.text.r, Color.popups.text.g, Color.popups.text.b, 0.78)
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                  horizontalAlignment: Text.AlignRight
                  Layout.preferredWidth: Style.space(44)
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)

                Text {
                  text: "Height"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                  Layout.preferredWidth: Style.space(64)
                }

                PanelSlider {
                  Layout.fillWidth: true
                  minimum: 135
                  maximum: 540
                  step: 4
                  value: root.service ? root.service.calendarCardHeight : 180
                  fillColor: root.barAccentColor
                  knobColor: Color.popups.text
                  tickColor: Color.popups.background
                  onMoved: function(val) {
                    if (root.service) root.service.setWidgetSize("calendar", root.service.calendarCardWidth, val, false)
                  }
                  onReleased: function(val) {
                    if (root.service) root.service.setWidgetSize("calendar", root.service.calendarCardWidth, val, true)
                  }
                }

                Text {
                  text: (root.service ? root.service.calendarCardHeight : 180) + "px"
                  textFormat: Text.PlainText
                  color: Qt.rgba(Color.popups.text.r, Color.popups.text.g, Color.popups.text.b, 0.78)
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                  horizontalAlignment: Text.AlignRight
                  Layout.preferredWidth: Style.space(44)
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)
                visible: root.screenOptions.length > 0

                Text {
                  Layout.fillWidth: true
                  text: "Monitor"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                }

                Dropdown {
                  Layout.preferredWidth: Style.space(210)
                  showLabel: false
                  options: root.screenOptions
                  value: root.service && root.service.calendarPos ? root.service.calendarPos.screen : ""
                  onChanged: function(val) {
                    if (root.service) root.service.setWidgetScreen("calendar", val)
                  }
                }
              }
            }

            PanelSeparator {
              Layout.fillWidth: true
              foreground: Color.popups.text
            }

            // GitHub Contributions Widget section
            RowLayout {
              Layout.fillWidth: true
              spacing: Style.space(12)

              Item {
                Layout.fillWidth: true
                implicitHeight: ghHdrRow.implicitHeight + Style.space(8)

                RowLayout {
                  id: ghHdrRow
                  anchors.fill: parent
                  spacing: Style.space(8)

                  Text {
                    text: root.expandedWidget === "github" ? "▾" : "▸"
                    textFormat: Text.PlainText
                    color: root.expandedWidget === "github" ? root.barAccentColor : Qt.rgba(Color.popups.text.r, Color.popups.text.g, Color.popups.text.b, 0.6)
                    font.family: Style.font.family
                    font.pixelSize: Style.font.body
                  }

                  PanelSectionHeader {
                    Layout.fillWidth: true
                    text: "GitHub Contributions"
                    foreground: Color.popups.text
                  }
                }

                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.expandedWidget = (root.expandedWidget === "github" ? "" : "github")
                }
              }

              ToggleSwitch {
                checked: root.service ? root.service.githubVisible : true
                onToggled: if (root.service) root.service.setWidgetVisible("github", !root.service.githubVisible)
              }
            }

            ColumnLayout {
              Layout.fillWidth: true
              visible: root.expandedWidget === "github"
              spacing: Style.space(10)
              enabled: !root.service || root.service.githubVisible
              opacity: enabled ? 1.0 : 0.45

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)

                Text {
                  Layout.fillWidth: true
                  text: "Style"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                }

                ButtonGroup {
                  foreground: Color.popups.text
                  background: Color.popups.background
                  value: root.service ? root.service.githubStyle : "compact"
                  options: [
                    { value: "minimal", label: "Minimal" },
                    { value: "compact", label: "Compact" },
                    { value: "full", label: "Full" }
                  ]
                  onChanged: function(val) {
                    if (root.service) root.service.setGithubStyle(val)
                  }
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)

                Text {
                  Layout.fillWidth: true
                  text: "Colors"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                }

                ButtonGroup {
                  foreground: Color.popups.text
                  background: Color.popups.background
                  value: root.service ? root.service.githubColorMode : "green"
                  options: [
                    { value: "green", label: "GitHub" },
                    { value: "accent", label: "Accent" }
                  ]
                  onChanged: function(val) {
                    if (root.service) root.service.setGithubColorMode(val)
                  }
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)

                Text {
                  text: "Scale"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                  Layout.preferredWidth: Style.space(64)
                }

                PanelSlider {
                  Layout.fillWidth: true
                  minimum: 0.75
                  maximum: 1.75
                  step: 0.05
                  value: root.service ? root.service.githubScale : 1.0
                  fillColor: root.barAccentColor
                  knobColor: Color.popups.text
                  tickColor: Color.popups.background
                  onMoved: function(val) {
                    if (root.service) {
                      root.service.githubScale = val
                    }
                  }
                  onReleased: function(val) {
                    if (root.service) root.service.setWidgetScale("github", val)
                  }
                }

                Text {
                  text: root.formatScale(root.service ? root.service.githubScale : 1.0)
                  textFormat: Text.PlainText
                  color: Qt.rgba(Color.popups.text.r, Color.popups.text.g, Color.popups.text.b, 0.78)
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                  horizontalAlignment: Text.AlignRight
                  Layout.preferredWidth: Style.space(44)
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)

                Text {
                  text: "Width"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                  Layout.preferredWidth: Style.space(64)
                }

                PanelSlider {
                  Layout.fillWidth: true
                  minimum: 135
                  maximum: 720
                  step: 4
                  value: root.service ? root.service.githubCardWidth : 344
                  fillColor: root.barAccentColor
                  knobColor: Color.popups.text
                  tickColor: Color.popups.background
                  onMoved: function(val) {
                    if (root.service) root.service.setWidgetSize("github", val, root.service.githubCardHeight, false)
                  }
                  onReleased: function(val) {
                    if (root.service) root.service.setWidgetSize("github", val, root.service.githubCardHeight, true)
                  }
                }

                Text {
                  text: (root.service ? root.service.githubCardWidth : 344) + "px"
                  textFormat: Text.PlainText
                  color: Qt.rgba(Color.popups.text.r, Color.popups.text.g, Color.popups.text.b, 0.78)
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                  horizontalAlignment: Text.AlignRight
                  Layout.preferredWidth: Style.space(44)
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)

                Text {
                  text: "Height"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                  Layout.preferredWidth: Style.space(64)
                }

                PanelSlider {
                  Layout.fillWidth: true
                  minimum: 135
                  maximum: 540
                  step: 4
                  value: root.service ? root.service.githubCardHeight : 180
                  fillColor: root.barAccentColor
                  knobColor: Color.popups.text
                  tickColor: Color.popups.background
                  onMoved: function(val) {
                    if (root.service) root.service.setWidgetSize("github", root.service.githubCardWidth, val, false)
                  }
                  onReleased: function(val) {
                    if (root.service) root.service.setWidgetSize("github", root.service.githubCardWidth, val, true)
                  }
                }

                Text {
                  text: (root.service ? root.service.githubCardHeight : 180) + "px"
                  textFormat: Text.PlainText
                  color: Qt.rgba(Color.popups.text.r, Color.popups.text.g, Color.popups.text.b, 0.78)
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                  horizontalAlignment: Text.AlignRight
                  Layout.preferredWidth: Style.space(44)
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)
                visible: root.screenOptions.length > 0

                Text {
                  Layout.fillWidth: true
                  text: "Monitor"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                }

                Dropdown {
                  Layout.preferredWidth: Style.space(210)
                  showLabel: false
                  options: root.screenOptions
                  value: root.service && root.service.githubPos ? root.service.githubPos.screen : ""
                  onChanged: function(val) {
                    if (root.service) root.service.setWidgetScreen("github", val)
                  }
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(8)

                Text {
                  Layout.fillWidth: true
                  text: "Username"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                }

                TextField {
                  id: ghUserField
                  Layout.preferredWidth: Style.space(160)
                  foreground: Color.popups.text
                  placeholderText: "Auto (gh viewer)"
                  text: root.service ? root.service.githubUsername : ""
                  onAccepted: if (root.service) root.service.setGithubUsername(text)
                  onEditingFinished: if (root.service) root.service.setGithubUsername(text)
                }

                Button {
                  text: root.service && root.service.githubLoading ? "..." : "Refresh"
                  bordered: true
                  foreground: Color.popups.text
                  onClicked: if (root.service) root.service.refreshGithub()
                }
              }
            }

            PanelSeparator {
              Layout.fillWidth: true
              foreground: Color.popups.text
            }

            // Weather section
            RowLayout {
              Layout.fillWidth: true
              spacing: Style.space(12)

              Item {
                Layout.fillWidth: true
                implicitHeight: weatherHdrRow.implicitHeight + Style.space(8)

                RowLayout {
                  id: weatherHdrRow
                  anchors.fill: parent
                  spacing: Style.space(8)

                  Text {
                    text: root.expandedWidget === "weather" ? "▾" : "▸"
                    textFormat: Text.PlainText
                    color: root.expandedWidget === "weather" ? root.barAccentColor : Qt.rgba(Color.popups.text.r, Color.popups.text.g, Color.popups.text.b, 0.6)
                    font.family: Style.font.family
                    font.pixelSize: Style.font.body
                  }

                  PanelSectionHeader {
                    Layout.fillWidth: true
                    text: "Weather"
                    foreground: Color.popups.text
                  }
                }

                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.expandedWidget = (root.expandedWidget === "weather" ? "" : "weather")
                }
              }

              ToggleSwitch {
                checked: root.service ? root.service.weatherVisible : true
                onToggled: if (root.service) root.service.setWidgetVisible("weather", !root.service.weatherVisible)
              }
            }

            ColumnLayout {
              Layout.fillWidth: true
              visible: root.expandedWidget === "weather"
              spacing: Style.space(10)
              enabled: !root.service || root.service.weatherVisible
              opacity: enabled ? 1.0 : 0.45

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)

                Text {
                  Layout.fillWidth: true
                  text: "Style"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                }

                ButtonGroup {
                  foreground: Color.popups.text
                  background: Color.popups.background
                  value: root.service ? root.service.weatherStyle : "compact"
                  options: [
                    { value: "compact", label: "Compact" },
                    { value: "extended", label: "Extended" }
                  ]
                  onChanged: function(val) {
                    if (root.service) root.service.setWeatherStyle(val)
                  }
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)

                Text {
                  Layout.fillWidth: true
                  text: "Units"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                }

                ButtonGroup {
                  foreground: Color.popups.text
                  background: Color.popups.background
                  value: root.service ? root.service.weatherUnit : "c"
                  options: [
                    { value: "c", label: "°C" },
                    { value: "f", label: "°F" }
                  ]
                  onChanged: function(val) {
                    if (root.service) root.service.setWeatherUnit(val)
                  }
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)

                Text {
                  text: "Scale"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                  Layout.preferredWidth: Style.space(64)
                }

                PanelSlider {
                  Layout.fillWidth: true
                  minimum: 0.75
                  maximum: 1.75
                  step: 0.05
                  value: root.service ? root.service.weatherScale : 1.0
                  fillColor: root.barAccentColor
                  knobColor: Color.popups.text
                  tickColor: Color.popups.background
                  onMoved: function(val) {
                    if (root.service) {
                      root.service.weatherScale = val
                    }
                  }
                  onReleased: function(val) {
                    if (root.service) root.service.setWidgetScale("weather", val)
                  }
                }

                Text {
                  text: root.formatScale(root.service ? root.service.weatherScale : 1.0)
                  textFormat: Text.PlainText
                  color: Qt.rgba(Color.popups.text.r, Color.popups.text.g, Color.popups.text.b, 0.78)
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                  horizontalAlignment: Text.AlignRight
                  Layout.preferredWidth: Style.space(44)
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)

                Text {
                  text: "Width"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                  Layout.preferredWidth: Style.space(64)
                }

                PanelSlider {
                  Layout.fillWidth: true
                  minimum: 135
                  maximum: 680
                  step: 4
                  value: root.service ? root.service.weatherCardWidth : 180
                  fillColor: root.barAccentColor
                  knobColor: Color.popups.text
                  tickColor: Color.popups.background
                  onMoved: function(val) {
                    if (root.service) root.service.setWidgetSize("weather", val, root.service.weatherCardHeight, false)
                  }
                  onReleased: function(val) {
                    if (root.service) root.service.setWidgetSize("weather", val, root.service.weatherCardHeight, true)
                  }
                }

                Text {
                  text: (root.service ? root.service.weatherCardWidth : 180) + "px"
                  textFormat: Text.PlainText
                  color: Qt.rgba(Color.popups.text.r, Color.popups.text.g, Color.popups.text.b, 0.78)
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                  horizontalAlignment: Text.AlignRight
                  Layout.preferredWidth: Style.space(44)
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)

                Text {
                  text: "Height"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                  Layout.preferredWidth: Style.space(64)
                }

                PanelSlider {
                  Layout.fillWidth: true
                  minimum: 135
                  maximum: 540
                  step: 4
                  value: root.service ? root.service.weatherCardHeight : 180
                  fillColor: root.barAccentColor
                  knobColor: Color.popups.text
                  tickColor: Color.popups.background
                  onMoved: function(val) {
                    if (root.service) root.service.setWidgetSize("weather", root.service.weatherCardWidth, val, false)
                  }
                  onReleased: function(val) {
                    if (root.service) root.service.setWidgetSize("weather", root.service.weatherCardWidth, val, true)
                  }
                }

                Text {
                  text: (root.service ? root.service.weatherCardHeight : 180) + "px"
                  textFormat: Text.PlainText
                  color: Qt.rgba(Color.popups.text.r, Color.popups.text.g, Color.popups.text.b, 0.78)
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                  horizontalAlignment: Text.AlignRight
                  Layout.preferredWidth: Style.space(44)
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)
                visible: root.screenOptions.length > 0

                Text {
                  Layout.fillWidth: true
                  text: "Monitor"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                }

                Dropdown {
                  Layout.preferredWidth: Style.space(210)
                  showLabel: false
                  options: root.screenOptions
                  value: root.service && root.service.weatherPos ? root.service.weatherPos.screen : ""
                  onChanged: function(val) {
                    if (root.service) root.service.setWidgetScreen("weather", val)
                  }
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(8)

                Text {
                  Layout.fillWidth: true
                  text: "City"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                }

                TextField {
                  id: weatherLocField
                  Layout.preferredWidth: Style.space(160)
                  foreground: Color.popups.text
                  placeholderText: "Auto (IP)"
                  text: root.service ? root.service.weatherLocation : ""
                  onAccepted: if (root.service) root.service.setWeatherLocation(text)
                  onEditingFinished: if (root.service) root.service.setWeatherLocation(text)
                }

                Button {
                  text: root.service && root.service.weatherLoading ? "..." : "Refresh"
                  bordered: true
                  foreground: Color.popups.text
                  onClicked: if (root.service) root.service.refreshWeather()
                }
              }
            }

            PanelSeparator {
              Layout.fillWidth: true
              foreground: Color.popups.text
            }

            // Music section
            RowLayout {
              Layout.fillWidth: true
              spacing: Style.space(12)

              Item {
                Layout.fillWidth: true
                implicitHeight: musicHdrRow.implicitHeight + Style.space(8)

                RowLayout {
                  id: musicHdrRow
                  anchors.fill: parent
                  spacing: Style.space(8)

                  Text {
                    text: root.expandedWidget === "music" ? "▾" : "▸"
                    textFormat: Text.PlainText
                    color: root.expandedWidget === "music" ? root.barAccentColor : Qt.rgba(Color.popups.text.r, Color.popups.text.g, Color.popups.text.b, 0.6)
                    font.family: Style.font.family
                    font.pixelSize: Style.font.body
                  }

                  PanelSectionHeader {
                    Layout.fillWidth: true
                    text: "Music"
                    foreground: Color.popups.text
                  }
                }

                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.expandedWidget = (root.expandedWidget === "music" ? "" : "music")
                }
              }

              ToggleSwitch {
                checked: root.service ? root.service.musicVisible : true
                onToggled: if (root.service) root.service.setWidgetVisible("music", !root.service.musicVisible)
              }
            }

            ColumnLayout {
              Layout.fillWidth: true
              visible: root.expandedWidget === "music"
              spacing: Style.space(10)
              enabled: !root.service || root.service.musicVisible
              opacity: enabled ? 1.0 : 0.45

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)

                Text {
                  Layout.fillWidth: true
                  text: "Style"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                }

                ButtonGroup {
                  foreground: Color.popups.text
                  background: Color.popups.background
                  value: root.service ? root.service.musicStyle : "artwork"
                  options: [
                    { value: "artwork", label: "Compact" },
                    { value: "wide", label: "Wide" }
                  ]
                  onChanged: function(val) {
                    if (root.service) root.service.setMusicStyle(val)
                  }
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)

                Text {
                  Layout.fillWidth: true
                  text: "Linked App"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                }

                ButtonGroup {
                  foreground: Color.popups.text
                  background: Color.popups.background
                  value: root.service ? root.service.musicLinkedApp : "spotify"
                  options: [
                    { value: "auto", label: "Auto" },
                    { value: "spotify", label: "Spotify" },
                    { value: "youtube-music", label: "YouTube" }
                  ]
                  onChanged: function(val) {
                    if (root.service) root.service.setMusicLinkedApp(val)
                  }
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)

                Text {
                  text: "Scale"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                  Layout.preferredWidth: Style.space(64)
                }

                PanelSlider {
                  Layout.fillWidth: true
                  minimum: 0.75
                  maximum: 1.75
                  step: 0.05
                  value: root.service ? root.service.musicScale : 1.0
                  fillColor: root.barAccentColor
                  knobColor: Color.popups.text
                  tickColor: Color.popups.background
                  onMoved: function(val) {
                    if (root.service) {
                      root.service.musicScale = val
                    }
                  }
                  onReleased: function(val) {
                    if (root.service) root.service.setWidgetScale("music", val)
                  }
                }

                Text {
                  text: root.formatScale(root.service ? root.service.musicScale : 1.0)
                  textFormat: Text.PlainText
                  color: Qt.rgba(Color.popups.text.r, Color.popups.text.g, Color.popups.text.b, 0.78)
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                  horizontalAlignment: Text.AlignRight
                  Layout.preferredWidth: Style.space(44)
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)

                Text {
                  text: "Width"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                  Layout.preferredWidth: Style.space(64)
                }

                PanelSlider {
                  Layout.fillWidth: true
                  minimum: 135
                  maximum: 680
                  step: 4
                  value: root.service ? root.service.musicCardWidth : 180
                  fillColor: root.barAccentColor
                  knobColor: Color.popups.text
                  tickColor: Color.popups.background
                  onMoved: function(val) {
                    if (root.service) root.service.setWidgetSize("music", val, root.service.musicCardHeight, false)
                  }
                  onReleased: function(val) {
                    if (root.service) root.service.setWidgetSize("music", val, root.service.musicCardHeight, true)
                  }
                }

                Text {
                  text: (root.service ? root.service.musicCardWidth : 180) + "px"
                  textFormat: Text.PlainText
                  color: Qt.rgba(Color.popups.text.r, Color.popups.text.g, Color.popups.text.b, 0.78)
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                  horizontalAlignment: Text.AlignRight
                  Layout.preferredWidth: Style.space(44)
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)

                Text {
                  text: "Height"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                  Layout.preferredWidth: Style.space(64)
                }

                PanelSlider {
                  Layout.fillWidth: true
                  minimum: 135
                  maximum: 540
                  step: 4
                  value: root.service ? root.service.musicCardHeight : 180
                  fillColor: root.barAccentColor
                  knobColor: Color.popups.text
                  tickColor: Color.popups.background
                  onMoved: function(val) {
                    if (root.service) root.service.setWidgetSize("music", root.service.musicCardWidth, val, false)
                  }
                  onReleased: function(val) {
                    if (root.service) root.service.setWidgetSize("music", root.service.musicCardWidth, val, true)
                  }
                }

                Text {
                  text: (root.service ? root.service.musicCardHeight : 180) + "px"
                  textFormat: Text.PlainText
                  color: Qt.rgba(Color.popups.text.r, Color.popups.text.g, Color.popups.text.b, 0.78)
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                  horizontalAlignment: Text.AlignRight
                  Layout.preferredWidth: Style.space(44)
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)
                visible: root.screenOptions.length > 0

                Text {
                  Layout.fillWidth: true
                  text: "Monitor"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                }

                Dropdown {
                  Layout.preferredWidth: Style.space(210)
                  showLabel: false
                  options: root.screenOptions
                  value: root.service && root.service.musicPos ? root.service.musicPos.screen : ""
                  onChanged: function(val) {
                    if (root.service) root.service.setWidgetScreen("music", val)
                  }
                }
              }
            }

            PanelSeparator {
              Layout.fillWidth: true
              foreground: Color.popups.text
            }

            // AI Usage Widget section (quickshell-rise)
            RowLayout {
              Layout.fillWidth: true
              spacing: Style.space(12)

              Item {
                Layout.fillWidth: true
                implicitHeight: aiHdrRow.implicitHeight + Style.space(8)

                RowLayout {
                  id: aiHdrRow
                  anchors.fill: parent
                  spacing: Style.space(8)

                  Text {
                    text: root.expandedWidget === "ai" ? "▾" : "▸"
                    textFormat: Text.PlainText
                    color: root.expandedWidget === "ai" ? root.barAccentColor : Qt.rgba(Color.popups.text.r, Color.popups.text.g, Color.popups.text.b, 0.6)
                    font.family: Style.font.family
                    font.pixelSize: Style.font.body
                  }

                  PanelSectionHeader {
                    Layout.fillWidth: true
                    text: "AI Usage Widget"
                    foreground: Color.popups.text
                  }
                }

                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.expandedWidget = (root.expandedWidget === "ai" ? "" : "ai")
                }
              }

              Button {
                text: "+ Duplicate"
                bordered: true
                foreground: Color.popups.text
                enabled: root.service !== null && root.service.aiExtrasModel !== null && root.service.aiExtrasModel.count < root.service.maxAiExtras
                onClicked: {
                  if (!root.service) return
                  var newUid = root.service.duplicateAiWidget("ai")
                  if (newUid && newUid.length > 0) root.expandedWidget = "ai:" + newUid
                }
              }

              ToggleSwitch {
                checked: root.service ? root.service.aiVisible : true
                onToggled: if (root.service) root.service.setAiVisible(!root.service.aiVisible)
              }
            }

            ColumnLayout {
              Layout.fillWidth: true
              visible: root.expandedWidget === "ai"
              spacing: Style.space(10)
              enabled: !root.service || root.service.aiVisible
              opacity: enabled ? 1.0 : 0.45

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)
                visible: root.aiAgentOptions.length > 1

                Text {
                  Layout.fillWidth: true
                  text: "Agent"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                }

                Dropdown {
                  Layout.preferredWidth: Style.space(210)
                  showLabel: false
                  options: root.aiAgentOptions
                  value: root.service ? root.service.aiTool : ""
                  onChanged: function(val) {
                    if (root.service) root.service.setAiTool(val, false)
                  }
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)

                Text {
                  Layout.fillWidth: true
                  text: "Mode"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                }

                ButtonGroup {
                  foreground: Color.popups.text
                  background: Color.popups.background
                  value: root.service ? root.service.aiMode : "hero"
                  options: [
                    { value: "hero", label: "Hero" },
                    { value: "ring", label: "Ring" },
                    { value: "mascot", label: "Mascot" },
                    { value: "stack", label: "Overview" }
                  ]
                  onChanged: function(val) {
                    if (root.service) root.service.setAiMode(val)
                  }
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)
                visible: root.service !== null && root.service.aiMode === "mascot"

                Text {
                  Layout.fillWidth: true
                  text: "Colorway"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                }

                ButtonGroup {
                  foreground: Color.popups.text
                  background: Color.popups.background
                  value: root.service ? root.service.aiMascotTheme : "auto"
                  options: [
                    { value: "auto", label: "Auto" },
                    { value: "ember", label: "Ember" },
                    { value: "ultraviolet", label: "Violet" },
                    { value: "emerald", label: "Emerald" },
                    { value: "obsidian", label: "Obsidian" }
                  ]
                  onChanged: function(val) {
                    if (root.service) root.service.setAiMascotTheme(val)
                  }
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)
                visible: root.service !== null && root.service.aiMode === "mascot"

                Text {
                  Layout.fillWidth: true
                  text: "Mascot Style"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                }

                Dropdown {
                  Layout.preferredWidth: Style.space(210)
                  showLabel: false
                  options: root.mascotStyleOptions
                  value: root.service ? root.service.aiMascotStyle : "auto"
                  onChanged: function(val) {
                    if (root.service) root.service.setAiMascotStyle(val)
                  }
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)

                Text {
                  Layout.fillWidth: true
                  text: "Window"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                }

                ButtonGroup {
                  foreground: Color.popups.text
                  background: Color.popups.background
                  value: root.service ? root.service.aiWindowMode : "session"
                  options: [
                    { value: "session", label: "5h" },
                    { value: "weekly", label: "Weekly" }
                  ]
                  onChanged: function(val) {
                    if (root.service) root.service.setAiWindowMode(val)
                  }
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)

                Text {
                  Layout.fillWidth: true
                  text: "Metric"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                }

                ButtonGroup {
                  foreground: Color.popups.text
                  background: Color.popups.background
                  value: root.service ? root.service.aiDisplayMode : "used"
                  options: [
                    { value: "used", label: "Used" },
                    { value: "left", label: "What's Left" }
                  ]
                  onChanged: function(val) {
                    if (root.service) root.service.setAiDisplayMode(val)
                  }
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)

                Text {
                  Layout.fillWidth: true
                  text: "Corner"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                }

                ButtonGroup {
                  foreground: Color.popups.text
                  background: Color.popups.background
                  value: root.service ? root.service.aiCorner : "topRight"
                  options: [
                    { value: "topLeft", label: "Top-L" },
                    { value: "topRight", label: "Top-R" },
                    { value: "bottomLeft", label: "Bot-L" },
                    { value: "bottomRight", label: "Bot-R" }
                  ]
                  onChanged: function(val) {
                    if (root.service) root.service.setAiCorner(val)
                  }
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)

                Text {
                  text: "Scale"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                  Layout.preferredWidth: Style.space(64)
                }

                PanelSlider {
                  Layout.fillWidth: true
                  minimum: 0.75
                  maximum: 1.75
                  step: 0.05
                  value: root.service ? root.service.aiScale : 1.0
                  fillColor: root.barAccentColor
                  knobColor: Color.popups.text
                  tickColor: Color.popups.background
                  onMoved: function(val) {
                    if (root.service) root.service.aiScale = val
                  }
                  onReleased: function(val) {
                    if (root.service) root.service.setAiScale(val)
                  }
                }

                Text {
                  text: root.formatScale(root.service ? root.service.aiScale : 1.0)
                  textFormat: Text.PlainText
                  color: Qt.rgba(Color.popups.text.r, Color.popups.text.g, Color.popups.text.b, 0.78)
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                  horizontalAlignment: Text.AlignRight
                  Layout.preferredWidth: Style.space(44)
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)

                Text {
                  text: "Width"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                  Layout.preferredWidth: Style.space(64)
                }

                PanelSlider {
                  Layout.fillWidth: true
                  minimum: (root.service && (root.service.aiMode === "ring" || root.service.aiMode === "mascot")) ? 135 : 220
                  maximum: 720
                  step: 4
                  value: root.service ? root.service.aiCardWidth : ((root.service && (root.service.aiMode === "ring" || root.service.aiMode === "mascot")) ? 180 : 344)
                  fillColor: root.barAccentColor
                  knobColor: Color.popups.text
                  tickColor: Color.popups.background
                  onMoved: function(val) {
                    if (root.service) root.service.setWidgetSize("ai", val, root.service.aiCardHeight, false)
                  }
                  onReleased: function(val) {
                    if (root.service) root.service.setWidgetSize("ai", val, root.service.aiCardHeight, true)
                  }
                }

                Text {
                  text: (root.service ? root.service.aiCardWidth : 344) + "px"
                  textFormat: Text.PlainText
                  color: Qt.rgba(Color.popups.text.r, Color.popups.text.g, Color.popups.text.b, 0.78)
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                  horizontalAlignment: Text.AlignRight
                  Layout.preferredWidth: Style.space(44)
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)

                Text {
                  text: "Height"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                  Layout.preferredWidth: Style.space(64)
                }

                PanelSlider {
                  Layout.fillWidth: true
                  minimum: 135
                  maximum: 540
                  step: 4
                  value: root.service ? root.service.aiCardHeight : 180
                  fillColor: root.barAccentColor
                  knobColor: Color.popups.text
                  tickColor: Color.popups.background
                  onMoved: function(val) {
                    if (root.service) root.service.setWidgetSize("ai", root.service.aiCardWidth, val, false)
                  }
                  onReleased: function(val) {
                    if (root.service) root.service.setWidgetSize("ai", root.service.aiCardWidth, val, true)
                  }
                }

                Text {
                  text: (root.service ? root.service.aiCardHeight : 180) + "px"
                  textFormat: Text.PlainText
                  color: Qt.rgba(Color.popups.text.r, Color.popups.text.g, Color.popups.text.b, 0.78)
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                  horizontalAlignment: Text.AlignRight
                  Layout.preferredWidth: Style.space(44)
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)

                ColumnLayout {
                  Layout.fillWidth: true
                  spacing: Style.space(1)

                  Text {
                    text: "Brand colors"
                    textFormat: Text.PlainText
                    color: Color.popups.text
                    font.family: Style.font.family
                    font.pixelSize: Style.font.body
                  }

                  Text {
                    text: "Use per-provider colors instead of theme accent"
                    textFormat: Text.PlainText
                    color: Qt.rgba(Color.popups.text.r, Color.popups.text.g, Color.popups.text.b, 0.58)
                    font.family: Style.font.family
                    font.pixelSize: Style.font.caption
                  }
                }

                ToggleSwitch {
                  checked: root.service ? root.service.aiUseBrandColors : false
                  onToggled: if (root.service) root.service.setAiUseBrandColors(!root.service.aiUseBrandColors)
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)
                visible: root.screenOptions.length > 0

                Text {
                  Layout.fillWidth: true
                  text: "Monitor"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                }

                Dropdown {
                  Layout.preferredWidth: Style.space(210)
                  showLabel: false
                  options: root.screenOptions
                  value: root.service ? root.service.aiScreen : ""
                  onChanged: function(val) {
                    if (root.service) root.service.setWidgetScreen("ai", val)
                  }
                }
              }
            }

            // Duplicated AI Usage widget instances
            Repeater {
              model: root.service ? root.service.aiExtrasModel : null

              ColumnLayout {
                id: dupSection
                required property int index
                required property string uid
                required property bool wVisible
                required property string wMode
                required property string wWindowMode
                required property string wDisplayMode
                required property string wMascotTheme
                required property string wMascotStyle
                required property string wMascotReadout
                required property bool wUseBrandColors
                required property string wTool
                required property real wScale
                required property string wScreen

                readonly property string sectionKey: "ai:" + uid
                readonly property bool isExpanded: root.expandedWidget === sectionKey

                Layout.fillWidth: true
                spacing: Style.space(8)

                RowLayout {
                  Layout.fillWidth: true
                  spacing: Style.space(8)

                  Item {
                    Layout.fillWidth: true
                    implicitHeight: dupHdrRow.implicitHeight + Style.space(6)

                    RowLayout {
                      id: dupHdrRow
                      anchors.fill: parent
                      spacing: Style.space(8)

                      Text {
                        text: dupSection.isExpanded ? "▾" : "▸"
                        textFormat: Text.PlainText
                        color: dupSection.isExpanded ? root.barAccentColor : Qt.rgba(Color.popups.text.r, Color.popups.text.g, Color.popups.text.b, 0.6)
                        font.family: Style.font.family
                        font.pixelSize: Style.font.body
                      }

                      Text {
                        Layout.fillWidth: true
                        text: "AI Usage #" + (dupSection.index + 2) + " · " + root.aiAgentLabel(dupSection.wTool) + " · " + root.aiModeLabel(dupSection.wMode)
                        textFormat: Text.PlainText
                        color: Color.popups.text
                        font.family: Style.font.family
                        font.pixelSize: Style.font.body
                        font.bold: true
                        elide: Text.ElideRight
                      }
                    }

                    MouseArea {
                      anchors.fill: parent
                      cursorShape: Qt.PointingHandCursor
                      onClicked: root.expandedWidget = (dupSection.isExpanded ? "" : dupSection.sectionKey)
                    }
                  }

                  Button {
                    text: "Remove"
                    bordered: true
                    foreground: Color.urgent
                    onClicked: {
                      if (root.expandedWidget === dupSection.sectionKey) root.expandedWidget = ""
                      if (root.service) root.service.removeAiExtra(dupSection.uid)
                    }
                  }

                  ToggleSwitch {
                    checked: dupSection.wVisible
                    onToggled: if (root.service) root.service.setAiExtraVisible(dupSection.uid, !dupSection.wVisible)
                  }
                }

                ColumnLayout {
                  Layout.fillWidth: true
                  Layout.leftMargin: Style.space(14)
                  visible: dupSection.isExpanded
                  spacing: Style.space(10)
                  enabled: dupSection.wVisible
                  opacity: enabled ? 1.0 : 0.45

                  RowLayout {
                    Layout.fillWidth: true
                    spacing: Style.space(12)
                    visible: root.aiAgentOptions.length > 1

                    Text {
                      Layout.fillWidth: true
                      text: "Agent"
                      textFormat: Text.PlainText
                      color: Color.popups.text
                      font.family: Style.font.family
                      font.pixelSize: Style.font.body
                    }

                    Dropdown {
                      Layout.preferredWidth: Style.space(210)
                      showLabel: false
                      options: root.aiAgentOptions
                      value: dupSection.wTool
                      onChanged: function(val) {
                        if (root.service) root.service.setAiTargetTool(dupSection.sectionKey, val, false)
                      }
                    }
                  }

                  RowLayout {
                    Layout.fillWidth: true
                    spacing: Style.space(12)

                    Text {
                      Layout.fillWidth: true
                      text: "Mode"
                      textFormat: Text.PlainText
                      color: Color.popups.text
                      font.family: Style.font.family
                      font.pixelSize: Style.font.body
                    }

                    ButtonGroup {
                      foreground: Color.popups.text
                      background: Color.popups.background
                      value: dupSection.wMode
                      options: [
                        { value: "hero", label: "Hero" },
                        { value: "ring", label: "Ring" },
                        { value: "mascot", label: "Mascot" },
                        { value: "stack", label: "Overview" }
                      ]
                      onChanged: function(val) {
                        if (root.service) root.service.setAiTargetMode(dupSection.sectionKey, val)
                      }
                    }
                  }

                  RowLayout {
                    Layout.fillWidth: true
                    spacing: Style.space(12)
                    visible: dupSection.wMode === "mascot"

                    Text {
                      Layout.fillWidth: true
                      text: "Colorway"
                      textFormat: Text.PlainText
                      color: Color.popups.text
                      font.family: Style.font.family
                      font.pixelSize: Style.font.body
                    }

                    ButtonGroup {
                      foreground: Color.popups.text
                      background: Color.popups.background
                      value: dupSection.wMascotTheme
                      options: [
                        { value: "auto", label: "Auto" },
                        { value: "ember", label: "Ember" },
                        { value: "ultraviolet", label: "Violet" },
                        { value: "emerald", label: "Emerald" },
                        { value: "obsidian", label: "Obsidian" }
                      ]
                      onChanged: function(val) {
                        if (root.service) root.service.setAiTargetMascotTheme(dupSection.sectionKey, val)
                      }
                    }
                  }

                  RowLayout {
                    Layout.fillWidth: true
                    spacing: Style.space(12)
                    visible: dupSection.wMode === "mascot"

                    Text {
                      Layout.fillWidth: true
                      text: "Mascot Style"
                      textFormat: Text.PlainText
                      color: Color.popups.text
                      font.family: Style.font.family
                      font.pixelSize: Style.font.body
                    }

                    Dropdown {
                      Layout.preferredWidth: Style.space(210)
                      showLabel: false
                      options: root.mascotStyleOptions
                      value: dupSection.wMascotStyle
                      onChanged: function(val) {
                        if (root.service) root.service.setAiTargetMascotStyle(dupSection.sectionKey, val)
                      }
                    }
                  }

                  RowLayout {
                    Layout.fillWidth: true
                    spacing: Style.space(12)

                    Text {
                      Layout.fillWidth: true
                      text: "Window"
                      textFormat: Text.PlainText
                      color: Color.popups.text
                      font.family: Style.font.family
                      font.pixelSize: Style.font.body
                    }

                    ButtonGroup {
                      foreground: Color.popups.text
                      background: Color.popups.background
                      value: dupSection.wWindowMode
                      options: [
                        { value: "session", label: "5h" },
                        { value: "weekly", label: "Weekly" }
                      ]
                      onChanged: function(val) {
                        if (root.service) root.service.setAiTargetWindowMode(dupSection.sectionKey, val)
                      }
                    }
                  }

                  RowLayout {
                    Layout.fillWidth: true
                    spacing: Style.space(12)

                    Text {
                      Layout.fillWidth: true
                      text: "Metric"
                      textFormat: Text.PlainText
                      color: Color.popups.text
                      font.family: Style.font.family
                      font.pixelSize: Style.font.body
                    }

                    ButtonGroup {
                      foreground: Color.popups.text
                      background: Color.popups.background
                      value: dupSection.wDisplayMode
                      options: [
                        { value: "used", label: "Used" },
                        { value: "left", label: "What's Left" }
                      ]
                      onChanged: function(val) {
                        if (root.service) root.service.setAiTargetDisplayMode(dupSection.sectionKey, val)
                      }
                    }
                  }

                  RowLayout {
                    Layout.fillWidth: true
                    spacing: Style.space(12)

                    Text {
                      text: "Scale"
                      textFormat: Text.PlainText
                      color: Color.popups.text
                      font.family: Style.font.family
                      font.pixelSize: Style.font.body
                      Layout.preferredWidth: Style.space(64)
                    }

                    PanelSlider {
                      Layout.fillWidth: true
                      minimum: 0.75
                      maximum: 1.75
                      step: 0.05
                      value: dupSection.wScale
                      fillColor: root.barAccentColor
                      knobColor: Color.popups.text
                      tickColor: Color.popups.background
                      onMoved: function(val) {
                        if (root.service) root.service.setWidgetScale(dupSection.sectionKey, val, false)
                      }
                      onReleased: function(val) {
                        if (root.service) root.service.setWidgetScale(dupSection.sectionKey, val, true)
                      }
                    }

                    Text {
                      text: root.formatScale(dupSection.wScale)
                      textFormat: Text.PlainText
                      color: Qt.rgba(Color.popups.text.r, Color.popups.text.g, Color.popups.text.b, 0.78)
                      font.family: Style.font.family
                      font.pixelSize: Style.font.caption
                      horizontalAlignment: Text.AlignRight
                      Layout.preferredWidth: Style.space(44)
                    }
                  }

                  RowLayout {
                    Layout.fillWidth: true
                    spacing: Style.space(12)

                    Text {
                      Layout.fillWidth: true
                      text: "Brand colors"
                      textFormat: Text.PlainText
                      color: Color.popups.text
                      font.family: Style.font.family
                      font.pixelSize: Style.font.body
                    }

                    ToggleSwitch {
                      checked: dupSection.wUseBrandColors
                      onToggled: if (root.service) root.service.setAiTargetUseBrandColors(dupSection.sectionKey, !dupSection.wUseBrandColors)
                    }
                  }

                  RowLayout {
                    Layout.fillWidth: true
                    spacing: Style.space(12)
                    visible: root.screenOptions.length > 0

                    Text {
                      Layout.fillWidth: true
                      text: "Monitor"
                      textFormat: Text.PlainText
                      color: Color.popups.text
                      font.family: Style.font.family
                      font.pixelSize: Style.font.body
                    }

                    Dropdown {
                      Layout.preferredWidth: Style.space(210)
                      showLabel: false
                      options: root.screenOptions
                      value: dupSection.wScreen
                      onChanged: function(val) {
                        if (root.service) root.service.setWidgetScreen(dupSection.sectionKey, val)
                      }
                    }
                  }

                  RowLayout {
                    Layout.fillWidth: true
                    spacing: Style.space(8)

                    Item { Layout.fillWidth: true }

                    Button {
                      text: "Duplicate This"
                      bordered: true
                      foreground: Color.popups.text
                      enabled: root.service !== null && root.service.aiExtrasModel !== null && root.service.aiExtrasModel.count < root.service.maxAiExtras
                      onClicked: {
                        if (!root.service) return
                        var newUid = root.service.duplicateAiWidget(dupSection.sectionKey)
                        if (newUid && newUid.length > 0) root.expandedWidget = "ai:" + newUid
                      }
                    }
                  }
                }
              }
            }

            PanelSeparator {
              Layout.fillWidth: true
              foreground: Color.popups.text
            }

            // Obsidian Notes Widget section
            RowLayout {
              Layout.fillWidth: true
              spacing: Style.space(12)

              Item {
                Layout.fillWidth: true
                implicitHeight: obsHdrRow.implicitHeight + Style.space(8)

                RowLayout {
                  id: obsHdrRow
                  anchors.fill: parent
                  spacing: Style.space(8)

                  Text {
                    text: root.expandedWidget === "obsidian" ? "▾" : "▸"
                    textFormat: Text.PlainText
                    color: root.expandedWidget === "obsidian" ? root.barAccentColor : Qt.rgba(Color.popups.text.r, Color.popups.text.g, Color.popups.text.b, 0.6)
                    font.family: Style.font.family
                    font.pixelSize: Style.font.body
                  }

                  PanelSectionHeader {
                    Layout.fillWidth: true
                    text: "Obsidian Notes"
                    foreground: Color.popups.text
                  }
                }

                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.expandedWidget = (root.expandedWidget === "obsidian" ? "" : "obsidian")
                }
              }

              ToggleSwitch {
                checked: root.service ? root.service.obsidianVisible : true
                onToggled: if (root.service) root.service.setWidgetVisible("obsidian", !root.service.obsidianVisible)
              }
            }

            ColumnLayout {
              Layout.fillWidth: true
              visible: root.expandedWidget === "obsidian"
              spacing: Style.space(10)
              enabled: !root.service || root.service.obsidianVisible
              opacity: enabled ? 1.0 : 0.45

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)

                Text {
                  Layout.fillWidth: true
                  text: "Style"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                }

                ButtonGroup {
                  foreground: Color.popups.text
                  background: Color.popups.background
                  value: root.service ? root.service.obsidianStyle : "compact"
                  options: [
                    { value: "minimal", label: "Task Card" },
                    { value: "compact", label: "Dual Split" },
                    { value: "full", label: "Notepad" }
                  ]
                  onChanged: function(val) {
                    if (root.service) root.service.setObsidianStyle(val)
                  }
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)

                Text {
                  Layout.fillWidth: true
                  text: "Colors"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                }

                ButtonGroup {
                  foreground: Color.popups.text
                  background: Color.popups.background
                  value: root.service ? root.service.obsidianColorMode : "amber"
                  options: [
                    { value: "amber", label: "Amber & Gold" },
                    { value: "theme", label: "Theme" }
                  ]
                  onChanged: function(val) {
                    if (root.service) root.service.setObsidianColorMode(val)
                  }
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)

                Text {
                  Layout.fillWidth: true
                  text: "Vault"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                }

                Dropdown {
                  Layout.preferredWidth: Style.space(210)
                  showLabel: false
                  options: root.obsidianVaultOptions
                  value: root.service ? root.service.obsidianVaultPath : ""
                  onChanged: function(val) {
                    if (root.service) root.service.setObsidianVaultPath(val)
                  }
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)

                Text {
                  text: "Scale"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                  Layout.preferredWidth: Style.space(64)
                }

                PanelSlider {
                  Layout.fillWidth: true
                  minimum: 0.75
                  maximum: 1.75
                  step: 0.05
                  value: root.service ? root.service.obsidianScale : 1.0
                  fillColor: root.barAccentColor
                  knobColor: Color.popups.text
                  tickColor: Color.popups.background
                  onMoved: function(val) {
                    if (root.service) root.service.obsidianScale = val
                  }
                  onReleased: function(val) {
                    if (root.service) root.service.setWidgetScale("obsidian", val)
                  }
                }

                Text {
                  text: root.formatScale(root.service ? root.service.obsidianScale : 1.0)
                  textFormat: Text.PlainText
                  color: Qt.rgba(Color.popups.text.r, Color.popups.text.g, Color.popups.text.b, 0.78)
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                  horizontalAlignment: Text.AlignRight
                  Layout.preferredWidth: Style.space(44)
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)

                Text {
                  text: "Width"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                  Layout.preferredWidth: Style.space(64)
                }

                PanelSlider {
                  Layout.fillWidth: true
                  minimum: 135
                  maximum: 760
                  step: 4
                  value: root.service ? root.service.obsidianCardWidth : 344
                  fillColor: root.barAccentColor
                  knobColor: Color.popups.text
                  tickColor: Color.popups.background
                  onMoved: function(val) {
                    if (root.service) root.service.setWidgetSize("obsidian", val, root.service.obsidianCardHeight, false)
                  }
                  onReleased: function(val) {
                    if (root.service) root.service.setWidgetSize("obsidian", val, root.service.obsidianCardHeight, true)
                  }
                }

                Text {
                  text: (root.service ? root.service.obsidianCardWidth : 344) + "px"
                  textFormat: Text.PlainText
                  color: Qt.rgba(Color.popups.text.r, Color.popups.text.g, Color.popups.text.b, 0.78)
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                  horizontalAlignment: Text.AlignRight
                  Layout.preferredWidth: Style.space(44)
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)

                Text {
                  text: "Height"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                  Layout.preferredWidth: Style.space(64)
                }

                PanelSlider {
                  Layout.fillWidth: true
                  minimum: 135
                  maximum: 760
                  step: 4
                  value: root.service ? root.service.obsidianCardHeight : 180
                  fillColor: root.barAccentColor
                  knobColor: Color.popups.text
                  tickColor: Color.popups.background
                  onMoved: function(val) {
                    if (root.service) root.service.setWidgetSize("obsidian", root.service.obsidianCardWidth, val, false)
                  }
                  onReleased: function(val) {
                    if (root.service) root.service.setWidgetSize("obsidian", root.service.obsidianCardWidth, val, true)
                  }
                }

                Text {
                  text: (root.service ? root.service.obsidianCardHeight : 180) + "px"
                  textFormat: Text.PlainText
                  color: Qt.rgba(Color.popups.text.r, Color.popups.text.g, Color.popups.text.b, 0.78)
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                  horizontalAlignment: Text.AlignRight
                  Layout.preferredWidth: Style.space(44)
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(12)
                visible: root.screenOptions.length > 0

                Text {
                  Layout.fillWidth: true
                  text: "Monitor"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                }

                Dropdown {
                  Layout.preferredWidth: Style.space(210)
                  showLabel: false
                  options: root.screenOptions
                  value: root.service && root.service.obsidianPos ? root.service.obsidianPos.screen : ""
                  onChanged: function(val) {
                    if (root.service) root.service.setWidgetScreen("obsidian", val)
                  }
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(8)

                Text {
                  Layout.fillWidth: true
                  text: "Pinned Note"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                }

                TextField {
                  id: obPinnedField
                  Layout.preferredWidth: Style.space(160)
                  foreground: Color.popups.text
                  placeholderText: "Inbox.md"
                  text: root.service ? root.service.obsidianPinnedNote : "Inbox.md"
                  onAccepted: if (root.service) root.service.setObsidianPinnedNote(text)
                  onEditingFinished: if (root.service) root.service.setObsidianPinnedNote(text)
                }

                Button {
                  text: "Load"
                  bordered: true
                  foreground: Color.popups.text
                  onClicked: if (root.service) root.service.setObsidianPinnedNote(obPinnedField.text)
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Style.space(8)

                Text {
                  Layout.fillWidth: true
                  text: "Quick-Capture File"
                  textFormat: Text.PlainText
                  color: Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                }

                TextField {
                  id: obCaptureField
                  Layout.preferredWidth: Style.space(160)
                  foreground: Color.popups.text
                  placeholderText: "Inbox.md or Daily/{{date}}.md"
                  text: root.service ? root.service.obsidianCaptureTarget : "Inbox.md"
                  onAccepted: if (root.service) root.service.setObsidianCaptureTarget(text)
                  onEditingFinished: if (root.service) root.service.setObsidianCaptureTarget(text)
                }

                Button {
                  text: root.service && root.service.obsidianLoading ? "..." : "Refresh"
                  bordered: true
                  foreground: Color.popups.text
                  onClicked: if (root.service) root.service.refreshObsidian()
                }
              }
            }

            PanelSeparator {
              Layout.fillWidth: true
              foreground: Color.popups.text
            }

            // Footer actions
            RowLayout {
              Layout.fillWidth: true
              spacing: Style.space(8)

              Item { Layout.fillWidth: true }

              Button {
                text: "Reset Positions"
                bordered: true
                foreground: Color.popups.text
                onClicked: if (root.service) {
                  root.service.resetToPrimary()
                  root.service.resetAiPosition()
                }
              }

              Button {
                text: "Reset All"
                bordered: true
                foreground: Color.urgent
                onClicked: if (root.service) root.service.resetAllToDefaults()
              }
            }
          }
        }
      }

      // Floating drag-and-drop widget ghost preview (1:1 live visual)
      Item {
        visible: root.isDraggingWidget
        x: Math.round(root.dragCursorX - width / 2)
        y: Math.round(root.dragCursorY - height / 2)
        width: root.ghostWidth
        height: root.ghostHeight
        opacity: root.dropInsideCard ? 0.55 : 0.92

        ClockWidget {
          accentColor: root.service && root.service.followsBarAccent ? root.barAccentColor : inkColor
          visible: root.dragWidgetTarget === "clock"
          enabled: false
          anchors.centerIn: parent
          clockStyle: root.service ? root.service.clockStyle : "digital"
          useBrandColors: root.service ? root.service.isBrandTheme : false
          scaleFactor: root.service ? root.service.clockScale : 1.0
          surfaceColor: root.service ? root.service.widgetSurfaceColor : Qt.rgba(1, 1, 1, 0.14)
          dragSurfaceColor: root.service ? root.service.widgetDragSurfaceColor : Qt.rgba(1, 1, 1, 0.22)
          outerBorderColor: root.dropInsideCard ? Color.urgent : root.barAccentColor
          innerRimColor: root.service ? root.service.widgetInnerRimColor : Qt.rgba(1, 1, 1, 0.42)
          sheenTopColor: root.service ? root.service.widgetSheenTopColor : Qt.rgba(1, 1, 1, 0.22)
          sheenMidColor: root.service ? root.service.widgetSheenMidColor : Qt.rgba(1, 1, 1, 0.05)
          sheenBottomColor: root.service ? root.service.widgetSheenBottomColor : Qt.rgba(1, 1, 1, 0.10)
          showGlassEffects: root.service ? root.service.useLiquidGlass : true
          inkColor: root.service ? root.service.widgetInkColor : "#FFFFFF"
          mutedColor: root.service ? root.service.widgetMutedColor : Qt.rgba(1, 1, 1, 0.70)
          dialFaceColor: root.service ? root.service.widgetDialFaceColor : Qt.rgba(1, 1, 1, 0.14)
          dialRingColor: root.service ? root.service.widgetDialRingColor : Qt.rgba(1, 1, 1, 0.28)
          pillBgColor: root.service ? root.service.widgetPillBgColor : Qt.rgba(1, 1, 1, 0.22)
          pillBorderColor: root.service ? root.service.widgetPillBorderColor : Qt.rgba(1, 1, 1, 0.38)
        }

        CalendarWidget {
          visible: root.dragWidgetTarget === "calendar"
          enabled: false
          anchors.centerIn: parent
          calendarStyle: root.service ? root.service.calendarStyle : "extended"
          useBrandColors: root.service ? root.service.isBrandTheme : false
          scaleFactor: root.service ? root.service.calendarScale : 1.0
          surfaceColor: root.service ? root.service.widgetSurfaceColor : Qt.rgba(1, 1, 1, 0.14)
          dragSurfaceColor: root.service ? root.service.widgetDragSurfaceColor : Qt.rgba(1, 1, 1, 0.22)
          outerBorderColor: root.dropInsideCard ? Color.urgent : root.barAccentColor
          innerRimColor: root.service ? root.service.widgetInnerRimColor : Qt.rgba(1, 1, 1, 0.42)
          sheenTopColor: root.service ? root.service.widgetSheenTopColor : Qt.rgba(1, 1, 1, 0.22)
          sheenMidColor: root.service ? root.service.widgetSheenMidColor : Qt.rgba(1, 1, 1, 0.05)
          sheenBottomColor: root.service ? root.service.widgetSheenBottomColor : Qt.rgba(1, 1, 1, 0.10)
          showGlassEffects: root.service ? root.service.useLiquidGlass : true
          inkColor: root.service ? root.service.widgetInkColor : "#FFFFFF"
          mutedColor: root.service ? root.service.widgetMutedColor : Qt.rgba(1, 1, 1, 0.70)
          subtleColor: root.service ? root.service.widgetSubtleColor : Qt.rgba(1, 1, 1, 0.34)
          dividerColor: root.service ? root.service.widgetDividerColor : Qt.rgba(1, 1, 1, 0.20)
          todayBgColor: root.service ? root.service.widgetTodayBgColor : "#FFFFFF"
          todayFgColor: root.service ? root.service.widgetTodayFgColor : "#1D1D1F"
          pillBgColor: root.service ? root.service.widgetPillBgColor : Qt.rgba(1, 1, 1, 0.22)
          pillBorderColor: root.service ? root.service.widgetPillBorderColor : Qt.rgba(1, 1, 1, 0.38)
          hoverBgColor: root.service ? root.service.widgetHoverBgColor : Qt.rgba(1, 1, 1, 0.22)
        }

        GithubWidget {
          visible: root.dragWidgetTarget === "github"
          enabled: false
          anchors.centerIn: parent
          githubStyle: root.service ? root.service.githubStyle : "compact"
          useBrandColors: root.service ? root.service.isBrandTheme : false
          scaleFactor: root.service ? root.service.githubScale : 1.0
          colorMode: root.service ? root.service.githubColorMode : "green"
          accentColor: root.barAccentColor
          surfaceColor: root.service ? root.service.widgetSurfaceColor : Qt.rgba(1, 1, 1, 0.14)
          dragSurfaceColor: root.service ? root.service.widgetDragSurfaceColor : Qt.rgba(1, 1, 1, 0.22)
          outerBorderColor: root.dropInsideCard ? Color.urgent : root.barAccentColor
          innerRimColor: root.service ? root.service.widgetInnerRimColor : Qt.rgba(1, 1, 1, 0.42)
          sheenTopColor: root.service ? root.service.widgetSheenTopColor : Qt.rgba(1, 1, 1, 0.22)
          sheenMidColor: root.service ? root.service.widgetSheenMidColor : Qt.rgba(1, 1, 1, 0.05)
          sheenBottomColor: root.service ? root.service.widgetSheenBottomColor : Qt.rgba(1, 1, 1, 0.10)
          showGlassEffects: root.service ? root.service.useLiquidGlass : true
          inkColor: root.service ? root.service.widgetInkColor : "#FFFFFF"
          mutedColor: root.service ? root.service.widgetMutedColor : Qt.rgba(1, 1, 1, 0.70)
          subtleColor: root.service ? root.service.widgetSubtleColor : Qt.rgba(1, 1, 1, 0.34)
          dividerColor: root.service ? root.service.widgetDividerColor : Qt.rgba(1, 1, 1, 0.20)
          pillBgColor: root.service ? root.service.widgetPillBgColor : Qt.rgba(1, 1, 1, 0.22)
          pillBorderColor: root.service ? root.service.widgetPillBorderColor : Qt.rgba(1, 1, 1, 0.38)
          username: root.service ? root.service.githubLoadedLogin : ""
          totalContributions: root.service ? root.service.githubTotal : 0
          todayContributions: root.service ? root.service.githubToday : 0
          currentStreak: root.service ? root.service.githubCurrentStreak : 0
          longestStreak: root.service ? root.service.githubLongestStreak : 0
          weeks: root.service ? root.service.githubWeeks : []
        }

        WeatherWidget {
          visible: root.dragWidgetTarget === "weather"
          enabled: false
          anchors.centerIn: parent
          weatherStyle: root.service ? root.service.weatherStyle : "compact"
          useBrandColors: root.service ? root.service.isBrandTheme : false
          scaleFactor: root.service ? root.service.weatherScale : 1.0
          unit: root.service ? root.service.weatherUnit : "c"
          accentColor: root.service && root.service.followsBarAccent ? root.barAccentColor : "#60A5FA"
          surfaceColor: root.service ? root.service.widgetSurfaceColor : Qt.rgba(1, 1, 1, 0.14)
          dragSurfaceColor: root.service ? root.service.widgetDragSurfaceColor : Qt.rgba(1, 1, 1, 0.22)
          outerBorderColor: root.dropInsideCard ? Color.urgent : root.barAccentColor
          innerRimColor: root.service ? root.service.widgetInnerRimColor : Qt.rgba(1, 1, 1, 0.42)
          sheenTopColor: root.service ? root.service.widgetSheenTopColor : Qt.rgba(1, 1, 1, 0.22)
          sheenMidColor: root.service ? root.service.widgetSheenMidColor : Qt.rgba(1, 1, 1, 0.05)
          sheenBottomColor: root.service ? root.service.widgetSheenBottomColor : Qt.rgba(1, 1, 1, 0.10)
          showGlassEffects: root.service ? root.service.useLiquidGlass : true
          inkColor: root.service ? root.service.widgetInkColor : "#FFFFFF"
          mutedColor: root.service ? root.service.widgetMutedColor : Qt.rgba(1, 1, 1, 0.70)
          subtleColor: root.service ? root.service.widgetSubtleColor : Qt.rgba(1, 1, 1, 0.34)
          dividerColor: root.service ? root.service.widgetDividerColor : Qt.rgba(1, 1, 1, 0.20)
          pillBgColor: root.service ? root.service.widgetPillBgColor : Qt.rgba(1, 1, 1, 0.22)
          pillBorderColor: root.service ? root.service.widgetPillBorderColor : Qt.rgba(1, 1, 1, 0.38)
          city: root.service ? root.service.weatherCity : "Chicago"
          tempC: root.service ? root.service.weatherTempC : 28
          feelsLikeC: root.service ? root.service.weatherFeelsLikeC : 38
          weatherCode: root.service ? root.service.weatherCode : 1
          isDay: root.service ? root.service.weatherIsDay : true
          conditionLabel: root.service ? root.service.weatherCondition : "sunny"
          nextHours: root.service ? root.service.weatherNextHours : 4
          highC: root.service ? root.service.weatherHighC : 30
          lowC: root.service ? root.service.weatherLowC : 21
          humidity: root.service ? root.service.weatherHumidity : 62
          windKmh: root.service ? root.service.weatherWindKmh : 14
          hourlyItems: root.service ? root.service.weatherHourly : []
          hasData: root.service ? root.service.weatherHasData : true
        }

        MusicWidget {
          visible: root.dragWidgetTarget === "music"
          enabled: false
          anchors.centerIn: parent
          musicStyle: root.service ? root.service.musicStyle : "artwork"
          linkedApp: root.service ? root.service.musicLinkedApp : "auto"
          useBrandColors: root.service ? root.service.isBrandTheme : false
          scaleFactor: root.service ? root.service.musicScale : 1.0
          accentColor: root.service && root.service.followsBarAccent ? root.barAccentColor : inkColor
          surfaceColor: root.service ? root.service.widgetSurfaceColor : Qt.rgba(1, 1, 1, 0.14)
          dragSurfaceColor: root.service ? root.service.widgetDragSurfaceColor : Qt.rgba(1, 1, 1, 0.22)
          outerBorderColor: root.dropInsideCard ? Color.urgent : root.barAccentColor
          innerRimColor: root.service ? root.service.widgetInnerRimColor : Qt.rgba(1, 1, 1, 0.42)
          sheenTopColor: root.service ? root.service.widgetSheenTopColor : Qt.rgba(1, 1, 1, 0.22)
          sheenMidColor: root.service ? root.service.widgetSheenMidColor : Qt.rgba(1, 1, 1, 0.05)
          sheenBottomColor: root.service ? root.service.widgetSheenBottomColor : Qt.rgba(1, 1, 1, 0.10)
          showGlassEffects: root.service ? root.service.useLiquidGlass : true
          inkColor: root.service ? root.service.widgetInkColor : "#FFFFFF"
          mutedColor: root.service ? root.service.widgetMutedColor : Qt.rgba(1, 1, 1, 0.72)
          pillBgColor: root.service ? root.service.widgetPillBgColor : Qt.rgba(0.08, 0.08, 0.10, 0.48)
          pillBorderColor: root.service ? root.service.widgetPillBorderColor : Qt.rgba(1, 1, 1, 0.18)
          hasPlayer: root.service ? (root.service.musicActivePlayer !== null) : false
          trackTitle: (root.service && root.service.musicActivePlayer && root.service.musicActivePlayer.trackTitle)
            ? root.service.musicActivePlayer.trackTitle
            : "Now Playing"
          trackArtist: (root.service && root.service.musicActivePlayer && root.service.musicActivePlayer.trackArtist)
            ? root.service.musicActivePlayer.trackArtist
            : "Music Player"
          trackArtUrl: (root.service && root.service.musicActivePlayer && root.service.musicActivePlayer.trackArtUrl)
            ? root.service.musicActivePlayer.trackArtUrl
            : ""
          isPlaying: (root.service && root.service.musicActivePlayer) ? !!root.service.musicActivePlayer.isPlaying : false
          positionSec: root.service ? root.service.musicPositionSec : 52
          durationSec: (root.service && root.service.musicActivePlayer && root.service.musicActivePlayer.lengthSupported)
            ? root.service.musicActivePlayer.length
            : 133
          liked: root.service ? root.service.musicIsCurrentLiked() : true
        }

        AiUsageWidget {
          visible: root.dragWidgetTarget === "ai"
          enabled: false
          anchors.centerIn: parent
          aiMode: root.service ? root.service.aiMode : "hero"
          windowMode: root.service ? root.service.aiWindowMode : "session"
          displayMode: root.service ? root.service.aiDisplayMode : "used"
          riseBarDark: root.service ? root.service.isRiseBarDark : false
          mascotTheme: root.service ? root.service.aiMascotTheme : "auto"
          mascotStyle: root.service ? root.service.aiMascotStyle : "auto"
          mascotReadout: root.service ? root.service.aiMascotReadout : "percent"
          useBrandColors: root.service ? (root.service.isBrandTheme || root.service.aiUseBrandColors) : false
          activeTool: root.service ? root.service.aiTool : "antigravity"
          authedAgents: root.service ? root.service.aiAuthedAgents : []
          scaleFactor: root.service ? root.service.aiScale : 1.0
          notchPitchBlack: root.service ? root.service.isNotchPitchBlack : false
          monochromeDark: root.service ? root.service.isMonochromeDark : false
          accentColor: root.service ? root.service.aiAccentColor : root.barAccentColor
          surfaceColor: root.service ? root.service.widgetSurfaceColor : Qt.rgba(1, 1, 1, 0.14)
          dragSurfaceColor: root.service ? root.service.widgetDragSurfaceColor : Qt.rgba(1, 1, 1, 0.22)
          outerBorderColor: root.dropInsideCard ? Color.urgent : root.barAccentColor
          innerRimColor: root.service ? root.service.widgetInnerRimColor : Qt.rgba(1, 1, 1, 0.42)
          sheenTopColor: root.service ? root.service.widgetSheenTopColor : Qt.rgba(1, 1, 1, 0.22)
          sheenMidColor: root.service ? root.service.widgetSheenMidColor : Qt.rgba(1, 1, 1, 0.05)
          sheenBottomColor: root.service ? root.service.widgetSheenBottomColor : Qt.rgba(1, 1, 1, 0.10)
          showGlassEffects: (root.service && root.service.aiMode === "mascot") ? false : (root.service ? root.service.useLiquidGlass : true)
          inkColor: root.service ? root.service.widgetInkColor : "#FFFFFF"
          mutedColor: root.service ? root.service.widgetMutedColor : Qt.rgba(1, 1, 1, 0.70)
          dividerColor: root.service ? root.service.widgetDividerColor : Qt.rgba(1, 1, 1, 0.20)
          pillBgColor: root.service ? root.service.widgetPillBgColor : Qt.rgba(1, 1, 1, 0.22)
          pillBorderColor: root.service ? root.service.widgetPillBorderColor : Qt.rgba(1, 1, 1, 0.38)
          hoverBgColor: root.service ? root.service.widgetHoverBgColor : Qt.rgba(1, 1, 1, 0.22)
        }

        ObsidianWidget {
          visible: root.dragWidgetTarget === "obsidian"
          enabled: false
          anchors.centerIn: parent
          obsidianStyle: root.service ? root.service.obsidianStyle : "compact"
          colorMode: root.service ? root.service.obsidianColorMode : "amber"
          useBrandColors: root.service ? root.service.isBrandTheme : false
          scaleFactor: root.service ? root.service.obsidianScale : 1.0
          accentColor: root.barAccentColor
          surfaceColor: root.service ? root.service.widgetSurfaceColor : Qt.rgba(1, 1, 1, 0.14)
          dragSurfaceColor: root.service ? root.service.widgetDragSurfaceColor : Qt.rgba(1, 1, 1, 0.22)
          outerBorderColor: root.dropInsideCard ? Color.urgent : root.barAccentColor
          innerRimColor: root.service ? root.service.widgetInnerRimColor : Qt.rgba(1, 1, 1, 0.42)
          sheenTopColor: root.service ? root.service.widgetSheenTopColor : Qt.rgba(1, 1, 1, 0.22)
          sheenMidColor: root.service ? root.service.widgetSheenMidColor : Qt.rgba(1, 1, 1, 0.05)
          sheenBottomColor: root.service ? root.service.widgetSheenBottomColor : Qt.rgba(1, 1, 1, 0.10)
          showGlassEffects: root.service ? root.service.useLiquidGlass : true
          inkColor: root.service ? root.service.widgetInkColor : "#FFFFFF"
          mutedColor: root.service ? root.service.widgetMutedColor : Qt.rgba(1, 1, 1, 0.70)
          subtleColor: root.service ? root.service.widgetSubtleColor : Qt.rgba(1, 1, 1, 0.38)
          dividerColor: root.service ? root.service.widgetDividerColor : Qt.rgba(1, 1, 1, 0.20)
          pillBgColor: root.service ? root.service.widgetPillBgColor : Qt.rgba(1, 1, 1, 0.22)
          pillBorderColor: root.service ? root.service.widgetPillBorderColor : Qt.rgba(1, 1, 1, 0.38)
          hoverBgColor: root.service ? root.service.widgetHoverBgColor : Qt.rgba(1, 1, 1, 0.22)
          activeVaultName: root.service ? root.service.obsidianActiveVaultName : "Vault"
          vaultNoteCount: root.service ? root.service.obsidianVaultNoteCount : 0
          activeNoteTitle: root.service ? root.service.obsidianActiveNoteTitle : "Inbox"
          activeNotePreview: root.service ? root.service.obsidianActiveNotePreview : ""
          activeNoteBodyLines: root.service ? root.service.obsidianActiveNoteBodyLines : []
          activeNoteTags: root.service ? root.service.obsidianActiveNoteTags : []
          activeNoteTasks: root.service ? root.service.obsidianActiveNoteTasks : []
          activeNoteOpenTasks: root.service ? root.service.obsidianActiveNoteOpenTasks : 0
          activeNoteDoneTasks: root.service ? root.service.obsidianActiveNoteDoneTasks : 0
          activeNoteDateText: root.service ? root.service.obsidianActiveNoteDateText : ""
          activeNoteTimeText: root.service ? root.service.obsidianActiveNoteTimeText : ""
        }

        // Small placement status pill
        Rectangle {
          anchors.horizontalCenter: parent.horizontalCenter
          anchors.bottom: parent.bottom
          anchors.bottomMargin: -28
          width: dropBadgeText.implicitWidth + 16
          height: 22
          radius: 11
          color: Color.popups.background
          border.width: 1
          border.color: root.dropInsideCard ? Color.urgent : root.barAccentColor

          Text {
            id: dropBadgeText
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: root.dropInsideCard ? "Drag outside panel to place" : "Release to place"
            color: Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
            font.bold: true
          }
        }
      }
    }
  }
}
