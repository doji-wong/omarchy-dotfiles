import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

Item {
    id: wxView

    required property var root
    required property var drawer

    readonly property var w: drawer.weatherWidget
    readonly property bool ready: !!(w && w.weatherLoaded)
    readonly property bool unavailable: !!(w && w.weatherUnavailable && !w.weatherLoaded)
    readonly property var rawCTheme: w
        ? w.conditionTheme(w.weatherCode, w.weatherIsNight)
        : ({ bg: "#5BC0FF", fg: "#09090B", sub: "#0B2942", accent: "#E9B8FF" })
    readonly property var cTheme: drawer.monoDark
        ? ({ bg: "#FFFFFF", fg: "#09090B", sub: "#3F3F46", accent: "#FFFFFF" })
        : rawCTheme
    readonly property color cityHighlight: drawer.monoDark
        ? "#FFFFFF"
        : ((cTheme.bg === "#1E2238" || cTheme.bg === "#2B59FF")
            ? "#E9B8FF"
            : cTheme.accent)

    readonly property string tempText: ready ? (w.tNum(w.weatherTemp) + "°") : "--"
    readonly property string feelsText: (ready && w.weatherFeels !== "") ? (w.tNum(w.weatherFeels) + w.tUnit()) : "—"
    readonly property string cityText: (w && w.weatherPlace) ? w.weatherPlace : "Local Weather"
    readonly property string descText: (w && w.weatherDesc) ? w.weatherDesc : (ready ? "Clear" : (unavailable ? "Offline" : "Loading"))
    readonly property string moodText: (w && w.weatherTemp !== "") ? w.feelAdjective(w.weatherTemp) : ""
    readonly property string minText: (w && w.weatherMinC !== "") ? (w.tNum(w.weatherMinC) + "°") : "--"
    readonly property string maxText: (w && w.weatherMaxC !== "") ? (w.tNum(w.weatherMaxC) + "°") : "--"
    readonly property string sunLabel: (w && w.weatherIsNight && w.weatherSunrise !== "") ? "Sunrise" : "Sunset"
    readonly property string sunTime: {
        if (!w) return "--:--"
        var raw = (w.weatherIsNight && w.weatherSunrise !== "") ? w.weatherSunrise : w.weatherSunset
        return raw !== "" ? w.formatSunClock(raw) : "--:--"
    }
    readonly property string windText: (w && w.weatherWind !== "") ? w.wStr(w.weatherWind) : "--"
    readonly property string humidityText: (w && w.weatherHumidity !== "") ? (w.weatherHumidity + "%") : "--"
    readonly property var forecastDays: (w && Array.isArray(w.weatherForecast)) ? w.weatherForecast : []

    readonly property string editorialRich: {
        if (!ready) {
            const msg = unavailable ? "Weather service unavailable right now." : "Fetching live local conditions…"
            return "<span style='color:" + drawer.muted + ";'>" + msg + "</span>"
        }
        var tEsc = w.escHtml(tempText)
        var cEsc = w.escHtml(cityText)
        var dEsc = w.escHtml(descText.toLowerCase())
        var mEsc = moodText !== "" ? (" and " + w.escHtml(moodText)) : ""
        return "<span style='color:" + drawer.muted + ";'>It's </span>"
            + "<b style='color:" + drawer.ink + ";'>" + tEsc + "</b>"
            + "<span style='color:" + drawer.muted + ";'> now<br>in </span>"
            + "<b style='color:" + cityHighlight + ";'>" + cEsc + ".</b><br>"
            + "<span style='color:" + drawer.muted + ";'>Will be </span>"
            + "<b style='color:" + drawer.ink + ";'>" + dEsc + mEsc + ".</b>"
    }

    function dayLabel(dateStr, index) {
        if (index === 0) return "Today"
        if (index === 1) return "Tomorrow"
        var d = new Date(dateStr + "T00:00:00")
        if (isNaN(d.getTime())) return dateStr
        return ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"][d.getDay()]
    }

    Component.onCompleted: {
        if (w && !w.weatherLoaded) w.refresh(false)
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 10

        // ── TOP ROW: Color Block + Editorial Narrative Card + 2x2 Swiss Telemetry Grid ──
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: false
            Layout.preferredHeight: 166
            Layout.minimumHeight: 166
            Layout.maximumHeight: 166
            spacing: 10

            // 1. Vibrant Condition Block (Swiss / WatchOS Style)
            Rectangle {
                Layout.fillWidth: false
                Layout.preferredWidth: 204
                Layout.minimumWidth: 204
                Layout.maximumWidth: 204
                Layout.fillHeight: true
                radius: 16
                color: wxView.ready ? wxView.cTheme.bg : drawer.cardBg
                border.width: wxView.ready ? 0 : 1
                border.color: drawer.cardBorder

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 2

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            textFormat: Text.PlainText
                            text: wxView.w ? wxView.w.weatherIcon : "·"
                            color: wxView.ready ? wxView.cTheme.fg : drawer.muted
                            font.family: root.mono
                            font.pixelSize: 20
                        }

                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: wxView.descText
                            color: wxView.ready ? wxView.cTheme.sub : drawer.muted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                    }

                    Item { Layout.fillHeight: true; Layout.preferredWidth: 1 }

                    RowLayout {
                        spacing: 4

                        Text {
                            textFormat: Text.PlainText
                            text: wxView.tempText
                            color: wxView.ready ? wxView.cTheme.fg : drawer.ink
                            font.family: "Adwaita Sans"
                            font.pixelSize: 48
                            font.weight: Font.Bold
                        }

                        Text {
                            visible: wxView.ready
                            Layout.alignment: Qt.AlignTop
                            Layout.topMargin: 10
                            textFormat: Text.PlainText
                            text: root.weatherImperial ? "F" : "C"
                            color: wxView.ready ? wxView.cTheme.sub : drawer.muted
                            font.family: root.mono
                            font.pixelSize: 15
                            font.weight: Font.Bold
                        }
                    }

                    Item { Layout.fillHeight: true; Layout.preferredWidth: 1 }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: wxView.cityText
                            color: wxView.ready ? wxView.cTheme.fg : drawer.ink
                            font.family: "Adwaita Sans"
                            font.pixelSize: 14
                            font.weight: Font.Bold
                            elide: Text.ElideRight
                        }

                        Text {
                            visible: wxView.ready
                            textFormat: Text.PlainText
                            text: "Feels " + wxView.feelsText
                            color: wxView.ready ? wxView.cTheme.sub : drawer.muted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                        }
                    }
                }
            }

            // 2. Editorial Natural-Language Card + Controls
            Rectangle {
                Layout.fillWidth: true
                Layout.minimumWidth: 200
                Layout.fillHeight: true
                radius: 16
                color: drawer.cardBg
                border.width: 1
                border.color: drawer.cardBorder
                clip: true

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 13
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: "TODAY'S OUTLOOK"
                            color: drawer.subMuted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 9
                            font.weight: Font.DemiBold
                        }

                        Rectangle {
                            Layout.preferredWidth: Math.round(unitTxt.implicitWidth) + 12
                            Layout.preferredHeight: 20
                            radius: 10
                            color: unitM.containsMouse ? drawer.pillHover : drawer.pillBg
                            border.width: 1
                            border.color: drawer.pillRim

                            Text {
                                id: unitTxt
                                anchors.centerIn: parent
                                textFormat: Text.PlainText
                                text: root.weatherImperial ? "°F" : "°C"
                                color: drawer.ink
                                font.family: root.mono
                                font.pixelSize: 10
                                font.weight: Font.Bold
                            }
                            MouseArea {
                                id: unitM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: root.weatherImperial = !root.weatherImperial
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 22
                            Layout.preferredHeight: 20
                            radius: 10
                            color: refM.containsMouse ? drawer.pillHover : drawer.pillBg
                            border.width: 1
                            border.color: drawer.pillRim

                            Text {
                                anchors.centerIn: parent
                                textFormat: Text.PlainText
                                text: "↻"
                                color: drawer.ink
                                font.family: root.mono
                                font.pixelSize: 11
                            }
                            MouseArea {
                                id: refM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: if (wxView.w) wxView.w.refresh(true)
                            }
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        textFormat: Text.RichText
                        text: wxView.editorialRich
                        font.family: "Adwaita Sans"
                        font.pixelSize: 15
                        lineHeight: 1.15
                        wrapMode: Text.WordWrap
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideRight
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Rectangle {
                            Layout.preferredWidth: Math.round(hlTxt.implicitWidth) + 14
                            Layout.preferredHeight: 20
                            radius: 10
                            color: drawer.badgeBg
                            border.width: 1
                            border.color: drawer.cardBorder
                            Text {
                                id: hlTxt
                                anchors.centerIn: parent
                                textFormat: Text.PlainText
                                text: "L " + wxView.minText + " · H " + wxView.maxText
                                color: drawer.ink
                                font.family: root.mono
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                            }
                        }

                        Rectangle {
                            visible: wxView.ready
                            Layout.preferredWidth: Math.round(rnTxt.implicitWidth) + 14
                            Layout.preferredHeight: 20
                            radius: 10
                            color: drawer.badgeBg
                            border.width: 1
                            border.color: drawer.cardBorder
                            Text {
                                id: rnTxt
                                anchors.centerIn: parent
                                textFormat: Text.PlainText
                                text: "Rain " + (wxView.w ? wxView.w.weatherRainChance : 0) + "%"
                                color: drawer.tone("#60A5FA")
                                font.family: "Adwaita Sans"
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                            }
                        }
                    }
                }
            }

            // 3. Right 2x2 Modular Telemetry Cluster (Image 2 Style)
            GridLayout {
                Layout.fillWidth: false
                Layout.preferredWidth: 174
                Layout.minimumWidth: 174
                Layout.maximumWidth: 174
                Layout.fillHeight: true
                columns: 2
                rows: 2
                columnSpacing: 8
                rowSpacing: 8

                // Tile 1: Orange Date Block
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 13
                    color: drawer.tone("#FF9F1C")

                    Column {
                        anchors.centerIn: parent
                        spacing: 0

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            textFormat: Text.PlainText
                            text: Qt.formatDate(new Date(), "ddd")
                            color: "#09090B"
                            font.family: "Adwaita Sans"
                            font.pixelSize: 11
                            font.weight: Font.Bold
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            textFormat: Text.PlainText
                            text: Qt.formatDate(new Date(), "d")
                            color: "#09090B"
                            font.family: "Adwaita Sans"
                            font.pixelSize: 22
                            font.weight: Font.Bold
                        }
                    }
                }

                // Tile 2: Sunset / Sunrise Tile
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 13
                    color: drawer.cardBg
                    border.width: 1
                    border.color: drawer.cardBorder

                    Column {
                        anchors.centerIn: parent
                        spacing: 3

                        IconText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "wb_twilight"
                            color: drawer.tone("#FF9F1C")
                            font.pixelSize: 16
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            textFormat: Text.PlainText
                            text: wxView.sunTime
                            color: drawer.ink
                            font.family: root.mono
                            font.pixelSize: 11
                            font.weight: Font.Bold
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            textFormat: Text.PlainText
                            text: wxView.sunLabel
                            color: drawer.subMuted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 9
                            font.weight: Font.Medium
                        }
                    }
                }

                // Tile 3: Wind Compass Tile
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 13
                    color: drawer.cardBg
                    border.width: 1
                    border.color: drawer.cardBorder

                    Column {
                        anchors.centerIn: parent
                        spacing: 4

                        Canvas {
                            id: windDial
                            width: 26
                            height: 26
                            anchors.horizontalCenter: parent.horizontalCenter
                            antialiasing: true
                            readonly property real deg: wxView.w ? wxView.w.weatherWindDeg : 0
                            onDegChanged: requestPaint()
                            Component.onCompleted: requestPaint()
                            onPaint: {
                                var ctx = getContext("2d")
                                ctx.reset()
                                var cx = width / 2
                                var cy = height / 2
                                ctx.strokeStyle = drawer.monoDark ? "rgba(255, 255, 255, 0.30)" : "rgba(96, 165, 250, 0.35)"
                                ctx.lineWidth = 1.4
                                ctx.beginPath()
                                ctx.arc(cx, cy, 11, 0, Math.PI * 2)
                                ctx.stroke()

                                ctx.save()
                                ctx.translate(cx, cy)
                                ctx.rotate((windDial.deg * Math.PI) / 180)
                                ctx.fillStyle = drawer.monoDark ? "#FFFFFF" : "#5BC0FF"
                                ctx.beginPath()
                                ctx.moveTo(0, -8)
                                ctx.lineTo(5, 6)
                                ctx.lineTo(0, 3)
                                ctx.lineTo(-5, 6)
                                ctx.closePath()
                                ctx.fill()
                                ctx.restore()
                            }
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            textFormat: Text.PlainText
                            text: wxView.windText
                            color: drawer.ink
                            font.family: root.mono
                            font.pixelSize: 10
                            font.weight: Font.Bold
                        }
                    }
                }

                // Tile 4: Humidity Tile
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 13
                    color: drawer.cardBg
                    border.width: 1
                    border.color: drawer.cardBorder

                    Column {
                        anchors.centerIn: parent
                        spacing: 3

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            textFormat: Text.PlainText
                            text: wxView.humidityText
                            color: drawer.tone("#5BC0FF")
                            font.family: "Adwaita Sans"
                            font.pixelSize: 18
                            font.weight: Font.Bold
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            textFormat: Text.PlainText
                            text: "Humidity"
                            color: drawer.subMuted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 9
                            font.weight: Font.Medium
                        }
                    }
                }
            }
        }

        // ── BOTTOM ROW: 3-Day Modular Forecast Bento Cards ──
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10

            Repeater {
                model: wxView.forecastDays
                delegate: Rectangle {
                    id: fcCard
                    required property var modelData
                    required property int index
                    readonly property var dayTheme: wxView.w
                        ? wxView.w.conditionTheme(modelData.code, false)
                        : ({ accent: "#5BC0FF" })

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 14
                    color: drawer.cardBg
                    border.width: 1
                    border.color: index === 0
                        ? (drawer.monoDark ? Qt.rgba(1, 1, 1, 0.32) : Qt.rgba(0.376, 0.647, 0.980, 0.36))
                        : drawer.cardBorder

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Rectangle {
                                Layout.preferredWidth: Math.round(fcDayTxt.implicitWidth) + 14
                                Layout.preferredHeight: 20
                                radius: 10
                                color: fcCard.index === 0 ? drawer.tone("#FF9F1C") : drawer.badgeBg

                                Text {
                                    id: fcDayTxt
                                    anchors.centerIn: parent
                                    textFormat: Text.PlainText
                                    text: wxView.dayLabel(fcCard.modelData.date || "", fcCard.index)
                                    color: fcCard.index === 0 ? "#09090B" : drawer.ink
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 10
                                    font.weight: Font.Bold
                                }
                            }

                            Item { Layout.fillWidth: true; Layout.preferredHeight: 1 }

                            Text {
                                textFormat: Text.PlainText
                                text: (fcCard.modelData.rain !== undefined ? fcCard.modelData.rain + "% rain" : "")
                                color: drawer.muted
                                font.family: "Adwaita Sans"
                                font.pixelSize: 10
                                font.weight: Font.Medium
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 10

                            Text {
                                textFormat: Text.PlainText
                                text: wxView.w ? wxView.w.glyphForCode(fcCard.modelData.code, false) : "·"
                                color: fcCard.dayTheme.accent
                                font.family: root.mono
                                font.pixelSize: 24
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1

                                Text {
                                    Layout.fillWidth: true
                                    textFormat: Text.PlainText
                                    text: wxView.w
                                        ? (wxView.w.tNum(fcCard.modelData.minC) + "° / " + wxView.w.tNum(fcCard.modelData.maxC) + wxView.w.tUnit())
                                        : "--"
                                    color: drawer.ink
                                    font.family: root.mono
                                    font.pixelSize: 13
                                    font.weight: Font.Bold
                                }

                                Text {
                                    Layout.fillWidth: true
                                    textFormat: Text.PlainText
                                    text: fcCard.modelData.desc || ""
                                    color: drawer.muted
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 10
                                    elide: Text.ElideRight
                                }
                            }
                        }
                    }
                }
            }

            Rectangle {
                visible: wxView.forecastDays.length === 0
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 14
                color: drawer.cardBg
                border.width: 1
                border.color: drawer.cardBorder

                Text {
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: wxView.unavailable ? "3-day forecast unavailable offline" : "Loading 3-day forecast…"
                    color: drawer.muted
                    font.family: "Adwaita Sans"
                    font.pixelSize: 12
                }
            }
        }
    }
}
