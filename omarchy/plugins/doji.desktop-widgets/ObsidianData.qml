import QtQuick
import Quickshell
import Quickshell.Io

Item {
  id: root
  visible: false

  readonly property string home: Quickshell.env("HOME") || ""
  readonly property string bridgePath: home + "/.config/omarchy/plugins/doji.desktop-widgets/obsidian_bridge.py"

  // Configured by DesktopWidgets.qml state
  property bool active: false
  property string configuredVaultPath: ""
  property string pinnedNotePath: "Inbox.md"
  property string captureTargetPath: "Inbox.md"

  // Exposed reactive state
  property var vaults: []
  property string activeVaultPath: ""
  property string activeVaultName: "Obsidian"
  property int vaultNoteCount: 0
  property var recentNotes: []

  property string activeNoteRelPath: ""
  property string activeNoteName: ""
  property string activeNoteTitle: ""
  property string activeNoteContent: ""
  property string activeNotePreview: ""
  property var activeNoteBodyLines: []
  property var activeNoteTags: []
  property var activeNoteTasks: []
  property int activeNoteOpenTasks: 0
  property int activeNoteDoneTasks: 0
  property bool activeNoteExists: false
  property string activeNoteDateText: ""
  property string activeNoteTimeText: ""

  // Daily pins: a pinned path containing {{date}} (e.g. "to-do/{{date}}.md") follows the
  // calendar. When today's note is missing, the latest earlier one is shown as stale.
  readonly property bool isDailyPin: String(pinnedNotePath || "").indexOf("{{date}}") >= 0
  property bool dailyMode: false
  property bool dailyStale: false
  property string dailySourceDate: ""   // ISO date of the note being shown

  // Daily "update your tasks" prompt: asks once a day when today's note isn't started,
  // then again every 3 hours until it is. Remembered across shell restarts.
  readonly property string askStatePath: home + "/.local/state/omarchy/desktop-widgets-daily-ask.json"
  readonly property real askRepeatMs: 3 * 60 * 60 * 1000
  property bool _askStateLoaded: false
  property string _askDate: ""
  property real _askAt: 0

  property bool loading: false
  property bool saving: false
  property string errorText: ""
  property string statusToast: ""

  signal vaultsUpdated()
  signal noteLoaded()
  signal captureSucceeded(string targetRelPath)

  Timer {
    id: toastClearTimer
    interval: 2200
    repeat: false
    onTriggered: root.statusToast = ""
  }

  function showToast(msg) {
    root.statusToast = String(msg || "")
    toastClearTimer.restart()
  }

  // Periodic background sync (every 60 seconds when visible) so external edits in Obsidian appear live
  Timer {
    id: pollTimer
    interval: 60000
    running: root.active && root.activeVaultPath !== ""
    repeat: true
    onTriggered: root.refreshAll(false)
  }

  onConfiguredVaultPathChanged: {
    if (active && configuredVaultPath !== "" && configuredVaultPath !== activeVaultPath) {
      selectVault(configuredVaultPath)
    }
  }

  onPinnedNotePathChanged: {
    if (active && activeVaultPath !== "" && pinnedNotePath !== "") {
      loadNote(pinnedNotePath)
    }
  }

  onActiveChanged: {
    if (active) refreshVaults()
  }

  function refreshAll(showSpinner) {
    if (activeVaultPath === "") {
      refreshVaults()
      return
    }
    if (showSpinner) root.loading = true
    refreshRecent()
    // Re-resolve the daily pattern (not the resolved file) so the card rolls over at midnight.
    var targetNote = (isDailyPin && (activeNoteRelPath === "" || dailyMode))
      ? pinnedNotePath
      : (activeNoteRelPath !== "" ? activeNoteRelPath : (pinnedNotePath !== "" ? pinnedNotePath : "Inbox.md"))
    loadNote(targetNote)
  }

  function refreshVaults() {
    if (vaultsProc.running) return
    vaultsProc.command = ["python3", root.bridgePath, "vaults"]
    vaultsProc.running = true
  }

  function selectVault(vaultPath) {
    var cleaned = String(vaultPath || "").trim()
    if (cleaned === "") return
    root.activeVaultPath = cleaned
    var matchedName = ""
    for (var i = 0; i < root.vaults.length; i++) {
      if (root.vaults[i].path === cleaned) {
        matchedName = root.vaults[i].name
        break
      }
    }
    if (matchedName === "") {
      var parts = cleaned.split("/")
      matchedName = parts[parts.length - 1] || "Vault"
    }
    root.activeVaultName = matchedName
    root.activeNoteRelPath = ""
    root.errorText = ""
    refreshRecent()
  }

  function cycleVault() {
    if (!root.vaults || root.vaults.length <= 1) {
      refreshVaults()
      return
    }
    var idx = -1
    for (var i = 0; i < root.vaults.length; i++) {
      if (root.vaults[i].path === root.activeVaultPath) {
        idx = i
        break
      }
    }
    var nextIdx = (idx + 1) % root.vaults.length
    selectVault(root.vaults[nextIdx].path)
  }

  function refreshRecent() {
    if (root.activeVaultPath === "" || recentProc.running) return
    recentProc.command = ["python3", root.bridgePath, "recent", root.activeVaultPath, "25"]
    recentProc.running = true
  }

  function loadNote(relPath) {
    var target = String(relPath || "").trim()
    if (target === "" || root.activeVaultPath === "") return
    if (readProc.running) return
    readProc.command = ["python3", root.bridgePath, "read", root.activeVaultPath, target]
    readProc.running = true
  }

  function toggleTask(lineIndex) {
    if (root.activeVaultPath === "" || root.activeNoteRelPath === "") return
    if (mutateProc.running) return

    // Optimistic UI update for immediate checkbox feedback
    var nextTasks = []
    var openCount = 0
    var doneCount = 0
    for (var i = 0; i < root.activeNoteTasks.length; i++) {
      var item = root.activeNoteTasks[i]
      var checked = (item.line === lineIndex) ? !item.checked : !!item.checked
      nextTasks.push({
        line: item.line,
        checked: checked,
        text: item.text,
        rawText: item.rawText || item.text,
        startTime: item.startTime || "",
        endTime: item.endTime || "",
        category: item.category || ""
      })
      if (checked) doneCount++
      else openCount++
    }
    root.activeNoteTasks = nextTasks
    root.activeNoteOpenTasks = openCount
    root.activeNoteDoneTasks = doneCount

    mutateProc.pendingToast = ""
    mutateProc.command = [
      "python3",
      root.bridgePath,
      "toggle-task",
      root.activeVaultPath,
      root.activeNoteRelPath,
      String(lineIndex)
    ]
    mutateProc.running = true
  }

  function saveActiveNote(newContent, optionalRelPath) {
    var targetRel = String(optionalRelPath || root.activeNoteRelPath || root.pinnedNotePath || "Inbox.md").trim()
    if (root.activeVaultPath === "" || targetRel === "") return
    if (mutateProc.running) return
    root.saving = true
    mutateProc.pendingToast = "Saved"
    mutateProc.command = [
      "python3",
      root.bridgePath,
      "save",
      root.activeVaultPath,
      targetRel,
      String(newContent)
    ]
    mutateProc.running = true
  }

  function isoToday() {
    var d = new Date()
    var mm = d.getMonth() + 1, dd = d.getDate()
    return d.getFullYear() + "-" + (mm < 10 ? "0" : "") + mm + "-" + (dd < 10 ? "0" : "") + dd
  }

  function maybeAskToStartToday() {
    if (!root._askStateLoaded || !root.dailyMode || !root.dailyStale) return
    if (askProc.running) return   // previous prompt still on screen; don't stack
    var today = isoToday()
    var now = Date.now()
    if (root._askDate === today && now - root._askAt < root.askRepeatMs) return
    root._askDate = today
    root._askAt = now
    saveAskStateProc.command = [
      "python3", "-c",
      "import sys, pathlib; p = pathlib.Path(sys.argv[1]); p.parent.mkdir(parents=True, exist_ok=True); p.write_text(sys.argv[2])",
      root.askStatePath, JSON.stringify({ date: today, at: now })
    ]
    saveAskStateProc.running = true

    var open = root.activeNoteOpenTasks
    var d = root.dailySourceDate.match(/^(\d{4})-(\d{2})-(\d{2})$/)
    var day = d ? Qt.formatDate(new Date(Number(d[1]), Number(d[2]) - 1, Number(d[3])), "dddd") + "'s" : "Your last"
    var body = open > 0
      ? day + " list still has " + open + (open === 1 ? " open task" : " open tasks") + ". Start today to carry them over."
      : day + " list is all done. Start today with a fresh list."
    askProc.command = [
      "notify-send", "-a", "To-Do", "-u", "normal",
      "-A", "start=Start today", "-A", "open=Open list",
      "New day — update your tasks", body
    ]
    askProc.running = true
  }

  // Create today's note from the stale one's unfinished tasks. The bridge never overwrites.
  function startToday() {
    if (!isDailyPin || root.activeVaultPath === "" || mutateProc.running) return
    root.saving = true
    mutateProc.pendingToast = "Started today"
    mutateProc.command = ["python3", root.bridgePath, "start-today", root.activeVaultPath, root.pinnedNotePath]
    mutateProc.running = true
  }

  function quickCapture(text, mode, optionalTargetRel) {
    var cleaned = String(text || "").trim()
    if (cleaned === "" || root.activeVaultPath === "") return
    if (captureProc.running) return
    var targetRel = String(optionalTargetRel || root.captureTargetPath || root.activeNoteRelPath || root.pinnedNotePath || "Inbox.md").trim()
    var captureMode = (mode === "task" || mode === "timestamp" || mode === "bullet") ? mode : "task"
    root.saving = true
    captureProc.command = [
      "python3",
      root.bridgePath,
      "capture",
      root.activeVaultPath,
      targetRel,
      captureMode,
      cleaned
    ]
    captureProc.running = true
  }

  function openInObsidian(relPath) {
    if (root.activeVaultName === "") return
    var target = String(relPath || root.activeNoteRelPath || "").trim()
    var uri = "obsidian://open?vault=" + encodeURIComponent(root.activeVaultName)
    if (target !== "") {
      var noExt = target.replace(/\.md$/i, "")
      uri += "&file=" + encodeURIComponent(noExt)
    }
    if (!openUriProc.running) {
      openUriProc.command = ["xdg-open", uri]
      openUriProc.running = true
    }
  }

  function applyNotePayload(parsed) {
    if (!parsed || !parsed.ok) {
      if (parsed && parsed.error) root.errorText = String(parsed.error)
      return
    }
    root.errorText = ""
    root.activeNoteExists = !!parsed.exists
    root.activeNoteRelPath = String(parsed.relPath || "")
    root.activeNoteName = String(parsed.name || "")
    root.activeNoteTitle = String(parsed.title || parsed.name || "Untitled")
    root.activeNoteContent = String(parsed.content || "")
    root.activeNotePreview = String(parsed.preview || "")
    root.activeNoteBodyLines = Array.isArray(parsed.bodyLines) ? parsed.bodyLines : []
    root.activeNoteTags = Array.isArray(parsed.tags) ? parsed.tags : []
    root.activeNoteTasks = Array.isArray(parsed.tasks) ? parsed.tasks : []
    root.activeNoteOpenTasks = Number(parsed.openTasks || 0)
    root.activeNoteDoneTasks = Number(parsed.doneTasks || 0)
    root.activeNoteDateText = String(parsed.dateText || "")
    root.activeNoteTimeText = String(parsed.timeText || "")
    root.dailyMode = !!parsed.daily
    root.dailyStale = !!parsed.daily && !!parsed.stale
    root.dailySourceDate = parsed.daily ? String(parsed.sourceDate || "") : ""
    root.noteLoaded()
    root.maybeAskToStartToday()
  }

  Process {
    id: vaultsProc
    running: false
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var parsed = JSON.parse(String(text || "{}"))
          if (parsed && parsed.ok && Array.isArray(parsed.vaults)) {
            root.vaults = parsed.vaults
            root.vaultsUpdated()

            var chosen = ""
            if (root.configuredVaultPath !== "") {
              for (var i = 0; i < parsed.vaults.length; i++) {
                if (parsed.vaults[i].path === root.configuredVaultPath) {
                  chosen = parsed.vaults[i].path
                  break
                }
              }
            }
            if (chosen === "" && parsed.vaults.length > 0) {
              chosen = parsed.vaults[0].path
            }
            if (chosen !== "" && chosen !== root.activeVaultPath) {
              root.selectVault(chosen)
            } else if (root.activeVaultPath !== "") {
              root.refreshRecent()
            }
          } else if (parsed && parsed.error) {
            root.errorText = String(parsed.error)
          }
        } catch (e) {
          root.errorText = "Failed to parse Obsidian vaults"
        }
      }
    }
  }

  Process {
    id: recentProc
    running: false
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root.loading = false
        try {
          var parsed = JSON.parse(String(text || "{}"))
          if (parsed && parsed.ok && Array.isArray(parsed.notes)) {
            root.recentNotes = parsed.notes
            root.vaultNoteCount = Number(parsed.noteCount || parsed.notes.length)
            root.errorText = ""

            if (root.activeNoteRelPath === "" && root.isDailyPin) {
              root.loadNote(root.pinnedNotePath)
            } else if (root.activeNoteRelPath === "") {
              var pinned = String(root.pinnedNotePath || "").trim()
              var hasPinned = false
              if (pinned !== "") {
                for (var i = 0; i < parsed.notes.length; i++) {
                  if (parsed.notes[i].relPath === pinned || parsed.notes[i].name === pinned) {
                    hasPinned = true
                    pinned = parsed.notes[i].relPath
                    break
                  }
                }
              }
              if (hasPinned) {
                root.loadNote(pinned)
              } else if (parsed.notes.length > 0) {
                root.loadNote(parsed.notes[0].relPath)
              } else {
                root.loadNote(pinned !== "" ? pinned : "Inbox.md")
              }
            }
          } else if (parsed && parsed.error) {
            root.errorText = String(parsed.error)
          }
        } catch (e) {
          root.errorText = "Failed to scan vault notes"
        }
      }
    }
  }

  Process {
    id: readProc
    running: false
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root.loading = false
        try {
          var parsed = JSON.parse(String(text || "{}"))
          root.applyNotePayload(parsed)
        } catch (e) {
          root.errorText = "Failed to read note"
        }
      }
    }
  }

  Process {
    id: mutateProc
    running: false
    property string pendingToast: ""
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root.saving = false
        try {
          var parsed = JSON.parse(String(text || "{}"))
          root.applyNotePayload(parsed)
          if (parsed && parsed.ok) {
            if (mutateProc.pendingToast !== "") root.showToast(mutateProc.pendingToast)
            root.refreshRecent()
          }
        } catch (e) {
          root.errorText = "Failed to update note"
        }
      }
    }
  }

  Process {
    id: captureProc
    running: false
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root.saving = false
        try {
          var parsed = JSON.parse(String(text || "{}"))
          if (parsed && parsed.ok) {
            root.showToast("Captured to " + String(parsed.name || parsed.relPath || "note"))
            root.applyNotePayload(parsed)
            root.captureSucceeded(String(parsed.relPath || ""))
            root.refreshRecent()
          } else if (parsed && parsed.error) {
            root.errorText = String(parsed.error)
          }
        } catch (e) {
          root.errorText = "Quick capture failed"
        }
      }
    }
  }

  Process {
    id: openUriProc
    running: false
  }

  FileView {
    id: askStateFile
    path: root.askStatePath
    onLoaded: {
      try {
        var obj = JSON.parse(text())
        root._askDate = String(obj.date || "")
        root._askAt = Number(obj.at || 0)
      } catch (e) {}
      root._askStateLoaded = true
      root.maybeAskToStartToday()
    }
    onLoadFailed: {
      root._askStateLoaded = true   // no state yet: first ask is allowed
      root.maybeAskToStartToday()
    }
  }

  Process {
    id: saveAskStateProc
    running: false
  }

  // notify-send waits for the click and prints the chosen action id.
  Process {
    id: askProc
    running: false
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var action = String(text || "").trim()
        if (action === "start") root.startToday()
        else if (action === "open") root.openInObsidian(root.activeNoteRelPath)
      }
    }
  }
}
