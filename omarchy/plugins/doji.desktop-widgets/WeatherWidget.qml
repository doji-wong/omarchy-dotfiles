import QtQuick

WidgetCard {
  id: root

  property string weatherStyle: "compact" // "compact" | "extended"
  property string unit: "c"               // "c" | "f"
  property bool useBrandColors: false
  readonly property color brandAccentColor: {
    var kind = iconKindFor(weatherCode, isDay)
    if (kind === "sun") return "#F59E0B"
    if (kind === "moon") return "#6366F1"
    if (kind === "partly_sun") return "#38BDF8"
    if (kind === "partly_moon") return "#818CF8"
    if (kind === "cloud" || kind === "fog") return "#64748B"
    if (kind === "rain") return "#3B82F6"
    if (kind === "snow") return "#7DD3FC"
    if (kind === "storm") return "#8B5CF6"
    return "#38BDF8"
  }
  showAmbientGlow: useBrandColors
  ambientGlowColor: brandAccentColor
  property color accentColor: "#FFD60A"
  property color mutedColor: Qt.rgba(1.0, 1.0, 1.0, 0.70)
  property color subtleColor: Qt.rgba(1.0, 1.0, 1.0, 0.34)
  property color dividerColor: Qt.rgba(1.0, 1.0, 1.0, 0.20)
  property color pillBgColor: Qt.rgba(1.0, 1.0, 1.0, 0.22)
  property color pillBorderColor: Qt.rgba(1.0, 1.0, 1.0, 0.38)

  property string city: "Chicago"
  property real tempC: 28
  property real feelsLikeC: 38
  property int weatherCode: 1
  property bool isDay: true
  property string conditionLabel: "sunny"
  property int nextHours: 4
  property real highC: 30
  property real lowC: 21
  property int humidity: 62
  property real windKmh: 14
  property var hourlyItems: [] // [{ label: "21:00", tempC: 27, code: 1, isDay: false, precip: 0 }]
  property bool hasData: false
  property bool loading: false
  property string errorText: ""

  signal refreshRequested()
  signal styleCycleRequested()

  baseWidth: weatherStyle === "extended" ? 344 : 180
  baseHeight: 180
  baseRadius: 24

  readonly property string uiFont: "Adwaita Sans"

  function formatTemp(c) {
    if (typeof c !== "number" || !isFinite(c)) return "--°"
    var val = root.unit === "f" ? (c * 9 / 5 + 32) : c
    return Math.round(val) + "°" + (root.unit === "f" ? "F" : "C")
  }

  function formatTempShort(c) {
    if (typeof c !== "number" || !isFinite(c)) return "--°"
    var val = root.unit === "f" ? (c * 9 / 5 + 32) : c
    return Math.round(val) + "°"
  }

  function formatWind(kmh) {
    if (typeof kmh !== "number" || !isFinite(kmh)) return "--"
    if (root.unit === "f") return Math.round(kmh * 0.621371) + " mph"
    return Math.round(kmh) + " km/h"
  }

  function iconKindFor(code, dayFlag) {
    if (code === 0) return dayFlag ? "sun" : "moon"
    if (code === 1 || code === 2) return dayFlag ? "partly_sun" : "partly_moon"
    if (code === 3) return "cloud"
    if (code === 45 || code === 48) return "fog"
    if ((code >= 51 && code <= 67) || (code >= 80 && code <= 82)) return "rain"
    if ((code >= 71 && code <= 77) || (code >= 85 && code <= 86)) return "snow"
    if (code >= 95) return "storm"
    return dayFlag ? "partly_sun" : "partly_moon"
  }

  function drawWeatherIcon(ctx, w, h, code, dayFlag, ink) {
    ctx.clearRect(0, 0, w, h)
    var kind = iconKindFor(code, dayFlag)
    var cx = w * 0.5
    var cy = h * 0.5
    var u = Math.min(w, h)

    function drawSun(sx, sy, r, rays) {
      ctx.fillStyle = "#F7C948"
      ctx.beginPath()
      ctx.arc(sx, sy, r, 0, Math.PI * 2)
      ctx.fill()
      if (rays) {
        ctx.strokeStyle = "#F7C948"
        ctx.lineWidth = Math.max(1.3, u * 0.08)
        ctx.lineCap = "round"
        for (var i = 0; i < 8; i++) {
          var a = (i * Math.PI) / 4
          ctx.beginPath()
          ctx.moveTo(sx + Math.cos(a) * (r * 1.35), sy + Math.sin(a) * (r * 1.35))
          ctx.lineTo(sx + Math.cos(a) * (r * 1.78), sy + Math.sin(a) * (r * 1.78))
          ctx.stroke()
        }
      }
    }

    function drawMoon(mx, my, r) {
      ctx.fillStyle = "#E5E7EB"
      ctx.beginPath()
      ctx.arc(mx, my, r, 0, Math.PI * 2)
      ctx.fill()
      ctx.globalCompositeOperation = "destination-out"
      ctx.beginPath()
      ctx.arc(mx + r * 0.42, my - r * 0.25, r * 0.85, 0, Math.PI * 2)
      ctx.fill()
      ctx.globalCompositeOperation = "source-over"
    }

    function drawCloud(x, y, scale, tint) {
      ctx.fillStyle = tint
      ctx.beginPath()
      ctx.arc(x - 0.22 * scale, y + 0.06 * scale, 0.19 * scale, 0, Math.PI * 2)
      ctx.arc(x + 0.01 * scale, y - 0.08 * scale, 0.25 * scale, 0, Math.PI * 2)
      ctx.arc(x + 0.24 * scale, y + 0.07 * scale, 0.18 * scale, 0, Math.PI * 2)
      ctx.fill()
      ctx.fillRect(x - 0.22 * scale, y + 0.06 * scale, 0.46 * scale, 0.19 * scale)
    }

    if (kind === "sun") {
      drawSun(cx, cy, u * 0.23, true)
    } else if (kind === "moon") {
      drawMoon(cx, cy, u * 0.28)
    } else if (kind === "partly_sun") {
      drawSun(cx + u * 0.14, cy - u * 0.12, u * 0.17, false)
      drawCloud(cx - u * 0.03, cy + u * 0.05, u * 0.86, "#F3F4F6")
    } else if (kind === "partly_moon") {
      drawMoon(cx + u * 0.15, cy - u * 0.12, u * 0.18)
      drawCloud(cx - u * 0.04, cy + u * 0.06, u * 0.84, "#E5E7EB")
    } else if (kind === "cloud") {
      drawCloud(cx, cy, u * 0.96, "#E5E7EB")
    } else if (kind === "fog") {
      drawCloud(cx, cy - u * 0.08, u * 0.82, "#D1D5DB")
      ctx.strokeStyle = "rgba(" + Math.round(ink.r * 255) + "," + Math.round(ink.g * 255) + "," + Math.round(ink.b * 255) + ",0.55)"
      ctx.lineWidth = Math.max(1.4, u * 0.07)
      ctx.lineCap = "round"
      for (var f = 0; f < 2; f++) {
        var fy = cy + u * (0.20 + f * 0.13)
        ctx.beginPath()
        ctx.moveTo(cx - u * 0.26, fy)
        ctx.lineTo(cx + u * 0.26, fy)
        ctx.stroke()
      }
    } else if (kind === "rain") {
      drawCloud(cx, cy - u * 0.10, u * 0.86, "#D1D5DB")
      ctx.strokeStyle = "#60A5FA"
      ctx.lineWidth = Math.max(1.5, u * 0.075)
      ctx.lineCap = "round"
      for (var rIdx = -1; rIdx <= 1; rIdx++) {
        var rx = cx + rIdx * u * 0.16
        ctx.beginPath()
        ctx.moveTo(rx, cy + u * 0.15)
        ctx.lineTo(rx - u * 0.06, cy + u * 0.31)
        ctx.stroke()
      }
    } else if (kind === "snow") {
      drawCloud(cx, cy - u * 0.10, u * 0.86, "#E5E7EB")
      ctx.fillStyle = "#BAE6FD"
      for (var sIdx = -1; sIdx <= 1; sIdx++) {
        ctx.beginPath()
        ctx.arc(cx + sIdx * u * 0.17, cy + u * (sIdx === 0 ? 0.26 : 0.21), u * 0.055, 0, Math.PI * 2)
        ctx.fill()
      }
    } else if (kind === "storm") {
      drawCloud(cx, cy - u * 0.12, u * 0.86, "#9CA3AF")
      ctx.fillStyle = "#FBBF24"
      ctx.beginPath()
      ctx.moveTo(cx + u * 0.02, cy + u * 0.06)
      ctx.lineTo(cx - u * 0.10, cy + u * 0.22)
      ctx.lineTo(cx - u * 0.01, cy + u * 0.22)
      ctx.lineTo(cx - u * 0.07, cy + u * 0.37)
      ctx.lineTo(cx + u * 0.11, cy + u * 0.18)
      ctx.lineTo(cx + u * 0.01, cy + u * 0.18)
      ctx.closePath()
      ctx.fill()
    }
  }

  onWeatherCodeChanged: mainIconCanvas.requestPaint()
  onIsDayChanged: mainIconCanvas.requestPaint()
  onInkColorChanged: mainIconCanvas.requestPaint()
  onSChanged: mainIconCanvas.requestPaint()

  Item {
    anchors.fill: parent
    anchors.margins: Math.round((root.weatherStyle === "extended" ? 16 : 18) * root.s)

    Row {
      anchors.fill: parent
      spacing: Math.round(14 * root.s)

      // Left / Compact conversational weather card
      Item {
        id: compactCol
        width: root.weatherStyle === "extended"
          ? Math.round(Math.min(168 * root.sFit, parent.width * 0.44))
          : parent.width
        height: parent.height

        readonly property int bodySize: Math.round((root.weatherStyle === "extended" ? 16 : 19) * root.s)
        readonly property int tempSize: Math.round((root.weatherStyle === "extended" ? 18 : 21) * root.s)
        readonly property int lineHeight: Math.round((root.weatherStyle === "extended" ? 21 : 25) * root.s)

        Column {
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.top: parent.top
          spacing: Math.round(1 * root.s)

          // Line 1: "28°C now"
          Row {
            width: parent.width
            spacing: Math.round(6 * root.s)

            Text {
              textFormat: Text.PlainText
              text: root.hasData ? root.formatTemp(root.tempC) : (root.loading ? "..." : "--°")
              color: root.inkColor
              font.family: root.uiFont
              font.pixelSize: compactCol.tempSize
              font.weight: Font.Bold
              height: compactCol.lineHeight
              verticalAlignment: Text.AlignVCenter
            }

            Text {
              textFormat: Text.PlainText
              text: "now"
              color: root.mutedColor
              font.family: root.uiFont
              font.pixelSize: compactCol.bodySize
              font.weight: Font.Medium
              height: compactCol.lineHeight
              verticalAlignment: Text.AlignVCenter
            }
          }

          // Line 2: "in Chicago"
          Row {
            width: parent.width
            spacing: Math.round(5 * root.s)

            Text {
              textFormat: Text.PlainText
              text: "in"
              color: root.mutedColor
              font.family: root.uiFont
              font.pixelSize: compactCol.bodySize
              font.weight: Font.Medium
              height: compactCol.lineHeight
              verticalAlignment: Text.AlignVCenter
            }

            Text {
              width: Math.max(20, parent.width - Math.round(24 * root.s))
              textFormat: Text.PlainText
              text: root.city !== "" ? root.city : "Locating..."
              elide: Text.ElideRight
              color: root.inkColor
              font.family: root.uiFont
              font.pixelSize: compactCol.bodySize
              font.weight: Font.Bold
              height: compactCol.lineHeight
              verticalAlignment: Text.AlignVCenter
            }
          }

          // Line 3: "feels 38°C"
          Row {
            width: parent.width
            spacing: Math.round(5 * root.s)

            Text {
              textFormat: Text.PlainText
              text: "feels"
              color: root.mutedColor
              font.family: root.uiFont
              font.pixelSize: compactCol.bodySize
              font.weight: Font.Medium
              height: compactCol.lineHeight
              verticalAlignment: Text.AlignVCenter
            }

            Text {
              textFormat: Text.PlainText
              text: root.hasData ? root.formatTemp(root.feelsLikeC) : "--°"
              color: root.inkColor
              font.family: root.uiFont
              font.pixelSize: compactCol.bodySize
              font.weight: Font.Bold
              height: compactCol.lineHeight
              verticalAlignment: Text.AlignVCenter
            }
          }
        }

        // Bottom conversational outlook: "[icon] sunny next / 4 hours"
        Column {
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.bottom: parent.bottom
          spacing: Math.round(1 * root.s)

          Row {
            width: parent.width
            spacing: Math.round(5 * root.s)

            Canvas {
              id: mainIconCanvas
              width: Math.round(20 * root.s)
              height: Math.round(20 * root.s)
              anchors.verticalCenter: parent.verticalCenter
              onPaint: root.drawWeatherIcon(getContext("2d"), width, height, root.weatherCode, root.isDay, root.inkColor)
              Component.onCompleted: requestPaint()
            }

            Text {
              textFormat: Text.PlainText
              text: root.errorText !== "" && !root.hasData ? "offline" : root.conditionLabel
              color: root.inkColor
              font.family: root.uiFont
              font.pixelSize: Math.round((root.weatherStyle === "extended" ? 15 : 18) * root.s)
              font.weight: Font.Bold
              height: Math.round(22 * root.s)
              verticalAlignment: Text.AlignVCenter
            }

            Text {
              visible: root.errorText === "" || root.hasData
              textFormat: Text.PlainText
              text: "next"
              color: root.mutedColor
              font.family: root.uiFont
              font.pixelSize: Math.round((root.weatherStyle === "extended" ? 15 : 18) * root.s)
              font.weight: Font.Medium
              height: Math.round(22 * root.s)
              verticalAlignment: Text.AlignVCenter
            }
          }

          Text {
            width: parent.width
            textFormat: Text.PlainText
            text: {
              if (root.errorText !== "" && !root.hasData) return root.errorText
              var h = Math.max(1, root.nextHours)
              return h === 1 ? "1 hour" : (h + " hours")
            }
            elide: Text.ElideRight
            color: root.mutedColor
            font.family: root.uiFont
            font.pixelSize: Math.round((root.weatherStyle === "extended" ? 15 : 18) * root.s)
            font.weight: Font.Medium
            height: Math.round(22 * root.s)
            verticalAlignment: Text.AlignVCenter
          }
        }
      }

      // Divider (extended mode)
      Rectangle {
        visible: root.weatherStyle === "extended"
        width: 1
        height: parent.height - Math.round(4 * root.s)
        anchors.verticalCenter: parent.verticalCenter
        color: root.dividerColor
      }

      // Right column (extended mode): Today's range, wind/humidity, and next 4 hours
      Item {
        visible: root.weatherStyle === "extended"
        width: Math.max(0, parent.width - compactCol.width - Math.round(29 * root.s))
        height: parent.height

        Column {
          anchors.fill: parent
          spacing: Math.round(10 * root.s)

          // Header: High / Low
          Row {
            width: parent.width
            spacing: Math.round(6 * root.s)

            Text {
              textFormat: Text.PlainText
              text: "TODAY"
              color: root.subtleColor
              font.family: root.uiFont
              font.pixelSize: Math.round(10 * root.s)
              font.weight: Font.Bold
              font.letterSpacing: 0.7
              anchors.verticalCenter: parent.verticalCenter
            }

            Item { width: Math.max(4, parent.width - Math.round(118 * root.s)); height: 1 }

            Text {
              textFormat: Text.PlainText
              text: root.hasData
                ? ("H " + root.formatTempShort(root.highC) + "  L " + root.formatTempShort(root.lowC))
                : "H --°  L --°"
              color: root.inkColor
              font.family: root.uiFont
              font.pixelSize: Math.round(11 * root.s)
              font.weight: Font.DemiBold
              anchors.verticalCenter: parent.verticalCenter
            }
          }

          // Humidity & Wind pills
          Row {
            width: parent.width
            spacing: Math.round(6 * root.s)

            Rectangle {
              width: Math.floor((parent.width - Math.round(6 * root.s)) / 2)
              height: Math.round(26 * root.s)
              radius: Math.round(8 * root.s)
              color: root.pillBgColor
              border.width: 1
              border.color: root.pillBorderColor

              Text {
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: root.hasData ? ("Hum " + root.humidity + "%") : "Hum --%"
                color: root.inkColor
                font.family: root.uiFont
                font.pixelSize: Math.round(10.5 * root.s)
                font.weight: Font.Medium
              }
            }

            Rectangle {
              width: Math.floor((parent.width - Math.round(6 * root.s)) / 2)
              height: Math.round(26 * root.s)
              radius: Math.round(8 * root.s)
              color: root.pillBgColor
              border.width: 1
              border.color: root.pillBorderColor

              Text {
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: root.hasData ? root.formatWind(root.windKmh) : "-- km/h"
                color: root.inkColor
                font.family: root.uiFont
                font.pixelSize: Math.round(10.5 * root.s)
                font.weight: Font.Medium
              }
            }
          }

          // Next 4 hours strip
          Row {
            width: parent.width
            height: Math.max(40, parent.height - Math.round(62 * root.s))
            spacing: Math.round(4 * root.s)

            Repeater {
              model: root.hourlyItems && root.hourlyItems.length > 0
                ? root.hourlyItems.slice(0, 4)
                : [
                    { label: "+1h", tempC: NaN, code: 1, isDay: true, precip: 0 },
                    { label: "+2h", tempC: NaN, code: 1, isDay: true, precip: 0 },
                    { label: "+3h", tempC: NaN, code: 1, isDay: true, precip: 0 },
                    { label: "+4h", tempC: NaN, code: 1, isDay: true, precip: 0 }
                  ]

              delegate: Column {
                required property var modelData
                width: Math.floor((parent.width - Math.round(12 * root.s)) / 4)
                height: parent.height
                spacing: Math.round(4 * root.s)

                Text {
                  anchors.horizontalCenter: parent.horizontalCenter
                  textFormat: Text.PlainText
                  text: String(modelData.label || "")
                  color: root.mutedColor
                  font.family: root.uiFont
                  font.pixelSize: Math.round(10 * root.s)
                  font.weight: Font.Medium
                }

                Canvas {
                  id: hourCanvas
                  anchors.horizontalCenter: parent.horizontalCenter
                  width: Math.round(20 * root.s)
                  height: Math.round(20 * root.s)
                  property int hCode: typeof modelData.code === "number" ? modelData.code : 1
                  property bool hDay: modelData.isDay !== false
                  onHCodeChanged: requestPaint()
                  onHDayChanged: requestPaint()
                  onPaint: root.drawWeatherIcon(getContext("2d"), width, height, hCode, hDay, root.inkColor)
                  Component.onCompleted: requestPaint()
                }

                Text {
                  anchors.horizontalCenter: parent.horizontalCenter
                  textFormat: Text.PlainText
                  text: root.hasData ? root.formatTempShort(modelData.tempC) : "--°"
                  color: root.inkColor
                  font.family: root.uiFont
                  font.pixelSize: Math.round(12 * root.s)
                  font.weight: Font.Bold
                }

                Text {
                  anchors.horizontalCenter: parent.horizontalCenter
                  visible: typeof modelData.precip === "number" && modelData.precip >= 15
                  textFormat: Text.PlainText
                  text: Math.round(modelData.precip) + "%"
                  color: root.useBrandColors ? "#60A5FA" : root.accentColor
                  font.family: root.uiFont
                  font.pixelSize: Math.round(9 * root.s)
                  font.weight: Font.Medium
                }
              }
            }
          }
        }
      }
    }
  }

  // Hover-only style switcher pill (matches ClockWidget).
  Rectangle {
    id: stylePill
    anchors.top: parent.top
    anchors.right: parent.right
    anchors.topMargin: Math.round(10 * root.s)
    anchors.rightMargin: Math.round(10 * root.s)
    width: styleLabel.implicitWidth + 14
    height: 20
    radius: 10
    color: pillArea.containsMouse ? root.pillBorderColor : root.pillBgColor
    border.width: 1
    border.color: root.pillBorderColor
    opacity: root.hovered && !root.dragging && !root.resizing ? 1.0 : 0.0
    visible: opacity > 0.01

    Behavior on opacity { NumberAnimation { duration: 140 } }

    Text {
      id: styleLabel
      anchors.centerIn: parent
      textFormat: Text.PlainText
      text: root.weatherStyle === "extended" ? "Extended" : "Compact"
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
}
