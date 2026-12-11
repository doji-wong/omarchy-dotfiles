import QtQuick
import QtQuick.Effects
import "MascotRenderer.js" as Mascot

// Animated coding-agent mascot mounted inside Omarchy Rise Bar V3's idle notch
// directly to the left of WorkspaceWidget.
// - Idle: compact 30x26 mascot icon
// - Active (working / waiting / done) or style flash: expands smoothly with short PlainText status
// - Text wider than the fixed slot scrolls once (marquee); idle to-do thoughts then hide,
//   other status text settles back on its start. The mascot's eyes follow the scroll.
// - Left-click: opens V3 AI Agent Usage drawer
// - Right-click: cycles mascot style (persisted)
// - Middle-click: cycles 10s animation preview (working -> waiting -> done -> live)
Item {
    id: widget
    required property var root
    readonly property alias statusService: statusSvc

    readonly property bool isDarkSurface: root.notchPitchBlack || root.styleDarkMode
    readonly property bool showStatusText: statusSvc.flashLabel !== "" || statusSvc.mood !== "idle" || statusSvc.idleGreeting !== ""
    readonly property color fgColor: isDarkSurface ? "#FFFFFF" : root.ink
    readonly property color accentColor: statusSvc.agentAccent

    readonly property string statusText: {
        if (statusSvc.flashLabel !== "") return statusSvc.flashLabel
        if (statusSvc.mood === "working") return (statusSvc.verb || "Working") + "…"
        if (statusSvc.mood === "waiting") return "Needs you"
        if (statusSvc.mood === "done") return "Done"
        if (statusSvc.idleGreeting !== "") return statusSvc.idleGreeting
        return ""
    }

    // ── Marquee ──
    readonly property int labelMaxWidth: 200
    readonly property real marqueeSpeed: 40      // px / s
    readonly property int marqueeLeadMs: 1200    // hold on the start
    readonly property int marqueeTailMs: 1000    // hold on the end
    readonly property bool showingThought: statusSvc.flashLabel === "" && statusSvc.mood === "idle" && statusSvc.idleGreeting !== ""
    readonly property real marqueeTravel: Math.max(0, statusLabel.implicitWidth - labelMaxWidth)
    readonly property bool marqueeOverflow: marqueeTravel > 0.5
    property real marqueeOffset: 0               // 0 .. marqueeTravel
    readonly property real marqueeProgress: marqueeOverflow ? marqueeOffset / marqueeTravel : 0

    // Eyes glance toward the text (it sits right of the mascot) and sweep with the scroll.
    readonly property var lookX: showingThought ? (marqueeOverflow ? 0.2 + 0.8 * marqueeProgress : 0.6) : undefined

    onStatusTextChanged: Qt.callLater(restartMarquee)
    onShowStatusTextChanged: Qt.callLater(restartMarquee)

    function restartMarquee() {
        marqueeAnim.stop()
        settleAnim.stop()
        marqueeOffset = 0
        if (!showStatusText || !marqueeOverflow) {
            statusSvc.marqueeBusy = false
            return
        }
        var scrollMs = Math.round(marqueeTravel / marqueeSpeed * 1000)
        marqueeScroll.duration = scrollMs
        marqueeScroll.to = marqueeTravel
        if (showingThought) {
            statusSvc.marqueeBusy = true
            // Fallback in case the animation is interrupted; marqueeFinished dismisses earlier.
            statusSvc.holdGreeting(marqueeLeadMs + scrollMs + marqueeTailMs + 1500)
        }
        marqueeAnim.start()
    }

    function marqueeFinished() {
        statusSvc.marqueeBusy = false
        if (showingThought) statusSvc.dismissGreeting()
        else settleAnim.start()
    }

    implicitWidth: chipRow.implicitWidth + 12
    implicitHeight: 32

    Accessible.role: Accessible.Button
    Accessible.name: Mascot.agentInfo(statusSvc.activeAgent).name + " status: " + statusSvc.mood

    AgentStatusService {
        id: statusSvc
    }

    Row {
        id: chipRow
        anchors.verticalCenter: parent.verticalCenter
        spacing: 10

        // Interactive borderless mascot strip
        Rectangle {
            id: mascotChip
            anchors.verticalCenter: parent.verticalCenter
            height: 30
            width: innerRow.implicitWidth + 6
            radius: 10
            clip: false

            color: "transparent"
            border.width: 0

            scale: mouseArea.pressed ? 0.96 : (mouseArea.containsMouse ? 1.04 : 1.0)
            Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

            Row {
                id: innerRow
                anchors.centerIn: parent
                spacing: widget.showStatusText ? 6 : 0

                Canvas {
                    id: mascotCanvas
                    width: 30
                    height: 28
                    anchors.verticalCenter: parent.verticalCenter
                    antialiasing: true
                    renderTarget: Canvas.FramebufferObject
                    renderStrategy: Canvas.Cooperative

                    property double animTime: 0

                    onPaint: {
                        var ctx = getContext("2d")
                        if (!ctx) return
                        Mascot.draw(ctx, width, height, {
                            mood: statusSvc.mood,
                            t: animTime,
                            style: statusSvc.mascotStyle,
                            agent: statusSvc.activeAgent,
                            lookX: widget.lookX
                        })
                    }
                }

                Item {
                    id: labelClip
                    anchors.verticalCenter: parent.verticalCenter
                    height: 18
                    implicitWidth: widget.showStatusText ? Math.min(widget.labelMaxWidth, statusLabel.implicitWidth) : 0
                    width: implicitWidth
                    opacity: widget.showStatusText ? 1.0 : 0.0

                    Behavior on implicitWidth { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                    Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                    Item {
                        id: marqueeViewport
                        anchors.fill: parent
                        clip: true
                        // Soft fades only on edges where text is hidden.
                        layer.enabled: widget.visible && widget.showStatusText && widget.marqueeOverflow
                        layer.effect: MultiEffect {
                            maskEnabled: true
                            maskSource: fadeMask
                            maskThresholdMin: 0.5
                            maskSpreadAtMin: 1.0
                        }

                        Text {
                            id: statusLabel
                            anchors.verticalCenter: parent.verticalCenter
                            x: -widget.marqueeOffset
                            textFormat: Text.PlainText
                            maximumLineCount: 1
                            text: widget.statusText
                            color: widget.fgColor
                            font.family: "Adwaita Sans"
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                        }
                    }

                    Rectangle {
                        id: fadeMask
                        anchors.fill: parent
                        visible: false
                        layer.enabled: marqueeViewport.layer.enabled
                        readonly property real edge: Math.min(0.12, 14 / Math.max(1, width))
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: widget.marqueeOffset > 0.5 ? "transparent" : "white" }
                            GradientStop { position: fadeMask.edge; color: "white" }
                            GradientStop { position: 1.0 - fadeMask.edge; color: "white" }
                            GradientStop { position: 1.0; color: widget.marqueeOffset < widget.marqueeTravel - 0.5 ? "transparent" : "white" }
                        }
                    }
                }
            }

            MouseArea {
                id: mouseArea
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                cursorShape: Qt.PointingHandCursor
                onClicked: mouse => {
                    if (mouse.button === Qt.LeftButton) {
                        widget.root.openNotchModule("ai", "")
                    } else if (mouse.button === Qt.RightButton) {
                        statusSvc.cycleStyle()
                    } else if (mouse.button === Qt.MiddleButton) {
                        statusSvc.cyclePreview()
                    }
                }
            }
        }

        // Subtle vertical divider separating mascot from workspace dots
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 1
            height: 12
            radius: 0.5
            color: widget.isDarkSurface ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.16)
        }
    }

    SequentialAnimation {
        id: marqueeAnim
        PauseAnimation { duration: widget.marqueeLeadMs }
        NumberAnimation { id: marqueeScroll; target: widget; property: "marqueeOffset"; from: 0; easing.type: Easing.Linear }
        PauseAnimation { duration: widget.marqueeTailMs }
        ScriptAction { script: widget.marqueeFinished() }
    }

    // Non-thought status text (e.g. long verbs) settles back on its start after one pass.
    NumberAnimation {
        id: settleAnim
        target: widget; property: "marqueeOffset"; to: 0
        duration: 260; easing.type: Easing.OutCubic
    }

    // Keep active animation at 30fps; idle motion needs only 15fps.
    // Pause automatically while the notch drawer is expanded.
    Timer {
        id: animTimer
        interval: statusSvc.mood === "idle" ? 67 : 33
        repeat: true
        running: widget.visible && !widget.root.notchExpanded
        onTriggered: {
            mascotCanvas.animTime = (Date.now() - statusSvc.moodStartedMs) / 1000.0
            mascotCanvas.requestPaint()
        }
    }

    Component.onCompleted: mascotCanvas.requestPaint()
}
