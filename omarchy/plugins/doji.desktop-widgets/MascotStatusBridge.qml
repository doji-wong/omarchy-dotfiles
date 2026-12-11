import QtQuick
import Quickshell
import Quickshell.Io

// Shared per-agent live coding status bridge for Mascot desktop cards.
// Only runs agent-status-poller.py while at least one Mascot card is visible.
Item {
  id: root
  visible: false

  property bool active: false
  property string globalMood: "idle"
  property string globalAgent: "gemini"
  property string globalVerb: ""
  property var byAgent: ({})
  property int revision: 0

  readonly property string pollerPath: Qt.resolvedUrl("agent-status-poller.py").toString().replace(/^file:\/\//, "")

  function canonicalAgent(agentId) {
    var s = String(agentId || "").toLowerCase()
    if (s.indexOf("antigravity") >= 0 || s.indexOf("gemini") >= 0) return "gemini"
    if (s.indexOf("claude") >= 0) return "claude"
    if (s.indexOf("codex") >= 0) return "codex"
    if (s.indexOf("cursor") >= 0) return "cursor"
    if (s.indexOf("opencode") >= 0) return "opencode"
    if (s.indexOf("windsurf") >= 0) return "windsurf"
    if (s.indexOf("aider") >= 0) return "aider"
    return "gemini"
  }

  function moodFor(agentId) {
    void(root.revision)
    var key = canonicalAgent(agentId)
    var entry = root.byAgent && root.byAgent[key] ? root.byAgent[key] : null
    if (entry && entry.mood) {
      var m = String(entry.mood)
      if (m === "idle" || m === "working" || m === "waiting" || m === "done") return m
    }
    return "idle"
  }

  function verbFor(agentId) {
    void(root.revision)
    var key = canonicalAgent(agentId)
    var entry = root.byAgent && root.byAgent[key] ? root.byAgent[key] : null
    return entry && entry.verb ? String(entry.verb).slice(0, 24) : ""
  }

  Process {
    id: pollerProc
    running: root.active
    command: ["python3", "-u", root.pollerPath]

    stdout: SplitParser {
      onRead: function(data) {
        var line = String(data || "").trim()
        if (!line) return
        try {
          var obj = JSON.parse(line)
          if (!obj || typeof obj !== "object") return
          var gm = String(obj.mood || "idle")
          if (gm === "idle" || gm === "working" || gm === "waiting" || gm === "done") {
            root.globalMood = gm
          }
          if (obj.agent) root.globalAgent = String(obj.agent).slice(0, 24)
          root.globalVerb = String(obj.verb || "").slice(0, 24)
          if (obj.byAgent && typeof obj.byAgent === "object") {
            root.byAgent = obj.byAgent
          } else {
            var fallback = {}
            fallback[root.globalAgent] = { mood: root.globalMood, verb: root.globalVerb, tool: String(obj.tool || "").slice(0, 32) }
            root.byAgent = fallback
          }
          root.revision++
        } catch (e) {}
      }
    }

    onExited: {
      if (root.active) restartTimer.restart()
    }
  }

  Timer {
    id: restartTimer
    interval: 4000
    repeat: false
    onTriggered: {
      if (root.active && !pollerProc.running) pollerProc.running = true
    }
  }
}
