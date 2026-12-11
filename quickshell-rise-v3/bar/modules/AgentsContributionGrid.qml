import QtQuick
import Quickshell

// A GitHub-style contribution heatmap grid displaying agent activity frequency,
// token volume, active dates, and streaks. Compatible with DOJI Neo-Tactile
// design system across Overview and individual Agent tabs.
Rectangle {
  id: gridRoot

  property var providers: []
  property var provider: null
  property color accentColor: "#D0FF00"
  property color foreground: "#EAEAEA"
  property color dim: Qt.rgba(foreground.r, foreground.g, foreground.b, 0.62)
  property color surface: "#14161A"
  property color borderColor: alpha(accentColor, 0.20)
  property color emptyCellColor: alpha(foreground, 0.08)
  property string fontFamily: "monospace"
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
  readonly property int dayLabelWidth: 14
  readonly property int colSpacing: 3
  readonly property int rowSpacing: 3
  readonly property int cellSize: 10
  readonly property int colPitch: cellSize + colSpacing

  // Dynamically calculate how many weeks fit in the available width
  readonly property int weeksCount: {
    var available = width - 24 - dayLabelWidth - 6
    if (available <= 0) return 16
    return Math.max(12, Math.min(22, Math.floor(available / colPitch)))
  }

  radius: 10
  color: surface
  border.color: borderColor
  border.width: 1

  implicitHeight: mainLayout.implicitHeight + 20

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
        var item = rec[r]
        if (!item || !item.date) continue
        var dateVal = String(item.date)
        var count = Number(item.messageCount || item.tokens || item.tokenCount || 0)
        if (!dateMap[dateVal]) {
          dateMap[dateVal] = { tokens: count, active: count > 0, agents: count > 0 ? [pName] : [] }
        } else {
          dateMap[dateVal].tokens += count
          if (count > 0) {
            dateMap[dateVal].active = true
            if (dateMap[dateVal].agents.indexOf(pName) < 0) dateMap[dateVal].agents.push(pName)
          }
        }
        if (count > 0) allActiveDates[dateVal] = true
      }

      // 3. dailyTokens
      if (p.dailyTokens && typeof p.dailyTokens === "object") {
        for (var dKey in p.dailyTokens) {
          var tCount = Number(p.dailyTokens[dKey] || 0)
          if (!dateMap[dKey]) {
            dateMap[dKey] = { tokens: tCount, active: tCount > 0, agents: tCount > 0 ? [pName] : [] }
          } else {
            // Pick max if dailyTokens repeats recentDays to avoid double counting
            if (dateMap[dKey].tokens < tCount) dateMap[dKey].tokens = tCount
            if (tCount > 0) {
              dateMap[dKey].active = true
              if (dateMap[dKey].agents.indexOf(pName) < 0) dateMap[dKey].agents.push(pName)
            }
          }
          if (tCount > 0) allActiveDates[dKey] = true
        }
      }
    }

    for (var k in dateMap) {
      if (dateMap[k].tokens > peak) peak = dateMap[k].tokens
    }

    var totalDays = gridRoot.weeksCount * 7
    var oldestDate = new Date(now.getTime())
    oldestDate.setDate(now.getDate() - (totalDays - 1 - (6 - todayDow)))
    oldestDate.setHours(0, 0, 0, 0)

    var monthNames = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    var dayNames = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]

    var columns = []
    var cur = new Date(oldestDate.getTime())
    var prevMonth = -1

    for (var w = 0; w < gridRoot.weeksCount; w++) {
      var cells = []
      var monthLabel = ""

      for (var d = 0; d < 7; d++) {
        var cellDate = new Date(cur.getTime())
        var cYear = cellDate.getFullYear()
        var cMonth = cellDate.getMonth()
        var cDay = cellDate.getDate()
        var cDow = cellDate.getDay()

        var dString = cYear + "-"
          + String(cMonth + 1).padStart(2, "0") + "-"
          + String(cDay).padStart(2, "0")

        var isToday = (dString === todayStr)
        var isFuture = (cellDate.getTime() > now.getTime() && !isToday)

        var entry = dateMap[dString] || { tokens: 0, active: false, agents: [] }
        var tokens = entry.tokens
        var active = entry.active || tokens > 0

        var level = 0
        if (tokens > 0) {
          if (peak <= 0) level = 1
          else {
            var ratio = tokens / peak
            if (ratio >= 0.70) level = 4
            else if (ratio >= 0.40) level = 3
            else if (ratio >= 0.15) level = 2
            else level = 1
          }
        } else if (active) {
          level = 1
        }

        if (d === 0) {
          if (cMonth !== prevMonth) {
            monthLabel = monthNames[cMonth]
            prevMonth = cMonth
          }
        }

        cells.push({
          dateStr: dString,
          monthName: monthNames[cMonth],
          dayOfMonth: cDay,
          dayName: dayNames[cDow],
          tokens: tokens,
          active: active,
          level: level,
          isToday: isToday,
          isFuture: isFuture,
          agents: entry.agents
        })

        cur.setDate(cur.getDate() + 1)
      }

      columns.push({
        monthLabel: monthLabel,
        cells: cells
      })
    }

    var allDatesSorted = Object.keys(allActiveDates).sort()
    var activeDaysCount = allDatesSorted.length

    var currentStreak = 0
    var checkDate = new Date(now.getTime())
    var todayKey = checkDate.getFullYear() + "-"
      + String(checkDate.getMonth() + 1).padStart(2, "0") + "-"
      + String(checkDate.getDate()).padStart(2, "0")

    if (!allActiveDates[todayKey]) {
      checkDate.setDate(checkDate.getDate() - 1)
    }

    while (true) {
      var dKey = checkDate.getFullYear() + "-"
        + String(checkDate.getMonth() + 1).padStart(2, "0") + "-"
        + String(checkDate.getDate()).padStart(2, "0")
      if (allActiveDates[dKey]) {
        currentStreak++
        checkDate.setDate(checkDate.getDate() - 1)
      } else {
        break
      }
    }

    var longestStreak = 0
    var tempStreak = 0
    var lastEpochDay = -1

    for (var s = 0; s < allDatesSorted.length; s++) {
      var parts = allDatesSorted[s].split("-")
      var eDay = Math.floor(Date.UTC(parseInt(parts[0]), parseInt(parts[1]) - 1, parseInt(parts[2])) / 86400000)

      if (lastEpochDay < 0) {
        tempStreak = 1
      } else if (eDay === lastEpochDay + 1) {
        tempStreak++
      } else if (eDay > lastEpochDay + 1) {
        tempStreak = 1
      }

      if (tempStreak > longestStreak) longestStreak = tempStreak
      lastEpochDay = eDay
    }

    var startCell = columns[0].cells[0]
    var endCell = columns[columns.length - 1].cells[6]
    var dateRangeText = startCell.monthName + " " + startCell.dayOfMonth + " - " + endCell.monthName + " " + endCell.dayOfMonth

    return {
      columns: columns,
      activeDaysCount: activeDaysCount,
      currentStreak: currentStreak,
      longestStreak: longestStreak,
      dateRangeText: dateRangeText,
      peakTokens: peak
    }
  }

  Column {
    id: mainLayout
    width: parent.width - 24
    x: 12
    y: 10
    spacing: 7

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
        font.pixelSize: 10
        font.bold: true
      }

      Rectangle {
        id: badgeContainer
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        implicitWidth: badgeText.implicitWidth + 12
        implicitHeight: badgeText.implicitHeight + 4
        radius: height / 2
        color: alpha(gridRoot.accentColor, 0.12)
        border.color: alpha(gridRoot.accentColor, 0.35)
        border.width: 1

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
          font.pixelSize: 9
          font.bold: true
        }
      }
    }

    // Grid container
    Column {
      id: gridContainer
      width: parent.width
      spacing: 4

      // Month labels header row
      Item {
        width: parent.width
        implicitHeight: 12

        Row {
          x: gridRoot.dayLabelWidth + 6
          spacing: gridRoot.colSpacing

          Repeater {
            model: gridRoot.gridData.columns

            Item {
              required property var modelData
              width: gridRoot.cellSize
              height: 12

              Text {
                visible: !!modelData.monthLabel
                text: modelData.monthLabel
                color: gridRoot.dim
                font.family: gridRoot.fontFamily
                font.pixelSize: 8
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
        spacing: 6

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
                font.pixelSize: 8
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
                    if (modelData.level === 0) return gridRoot.emptyCellColor
                    if (modelData.level === 1) return gridRoot.alpha(gridRoot.accentColor, 0.24)
                    if (modelData.level === 2) return gridRoot.alpha(gridRoot.accentColor, 0.48)
                    if (modelData.level === 3) return gridRoot.alpha(gridRoot.accentColor, 0.74)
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
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        elide: Text.ElideRight
        font.family: gridRoot.fontFamily
        font.pixelSize: 9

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
        spacing: 3

        Text {
          text: "Less"
          color: gridRoot.dim
          font.family: gridRoot.fontFamily
          font.pixelSize: 8
          anchors.verticalCenter: parent.verticalCenter
        }

        Rectangle {
          width: 8
          height: 8
          radius: 1.5
          color: gridRoot.emptyCellColor
          border.width: 1
          border.color: gridRoot.alpha(gridRoot.foreground, 0.12)
          anchors.verticalCenter: parent.verticalCenter
        }

        Rectangle {
          width: 8
          height: 8
          radius: 1.5
          color: gridRoot.alpha(gridRoot.accentColor, 0.22)
          anchors.verticalCenter: parent.verticalCenter
        }

        Rectangle {
          width: 8
          height: 8
          radius: 1.5
          color: gridRoot.alpha(gridRoot.accentColor, 0.45)
          anchors.verticalCenter: parent.verticalCenter
        }

        Rectangle {
          width: 8
          height: 8
          radius: 1.5
          color: gridRoot.alpha(gridRoot.accentColor, 0.72)
          anchors.verticalCenter: parent.verticalCenter
        }

        Rectangle {
          width: 8
          height: 8
          radius: 1.5
          color: gridRoot.accentColor
          anchors.verticalCenter: parent.verticalCenter
        }

        Text {
          text: "More"
          color: gridRoot.dim
          font.family: gridRoot.fontFamily
          font.pixelSize: 8
          anchors.verticalCenter: parent.verticalCenter
        }
      }
    }
  }
}
