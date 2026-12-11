import QtQuick

// Minimalist side-profile jetliner vector silhouette inspired by the reference boarding pass.
Canvas {
    id: aircraftCanvas

    property color bodyColor: "#9CA3AF"
    property color wingColor: "#6B7280"
    property color windowColor: "#FFFFFF"

    onBodyColorChanged: requestPaint()
    onWingColorChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    Component.onCompleted: requestPaint()

    antialiasing: true
    onPaint: {
        var ctx = getContext("2d")
        ctx.reset()
        var w = width
        var h = height
        if (w <= 4 || h <= 4) return

        // Tail fin
        ctx.fillStyle = wingColor
        ctx.beginPath()
        ctx.moveTo(w * 0.08, h * 0.56)
        ctx.lineTo(w * 0.02, h * 0.14)
        ctx.lineTo(w * 0.13, h * 0.14)
        ctx.lineTo(w * 0.24, h * 0.52)
        ctx.closePath()
        ctx.fill()

        // Fuselage
        ctx.fillStyle = bodyColor
        ctx.beginPath()
        ctx.moveTo(w * 0.06, h * 0.60)
        ctx.quadraticCurveTo(w * 0.12, h * 0.46, w * 0.26, h * 0.46)
        ctx.lineTo(w * 0.84, h * 0.46)
        ctx.quadraticCurveTo(w * 0.96, h * 0.47, w * 0.99, h * 0.60)
        ctx.quadraticCurveTo(w * 0.96, h * 0.70, w * 0.82, h * 0.70)
        ctx.lineTo(w * 0.22, h * 0.68)
        ctx.quadraticCurveTo(w * 0.10, h * 0.67, w * 0.06, h * 0.60)
        ctx.closePath()
        ctx.fill()

        // Cockpit windshield accent
        ctx.fillStyle = windowColor
        ctx.globalAlpha = 0.55
        ctx.beginPath()
        ctx.moveTo(w * 0.86, h * 0.51)
        ctx.lineTo(w * 0.94, h * 0.54)
        ctx.lineTo(w * 0.93, h * 0.57)
        ctx.lineTo(w * 0.86, h * 0.56)
        ctx.closePath()
        ctx.fill()

        // Main swept wing & under-wing engine nacelle
        ctx.globalAlpha = 0.92
        ctx.fillStyle = wingColor
        ctx.beginPath()
        ctx.moveTo(w * 0.40, h * 0.62)
        ctx.lineTo(w * 0.60, h * 0.62)
        ctx.lineTo(w * 0.46, h * 0.86)
        ctx.lineTo(w * 0.34, h * 0.86)
        ctx.closePath()
        ctx.fill()

        ctx.beginPath()
        ctx.roundedRect(w * 0.48, h * 0.68, w * 0.13, h * 0.13, 3, 3)
        ctx.fill()
        ctx.globalAlpha = 1.0
    }
}
