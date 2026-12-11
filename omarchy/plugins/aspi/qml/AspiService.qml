import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Commons

// Background Omarchy Shell service owning the local Aspi daemon lifecycle,
// SSE cursor event stream, IPC endpoints, and floating overlay surfaces.
Item {
  id: serviceRoot

  property var shell: null
  property var manifest: null

  readonly property string home: Quickshell.env("HOME")
  readonly property string tmpDir: (Quickshell.env("TMPDIR") || "/tmp").replace(/\/$/, "")
  readonly property string manifestPath: tmpDir + "/aspi/runtime-manifest.json"
  readonly property string pluginDir: (manifest && manifest.__sourceDir) ? String(manifest.__sourceDir) : (home + "/.config/omarchy/plugins/aspi")

  property string baseURL: ""
  property bool daemonReady: false
  property bool activeRun: false
  property string lastSummary: ""
  property var lastSteps: []
  property var lastWarnings: []
  property var recentRuns: []

  // Streaming runs started from the panel (command pill, follow-ups, control panel).
  property int runSerial: 0
  property int bubbleRunSerial: 0      // newest panel run owns the answer bubble
  property int panelRunsInFlight: 0
  property string currentTierLabel: ""
  property var settingsData: ({})
  property var voiceStatusData: ({})
  property var bootstrapData: ({})
  property var windowsData: []
  property string selectedWindowId: ""

  // Live cursor overlay state driven by SSE /v1/cursor/events
  property bool cursorVisible: false
  property bool cursorFailed: false
  property real cursorX: 0
  property real cursorY: 0
  property string cursorGlyph: "arrow"
  property string cursorColor: "#FF6A00"
  property string cursorName: "Aspi"
  property string cursorStatus: ""

  // Last known real pointer position in global Hyprland logical coordinates
  property real lastPointerX: -1
  property real lastPointerY: -1
  property bool hasLastPointer: false

  function screenForMonitorName(name) {
    var screens = Quickshell.screens
    for (var i = 0; i < screens.length; i++) {
      if (screens[i].name === name) return screens[i]
    }
    return null
  }

  function monitorLogicalBounds(m) {
    var scr = m ? screenForMonitorName(m.name) : null
    var scale = (m && m.scale && m.scale > 0) ? Number(m.scale) : 1.0
    var transform = (m && m.lastIpcObject && m.lastIpcObject.transform !== undefined)
      ? Number(m.lastIpcObject.transform)
      : 0
    var rotated = (transform % 2) === 1
    var rawW = m ? (rotated ? Number(m.height) : Number(m.width)) : 0
    var rawH = m ? (rotated ? Number(m.width) : Number(m.height)) : 0
    var lw = (scr && scr.width > 0) ? Number(scr.width) : (rawW / scale)
    var lh = (scr && scr.height > 0) ? Number(scr.height) : (rawH / scale)
    return {
      x: m ? Number(m.x || 0) : 0,
      y: m ? Number(m.y || 0) : 0,
      width: lw > 0 ? lw : 1920,
      height: lh > 0 ? lh : 1080,
      screen: scr
    }
  }

  // Maps global Hyprland logical cursor coordinates (gx, gy) onto the matching
  // Quickshell screen + screen-local coordinates, accounting for rotated/scaled monitors.
  function resolveCursorTarget(globalX, globalY) {
    var gx = Number(globalX)
    var gy = Number(globalY)
    if (!isFinite(gx) || !isFinite(gy) || (gx < 0 && gy < 0)) {
      return { matched: false, screen: null, localX: -1, localY: -1 }
    }
    var monitors = Hyprland.monitors.values
    var bestNearest = null
    var bestDistSq = Infinity
    for (var i = 0; i < monitors.length; i++) {
      var b = monitorLogicalBounds(monitors[i])
      if (gx >= b.x && gx < b.x + b.width && gy >= b.y && gy < b.y + b.height) {
        return {
          matched: true,
          screen: b.screen,
          localX: gx - b.x,
          localY: gy - b.y
        }
      }
      var cx = Math.max(b.x, Math.min(gx, b.x + b.width))
      var cy = Math.max(b.y, Math.min(gy, b.y + b.height))
      var dx = gx - cx
      var dy = gy - cy
      var distSq = dx * dx + dy * dy
      if (distSq < bestDistSq) {
        bestDistSq = distSq
        bestNearest = {
          matched: true,
          screen: b.screen,
          localX: Math.max(0, Math.min(b.width, gx - b.x)),
          localY: Math.max(0, Math.min(b.height, gy - b.y))
        }
      }
    }
    if (bestNearest) return bestNearest
    var fallbackScreen = Quickshell.screens.length > 0 ? Quickshell.screens[0] : null
    return { matched: true, screen: fallbackScreen, localX: gx, localY: gy }
  }

  function recordPointer(gx, gy) {
    if (isFinite(gx) && isFinite(gy)) {
      lastPointerX = gx
      lastPointerY = gy
      hasLastPointer = true
    }
  }

  // Highlight frame overlay state
  property bool highlightVisible: false
  property real highlightX: 0
  property real highlightY: 0
  property real highlightW: 0
  property real highlightH: 0

  signal controlPanelRequested()

  function readManifestText(raw) {
    var text = String(raw || "").trim()
    if (!text) return
    try {
      var parsed = JSON.parse(text)
      if (parsed && parsed.baseURL) {
        var nextUrl = String(parsed.baseURL).replace(/\/$/, "")
        probeHealthAndConnect(nextUrl)
      }
    } catch (e) {}
  }

  function probeHealthAndConnect(candidateUrl) {
    var xhr = new XMLHttpRequest()
    xhr.open("GET", candidateUrl + "/health")
    xhr.onreadystatechange = function() {
      if (xhr.readyState !== XMLHttpRequest.DONE) return
      if (xhr.status === 200) {
        if (candidateUrl !== baseURL || !daemonReady) {
          baseURL = candidateUrl
          daemonReady = true
          reconnectSse()
          refreshAll()
        }
      } else {
        // Stale runtime-manifest.json from a previous process: start a fresh daemon.
        baseURL = ""
        daemonReady = false
        ensureDaemonStarted()
      }
    }
    xhr.send()
  }

  function ensureDaemonStarted() {
    if (daemonReady && baseURL) return
    if (!daemonProc.running) {
      daemonProc.command = ["python3", "-m", "aspi_linux"]
      daemonProc.workingDirectory = pluginDir
      daemonProc.running = true
    }
  }

  function reconnectSse() {
    if (!baseURL) return
    if (sseProc.running) sseProc.running = false
    sseProc.command = ["curl", "-sN", "--no-buffer", baseURL + "/v1/cursor/events"]
    sseProc.running = true
  }

  function handleCursorEventLine(line) {
    var trimmed = String(line || "").trim()
    if (trimmed.indexOf("data:") !== 0) return
    var jsonStr = trimmed.slice(5).trim()
    if (!jsonStr) return
    try {
      var ev = JSON.parse(jsonStr)
      applyCursorEvent(ev)
    } catch (e) {}
  }

  function applyCursorEvent(ev) {
    if (!ev || !ev.type) return
    if (ev.type === "snapshot") return

    if (ev.color) cursorColor = String(ev.color)
    if (ev.name) cursorName = String(ev.name)
    if (ev.x !== undefined && ev.x !== null) cursorX = Number(ev.x)
    if (ev.y !== undefined && ev.y !== null) cursorY = Number(ev.y)
    if (ev.glyph) cursorGlyph = String(ev.glyph)

    if (ev.type === "begin_run") {
      activeRun = true
      cursorFailed = false
      if ((ev.x === undefined || ev.x === null || ev.y === undefined || ev.y === null) && hasLastPointer) {
        cursorX = lastPointerX
        cursorY = lastPointerY
      }
      cursorVisible = true
      cursorStatus = String(ev.label || "Thinking...")
    } else if (ev.type === "thinking" || ev.type === "status_label") {
      cursorFailed = false
      cursorVisible = true
      if (ev.label !== undefined) cursorStatus = String(ev.label)
    } else if (ev.type === "move_to" || ev.type === "click" || ev.type === "type" || ev.type === "keycap" || ev.type === "scroll" || ev.type === "drag") {
      cursorFailed = false
      cursorVisible = true
      if (ev.label) cursorStatus = String(ev.label)
      if (ev.type === "keycap" && ev.key) cursorStatus = "Key: " + String(ev.key)
    } else if (ev.type === "highlight") {
      cursorFailed = false
      cursorVisible = true
      if (ev.frame) {
        highlightX = Number(ev.frame.x || 0)
        highlightY = Number(ev.frame.y || 0)
        highlightW = Number(ev.frame.width || 0)
        highlightH = Number(ev.frame.height || 0)
        highlightVisible = true
        highlightHideTimer.interval = Math.max(600, Math.round(Number(ev.holdSeconds || 1.2) * 1000))
        highlightHideTimer.restart()
      }
      if (!activeRun) {
        cursorIdleHideTimer.interval = Math.max(900, Math.round(Number(ev.holdSeconds || 1.2) * 1000))
        cursorIdleHideTimer.restart()
      }
    } else if (ev.type === "failure") {
      cursorFailed = true
      cursorVisible = true
      cursorStatus = String(ev.label || "Action failed")
      cursorIdleHideTimer.interval = Math.max(2500, Math.round(Number(ev.holdSeconds || 4.0) * 1000))
      cursorIdleHideTimer.restart()
    } else if (ev.type === "finish_run") {
      if (panelRunsInFlight === 0) activeRun = false
      if (!cursorFailed) {
        cursorVisible = false
        cursorStatus = ""
      }
      // Runs started from the panel present their own answer from the stream; only show
      // summaries here for runs started elsewhere (HTTP/MCP clients, the web control page).
      if (panelRunsInFlight === 0 && ev.summary && String(ev.summary).trim().length > 0) {
        answerBubble.present(String(ev.summary), ev.ok ? "Aspi" : "Aspi (Attention)")
      }
      if (ev.suggestedActions && ev.suggestedActions.length > 0) {
        followUpPanel.present(ev.suggestedActions, String(ev.summary || ""))
      }
    }
  }

  function httpJson(method, path, bodyObj, callback) {
    if (!baseURL) {
      ensureDaemonStarted()
      return
    }
    var xhr = new XMLHttpRequest()
    xhr.open(method, baseURL + path)
    if (bodyObj !== null && bodyObj !== undefined) {
      xhr.setRequestHeader("Content-Type", "application/json")
    }
    xhr.onreadystatechange = function() {
      if (xhr.readyState === XMLHttpRequest.DONE) {
        if (xhr.status === 0) {
          daemonReady = false
          baseURL = ""
          ensureDaemonStarted()
          if (callback) callback(0, null)
          return
        }
        var parsed = null
        try { parsed = JSON.parse(xhr.responseText || "{}") } catch (e) {}
        if (callback) callback(xhr.status, parsed)
      }
    }
    xhr.send(bodyObj !== null && bodyObj !== undefined ? JSON.stringify(bodyObj) : null)
  }

  function refreshAll() {
    if (!baseURL) return
    httpJson("GET", "/v1/bootstrap", null, function(st, data) {
      if (st === 200 && data) bootstrapData = data
    })
    httpJson("GET", "/v1/agent/settings", null, function(st, data) {
      if (st === 200 && data) {
        settingsData = data
        if (data.ttsStatus) voiceStatusData = data.ttsStatus
      }
    })
    httpJson("GET", "/v1/voice/status", null, function(st, data) {
      if (st === 200 && data) voiceStatusData = data
    })
    httpJson("POST", "/v1/list_windows", { app: "" }, function(st, data) {
      if (st === 200 && data && data.windows) windowsData = data.windows
    })
    httpJson("GET", "/v1/agent/sessions", null, function(st, data) {
      if (st === 200 && data && data.recentRuns) recentRuns = data.recentRuns
    })
  }

  function tierLabel(tier) {
    if (tier === "instant") return "Instant"
    if (tier === "learned") return "Learned"
    if (tier === "offline_local") return "Offline Local"
    if (tier === "answer") return "Answer"
    if (tier === "quick") return "Quick task"
    if (tier === "task") return "Task"
    return ""
  }

  function streamStatusLine() {
    var parts = []
    if (currentTierLabel) parts.push(currentTierLabel)
    if (cursorStatus) parts.push(cursorStatus)
    return parts.length > 0 ? parts.join(" · ") : "Thinking..."
  }

  onCursorStatusChanged: {
    if (answerBubble.busy) answerBubble.updateStream(null, streamStatusLine())
  }

  function submitPrompt(promptText) {
    var trimmed = String(promptText || "").trim()
    if (!trimmed || !baseURL) return
    runSerial += 1
    var serial = runSerial
    bubbleRunSerial = serial
    panelRunsInFlight += 1
    activeRun = true
    lastSummary = "Running: " + trimmed
    currentTierLabel = ""
    answerBubble.beginStream("Aspi", "Thinking...")

    var body = JSON.stringify({ prompt: trimmed, selectedWindow: selectedWindowId || null })
    // One curl per run, so a follow-up never cuts off an answer that is still streaming.
    var proc = askProcComponent.createObject(serviceRoot, { serial: serial })
    proc.command = [
      "curl", "-sN", "--no-buffer", "-X", "POST",
      "-H", "Content-Type: application/json",
      "--data-binary", body,
      baseURL + "/v1/agent/ask"
    ]
    proc.running = true
  }

  function handleAskLine(proc, line) {
    var trimmed = String(line || "").trim()
    if (trimmed.indexOf("data:") !== 0) return
    var ev = null
    try { ev = JSON.parse(trimmed.slice(5).trim()) } catch (e) { return }
    if (!ev || !ev.type) return
    var owner = proc.serial === bubbleRunSerial

    if (ev.type === "start") {
      if (owner) {
        currentTierLabel = tierLabel(String(ev.tier || ""))
        answerBubble.updateStream(null, streamStatusLine())
      }
    } else if (ev.type === "delta") {
      if (owner) answerBubble.updateStream(String(ev.text || ""), streamStatusLine())
    } else if (ev.type === "done") {
      proc.gotDone = true
      applyRunResult(proc.serial, ev.result || {})
    }
  }

  function applyRunResult(serial, data) {
    lastSummary = String(data.summary || "")
    lastSteps = data.steps || []
    lastWarnings = data.warnings || []
    var title = data.ok ? "Aspi" : "Aspi (Error)"
    if (serial === bubbleRunSerial) {
      answerBubble.finishStream(lastSummary, title, !data.ok)
    } else if (!answerBubble.busy && lastSummary) {
      answerBubble.present(lastSummary, title, !data.ok)
    }
  }

  function finishAskProc(proc) {
    panelRunsInFlight = Math.max(0, panelRunsInFlight - 1)
    if (panelRunsInFlight === 0) activeRun = false
    if (!proc.gotDone) {
      if (proc.serial === bubbleRunSerial) {
        answerBubble.finishStream("Lost the connection to Aspi before the answer arrived.", "Aspi (Error)")
      }
      lastSummary = "Lost the connection to Aspi."
    }
    refreshAll()
    Qt.callLater(function() { proc.destroy() })
  }

  function cancelActiveRun() {
    if (!baseURL) return
    httpJson("POST", "/v1/agent/cancel", {}, function(st, data) {
      activeRun = false
      if (data && data.summary) lastSummary = String(data.summary)
    })
  }

  function resetSessions() {
    if (!baseURL) return
    httpJson("POST", "/v1/agent/sessions/reset", {}, function() {
      recentRuns = []
      lastSummary = "Started a fresh Cowork session."
    })
  }

  function highlightWindow(windowId) {
    if (!baseURL || !windowId) return
    httpJson("POST", "/v1/highlight_window", { window: windowId }, null)
  }

  function saveSettings(patch, cb) {
    if (!baseURL) return
    httpJson("POST", "/v1/agent/settings", patch, function(st, data) {
      if (st === 200 && data) {
        settingsData = data
        if (data.ttsStatus) voiceStatusData = data.ttsStatus
      }
      if (cb) cb(st === 200, data)
    })
  }

  function testVoice(sampleText, cb) {
    if (!baseURL) return
    var payload = sampleText ? { text: String(sampleText) } : {}
    httpJson("POST", "/v1/voice/test", payload, function(st, data) {
      if (st === 200 && data && data.status) voiceStatusData = data.status
      if (cb) cb(st === 200 && data && !!data.ok, data)
    })
  }

  function stopVoice() {
    if (!baseURL) return
    httpJson("POST", "/v1/voice/stop", {}, null)
  }

  function toggleMiniCommand() {
    if (miniCommand.shown) {
      miniCommand.close()
      return
    }
    if (cursorPosProc.running) return
    cursorPosProc.command = ["hyprctl", "cursorpos", "-j"]
    cursorPosProc.running = true
  }

  function openControlPanel() {
    refreshAll()
    controlPanelRequested()
    controlPanel.open("{}")
  }

  function openWebControl() {
    if (!baseURL) return
    Quickshell.execDetached(["xdg-open", baseURL + "/control"])
  }

  IpcHandler {
    target: "aspi"

    function toggleMini(): void {
      serviceRoot.toggleMiniCommand()
    }

    function openControl(): void {
      serviceRoot.openControlPanel()
    }

    function runPrompt(prompt: string): void {
      serviceRoot.submitPrompt(prompt)
    }

    function cancelRun(): void {
      serviceRoot.cancelActiveRun()
    }
  }

  FileView {
    id: manifestFile
    path: serviceRoot.manifestPath
    watchChanges: true
    printErrors: false
    onLoaded: serviceRoot.readManifestText(text())
    onFileChanged: reload()
  }

  Process {
    id: daemonProc
    running: false
    onExited: function() {
      daemonReady = false
      daemonRestartTimer.restart()
    }
  }

  Timer {
    id: daemonRestartTimer
    interval: 2500
    // Prefer an already-running daemon (e.g. one started by script/start.sh) over
    // spawning a duplicate; probeHealthAndConnect starts one only if the manifest is stale.
    onTriggered: {
      serviceRoot.baseURL = ""
      manifestFile.reload()
    }
  }

  Component {
    id: askProcComponent

    Process {
      id: askProc
      property int serial: 0
      property bool gotDone: false
      running: false
      stdout: SplitParser {
        onRead: data => serviceRoot.handleAskLine(askProc, data)
      }
      onExited: serviceRoot.finishAskProc(askProc)
    }
  }

  Process {
    id: sseProc
    running: false
    stdout: SplitParser {
      onRead: data => serviceRoot.handleCursorEventLine(data)
    }
    onExited: {
      if (serviceRoot.baseURL) sseReconnectTimer.restart()
    }
  }

  Timer {
    id: sseReconnectTimer
    interval: 2000
    onTriggered: serviceRoot.reconnectSse()
  }

  Process {
    id: cursorPosProc
    stdout: StdioCollector {
      onStreamFinished: {
        var cx = -1
        var cy = -1
        try {
          var pos = JSON.parse(text || "{}")
          if (pos && pos.x !== undefined && pos.y !== undefined) {
            cx = Number(pos.x)
            cy = Number(pos.y)
            serviceRoot.recordPointer(cx, cy)
          }
        } catch (e) {}
        miniCommand.openNearCursor(cx, cy)
      }
    }
  }

  Timer {
    id: thinkingFollowTimer
    interval: 60
    running: serviceRoot.cursorVisible && serviceRoot.activeRun && serviceRoot.cursorGlyph === "spinner"
    repeat: true
    onTriggered: {
      if (!thinkingCursorProc.running) {
        thinkingCursorProc.command = ["hyprctl", "cursorpos", "-j"]
        thinkingCursorProc.running = true
      }
    }
  }

  Process {
    id: thinkingCursorProc
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          var pos = JSON.parse(text || "{}")
          if (pos && pos.x !== undefined && pos.y !== undefined) {
            var gx = Number(pos.x)
            var gy = Number(pos.y)
            serviceRoot.recordPointer(gx, gy)
            serviceRoot.cursorX = gx
            serviceRoot.cursorY = gy
          }
        } catch (e) {}
      }
    }
  }

  Timer {
    id: highlightHideTimer
    interval: 1200
    onTriggered: serviceRoot.highlightVisible = false
  }

  Timer {
    id: cursorIdleHideTimer
    interval: 1500
    onTriggered: {
      if (!serviceRoot.activeRun) {
        serviceRoot.cursorVisible = false
        serviceRoot.cursorFailed = false
        serviceRoot.cursorStatus = ""
      }
    }
  }

  Timer {
    id: bootEnsureTimer
    interval: 600
    running: true
    onTriggered: {
      manifestFile.reload()
      if (!serviceRoot.baseURL) serviceRoot.ensureDaemonStarted()
    }
  }

  // Watchdog: the daemon rewrites runtime-manifest.json via an atomic rename, which
  // drops FileView's inotify watch. Re-read the manifest whenever we're disconnected
  // so a restarted daemon (new port) is picked up instead of leaving the cursor dead.
  Timer {
    id: connectionWatchdog
    interval: 3000
    repeat: true
    running: true
    onTriggered: {
      if (serviceRoot.daemonReady && serviceRoot.baseURL && sseProc.running) return
      manifestFile.reload()
      if (!serviceRoot.baseURL) serviceRoot.ensureDaemonStarted()
    }
  }

  AspiCursorOverlay {
    service: serviceRoot
  }

  AspiMiniCommand {
    id: miniCommand
    service: serviceRoot
  }

  AspiAnswerBubble {
    id: answerBubble
    service: serviceRoot
  }

  AspiControlPanel {
    id: controlPanel
    shell: serviceRoot.shell
    manifest: serviceRoot.manifest
    service: serviceRoot
  }
}
