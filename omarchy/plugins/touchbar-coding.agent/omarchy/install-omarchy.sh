#!/bin/sh
# Install or uninstall the animated coding-agent mascot in Omarchy Rise Bar V3.
set -e

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
case "${1:-}" in
  ""|--uninstall) ;;
  *) echo "Usage: $0 [--uninstall]" >&2; exit 2 ;;
esac

python3 - "$SCRIPT_DIR" "${1:-}" <<'PY'
import pathlib
import re
import sys
import time

source = pathlib.Path(sys.argv[1])
uninstall = sys.argv[2] == "--uninstall"
v3 = pathlib.Path.home() / ".config/quickshell/bar/variants/V3"
modules = v3 / "modules"
slot = v3 / "BarSlot.qml"
drawer = modules / "NotchDrawer.qml"
settings = modules / "notch/NotchSettingsView.qml"
files = (
    "AgentMascotWidget.qml", "AgentStatusService.qml", "MascotRenderer.js",
    "agent-status-poller.py", "MascotSpeech.qml", "MascotVoiceSettings.qml",
    "assistant-voice.py",
)

height_original = """    readonly property int idleNotchWidth: Math.max(156, Math.min(410, Math.round(v3IdleContent.implicitWidth + 36)))
    readonly property int shellVisibleHeight: barSlot.root.notchExpanded
        ? barSlot.root.notchEffectiveHeight
        : barSlot.root.v2BarHeight"""
height_mascot = """    readonly property int idleNotchHeight: 38
    readonly property int idleNotchWidth: Math.max(176, Math.min(520, Math.round(v3IdleContent.implicitWidth + 52)))
    readonly property int shellVisibleHeight: barSlot.root.notchExpanded
        ? barSlot.root.notchEffectiveHeight
        : barSlot.idleNotchHeight"""
strip_height_anchor = '            anchors.bottom: barSlot.root.barPosition === "bottom" ? parent.bottom : undefined\n'
workspace_anchor = "                WorkspaceWidget {\n                    id: notchWorkspaces"
mascot = """                AgentMascotWidget {
                    id: notchMascot
                    root: barSlot.root
                    anchors.verticalCenter: parent.verticalCenter
                }

"""
drawer_anchor = "            sourceComponent: NotchDrawer {\n"
service_binding = "                mascotStatusService: notchMascot.statusService\n"
drawer_property = "    property var mascotStatusService: null\n"
tab_anchor = '                            { id: "power",'
mascot_tab = '                            { id: "mascot", label: "Mascot", glyph: "record_voice_over" },\n'
settings_anchor = '        RowLayout {\n            visible: settingsView.currentTab === "general"\n'
settings_card = """        Item {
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

"""


def insert(text, anchor, addition, path, *, after=False):
    if addition in text:
        return text
    if text.count(anchor) != 1:
        sys.exit(f"Error: could not locate a unique mascot integration point in {path}")
    replacement = anchor + addition if after else addition + anchor
    return text.replace(anchor, replacement, 1)


if not slot.is_file():
    sys.exit(f"Error: Omarchy Rise Bar V3 not found at {slot}")

patches = {}
for path in (slot, drawer, settings):
    if uninstall and not path.is_file():
        continue
    if not path.is_file():
        sys.exit(f"Error: Omarchy Rise Bar V3 file missing at {path}")
    original = path.read_text(encoding="utf-8")
    updated = original
    if path == slot:
        if uninstall:
            updated = updated.replace(service_binding, "", 1)
            updated = re.sub(
                r'\n\s*AgentMascotWidget\s*\{\s*\n\s*id:\s*notchMascot\s*\n\s*root:\s*barSlot\.root\s*\n\s*anchors\.verticalCenter:\s*parent\.verticalCenter\s*\n\s*\}\n',
                '\n', updated, count=1
            )
            updated = updated.replace(height_mascot, height_original, 1)
            updated = updated.replace("height: barSlot.idleNotchHeight", "height: barSlot.root.v2BarHeight")
        else:
            updated = updated.replace(height_original, height_mascot, 1)
            updated = updated.replace(
                strip_height_anchor + "            height: barSlot.root.v2BarHeight",
                strip_height_anchor + "            height: barSlot.idleNotchHeight", 1
            )
            if not re.search(r'AgentMascotWidget\s*\{\s*id:\s*notchMascot\b', updated):
                updated = insert(updated, workspace_anchor, mascot, path)
            updated = insert(updated, drawer_anchor, service_binding, path, after=True)
    elif path == drawer:
        updated = (updated.replace(drawer_property, "", 1) if uninstall
                   else insert(updated, "    property var screen: null\n", drawer_property, path, after=True))
    else:
        # Replace the earlier General card if a local preview installed it.
        updated = re.sub(
            r'(?m)^                SettingsCard \{\n'
            r'                    visible: !!drawer\.mascotStatusService\n'
            r'(?:(?!^                \}).*\n)*'
            r'^                \}\n\n',
            "", updated, count=1
        )
        updated = re.sub(
            r'(?m)^        (?:RowLayout|Item) \{\n'
            r'            visible: settingsView\.currentTab === "mascot"\n'
            r'(?:(?!^        \}).*\n)*'
            r'^        \}\n\n',
            "", updated, count=1
        )
        if uninstall:
            updated = updated.replace(mascot_tab, "", 1)
        else:
            updated = insert(updated, tab_anchor, mascot_tab, path)
            updated = insert(updated, settings_anchor, settings_card, path)

    if updated != original:
        patches[path] = (original, updated)

if not uninstall:
    for name in files:
        link = modules / name
        if link.exists() and not link.is_symlink():
            sys.exit(f"Error: refusing to replace a regular file at {link}")
    for name in files:
        link = modules / name
        target = source / name
        if link.is_symlink() and link.readlink() == target:
            continue
        link.unlink(missing_ok=True)
        link.symlink_to(target)
    prefs = pathlib.Path.home() / ".cache/quickshell_notch_mascot_prefs.json"
    prefs.parent.mkdir(parents=True, exist_ok=True)
    try:
        with prefs.open("x", encoding="utf-8") as handle:
            handle.write('{"mascotStyle":"auto"}\n')
    except FileExistsError:
        pass

# Remove the two links created by older versions of the voice settings.
for name in ("MascotCalls.qml", "mascot-calls"):
    link = modules / name
    if link.is_symlink() and link.readlink() == source / name:
        link.unlink()

for path, (original, updated) in patches.items():
    backup = path.with_name(f"{path.name}.bak.{time.time_ns()}")
    backup.write_text(original, encoding="utf-8")
    path.write_text(updated, encoding="utf-8")
    print(f"Updated {path.name} (backup: {backup.name})")

if uninstall:
    for name in files:
        link = modules / name
        if link.is_symlink():
            link.unlink()
    print("Uninstalled Omarchy Rise Bar V3 mascot.")
else:
    print(f"Installed Omarchy Rise Bar V3 mascot modules into {modules}")
PY
