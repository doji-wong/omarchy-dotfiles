import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import ".."
import "../../IconMap.js" as IconMap

Item {
    id: netView

    required property var root
    required property var drawer

    // Active connection telemetry
    property string mode: "none"   // wifi | ethernet | none
    property string ssid: ""
    property int signal: 0
    property string iface: ""
    property string ipAddr: ""
    property string freq: ""
    property string linkSpeed: ""

    // Adapter / iwd shared panel state contract
    property string wdev: ""
    property bool hasWifi: false
    property bool wifiBlocked: false
    property bool scanning: false
    property var networks: []
    property var known: []
    property bool savedOnly: false
    property bool nmProfilesLoaded: false
    property string pendingForgetKey: ""

    property string nmPasswordSsid: ""
    property string nmPasswordText: ""
    property var nmPasswordNetwork: null
    property string nmConnectionError: ""
    property bool nmConnecting: false
    property string networkActionError: ""

    readonly property bool nmAdapterReady: root.useNM
        && nmAdapter.status === Loader.Ready
        && nmAdapter.item !== null
        && nmAdapter.item.available

    readonly property var shownNetworks: networks.filter(function(entry) {
        return savedOnly ? entry.known === true : entry.visible !== false
    })
    readonly property int savedCount: {
        var c = 0
        for (var i = 0; i < networks.length; i++) if (networks[i].known === true) c++
        return c
    }

    onNmPasswordSsidChanged: {
        root.notchKeyboardInputActive = (nmPasswordSsid !== "")
    }
    Component.onDestruction: root.notchKeyboardInputActive = false

    function networkKey(entry) {
        if (!entry) return ""
        return entry.entryKey || "ssid:" + (entry.ssid || "")
    }

    function refreshAll() {
        if (!root.useNM) {
            rfkillState.running = false; rfkillState.running = true
        } else if (nmAdapterReady) {
            nmAdapter.item.refresh()
        }
        netData.running = false; netData.running = true
        devProbe.running = false; devProbe.running = true
        speedProc.running = false; speedProc.running = true
    }

    Component.onCompleted: refreshAll()

    // ── Speed Test ──
    property bool speedTestAttempted: false
    property string lastTestStamp: ""
    CloudflareSpeedTest {
        id: speedTest
        online: root.networkMode !== "none"
    }
    Connections {
        target: speedTest
        function onPhaseChanged() {
            if (speedTest.phase === "success")
                netView.lastTestStamp = new Date().toLocaleString(Qt.locale("en_US"), "HH:mm")
        }
    }
    function formatMbps(v) {
        if (!(v > 0)) return "—"
        return (v >= 100 ? v.toFixed(0) : v.toFixed(1)) + " Mbps"
    }
    function formatPing(v) {
        if (!(v > 0)) return "—"
        return (v < 10 ? v.toFixed(1) : v.toFixed(0)) + " ms"
    }
    function edgeText() {
        if (speedTest.phase === "idle" || speedTest.phase === "cancelled") return "Ready to test"
        if (speedTest.phase === "offline") return "Offline"
        if (speedTest.phase === "error" || speedTest.phase === "timeout") return "Unavailable"
        if (speedTest.phase === "latency") return "Locating edge…"
        return speedTest.edgeCode !== "" ? ("Cloudflare · " + speedTest.edgeCode) : "Cloudflare Edge"
    }

    // ── Actions ──
    function toggleWifi() {
        if (nmAdapterReady) {
            nmAdapter.item.toggleWifi()
            return
        }
        if (root.useNM) {
            openWifiSettings()
            return
        }
        var wasBlocked = netView.wifiBlocked
        rfkillToggle.command = ["bash", "-c", wasBlocked ? "rfkill unblock wifi" : "rfkill block wifi"]
        rfkillToggle.running = false; rfkillToggle.running = true
        netView.wifiBlocked = !wasBlocked
        Qt.callLater(function() {
            rfkillState.running = false; rfkillState.running = true
            netData.running = false; netData.running = true
            if (wasBlocked) netView.scan()
        })
    }

    function scan() {
        if (nmAdapterReady) {
            nmAdapter.item.scan()
            return
        }
        if (scanning || wifiBlocked || root.useNM) return
        scanning = true
        scanProc.running = false
        scanProc.running = true
        scanWatchdog.restart()
    }

    function activateNetwork(entry) {
        if (!entry) return
        networkActionError = ""
        if (entry.conn) {
            if (nmAdapterReady && entry.network)
                entry.network.disconnect()
            else if (wdev !== "") {
                connectProc.command = ["iwctl", "station", wdev, "disconnect"]
                connectProc.running = false
                connectProc.running = true
            }
            rescanTimer.restart()
            return
        }

        if (nmAdapterReady) {
            nmAdapter.item.connectTo(entry)
            return
        }

        var ssidName = entry.ssid
        var isKnown = known.indexOf(ssidName) >= 0
        if (entry.sec === "open" || isKnown) {
            if (!netView.wdev) return
            connectProc.command = ["iwctl", "station", netView.wdev, "connect", ssidName]
            connectProc.running = false
            connectProc.running = true
            rescanTimer.restart()
        } else {
            openWifiSettings()
        }
    }

    function forgetNetwork(entry) {
        if (!entry || !entry.known) return
        pendingForgetKey = ""
        forgetConfirmTimer.stop()
        if (nmAdapterReady) {
            nmAdapter.item.forgetNetwork(entry)
            refreshNmNetworks()
        } else {
            forgetProc.command = ["iwctl", "known-networks", entry.ssid, "forget"]
            forgetProc.running = false
            forgetProc.running = true
        }
    }

    function requestForget(entry) {
        if (!entry || !entry.known) return
        var key = networkKey(entry)
        if (pendingForgetKey === key) {
            forgetNetwork(entry)
            return
        }
        pendingForgetKey = key
        forgetConfirmTimer.restart()
    }

    function protectionLabel(entry) {
        if (!entry) return "Unknown"
        if (entry.securityLabel) return entry.securityLabel
        switch (entry.sec || "") {
        case "open": return "Open"
        case "psk": return "WPA Personal"
        case "8021x": return "802.1X"
        case "wep": return "WEP"
        case "saved": return "Saved profile"
        default: return "Secured"
        }
    }

    function openWifiSettings() {
        root.notchPinned = false
        root.notchExpanded = false
        wifiRunner.running = false
        wifiRunner.running = true
    }

    function refreshNmNetworks() {
        if (nmAdapterReady) nmAdapter.item.syncNetworks()
    }

    function beginNmPassword(entry) {
        if (!entry || !entry.network) return
        nmPasswordSsid = entry.ssid || ""
        nmPasswordNetwork = entry.network
        nmPasswordText = ""
        nmConnectionError = ""
        nmConnecting = false
        nmConnectTimeout.stop()
        Qt.callLater(function() {
            if (pwInput.visible) pwInput.forceActiveFocus()
        })
    }

    function clearNmPassword() {
        nmPasswordSsid = ""
        nmPasswordText = ""
        nmPasswordNetwork = null
        nmConnectionError = ""
        nmConnecting = false
        nmConnectTimeout.stop()
    }

    function submitNmPassword() {
        if (!nmAdapterReady || !nmPasswordNetwork || nmPasswordText === "" || nmConnecting) return
        nmConnectionError = ""
        nmConnecting = true
        nmConnectTimeout.restart()
        nmAdapter.item.connectWithPsk(nmPasswordNetwork, nmPasswordText)
    }

    function handleNmConnected(network) {
        if (network && (network.name || "") === nmPasswordSsid) clearNmPassword()
        refreshAll()
    }

    function handleNmConnectionFailed(network, reason) {
        if (!network || (network.name || "") !== nmPasswordSsid) return
        nmConnecting = false
        nmConnectTimeout.stop()
        nmConnectionError = "Authentication failed"
        Qt.callLater(function() {
            if (pwInput.visible) pwInput.forceActiveFocus()
        })
    }

    Loader {
        id: nmAdapter
        active: root.useNM
        source: "../../panels/NetworkManagerAdapter.qml"
        onLoaded: {
            item.panel = netView
            item.panelOpen = Qt.binding(function() { return netView.visible })
            item.refresh()
        }
    }

    Process {
        id: netData
        command: ["bash", "-c",
            "IFACE=$(ip route get 1.1.1.1 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i==\"dev\"){print $(i+1); exit}}'); " +
            "if [ -z \"$IFACE\" ]; then echo NONE; exit; fi; " +
            "IPADDR=$(ip -o -4 addr show dev \"$IFACE\" 2>/dev/null | awk '{split($4,a,\"/\"); print a[1]; exit}'); " +
            "if [ -d \"/sys/class/net/$IFACE/wireless\" ]; then " +
            "  LINK=$(iw dev \"$IFACE\" link 2>/dev/null); " +
            "  SSID=$(printf '%s\\n' \"$LINK\" | sed -n 's/^\\s*SSID: //p' | head -1); " +
            "  if [[ \"$SSID\" =~ \\\\(x[0-9A-Fa-f]{2}|[0-7]{3}) ]]; then SSID=$(printf '%b' \"$SSID\"); fi; " +
            "  SIG=$(printf '%s\\n' \"$LINK\" | awk '/signal:/ {print int($2); exit}'); " +
            "  FRQ=$(printf '%s\\n' \"$LINK\" | awk '/freq:/ {print $2 \" MHz\"; exit}'); " +
            "  QUAL=$(awk -v s=\"$SIG\" 'BEGIN{q=int((s+110)*100/70);if(q<0)q=0;if(q>100)q=100;print q}'); " +
            "  printf 'WIFI\\t%s\\t%s\\t%s\\t%s\\t%s\\n' \"$SSID\" \"$QUAL\" \"$IFACE\" \"$IPADDR\" \"$FRQ\"; " +
            "else printf 'ETHERNET\\t%s\\t%s\\n' \"$IFACE\" \"$IPADDR\"; fi"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                var parts = this.text.trim().split("\t")
                if (parts[0] === "WIFI") {
                    netView.mode = "wifi"; netView.ssid = parts[1] || ""
                    netView.signal = parseInt(parts[2]) || 0; netView.iface = parts[3] || ""
                    netView.ipAddr = parts[4] || ""; netView.freq = parts[5] || ""
                } else if (parts[0] === "ETHERNET") {
                    netView.mode = "ethernet"; netView.iface = parts[1] || ""; netView.ipAddr = parts[2] || ""
                    netView.ssid = ""; netView.freq = ""
                } else {
                    netView.mode = "none"; netView.iface = ""; netView.ipAddr = ""; netView.ssid = ""
                }
            }
        }
    }

    Process { id: wifiRunner; command: ["bash", "-c", root.launchWifiCmd] }
    Process {
        id: devProbe
        command: ["bash", "-c", "for d in /sys/class/net/*/wireless; do [ -e \"$d\" ] || continue; basename \"$(dirname \"$d\")\"; break; done 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                var d = this.text.trim()
                netView.wdev = d
                netView.hasWifi = d !== ""
                if (netView.hasWifi) netView.scan()
            }
        }
    }
    Process {
        id: scanProc
        command: ["bash", "-c",
            "DEV=$(for d in /sys/class/net/*/wireless; do [ -e \"$d\" ] || continue; basename \"$(dirname \"$d\")\"; break; done); " +
            "[ -z \"$DEV\" ] && exit; " +
            "iwctl station \"$DEV\" scan >/dev/null 2>&1; sleep 1.5; " +
            "iwctl known-networks list 2>/dev/null | sed 's/\\x1b\\[[0-9;]*m//g; s/\\r//g' | " +
            "  awk '/^[[:space:]]*-+[[:space:]]*$/ {s++; next} s>=2 && NF>0 { sub(/^[[:space:]]+/,\"\"); sub(/[[:space:]][[:space:]]+.*$/,\"\"); if(length) print \"KNOWN\\t\" $0 }'; " +
            "iwctl station \"$DEV\" get-networks 2>/dev/null | sed 's/\\x1b\\[[0-9;]*m//g; s/\\r//g' | " +
            "  awk '/^[[:space:]]*-+[[:space:]]*$/ { seps++; next } seps>=2 && NF>0 { line=$0; conn=0; if (line ~ /^[[:space:]]*>/) conn=1; sub(/^[[:space:]]*>?[[:space:]]*/, \"\", line); if (match(line, /[[:space:]]+(open|psk|8021x|wep)[[:space:]]+\\*+[[:space:]]*$/)) { tail=substr(line, RSTART); ssid=substr(line, 1, RSTART-1); gsub(/[[:space:]]+$/, \"\", ssid); n=split(tail, a, /[[:space:]]+/); sec=\"\"; sig=0; for(i=1;i<=n;i++){ if(a[i] ~ /^(open|psk|8021x|wep)$/) sec=a[i]; if(a[i] ~ /^\\*+$/) sig=length(a[i]) } print \"NET\\t\" conn \"\\t\" ssid \"\\t\" sec \"\\t\" sig } }'"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                var lines = this.text.trim().split("\n")
                var nets = [], kn = []
                for (var i = 0; i < lines.length; i++) {
                    var p = lines[i].split("\t")
                    if (p[0] === "KNOWN" && p[1]) kn.push(p[1].trim())
                    else if (p[0] === "NET" && p.length >= 5)
                        nets.push({ conn: p[1] === "1", ssid: p[2], sec: p[3], sig: parseInt(p[4]) || 0, known: false, visible: true })
                }
                for (var j = 0; j < nets.length; j++) nets[j].known = kn.indexOf(nets[j].ssid) >= 0
                for (var k = 0; k < kn.length; k++) {
                    var found = false
                    for (var n = 0; n < nets.length; n++) if (nets[n].ssid === kn[k]) { found = true; break }
                    if (!found) nets.push({ conn: false, ssid: kn[k], sec: "saved", sig: 0, known: true, visible: false })
                }
                nets.sort(function(a, b) { return (b.conn - a.conn) || (b.sig - a.sig) })
                netView.networks = nets
                netView.known = kn
                netView.scanning = false
                scanWatchdog.stop()
            }
        }
    }
    Process { id: connectProc; command: ["bash", "-c", "true"] }
    Process { id: forgetProc; command: ["true"]; onExited: rescanTimer.restart() }
    Timer { id: rescanTimer; interval: 1500; onTriggered: { netData.running = false; netData.running = true; netView.scan() } }
    Timer { id: forgetConfirmTimer; interval: 5000; onTriggered: netView.pendingForgetKey = "" }
    Timer { id: scanWatchdog; interval: 8000; onTriggered: netView.scanning = false }
    Timer {
        id: nmConnectTimeout
        interval: 20000
        onTriggered: {
            if (!netView.nmConnecting) return
            netView.nmConnecting = false
            netView.nmConnectionError = "Connection timed out"
        }
    }
    Process {
        id: rfkillState
        command: ["bash", "-c", "rfkill list wifi 2>/dev/null | grep -qi 'Soft blocked: yes' && echo BLOCKED || echo OK"]
        stdout: StdioCollector { onStreamFinished: netView.wifiBlocked = this.text.trim() === "BLOCKED" }
    }
    Process { id: rfkillToggle; command: ["bash", "-c", "true"] }
    Process {
        id: speedProc
        command: ["bash", "-c",
            "IFACE=$(ip route get 1.1.1.1 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i==\"dev\"){print $(i+1); exit}}'); " +
            "[ -z \"$IFACE\" ] && exit; " +
            "if [ -d /sys/class/net/$IFACE/wireless ]; then " +
            "  R=$(iw dev \"$IFACE\" link 2>/dev/null | sed -n 's/.*tx bitrate: //p' | awk '{print $1\" \"$2; exit}'); " +
            "  [ -n \"$R\" ] && echo \"W:$R\"; " +
            "else S=$(cat /sys/class/net/$IFACE/speed 2>/dev/null); [ -n \"$S\" ] && echo \"E:$S\"; fi"]
        stdout: StdioCollector {
            onStreamFinished: {
                var t = this.text.trim()
                if (t.indexOf("E:") === 0) {
                    var mb = parseInt(t.slice(2)) || 0
                    netView.linkSpeed = mb >= 1000 ? (mb / 1000).toFixed(1).replace(/\.0$/, "") + " Gbit/s" : (mb > 0 ? mb + " Mbit/s" : "")
                } else if (t.indexOf("W:") === 0) netView.linkSpeed = t.slice(2)
                else netView.linkSpeed = ""
            }
        }
    }

    RowLayout {
        anchors.fill: parent
        spacing: 12

        // ── Left Column: Connection Info Card + Cloudflare Speed Test + Controls ──
        ColumnLayout {
            Layout.preferredWidth: 254
            Layout.fillHeight: true
            spacing: 10

            // Active Connection Summary
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 118
                radius: 15
                color: drawer.cardBg
                border.width: 1
                border.color: drawer.cardBorder

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        Rectangle {
                            width: 7; height: 7; radius: 3.5
                            color: netView.mode === "none" ? drawer.tone("#F59E0B", "mid") : drawer.liveGreen
                        }
                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: netView.mode === "wifi" ? "WI-FI ACTIVE" : (netView.mode === "ethernet" ? "ETHERNET ACTIVE" : "DISCONNECTED")
                            color: drawer.muted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                        }
                        Text {
                            visible: netView.iface !== ""
                            textFormat: Text.PlainText
                            text: netView.iface
                            color: drawer.subMuted
                            font.family: root.mono
                            font.pixelSize: 10
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: netView.mode === "wifi"
                            ? (netView.ssid || "Wi-Fi")
                            : (netView.mode === "ethernet" ? "Wired Connection" : "Offline")
                        color: drawer.ink
                        font.family: "Adwaita Sans"
                        font.pixelSize: 17
                        font.weight: Font.Bold
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        visible: netView.ipAddr !== "" || netView.linkSpeed !== ""
                        textFormat: Text.PlainText
                        text: [netView.ipAddr, netView.freq, netView.linkSpeed].filter(function(s) { return s !== "" }).join(" · ")
                        color: drawer.muted
                        font.family: root.mono
                        font.pixelSize: 10
                        elide: Text.ElideRight
                    }

                    Item { Layout.fillHeight: true; Layout.preferredWidth: 1 }

                    RowLayout {
                        Layout.fillWidth: true
                        visible: root.networkMode !== "none"
                        spacing: 10
                        Text {
                            textFormat: Text.PlainText
                            text: "↓ " + root.networkDlRateText
                            color: drawer.liveGreen
                            font.family: root.mono
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                        }
                        Text {
                            textFormat: Text.PlainText
                            text: "↑ " + root.networkUlRateText
                            color: drawer.tone("#60A5FA", "soft")
                            font.family: root.mono
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                        }
                    }
                }
            }

            // Cloudflare Speed Test Card
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 15
                color: drawer.cardBg
                border.width: 1
                border.color: drawer.cardBorder

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: "Speed Test"
                            color: drawer.ink
                            font.family: "Adwaita Sans"
                            font.pixelSize: 12
                            font.weight: Font.Bold
                        }
                        Rectangle {
                            height: 22
                            width: Math.round(spBtnLbl.implicitWidth) + 16
                            radius: 11
                            color: speedTest.running
                                ? Qt.rgba(0.94, 0.27, 0.27, 0.18)
                                : (spBtnM.containsMouse ? drawer.pillHover : drawer.pillBg)
                            border.width: 1
                            border.color: speedTest.running ? "#F87171" : drawer.pillRim

                            Text {
                                id: spBtnLbl
                                anchors.centerIn: parent
                                textFormat: Text.PlainText
                                text: speedTest.running ? "Stop" : (netView.speedTestAttempted ? "Retest" : "Run")
                                color: speedTest.running ? "#FCA5A5" : drawer.ink
                                font.family: "Adwaita Sans"
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                            }
                            MouseArea {
                                id: spBtnM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (speedTest.running) speedTest.cancel()
                                    else {
                                        netView.speedTestAttempted = true
                                        speedTest.start()
                                    }
                                }
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        Repeater {
                            model: [
                                { lbl: "PING", val: netView.formatPing(speedTest.pingMs) },
                                { lbl: "DOWN", val: netView.formatMbps(speedTest.downloadMbps) },
                                { lbl: "UP", val: netView.formatMbps(speedTest.uploadMbps) }
                            ]
                            delegate: Rectangle {
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.preferredHeight: 44
                                radius: 9
                                color: drawer.badgeBg
                                Column {
                                    anchors.centerIn: parent
                                    spacing: 1
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        textFormat: Text.PlainText
                                        text: modelData.val
                                        color: drawer.ink
                                        font.family: root.mono
                                        font.pixelSize: 10
                                        font.weight: Font.Bold
                                    }
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        textFormat: Text.PlainText
                                        text: modelData.lbl
                                        color: drawer.subMuted
                                        font.family: "Adwaita Sans"
                                        font.pixelSize: 9
                                    }
                                }
                            }
                        }
                    }

                    Item { Layout.fillHeight: true; Layout.preferredWidth: 1 }

                    Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: netView.edgeText() + (netView.lastTestStamp !== "" && speedTest.phase === "success" ? (" · " + netView.lastTestStamp) : "")
                        color: drawer.subMuted
                        font.family: root.mono
                        font.pixelSize: 9
                        elide: Text.ElideRight
                    }
                }
            }

            // Bottom Left Quick Actions (Wi-Fi Power + System Settings)
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 30
                spacing: 6

                Rectangle {
                    visible: netView.hasWifi
                    Layout.fillWidth: true
                    Layout.preferredHeight: 30
                    radius: 15
                    color: !netView.wifiBlocked
                        ? Qt.rgba(0.133, 0.773, 0.369, 0.16)
                        : (wtM.containsMouse ? drawer.pillHover : drawer.pillBg)
                    border.width: 1
                    border.color: !netView.wifiBlocked ? Qt.rgba(0.133, 0.773, 0.369, 0.45) : drawer.pillRim

                    Text {
                        anchors.centerIn: parent
                        textFormat: Text.PlainText
                        text: netView.wifiBlocked ? "Wi-Fi: Off" : "Wi-Fi: On"
                        color: !netView.wifiBlocked ? drawer.liveGreen : drawer.ink
                        font.family: "Adwaita Sans"
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                    }
                    MouseArea {
                        id: wtM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: netView.toggleWifi()
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 30
                    radius: 15
                    color: wsM.containsMouse ? drawer.pillHover : drawer.pillBg
                    border.width: 1
                    border.color: drawer.pillRim

                    Text {
                        anchors.centerIn: parent
                        textFormat: Text.PlainText
                        text: "System UI"
                        color: drawer.muted
                        font.family: "Adwaita Sans"
                        font.pixelSize: 11
                        font.weight: Font.Medium
                    }
                    MouseArea {
                        id: wsM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: netView.openWifiSettings()
                    }
                }
            }
        }

        // ── Right Column: Wi-Fi Networks List + Inline Passphrase Prompt ──
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 15
            color: drawer.cardBg
            border.width: 1
            border.color: drawer.cardBorder
            clip: true

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 8

                // Toolbar
                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 26
                    spacing: 6

                    Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: netView.savedOnly
                            ? ("Saved Networks (" + netView.savedCount + ")")
                            : ("Wi-Fi Networks (" + netView.shownNetworks.length + ")")
                        color: drawer.ink
                        font.family: "Adwaita Sans"
                        font.pixelSize: 12
                        font.weight: Font.Bold
                    }

                    Rectangle {
                        visible: netView.hasWifi && !netView.wifiBlocked
                        Layout.preferredWidth: Math.round(savLbl.implicitWidth) + 16
                        Layout.preferredHeight: 24
                        radius: 12
                        color: netView.savedOnly ? drawer.segmentThumbBg : (savM.containsMouse ? drawer.pillHover : drawer.pillBg)
                        border.width: 1; border.color: netView.savedOnly ? Qt.rgba(1, 1, 1, 0.14) : drawer.pillRim
                        Text {
                            id: savLbl
                            anchors.centerIn: parent
                            textFormat: Text.PlainText
                            text: netView.savedOnly ? "Visible" : ("Saved (" + netView.savedCount + ")")
                            color: netView.savedOnly ? drawer.segmentThumbText : drawer.muted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 10
                            font.weight: Font.Medium
                        }
                        MouseArea {
                            id: savM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: netView.savedOnly = !netView.savedOnly
                        }
                    }

                    Rectangle {
                        visible: netView.hasWifi && !netView.wifiBlocked
                        Layout.preferredWidth: Math.round(scLbl.implicitWidth) + 16
                        Layout.preferredHeight: 24
                        radius: 12
                        color: netView.scanning
                            ? (drawer.monoDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0.376, 0.647, 0.980, 0.18))
                            : (scM.containsMouse ? drawer.pillHover : drawer.pillBg)
                        border.width: 1; border.color: netView.scanning ? drawer.tone("#60A5FA") : drawer.pillRim
                        Text {
                            id: scLbl
                            anchors.centerIn: parent
                            textFormat: Text.PlainText
                            text: netView.scanning ? "Scanning…" : "Scan"
                            color: netView.scanning ? drawer.tone("#60A5FA") : drawer.ink
                            font.family: "Adwaita Sans"
                            font.pixelSize: 10
                            font.weight: Font.Medium
                        }
                        MouseArea {
                            id: scM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: netView.scan()
                        }
                    }
                }

                // Inline Password Entry (appears cleanly when connecting to new WPA-Personal SSID)
                Rectangle {
                    visible: netView.nmPasswordSsid !== ""
                    Layout.fillWidth: true
                    Layout.preferredHeight: pwCol.implicitHeight + 16
                    radius: 11
                    color: Qt.rgba(0.376, 0.647, 0.980, 0.10)
                    border.width: 1
                    border.color: Qt.rgba(0.376, 0.647, 0.980, 0.45)

                    ColumnLayout {
                        id: pwCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 8
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                Layout.fillWidth: true
                                textFormat: Text.PlainText
                                text: "Password for " + netView.nmPasswordSsid
                                color: drawer.ink
                                font.family: "Adwaita Sans"
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }
                            Text {
                                visible: netView.nmConnectionError !== ""
                                textFormat: Text.PlainText
                                text: netView.nmConnectionError
                                color: drawer.tone("#FCA5A5")
                                font.family: "Adwaita Sans"
                                font.pixelSize: 10
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 28
                                radius: 8
                                color: drawer.pitchBlack ? "#09090B" : root.panelPaper
                                border.width: 1
                                border.color: pwInput.activeFocus ? drawer.tone("#60A5FA") : drawer.cardBorder

                                TextInput {
                                    id: pwInput
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 8
                                    verticalAlignment: TextInput.AlignVCenter
                                    echoMode: TextInput.Password
                                    color: drawer.ink
                                    font.family: root.mono
                                    font.pixelSize: 11
                                    text: netView.nmPasswordText
                                    onTextChanged: netView.nmPasswordText = text
                                    Keys.onPressed: function(event) {
                                        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                            netView.submitNmPassword()
                                            event.accepted = true
                                        } else if (event.key === Qt.Key_Escape) {
                                            netView.clearNmPassword()
                                            event.accepted = true
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                Layout.preferredWidth: 68
                                Layout.preferredHeight: 28
                                radius: 8
                                color: (netView.nmPasswordText !== "" && !netView.nmConnecting) ? drawer.tone("#60A5FA") : drawer.badgeBg
                                Text {
                                    anchors.centerIn: parent
                                    textFormat: Text.PlainText
                                    text: netView.nmConnecting ? "Joining…" : "Connect"
                                    color: (netView.nmPasswordText !== "" && !netView.nmConnecting) ? "#09090B" : drawer.subMuted
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 10
                                    font.weight: Font.Bold
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    enabled: netView.nmPasswordText !== "" && !netView.nmConnecting
                                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: netView.submitNmPassword()
                                }
                            }

                            Rectangle {
                                Layout.preferredWidth: 52
                                Layout.preferredHeight: 28
                                radius: 8
                                color: drawer.pillBg
                                border.width: 1; border.color: drawer.pillRim
                                Text {
                                    anchors.centerIn: parent
                                    textFormat: Text.PlainText
                                    text: "Cancel"
                                    color: drawer.muted
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 10
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: netView.clearNmPassword()
                                }
                            }
                        }
                    }
                }

                // Error notice
                Text {
                    visible: netView.networkActionError !== ""
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                    text: netView.networkActionError
                    color: drawer.tone("#FCA5A5")
                    font.family: "Adwaita Sans"
                    font.pixelSize: 10
                    elide: Text.ElideRight
                }

                // Scrollable Wi-Fi Network Rows
                Flickable {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentWidth: width
                    contentHeight: netRowsCol.implicitHeight
                    boundsBehavior: Flickable.StopAtBounds
                    clip: true
                    visible: netView.hasWifi && !netView.wifiBlocked && netView.shownNetworks.length > 0

                    Column {
                        id: netRowsCol
                        width: parent.width
                        spacing: 6

                        Repeater {
                            model: netView.shownNetworks
                            delegate: Rectangle {
                                id: netRowCard
                                required property var modelData
                                readonly property string rowKey: netView.networkKey(modelData)
                                readonly property bool forgetArmed: netView.pendingForgetKey === rowKey

                                width: netRowsCol.width
                                height: 48
                                radius: 11
                                color: modelData.conn
                                    ? (drawer.monoDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0.133, 0.773, 0.369, 0.12))
                                    : (netRowM.containsMouse ? drawer.cardHover : drawer.subtleBg)
                                border.width: 1
                                border.color: modelData.conn
                                    ? (drawer.monoDark ? Qt.rgba(1, 1, 1, 0.36) : Qt.rgba(0.133, 0.773, 0.369, 0.45))
                                    : (netRowM.containsMouse ? drawer.hoverRim : drawer.cardBorder)

                                Connections {
                                    target: modelData.network || null
                                    ignoreUnknownSignals: true
                                    function onConnectedChanged() {
                                        if (modelData.network && modelData.network.connected)
                                            netView.handleNmConnected(modelData.network)
                                        netView.refreshNmNetworks()
                                    }
                                    function onKnownChanged() { netView.refreshNmNetworks() }
                                    function onStateChangingChanged() { netView.refreshNmNetworks() }
                                    function onSignalStrengthChanged() { netView.refreshNmNetworks() }
                                    function onConnectionFailed(reason) {
                                        netView.handleNmConnectionFailed(modelData.network, reason)
                                        netView.refreshNmNetworks()
                                    }
                                }

                                MouseArea {
                                    id: netRowM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: netView.activateNetwork(netRowCard.modelData)
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 11
                                    anchors.rightMargin: 9
                                    spacing: 8

                                    // Signal strength glyph
                                    IconText {
                                        text: IconMap.icon(modelData.visible === false
                                            ? "wifi"
                                            : (modelData.sig >= 4 ? "network_wifi"
                                                : modelData.sig === 3 ? "network_wifi_3_bar"
                                                : modelData.sig === 2 ? "network_wifi_2_bar"
                                                : "network_wifi_1_bar"))
                                        font.pixelSize: 16
                                        color: modelData.conn ? drawer.liveGreen : drawer.ink
                                        opacity: modelData.visible === false ? 0.45 : 1.0
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1
                                        Text {
                                            Layout.fillWidth: true
                                            textFormat: Text.PlainText
                                            text: netRowCard.modelData.ssid || "(Hidden SSID)"
                                            color: drawer.ink
                                            font.family: "Adwaita Sans"
                                            font.pixelSize: 12
                                            font.weight: Font.DemiBold
                                            elide: Text.ElideRight
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            textFormat: Text.PlainText
                                            text: (netRowCard.modelData.conn ? "Connected · " : "") + netView.protectionLabel(netRowCard.modelData)
                                            color: netRowCard.modelData.conn ? drawer.liveGreen : drawer.muted
                                            font.family: "Adwaita Sans"
                                            font.pixelSize: 10
                                            elide: Text.ElideRight
                                        }
                                    }

                                    // Forget button for saved networks
                                    Rectangle {
                                        visible: netRowCard.modelData.known === true
                                        Layout.preferredWidth: Math.round(fgLbl.implicitWidth) + 14
                                        Layout.preferredHeight: 24
                                        radius: 12
                                        color: netRowCard.forgetArmed
                                            ? (drawer.monoDark ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(0.94, 0.27, 0.27, 0.25))
                                            : (fgM.containsMouse ? drawer.pillHover : drawer.badgeBg)
                                        border.width: 1
                                        border.color: netRowCard.forgetArmed ? drawer.tone("#F87171") : drawer.pillRim

                                        Text {
                                            id: fgLbl
                                            anchors.centerIn: parent
                                            textFormat: Text.PlainText
                                            text: netRowCard.forgetArmed ? "Confirm" : "Forget"
                                            color: netRowCard.forgetArmed ? drawer.tone("#FCA5A5") : drawer.muted
                                            font.family: "Adwaita Sans"
                                            font.pixelSize: 10
                                        }
                                        MouseArea {
                                            id: fgM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: netView.requestForget(netRowCard.modelData)
                                        }
                                    }

                                    // Connect / Disconnect badge
                                    Rectangle {
                                        Layout.preferredWidth: Math.round(ncLbl.implicitWidth) + 14
                                        Layout.preferredHeight: 24
                                        radius: 12
                                        color: netRowCard.modelData.conn ? drawer.badgeBg : drawer.pillBg
                                        border.width: 1
                                        border.color: drawer.pillRim
                                        Text {
                                            id: ncLbl
                                            anchors.centerIn: parent
                                            textFormat: Text.PlainText
                                            text: netRowCard.modelData.conn ? "Disconnect" : "Connect"
                                            color: drawer.ink
                                            font.family: "Adwaita Sans"
                                            font.pixelSize: 10
                                            font.weight: Font.Medium
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Empty / Off Wi-Fi state
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: !netView.hasWifi || netView.wifiBlocked || netView.shownNetworks.length === 0

                    Column {
                        anchors.centerIn: parent
                        spacing: 6
                        IconText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: IconMap.icon(netView.wifiBlocked || !netView.hasWifi ? "wifi_off" : "wifi")
                            font.pixelSize: 26
                            color: drawer.subMuted
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            textFormat: Text.PlainText
                            text: !netView.hasWifi
                                ? "No wireless adapter detected"
                                : (netView.wifiBlocked
                                    ? "Wi-Fi radio is off"
                                    : (netView.scanning ? "Scanning for networks…" : "No Wi-Fi networks in range"))
                            color: drawer.muted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 12
                        }
                    }
                }
            }
        }
    }
}
