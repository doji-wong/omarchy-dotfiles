import QtQuick
import Quickshell
import Quickshell.Io
import "MascotRenderer.js" as Mascot

// Persistent background bridge to agent-status-poller.py and mascot preferences.
Item {
    id: service
    visible: false

    readonly property string home: Quickshell.env("HOME") || ""
    readonly property string prefsPath: home + "/.cache/quickshell_notch_mascot_prefs.json"
    readonly property string pollerPath: Qt.resolvedUrl("agent-status-poller.py").toString().replace(/^file:\/\//, "")

    property string liveMood: "idle"
    property string activeAgent: "gemini"
    property string verb: ""
    property string tool: ""
    property int activeCount: 0

    // Style, transient preview, & idle greeting / to-do thought state
    property string mascotStyle: "auto"
    readonly property string defaultCompletionPhrase: "Done coding."
    property bool completionVoiceEnabled: false
    property string completionPhrase: defaultCompletionPhrase
    property bool mascotPrefsLoaded: false
    readonly property var completionVoiceAgents: [
        { label: "Codex", key: "codex" },
        { label: "Claude Code", key: "claude" },
        { label: "Antigravity", key: "gemini" },
        { label: "T3 Code", key: "t3" }
    ]
    property var _pendingVoices: []
    property var _completedTurnsByAgent: ({})
    property var _notifiedTurnsByAgent: ({})
    readonly property var agentNotifyMeta: ({
        claude:   { label: "Claude Code", icon: "omarchy-agent-claude" },
        gemini:   { label: "Antigravity", icon: "antigravity-ide" },
        t3:       { label: "T3 Code",     icon: "t3code" },
        codex:    { label: "Codex",       icon: "omarchy-agent-codex" },
        cursor:   { label: "Cursor",      icon: "omarchy-agent-cursor-agent" },
        opencode: { label: "OpenCode",    icon: "opencode" },
        orca:     { label: "Orca",        icon: "orca" }
    })
    readonly property var voicePlayer: speechLoader.item
    readonly property bool completionVoiceAvailable: voicePlayer?.available ?? false
    readonly property bool completionVoiceBusy: voicePlayer?.speaking ?? false
    readonly property string completionVoiceMessage: {
        if (speechLoader.status === Loader.Error)
            return "Install Qt Speech to play the completion phrase."
        if (voicePlayer?.failed)
            return "Voice playback unavailable. Check the speech engine and audio output."
        return ""
    }
    onCompletionVoiceBusyChanged: Qt.callLater(playPendingCompletion)
    onCompletionVoiceAvailableChanged: Qt.callLater(playPendingCompletion)
    property string previewMood: ""
    property string flashLabel: ""
    property string idleGreeting: ""
    property int _greetingIndex: 0
    property var todoItems: []
    property bool todosAllDone: false
    property bool todosStale: false      // today's to-do note not started yet
    property int _staleAskTick: 0
    property int _todoIndex: 0
    property bool _hasShownInitialTodo: false
    property string _lastQuarterKey: ""
    property string _prevLiveMood: "idle"
    // Set by AgentMascotWidget while an overflowing thought is scrolling; new thoughts wait.
    property bool marqueeBusy: false

    readonly property string mood: previewMood !== "" ? previewMood : liveMood
    readonly property string resolvedStyle: Mascot.resolveStyle(mascotStyle, activeAgent)
    readonly property color agentAccent: Qt.color(Mascot.agentInfo(activeAgent).accent)

    // Animation epoch resets cleanly on mood change
    property double moodStartedMs: Date.now()

    // An agent just finished: the user is surfacing, so that's the moment to remind them.
    onLiveMoodChanged: {
        var prev = _prevLiveMood
        _prevLiveMood = liveMood
        if (liveMood === "idle" && (prev === "done" || prev === "working") && todoItems.length > 0) {
            Qt.callLater(function() {
                service.triggerIdleGreeting(0, true)
                greetingCadenceTimer.restart()
            })
        }
    }

    onMoodChanged: {
        moodStartedMs = Date.now()
        if (mood !== "idle") {
            idleGreeting = ""
            greetingHideTimer.stop()
        }
    }

    function idlePhrasesForHour(h) {
        if (h >= 5 && h < 12) return ["Good morning!", "Ready to build?", "Let's ship something"]
        if (h >= 12 && h < 17) return ["Good afternoon!", "What's next?", "Ready to code"]
        if (h >= 17 && h < 22) return ["Good evening!", "Ready when you are", "Let's build"]
        return ["Good night!", "Late night coding?", "Ready when you are"]
    }

    // The mascot is the reminder; the notch space goes to the task itself.
    function formatTodoThought(task) {
        return String(task || "").trim()
    }

    // Marquee asks for enough time to finish one full pass of a long thought.
    function holdGreeting(ms) {
        if (idleGreeting === "") return
        greetingHideTimer.interval = Math.max(1000, ms)
        greetingHideTimer.restart()
    }

    function dismissGreeting() {
        greetingHideTimer.stop()
        idleGreeting = ""
    }

    // nowFirst: show the first open task (the desktop card's "Now") instead of the next
    // one in rotation — used on startup and when an agent finishes.
    function triggerIdleGreeting(durationMs, nowFirst) {
        if (mood !== "idle" || flashLabel !== "" || marqueeBusy) return
        // New day, list not started: every other thought asks to update the tasks.
        if (todosStale && (nowFirst || _staleAskTick % 2 === 0)) {
            _staleAskTick++
            idleGreeting = "New day — update your to-do list?"
            greetingHideTimer.interval = durationMs || 9000
            greetingHideTimer.restart()
            return
        }
        if (todosStale) _staleAskTick++
        if (todoItems && todoItems.length > 0) {
            if (nowFirst) {
                idleGreeting = formatTodoThought(todoItems[0])
                _todoIndex = 1
            } else {
                idleGreeting = formatTodoThought(todoItems[_todoIndex % todoItems.length])
                _todoIndex++
            }
            greetingHideTimer.interval = durationMs || 9000
            greetingHideTimer.restart()
            return
        }
        if (todosAllDone && (_greetingIndex % 2 === 0)) {
            var donePhrases = ["All tasks done!", "List cleared!"]
            idleGreeting = donePhrases[Math.floor(_greetingIndex / 2) % donePhrases.length]
            _greetingIndex++
            greetingHideTimer.interval = durationMs || 8000
            greetingHideTimer.restart()
            return
        }
        var list = idlePhrasesForHour(new Date().getHours())
        idleGreeting = list[_greetingIndex % list.length]
        _greetingIndex++
        greetingHideTimer.interval = durationMs || 8000
        greetingHideTimer.restart()
    }

    function formatQuarterTime(d) {
        var h = d.getHours()
        var m = d.getMinutes()
        var ampm = h >= 12 ? "PM" : "AM"
        var h12 = h % 12
        if (h12 === 0) h12 = 12
        var mm = m < 10 ? ("0" + m) : String(m)
        return "It's " + h12 + ":" + mm + " " + ampm
    }

    function checkQuarterChime() {
        if (mood !== "idle" || flashLabel !== "" || marqueeBusy) return
        var now = new Date()
        var m = now.getMinutes()
        if (m % 15 !== 0) return
        var key = now.getFullYear() + "-" + now.getMonth() + "-" + now.getDate() + " " + now.getHours() + ":" + m
        if (key === _lastQuarterKey) return
        _lastQuarterKey = key
        idleGreeting = formatQuarterTime(now)
        greetingHideTimer.interval = 8000
        greetingHideTimer.restart()
        greetingCadenceTimer.restart()
    }

    Timer {
        id: greetingHideTimer
        interval: 8000
        repeat: false
        onTriggered: service.idleGreeting = ""
    }

    Timer {
        id: greetingCadenceTimer
        interval: 45000
        repeat: true
        running: service.mood === "idle"
        onTriggered: service.triggerIdleGreeting()
    }

    Timer {
        id: quarterChimeTimer
        interval: 10000
        repeat: true
        running: service.mood === "idle"
        onTriggered: service.checkQuarterChime()
    }

    Component.onCompleted: {
        if (mood === "idle") triggerIdleGreeting(10000)
    }

    function cycleStyle() {
        mascotStyle = Mascot.nextStyle(mascotStyle)
        savePrefs()
        showFlash(Mascot.styleLabel(mascotStyle))
    }

    function normalizeCompletionPhrase(value) {
        return (typeof value === "string" ? value.trim().slice(0, 120).trim() : "") || defaultCompletionPhrase
    }

    function setCompletionPhrase(value) {
        var phrase = normalizeCompletionPhrase(value)
        if (completionPhrase === phrase) return
        completionPhrase = phrase
        savePrefs()
    }

    function setCompletionVoiceEnabled(enabled) {
        if (completionVoiceEnabled === enabled) return
        completionVoiceEnabled = enabled
        if (!enabled) _pendingVoices = []
        savePrefs()
    }

    function previewCompletionVoice(agent) {
        if (completionVoiceAvailable && !completionVoiceBusy)
            voicePlayer.speak(completionPhrase, agent)
    }

    function notifyAgentDone(agentKey) {
        var meta = agentNotifyMeta[agentKey] || { label: String(agentKey || "Agent"), icon: "antigravity-ide" }
        Quickshell.execDetached([
            "notify-send",
            "-a", meta.label,
            "-i", meta.icon,
            "-t", "6000",
            meta.label + " finished",
            "Ready for your next prompt"
        ])
    }

    function onCompletionBatch(counts) {
        if (!counts || typeof counts !== "object") return
        for (const key in counts) {
            if (!Object.prototype.hasOwnProperty.call(counts, key)) continue
            const count = counts[key]
            if (!Number.isSafeInteger(count) || count <= (_notifiedTurnsByAgent[key] || 0))
                continue
            _notifiedTurnsByAgent[key] = count
            notifyAgentDone(key)
        }
        for (const agent of completionVoiceAgents) {
            const count = counts[agent.key]
            if (!Number.isSafeInteger(count) || count <= (_completedTurnsByAgent[agent.key] || 0))
                continue
            _completedTurnsByAgent[agent.key] = count
            if (completionVoiceEnabled && completionVoiceAvailable && !_pendingVoices.includes(agent.key))
                _pendingVoices.push(agent.key)
        }
        playPendingCompletion()
    }

    function playPendingCompletion() {
        if (!completionVoiceEnabled || !completionVoiceAvailable || completionVoiceBusy || !_pendingVoices.length)
            return
        voicePlayer.speak(completionPhrase, _pendingVoices.shift())
    }

    Loader {
        id: speechLoader
        source: Qt.resolvedUrl("MascotSpeech.qml")
    }

    function cyclePreview() {
        var order = ["working", "waiting", "done", ""]
        var idx = order.indexOf(previewMood)
        previewMood = order[(idx + 1) % order.length]
        if (previewMood !== "") {
            previewTimer.restart()
            showFlash(previewMood === "working" ? "Preview: Building"
                    : previewMood === "waiting" ? "Preview: Waiting"
                    : "Preview: Done")
        } else {
            previewTimer.stop()
            showFlash("Live")
        }
    }

    function showFlash(text) {
        flashLabel = String(text || "").slice(0, 28)
        flashTimer.restart()
    }

    Timer {
        id: previewTimer
        interval: 10000
        repeat: false
        onTriggered: service.previewMood = ""
    }

    Timer {
        id: flashTimer
        interval: 1800
        repeat: false
        onTriggered: service.flashLabel = ""
    }

    // ── Persistent Python poller (NDJSON on change) ──

    Process {
        id: pollerProc
        running: true
        command: ["python3", "-u", service.pollerPath]

        stdout: SplitParser {
            onRead: data => {
                var line = String(data || "").trim()
                if (!line) return
                try {
                    var obj = JSON.parse(line)
                    if (obj && typeof obj === "object") {
                        var m = String(obj.mood || "idle")
                        if (m === "idle" || m === "working" || m === "waiting" || m === "done") {
                            service.liveMood = m
                        }
                        if (obj.agent) service.activeAgent = String(obj.agent).slice(0, 24)
                        service.verb = String(obj.verb || "").slice(0, 24)
                        service.tool = String(obj.tool || "").slice(0, 32)
                        service.activeCount = Number(obj.activeCount || 0)
                        service.onCompletionBatch(obj.completedTurnsByAgent)
                        service.todosStale = obj.todosStale === true
                        if (Array.isArray(obj.todos)) {
                            var cleanTodos = []
                            for (var i = 0; i < obj.todos.length; i++) {
                                var item = String(obj.todos[i] || "").trim().slice(0, 120)
                                if (item.length > 0) cleanTodos.push(item)
                            }
                            var hadTodos = service.todoItems.length > 0
                            service.todoItems = cleanTodos
                            service.todosAllDone = Boolean(obj.todosDone)
                            if (!hadTodos && cleanTodos.length > 0 && !service._hasShownInitialTodo && service.mood === "idle") {
                                service._hasShownInitialTodo = true
                                service.triggerIdleGreeting(10000, true)
                            }
                        } else if (typeof obj.todosDone === "boolean") {
                            service.todosAllDone = obj.todosDone
                        }
                    }
                } catch (e) {}
            }
        }

        onExited: (code, status) => {
            service._completedTurnsByAgent = ({})
            service._notifiedTurnsByAgent = ({})
            restartTimer.restart()
        }
    }

    Timer {
        id: restartTimer
        interval: 3000
        repeat: false
        onTriggered: {
            if (!pollerProc.running) pollerProc.running = true
        }
    }

    // ── Mascot preferences ──

    FileView {
        id: prefsFile
        path: service.prefsPath
        preload: true
        atomicWrites: true
        blockWrites: true
        onLoaded: {
            if (service.mascotPrefsLoaded) return
            try {
                var obj = JSON.parse(text())
                if (obj && typeof obj.mascotStyle === "string" && obj.mascotStyle.length > 0) {
                    service.mascotStyle = obj.mascotStyle
                }
                if (obj) {
                    service.completionPhrase = service.normalizeCompletionPhrase(obj.completionPhrase)
                    service.completionVoiceEnabled = obj.completionVoiceEnabled === true
                }
            } catch (e) {}
            service.mascotPrefsLoaded = true
        }
        onLoadFailed: {
            service.mascotPrefsLoaded = true
        }
    }

    function savePrefs() {
        if (!mascotPrefsLoaded) return
        prefsFile.setText(JSON.stringify({
            mascotStyle: mascotStyle,
            completionVoiceEnabled: completionVoiceEnabled,
            completionPhrase: completionPhrase
        }) + "\n")
    }
}
