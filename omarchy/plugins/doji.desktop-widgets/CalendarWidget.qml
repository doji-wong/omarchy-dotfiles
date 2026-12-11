import QtQuick
import qs.Commons as Commons

WidgetCard {
  id: root

  property string calendarStyle: "extended" // "today" | "month" | "extended"
  property bool useBrandColors: false
  readonly property color brandAccentColor: "#FF453A"
  showAmbientGlow: useBrandColors
  ambientGlowColor: brandAccentColor
  property color mutedColor: Qt.rgba(1.0, 1.0, 1.0, 0.68)
  property color subtleColor: Qt.rgba(1.0, 1.0, 1.0, 0.34)
  property color dividerColor: Qt.rgba(1.0, 1.0, 1.0, 0.22)
  property color todayBgColor: "#FFFFFF"
  property color todayFgColor: "#1D1D1F"
  property color pillBgColor: Qt.rgba(1.0, 1.0, 1.0, 0.22)
  property color pillBorderColor: Qt.rgba(1.0, 1.0, 1.0, 0.38)
  property color hoverBgColor: Qt.rgba(1.0, 1.0, 1.0, 0.22)

  signal styleCycleRequested()

  baseWidth: calendarStyle === "extended" ? 344 : 180
  baseHeight: 180
  baseRadius: 24

  property date today: new Date()
  property int viewYear: today.getFullYear()
  property int viewMonth: today.getMonth()

  readonly property string uiFont: "Adwaita Sans"
  readonly property var activeLocale: Qt.locale(Commons.I18n.formatLocale)
  readonly property int weekStart: activeLocale.firstDayOfWeek // Qt: 1=Mon .. 7=Sun
  readonly property bool viewingCurrentMonth: viewYear === today.getFullYear() && viewMonth === today.getMonth()
  readonly property int todayQtDay: today.getDay() === 0 ? 7 : today.getDay()

  // Keep today updated across midnight.
  Timer {
    interval: 60000
    running: root.visible
    repeat: true
    triggeredOnStart: true
    onTriggered: {
      var now = new Date()
      var changedDay = now.getDate() !== root.today.getDate()
        || now.getMonth() !== root.today.getMonth()
        || now.getFullYear() !== root.today.getFullYear()
      if (changedDay) {
        var wasCurrent = root.viewingCurrentMonth
        root.today = now
        if (wasCurrent) {
          root.viewYear = now.getFullYear()
          root.viewMonth = now.getMonth()
        }
      }
    }
  }

  function stepMonth(delta) {
    var d = new Date(viewYear, viewMonth + delta, 1, 12)
    viewYear = d.getFullYear()
    viewMonth = d.getMonth()
  }

  function jumpToday() {
    viewYear = today.getFullYear()
    viewMonth = today.getMonth()
  }

  readonly property var weekdayLabels: {
    var labels = []
    for (var i = 0; i < 7; i++) {
      var qtDay = ((weekStart - 1 + i) % 7) + 1
      var name = activeLocale.standaloneDayName(qtDay, Locale.NarrowFormat)
      labels.push(name ? name.charAt(0).toUpperCase() : "")
    }
    return labels
  }

  readonly property var dayCells: {
    var first = new Date(viewYear, viewMonth, 1, 12)
    var firstJsDay = first.getDay() // 0=Sun .. 6=Sat
    var firstQtDay = firstJsDay === 0 ? 7 : firstJsDay
    var offset = (firstQtDay - weekStart + 7) % 7
    var start = new Date(viewYear, viewMonth, 1 - offset, 12)

    var cells = []
    var tY = today.getFullYear()
    var tM = today.getMonth()
    var tD = today.getDate()

    for (var i = 0; i < 42; i++) {
      var cellDate = new Date(start.getFullYear(), start.getMonth(), start.getDate() + i, 12)
      var cY = cellDate.getFullYear()
      var cM = cellDate.getMonth()
      var cD = cellDate.getDate()
      cells.push({
        day: cD,
        inMonth: (cY === viewYear && cM === viewMonth),
        isToday: (cY === tY && cM === tM && cD === tD)
      })
    }
    return cells
  }

  // 1. Compact macOS Digital Today view ("today")
  Column {
    id: todayOnlyLayout
    visible: root.calendarStyle === "today"
    anchors.centerIn: parent
    width: parent.width - Math.round(28 * root.s)
    spacing: Math.round(2 * root.s)

    Text {
      width: parent.width
      textFormat: Text.PlainText
      text: root.activeLocale.standaloneDayName(root.todayQtDay, Locale.LongFormat).toUpperCase()
      color: root.useBrandColors
        ? root.brandAccentColor
        : Qt.rgba(root.inkColor.r, root.inkColor.g, root.inkColor.b, 0.78)
      font.family: root.uiFont
      font.pixelSize: Math.round(12 * root.s)
      font.weight: Font.Bold
      font.letterSpacing: 0.9 * root.s
      horizontalAlignment: Text.AlignHCenter
    }

    Text {
      width: parent.width
      textFormat: Text.PlainText
      text: String(root.today.getDate())
      color: root.inkColor
      font.family: root.uiFont
      font.pixelSize: Math.round(74 * root.s)
      font.weight: Font.Bold
      font.letterSpacing: -2.0 * root.s
      font.features: ({ "tnum": 1 })
      horizontalAlignment: Text.AlignHCenter
      lineHeight: 0.92
    }

    Text {
      width: parent.width
      textFormat: Text.PlainText
      text: root.activeLocale.standaloneMonthName(root.today.getMonth(), Locale.LongFormat)
        + " " + root.today.getFullYear()
      color: root.mutedColor
      font.family: root.uiFont
      font.pixelSize: Math.round(12 * root.s)
      font.weight: Font.Medium
      horizontalAlignment: Text.AlignHCenter
    }
  }

  // 2. Month Grid & Extended (Digital Today + Month Grid) layouts
  Row {
    id: calendarBody
    visible: root.calendarStyle !== "today"
    anchors.fill: parent
    anchors.margins: Math.round(14 * root.s)
    spacing: Math.round(12 * root.s)

    // Left digital Today pane (shown in "extended" mode)
    Item {
      id: extendedTodayPane
      visible: root.calendarStyle === "extended"
      width: Math.round(Math.min(148 * root.sFit, parent.width * 0.40))
      height: parent.height

      Column {
        anchors.centerIn: parent
        anchors.horizontalCenterOffset: -Math.round(1 * root.s)
        width: parent.width
        spacing: Math.round(2 * root.s)

        Text {
          width: parent.width
          textFormat: Text.PlainText
          text: root.activeLocale.standaloneDayName(root.todayQtDay, Locale.LongFormat).toUpperCase()
          color: root.useBrandColors
            ? root.brandAccentColor
            : Qt.rgba(root.inkColor.r, root.inkColor.g, root.inkColor.b, 0.78)
          font.family: root.uiFont
          font.pixelSize: Math.round(11 * root.s)
          font.weight: Font.Bold
          font.letterSpacing: 0.8 * root.s
          horizontalAlignment: Text.AlignHCenter
        }

        Text {
          width: parent.width
          textFormat: Text.PlainText
          text: String(root.today.getDate())
          color: root.inkColor
          font.family: root.uiFont
          font.pixelSize: Math.round(60 * root.s)
          font.weight: Font.Bold
          font.letterSpacing: -1.6 * root.s
          font.features: ({ "tnum": 1 })
          horizontalAlignment: Text.AlignHCenter
          lineHeight: 0.94
        }

        Text {
          width: parent.width
          textFormat: Text.PlainText
          text: root.activeLocale.standaloneMonthName(root.today.getMonth(), Locale.LongFormat)
            + " " + root.today.getFullYear()
          color: root.mutedColor
          font.family: root.uiFont
          font.pixelSize: Math.round(11 * root.s)
          font.weight: Font.Medium
          horizontalAlignment: Text.AlignHCenter
        }

        Rectangle {
          visible: !root.viewingCurrentMonth
          anchors.horizontalCenter: parent.horizontalCenter
          width: jumpLabel.implicitWidth + Math.round(14 * root.s)
          height: Math.round(18 * root.s)
          radius: Math.round(9 * root.s)
          color: root.pillBgColor
          border.width: 1
          border.color: root.pillBorderColor

          Text {
            id: jumpLabel
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: "Today"
            color: root.inkColor
            font.family: root.uiFont
            font.pixelSize: Math.round(10 * root.s)
            font.weight: Font.Bold
          }

          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.jumpToday()
          }
        }
      }
    }

    // Subtle vertical divider in extended mode
    Rectangle {
      visible: root.calendarStyle === "extended"
      width: 1
      height: parent.height - Math.round(8 * root.s)
      anchors.verticalCenter: parent.verticalCenter
      color: root.dividerColor
    }

    // Right (or full) Month Grid pane
    Column {
      id: monthGridPane
      width: root.calendarStyle === "extended"
        ? (parent.width - extendedTodayPane.width - Math.round(24 * root.s) - 1)
        : parent.width
      height: parent.height
      spacing: Math.round(5 * root.s)

      readonly property int cellWidth: Math.floor(width / 7)
      readonly property int gridWidth: cellWidth * 7

      // Month header row with hover navigation.
      Item {
        width: monthGridPane.gridWidth
        height: Math.round(18 * root.s)
        anchors.horizontalCenter: parent.horizontalCenter

        Text {
          anchors.left: parent.left
          anchors.leftMargin: Math.round(2 * root.s)
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: root.activeLocale.standaloneMonthName(root.viewMonth, Locale.LongFormat).toUpperCase()
            + (root.viewingCurrentMonth ? "" : (" " + root.viewYear))
          color: root.inkColor
          font.family: root.uiFont
          font.pixelSize: Math.round(11 * root.s)
          font.weight: Font.Bold
          font.letterSpacing: 0.6 * root.s

          MouseArea {
            anchors.fill: parent
            enabled: !root.viewingCurrentMonth
            cursorShape: root.viewingCurrentMonth ? Qt.ArrowCursor : Qt.PointingHandCursor
            onClicked: root.jumpToday()
          }
        }

        Row {
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          spacing: Math.round(2 * root.s)
          opacity: root.hovered && !root.dragging && !root.resizing ? 1.0 : 0.0
          visible: opacity > 0.01

          Behavior on opacity { NumberAnimation { duration: 140 } }

          Rectangle {
            width: Math.round(18 * root.s)
            height: Math.round(18 * root.s)
            radius: Math.round(9 * root.s)
            color: prevArea.containsMouse ? root.hoverBgColor : "transparent"
            Text {
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: "‹"
              color: root.inkColor
              font.pixelSize: Math.round(13 * root.s)
              font.weight: Font.DemiBold
            }
            MouseArea {
              id: prevArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.stepMonth(-1)
            }
          }

          Rectangle {
            width: Math.round(18 * root.s)
            height: Math.round(18 * root.s)
            radius: Math.round(9 * root.s)
            color: nextArea.containsMouse ? root.hoverBgColor : "transparent"
            Text {
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: "›"
              color: root.inkColor
              font.pixelSize: Math.round(13 * root.s)
              font.weight: Font.DemiBold
            }
            MouseArea {
              id: nextArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.stepMonth(1)
            }
          }
        }
      }

      // Weekday initials row.
      Row {
        width: monthGridPane.gridWidth
        height: Math.round(14 * root.s)
        anchors.horizontalCenter: parent.horizontalCenter

        Repeater {
          model: root.weekdayLabels
          delegate: Item {
            required property string modelData
            width: monthGridPane.cellWidth
            height: Math.round(14 * root.s)

            Text {
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: modelData
              color: Qt.rgba(root.inkColor.r, root.inkColor.g, root.inkColor.b, 0.72)
              font.family: root.uiFont
              font.pixelSize: Math.round(10 * root.s)
              font.weight: Font.DemiBold
            }
          }
        }
      }

      // 6x7 day grid.
      Grid {
        width: monthGridPane.gridWidth
        height: parent.height - Math.round(42 * root.s)
        anchors.horizontalCenter: parent.horizontalCenter
        columns: 7
        rows: 6

        Repeater {
          model: root.dayCells
          delegate: Item {
            required property var modelData
            width: monthGridPane.cellWidth
            height: Math.floor(parent.height / 6)

            Rectangle {
              anchors.centerIn: parent
              width: Math.round(19 * root.s)
              height: Math.round(19 * root.s)
              radius: Math.round(9.5 * root.s)
              color: modelData.isToday
                ? (root.useBrandColors ? root.brandAccentColor : root.todayBgColor)
                : "transparent"

              Text {
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: String(modelData.day)
                color: modelData.isToday
                  ? (root.useBrandColors ? "#FFFFFF" : root.todayFgColor)
                  : (modelData.inMonth ? Qt.rgba(root.inkColor.r, root.inkColor.g, root.inkColor.b, 0.94) : root.subtleColor)
                font.family: root.uiFont
                font.pixelSize: Math.round(11 * root.s)
                font.weight: modelData.isToday ? Font.Bold : Font.Medium
                font.features: ({ "tnum": 1 })
              }
            }
          }
        }
      }
    }
  }

  // Subtle hover pill to cycle / extend calendar style ("Today" | "Month" | "Extended").
  Rectangle {
    id: stylePill
    anchors.top: parent.top
    anchors.right: parent.right
    anchors.topMargin: 10
    anchors.rightMargin: 10
    visible: root.calendarStyle === "today" ? (opacity > 0.01) : false
    width: styleLabel.implicitWidth + 14
    height: 20
    radius: 10
    color: root.pillBgColor
    border.width: 1
    border.color: root.pillBorderColor
    opacity: (root.hovered || pillArea.containsMouse) && !root.dragging && !root.resizing ? 1.0 : 0.0

    Behavior on opacity { NumberAnimation { duration: 140 } }

    Text {
      id: styleLabel
      anchors.centerIn: parent
      textFormat: Text.PlainText
      text: root.calendarStyle === "today" ? "Today" : (root.calendarStyle === "month" ? "Month" : "Extended")
      color: root.inkColor
      font.family: root.uiFont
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

  // Bottom-left style/extend pill when month navigation occupies top-right.
  Rectangle {
    id: bottomStylePill
    anchors.bottom: parent.bottom
    anchors.left: parent.left
    anchors.bottomMargin: 10
    anchors.leftMargin: 10
    visible: root.calendarStyle !== "today" && opacity > 0.01
    width: bottomStyleLabel.implicitWidth + 14
    height: 20
    radius: 10
    color: root.pillBgColor
    border.width: 1
    border.color: root.pillBorderColor
    opacity: (root.hovered || bottomPillArea.containsMouse) && !root.dragging && !root.resizing ? 1.0 : 0.0

    Behavior on opacity { NumberAnimation { duration: 140 } }

    Text {
      id: bottomStyleLabel
      anchors.centerIn: parent
      textFormat: Text.PlainText
      text: root.calendarStyle === "month" ? "Month" : "Extended"
      color: root.inkColor
      font.family: root.uiFont
      font.pixelSize: 10
      font.weight: Font.DemiBold
    }

    MouseArea {
      id: bottomPillArea
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: root.styleCycleRequested()
    }
  }
}
