import QtQuick
import Quickshell
import "../" as Widgets

ShellRoot {
    FloatingWindow {
        id: window
        visible: true
        implicitWidth: 400
        implicitHeight: 230
        Widgets.AiUsageWidget {
            id: widget
            anchors.centerIn: parent
            activeTool: "claude"
            inkColor: "white"
            authedAgents: [{id: "claude", name: "Claude", sessionPercent: 42,
                weeklyPercent: 38, todayTokens: 1000, todayPrompts: 3,
                sessionLimit: {percent: 42}, weeklyLimit: {percent: 38}}]
        }
    }
    function loaders(item, result) {
        if (String(item.objectName || "").indexOf("ai-") === 0) result.push(item)
        var children = item.children || []
        for (var i = 0; i < children.length; i++) loaders(children[i], result)
        return result
    }
    function fail(message) { console.error("SMOKE FAIL: " + message); Qt.exit(1) }
    Timer {
        property int step: 0
        property var modes: ["hero", "ring", "stack", "mascot", "overview", "hero"]
        interval: 150
        repeat: true
        running: true
        onTriggered: {
            var list = loaders(widget, [])
            if (list.length !== 4) { fail("expected four loaders, got " + list.length); return }
            var loaded = list.filter(function(loader) { return loader.item !== null })
            if (step <= modes.length) {
                if (loaded.length !== 1) { fail("expected one loaded view in " + widget.aiMode); return }
                var expected = widget.aiMode === "overview" ? "stack" : widget.aiMode
                if (loaded[0].objectName !== "ai-" + expected + "-loader") { fail("wrong display tree"); return }
                widget.repaintCanvases()
                widget.displayMode = widget.displayMode === "used" ? "left" : "used"
                widget.useBrandColors = !widget.useBrandColors
                if (step < modes.length) widget.aiMode = modes[step]
                else widget.visible = false
            } else if (step === modes.length + 1) {
                if (loaded.length !== 0) { fail("hidden widget retained display trees"); return }
                widget.visible = true
            } else {
                if (loaded.length !== 1) { fail("view did not restore"); return }
                console.log("AI mode smoke test passed")
                Qt.quit()
            }
            step++
        }
    }
}
