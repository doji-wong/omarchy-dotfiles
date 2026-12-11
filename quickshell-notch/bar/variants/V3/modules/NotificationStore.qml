import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: store

    required property var root
    property bool fastPolling: false

    property var recent: []             // [{key,id,gen,appName,summary,body,firstSeen,active}]
    property var dismissed: ({})         // composite-key -> true (persisted)
    property string sessionToken: ""
    property int generation: 0
    property int seq: 0
    property bool cacheLoaded: false
    property string lastSaved: ""

    readonly property var pending: {
        var out = []
        for (var i = 0; i < recent.length; i++)
            if (!dismissed[recent[i].key]) out.push(recent[i])
        return out
    }
    readonly property int unreadCount: pending.length

    Binding { target: store.root; property: "notifCount"; value: store.unreadCount }
    Binding {
        target: store.root
        property: "notifLatestApp"
        value: store.pending.length > 0 ? String(store.pending[0].appName || "") : ""
    }
    Binding {
        target: store.root
        property: "notifLatestSummary"
        value: store.pending.length > 0 ? String(store.pending[0].summary || store.pending[0].body || "") : ""
    }

    readonly property string cachePath: Quickshell.env("HOME") + "/.cache/qs-rise-notifications.json"
    FileView {
        id: cacheFile
        path: store.cachePath
        onLoaded: {
            try {
                var j = JSON.parse(cacheFile.text())
                store.sessionToken = j.token || ""
                store.generation   = j.generation || 0
                store.seq          = j.seq || 0
                store.recent       = Array.isArray(j.recent) ? j.recent : []
                store.dismissed    = (j.dismissed && typeof j.dismissed === "object") ? j.dismissed : ({})
                store.lastSaved    = cacheFile.text()
            } catch (e) {
                store.recent = []
                store.dismissed = ({})
            }
            store.cacheLoaded = true
            store.poll()
        }
        onLoadFailed: {
            store.cacheLoaded = true
            store.poll()
        }
    }

    Component.onCompleted: cacheFile.reload()

    function saveCache() {
        if (!store.cacheLoaded) return
        var state = JSON.stringify({
            token: store.sessionToken,
            generation: store.generation,
            seq: store.seq,
            recent: store.recent,
            dismissed: store.dismissed
        })
        if (state === store.lastSaved) return
        store.lastSaved = state
        cacheFile.setText(state)
    }

    readonly property string pollScript: "pid=$(pidof mako 2>/dev/null | awk '{print $1}'); if [ -n \"$pid\" ]; then bid=$(cat /proc/sys/kernel/random/boot_id 2>/dev/null); st=$(awk '{print $22}' /proc/$pid/stat 2>/dev/null); tok=\"$bid-$pid-$st\"; else tok=\"\"; fi; lst=$(makoctl list -j 2>/dev/null); [ -z \"$lst\" ] && lst='[]'; his=$(makoctl history -j 2>/dev/null); [ -z \"$his\" ] && his='[]'; printf '{\"token\":\"%s\",\"list\":%s,\"history\":%s}' \"$tok\" \"$lst\" \"$his\""

    Process {
        id: pollProc
        command: ["bash", "-c", store.pollScript]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                var d
                try { d = JSON.parse(this.text) } catch (e) { return }
                store.merge(d.token || "", d.list || [], d.history || [])
            }
        }
    }

    function poll() {
        if (!store.cacheLoaded) return
        pollProc.running = false
        pollProc.running = true
    }

    function merge(token, listArr, histArr) {
        if (token !== "" && token !== store.sessionToken) {
            if (store.sessionToken !== "") store.generation += 1
            store.sessionToken = token
        }
        var gen = store.generation

        var incoming = {}
        for (var i = 0; i < listArr.length; i++) {
            var n = listArr[i]
            incoming[n.id] = { appName: n.app_name || "", summary: n.summary || "", body: n.body || "", active: true }
        }
        for (var j = 0; j < histArr.length; j++) {
            var h = histArr[j]
            if (incoming[h.id] === undefined)
                incoming[h.id] = { appName: h.app_name || "", summary: h.summary || "", body: h.body || "", active: false }
        }

        var byKey = {}
        for (var k = 0; k < store.recent.length; k++) byKey[store.recent[k].key] = store.recent[k]

        var ids = []
        for (var idk in incoming) ids.push(parseInt(idk))
        ids.sort(function(a, b) { return a - b })
        for (var m = 0; m < ids.length; m++) {
            var id = ids[m]
            var key = gen + ":" + id
            var src = incoming[id]
            if (byKey[key] !== undefined) {
                var e = byKey[key]
                e.appName = src.appName; e.summary = src.summary; e.body = src.body
            } else {
                byKey[key] = {
                    key: key, id: id, gen: gen,
                    appName: src.appName, summary: src.summary, body: src.body,
                    firstSeen: (++store.seq)
                }
            }
        }

        var out = []
        for (var ek in byKey) {
            var ee = byKey[ek]
            ee.active = (ee.gen === gen && incoming[ee.id] !== undefined && incoming[ee.id].active === true)
            out.push(ee)
        }
        out.sort(function(a, b) { return b.firstSeen - a.firstSeen })
        if (out.length > 50) out = out.slice(0, 50)

        var present = {}
        for (var o = 0; o < out.length; o++) present[out[o].key] = true
        var nd = {}, changed = false
        for (var dk in store.dismissed) {
            if (present[dk]) nd[dk] = true; else changed = true
        }

        store.recent = out
        if (changed) store.dismissed = nd
        store.saveCache()
    }

    Process { id: actionProc; command: ["bash", "-c", "true"] }
    function runMako(cmd) {
        actionProc.command = ["bash", "-c", cmd + " 2>/dev/null || true"]
        actionProc.running = false
        actionProc.running = true
    }

    Process {
        id: dndToggleProc
        command: ["bash", "-c", "if command -v omarchy-toggle-notification-silencing >/dev/null 2>&1; then exec omarchy-toggle-notification-silencing; fi; exec omarchy toggle notification silencing"]
        onExited: store.root.refreshStatusIndicators()
    }
    function toggleSilenced() {
        dndToggleProc.running = false
        dndToggleProc.running = true
    }

    function dismissOne(entry) {
        var nd = {}
        for (var k in store.dismissed) nd[k] = true
        nd[entry.key] = true
        store.dismissed = nd
        var id = parseInt(entry.id)
        if (entry.active && id > 0) store.runMako("makoctl dismiss -h -n " + id)
        store.saveCache()
    }

    function dismissAll() {
        var nd = {}
        for (var k in store.dismissed) nd[k] = true
        for (var i = 0; i < store.recent.length; i++) nd[store.recent[i].key] = true
        store.dismissed = nd
        store.recent = []
        store.runMako("makoctl dismiss -h --all")
        store.saveCache()
    }

    function openNotification(entry) {
        var id = parseInt(entry.id)
        if (entry.active && id > 0) store.runMako("makoctl invoke -n " + id)
    }

    Timer {
        interval: store.fastPolling ? 1500 : 10000
        running: store.cacheLoaded
        repeat: true
        triggeredOnStart: true
        onTriggered: store.poll()
    }
}
