import QtQuick

Item {
    id: dial

    property date now: new Date()
    property bool active: true
    property bool manageTimer: false
    property bool showSecondHand: true
    property string dialStyle: "nothing" // "nothing" | "ticks"
    property color faceColor: Qt.rgba(1, 1, 1, 0.06)
    property color tickColor: "#FFFFFF"
    property color handColor: "#FFFFFF"
    property color minuteHandColor: Qt.rgba(1, 1, 1, 0.52)
    property color secondColor: "#EF4444"
    property color centerStroke: "#0B0B0D"

    implicitWidth: 96
    implicitHeight: 96

    onNowChanged: canvas.requestPaint()
    onShowSecondHandChanged: canvas.requestPaint()
    onDialStyleChanged: canvas.requestPaint()
    onFaceColorChanged: canvas.requestPaint()
    onTickColorChanged: canvas.requestPaint()
    onHandColorChanged: canvas.requestPaint()
    onMinuteHandColorChanged: canvas.requestPaint()
    onSecondColorChanged: canvas.requestPaint()

    Timer {
        interval: 1000
        running: dial.manageTimer && dial.active
        repeat: true
        triggeredOnStart: true
        onTriggered: dial.now = new Date()
    }

    Canvas {
        id: canvas
        anchors.fill: parent
        antialiasing: true
        Component.onCompleted: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()

        onPaint: {
            var ctx = getContext("2d")
            ctx.reset()
            var side = Math.min(width, height)
            if (side <= 4) return

            var scale = side / 100.0
            var ox = (width - side) * 0.5
            var oy = (height - side) * 0.5

            ctx.save()
            ctx.translate(ox, oy)
            ctx.scale(scale, scale)

            var d = dial.now || new Date()
            var h = d.getHours()
            var m = d.getMinutes()
            var s = d.getSeconds()
            var daySec = h * 3600 + m * 60 + s

            function drawHand(deg, yStart, yEnd, lw, strokeCol) {
                ctx.save()
                ctx.translate(50, 50)
                ctx.rotate(deg * Math.PI / 180.0)
                ctx.beginPath()
                ctx.moveTo(0, yStart - 50)
                ctx.lineTo(0, yEnd - 50)
                ctx.lineWidth = lw
                ctx.lineCap = "round"
                ctx.strokeStyle = strokeCol
                ctx.stroke()
                ctx.restore()
            }

            if (dial.dialStyle === "nothing") {
                // Subtle borderless dark/tinted disc (Nothing OS analog style)
                ctx.beginPath()
                ctx.arc(50, 50, 48, 0, Math.PI * 2, false)
                ctx.fillStyle = dial.faceColor
                ctx.fill()

                // Sleek minute hand (drawn behind bold hour pill)
                drawHand(daySec / 10.0, 50, 14, 4.0, dial.minuteHandColor)
                // Bold thick white pill hour hand
                drawHand(daySec / 120.0, 50, 25, 11.5, dial.handColor)

                // Orbiting red second dot near outer edge
                if (dial.showSecondHand) {
                    var sAng = ((daySec * 6.0) - 90) * Math.PI / 180.0
                    var sx = 50 + 40.5 * Math.cos(sAng)
                    var sy = 50 + 40.5 * Math.sin(sAng)
                    ctx.beginPath()
                    ctx.arc(sx, sy, 3.3, 0, Math.PI * 2, false)
                    ctx.fillStyle = dial.secondColor
                    ctx.fill()
                }
            } else {
                // 60 dial tick dots (Bloom style)
                for (var k = 0; k < 60; k++) {
                    var ang = ((k * 6) - 90) * Math.PI / 180.0
                    var tx = 50 + 45 * Math.cos(ang)
                    var ty = 50 + 45 * Math.sin(ang)
                    var major = (k % 5) === 0
                    ctx.beginPath()
                    ctx.arc(tx, ty, major ? 1.85 : 0.85, 0, Math.PI * 2, false)
                    ctx.fillStyle = dial.tickColor
                    ctx.globalAlpha = major ? 0.95 : 0.35
                    ctx.fill()
                }
                ctx.globalAlpha = 1.0

                drawHand(daySec / 120.0, 50, 27, 3.4, dial.handColor)
                drawHand(daySec / 10.0, 50, 15, 2.2, dial.handColor)

                if (dial.showSecondHand) {
                    drawHand(daySec * 6.0, 58, 11, 1.2, dial.secondColor)
                }

                ctx.beginPath()
                ctx.arc(50, 50, 2.7, 0, Math.PI * 2, false)
                ctx.fillStyle = dial.showSecondHand ? dial.secondColor : dial.handColor
                ctx.fill()
                ctx.lineWidth = 1.0
                ctx.strokeStyle = dial.centerStroke
                ctx.stroke()
            }

            ctx.restore()
        }
    }
}
