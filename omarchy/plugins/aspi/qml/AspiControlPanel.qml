import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.Commons

// Native Omarchy 5-section Aspi Control Panel mirroring Aspi's macOS control window:
// Agent | Local API | Permissions | Agent Modes | Voice Output
Item {
  id: panelRoot

  property var shell: null
  property var manifest: null
  property var service: null

  property bool opened: false
  property string activeSection: "agent" // agent | api | permissions | modes | voice
  property string saveFeedback: ""

  readonly property var svc: service || (shell && shell.serviceFor ? shell.serviceFor("aspi") : null)

  function open(payloadJson) {
    opened = true
    if (svc) svc.refreshAll()
    Qt.callLater(function() {
      if (activeSection === "agent") agentInput.forceActiveFocus()
    })
  }

  function close() {
    opened = false
  }

  function toggle() {
    if (opened) close()
    else open("{}")
  }

  PanelWindow {
    id: win
    visible: panelRoot.opened
    color: "transparent"

    WlrLayershell.namespace: "aspi-control-panel"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: panelRoot.opened ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore

    anchors {
      top: true
      bottom: true
      left: true
      right: true
    }

    // Dim scrim; click outside to close
    Rectangle {
      anchors.fill: parent
      color: Qt.rgba(0, 0, 0, 0.42)
      MouseArea {
        anchors.fill: parent
        onClicked: panelRoot.close()
      }
    }

    Rectangle {
      id: card
      width: Math.min(860, win.width - 80)
      height: Math.min(600, win.height - 80)
      anchors.centerIn: parent
      radius: 16
      color: "#171514"
      border.width: 1
      border.color: Qt.rgba(1, 1, 1, 0.14)
      clip: true

      MouseArea { anchors.fill: parent }

      Keys.onEscapePressed: panelRoot.close()

      RowLayout {
        anchors.fill: parent
        spacing: 0

        // Sidebar matching Aspi's 5 native tabs
        Rectangle {
          Layout.preferredWidth: 196
          Layout.fillHeight: true
          color: "#12100F"

          ColumnLayout {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 6

            RowLayout {
              Layout.fillWidth: true
              spacing: 10
              Rectangle {
                width: 28
                height: 28
                radius: 8
                color: "#FF6A00"
                Text {
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: "A"
                  color: "#FFFFFF"
                  font.pixelSize: 15
                  font.weight: Font.Black
                }
              }
              ColumnLayout {
                spacing: 0
                Text {
                  textFormat: Text.PlainText
                  text: "Aspi"
                  color: "#FFFFFF"
                  font.pixelSize: 16
                  font.weight: Font.Bold
                }
                Text {
                  textFormat: Text.PlainText
                  text: "Arch / Omarchy"
                  color: "#9A9087"
                  font.pixelSize: 11
                }
              }
            }

            Item { height: 8 }

            Repeater {
              model: [
                { id: "agent", label: "Agent", sub: "Cowork & desktop" },
                { id: "api", label: "Local API", sub: "Loopback & MCP" },
                { id: "permissions", label: "Permissions", sub: "Linux checks" },
                { id: "modes", label: "Agent Modes", sub: "Coding agent / API" },
                { id: "voice", label: "Voice Output", sub: "SFX & speech" }
              ]

              Rectangle {
                required property var modelData
                Layout.fillWidth: true
                height: 44
                radius: 10
                color: panelRoot.activeSection === modelData.id ? Qt.rgba(1.0, 0.415, 0.0, 0.18) : "transparent"

                ColumnLayout {
                  anchors.fill: parent
                  anchors.leftMargin: 10
                  anchors.rightMargin: 10
                  spacing: 1
                  Item { Layout.fillHeight: true }
                  Text {
                    textFormat: Text.PlainText
                    text: modelData.label
                    color: panelRoot.activeSection === modelData.id ? "#FF8533" : "#EAE4DE"
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                  }
                  Text {
                    textFormat: Text.PlainText
                    text: modelData.sub
                    color: "#8E847C"
                    font.pixelSize: 11
                  }
                  Item { Layout.fillHeight: true }
                }

                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    panelRoot.activeSection = modelData.id
                    if (panelRoot.svc) panelRoot.svc.refreshAll()
                  }
                }
              }
            }

            Item { Layout.fillHeight: true }

            Rectangle {
              Layout.fillWidth: true
              height: 32
              radius: 8
              color: "#24201E"
              Text {
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: "Open Web /control"
                color: "#EAE4DE"
                font.pixelSize: 12
              }
              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: if (panelRoot.svc) panelRoot.svc.openWebControl()
              }
            }
          }
        }

        // Main content area
        Item {
          Layout.fillWidth: true
          Layout.fillHeight: true

          // Close button top-right
          Rectangle {
            z: 5
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: 12
            width: 28
            height: 28
            radius: 14
            color: "#262220"
            Text {
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: "✕"
              color: "#EAE4DE"
              font.pixelSize: 12
            }
            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: panelRoot.close()
            }
          }

          // ---- TAB 1: AGENT ----
          ColumnLayout {
            visible: panelRoot.activeSection === "agent"
            anchors.fill: parent
            anchors.margins: 20
            spacing: 12

            Text {
              textFormat: Text.PlainText
              text: "Agent (Cowork + Desktop)"
              color: "#FFFFFF"
              font.pixelSize: 18
              font.weight: Font.Bold
            }

            Rectangle {
              Layout.fillWidth: true
              height: 82
              radius: 10
              color: "#211E1C"
              border.width: 1
              border.color: agentInput.activeFocus ? "#FF6A00" : "#35302C"

              TextEdit {
                id: agentInput
                anchors.fill: parent
                anchors.margins: 10
                color: "#FFFFFF"
                wrapMode: TextEdit.Wrap
                font.pixelSize: 14
                selectByMouse: true

                Text {
                  visible: !agentInput.text
                  textFormat: Text.PlainText
                  text: "Ask Aspi to organize files, inspect your screen, open apps, or run a Cowork task..."
                  color: "#7C726A"
                  font.pixelSize: 14
                }

                Keys.onReturnPressed: function(event) {
                  if (!(event.modifiers & Qt.ShiftModifier)) {
                    event.accepted = true
                    var q = agentInput.text.trim()
                    if (q && panelRoot.svc) {
                      panelRoot.svc.submitPrompt(q)
                      agentInput.text = ""
                    }
                  }
                }
              }
            }

            RowLayout {
              Layout.fillWidth: true
              spacing: 8

              Rectangle {
                width: 88
                height: 32
                radius: 8
                color: "#FF6A00"
                Text {
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: "Run"
                  color: "#FFFFFF"
                  font.pixelSize: 13
                  font.weight: Font.Bold
                }
                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    var q = agentInput.text.trim()
                    if (q && panelRoot.svc) {
                      panelRoot.svc.submitPrompt(q)
                      agentInput.text = ""
                    }
                  }
                }
              }

              Rectangle {
                width: 108
                height: 32
                radius: 8
                color: "#3A2016"
                border.width: 1
                border.color: "#9A3E1A"
                Text {
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: "Stop / Cancel"
                  color: "#FFB38A"
                  font.pixelSize: 13
                  font.weight: Font.DemiBold
                }
                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: if (panelRoot.svc) panelRoot.svc.cancelActiveRun()
                }
              }

              Rectangle {
                width: 102
                height: 32
                radius: 8
                color: "#262220"
                Text {
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: "New Session"
                  color: "#EAE4DE"
                  font.pixelSize: 13
                }
                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: if (panelRoot.svc) panelRoot.svc.resetSessions()
                }
              }

              Item { Layout.fillWidth: true }

              Text {
                textFormat: Text.PlainText
                text: (panelRoot.svc && panelRoot.svc.settingsData && panelRoot.svc.settingsData.codingAgent)
                  ? ("Brain: " + String(panelRoot.svc.settingsData.codingAgent))
                  : "Brain: coding agent"
                color: "#FF9B57"
                font.pixelSize: 12
                font.weight: Font.DemiBold
              }
            }

            Rectangle {
              Layout.fillWidth: true
              Layout.preferredHeight: 150
              radius: 10
              color: "#12100F"
              border.width: 1
              border.color: "#2C2825"

              Flickable {
                anchors.fill: parent
                anchors.margins: 10
                contentWidth: width
                contentHeight: outText.implicitHeight
                clip: true

                Text {
                  id: outText
                  width: parent.width
                  wrapMode: Text.Wrap
                  textFormat: Text.PlainText
                  color: "#E8E2DC"
                  font.pixelSize: 13
                  text: (panelRoot.svc && panelRoot.svc.lastSummary)
                    ? panelRoot.svc.lastSummary
                    : "Ready. Press Super+Shift+A anywhere for the floating Ask Aspi pill."
                }
              }
            }

            Text {
              textFormat: Text.PlainText
              text: "Visible Hyprland Windows"
              color: "#BFB6AE"
              font.pixelSize: 13
              font.weight: Font.DemiBold
            }

            ListView {
              Layout.fillWidth: true
              Layout.fillHeight: true
              clip: true
              spacing: 6
              model: panelRoot.svc ? panelRoot.svc.windowsData : []

              delegate: Rectangle {
                required property var modelData
                width: ListView.view.width
                height: 40
                radius: 8
                color: (panelRoot.svc && panelRoot.svc.selectedWindowId === modelData.windowID) ? "#332217" : "#211E1C"
                border.width: 1
                border.color: (panelRoot.svc && panelRoot.svc.selectedWindowId === modelData.windowID) ? "#FF6A00" : "#2D2926"

                RowLayout {
                  anchors.fill: parent
                  anchors.leftMargin: 10
                  anchors.rightMargin: 8
                  spacing: 8

                  ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    Text {
                      Layout.fillWidth: true
                      elide: Text.ElideRight
                      textFormat: Text.PlainText
                      text: String(modelData.title || modelData.bundleID || "")
                      color: "#FFFFFF"
                      font.pixelSize: 13
                    }
                    Text {
                      textFormat: Text.PlainText
                      text: String(modelData.bundleID || "")
                      color: "#8E847C"
                      font.pixelSize: 11
                    }
                  }

                  Rectangle {
                    width: 68
                    height: 26
                    radius: 6
                    color: "#2F2A27"
                    Text {
                      anchors.centerIn: parent
                      textFormat: Text.PlainText
                      text: "Highlight"
                      color: "#FF9B57"
                      font.pixelSize: 11
                    }
                    MouseArea {
                      anchors.fill: parent
                      cursorShape: Qt.PointingHandCursor
                      onClicked: {
                        if (panelRoot.svc) {
                          panelRoot.svc.selectedWindowId = modelData.windowID
                          panelRoot.svc.highlightWindow(modelData.windowID)
                        }
                      }
                    }
                  }
                }
              }
            }
          }

          // ---- TAB 2: LOCAL API ----
          ColumnLayout {
            visible: panelRoot.activeSection === "api"
            anchors.fill: parent
            anchors.margins: 20
            spacing: 12

            Text {
              textFormat: Text.PlainText
              text: "Local Loopback API & MCP"
              color: "#FFFFFF"
              font.pixelSize: 18
              font.weight: Font.Bold
            }
            Text {
              textFormat: Text.PlainText
              text: "Base URL: " + (panelRoot.svc && panelRoot.svc.baseURL ? panelRoot.svc.baseURL : "Starting daemon...")
              color: "#FF9B57"
              font.pixelSize: 13
            }
            Text {
              textFormat: Text.PlainText
              text: "Manifest: " + (panelRoot.svc ? panelRoot.svc.manifestPath : "/tmp/aspi/runtime-manifest.json")
              color: "#BFB6AE"
              font.pixelSize: 12
            }
            Text {
              Layout.fillWidth: true
              wrapMode: Text.Wrap
              textFormat: Text.PlainText
              color: "#9A9087"
              font.pixelSize: 12
              text: "MCP stdio server: python3 -m aspi_linux.mcp_server\nAll coding agents and scripts can discover the active port from runtime-manifest.json."
            }
            Item { Layout.fillHeight: true }
          }

          // ---- TAB 3: PERMISSIONS ----
          ColumnLayout {
            visible: panelRoot.activeSection === "permissions"
            anchors.fill: parent
            anchors.margins: 20
            spacing: 10

            Text {
              textFormat: Text.PlainText
              text: "Linux / Hyprland Permissions & Tools"
              color: "#FFFFFF"
              font.pixelSize: 18
              font.weight: Font.Bold
            }
            Text {
              Layout.fillWidth: true
              wrapMode: Text.Wrap
              textFormat: Text.PlainText
              color: "#E8E2DC"
              font.pixelSize: 13
              text: (panelRoot.svc && panelRoot.svc.bootstrapData && panelRoot.svc.bootstrapData.instructions)
                ? String(panelRoot.svc.bootstrapData.instructions.summary || "")
                : "Checking capabilities..."
            }
            Text {
              Layout.fillWidth: true
              wrapMode: Text.Wrap
              textFormat: Text.PlainText
              color: "#BFB6AE"
              font.pixelSize: 12
              text: {
                var b = panelRoot.svc ? panelRoot.svc.bootstrapData : null
                var steps = (b && b.instructions && b.instructions.user) ? b.instructions.user : []
                return steps.length ? ("Recommended setup:\n• " + steps.join("\n• ")) : "All core Arch/Hyprland checks passed."
              }
            }
            Item { Layout.fillHeight: true }
          }

          // ---- TAB 4: AGENT MODES ----
          ColumnLayout {
            visible: panelRoot.activeSection === "modes"
            anchors.fill: parent
            anchors.margins: 20
            spacing: 12

            Text {
              textFormat: Text.PlainText
              text: "Agent Modes (Coding Agent First, API Optional)"
              color: "#FFFFFF"
              font.pixelSize: 18
              font.weight: Font.Bold
            }

            Text {
              textFormat: Text.PlainText
              text: "Select your Coding Agent CLI (no separate API key needed):"
              color: "#BFB6AE"
              font.pixelSize: 13
            }

            RowLayout {
              Layout.fillWidth: true
              spacing: 8
              Repeater {
                model: ["claude", "agy", "codex", "opencode"]
                Rectangle {
                  required property string modelData
                  readonly property bool selected: !!(panelRoot.svc && panelRoot.svc.settingsData && panelRoot.svc.settingsData.backend === "coding_agent" && panelRoot.svc.settingsData.codingAgent === modelData)
                  width: 100
                  height: 36
                  radius: 8
                  color: selected ? "#FF6A00" : "#24201E"
                  Text {
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: modelData
                    color: "#FFFFFF"
                    font.pixelSize: 13
                    font.weight: selected ? Font.Bold : Font.Normal
                  }
                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                      if (panelRoot.svc) {
                        panelRoot.svc.saveSettings({ backend: "coding_agent", codingAgent: modelData, apiEnabled: false }, function() {
                          panelRoot.saveFeedback = "Switched brain to " + modelData
                        })
                      }
                    }
                  }
                }
              }
            }

            Text {
              textFormat: Text.PlainText
              text: "Optional Model Override (blank = CLI default):"
              color: "#BFB6AE"
              font.pixelSize: 12
            }

            RowLayout {
              Layout.fillWidth: true
              spacing: 8

              Rectangle {
                Layout.fillWidth: true
                height: 36
                radius: 8
                color: "#211E1C"
                border.width: 1
                border.color: modelInput.activeFocus ? "#FF6A00" : "#35302C"

                TextInput {
                  id: modelInput
                  anchors.fill: parent
                  anchors.leftMargin: 10
                  anchors.rightMargin: 10
                  verticalAlignment: TextInput.AlignVCenter
                  color: "#FFFFFF"
                  font.pixelSize: 13
                  clip: true
                  text: (panelRoot.svc && panelRoot.svc.settingsData && panelRoot.svc.settingsData.codingAgentModel)
                    ? String(panelRoot.svc.settingsData.codingAgentModel)
                    : ""

                  Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !modelInput.text
                    textFormat: Text.PlainText
                    text: "e.g. sonnet, opus, o3, or leave blank"
                    color: "#7C726A"
                    font.pixelSize: 12
                  }

                  Keys.onReturnPressed: {
                    if (panelRoot.svc) {
                      panelRoot.svc.saveSettings({ codingAgentModel: modelInput.text.trim() }, function() {
                        panelRoot.saveFeedback = modelInput.text.trim() ? ("Model set to " + modelInput.text.trim()) : "Using CLI default model"
                      })
                    }
                  }
                }
              }

              Rectangle {
                width: 84
                height: 36
                radius: 8
                color: "#FF6A00"
                Text {
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: "Apply"
                  color: "#FFFFFF"
                  font.pixelSize: 13
                  font.weight: Font.Bold
                }
                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    if (panelRoot.svc) {
                      panelRoot.svc.saveSettings({ codingAgentModel: modelInput.text.trim() }, function() {
                        panelRoot.saveFeedback = modelInput.text.trim() ? ("Model set to " + modelInput.text.trim()) : "Using CLI default model"
                      })
                    }
                  }
                }
              }
            }

            Text {
              textFormat: Text.PlainText
              text: "Fast Tier Model for Quick Tasks / Q&A (blank = main model):"
              color: "#BFB6AE"
              font.pixelSize: 12
            }

            RowLayout {
              Layout.fillWidth: true
              spacing: 8

              Rectangle {
                Layout.fillWidth: true
                height: 36
                radius: 8
                color: "#211E1C"
                border.width: 1
                border.color: quickModelInput.activeFocus ? "#FF6A00" : "#35302C"

                TextInput {
                  id: quickModelInput
                  anchors.fill: parent
                  anchors.leftMargin: 10
                  anchors.rightMargin: 10
                  verticalAlignment: TextInput.AlignVCenter
                  color: "#FFFFFF"
                  font.pixelSize: 13
                  clip: true
                  text: (panelRoot.svc && panelRoot.svc.settingsData && panelRoot.svc.settingsData.quickModel)
                    ? String(panelRoot.svc.settingsData.quickModel)
                    : ""

                  Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !quickModelInput.text
                    textFormat: Text.PlainText
                    text: "e.g. flash, haiku, or leave blank"
                    color: "#7C726A"
                    font.pixelSize: 12
                  }

                  Keys.onReturnPressed: {
                    if (panelRoot.svc) {
                      panelRoot.svc.saveSettings({ quickModel: quickModelInput.text.trim() }, function() {
                        panelRoot.saveFeedback = quickModelInput.text.trim() ? ("Quick model set to " + quickModelInput.text.trim()) : "Quick tier uses main model"
                      })
                    }
                  }
                }
              }

              Rectangle {
                width: 84
                height: 36
                radius: 8
                color: "#FF6A00"
                Text {
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: "Apply"
                  color: "#FFFFFF"
                  font.pixelSize: 13
                  font.weight: Font.Bold
                }
                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    if (panelRoot.svc) {
                      panelRoot.svc.saveSettings({ quickModel: quickModelInput.text.trim() }, function() {
                        panelRoot.saveFeedback = quickModelInput.text.trim() ? ("Quick model set to " + quickModelInput.text.trim()) : "Quick tier uses main model"
                      })
                    }
                  }
                }
              }
            }

            Text {
              textFormat: Text.PlainText
              text: "Interaction Style"
              color: "#B8AEA8"
              font.pixelSize: 12
              font.weight: Font.DemiBold
            }

            RowLayout {
              spacing: 8
              Repeater {
                model: [
                  { id: "end_user", label: "End-User (Human GUI)" },
                  { id: "fast", label: "Fast (Shortcuts & Shell)" }
                ]
                Rectangle {
                  required property var modelData
                  readonly property string currentMode: (panelRoot.svc && panelRoot.svc.settingsData && panelRoot.svc.settingsData.interactionMode)
                    ? String(panelRoot.svc.settingsData.interactionMode)
                    : "end_user"
                  readonly property bool selected: currentMode === modelData.id
                  width: imLbl.implicitWidth + 22
                  height: 32
                  radius: 8
                  color: selected ? "#FF6A00" : "#24201E"
                  border.width: 1
                  border.color: selected ? "#FF6A00" : "#342E2A"
                  Text {
                    id: imLbl
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    color: "#FFFFFF"
                    font.pixelSize: 12
                    font.weight: selected ? Font.Bold : Font.Normal
                    text: modelData.label
                  }
                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                      if (panelRoot.svc) {
                        panelRoot.svc.saveSettings({ interactionMode: modelData.id }, function() {
                          panelRoot.saveFeedback = modelData.id === "end_user"
                            ? "End-User Mode enabled (real mouse glides, clicks, drags & typing)"
                            : "Fast Mode enabled (instant shortcuts & shell)"
                        })
                      }
                    }
                  }
                }
              }
            }

            Text {
              textFormat: Text.PlainText
              text: "Task Timeout (Long-Running Jobs)"
              color: "#B8AEA8"
              font.pixelSize: 12
              font.weight: Font.DemiBold
            }

            RowLayout {
              spacing: 8
              Repeater {
                model: [
                  { sec: 0, label: "Unlimited" },
                  { sec: 1800, label: "30 min" },
                  { sec: 3600, label: "1 hr" },
                  { sec: 14400, label: "4 hr" }
                ]
                Rectangle {
                  required property var modelData
                  readonly property int currentTimeout: (panelRoot.svc && panelRoot.svc.settingsData && panelRoot.svc.settingsData.timeoutSeconds !== undefined)
                    ? Number(panelRoot.svc.settingsData.timeoutSeconds)
                    : 0
                  readonly property bool selected: currentTimeout === modelData.sec
                  width: toLbl.implicitWidth + 22
                  height: 32
                  radius: 8
                  color: selected ? "#FF6A00" : "#24201E"
                  border.width: 1
                  border.color: selected ? "#FF6A00" : "#342E2A"
                  Text {
                    id: toLbl
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    color: "#FFFFFF"
                    font.pixelSize: 12
                    font.weight: selected ? Font.Bold : Font.Normal
                    text: modelData.label
                  }
                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                      if (panelRoot.svc) {
                        panelRoot.svc.saveSettings({ timeoutSeconds: modelData.sec }, function() {
                          panelRoot.saveFeedback = modelData.sec === 0
                            ? "Task timeout set to Unlimited (runs until done)"
                            : ("Task timeout set to " + modelData.label)
                        })
                      }
                    }
                  }
                }
              }
            }

            Text {
              textFormat: Text.PlainText
              text: "Inactivity Safeguard (Stop Only If Silent)"
              color: "#B8AEA8"
              font.pixelSize: 12
              font.weight: Font.DemiBold
            }

            RowLayout {
              spacing: 8
              Repeater {
                model: [
                  { sec: 0, label: "Off" },
                  { sec: 600, label: "10 min" },
                  { sec: 1800, label: "30 min" },
                  { sec: 3600, label: "1 hr" }
                ]
                Rectangle {
                  required property var modelData
                  readonly property int currentIdle: (panelRoot.svc && panelRoot.svc.settingsData && panelRoot.svc.settingsData.inactivityTimeoutSeconds !== undefined)
                    ? Number(panelRoot.svc.settingsData.inactivityTimeoutSeconds)
                    : 0
                  readonly property bool selected: currentIdle === modelData.sec
                  width: idleLbl.implicitWidth + 22
                  height: 32
                  radius: 8
                  color: selected ? "#FF6A00" : "#24201E"
                  border.width: 1
                  border.color: selected ? "#FF6A00" : "#342E2A"
                  Text {
                    id: idleLbl
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    color: "#FFFFFF"
                    font.pixelSize: 12
                    font.weight: selected ? Font.Bold : Font.Normal
                    text: modelData.label
                  }
                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                      if (panelRoot.svc) {
                        panelRoot.svc.saveSettings({ inactivityTimeoutSeconds: modelData.sec }, function() {
                          panelRoot.saveFeedback = modelData.sec === 0
                            ? "Inactivity safeguard turned Off"
                            : ("Inactivity safeguard set to " + modelData.label)
                        })
                      }
                    }
                  }
                }
              }
            }

            Text {
              textFormat: Text.PlainText
              text: panelRoot.saveFeedback
              color: "#FF9B57"
              font.pixelSize: 12
              visible: panelRoot.saveFeedback.length > 0
            }

            Text {
              Layout.fillWidth: true
              wrapMode: Text.Wrap
              textFormat: Text.PlainText
              color: "#9A9087"
              font.pixelSize: 12
              text: "To configure optional OpenAI-compatible / Ollama API fallback or workspace directory, click 'Open Web /control' in the sidebar."
            }
            Item { Layout.fillHeight: true }
          }

          // ---- TAB 5: VOICE OUTPUT ----
          ColumnLayout {
            visible: panelRoot.activeSection === "voice"
            anchors.fill: parent
            anchors.margins: 20
            spacing: 14

            readonly property string currentVoiceMode: {
              if (!panelRoot.svc || !panelRoot.svc.settingsData) return "off"
              if (panelRoot.svc.settingsData.voiceMode) return String(panelRoot.svc.settingsData.voiceMode)
              return panelRoot.svc.settingsData.voiceOutputEnabled ? "actions" : "off"
            }
            readonly property string currentEngine: (panelRoot.svc && panelRoot.svc.settingsData && panelRoot.svc.settingsData.ttsEngine)
              ? String(panelRoot.svc.settingsData.ttsEngine)
              : "auto"
            readonly property real currentSpeed: (panelRoot.svc && panelRoot.svc.settingsData && panelRoot.svc.settingsData.ttsSpeed)
              ? Number(panelRoot.svc.settingsData.ttsSpeed)
              : 1.0
            readonly property var voiceStatus: (panelRoot.svc && panelRoot.svc.voiceStatusData) ? panelRoot.svc.voiceStatusData : ({})

            Text {
              textFormat: Text.PlainText
              text: "Sound Effects & Voice Dictation"
              color: "#FFFFFF"
              font.pixelSize: 18
              font.weight: Font.Bold
            }

            Rectangle {
              width: 240
              height: 36
              radius: 8
              color: (panelRoot.svc && panelRoot.svc.settingsData && panelRoot.svc.settingsData.soundEffectsEnabled) ? "#3A2618" : "#24201E"
              border.width: 1
              border.color: (panelRoot.svc && panelRoot.svc.settingsData && panelRoot.svc.settingsData.soundEffectsEnabled) ? "#FF6A00" : "#342E2A"
              Text {
                anchors.centerIn: parent
                textFormat: Text.PlainText
                color: "#FFFFFF"
                font.pixelSize: 13
                text: (panelRoot.svc && panelRoot.svc.settingsData && panelRoot.svc.settingsData.soundEffectsEnabled)
                  ? "Cursor Sound FX: ON"
                  : "Cursor Sound FX: OFF"
              }
              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  if (panelRoot.svc && panelRoot.svc.settingsData) {
                    panelRoot.svc.saveSettings({ soundEffectsEnabled: !panelRoot.svc.settingsData.soundEffectsEnabled }, null)
                  }
                }
              }
            }

            Text {
              textFormat: Text.PlainText
              text: "Voice Dictation Mode"
              color: "#B8AEA8"
              font.pixelSize: 12
              font.weight: Font.DemiBold
            }

            RowLayout {
              spacing: 8
              Repeater {
                model: [
                  { id: "off", label: "Off" },
                  { id: "summaries", label: "Summaries Only" },
                  { id: "actions", label: "Every Action + Summaries" }
                ]
                Rectangle {
                  required property var modelData
                  readonly property bool selected: parent.parent.currentVoiceMode === modelData.id
                  width: modeLbl.implicitWidth + 24
                  height: 34
                  radius: 8
                  color: selected ? "#FF6A00" : "#24201E"
                  border.width: 1
                  border.color: selected ? "#FF6A00" : "#342E2A"
                  Text {
                    id: modeLbl
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    color: "#FFFFFF"
                    font.pixelSize: 12
                    font.weight: selected ? Font.Bold : Font.Normal
                    text: modelData.label
                  }
                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                      if (panelRoot.svc) {
                        panelRoot.svc.saveSettings({ voiceMode: modelData.id }, null)
                      }
                    }
                  }
                }
              }
            }

            Text {
              textFormat: Text.PlainText
              text: "TTS Engine"
              color: "#B8AEA8"
              font.pixelSize: 12
              font.weight: Font.DemiBold
            }

            RowLayout {
              spacing: 8
              Repeater {
                model: [
                  { id: "auto", label: "Auto" },
                  { id: "piper", label: "Piper (Neural)" },
                  { id: "kokoro", label: "Kokoro (Neural)" },
                  { id: "espeak-ng", label: "espeak-ng" }
                ]
                Rectangle {
                  required property var modelData
                  readonly property bool selected: parent.parent.currentEngine === modelData.id
                  width: engLbl.implicitWidth + 20
                  height: 32
                  radius: 8
                  color: selected ? "#FF6A00" : "#24201E"
                  border.width: 1
                  border.color: selected ? "#FF6A00" : "#342E2A"
                  Text {
                    id: engLbl
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    color: "#FFFFFF"
                    font.pixelSize: 12
                    font.weight: selected ? Font.Bold : Font.Normal
                    text: modelData.label
                  }
                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                      if (panelRoot.svc) {
                        panelRoot.svc.saveSettings({ ttsEngine: modelData.id }, null)
                      }
                    }
                  }
                }
              }
            }

            Text {
              textFormat: Text.PlainText
              text: "Speech Speed"
              color: "#B8AEA8"
              font.pixelSize: 12
              font.weight: Font.DemiBold
            }

            RowLayout {
              spacing: 8
              Repeater {
                model: [0.85, 1.0, 1.15, 1.3, 1.5]
                Rectangle {
                  required property real modelData
                  readonly property bool selected: Math.abs(parent.parent.currentSpeed - modelData) < 0.04
                  width: 58
                  height: 30
                  radius: 8
                  color: selected ? "#FF6A00" : "#24201E"
                  border.width: 1
                  border.color: selected ? "#FF6A00" : "#342E2A"
                  Text {
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    color: "#FFFFFF"
                    font.pixelSize: 12
                    font.weight: selected ? Font.Bold : Font.Normal
                    text: modelData.toFixed(modelData === 1.0 || modelData === 1.5 ? 1 : 2) + "x"
                  }
                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                      if (panelRoot.svc) {
                        panelRoot.svc.saveSettings({ ttsSpeed: modelData }, null)
                      }
                    }
                  }
                }
              }
            }

            Rectangle {
              Layout.fillWidth: true
              height: statusCol.implicitHeight + 20
              radius: 10
              color: "#1B1816"
              border.width: 1
              border.color: "#2E2926"
              ColumnLayout {
                id: statusCol
                anchors.fill: parent
                anchors.margins: 10
                spacing: 4
                Text {
                  textFormat: Text.PlainText
                  color: parent.parent.parent.voiceStatus.ready ? "#20C46B" : "#FFC400"
                  font.pixelSize: 12
                  font.weight: Font.Bold
                  text: parent.parent.parent.voiceStatus.ready
                    ? ("Engine Ready: " + String(parent.parent.parent.voiceStatus.activeEngine || "auto") + " (" + String(parent.parent.parent.voiceStatus.audioPlayer || "audio") + ")")
                    : "No TTS Engine Installed Yet"
                }
                Text {
                  Layout.fillWidth: true
                  wrapMode: Text.WordWrap
                  textFormat: Text.PlainText
                  color: "#A89F99"
                  font.pixelSize: 11
                  text: parent.parent.parent.voiceStatus.ready
                    ? ("Piper: " + (parent.parent.parent.voiceStatus.piper ? "installed" : "not installed")
                      + " · Kokoro: " + (parent.parent.parent.voiceStatus.kokoro ? "installed" : "not installed")
                      + " · espeak-ng: " + (parent.parent.parent.voiceStatus.espeakNg ? "installed" : "not installed"))
                    : String(parent.parent.parent.voiceStatus.setupHint || "Run ./script/setup_tts.sh to install Piper local neural voice.")
                }
              }
            }

            RowLayout {
              spacing: 10
              Rectangle {
                width: 130
                height: 34
                radius: 8
                color: "#FF6A00"
                Text {
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  color: "#FFFFFF"
                  font.pixelSize: 12
                  font.weight: Font.Bold
                  text: "Test Voice"
                }
                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    if (panelRoot.svc) panelRoot.svc.testVoice("", null)
                  }
                }
              }
              Rectangle {
                width: 130
                height: 34
                radius: 8
                color: "#24201E"
                border.width: 1
                border.color: "#342E2A"
                Text {
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  color: "#FFFFFF"
                  font.pixelSize: 12
                  text: "Stop Speaking"
                }
                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    if (panelRoot.svc) panelRoot.svc.stopVoice()
                  }
                }
              }
            }

            Item { Layout.fillHeight: true }
          }
        }
      }
    }
  }
}
