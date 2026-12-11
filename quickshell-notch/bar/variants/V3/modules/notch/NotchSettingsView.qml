import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

Item {
    id: settingsView

    required property var root
    required property var drawer

    readonly property string barctlPath: Quickshell.env("HOME") + "/.config/quickshell/bin/qs-barctl"
    readonly property string currentTab: {
        const tab = root.notchSettingsSubTab
        return tab === "theme" || tab === "mascot" || tab === "power" ? tab : "general"
    }
    readonly property string runningVariantId: root.variantHost ? String(root.variantHost.runningVariant || "v3") : "v3"
    readonly property bool switchingVariant: root.variantHost ? !!root.variantHost.switching : false

    readonly property string surfaceSummary: {
        if (root.notchPitchBlack) return "Pitch Black (#020203)"
        if (root.styleLiquidGlass && root.styleDarkMode) return "Rise Liquid Glass · Dark"
        if (root.styleLiquidGlass) return "Rise Liquid Glass · Light"
        if (root.styleDarkMode) return "Omarchy Rise · Dark"
        return (root.currentThemeName ? ("Omarchy · " + root.currentThemeName) : "Omarchy Theme")
    }

    function switchBar(version) {
        if (switchingVariant || runningVariantId === version) return
        if (root.variantHost) root.variantHost.requestSwitch(version)
        else Quickshell.execDetached([barctlPath, "switch", version])
    }

    function closeNotchForExternalAction() {
        if (root.notchOverviewEditMode) root.setNotchOverviewEditMode(false)
        root.notchPinned = false
        root.notchExpanded = false
    }

    component SettingsCard: Rectangle {
        property string title: ""
        property string badge: ""
        default property alias bodyContent: innerCol.data

        radius: 14
        color: drawer.cardBg
        border.width: 1
        border.color: drawer.cardBorder

        ColumnLayout {
            id: cardCol
            anchors.fill: parent
            anchors.margins: 12
            spacing: 8

            RowLayout {
                visible: title !== "" || badge !== ""
                Layout.fillWidth: true
                spacing: 6

                Text {
                    visible: title !== ""
                    textFormat: Text.PlainText
                    text: title
                    color: drawer.muted
                    font.family: "Adwaita Sans"
                    font.pixelSize: 10
                    font.weight: Font.Bold
                    font.letterSpacing: 0.6
                }

                Item { Layout.fillWidth: true; Layout.preferredHeight: 1 }

                Rectangle {
                    visible: badge !== ""
                    Layout.preferredWidth: Math.round(bTxt.implicitWidth) + 12
                    Layout.preferredHeight: 18
                    radius: 9
                    color: drawer.badgeBg
                    border.width: 1
                    border.color: drawer.pillRim

                    Text {
                        id: bTxt
                        anchors.centerIn: parent
                        textFormat: Text.PlainText
                        text: badge
                        color: drawer.ink
                        font.family: "Adwaita Sans"
                        font.pixelSize: 9
                        font.weight: Font.DemiBold
                    }
                }
            }

            ColumnLayout {
                id: innerCol
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 7
            }
        }
    }

    component ChoicePill: Rectangle {
        id: cPill
        property string label: ""
        property bool active: false
        property bool lockDisabled: false
        signal triggered()

        height: 28
        radius: 10
        opacity: lockDisabled ? 0.45 : 1.0
        color: active
            ? drawer.accentTintBg
            : (cpM.containsMouse && !lockDisabled ? drawer.pillHover : drawer.subtleBg)
        border.width: 1
        border.color: active
            ? drawer.accentTintRim
            : (cpM.containsMouse && !lockDisabled ? drawer.hoverRim : drawer.cardBorder)

        Behavior on color { ColorAnimation { duration: 120 } }

        Text {
            anchors.centerIn: parent
            width: Math.max(10, parent.width - 10)
            horizontalAlignment: Text.AlignHCenter
            textFormat: Text.PlainText
            text: cPill.label
            color: cPill.active ? drawer.accent : drawer.ink
            font.family: "Adwaita Sans"
            font.pixelSize: 11
            font.weight: cPill.active ? Font.DemiBold : Font.Medium
            elide: Text.ElideRight
        }

        MouseArea {
            id: cpM
            anchors.fill: parent
            hoverEnabled: !cPill.lockDisabled
            enabled: !cPill.lockDisabled
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: cPill.triggered()
        }
    }

    component ToggleTile: Rectangle {
        id: tTile
        property string title: ""
        property string subtitle: ""
        property bool active: false
        signal toggled()

        height: subtitle !== "" ? 42 : 34
        radius: 11
        color: active ? drawer.accentTintBg : (ttM.containsMouse ? drawer.cardHover : drawer.subtleBg)
        border.width: 1
        border.color: active ? drawer.accentTintRim : (ttM.containsMouse ? drawer.hoverRim : drawer.cardBorder)

        Behavior on color { ColorAnimation { duration: 120 } }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            spacing: 8

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Text {
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                    text: tTile.title
                    color: drawer.ink
                    font.family: "Adwaita Sans"
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                Text {
                    visible: tTile.subtitle !== ""
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                    text: tTile.subtitle
                    color: drawer.muted
                    font.family: "Adwaita Sans"
                    font.pixelSize: 9
                    elide: Text.ElideRight
                }
            }

            Rectangle {
                Layout.preferredWidth: 32
                Layout.preferredHeight: 18
                radius: 9
                color: tTile.active ? drawer.accent : drawer.pillBg
                border.width: tTile.active ? 0 : 1
                border.color: drawer.pillRim

                Rectangle {
                    width: 14
                    height: 14
                    radius: 7
                    anchors.verticalCenter: parent.verticalCenter
                    x: tTile.active ? (parent.width - width - 2) : 2
                    color: tTile.active ? drawer.onAccent : drawer.muted
                    Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                }
            }
        }

        MouseArea {
            id: ttM
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tTile.toggled()
        }
    }

    component ActionTile: Rectangle {
        id: aTile
        property string title: ""
        property string subtitle: ""
        property string glyph: ""
        property bool destructive: false
        signal triggered()

        readonly property color highlightCol: destructive ? drawer.tone("#EF4444") : drawer.accent

        height: 46
        radius: 12
        color: atM.containsMouse
            ? Qt.rgba(highlightCol.r, highlightCol.g, highlightCol.b, 0.16)
            : drawer.subtleBg
        border.width: 1
        border.color: atM.containsMouse
            ? Qt.rgba(highlightCol.r, highlightCol.g, highlightCol.b, 0.48)
            : drawer.cardBorder

        Behavior on color { ColorAnimation { duration: 120 } }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 11
            anchors.rightMargin: 11
            spacing: 10

            Rectangle {
                Layout.preferredWidth: 28
                Layout.preferredHeight: 28
                radius: 9
                color: Qt.rgba(aTile.highlightCol.r, aTile.highlightCol.g, aTile.highlightCol.b, 0.16)

                IconText {
                    anchors.centerIn: parent
                    text: aTile.glyph
                    font.pixelSize: 15
                    color: aTile.highlightCol
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Text {
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                    text: aTile.title
                    color: drawer.ink
                    font.family: "Adwaita Sans"
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                Text {
                    visible: aTile.subtitle !== ""
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                    text: aTile.subtitle
                    color: drawer.muted
                    font.family: "Adwaita Sans"
                    font.pixelSize: 9
                    elide: Text.ElideRight
                }
            }
        }

        MouseArea {
            id: atM
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: aTile.triggered()
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 10

        // ── Top Sub-Tab Navigation + Quick Actions ──
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 32
            spacing: 8

            Rectangle {
                Layout.preferredWidth: Math.round(tabsRow.implicitWidth) + 8
                Layout.preferredHeight: 32
                radius: 16
                color: drawer.segmentTrackBg
                border.width: 1
                border.color: drawer.cardBorder

                Row {
                    id: tabsRow
                    anchors.centerIn: parent
                    spacing: 3

                    Repeater {
                        model: [
                            { id: "general", label: "General",         glyph: "\uE8B8" },
                            { id: "theme",   label: "Rise & Style",    glyph: "palette" },
                            { id: "mascot", label: "Mascot", glyph: "record_voice_over" },
                            { id: "power",   label: "Power",           glyph: "\uE8AC" }
                        ]

                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool active: settingsView.currentTab === modelData.id

                            height: 24
                            width: Math.round(tRow.implicitWidth) + 16
                            radius: 12
                            color: active
                                ? drawer.segmentThumbBg
                                : (tabM.containsMouse ? Qt.rgba(drawer.ink.r, drawer.ink.g, drawer.ink.b, 0.08) : "transparent")
                            border.width: active ? 1 : 0
                            border.color: active ? drawer.hoverRim : "transparent"

                            Behavior on color { ColorAnimation { duration: 120 } }

                            Row {
                                id: tRow
                                anchors.centerIn: parent
                                spacing: 5

                                IconText {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData.glyph
                                    font.pixelSize: 12
                                    color: active ? drawer.segmentThumbText : drawer.muted
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    textFormat: Text.PlainText
                                    text: modelData.label
                                    color: active ? drawer.segmentThumbText : drawer.muted
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 11
                                    font.weight: active ? Font.DemiBold : Font.Medium
                                }
                            }

                            MouseArea {
                                id: tabM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: settingsView.root.notchSettingsSubTab = modelData.id
                            }
                        }
                    }
                }
            }

            Item { Layout.fillWidth: true; Layout.preferredHeight: 1 }

            // Quick Bento Editor Shortcut
            Rectangle {
                Layout.preferredWidth: Math.round(editQuickRow.implicitWidth) + 16
                Layout.preferredHeight: 28
                radius: 14
                color: eqM.containsMouse ? drawer.pillHover : drawer.pillBg
                border.width: 1
                border.color: drawer.pillRim

                Row {
                    id: editQuickRow
                    anchors.centerIn: parent
                    spacing: 5
                    IconText { anchors.verticalCenter: parent.verticalCenter; text: "edit"; font.pixelSize: 12; color: drawer.ink }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        textFormat: Text.PlainText
                        text: "Edit Overview"
                        color: drawer.ink
                        font.family: "Adwaita Sans"
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                    }
                }

                MouseArea {
                    id: eqM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: settingsView.root.openNotchOverviewEditor()
                }
            }

            // Reload Shell Quick Action
            Rectangle {
                Layout.preferredWidth: Math.round(reloadQuickRow.implicitWidth) + 16
                Layout.preferredHeight: 28
                radius: 14
                color: rqM.containsMouse ? drawer.pillHover : drawer.pillBg
                border.width: 1
                border.color: drawer.pillRim

                Row {
                    id: reloadQuickRow
                    anchors.centerIn: parent
                    spacing: 5
                    IconText { anchors.verticalCenter: parent.verticalCenter; text: "\uE5D5"; font.pixelSize: 12; color: drawer.ink }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        textFormat: Text.PlainText
                        text: "Reload"
                        color: drawer.ink
                        font.family: "Adwaita Sans"
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                    }
                }

                MouseArea {
                    id: rqM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        settingsView.closeNotchForExternalAction()
                        Quickshell.reload(false)
                    }
                }
            }
        }

        // ════════════════════════════════════════════════════════════════
        // MASCOT
        // ════════════════════════════════════════════════════════════════
        Item {
            visible: settingsView.currentTab === "mascot"
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.verticalStretchFactor: 1

            SettingsCard {
                anchors.top: parent.top
                anchors.left: parent.left
                width: Math.min(parent.width, 334)
                height: voiceControls.implicitHeight + 48
                title: "COMPLETION VOICE"

                Loader {
                    id: voiceControls
                    Layout.fillWidth: true
                    Component.onCompleted: {
                        if (drawer.mascotStatusService)
                            setSource("../MascotVoiceSettings.qml", {
                                service: drawer.mascotStatusService,
                                drawer: settingsView.drawer
                            })
                    }
                }
            }

        }

        RowLayout {
            visible: settingsView.currentTab === "general"
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                spacing: 10

                SettingsCard {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    title: "NOTCH & VARIANT"
                    badge: settingsView.runningVariantId.toUpperCase()

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        Repeater {
                            model: [
                                { id: "v1", label: "V1 Island" },
                                { id: "v2", label: "V2 Strip" },
                                { id: "v3", label: "V3 Notch" }
                            ]
                            delegate: ChoicePill {
                                required property var modelData
                                Layout.fillWidth: true
                                label: modelData.label
                                active: settingsView.runningVariantId === modelData.id
                                lockDisabled: settingsView.switchingVariant || settingsView.runningVariantId === modelData.id
                                onTriggered: settingsView.switchBar(modelData.id)
                            }
                        }
                    }

                    ToggleTile {
                        Layout.fillWidth: true
                        title: "Hover Expand"
                        subtitle: "Automatically open notch drawer on pointer hover"
                        active: settingsView.root.notchExpandOnHover
                        onToggled: settingsView.root.notchExpandOnHover = !settingsView.root.notchExpandOnHover
                    }

                    ToggleTile {
                        Layout.fillWidth: true
                        title: "Pitch Black Override"
                        subtitle: settingsView.root.notchPitchBlack ? "Active (#020203 pitch-black cutout)" : "Off · Using Omarchy Rise bar theme"
                        active: settingsView.root.notchPitchBlack
                        onToggled: settingsView.root.notchPitchBlack = !settingsView.root.notchPitchBlack
                    }

                    Item { Layout.fillHeight: true; Layout.preferredWidth: 1 }
                }

                SettingsCard {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 112
                    title: "UNITS & CLOCK"

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        ChoicePill {
                            Layout.fillWidth: true
                            label: "Metric (°C · km/h)"
                            active: !settingsView.root.weatherImperial
                            onTriggered: settingsView.root.weatherImperial = false
                        }
                        ChoicePill {
                            Layout.fillWidth: true
                            label: "Imperial (°F · mph)"
                            active: settingsView.root.weatherImperial
                            onTriggered: settingsView.root.weatherImperial = true
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        ChoicePill {
                            Layout.fillWidth: true
                            label: "24-hour Clock"
                            active: !settingsView.root.clock12h
                            onTriggered: settingsView.root.clock12h = false
                        }
                        ChoicePill {
                            Layout.fillWidth: true
                            label: "12-hour AM/PM"
                            active: settingsView.root.clock12h
                            onTriggered: settingsView.root.clock12h = true
                        }
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                spacing: 10

                SettingsCard {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 68
                    title: "NOTCH POSITION"

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        ChoicePill {
                            Layout.fillWidth: true
                            label: "Top Edge"
                            active: settingsView.root.barPosition === "top"
                            onTriggered: settingsView.root.barPosition = "top"
                        }
                        ChoicePill {
                            Layout.fillWidth: true
                            label: "Bottom Edge"
                            active: settingsView.root.barPosition === "bottom"
                            onTriggered: settingsView.root.barPosition = "bottom"
                        }
                    }
                }

                SettingsCard {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    title: "THEME & WALLPAPER"

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        Repeater {
                            model: [
                                { id: "tanzaku",     label: "Tanzaku"     },
                                { id: "hearthstone", label: "Hearthstone" },
                                { id: "carousel",    label: "Carousel"    }
                            ]
                            delegate: ChoicePill {
                                required property var modelData
                                Layout.fillWidth: true
                                label: modelData.label
                                active: settingsView.root.pickerStyle === modelData.id
                                onTriggered: settingsView.root.pickerStyle = modelData.id
                            }
                        }
                    }
                    ActionTile {
                        Layout.fillWidth: true
                        title: "Open Theme & Wallpaper Picker"
                        subtitle: "Browse Omarchy themes & backgrounds"
                        glyph: "palette"
                        onTriggered: {
                            settingsView.closeNotchForExternalAction()
                            settingsView.root.toggleImagePicker("theme", settingsView.drawer.screen)
                        }
                    }

                    Item { Layout.fillHeight: true; Layout.preferredWidth: 1 }
                }
            }
        }

        // ════════════════════════════════════════════════════════════════
        // RISE & STYLE
        // ════════════════════════════════════════════════════════════════
        RowLayout {
            visible: settingsView.currentTab === "theme"
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                spacing: 10

                SettingsCard {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    title: "OMARCHY RISE THEME"
                    badge: settingsView.surfaceSummary

                    ToggleTile {
                        Layout.fillWidth: true
                        title: "Liquid Glass"
                        subtitle: "Translucent ArcDock tint + specular rim"
                        active: settingsView.root.styleLiquidGlass
                        onToggled: settingsView.root.styleLiquidGlass = !settingsView.root.styleLiquidGlass
                    }

                    ToggleTile {
                        Layout.fillWidth: true
                        title: "Dark Mode"
                        subtitle: "Syncs rise-dark / rise-light surface palette"
                        active: settingsView.root.styleDarkMode
                        onToggled: settingsView.root.styleDarkMode = !settingsView.root.styleDarkMode
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        ChoicePill {
                            Layout.fillWidth: true
                            label: settingsView.root.barBorderEnabled ? "Bar Border: On" : "Bar Border: Off"
                            active: settingsView.root.barBorderEnabled
                            onTriggered: settingsView.root.barBorderEnabled = !settingsView.root.barBorderEnabled
                        }
                        ChoicePill {
                            Layout.fillWidth: true
                            label: settingsView.root.panelTooltipBorderEnabled ? "Popup Border: On" : "Popup Border: Off"
                            active: settingsView.root.panelTooltipBorderEnabled
                            onTriggered: settingsView.root.panelTooltipBorderEnabled = !settingsView.root.panelTooltipBorderEnabled
                        }
                    }

                    ToggleTile {
                        Layout.fillWidth: true
                        title: "Pitch Black Override"
                        subtitle: "Force matte #020203 instead of Rise theme"
                        active: settingsView.root.notchPitchBlack
                        onToggled: settingsView.root.notchPitchBlack = !settingsView.root.notchPitchBlack
                    }

                    Item { Layout.fillHeight: true; Layout.preferredWidth: 1 }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                spacing: 10

                SettingsCard {
                    id: barAccentCard
                    Layout.fillWidth: true
                    Layout.preferredHeight: 158
                    title: "BAR ACCENT"
                    badge: settingsView.root.barColorLabel(settingsView.root.barColor)

                    property real pickerH: 0.0
                    property real pickerS: 1.0
                    property real pickerV: 1.0
                    property bool syncingFromTheme: false

                    function clamp01(v) { return Math.max(0, Math.min(1, v)) }

                    function toHexByte(v) {
                        var n = Math.max(0, Math.min(255, Math.round(v * 255)))
                        return (n < 16 ? "0" : "") + n.toString(16).toUpperCase()
                    }

                    function hsvToHex(h, s, v) {
                        var c = Qt.hsva(clamp01(h), clamp01(s), clamp01(v), 1.0)
                        return "#" + toHexByte(c.r) + toHexByte(c.g) + toHexByte(c.b)
                    }

                    function syncFromCurrent() {
                        syncingFromTheme = true
                        var c = settingsView.root.paletteColor(settingsView.root.barColor)
                        var h = c.hsvHue
                        if (isFinite(h) && h >= 0) pickerH = clamp01(h)
                        pickerS = isFinite(c.hsvSaturation) ? clamp01(c.hsvSaturation) : 0.0
                        pickerV = isFinite(c.hsvValue) ? clamp01(c.hsvValue) : 1.0
                        syncingFromTheme = false
                    }

                    function commitPicker() {
                        if (syncingFromTheme) return
                        var hex = hsvToHex(pickerH, pickerS, pickerV)
                        if (settingsView.root.barColor !== hex) {
                            settingsView.root.barColor = hex
                        }
                    }

                    Component.onCompleted: syncFromCurrent()

                    Connections {
                        target: settingsView.root
                        function onBarColorChanged() {
                            if (!svMouse.pressed && !hueMouse.pressed) {
                                barAccentCard.syncFromCurrent()
                            }
                        }
                    }

                    // 2D Saturation / Brightness Picker Canvas
                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 68

                        Rectangle {
                            id: svClip
                            anchors.fill: parent
                            radius: 8
                            clip: true
                            color: Qt.hsva(barAccentCard.pickerH, 1.0, 1.0, 1.0)
                            border.width: 1
                            border.color: drawer.cardBorder

                            // White -> transparent horizontal (Saturation)
                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: 1
                                radius: 7
                                gradient: Gradient {
                                    orientation: Gradient.Horizontal
                                    GradientStop { position: 0.0; color: "#FFFFFF" }
                                    GradientStop { position: 1.0; color: "transparent" }
                                }
                            }

                            // Transparent -> black vertical (Value)
                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: 1
                                radius: 7
                                gradient: Gradient {
                                    orientation: Gradient.Vertical
                                    GradientStop { position: 0.0; color: "transparent" }
                                    GradientStop { position: 1.0; color: "#000000" }
                                }
                            }

                            // Reticle thumb
                            Rectangle {
                                x: Math.max(0, Math.min(parent.width - width, barAccentCard.pickerS * parent.width - width / 2))
                                y: Math.max(0, Math.min(parent.height - height, (1.0 - barAccentCard.pickerV) * parent.height - height / 2))
                                width: 12
                                height: 12
                                radius: 6
                                color: Qt.hsva(barAccentCard.pickerH, barAccentCard.pickerS, barAccentCard.pickerV, 1.0)
                                border.width: 2
                                border.color: "#FFFFFF"

                                Rectangle {
                                    anchors.fill: parent
                                    anchors.margins: -1
                                    radius: 7
                                    color: "transparent"
                                    border.width: 1
                                    border.color: Qt.rgba(0, 0, 0, 0.45)
                                }
                            }
                        }

                        MouseArea {
                            id: svMouse
                            anchors.fill: parent
                            cursorShape: Qt.CrossCursor
                            function pickAt(mx, my) {
                                barAccentCard.pickerS = barAccentCard.clamp01(mx / Math.max(1, width))
                                barAccentCard.pickerV = barAccentCard.clamp01(1.0 - (my / Math.max(1, height)))
                                barAccentCard.commitPicker()
                            }
                            onPressed: function(mouse) { pickAt(mouse.x, mouse.y) }
                            onPositionChanged: function(mouse) { if (pressed) pickAt(mouse.x, mouse.y) }
                        }
                    }

                    // Rainbow Hue Slider
                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 16

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width
                            height: 12
                            radius: 6
                            border.width: 1
                            border.color: drawer.cardBorder
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0.000; color: "#FF0000" }
                                GradientStop { position: 0.167; color: "#FFFF00" }
                                GradientStop { position: 0.333; color: "#00FF00" }
                                GradientStop { position: 0.500; color: "#00FFFF" }
                                GradientStop { position: 0.667; color: "#0000FF" }
                                GradientStop { position: 0.833; color: "#FF00FF" }
                                GradientStop { position: 1.000; color: "#FF0000" }
                            }
                        }

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            x: Math.max(0, Math.min(parent.width - width, barAccentCard.pickerH * (parent.width - width)))
                            width: 14
                            height: 14
                            radius: 7
                            color: Qt.hsva(barAccentCard.pickerH, 1.0, 1.0, 1.0)
                            border.width: 2
                            border.color: "#FFFFFF"
                        }

                        MouseArea {
                            id: hueMouse
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            function pickHue(mx) {
                                barAccentCard.pickerH = barAccentCard.clamp01(mx / Math.max(1, width))
                                barAccentCard.commitPicker()
                            }
                            onPressed: function(mouse) { pickHue(mouse.x) }
                            onPositionChanged: function(mouse) { if (pressed) pickHue(mouse.x) }
                        }
                    }

                    // Bottom Row: Active Swatch + Hex Input + FG / Theme Reset
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Rectangle {
                            Layout.preferredWidth: 24
                            Layout.preferredHeight: 24
                            radius: 7
                            color: settingsView.root.paletteColor(settingsView.root.barColor)
                            border.width: 1
                            border.color: drawer.cardBorder
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 24
                            radius: 7
                            color: drawer.subtleBg
                            border.width: 1
                            border.color: hexInput.activeFocus ? drawer.accent : drawer.cardBorder

                            TextInput {
                                id: hexInput
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                verticalAlignment: TextInput.AlignVCenter
                                color: drawer.ink
                                selectionColor: drawer.accent
                                selectedTextColor: drawer.onAccent
                                font.family: settingsView.root.mono
                                font.pixelSize: 10
                                font.weight: Font.Medium
                                maximumLength: 7
                                text: {
                                    var c = settingsView.root.paletteColor(settingsView.root.barColor)
                                    return "#" + barAccentCard.toHexByte(c.r) + barAccentCard.toHexByte(c.g) + barAccentCard.toHexByte(c.b)
                                }
                                onEditingFinished: {
                                    var raw = String(text || "").trim().toUpperCase()
                                    if (raw.length === 6 && /^[0-9A-F]{6}$/.test(raw)) raw = "#" + raw
                                    if (/^#[0-9A-F]{6}$/.test(raw)) {
                                        settingsView.root.barColor = raw
                                        barAccentCard.syncFromCurrent()
                                    } else {
                                        var c = settingsView.root.paletteColor(settingsView.root.barColor)
                                        text = "#" + barAccentCard.toHexByte(c.r) + barAccentCard.toHexByte(c.g) + barAccentCard.toHexByte(c.b)
                                    }
                                }
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 34
                            Layout.preferredHeight: 24
                            radius: 7
                            readonly property bool isFg: settingsView.root.barColor === "foreground"
                            color: isFg ? drawer.accent : (fgResetMa.containsMouse ? drawer.pillHover : drawer.pillBg)
                            border.width: 1
                            border.color: isFg ? drawer.accent : drawer.cardBorder

                            Text {
                                anchors.centerIn: parent
                                textFormat: Text.PlainText
                                text: "FG"
                                color: parent.isFg ? drawer.onAccent : drawer.ink
                                font.family: settingsView.root.mono
                                font.pixelSize: 9
                                font.weight: Font.DemiBold
                            }

                            MouseArea {
                                id: fgResetMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: settingsView.root.barColor = "foreground"
                            }
                        }
                    }
                }

                SettingsCard {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 68
                    title: "WORKSPACE COUNT"

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        Repeater {
                            model: [
                                { id: "10",     label: "Persist 10" },
                                { id: "5",      label: "Persist 5"  },
                                { id: "active", label: "Active"     }
                            ]
                            delegate: ChoicePill {
                                required property var modelData
                                Layout.fillWidth: true
                                label: modelData.label
                                active: settingsView.root.workspaceMode === modelData.id
                                onTriggered: settingsView.root.workspaceMode = modelData.id
                            }
                        }
                    }
                }

                Item { Layout.fillHeight: true; Layout.preferredWidth: 1 }
            }
        }

        // ════════════════════════════════════════════════════════════════
        // POWER & SHELL UTILITIES
        // ════════════════════════════════════════════════════════════════
        RowLayout {
            visible: settingsView.currentTab === "power"
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10

            SettingsCard {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                title: "SESSION & POWER"

                GridLayout {
                    Layout.fillWidth: true
                    columns: 2
                    columnSpacing: 8
                    rowSpacing: 8

                    ActionTile {
                        Layout.fillWidth: true
                        title: "Lock Screen"
                        subtitle: "Hyprlock session lock"
                        glyph: "\uE897"
                        onTriggered: {
                            settingsView.closeNotchForExternalAction()
                            Quickshell.execDetached(["hyprlock"])
                        }
                    }

                    ActionTile {
                        Layout.fillWidth: true
                        title: "Suspend"
                        subtitle: "Sleep to RAM"
                        glyph: "bedtime"
                        onTriggered: {
                            settingsView.closeNotchForExternalAction()
                            Quickshell.execDetached(["systemctl", "suspend"])
                        }
                    }

                    ActionTile {
                        Layout.fillWidth: true
                        title: "Reboot"
                        subtitle: "Restart system"
                        glyph: "restart_alt"
                        onTriggered: {
                            settingsView.closeNotchForExternalAction()
                            Quickshell.execDetached(["systemctl", "reboot"])
                        }
                    }

                    ActionTile {
                        Layout.fillWidth: true
                        title: "Shut Down"
                        subtitle: "Power off computer"
                        glyph: "\uE8AC"
                        destructive: true
                        onTriggered: {
                            settingsView.closeNotchForExternalAction()
                            Quickshell.execDetached(["systemctl", "poweroff"])
                        }
                    }
                }

                Item { Layout.fillHeight: true; Layout.preferredWidth: 1 }
            }

            SettingsCard {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                title: "SHELL & PICKERS"

                ActionTile {
                    Layout.fillWidth: true
                    title: "Reload Quickshell"
                    subtitle: "Apply QML changes cleanly"
                    glyph: "\uE5D5"
                    onTriggered: {
                        settingsView.closeNotchForExternalAction()
                        Quickshell.reload(false)
                    }
                }

                ActionTile {
                    Layout.fillWidth: true
                    title: "Edit Overview Bento Grid"
                    subtitle: "Rearrange, resize & add Overview cards"
                    glyph: "dashboard_customize"
                    onTriggered: settingsView.root.openNotchOverviewEditor()
                }

                ActionTile {
                    Layout.fillWidth: true
                    title: "Open Theme & Wallpaper Picker"
                    subtitle: "Browse Omarchy themes & backgrounds"
                    glyph: "palette"
                    onTriggered: {
                        settingsView.closeNotchForExternalAction()
                        settingsView.root.toggleImagePicker("theme", settingsView.drawer.screen)
                    }
                }

                Item { Layout.fillHeight: true; Layout.preferredWidth: 1 }
            }
        }
    }
}
