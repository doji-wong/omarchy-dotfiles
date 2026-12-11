import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Ui
import qs.Commons
import qs.Commons as Commons

Panel {
  id: root
  moduleName: "doji.akko"
  ipcTarget: "doji.akko"

  // -------------------------------------------------- Uniform Design Tokens
  readonly property string mainFont: Style.font.family
  readonly property color textColor: Commons.Color.popups.text || Commons.Color.foreground
  readonly property color textMuted: Commons.Color.muted || Qt.darker(textColor, 1.45)
  readonly property color accentColor: Commons.Color.accent

  property var kbdData: null
  readonly property bool connected: kbdData && kbdData.connected === true
  readonly property string connType: kbdData ? (kbdData.connection_type || "disconnected") : "disconnected"
  readonly property string connLabel: kbdData ? (kbdData.connection_label || "Disconnected") : "Disconnected"
  readonly property var battery: (kbdData && kbdData.battery !== null && kbdData.battery !== undefined) ? kbdData.battery : null
  readonly property string batteryIcon: kbdData ? (kbdData.battery_icon || "󰁹") : "󰁹"
  readonly property bool isCharging: kbdData ? (kbdData.is_charging === true) : false
  readonly property var interfaces: kbdData ? kbdData.interfaces : ({})
  readonly property var backlight: kbdData ? kbdData.backlight : null
  readonly property var sideLed: kbdData ? kbdData.side_led : null

  function refresh() {
    if (!queryProc.running) queryProc.running = true
  }

  function setRgb(mode, color, brightness, speed, rainbow) {
    if (actionProc.running) return
    var cmd = [Quickshell.env("HOME") + "/.local/bin/akko", "rgb"]
    if (mode !== undefined && mode !== null) { cmd.push("-m"); cmd.push(String(mode)) }
    if (color !== undefined && color !== null) { cmd.push("-c"); cmd.push(String(color)) }
    if (brightness !== undefined && brightness !== null) { cmd.push("-b"); cmd.push(String(brightness)) }
    if (speed !== undefined && speed !== null) { cmd.push("-s"); cmd.push(String(speed)) }
    if (rainbow) cmd.push("-r")
    actionProc.command = cmd
    actionProc.running = true
  }

  function setSide(mode, color, brightness, speed, rainbow) {
    if (actionProc.running) return
    var cmd = [Quickshell.env("HOME") + "/.local/bin/akko", "side"]
    if (mode !== undefined && mode !== null) { cmd.push("-m"); cmd.push(String(mode)) }
    if (color !== undefined && color !== null) { cmd.push("-c"); cmd.push(String(color)) }
    if (brightness !== undefined && brightness !== null) { cmd.push("-b"); cmd.push(String(brightness)) }
    if (speed !== undefined && speed !== null) { cmd.push("-s"); cmd.push(String(speed)) }
    if (rainbow) cmd.push("-r")
    actionProc.command = cmd
    actionProc.running = true
  }

  function connectBluetooth(mac) {
    if (btProc.running || !mac) return
    btProc.command = ["bluetoothctl", "connect", mac]
    btProc.running = true
  }

  function launchWeb() {
    if (root.bar && typeof root.bar.run === "function") {
      root.bar.run("xdg-open https://app.getsharkfin.com/")
    }
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Process {
    id: queryProc
    command: [Quickshell.env("HOME") + "/.local/bin/akko", "status", "--json"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: function() {
        try {
          var parsed = JSON.parse(text)
          if (parsed && typeof parsed === "object") {
            root.kbdData = parsed
          }
        } catch (e) {}
      }
    }
  }

  Process {
    id: actionProc
    onExited: function(exitCode) {
      root.refresh()
    }
  }

  Process {
    id: btProc
    onExited: function(exitCode) {
      root.refresh()
    }
  }

  Timer {
    interval: root.opened ? 4000 : 15000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: root.refresh()
  }

  onOpenedChanged: if (root.opened) root.refresh()

  // ------------------------------------------------------------- Bar Button
  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: {
      if (!root.connected) return "󰌐"
      var prefix = ""
      if (root.connType === "2.4g") prefix = "󰖩 "
      else if (root.connType === "bluetooth") prefix = "󰂯 "

      if (root.battery !== null) {
        return prefix + root.battery + "% " + (root.isCharging ? "󰂄" : root.batteryIcon)
      }
      return prefix + "󰌌"
    }
    slotSize: root.battery !== null ? Style.bar.statusSlot * 1.6 : Style.bar.iconSlot
    tooltipText: {
      if (!root.connected) return "Akko 5075B Plus (Disconnected)"
      var t = "Akko 5075B Plus • " + root.connLabel
      if (root.battery !== null) t += " (" + root.battery + "%" + (root.isCharging ? " Charging" : "") + ")"
      return t
    }
    onPressed: function(b) { root.toggle() }
  }

  // ----------------------------------------------------------- Popup Panel
  KeyboardPanel {
    id: panel
    anchorItem: button
    bar: root.bar
    owner: root
    open: root.opened
    contentWidth: panel.fittedContentWidth(Style.space(380))
    contentHeight: panel.fittedContentHeight(mainCol.implicitHeight)

    Column {
      id: mainCol
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      spacing: Style.space(12)

      // ---------- HERO / HEADER ----------
      Row {
        width: parent.width
        spacing: Style.space(12)

        Text {
          textFormat: Text.PlainText
          text: root.connType === "bluetooth" ? "󰂯" : (root.connType === "2.4g" ? "󰖩" : "󰌌")
          color: root.connected ? root.accentColor : root.textMuted
          font.family: root.mainFont
          font.pixelSize: Style.font.display
          anchors.verticalCenter: parent.verticalCenter
        }

        Column {
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(2)
          width: parent.width - (root.battery !== null || root.isCharging ? Style.space(140) : Style.space(50))

          Text {
            textFormat: Text.PlainText
            text: "Akko 5075B Plus"
            color: root.textColor
            font.family: root.mainFont
            font.pixelSize: Style.font.heading
            font.bold: true
          }

          Text {
            textFormat: Text.PlainText
            text: root.connected
              ? (root.connLabel + " • FW " + (root.kbdData && root.kbdData.firmware ? root.kbdData.firmware : "112.0"))
              : "Disconnected • Check connection"
            color: root.connected ? root.accentColor : root.textMuted
            font.family: root.mainFont
            font.pixelSize: Style.font.caption
          }
        }

        // Battery Hero Badge
        Column {
          anchors.verticalCenter: parent.verticalCenter
          visible: root.battery !== null || root.isCharging
          spacing: Style.space(1)

          Text {
            textFormat: Text.PlainText
            text: root.battery !== null ? (root.battery + "%") : "100%"
            color: root.textColor
            font.family: root.mainFont
            font.pixelSize: Style.font.title
            font.bold: true
            anchors.horizontalCenter: parent.horizontalCenter
          }
          Text {
            textFormat: Text.PlainText
            text: root.isCharging ? "󰂄 Charging" : root.batteryIcon
            color: root.isCharging ? root.accentColor : root.textMuted
            font.family: root.mainFont
            font.pixelSize: Style.font.caption
            anchors.horizontalCenter: parent.horizontalCenter
          }
        }
      }

      PanelSeparator {
        width: parent.width
      }

      // ---------- TRI-MODE CONNECTIVITY STATUS ----------
      PanelSectionHeader {
        text: "TRI-MODE CONNECTIVITY"
        fontFamily: root.mainFont
        fontSize: Style.font.caption
      }

      Row {
        width: parent.width
        spacing: Style.space(8)

        // 1. USB-C Wired
        BorderSurface {
          width: (parent.width - Style.space(16)) / 3
          implicitHeight: Style.space(54)
          borderSpec: Border.controlSpec("normal", root.textColor, root.accentColor)
          radius: Style.cornerRadius
          color: root.connType === "wired" ? Style.selectedFillFor(root.textColor, root.accentColor) : "transparent"

          Column {
            anchors.centerIn: parent
            spacing: Style.space(3)
            Row {
              anchors.horizontalCenter: parent.horizontalCenter
              spacing: Style.space(5)
              Text {
                textFormat: Text.PlainText
                text: "󰌢"
                color: root.connType === "wired" ? root.accentColor : root.textMuted
                font.family: root.mainFont
                font.pixelSize: Style.font.body
                font.bold: true
              }
              Text {
                textFormat: Text.PlainText
                text: "USB-C"
                color: root.textColor
                font.family: root.mainFont
                font.bold: true
                font.pixelSize: Style.font.caption
              }
            }
            Text {
              textFormat: Text.PlainText
              text: (root.interfaces && root.interfaces.wired && root.interfaces.wired.present) ? (root.connType === "wired" ? "Active" : "Plugged") : "Unplugged"
              color: root.connType === "wired" ? root.accentColor : root.textMuted
              font.family: root.mainFont
              font.pixelSize: Style.font.caption
              anchors.horizontalCenter: parent.horizontalCenter
            }
          }
        }

        // 2. 2.4GHz Wireless
        BorderSurface {
          width: (parent.width - Style.space(16)) / 3
          implicitHeight: Style.space(54)
          borderSpec: Border.controlSpec("normal", root.textColor, root.accentColor)
          radius: Style.cornerRadius
          color: root.connType === "2.4g" ? Style.selectedFillFor(root.textColor, root.accentColor) : "transparent"

          Column {
            anchors.centerIn: parent
            spacing: Style.space(3)
            Row {
              anchors.horizontalCenter: parent.horizontalCenter
              spacing: Style.space(5)
              Text {
                textFormat: Text.PlainText
                text: "󰖩"
                color: root.connType === "2.4g" ? root.accentColor : root.textMuted
                font.family: root.mainFont
                font.pixelSize: Style.font.body
                font.bold: true
              }
              Text {
                textFormat: Text.PlainText
                text: "2.4GHz"
                color: root.textColor
                font.family: root.mainFont
                font.bold: true
                font.pixelSize: Style.font.caption
              }
            }
            Text {
              textFormat: Text.PlainText
              text: {
                if (!root.interfaces || !root.interfaces.wireless_24g || !root.interfaces.wireless_24g.present) return "No Dongle"
                if (root.interfaces.wireless_24g.online) return "Active (" + root.interfaces.wireless_24g.battery + "%)"
                return "Dongle In (Idle)"
              }
              color: root.connType === "2.4g" ? root.accentColor : root.textMuted
              font.family: root.mainFont
              font.pixelSize: Style.font.caption
              anchors.horizontalCenter: parent.horizontalCenter
            }
          }
        }

        // 3. Bluetooth
        BorderSurface {
          width: (parent.width - Style.space(16)) / 3
          implicitHeight: Style.space(54)
          borderSpec: Border.controlSpec("normal", root.textColor, root.accentColor)
          radius: Style.cornerRadius
          color: root.connType === "bluetooth" ? Style.selectedFillFor(root.textColor, root.accentColor) : "transparent"

          Column {
            anchors.centerIn: parent
            spacing: Style.space(3)
            Row {
              anchors.horizontalCenter: parent.horizontalCenter
              spacing: Style.space(5)
              Text {
                textFormat: Text.PlainText
                text: "󰂯"
                color: root.connType === "bluetooth" ? root.accentColor : root.textMuted
                font.family: root.mainFont
                font.pixelSize: Style.font.body
                font.bold: true
              }
              Text {
                textFormat: Text.PlainText
                text: "Bluetooth"
                color: root.textColor
                font.family: root.mainFont
                font.bold: true
                font.pixelSize: Style.font.caption
              }
            }
            Text {
              textFormat: Text.PlainText
              text: {
                if (!root.interfaces || !root.interfaces.bluetooth || !root.interfaces.bluetooth.paired) return "Not Paired"
                if (root.interfaces.bluetooth.connected) return "Connected" + (root.interfaces.bluetooth.battery ? " (" + root.interfaces.bluetooth.battery + "%)" : "")
                return "Paired (Standby)"
              }
              color: root.connType === "bluetooth" ? root.accentColor : root.textMuted
              font.family: root.mainFont
              font.pixelSize: Style.font.caption
              anchors.horizontalCenter: parent.horizontalCenter
            }
          }

          MouseArea {
            anchors.fill: parent
            enabled: Boolean(root.interfaces && root.interfaces.bluetooth && root.interfaces.bluetooth.paired && !root.interfaces.bluetooth.connected)
            onClicked: {
              if (root.interfaces.bluetooth.mac) {
                root.connectBluetooth(root.interfaces.bluetooth.mac)
              }
            }
          }
        }
      }

      PanelSeparator {
        width: parent.width
      }

      // ---------- MAIN RGB BACKLIGHT ----------
      PanelSectionHeader {
        text: "MAIN BACKLIGHT MODES"
        fontFamily: root.mainFont
        fontSize: Style.font.caption
      }

      Flow {
        width: parent.width
        spacing: Style.space(6)

        Repeater {
          model: [
            { name: "Wave", id: "wave" },
            { name: "Static", id: "static" },
            { name: "Breathing", id: "breathing" },
            { name: "Spectrum", id: "spectrum" },
            { name: "Ripple", id: "ripple" },
            { name: "Neon", id: "neon" },
            { name: "Stars", id: "stars" },
            { name: "Off", id: "static", color: "off" }
          ]
          delegate: Button {
            text: modelData.name
            fontFamily: root.mainFont
            fontSize: Style.font.caption
            foreground: root.textColor
            accent: root.accentColor
            bordered: true
            selected: root.backlight && (modelData.color === "off" ? (root.backlight.brightness === 0) : (root.backlight.mode_name && root.backlight.mode_name.toLowerCase().indexOf(modelData.name.toLowerCase()) !== -1))
            onClicked: {
              if (modelData.color === "off") {
                root.setRgb("static", "off", 0, null, false)
              } else {
                root.setRgb(modelData.id, null, (root.backlight && root.backlight.brightness > 0 ? root.backlight.brightness : 3), null, modelData.name === "Wave" || modelData.name === "Spectrum")
              }
            }
          }
        }
      }

      // Quick Colors
      PanelSectionHeader {
        text: "QUICK COLORS & RAINBOW"
        fontFamily: root.mainFont
        fontSize: Style.font.caption
      }

      Flow {
        width: parent.width
        spacing: Style.space(6)

        Button {
          text: "🌈 Rainbow"
          fontFamily: root.mainFont
          fontSize: Style.font.caption
          foreground: root.textColor
          accent: root.accentColor
          bordered: true
          selected: root.backlight && root.backlight.is_rainbow
          onClicked: root.setRgb(null, null, null, null, true)
        }

        Repeater {
          model: [
            { name: "Cyan", hex: "#00ffff" },
            { name: "Purple", hex: "#9900ff" },
            { name: "Red", hex: "#ff0000" },
            { name: "Green", hex: "#00ff00" },
            { name: "Blue", hex: "#0055ff" },
            { name: "Pink", hex: "#ff00aa" },
            { name: "White", hex: "#fafafa" }
          ]
          delegate: Button {
            text: modelData.name
            fontFamily: root.mainFont
            fontSize: Style.font.caption
            foreground: root.textColor
            accent: root.accentColor
            bordered: true
            selected: root.backlight && !root.backlight.is_rainbow && root.backlight.hex === modelData.hex
            onClicked: root.setRgb(null, modelData.hex, (root.backlight && root.backlight.brightness > 0 ? root.backlight.brightness : 3), null, false)
          }
        }
      }

      // Brightness & Speed Row
      Row {
        width: parent.width
        spacing: Style.space(16)

        Column {
          spacing: Style.space(5)
          Text {
            textFormat: Text.PlainText
            text: "BRIGHTNESS"
            color: root.textMuted
            font.family: root.mainFont
            font.pixelSize: Style.font.caption
            font.bold: true
          }
          Row {
            spacing: Style.space(4)
            Repeater {
              model: [0, 1, 2, 3, 4]
              delegate: Button {
                text: String(modelData)
                fontFamily: root.mainFont
                fontSize: Style.font.caption
                foreground: root.textColor
                accent: root.accentColor
                bordered: true
                selected: root.backlight && root.backlight.brightness === modelData
                onClicked: root.setRgb(null, null, modelData, null, null)
              }
            }
          }
        }

        Column {
          spacing: Style.space(5)
          Text {
            textFormat: Text.PlainText
            text: "SPEED"
            color: root.textMuted
            font.family: root.mainFont
            font.pixelSize: Style.font.caption
            font.bold: true
          }
          Row {
            spacing: Style.space(4)
            Repeater {
              model: [1, 2, 3, 4, 5]
              delegate: Button {
                text: String(modelData)
                fontFamily: root.mainFont
                fontSize: Style.font.caption
                foreground: root.textColor
                accent: root.accentColor
                bordered: true
                selected: root.backlight && root.backlight.speed === modelData
                onClicked: root.setRgb(null, null, null, modelData, null)
              }
            }
          }
        }
      }

      PanelSeparator {
        width: parent.width
      }

      // ---------- SIDE LED STRIPS ----------
      PanelSectionHeader {
        text: "SIDE LIGHT STRIPS"
        fontFamily: root.mainFont
        fontSize: Style.font.caption
      }

      Flow {
        width: parent.width
        spacing: Style.space(6)

        Repeater {
          model: [
            { name: "Wave", id: "wave", rainbow: true },
            { name: "Neon", id: "neon", rainbow: true },
            { name: "Static", id: "static", rainbow: false },
            { name: "Breathing", id: "breathing", rainbow: false },
            { name: "Snake", id: "snake", rainbow: true },
            { name: "Off", id: "off", rainbow: false }
          ]
          delegate: Button {
            text: modelData.name
            fontFamily: root.mainFont
            fontSize: Style.font.caption
            foreground: root.textColor
            accent: root.accentColor
            bordered: true
            selected: root.sideLed && (root.sideLed.mode_name && root.sideLed.mode_name.toLowerCase().indexOf(modelData.name.toLowerCase()) !== -1)
            onClicked: {
              if (modelData.id === "off") {
                root.setSide("off", null, 0, null, false)
              } else {
                root.setSide(modelData.id, null, (root.sideLed && root.sideLed.brightness > 0 ? root.sideLed.brightness : 3), null, modelData.rainbow)
              }
            }
          }
        }
      }

      PanelSeparator {
        width: parent.width
      }

      // ---------- ACTIONS / WEB GUI ----------
      Row {
        width: parent.width
        spacing: Style.space(8)

        Button {
          text: "🌐 Web Configurator"
          fontFamily: root.mainFont
          fontSize: Style.font.caption
          foreground: root.textColor
          accent: root.accentColor
          bordered: true
          onClicked: root.launchWeb()
        }

        Button {
          text: "󰑐 Refresh"
          fontFamily: root.mainFont
          fontSize: Style.font.caption
          foreground: root.textColor
          accent: root.accentColor
          bordered: true
          onClicked: root.refresh()
        }
      }
    }
  }
}
