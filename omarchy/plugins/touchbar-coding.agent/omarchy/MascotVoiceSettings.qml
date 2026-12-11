pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

ColumnLayout {
    id: settings

    required property var service
    required property var drawer
    property bool editingPhrase: false
    property string previewVoiceKey: service?.completionVoiceAgents?.[0]?.key ?? ""

    spacing: 6
    enabled: service?.mascotPrefsLoaded ?? false
    palette.windowText: drawer.ink
    palette.text: drawer.ink
    palette.buttonText: drawer.ink
    palette.base: drawer.subtleBg
    palette.button: drawer.pillBg
    palette.highlight: drawer.accent
    palette.highlightedText: drawer.onAccent

    function commitPhrase() {
        service.setCompletionPhrase(phrase.text)
        phrase.text = service.completionPhrase
    }

    Switch {
        id: completionSwitch
        text: "Speak when an agent finishes"
        checked: settings.service?.completionVoiceEnabled ?? false
        Layout.fillWidth: true
        implicitHeight: 30
        spacing: 8
        indicator: Rectangle {
            x: 0
            anchors.verticalCenter: parent.verticalCenter
            width: 32
            height: 18
            radius: 9
            color: completionSwitch.checked ? settings.drawer.accent : settings.drawer.pillBg
            border.color: completionSwitch.activeFocus ? settings.drawer.accent : settings.drawer.pillRim

            Rectangle {
                width: 14
                height: 14
                radius: 7
                anchors.verticalCenter: parent.verticalCenter
                x: completionSwitch.checked ? parent.width - width - 2 : 2
                color: completionSwitch.checked ? settings.drawer.onAccent : settings.drawer.ink
            }
        }
        contentItem: Text {
            leftPadding: completionSwitch.indicator.width + completionSwitch.spacing
            text: completionSwitch.text
            textFormat: Text.PlainText
            verticalAlignment: Text.AlignVCenter
            color: settings.drawer.ink
            font.pixelSize: 12
        }
        onToggled: settings.service.setCompletionVoiceEnabled(checked)
    }

    TextField {
        id: phrase
        Layout.fillWidth: true
        text: settings.service?.completionPhrase ?? ""
        maximumLength: 120
        selectByMouse: true
        placeholderText: settings.service?.defaultCompletionPhrase ?? ""
        implicitHeight: 30
        color: settings.drawer.ink
        font.pixelSize: 12
        background: Rectangle {
            radius: 8
            color: settings.drawer.subtleBg
            border.color: phrase.activeFocus ? settings.drawer.accent : settings.drawer.pillRim
        }
        Accessible.name: "Completion phrase"
        onEditingFinished: if (settings.service) settings.commitPhrase()
        onActiveFocusChanged: {
            if (activeFocus || settings.editingPhrase)
                settings.drawer.root.notchKeyboardInputActive = activeFocus
            settings.editingPhrase = activeFocus
        }
        Keys.onEscapePressed: {
            text = settings.service.completionPhrase
            focus = false
        }
        onAccepted: focus = false
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 5

        ButtonGroup { id: previewVoices }

        Repeater {
            model: settings.service?.completionVoiceAgents ?? []

            delegate: VoiceOption {
                required property var modelData

                text: modelData.label
                checked: settings.previewVoiceKey === modelData.key
                ButtonGroup.group: previewVoices
                onClicked: settings.previewVoiceKey = modelData.key
            }
        }
    }

    Button {
        id: previewButton
        Layout.alignment: Qt.AlignRight
        text: "Preview"
        implicitHeight: 30
        implicitWidth: 72
        enabled: !!previewVoices.checkedButton
            && (settings.service?.completionVoiceAvailable ?? false) && !settings.service.completionVoiceBusy
        contentItem: Text {
            text: previewButton.text
            textFormat: Text.PlainText
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            color: previewButton.enabled ? settings.drawer.ink : settings.drawer.muted
            font.pixelSize: 12
        }
        background: Rectangle {
            radius: 8
            color: previewButton.hovered ? settings.drawer.pillHover : settings.drawer.pillBg
            border.color: previewButton.activeFocus ? settings.drawer.accent : settings.drawer.pillRim
        }
        onClicked: {
            settings.commitPhrase()
            settings.service.previewCompletionVoice(settings.previewVoiceKey)
        }
    }

    Text {
        Layout.fillWidth: true
        visible: text !== ""
        text: settings.service?.completionVoiceMessage ?? ""
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        color: settings.drawer.muted
        font.pixelSize: 11
    }

    component VoiceOption: RadioButton {
        id: option
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        implicitHeight: 30
        padding: 4
        indicator: null

        contentItem: Text {
            text: option.text
            textFormat: Text.PlainText
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            color: option.checked ? settings.drawer.onAccent : settings.drawer.ink
            font.pixelSize: 11
            elide: Text.ElideRight
        }

        background: Rectangle {
            radius: 8
            color: option.checked ? settings.drawer.accent
                : (option.hovered ? settings.drawer.pillHover : settings.drawer.pillBg)
            border.color: option.activeFocus ? settings.drawer.ink : settings.drawer.pillRim
        }
    }

    Component.onDestruction: {
        if (editingPhrase) drawer.root.notchKeyboardInputActive = false
    }
}
