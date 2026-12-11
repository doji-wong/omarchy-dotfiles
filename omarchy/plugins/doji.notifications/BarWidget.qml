import QtQuick
import qs.Ui

BarWidget {
  id: root
  moduleName: "doji.notifications"

  readonly property var notificationService: bar?.shell?.firstPartyServiceFor("omarchy.notifications")
  readonly property bool doNotDisturb: notificationService ? notificationService.doNotDisturb : false

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.doNotDisturb ? "󰂛" : "󰂚"
    active: root.doNotDisturb
    tooltipText: root.doNotDisturb
      ? "Notifications silenced · Left click: history · Right click: allow"
      : "Notifications · Left click: history · Right click: silence"

    onPressed: function(buttonCode) {
      if (buttonCode === Qt.RightButton) {
        if (root.notificationService)
          root.notificationService.setDoNotDisturb(!root.doNotDisturb)
      } else if (buttonCode === Qt.LeftButton && root.bar) {
        root.bar.run("omarchy-shell notifications showHistory")
      }
    }
  }
}
