import QtQuick

// A soft face reflection inside a translucent bar capsule.
Rectangle {
    required property var theme
    anchors.fill: parent
    anchors.margins: 1
    radius: Math.max(0, parent.radius - 1)
    visible: theme.styleLiquidGlass
    gradient: Gradient {
        GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, theme.styleDarkMode ? 0.14 : 0.26) }
        GradientStop { position: 0.45; color: Qt.rgba(1, 1, 1, theme.styleDarkMode ? 0.02 : 0.04) }
        GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, theme.styleDarkMode ? 0.06 : 0.12) }
    }
}
