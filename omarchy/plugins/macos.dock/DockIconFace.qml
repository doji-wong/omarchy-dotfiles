import QtQuick

Item {
  id: root

  property url source
  property bool glass: false
  property bool darkGlass: false
  property color fallbackInk
  readonly property real cornerRadius: width * 0.25

  Rectangle {
    visible: root.glass
    anchors.fill: parent
    radius: root.cornerRadius
    gradient: Gradient {
      GradientStop { position: 0; color: root.darkGlass ? "#665e6c87" : "#ebffffff" }
      GradientStop { position: 1; color: root.darkGlass ? "#99232b3c" : "#c8dbe8f7" }
    }
  }

  Image {
    id: artwork
    anchors.fill: parent
    anchors.margins: root.glass ? Math.round(root.width * 0.11) : 0
    source: root.source
    sourceSize: Qt.size(root.width * 2, root.height * 2)
    fillMode: Image.PreserveAspectFit
  }

  Rectangle {
    visible: root.glass
    anchors.fill: parent
    radius: root.cornerRadius
    border.width: 1
    border.color: root.darkGlass ? "#70e3edff" : "#ecffffff"
    gradient: Gradient {
      GradientStop { position: 0; color: "#26ffffff" }
      GradientStop { position: 0.40; color: "#03ffffff" }
      GradientStop { position: 0.66; color: "#05ffffff" }
      GradientStop { position: 1; color: root.darkGlass ? "#38c6d9ff" : "#91ffffff" }
    }
  }

  Text {
    anchors.centerIn: parent
    visible: artwork.status !== Image.Ready
    textFormat: Text.PlainText
    text: "◆"
    color: root.fallbackInk
    font.pixelSize: root.width * 0.42
  }
}
