import QtQuick
import Quickshell
import qs.Commons
import qs.Ui

// A GitHub-style contribution heatmap grid displaying agent activity frequency,
// token volume, active dates, and streaks. Compatible with DOJI Neo-Tactile
// design system across Overview and individual Agent tabs.
BorderSurface {
  id: gridRoot

  property var providers: []
  property var provider: null
  property color accentColor: "#D0FF00"
  property color foreground: Color.foreground
  property color dim: Qt.darker(foreground, 1.55)
  property color surface: Color.popups.background
  property color borderColor: alpha(accentColor, 0.20)
  property string fontFamily: Style.font.family
  property string title: "ACTIVITY CADENCE"

  property var hoveredCell: null

  function alpha(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }

  function formatTokens(n) {
    var v = Number(n || 0)
    if (!isFinite(v) || v <= 0) return "0"
    if (v >= 1e9) return (v / 1e9).toFixed(1).replace(/\.0$/, "") + "B"
    if (v >= 1e6) return (v / 1e6).toFixed(1).replace(/\.0$/, "") + "M"
    if (v >= 1e3) return (v / 1e3).toFixed(1).replace(/\.0$/, "") + "k"
    return String(Math.round(v))
  }

  // Layout sizing
  readonly property int dayLabelWidth: Style.space(14)
  readonly property int colSpacing: Style.space(3)
  readonly property int rowSpacing: Style.space(3)
  readonly property int cellSize: Style.space(10)
  readonly property int colPitch: cellSize + colSpacing

  // Dynamically calculate how many weeks fit in the available width
  readonly property int weeksCount: {
    var available = width - Style.space(24) - dayLabelWidth - Style.space(6)
    if (available <= 0) return 16
    return Math.max(12, Math.min(22, Math.floor(available / colPitch)))
  }

  radius: Style.cornerRadius + Style.space(2)
  color: surface
  borderSpec: Border.flat(borderColor, 1)

  implicitHeight: mainLayout.implicitHeight + Style.space(20)

  readonly property var gridData: {
    // React to inputs
    var dummyP = gridRoot.provider
    var dummyList = gridRoot.providers
    var dummyWeeks = gridRoot.weeksCount
    return computeGrid()
  }

  function computeGrid() {
    var now = new Date()
    var todayStr = now.getFullYear() + "-"
      + String(now.getMonth() + 1).padStart(2, "0") + "-"
      + String(now.getDate()).padStart(2, "0")
    var todayDow = now.getDay() // 0 = Sun, 1 = Mon, ..., 6 = Sat

    var list = []
    if (gridRoot.provider) {
      list.push(gridRoot.provider)
    } else if (Array.isArray(gridRoot.providers)) {
      list = gridRoot.providers
    }

    var dateMap = {}
    var allActiveDates = {}
    var peak = 0

    for (var i = 0; i < list.length; i++) {
      var p = list[i]
      if (!p) continue
      var pName = String(p.providerName || p.name || p.id || "Agent")

      // 1. activeDates
      var act = Array.isArray(p.activeDates) ? p.activeDates : []
      for (var a = 0; a < act.length; a++) {
        var dStr = String(act[a])
        if (!dateMap[dStr]) {
          dateMap[dStr] = { tokens: 0, active: true, agents: [pName] }
        } else {
          dateMap[dStr].active = true
          if (dateMap[dStr].agents.indexOf(pName) < 0) dateMap[dStr].agents.push(pName)
        }
        allActiveDates[dStr] = true
      }

      // 2. recentDays
      var rec = Array.isArray(p.recentDays) ? p.recentDays : []
      for (var r = 0; r < rec.length; r++) {
        var rItem = rec[r]
        if (!rItem || !rItem.date) continue
        var rDate = String(rItem.date)
        var count = Number(rItem.messageCount || 0)
        if (!dateMap[rDate]) {
          dateMap[rDate] = { tokens: count, active: count > 0, agents: count > 0 ? [pName] : [] }
        } else {
          dateMap[rDate].tokens += count
          if (count > 0) {
            dateMap[rDate].active = true
            if (dateMap[rDate].agents.indexOf(pName) < 0) dateMap[rDate].agents.push(pName)
          }
        }
        if (count > 0) allActiveDates[rDate] = true
      }

      // 3. dailyTokens
      var dt = p.dailyTokens || p.dailyUsage || null
      if (dt && typeof dt === "object") {
        for (var dayKey in dt) {
          var dayCount = Number(dt[dayKey] || 0)
          if (!dateMap[dayKey]) {
            dateMap[dayKey] = { tokens: dayCount, active: dayCount > 0, agents: dayCount > 0 ? [pName] : [] }
          } else {
            dateMap[dayKey].tokens = Math.max(dateMap[dayKey].tokens, dayCount)
            if (dayCount > 0) {
              dateMap[dayKey].active = true
              if (dateMap[dayKey].agents.indexOf(pName) < 0) dateMap[dayKey].agents.push(pName)
            }
          }
          if (dayCount > 0) allActiveDates[dayKey] = true
        }
      }

      // 4. Today total tokens
      if (p.todayTotalTokens && Number(p.todayTotalTokens) > 0) {
        var todayTok = Number(p.todayTotalTokens)
        if (!dateMap[todayStr]) {
          dateMap[todayStr] = { tokens: todayTok, active: true, agents: [pName] }
        } else {
          dateMap[todayStr].tokens = Math.max(dateMap[todayStr].tokens, todayTok)
          dateMap[todayStr].active = true
          if (dateMap[todayStr].agents.indexOf(pName) < 0) dateMap[todayStr].agents.push(pName)
        }
        allActiveDates[todayStr] = true
      }
    }

    // Week columns
    var wCount = gridRoot.weeksCount
    var currentSunday = new Date(now.getFullYear(), now.getMonth(), now.getDate() - todayDow)
    var col0SundayMs = currentSunday.getTime() - ((wCount - 1) * 7 * 86400000)

    // Find peak in visible window
    for (var c = 0; c < wCount; c++) {
      var colSunMs = col0SundayMs + (c * 7 * 86400000)
      for (var row = 0; row < 7; row++) {
        var cellD = new Date(colSunMs + (row * 86400000))
        var cellStr = cellD.getFullYear() + "-"
          + String(cellD.getMonth() + 1).padStart(2, "0") + "-"
          + String(cellD.getDate()).padStart(2, "0")
        var isFut = (c === wCount - 1 && row > todayDow) || (cellD.getTime() > now.getTime())
        if (!isFut && dateMap[cellStr]) {
          peak = Math.max(peak, dateMap[cellStr].tokens)
        }
      }
    }

    var monthNames = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    var columns = []
    var activeDaysInWindow = 0
    var lastMonth = ""
    var lastMonthCol = -10

    for (var colIdx = 0; colIdx < wCount; colIdx++) {
      var cSunMs = col0SundayMs + (colIdx * 7 * 86400000)
      var midWeek = new Date(cSunMs + (3 * 86400000))
      var midMonthName = monthNames[midWeek.getMonth()]
      var showMonth = ""
      if (midMonthName !== lastMonth && (colIdx - lastMonthCol >= 3)) {
        showMonth = midMonthName
        lastMonth = midMonthName
        lastMonthCol = colIdx
      }

      var cells = []
      for (var rIdx = 0; rIdx < 7; rIdx++) {
        var cDate = new Date(cSunMs + (rIdx * 86400000))
        var cDateStr = cDate.getFullYear() + "-"
          + String(cDate.getMonth() + 1).padStart(2, "0") + "-"
          + String(cDate.getDate()).padStart(2, "0")
        var isToday = (cDateStr === todayStr)
        var isFuture = (colIdx === wCount - 1 && rIdx > todayDow) || (cDate.getTime() > now.getTime())
        var data = dateMap[cDateStr] || { tokens: 0, active: false, agents: [] }

        var level = 0
        if (!isFuture) {
          if (data.tokens > 0 && peak > 0) {
            var ratio = data.tokens / peak
            if (ratio >= 0.70) level = 4
            else if (ratio >= 0.35) level = 3
            else if (ratio >= 0.12) level = 2
            else level = 1
          } else if (data.active) {
            level = 2
          }
          if (level > 0) activeDaysInWindow++
        }

        cells.push({
          dateStr: cDateStr,
          dayName: ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"][rIdx],
          monthName: monthNames[cDate.getMonth()],
          dayOfMonth: cDate.getDate(),
          isToday: isToday,
          isFuture: isFuture,
          level: level,
          tokens: data.tokens,
          active: data.active,
          agents: data.agents
        })
      }

      columns.push({
        colIndex: colIdx,
        monthLabel: showMonth,
        cells: cells
      })
    }

    // Current streak
    var currStreak = 0
    var checkDate = new Date(now.getFullYear(), now.getMonth(), now.getDate())
    if (!allActiveDates[todayStr]) {
      checkDate = new Date(now.getFullYear(), now.getMonth(), now.getDate() - 1)
    }
    while (true) {
      var dKey = checkDate.getFullYear() + "-"
        + String(checkDate.getMonth() + 1).padStart(2, "0") + "-"
        + String(checkDate.getDate()).padStart(2, "0")
      if (allActiveDates[dKey]) {
        currStreak++
        checkDate = new Date(checkDate.getTime() - 86400000)
      } else {
        break
      }
    }

    // Longest streak
    var sortedDates = Object.keys(allActiveDates).sort()
    var longestStreak = 0
    var tempStreak = 0
    var prevMs = 0
    for (var s = 0; s < sortedDates.length; s++) {
      var sDate = new Date(sortedDates[s] + "T00:00:00")
      var sMs = sDate.getTime()
      if (prevMs === 0) {
        tempStreak = 1
      } else if (Math.round((sMs - prevMs) / 86400000) === 1) {
        tempStreak++
      } else {
        tempStreak = 1
      }
      if (tempStreak > longestStreak) longestStreak = tempStreak
      prevMs = sMs
    }

    var col0Date = new Date(col0SundayMs)
    var startStr = monthNames[col0Date.getMonth()] + " " + col0Date.getDate()
    var endStr = monthNames[now.getMonth()] + " " + now.getDate()

    return {
      columns: columns,
      activeDaysCount: activeDaysInWindow,
      currentStreak: currStreak,
      longestStreak: longestStreak,
      dateRangeText: startStr + " – " + endStr,
      peak: peak
    }
  }

  Column {
    id: mainLayout
    width: parent.width - Style.space(24)
    x: Style.space(12)
    y: Style.space(10)
    spacing: Style.space(7)

    // Top Header: Title and Streak Badge
    Item {
      width: parent.width
      implicitHeight: Math.max(titleText.implicitHeight, badgeContainer.implicitHeight)

      Text {
        id: titleText
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        text: gridRoot.title
        color: gridRoot.dim
        font.family: gridRoot.fontFamily
        font.pixelSize: Style.font.caption
        font.bold: true
      }

      BorderSurface {
        id: badgeContainer
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        implicitWidth: badgeText.implicitWidth + Style.space(12)
        implicitHeight: badgeText.implicitHeight + Style.space(4)
        radius: height / 2
        color: alpha(gridRoot.accentColor, 0.12)
        borderSpec: Border.flat(alpha(gridRoot.accentColor, 0.35), 1)

        Text {
          id: badgeText
          anchors.centerIn: parent
          text: {
            var s = gridRoot.gridData.currentStreak
            var a = gridRoot.gridData.activeDaysCount
            if (s > 1) return s + "d streak 🔥"
            return a + (a === 1 ? " active day" : " active days")
          }
          color: gridRoot.accentColor
          font.family: gridRoot.fontFamily
          font.pixelSize: Style.font.caption - 1
          font.bold: true
        }
      }
    }

    // Grid container
    Column {
      id: gridContainer
      width: parent.width
      spacing: Style.space(4)

      // Month labels header row
      Item {
        width: parent.width
        implicitHeight: Style.space(12)

        Row {
          x: gridRoot.dayLabelWidth + Style.space(6)
          spacing: gridRoot.colSpacing

          Repeater {
            model: gridRoot.gridData.columns

            Item {
              required property var modelData
              width: gridRoot.cellSize
              height: Style.space(12)

              Text {
                visible: !!modelData.monthLabel
                text: modelData.monthLabel
                color: gridRoot.dim
                font.family: gridRoot.fontFamily
                font.pixelSize: Style.font.caption - 2
                font.bold: true
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
              }
            }
          }
        }
      }

      // Heatmap body: Day labels + Week columns
      Row {
        width: parent.width
        spacing: Style.space(6)

        // Day of week labels on left (M, W, F)
        Column {
          width: gridRoot.dayLabelWidth
          spacing: gridRoot.rowSpacing

          Repeater {
            model: 7

            Item {
              required property int index
              width: gridRoot.dayLabelWidth
              height: gridRoot.cellSize

              Text {
                anchors.centerIn: parent
                visible: index === 1 || index === 3 || index === 5
                text: index === 1 ? "M" : (index === 3 ? "W" : "F")
                color: gridRoot.dim
                font.family: gridRoot.fontFamily
                font.pixelSize: Style.font.caption - 2
              }
            }
          }
        }

        // Columns of cells
        Row {
          spacing: gridRoot.colSpacing

          Repeater {
            model: gridRoot.gridData.columns

            Column {
              id: weekCol
              required property var modelData
              spacing: gridRoot.rowSpacing

              Repeater {
                model: weekCol.modelData.cells

                Rectangle {
                  id: cellRect
                  required property var modelData
                  width: gridRoot.cellSize
                  height: gridRoot.cellSize
                  radius: 2

                  visible: !modelData.isFuture
                  opacity: modelData.isFuture ? 0 : 1

                  color: {
                    if (modelData.isToday && modelData.level === 0) return "transparent"
                    if (modelData.level === 0) return gridRoot.alpha(gridRoot.foreground, 0.16)
                    if (modelData.level === 1) return gridRoot.alpha(gridRoot.accentColor, 0.22)
                    if (modelData.level === 2) return gridRoot.alpha(gridRoot.accentColor, 0.45)
                    if (modelData.level === 3) return gridRoot.alpha(gridRoot.accentColor, 0.72)
                    return gridRoot.accentColor
                  }

                  border.width: modelData.isToday ? 1.5 : (modelData.level === 0 ? 1 : 0)
                  border.color: {
                    if (modelData.isToday) return gridRoot.accentColor
                    return gridRoot.alpha(gridRoot.foreground, 0.08)
                  }

                  // Hover highlight
                  Rectangle {
                    anchors.fill: parent
                    radius: parent.radius
                    visible: cellMouse.containsMouse
                    color: gridRoot.alpha(gridRoot.foreground, 0.25)
                  }

                  MouseArea {
                    id: cellMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: gridRoot.hoveredCell = cellRect.modelData
                    onExited: {
                      if (gridRoot.hoveredCell && gridRoot.hoveredCell.dateStr === cellRect.modelData.dateStr) {
                        gridRoot.hoveredCell = null
                      }
                    }
                  }
                }
              }
            }
          }
        }
      }
    }

    // Bottom interactive info line & legend
    Item {
      width: parent.width
      implicitHeight: Math.max(infoLineText.implicitHeight, legendRow.implicitHeight)

      // Hover status or streak summary
      Text {
        id: infoLineText
        anchors.left: parent.left
        anchors.right: legendRow.left
        anchors.rightMargin: Style.space(8)
        anchors.verticalCenter: parent.verticalCenter
        elide: Text.ElideRight
        font.family: gridRoot.fontFamily
        font.pixelSize: Style.font.caption - 1

        text: {
          var h = gridRoot.hoveredCell
          if (h) {
            var tokStr = h.tokens > 0 ? gridRoot.formatTokens(h.tokens) + " tokens" : (h.active ? "Active" : "No activity")
            var agStr = h.agents && h.agents.length > 0 ? " · " + h.agents.join(", ") : ""
            return h.dayName + ", " + h.monthName + " " + h.dayOfMonth + " · " + tokStr + agStr
          }
          var s = gridRoot.gridData
          return s.activeDaysCount + " active days (" + s.dateRangeText + ")" + (s.longestStreak > 1 ? " · Best: " + s.longestStreak + "d" : "")
        }

        color: gridRoot.hoveredCell ? gridRoot.foreground : gridRoot.dim
      }

      // Heatmap Legend: Less [0][1][2][3][4] More
      Row {
        id: legendRow
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(3)

        Text {
          text: "Less"
          color: gridRoot.dim
          font.family: gridRoot.fontFamily
          font.pixelSize: Style.font.caption - 2
          anchors.verticalCenter: parent.verticalCenter
        }

        Rectangle {
          width: Style.space(8)
          height: Style.space(8)
          radius: 1.5
          color: gridRoot.alpha(gridRoot.surface, 0.95)
          border.width: 1
          border.color: gridRoot.alpha(gridRoot.foreground, 0.08)
          anchors.verticalCenter: parent.verticalCenter
        }

        Rectangle {
          width: Style.space(8)
          height: Style.space(8)
          radius: 1.5
          color: gridRoot.alpha(gridRoot.accentColor, 0.22)
          anchors.verticalCenter: parent.verticalCenter
        }

        Rectangle {
          width: Style.space(8)
          height: Style.space(8)
          radius: 1.5
          color: gridRoot.alpha(gridRoot.accentColor, 0.45)
          anchors.verticalCenter: parent.verticalCenter
        }

        Rectangle {
          width: Style.space(8)
          height: Style.space(8)
          radius: 1.5
          color: gridRoot.alpha(gridRoot.accentColor, 0.72)
          anchors.verticalCenter: parent.verticalCenter
        }

        Rectangle {
          width: Style.space(8)
          height: Style.space(8)
          radius: 1.5
          color: gridRoot.accentColor
          anchors.verticalCenter: parent.verticalCenter
        }

        Text {
          text: "More"
          color: gridRoot.dim
          font.family: gridRoot.fontFamily
          font.pixelSize: Style.font.caption - 2
          anchors.verticalCenter: parent.verticalCenter
        }
      }
    }
  }
}
