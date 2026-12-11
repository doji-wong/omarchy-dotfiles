import QtQuick
import qs.Commons as Commons

WidgetCard {
  id: root

  property string githubStyle: "compact" // "minimal" | "compact" | "full"
  property string colorMode: "green"     // "green" | "accent"
  property bool useBrandColors: false
  readonly property color brandAccentColor: "#2EA043"
  showAmbientGlow: useBrandColors
  ambientGlowColor: brandAccentColor
  property color accentColor: Commons.Color.accent
  property color mutedColor: Qt.rgba(1.0, 1.0, 1.0, 0.70)
  property color subtleColor: Qt.rgba(1.0, 1.0, 1.0, 0.34)
  property color dividerColor: Qt.rgba(1.0, 1.0, 1.0, 0.20)
  property color pillBgColor: Qt.rgba(1.0, 1.0, 1.0, 0.22)
  property color pillBorderColor: Qt.rgba(1.0, 1.0, 1.0, 0.38)

  property string username: ""
  property int totalContributions: 0
  property int todayContributions: 0
  property int currentStreak: 0
  property int longestStreak: 0
  property int commitsCount: 0
  property int reviewsCount: 0
  property int issuesCount: 0
  property int prsCount: 0
  property var weeks: []
  property bool loading: false
  property string errorText: ""

  signal refreshRequested()
  signal styleCycleRequested()

  baseWidth: githubStyle === "minimal" ? 180 : 344
  baseHeight: 180
  baseRadius: 24

  readonly property string uiFont: "Adwaita Sans"
  readonly property int displayWeeksCount: {
    if (!weeks || weeks.length === 0) return 0
    if (githubStyle === "full") return Math.min(11, weeks.length)
    if (githubStyle === "compact") return Math.min(18, weeks.length)
    return Math.min(7, weeks.length)
  }
  readonly property var visibleWeeks: {
    if (!weeks || weeks.length === 0 || displayWeeksCount <= 0) return []
    return weeks.slice(weeks.length - displayWeeksCount)
  }

  property string hoveredDate: ""
  property int hoveredCount: -1

  onVisibleWeeksChanged: { heatmapCanvas.requestPaint(); radarCanvas.requestPaint() }
  onGithubStyleChanged: { heatmapCanvas.requestPaint(); radarCanvas.requestPaint() }
  onColorModeChanged: { heatmapCanvas.requestPaint(); radarCanvas.requestPaint() }
  onUseBrandColorsChanged: { heatmapCanvas.requestPaint(); radarCanvas.requestPaint() }
  onAccentColorChanged: { heatmapCanvas.requestPaint(); radarCanvas.requestPaint() }
  onInkColorChanged: { heatmapCanvas.requestPaint(); radarCanvas.requestPaint() }
  onCommitsCountChanged: radarCanvas.requestPaint()
  onReviewsCountChanged: radarCanvas.requestPaint()
  onIssuesCountChanged: radarCanvas.requestPaint()
  onPrsCountChanged: radarCanvas.requestPaint()
  onSChanged: { heatmapCanvas.requestPaint(); radarCanvas.requestPaint() }
  onSFitChanged: { heatmapCanvas.requestPaint(); radarCanvas.requestPaint() }
  onCardWidthChanged: { heatmapCanvas.requestPaint(); radarCanvas.requestPaint() }
  onCardHeightChanged: { heatmapCanvas.requestPaint(); radarCanvas.requestPaint() }

  function levelColor(level) {
    if (root.useBrandColors) {
      if (level <= 0) return Qt.rgba(1.0, 1.0, 1.0, 0.08)
      var brandRamp = ["#0E4429", "#006D32", "#26A641", "#39D353"]
      return Qt.color(brandRamp[Math.max(0, Math.min(3, level - 1))])
    }
    var emptyCol = Qt.rgba(root.inkColor.r, root.inkColor.g, root.inkColor.b, 0.10)
    if (level <= 0) return emptyCol
    var alphas = [0.10, 0.34, 0.56, 0.78, 1.0]
    var a = alphas[Math.max(1, Math.min(4, level))]
    var baseCol = root.colorMode === "accent" ? root.accentColor : root.inkColor
    return Qt.rgba(baseCol.r, baseCol.g, baseCol.b, a)
  }

  function radarPrimaryColor() {
    if (root.useBrandColors) return Qt.color("#39D353")
    return root.colorMode === "accent"
      ? root.accentColor
      : Qt.rgba(root.inkColor.r, root.inkColor.g, root.inkColor.b, 1.0)
  }

  function cssColor(c) {
    return "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + "," + c.a + ")"
  }

  readonly property var monthNames: ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

  readonly property var compactMonthLabels: {
    var out = []
    if (githubStyle !== "compact" || visibleWeeks.length === 0) return out
    var lastMonth = -1
    for (var c = 0; c < visibleWeeks.length; c++) {
      var wk = visibleWeeks[c]
      if (!wk || wk.length === 0 || !wk[0].date) continue
      var parts = wk[0].date.split("-")
      if (parts.length < 2) continue
      var m = parseInt(parts[1], 10) - 1
      if (m !== lastMonth && m >= 0 && m < 12) {
        if (out.length === 0 || (c - out[out.length - 1].col) >= 3) {
          out.push({ col: c, label: monthNames[m] })
          lastMonth = m
        }
      }
    }
    return out
  }

  Item {
    id: innerBounds
    anchors.fill: parent
    anchors.margins: Math.round((root.githubStyle === "minimal" ? 15 : 16) * root.sFit)

    // Centered balanced content host so left & right margins stay identical on resize.
    Item {
      id: contentHost
      anchors.centerIn: parent
      height: parent.height
      readonly property real ui: root.sFit
      readonly property real fullGapBetween: Math.round(14 * ui)
      readonly property real fullRadarWidth: Math.min(Math.round(parent.width * 0.44), Math.round(height + 12 * ui))
      readonly property real fullMaxLeftWidth: Math.max(80, parent.width - fullRadarWidth - fullGapBetween)
      readonly property real fullHeatmapAvailH: Math.max(40, height - Math.round(46 * ui) - Math.round(14 * ui))
      readonly property real fullCellGap: Math.max(2.5, 3.2 * ui)
      readonly property int fullCols: Math.max(1, root.visibleWeeks.length)
      readonly property real fullCellSize: Math.max(3, Math.min(
        (fullMaxLeftWidth - fullCellGap * (fullCols - 1)) / fullCols,
        (fullHeatmapAvailH - fullCellGap * 6) / 7
      ))
      readonly property real fullGridWidth: Math.ceil(fullCols * fullCellSize + (fullCols - 1) * fullCellGap)
      readonly property real fullHeroNeededW: Math.max(fullMetaRow.implicitWidth, fullMetricsRow.implicitWidth)
      readonly property real fullLeftWidth: Math.min(fullMaxLeftWidth, Math.max(fullGridWidth, fullHeroNeededW))

      // Ideal centered widths for minimal & compact styles when stretched wide.
      readonly property real minimalAvailH: Math.max(40, height - Math.round(22 * ui) - Math.round(38 * ui) - Math.round(14 * ui))
      readonly property real minimalCellGap: Math.max(2.0, 2.8 * ui)
      readonly property int minimalCols: Math.max(1, root.visibleWeeks.length)
      readonly property real minimalCell: Math.max(3, Math.min(
        (parent.width - minimalCellGap * (minimalCols - 1)) / minimalCols,
        (minimalAvailH - minimalCellGap * 6) / 7
      ))
      readonly property real minimalTargetW: Math.max(Math.round(148 * ui), Math.ceil(minimalCols * minimalCell + (minimalCols - 1) * minimalCellGap))

      readonly property real compactAvailH: Math.max(40, height - Math.round(22 * ui) - Math.round(14 * ui) - Math.round(16 * ui) - Math.round(18 * ui))
      readonly property real compactAxisW: Math.round(32 * ui)
      readonly property real compactCellGap: Math.max(2.0, 2.8 * ui)
      readonly property int compactCols: Math.max(1, root.visibleWeeks.length)
      readonly property real compactCell: Math.max(3, Math.min(
        (Math.max(60, parent.width - compactAxisW) - compactCellGap * (compactCols - 1)) / compactCols,
        (compactAvailH - compactCellGap * 6) / 7
      ))
      readonly property real compactTargetW: Math.max(Math.round(312 * ui), Math.ceil(compactAxisW + compactCols * compactCell + (compactCols - 1) * compactCellGap))

      width: {
        if (root.githubStyle === "full") {
          return Math.min(parent.width, Math.round(fullLeftWidth + fullGapBetween + fullRadarWidth))
        }
        if (root.githubStyle === "minimal") {
          return Math.min(parent.width, minimalTargetW)
        }
        return Math.min(parent.width, compactTargetW)
      }

    // ── Header (Minimal & Compact styles) ──
    Item {
      id: headerRow
      visible: root.githubStyle !== "full"
      anchors.top: parent.top
      anchors.left: parent.left
      anchors.right: parent.right
      height: Math.round(22 * root.s)

      Row {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: Math.round(6 * root.s)

        Rectangle {
          width: Math.round(18 * root.s)
          height: Math.round(18 * root.s)
          radius: Math.round(9 * root.s)
          color: root.useBrandColors ? Qt.rgba(0.18, 0.63, 0.26, 0.24) : root.pillBgColor
          border.width: 1
          border.color: root.useBrandColors ? Qt.rgba(0.22, 0.83, 0.33, 0.45) : root.pillBorderColor
          anchors.verticalCenter: parent.verticalCenter

          Text {
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: "GH"
            color: root.useBrandColors ? "#39D353" : root.inkColor
            font.family: root.uiFont
            font.pixelSize: Math.max(7, Math.round(8 * root.s))
            font.weight: Font.Bold
          }
        }

        Text {
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: root.hoveredDate !== ""
            ? (root.hoveredDate + " · " + root.hoveredCount)
            : (root.username !== "" ? "@" + root.username : "GitHub")
          color: root.hoveredDate !== "" ? root.inkColor : root.mutedColor
          font.family: root.uiFont
          font.pixelSize: Math.max(9, Math.round(11 * root.s))
          font.weight: Font.DemiBold
          elide: Text.ElideRight
        }
      }

      // Tap pill to cycle style
      Rectangle {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: Math.round(18 * root.s)
        width: badgeText.implicitWidth + Math.round(12 * root.s)
        radius: Math.round(9 * root.s)
        color: root.pillBgColor
        border.width: 1
        border.color: root.pillBorderColor

        Text {
          id: badgeText
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: root.githubStyle === "minimal"
            ? (root.currentStreak + "d")
            : (root.totalContributions + " yr")
          color: root.inkColor
          font.family: root.uiFont
          font.pixelSize: Math.max(8, Math.round(10 * root.s))
          font.weight: Font.Bold
        }

        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: root.styleCycleRequested()
        }
      }
    }

    // ── Full Bento Header (Left: @username + details + centered Total/Best, Right: Radar Chart) ──
    Item {
      id: fullHeroHeader
      visible: root.githubStyle === "full"
      anchors.top: parent.top
      anchors.topMargin: Math.round(4 * contentHost.ui)
      anchors.left: parent.left
      anchors.right: radarContainer.left
      anchors.rightMargin: contentHost.fullGapBetween
      height: Math.round(46 * contentHost.ui)
      clip: true

      // Top micro-row: @username + today + streak
      Row {
        id: fullMetaRow
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: Math.round(5 * contentHost.ui)

        Text {
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: root.username !== "" ? ("@" + root.username) : "GitHub"
          color: root.inkColor
          font.family: root.uiFont
          font.pixelSize: Math.max(8, Math.round(9 * contentHost.ui))
          font.weight: Font.DemiBold
        }

        Text {
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: "·"
          color: root.subtleColor
          font.family: root.uiFont
          font.pixelSize: Math.max(8, Math.round(9 * contentHost.ui))
        }

        Text {
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: "+" + root.todayContributions + " today"
          color: root.mutedColor
          font.family: root.uiFont
          font.pixelSize: Math.max(8, Math.round(9 * contentHost.ui))
          font.weight: Font.Medium
        }

        Text {
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: "·"
          color: root.subtleColor
          font.family: root.uiFont
          font.pixelSize: Math.max(8, Math.round(9 * contentHost.ui))
        }

        Text {
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: root.currentStreak + "d"
          color: root.mutedColor
          font.family: root.uiFont
          font.pixelSize: Math.max(8, Math.round(9 * contentHost.ui))
          font.weight: Font.Medium
        }
      }

      // Centered Big Hero Metrics
      Row {
        id: fullMetricsRow
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: Math.round(16 * contentHost.ui)

        Row {
          spacing: Math.round(4 * contentHost.ui)
          Text {
            textFormat: Text.PlainText
            text: root.hoveredDate !== "" ? String(root.hoveredCount) : String(root.totalContributions)
            color: root.inkColor
            font.family: root.uiFont
            font.pixelSize: Math.round(21 * contentHost.ui)
            font.weight: Font.Bold
            anchors.baseline: totalLbl.baseline
          }
          Text {
            id: totalLbl
            textFormat: Text.PlainText
            text: root.hoveredDate !== "" ? root.hoveredDate.slice(5) : "Total"
            color: root.mutedColor
            font.family: root.uiFont
            font.pixelSize: Math.max(9, Math.round(10 * contentHost.ui))
            font.weight: Font.Medium
          }
        }

        Row {
          spacing: Math.round(4 * contentHost.ui)
          Text {
            textFormat: Text.PlainText
            text: String(root.longestStreak)
            color: root.inkColor
            font.family: root.uiFont
            font.pixelSize: Math.round(21 * contentHost.ui)
            font.weight: Font.Bold
            anchors.baseline: bestLbl.baseline
          }
          Text {
            id: bestLbl
            textFormat: Text.PlainText
            text: "Best"
            color: root.mutedColor
            font.family: root.uiFont
            font.pixelSize: Math.max(9, Math.round(10 * contentHost.ui))
            font.weight: Font.Medium
          }
        }
      }

      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.styleCycleRequested()
      }
    }

    // ── Minimal Hero Stats ──
    Item {
      id: minimalHero
      visible: root.githubStyle === "minimal"
      anchors.top: headerRow.bottom
      anchors.topMargin: Math.round(6 * root.s)
      anchors.left: parent.left
      anchors.right: parent.right
      height: Math.round(38 * root.s)

      Row {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: Math.round(8 * root.s)

        Text {
          textFormat: Text.PlainText
          text: String(root.totalContributions)
          color: root.inkColor
          font.family: root.uiFont
          font.pixelSize: Math.round(26 * root.s)
          font.weight: Font.Bold
          anchors.baseline: subLabel.baseline
        }

        Text {
          id: subLabel
          textFormat: Text.PlainText
          text: "+" + root.todayContributions + " today"
          color: root.mutedColor
          font.family: root.uiFont
          font.pixelSize: Math.max(9, Math.round(10 * root.s))
          font.weight: Font.Medium
        }
      }
    }

    // ── Compact Style Month Labels Row ──
    Item {
      id: compactMonthRow
      visible: root.githubStyle === "compact"
      anchors.top: headerRow.bottom
      anchors.topMargin: Math.round(6 * root.s)
      anchors.left: compactDayAxis.right
      anchors.leftMargin: Math.round(6 * root.s)
      anchors.right: parent.right
      height: Math.round(14 * root.s)

      Repeater {
        model: root.compactMonthLabels
        delegate: Text {
          required property var modelData
          readonly property real colStep: root.displayWeeksCount > 0 ? (compactMonthRow.width / root.displayWeeksCount) : 12
          x: Math.round(modelData.col * colStep)
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: modelData.label
          color: root.mutedColor
          font.family: root.uiFont
          font.pixelSize: Math.max(8, Math.round(9 * root.s))
          font.weight: Font.Medium
        }
      }
    }

    // ── Compact Style Left Day-of-Week Axis (Mon / Wed / Fri / Sun) ──
    Column {
      id: compactDayAxis
      visible: root.githubStyle === "compact"
      anchors.top: compactMonthRow.bottom
      anchors.topMargin: Math.round(2 * root.s)
      anchors.bottom: statsFooter.top
      anchors.bottomMargin: Math.round(6 * root.s)
      anchors.left: parent.left
      width: Math.round(24 * root.s)
      spacing: 0

      Repeater {
        model: ["", "Mon", "", "Wed", "", "Fri", "Sun"]
        delegate: Item {
          required property string modelData
          width: compactDayAxis.width
          height: compactDayAxis.height / 7
          Text {
            visible: modelData !== ""
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: modelData
            color: root.subtleColor
            font.family: root.uiFont
            font.pixelSize: Math.max(7, Math.round(8.5 * root.s))
            font.weight: Font.Medium
          }
        }
      }
    }

    // ── Footer Summary (Compact Style) ──
    Item {
      id: statsFooter
      visible: root.githubStyle === "compact"
      anchors.bottom: parent.bottom
      anchors.left: parent.left
      anchors.right: parent.right
      height: Math.round(16 * root.s)

      Text {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: root.errorText !== ""
          ? root.errorText
          : ("Today: " + root.todayContributions + "  ·  Streak: " + root.currentStreak + "d")
        color: root.mutedColor
        font.family: root.uiFont
        font.pixelSize: Math.max(8, Math.round(10 * root.s))
        font.weight: Font.Medium
      }

      Text {
        visible: root.errorText === ""
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: "Best: " + root.longestStreak + "d"
        color: root.subtleColor
        font.family: root.uiFont
        font.pixelSize: Math.max(8, Math.round(10 * root.s))
        font.weight: Font.Medium
      }
    }

    // ── Contribution Heatmap Canvas (All styles) ──
    Canvas {
      id: heatmapCanvas
      anchors.top: root.githubStyle === "full"
        ? fullHeroHeader.bottom
        : (root.githubStyle === "compact" ? compactMonthRow.bottom : minimalHero.bottom)
      anchors.topMargin: root.githubStyle === "full" ? Math.round(6 * contentHost.ui) : (root.githubStyle === "compact" ? Math.round(4 * contentHost.ui) : Math.round(8 * contentHost.ui))
      anchors.bottom: root.githubStyle === "compact" ? statsFooter.top : parent.bottom
      anchors.bottomMargin: root.githubStyle === "compact" ? Math.round(8 * contentHost.ui) : (root.githubStyle === "full" ? Math.round(4 * contentHost.ui) : 0)
      anchors.left: root.githubStyle === "compact" ? compactDayAxis.right : parent.left
      anchors.leftMargin: root.githubStyle === "compact" ? Math.round(8 * contentHost.ui) : 0
      anchors.right: root.githubStyle === "full" ? radarContainer.left : parent.right
      anchors.rightMargin: root.githubStyle === "full" ? contentHost.fullGapBetween : 0

      onWidthChanged: requestPaint()
      onHeightChanged: requestPaint()

      onPaint: {
        var ctx = getContext("2d")
        ctx.clearRect(0, 0, width, height)
        var cols = root.visibleWeeks.length
        if (cols <= 0 || width <= 0 || height <= 0) return

        var rows = 7
        var gap = root.githubStyle === "full" ? Math.max(2.5, 3.2 * contentHost.ui) : Math.max(2.0, 2.8 * contentHost.ui)
        var cellW = (width - gap * (cols - 1)) / cols
        var cellH = (height - gap * (rows - 1)) / rows
        var cell = Math.max(3, Math.min(cellW, cellH))
        var totalGridW = cols * cell + (cols - 1) * gap
        var totalGridH = rows * cell + (rows - 1) * gap
        var startX = Math.max(0, (width - totalGridW) / 2)
        var startY = Math.max(0, (height - totalGridH) / 2)
        var r = Math.min(cell * 0.28, 3.5 * contentHost.ui)

        for (var c = 0; c < cols; c++) {
          var week = root.visibleWeeks[c]
          if (!week) continue
          for (var d = 0; d < week.length && d < rows; d++) {
            var day = week[d]
            var x = startX + c * (cell + gap)
            var y = startY + d * (cell + gap)
            ctx.fillStyle = root.cssColor(root.levelColor(day ? day.level : 0))
            ctx.beginPath()
            ctx.roundedRect(x, y, cell, cell, r, r)
            ctx.fill()
          }
        }
      }

      HoverHandler {
        onPointChanged: {
          var cols = root.visibleWeeks.length
          if (cols <= 0) return
          var rows = 7
          var gap = root.githubStyle === "full" ? Math.max(2.5, 3.2 * contentHost.ui) : Math.max(2.0, 2.8 * contentHost.ui)
          var cellW = (heatmapCanvas.width - gap * (cols - 1)) / cols
          var cellH = (heatmapCanvas.height - gap * (rows - 1)) / rows
          var cell = Math.max(3, Math.min(cellW, cellH))
          var totalGridW = cols * cell + (cols - 1) * gap
          var totalGridH = rows * cell + (rows - 1) * gap
          var startX = Math.max(0, (heatmapCanvas.width - totalGridW) / 2)
          var startY = Math.max(0, (heatmapCanvas.height - totalGridH) / 2)
          var c = Math.floor((point.position.x - startX) / (cell + gap))
          var d = Math.floor((point.position.y - startY) / (cell + gap))
          if (c >= 0 && c < cols && d >= 0 && d < rows) {
            var week = root.visibleWeeks[c]
            if (week && d < week.length && week[d]) {
              root.hoveredDate = week[d].date
              root.hoveredCount = week[d].count
              return
            }
          }
          root.hoveredDate = ""
          root.hoveredCount = -1
        }
        onHoveredChanged: {
          if (!hovered) {
            root.hoveredDate = ""
            root.hoveredCount = -1
          }
        }
      }
    }

    // ── Right-Side 4-Axis Radar Chart (Full Bento Style) ──
    Item {
      id: radarContainer
      visible: root.githubStyle === "full"
      anchors.top: parent.top
      anchors.bottom: parent.bottom
      anchors.right: parent.right
      width: contentHost.fullRadarWidth

      Canvas {
        id: radarCanvas
        anchors.centerIn: parent
        width: Math.min(parent.width, parent.height) - Math.round(22 * contentHost.ui)
        height: width
        onWidthChanged: if (visible) requestPaint()
        onHeightChanged: if (visible) requestPaint()

        onPaint: {
          var ctx = getContext("2d")
          ctx.clearRect(0, 0, width, height)
          if (width <= 8 || height <= 8) return

          var cx = width / 2
          var cy = height / 2
          var maxR = Math.min(cx, cy) - 4

          // Concentric rings
          var ringCol = Qt.rgba(root.inkColor.r, root.inkColor.g, root.inkColor.b, 0.14)
          ctx.strokeStyle = root.cssColor(ringCol)
          ctx.lineWidth = Math.max(1, 1.0 * root.s)
          var ringSteps = [0.38, 0.68, 1.0]
          for (var i = 0; i < ringSteps.length; i++) {
            ctx.beginPath()
            ctx.arc(cx, cy, maxR * ringSteps[i], 0, Math.PI * 2)
            ctx.stroke()
          }

          // Crosshair axes (45 deg diagonals matching Commits / Code Rev / Issues / Pull Req)
          var angles = [-3 * Math.PI / 4, -Math.PI / 4, Math.PI / 4, 3 * Math.PI / 4]
          ctx.strokeStyle = root.cssColor(Qt.rgba(root.inkColor.r, root.inkColor.g, root.inkColor.b, 0.12))
          for (var a = 0; a < angles.length; a++) {
            ctx.beginPath()
            ctx.moveTo(cx, cy)
            ctx.lineTo(cx + Math.cos(angles[a]) * maxR, cy + Math.sin(angles[a]) * maxR)
            ctx.stroke()
          }

          // Normalized 4-axis values
          var vals = [
            Math.max(0, root.commitsCount),
            Math.max(0, root.reviewsCount),
            Math.max(0, root.issuesCount),
            Math.max(0, root.prsCount)
          ]
          var maxVal = Math.max(1, Math.max(vals[0], Math.max(vals[1], Math.max(vals[2], vals[3]))))
          var pts = []
          for (var k = 0; k < 4; k++) {
            var norm = vals[k] > 0 ? (0.28 + 0.66 * Math.sqrt(vals[k] / maxVal)) : 0.18
            var rad = maxR * norm
            pts.push({
              x: cx + Math.cos(angles[k]) * rad,
              y: cy + Math.sin(angles[k]) * rad
            })
          }

          var pCol = root.radarPrimaryColor()
          ctx.fillStyle = root.cssColor(Qt.rgba(pCol.r, pCol.g, pCol.b, 0.24))
          ctx.strokeStyle = root.cssColor(Qt.rgba(pCol.r, pCol.g, pCol.b, 0.92))
          ctx.lineWidth = Math.max(1.5, 1.6 * root.s)
          ctx.beginPath()
          ctx.moveTo(pts[0].x, pts[0].y)
          for (var p = 1; p < pts.length; p++) {
            ctx.lineTo(pts[p].x, pts[p].y)
          }
          ctx.closePath()
          ctx.fill()
          ctx.stroke()

          // Vertex dots
          ctx.fillStyle = root.cssColor(pCol)
          for (var v = 0; v < pts.length; v++) {
            ctx.beginPath()
            ctx.arc(pts[v].x, pts[v].y, Math.max(2.2, 2.6 * root.s), 0, Math.PI * 2)
            ctx.fill()
          }
        }
      }

      // Corner axis labels around the radar circle
      Text {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.topMargin: Math.round(4 * root.s)
        anchors.leftMargin: Math.round(4 * root.s)
        textFormat: Text.PlainText
        text: "Commits"
        color: root.mutedColor
        font.family: root.uiFont
        font.pixelSize: Math.max(7, Math.round(8.5 * root.s))
        font.weight: Font.Medium
      }
      Text {
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: Math.round(4 * root.s)
        anchors.rightMargin: Math.round(4 * root.s)
        textFormat: Text.PlainText
        text: "Code Rev."
        color: root.mutedColor
        font.family: root.uiFont
        font.pixelSize: Math.max(7, Math.round(8.5 * root.s))
        font.weight: Font.Medium
      }
      Text {
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.bottomMargin: Math.round(4 * root.s)
        anchors.leftMargin: Math.round(4 * root.s)
        textFormat: Text.PlainText
        text: "Pull Req."
        color: root.mutedColor
        font.family: root.uiFont
        font.pixelSize: Math.max(7, Math.round(8.5 * root.s))
        font.weight: Font.Medium
      }
      Text {
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        anchors.bottomMargin: Math.round(4 * contentHost.ui)
        anchors.rightMargin: Math.round(4 * contentHost.ui)
        textFormat: Text.PlainText
        text: "Issues"
        color: root.mutedColor
        font.family: root.uiFont
        font.pixelSize: Math.max(7, Math.round(8.5 * contentHost.ui))
        font.weight: Font.Medium
      }
    }
    }
  }
}
