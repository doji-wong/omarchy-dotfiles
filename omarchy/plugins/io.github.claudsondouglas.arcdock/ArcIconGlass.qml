// ArcIconGlass — translucent macOS-style Liquid Glass squircle tile for dock icons.
import QtQuick
import qs.Commons
import qs.Ui

Item {
  id: tile

  property real radius: 0
  property color fillColor: Util.alpha("#ffffff", 0.22)
  property color sheenColor: "#ffffff"
  property color shadeColor: "#16161a"

  // Subtle drop shadow lifting the glass tile off the dock surface.
  Rectangle {
    anchors.fill: parent
    anchors.topMargin: Math.max(1, Math.round(tile.height * 0.03))
    radius: tile.radius
    color: Util.alpha("#000000", 0.18)
    antialiasing: true
  }

  // Translucent glass body with 45-degree diagonal specular rim.
  BorderSurface {
    id: body
    anchors.fill: parent
    radius: tile.radius
    color: tile.fillColor
    antialiasing: true
    borderSpec: ({
      color: Util.alpha(tile.sheenColor, 0.42),
      widths: Border.flat(tile.sheenColor, 1).widths,
      gradient: {
        colors: [
          Util.alpha(tile.sheenColor, 0.42),
          Util.alpha(tile.sheenColor, 0.20),
          Util.alpha(tile.sheenColor, 0.07),
          Util.alpha(tile.sheenColor, 0.0),
          Util.alpha(tile.sheenColor, 0.18)
        ],
        angle: 45,
        enabled: true
      }
    })

    // Top-down glass face reflection inside the specular rim.
    ArcGlass {
      anchors.fill: parent
      anchors.margins: 1
      radius: Math.max(0, tile.radius - 1)
      tint: tile.sheenColor
      shade: tile.shadeColor
    }
  }
}
