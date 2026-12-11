import QtQuick

Item {
    id: dots

    property string value: "00:00"
    property real pitch: 4.4
    property real dotRadiusRatio: 0.40
    property color litColor: "#FFFFFF"
    property color ghostColor: Qt.rgba(1, 1, 1, 0.08)
    property bool showGhost: false

    readonly property var glyphs: ({
        "0": ["01110", "10001", "10011", "10101", "11001", "10001", "01110"],
        "1": ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
        "2": ["01110", "10001", "00001", "00010", "00100", "01000", "11111"],
        "3": ["01110", "10001", "00001", "00110", "00001", "10001", "01110"],
        "4": ["00010", "00110", "01010", "10010", "11111", "00010", "00010"],
        "5": ["11111", "10000", "11110", "00001", "00001", "10001", "01110"],
        "6": ["00110", "01000", "10000", "11110", "10001", "10001", "01110"],
        "7": ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
        "8": ["01110", "10001", "10001", "01110", "10001", "10001", "01110"],
        "9": ["01110", "10001", "10001", "01111", "00001", "00010", "01100"],
        ".": ["0", "0", "0", "0", "0", "0", "1"],
        ",": ["00", "00", "00", "00", "00", "01", "10"],
        ":": ["0", "0", "1", "0", "1", "0", "0"],
        "-": ["0000", "0000", "0000", "1111", "0000", "0000", "0000"],
        "+": ["00000", "00100", "00100", "11111", "00100", "00100", "00000"],
        "%": ["11001", "11010", "00010", "00100", "01000", "01011", "10011"],
        "°": ["010", "101", "010", "000", "000", "000", "000"],
        "A": ["01110", "10001", "10001", "11111", "10001", "10001", "10001"],
        "P": ["11110", "10001", "10001", "11110", "10000", "10000", "10000"],
        "M": ["10001", "11011", "10101", "10101", "10001", "10001", "10001"],
        " ": ["00", "00", "00", "00", "00", "00", "00"]
    })

    readonly property int gridCols: {
        var chars = String(value || "").split("")
        var x = 0
        for (var i = 0; i < chars.length; i++) {
            var g = glyphs[chars[i]] || glyphs[" "]
            x += g[0].length + 1
        }
        return Math.max(0, x - 1)
    }

    implicitWidth: Math.ceil(gridCols * pitch)
    implicitHeight: Math.ceil(7 * pitch)

    onValueChanged: canvas.requestPaint()
    onPitchChanged: canvas.requestPaint()
    onDotRadiusRatioChanged: canvas.requestPaint()
    onLitColorChanged: canvas.requestPaint()
    onGhostColorChanged: canvas.requestPaint()
    onShowGhostChanged: canvas.requestPaint()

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
            var p = dots.pitch
            if (p <= 0) return

            var chars = String(dots.value || "").split("")
            var x = 0
            var rLit = p * dots.dotRadiusRatio
            var rGhost = p * 0.22

            for (var ci = 0; ci < chars.length; ci++) {
                var g = dots.glyphs[chars[ci]] || dots.glyphs[" "]
                var w = g[0].length
                for (var ry = 0; ry < 7; ry++) {
                    var row = g[ry]
                    for (var rx = 0; rx < w; rx++) {
                        var on = row.charAt(rx) === "1"
                        if (!on && !dots.showGhost) continue
                        var cx = (x + rx) * p + p * 0.5
                        var cy = ry * p + p * 0.5
                        ctx.beginPath()
                        ctx.arc(cx, cy, on ? rLit : rGhost, 0, Math.PI * 2, false)
                        ctx.fillStyle = on ? dots.litColor : dots.ghostColor
                        ctx.fill()
                    }
                }
                x += w + 1
            }
        }
    }
}
