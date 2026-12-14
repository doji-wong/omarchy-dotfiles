import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."
import "../../IconMap.js" as IconMap

Item {
    id: btView

    required property var root
    required property var drawer

    readonly property color btAccent: drawer.tone("#60A5FA")
    function btTint(a) { return Qt.rgba(btAccent.r, btAccent.g, btAccent.b, a) }

    readonly property string subTab: root.notchBluetoothSubTab || "all"

    property bool btOn: false
    property bool scanning: false
    property var devices: []   // [{name, mac, connected, paired}]
    readonly property int numConnected: {
        var n = 0
        for (var i = 0; i < devices.length; i++) if (devices[i].connected) n++
        return n
    }
    property string connCmd: ""

    readonly property var scService: root.soundcoreService
    readonly property var scSnapshot: scService ? scService.snapshot : ({
        name: "Headphones",
        connected: null,
        battery_percentage: null,
        supports_noise_control: false,
        devices: [],
        message: "Reading headset…"
    })
    readonly property bool scConnected: scSnapshot.connected === true
    readonly property bool scBusy: scService ? scService.busy : false
    readonly property bool scSupportsAnc: scSnapshot.supports_noise_control === true
        || (Array.isArray(scSnapshot.noise_modes) && scSnapshot.noise_modes.length > 0)
    readonly property var scAudioProfiles: Array.isArray(scSnapshot.audio_profiles) ? scSnapshot.audio_profiles : []
    readonly property string scActiveCodec: (scSnapshot && scSnapshot.active_codec) ? String(scSnapshot.active_codec) : ""
    readonly property var scDevices: Array.isArray(scSnapshot.devices) ? scSnapshot.devices : []
    readonly property string scName: {
        if (scSnapshot && scSnapshot.name && String(scSnapshot.name).trim() !== "" && String(scSnapshot.name) !== "Headphones")
            return String(scSnapshot.name)
        for (var i = 0; i < devices.length; i++) {
            var d = devices[i]
            if (d.connected && deviceIconName(d) === "headphones")
                return String(d.name || "Headphones")
        }
        for (var j = 0; j < devices.length; j++) {
            var p = devices[j]
            if (p.paired && deviceIconName(p) === "headphones")
                return String(p.name || "Headphones")
        }
        return (scSnapshot && scSnapshot.name) ? String(scSnapshot.name) : "Headphones"
    }
    readonly property var scBattery: scConnected && scSnapshot.battery_percentage !== undefined
        ? scSnapshot.battery_percentage : null
    readonly property string scBatteryText: scBattery === null
        ? ""
        : ((scSnapshot.battery_approximate ? "≈" : "") + scBattery + "%")
    readonly property string scFallbackMac: {
        if (scSnapshot.address) return String(scSnapshot.address)
        for (var i = 0; i < devices.length; i++) {
            var d = devices[i]
            if (d.connected && deviceIconName(d) === "headphones")
                return String(d.mac || "")
        }
        for (var j = 0; j < devices.length; j++) {
            var p = devices[j]
            if (p.paired && deviceIconName(p) === "headphones")
                return String(p.mac || "")
        }
        return ""
    }

    readonly property bool akkoConnected: root.akkoConnected
    readonly property string akkoConnType: root.akkoConnType
    readonly property string akkoConnLabel: root.akkoConnLabel
    readonly property var akkoBattery: root.akkoBattery
    readonly property bool akkoCharging: root.akkoIsCharging
    readonly property var akkoInterfaces: root.akkoInterfaces
    readonly property string akkoBtMac: (akkoInterfaces && akkoInterfaces.bluetooth && akkoInterfaces.bluetooth.mac)
        ? String(akkoInterfaces.bluetooth.mac) : ""
    readonly property bool akkoBtPaired: !!(akkoInterfaces && akkoInterfaces.bluetooth && akkoInterfaces.bluetooth.paired)
    readonly property bool akkoBtConnected: !!(akkoInterfaces && akkoInterfaces.bluetooth && akkoInterfaces.bluetooth.connected)

    readonly property var ds4Data: root.ds4Data
    readonly property bool ds4Connected: root.ds4Connected
    readonly property string ds4ConnType: root.ds4ConnType
    readonly property string ds4ConnLabel: root.ds4ConnLabel
    readonly property string ds4ModelName: root.ds4ModelName
    readonly property var ds4Battery: root.ds4Battery
    readonly property bool ds4Charging: root.ds4IsCharging
    readonly property var ds4Interfaces: root.ds4Interfaces
    readonly property var ds4Config: root.ds4Config
    readonly property string ds4EffectiveHex: root.ds4EffectiveHex
    readonly property string ds4BtMac: (ds4Interfaces && ds4Interfaces.bluetooth && ds4Interfaces.bluetooth.mac)
        ? String(ds4Interfaces.bluetooth.mac) : ""
    readonly property bool ds4BtPaired: !!(ds4Interfaces && ds4Interfaces.bluetooth && ds4Interfaces.bluetooth.paired)
    readonly property bool ds4BtConnected: !!(ds4Interfaces && ds4Interfaces.bluetooth && ds4Interfaces.bluetooth.connected)
    readonly property bool ds4UsbPresent: !!(ds4Interfaces && ds4Interfaces.usb && ds4Interfaces.usb.present)
    readonly property string ds4BatteryText: ds4Connected && ds4Battery !== null ? (ds4Battery + "%") : ""
    readonly property color ds4Accent: {
        if (!ds4Connected) return drawer.muted
        if (drawer.monoDark) return "#FFFFFF"
        if (!drawer.pitchBlack) return drawer.accent
        var c = Qt.color(ds4EffectiveHex || "#3B82F6")
        var lum = 0.299 * c.r + 0.587 * c.g + 0.114 * c.b
        if (lum < 0.14) return ds4ConnType === "usb" ? drawer.liveGreen : btAccent
        return c
    }

    readonly property bool hasAkko: {
        if (akkoConnected || akkoBtPaired) return true
        if (akkoInterfaces && ((akkoInterfaces.wired && akkoInterfaces.wired.present)
            || (akkoInterfaces.wireless_24g && akkoInterfaces.wireless_24g.present))) return true
        for (var i = 0; i < devices.length; i++) {
            if (/akko|5075|v3151/i.test(String(devices[i].name || ""))) return true
        }
        return false
    }
    readonly property bool hasSoundcore: scConnected || scFallbackMac !== ""
    readonly property bool hasDs4: {
        if (ds4Connected || ds4BtPaired || ds4UsbPresent) return true
        for (var i = 0; i < devices.length; i++) {
            if (/wireless controller|dualshock/i.test(String(devices[i].name || ""))) return true
        }
        return false
    }
    readonly property bool hasAnyDriverDevice: hasAkko || hasSoundcore || hasDs4

    function deviceIconName(dev) {
        if (!dev) return "bluetooth"
        var ic = String(dev.icon || "").toLowerCase()
        var nm = String(dev.name || "").toLowerCase()
        if (ic.indexOf("headset") !== -1 || ic.indexOf("headphone") !== -1 || /headphone|headset|buds|airpod|soundcore|sony wh|sony wf|q20i|earbud/i.test(nm))
            return "headphones"
        if (ic.indexOf("audio") !== -1 || /speaker|jbl|bose|marshall|soundbar/i.test(nm))
            return "speaker"
        if (ic.indexOf("keyboard") !== -1 || /keyboard|akko|keychron|hhkb|5075/i.test(nm))
            return "keyboard"
        if (ic.indexOf("mouse") !== -1 || /mouse|mx master|logi|viper|deathadder/i.test(nm))
            return "mouse"
        if (ic.indexOf("gaming") !== -1 || ic.indexOf("joystick") !== -1 || /controller|dualshock|dualsense|xbox|gamepad|pro controller/i.test(nm))
            return "sports_esports"
        return dev.connected ? "bluetooth_connected" : "bluetooth"
    }

    function driverTagForDevice(dev) {
        if (!dev) return null
        var mac = String(dev.mac || "").toUpperCase()
        var name = String(dev.name || "")
        if ((akkoBtMac !== "" && mac === akkoBtMac.toUpperCase()) || /akko|5075|v3151/i.test(name))
            return { id: "akko", label: "AKKO" }
        var scMac = scFallbackMac.toUpperCase()
        if ((scMac !== "" && mac === scMac) || /soundcore|q20i|a3004/i.test(name) || deviceIconName(dev) === "headphones") {
            var shortLbl = name.replace(/^soundcore\s+/i, "").trim()
            if (shortLbl.length > 10) {
                var parts = shortLbl.split(/\s+/)
                shortLbl = parts.length > 1 ? parts[parts.length - 1] : shortLbl.slice(0, 10)
            }
            return { id: "soundcore", label: shortLbl || "Audio" }
        }
        var ds4Mac = ds4BtMac.toUpperCase()
        if ((ds4Mac !== "" && mac === ds4Mac) || /wireless controller|dualshock/i.test(name))
            return { id: "ds4", label: "DS4" }
        return null
    }

    function refresh() {
        btData.running = false
        btData.running = true
    }

    function connectMac(mac, shouldDisconnect) {
        if (connProc.running) return
        var clean = String(mac || "")
        if (!/^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$/.test(clean)) return
        connCmd = (shouldDisconnect ? "bluetoothctl disconnect " : "bluetoothctl connect ") + clean
        connProc.running = true
    }

    function activateDevice(device) {
        if (!device || connProc.running) return
        var mac = String(device.mac || "")
        if (!/^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$/.test(mac)) return
        if (device.connected) {
            connCmd = "bluetoothctl disconnect " + mac
        } else if (device.paired) {
            connCmd = "bluetoothctl connect " + mac
        } else {
            connCmd = "bluetoothctl trust " + mac
                + " && bluetoothctl pair " + mac
                + " && bluetoothctl connect " + mac
        }
        connProc.running = true
    }

    Component.onCompleted: {
        refresh()
        root.refreshAkko()
        root.refreshDs4()
        if (scService) {
            scService.setPanelOpen(btView, true)
            scService.refresh()
        }
    }
    Component.onDestruction: {
        if (scService) scService.setPanelOpen(btView, false)
    }

    Process {
        id: btData
        command: ["bash", "-c",
            "if bluetoothctl show 2>/dev/null | grep -q 'Powered: yes'; then " +
            "  echo ON; " +
            "  conn=$(bluetoothctl devices Connected 2>/dev/null | awk '{print $2}'); " +
            "  paired=$(bluetoothctl devices Paired 2>/dev/null | awk '{print $2}'); " +
            "  bluetoothctl devices 2>/dev/null | while read -r _ mac rest; do " +
            "    c=0; p=0; bat=''; icon=''; " +
            "    printf '%s\\n' \"$conn\"   | grep -qx \"$mac\" && c=1; " +
            "    printf '%s\\n' \"$paired\" | grep -qx \"$mac\" && p=1; " +
            "    if [ \"$c\" = \"1\" ] || [ \"$p\" = \"1\" ]; then " +
            "      info=$(bluetoothctl info \"$mac\" 2>/dev/null); " +
            "      bat=$(printf '%s\\n' \"$info\" | sed -n 's/.*Battery Percentage:.*(\\([0-9]\\+\\)).*/\\1/p' | head -n1); " +
            "      icon=$(printf '%s\\n' \"$info\" | awk '/^[[:space:]]*Icon:/ {print $2; exit}'); " +
            "    fi; " +
            "    echo \"$c|$p|$bat|$icon|$mac|$rest\"; " +
            "  done; " +
            "else echo OFF; fi"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                var lines = this.text.trim().split("\n")
                if (lines[0] !== "ON") { btView.btOn = false; btView.devices = []; return }
                btView.btOn = true
                var devs = []
                for (var i = 1; i < lines.length; i++) {
                    var parts = lines[i].split("|")
                    if (parts.length < 6) continue
                    var batStr = parts[2].trim()
                    var batVal = batStr !== "" && !isNaN(Number(batStr)) ? Number(batStr) : null
                    var iconVal = parts[3].trim()
                    var macVal = parts[4].trim()
                    var name = parts.slice(5).join("|").trim()
                    if (!name || name === macVal) name = macVal
                    devs.push({
                        connected: parts[0] === "1",
                        paired:    parts[1] === "1",
                        battery:   batVal,
                        icon:      iconVal,
                        mac:       macVal,
                        name:      name
                    })
                }
                devs.sort(function(a, b) {
                    var ra = a.connected ? 0 : a.paired ? 1 : 2
                    var rb = b.connected ? 0 : b.paired ? 1 : 2
                    return ra - rb
                })
                btView.devices = devs
            }
        }
    }

    Process {
        id: powerProc
        command: ["bash", "-c", "bluetoothctl power " + (btView.btOn ? "off" : "on")]
        onExited: {
            btView.refresh()
            root.refreshAkko()
            root.refreshDs4()
            if (btView.scService) btView.scService.refresh()
        }
    }

    Process {
        id: scanProc
        command: ["bash", "-c", "bluetoothctl --timeout 10 scan on >/dev/null 2>&1"]
        onRunningChanged: { btView.scanning = running; if (!running) btView.refresh() }
    }

    Timer {
        interval: 1500
        repeat: true
        running: btView.scanning && btView.visible
        onTriggered: btView.refresh()
    }

    Process {
        id: connProc
        command: ["bash", "-c", btView.connCmd]
        onExited: {
            btView.refresh()
            root.refreshAkko()
            root.refreshDs4()
            if (btView.scService) btView.scService.refresh()
        }
    }

    Process { id: btRunner; command: ["bash", "-c", root.launchBtCmd] }

    // ── Shared Pill Button Component ──
    component DriverActionPill: Rectangle {
        id: ap
        property string label: ""
        property bool highlighted: false
        property bool activeEnabled: true
        signal triggered()

        Layout.preferredWidth: Math.round(apText.implicitWidth) + 20
        Layout.preferredHeight: 28
        radius: 14
        opacity: activeEnabled ? 1.0 : 0.45
        color: highlighted
            ? btView.btTint(0.18)
            : (apMouse.containsMouse && activeEnabled ? btView.drawer.pillHover : btView.drawer.pillBg)
        border.width: 1
        border.color: highlighted ? btView.btAccent : btView.drawer.pillRim

        Behavior on color { ColorAnimation { duration: 120 } }

        Text {
            id: apText
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: ap.label
            color: ap.highlighted ? btView.btAccent : btView.drawer.ink
            font.family: "Adwaita Sans"
            font.pixelSize: 11
            font.weight: ap.highlighted ? Font.DemiBold : Font.Medium
        }

        MouseArea {
            id: apMouse
            anchors.fill: parent
            hoverEnabled: true
            enabled: ap.activeEnabled
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: ap.triggered()
        }
    }

    // ── Vector Hardware Prototype: AKKO 5075B Plus (75% Mechanical Keyboard + Knob) ──
    component AkkoKeyboardVisual: Canvas {
        id: akVis
        property bool active: false
        property color accentColor: btView.drawer.liveGreen
        property bool pitchBlack: btView.drawer.pitchBlack || btView.drawer.monoDark
        property color inkColor: btView.drawer.ink

        implicitWidth: 148
        implicitHeight: 50
        antialiasing: true
        onActiveChanged: requestPaint()
        onAccentColorChanged: requestPaint()
        onPitchBlackChanged: requestPaint()
        onInkColorChanged: requestPaint()
        Component.onCompleted: requestPaint()

        onPaint: {
            var ctx = getContext("2d")
            ctx.reset()

            var w = width
            var h = height
            var bx = 6
            var by = 3
            var bw = w - 12
            var bh = h - 6
            var br = 6

            function roundRect(x, y, rw, rh, rad) {
                ctx.beginPath()
                ctx.moveTo(x + rad, y)
                ctx.lineTo(x + rw - rad, y)
                ctx.quadraticCurveTo(x + rw, y, x + rw, y + rad)
                ctx.lineTo(x + rw, y + rh - rad)
                ctx.quadraticCurveTo(x + rw, y + rh, x + rw - rad, y + rh)
                ctx.lineTo(x + rad, y + rh)
                ctx.quadraticCurveTo(x, y + rh, x, y + rh - rad)
                ctx.lineTo(x, y + rad)
                ctx.quadraticCurveTo(x, y, x + rad, y)
                ctx.closePath()
            }

            // Subtle underglow / side-LED rim when connected
            if (akVis.active) {
                ctx.strokeStyle = Qt.rgba(akVis.accentColor.r, akVis.accentColor.g, akVis.accentColor.b, 0.30)
                ctx.lineWidth = 3
                roundRect(bx - 1, by - 1, bw + 2, bh + 2, br + 1)
                ctx.stroke()
            }

            // Keyboard chassis
            var ic = akVis.inkColor
            ctx.fillStyle = akVis.pitchBlack ? "#18181D" : Qt.rgba(ic.r, ic.g, ic.b, 0.08)
            ctx.strokeStyle = akVis.active
                ? Qt.rgba(akVis.accentColor.r, akVis.accentColor.g, akVis.accentColor.b, 0.55)
                : (akVis.pitchBlack ? "rgba(255,255,255,0.16)" : Qt.rgba(ic.r, ic.g, ic.b, 0.28))
            ctx.lineWidth = 1.2
            roundRect(bx, by, bw, bh, br)
            ctx.fill()
            ctx.stroke()

            // Side-edge RGB strips (signature 5075B feature)
            ctx.fillStyle = akVis.active
                ? Qt.rgba(akVis.accentColor.r, akVis.accentColor.g, akVis.accentColor.b, 0.85)
                : Qt.rgba(ic.r, ic.g, ic.b, 0.18)
            roundRect(bx - 2, by + 9, 2, bh - 18, 1)
            ctx.fill()
            roundRect(bx + bw, by + 9, 2, bh - 18, 1)
            ctx.fill()

            // Keycap matrix (5 rows, 75% layout)
            var px = bx + 5
            var py = by + 4.5
            var iw = bw - 10
            var rowH = 5.4
            var rowGap = 2.0
            var keyBase = akVis.pitchBlack ? "rgba(255,255,255,0.14)" : Qt.rgba(ic.r, ic.g, ic.b, 0.22)
            var keyMod = akVis.pitchBlack ? "rgba(255,255,255,0.09)" : Qt.rgba(ic.r, ic.g, ic.b, 0.14)
            var keyAcc = akVis.active
                ? Qt.rgba(akVis.accentColor.r, akVis.accentColor.g, akVis.accentColor.b, 0.82)
                : Qt.rgba(ic.r, ic.g, ic.b, 0.22)

            // Row 0: Esc + F-clusters + Rotary Knob
            var y0 = py
            ctx.fillStyle = keyAcc
            roundRect(px, y0, 7, rowH, 1.3); ctx.fill() // Esc
            var fx = px + 10
            for (var c = 0; c < 3; c++) {
                ctx.fillStyle = (c === 1) ? keyMod : keyBase
                for (var k = 0; k < 4; k++) {
                    roundRect(fx + k * 7.2, y0, 5.8, rowH, 1.2); ctx.fill()
                }
                fx += 31.5
            }
            // Top-right Rotary Knob
            ctx.beginPath()
            ctx.arc(px + iw - 4.5, y0 + rowH / 2, 3.3, 0, Math.PI * 2)
            ctx.fillStyle = akVis.active ? keyAcc : Qt.rgba(ic.r, ic.g, ic.b, 0.28)
            ctx.fill()
            ctx.strokeStyle = akVis.pitchBlack ? "#0D0D10" : Qt.rgba(ic.r, ic.g, ic.b, 0.35)
            ctx.lineWidth = 0.8
            ctx.stroke()

            // Row 1: Number row
            var y1 = y0 + rowH + rowGap
            for (var i1 = 0; i1 < 13; i1++) {
                ctx.fillStyle = keyBase
                roundRect(px + i1 * 7.6, y1, 6.2, rowH, 1.2); ctx.fill()
            }
            ctx.fillStyle = keyMod
            roundRect(px + 13 * 7.6, y1, 13.5, rowH, 1.2); ctx.fill() // Backspace
            roundRect(px + iw - 8.5, y1, 8.5, rowH, 1.2); ctx.fill() // Del

            // Row 2: QWERTY
            var y2 = y1 + rowH + rowGap
            ctx.fillStyle = keyMod
            roundRect(px, y2, 10.5, rowH, 1.2); ctx.fill() // Tab
            ctx.fillStyle = keyBase
            for (var i2 = 0; i2 < 12; i2++) {
                roundRect(px + 12 + i2 * 7.5, y2, 6.1, rowH, 1.2); ctx.fill()
            }
            ctx.fillStyle = keyMod
            roundRect(px + 12 + 12 * 7.5, y2, 10.5, rowH, 1.2); ctx.fill()
            roundRect(px + iw - 8.5, y2, 8.5, rowH, 1.2); ctx.fill()

            // Row 3: Home row + Accent Enter
            var y3 = y2 + rowH + rowGap
            ctx.fillStyle = keyMod
            roundRect(px, y3, 12.5, rowH, 1.2); ctx.fill() // Caps
            ctx.fillStyle = keyBase
            for (var i3 = 0; i3 < 11; i3++) {
                roundRect(px + 14 + i3 * 7.4, y3, 6.0, rowH, 1.2); ctx.fill()
            }
            ctx.fillStyle = keyAcc
            roundRect(px + 14 + 11 * 7.4, y3, 16.5, rowH, 1.2); ctx.fill() // Enter
            ctx.fillStyle = keyMod
            roundRect(px + iw - 8.5, y3, 8.5, rowH, 1.2); ctx.fill()

            // Row 4: Bottom row + Spacebar + Arrow cluster
            var y4 = y3 + rowH + rowGap
            ctx.fillStyle = keyMod
            roundRect(px, y4, 9, rowH, 1.2); ctx.fill()
            roundRect(px + 10.5, y4, 9, rowH, 1.2); ctx.fill()
            roundRect(px + 21, y4, 9, rowH, 1.2); ctx.fill()
            ctx.fillStyle = keyBase
            roundRect(px + 31.5, y4, 43, rowH, 1.4); ctx.fill() // Spacebar
            ctx.fillStyle = keyMod
            roundRect(px + 76, y4, 8, rowH, 1.2); ctx.fill()
            roundRect(px + 85.5, y4, 8, rowH, 1.2); ctx.fill()
            // Arrow cluster
            ctx.fillStyle = keyAcc
            roundRect(px + iw - 23.5, y4, 6.8, rowH, 1.2); ctx.fill()
            roundRect(px + iw - 15.5, y4, 6.8, rowH, 1.2); ctx.fill()
            roundRect(px + iw - 7.5, y4, 6.8, rowH, 1.2); ctx.fill()
        }
    }

    // ── Vector Hardware Prototype: Soundcore Q20i (Over-Ear ANC Headphones) ──
    component SoundcoreHeadphoneVisual: Canvas {
        id: scVis
        property bool active: false
        property string noiseMode: ""
        property color accentColor: btView.btAccent
        property bool pitchBlack: btView.drawer.pitchBlack || btView.drawer.monoDark
        property color inkColor: btView.drawer.ink

        implicitWidth: 120
        implicitHeight: 50
        antialiasing: true
        onActiveChanged: requestPaint()
        onNoiseModeChanged: requestPaint()
        onAccentColorChanged: requestPaint()
        onPitchBlackChanged: requestPaint()
        onInkColorChanged: requestPaint()
        Component.onCompleted: requestPaint()

        onPaint: {
            var ctx = getContext("2d")
            ctx.reset()

            var cx = width / 2
            var cy = height / 2 + 2

            function roundRect(x, y, rw, rh, rad) {
                ctx.beginPath()
                ctx.moveTo(x + rad, y)
                ctx.lineTo(x + rw - rad, y)
                ctx.quadraticCurveTo(x + rw, y, x + rw, y + rad)
                ctx.lineTo(x + rw, y + rh - rad)
                ctx.quadraticCurveTo(x + rw, y + rh, x + rw - rad, y + rh)
                ctx.lineTo(x + rad, y + rh)
                ctx.quadraticCurveTo(x, y + rh, x, y + rh - rad)
                ctx.lineTo(x, y + rad)
                ctx.quadraticCurveTo(x, y, x + rad, y)
                ctx.closePath()
            }

            var ic = scVis.inkColor
            var bandColor = scVis.pitchBlack ? "#27272E" : Qt.rgba(ic.r, ic.g, ic.b, 0.22)
            var cupFill = scVis.pitchBlack ? "#1B1B21" : Qt.rgba(ic.r, ic.g, ic.b, 0.14)
            var rimColor = scVis.active
                ? Qt.rgba(scVis.accentColor.r, scVis.accentColor.g, scVis.accentColor.b, 0.72)
                : (scVis.pitchBlack ? "rgba(255,255,255,0.22)" : Qt.rgba(ic.r, ic.g, ic.b, 0.34))

            // ANC / Transparency acoustic wave arcs on sides when connected
            if (scVis.active) {
                var waveCol = scVis.noiseMode === "Transparency" ? btView.drawer.liveGreen : scVis.accentColor
                ctx.lineCap = "round"
                for (var r = 0; r < 2; r++) {
                    var rad = 28 + r * 7
                    ctx.strokeStyle = Qt.rgba(waveCol.r, waveCol.g, waveCol.b, r === 0 ? 0.50 : 0.24)
                    ctx.lineWidth = 1.4
                    ctx.beginPath()
                    ctx.arc(cx, cy + 5, rad, Math.PI * 0.84, Math.PI * 1.16)
                    ctx.stroke()
                    ctx.beginPath()
                    ctx.arc(cx, cy + 5, rad, -Math.PI * 0.16, Math.PI * 0.16)
                    ctx.stroke()
                }
            }

            // Outer headband arch
            ctx.lineCap = "round"
            ctx.strokeStyle = scVis.active
                ? Qt.rgba(scVis.accentColor.r, scVis.accentColor.g, scVis.accentColor.b, 0.55)
                : Qt.rgba(ic.r, ic.g, ic.b, 0.22)
            ctx.lineWidth = 5.2
            ctx.beginPath()
            ctx.arc(cx, cy + 4, 21, Math.PI * 1.07, Math.PI * 1.93)
            ctx.stroke()

            // Inner headband cushion
            ctx.strokeStyle = bandColor
            ctx.lineWidth = 2.8
            ctx.beginPath()
            ctx.arc(cx, cy + 4, 19.5, Math.PI * 1.22, Math.PI * 1.78)
            ctx.stroke()

            // Left & Right earcup housings + plush cushions
            var sides = [-1, 1]
            for (var s = 0; s < sides.length; s++) {
                var dir = sides[s]
                var cupX = cx + dir * 18 - (dir < 0 ? 7 : 3)
                var cupY = cy + 2

                // Outer earcup shell
                ctx.fillStyle = cupFill
                ctx.strokeStyle = rimColor
                ctx.lineWidth = 1.3
                roundRect(cupX, cupY, 10, 18, 4.5)
                ctx.fill()
                ctx.stroke()

                // Soundcore metallic accent ring / logo dot
                ctx.fillStyle = scVis.active
                    ? Qt.rgba(scVis.accentColor.r, scVis.accentColor.g, scVis.accentColor.b, 0.85)
                    : Qt.rgba(ic.r, ic.g, ic.b, 0.20)
                roundRect(cupX + (dir < 0 ? 2.2 : 5.8), cupY + 5, 2, 8, 1)
                ctx.fill()

                // Inner plush earpad cushion
                var padX = cx + dir * 13 - (dir < 0 ? 4 : 1)
                ctx.fillStyle = scVis.pitchBlack ? "#2B2B33" : Qt.rgba(ic.r, ic.g, ic.b, 0.24)
                roundRect(padX, cupY + 1.5, 5, 15, 2.5)
                ctx.fill()
            }
        }
    }

    // ── Vector Hardware Prototype: Sony DualShock 4 (CUH-ZCT1 / ZCT2) ──
    component Ds4ControllerVisual: Canvas {
        id: dsVis
        property bool active: false
        property bool previewGlow: false
        property bool detailed: false
        property bool themeAdaptive: false
        property color lightbarColor: Qt.color("#3B82F6")
        property color accentColor: btView.ds4Accent
        property string flashMode: "solid"
        property bool pitchBlack: btView.drawer.pitchBlack || btView.drawer.monoDark
        property bool monoDark: btView.drawer.monoDark
        property bool lightSurface: btView.drawer.lightSurface
        property color inkColor: btView.drawer.ink
        property real pulseLevel: 1.0

        implicitWidth: 136
        implicitHeight: 54
        antialiasing: true
        onActiveChanged: requestPaint()
        onPreviewGlowChanged: requestPaint()
        onDetailedChanged: requestPaint()
        onThemeAdaptiveChanged: requestPaint()
        onLightbarColorChanged: requestPaint()
        onAccentColorChanged: requestPaint()
        onFlashModeChanged: {
            if (flashMode === "solid") pulseLevel = 1.0
            requestPaint()
        }
        onPitchBlackChanged: requestPaint()
        onMonoDarkChanged: requestPaint()
        onLightSurfaceChanged: requestPaint()
        onInkColorChanged: requestPaint()
        onPulseLevelChanged: requestPaint()
        Component.onCompleted: requestPaint()

        Timer {
            interval: 60
            repeat: true
            running: dsVis.visible && (dsVis.active || dsVis.previewGlow) && dsVis.flashMode !== "solid"
            property real phase: 0
            onTriggered: {
                if (dsVis.flashMode === "pulse") {
                    phase = (phase + 0.14) % (Math.PI * 2)
                    dsVis.pulseLevel = 0.25 + 0.75 * (0.5 + 0.5 * Math.sin(phase))
                } else if (dsVis.flashMode === "blink") {
                    phase = (phase + 0.35) % (Math.PI * 2)
                    dsVis.pulseLevel = Math.sin(phase) >= 0 ? 1.0 : 0.12
                } else if (dsVis.flashMode === "strobe") {
                    phase = (phase + 0.45) % (Math.PI * 2)
                    dsVis.pulseLevel = (phase < 1.2) ? 1.0 : 0.10
                }
            }
        }

        onPaint: {
            var ctx = getContext("2d")
            ctx.reset()

            var ic = dsVis.inkColor
            var lb = dsVis.lightbarColor
            if (dsVis.themeAdaptive) {
                if (dsVis.monoDark) lb = Qt.color("#FFFFFF")
                else if (!btView.drawer.pitchBlack) lb = btView.drawer.accent
            }
            var lbLum = 0.299 * lb.r + 0.587 * lb.g + 0.114 * lb.b
            var lbOn = lbLum > 0.04
            var showGlow = (dsVis.active || dsVis.previewGlow) && lbOn
            var glowAlpha = (dsVis.active ? 1.0 : 0.68) * dsVis.pulseLevel

            var s = Math.min(width / 138.0, height / 78.0)
            ctx.save()
            ctx.translate(width / 2, height / 2 + 2 * s)
            ctx.scale(s, s)

            function roundRect(x, y, rw, rh, rad) {
                ctx.beginPath()
                ctx.moveTo(x + rad, y)
                ctx.lineTo(x + rw - rad, y)
                ctx.quadraticCurveTo(x + rw, y, x + rw, y + rad)
                ctx.lineTo(x + rw, y + rh - rad)
                ctx.quadraticCurveTo(x + rw, y + rh, x + rw - rad, y + rh)
                ctx.lineTo(x + rad, y + rh)
                ctx.quadraticCurveTo(x, y + rh, x, y + rh - rad)
                ctx.lineTo(x, y + rad)
                ctx.quadraticCurveTo(x, y, x + rad, y)
                ctx.closePath()
            }

            // L1 / R1 / L2 / R2 shoulder triggers
            var trigFill = dsVis.pitchBlack ? "#22222A" : Qt.rgba(ic.r, ic.g, ic.b, 0.16)
            var trigRim = dsVis.pitchBlack ? "rgba(255,255,255,0.16)" : Qt.rgba(ic.r, ic.g, ic.b, 0.28)
            ctx.fillStyle = trigFill
            ctx.strokeStyle = trigRim
            ctx.lineWidth = 1.0
            roundRect(-41, -27, 17, 7, 3); ctx.fill(); ctx.stroke()
            roundRect(24, -27, 17, 7, 3); ctx.fill(); ctx.stroke()

            // Outer Lightbar aura when glowing
            if (showGlow) {
                ctx.fillStyle = Qt.rgba(lb.r, lb.g, lb.b, 0.24 * glowAlpha)
                roundRect(-22, -30, 44, 10, 5)
                ctx.fill()
            }

            // Ergonomic DualShock 4 Chassis Path
            ctx.beginPath()
            ctx.moveTo(-22, -23)
            ctx.lineTo(22, -23)
            ctx.bezierCurveTo(36, -23, 46, -18, 49, -6)
            ctx.bezierCurveTo(53, 8, 56, 20, 49, 27)
            ctx.bezierCurveTo(43, 32, 34, 28, 30, 17)
            ctx.bezierCurveTo(27, 10, 22, 10, 15, 10)
            ctx.lineTo(-15, 10)
            ctx.bezierCurveTo(-22, 10, -27, 10, -30, 17)
            ctx.bezierCurveTo(-34, 28, -43, 32, -49, 27)
            ctx.bezierCurveTo(-56, 20, -53, 8, -49, -6)
            ctx.bezierCurveTo(-46, -18, -36, -23, -22, -23)
            ctx.closePath()

            ctx.fillStyle = dsVis.pitchBlack ? "#18181E" : Qt.rgba(ic.r, ic.g, ic.b, 0.10)
            ctx.fill()
            ctx.strokeStyle = dsVis.active
                ? Qt.rgba(dsVis.accentColor.r, dsVis.accentColor.g, dsVis.accentColor.b, 0.65)
                : (dsVis.pitchBlack ? "rgba(255,255,255,0.20)" : Qt.rgba(ic.r, ic.g, ic.b, 0.34))
            ctx.lineWidth = 1.25
            ctx.stroke()

            // Top RGB Lightbar Strip
            ctx.fillStyle = showGlow
                ? Qt.rgba(lb.r, lb.g, lb.b, 0.95 * glowAlpha)
                : (dsVis.pitchBlack ? "rgba(255,255,255,0.14)" : Qt.rgba(ic.r, ic.g, ic.b, 0.20))
            roundRect(-17, -25.5, 34, 4, 2)
            ctx.fill()

            // Touchpad (center-top with subtle v2 lightbar slit)
            ctx.fillStyle = dsVis.pitchBlack ? "#23232C" : Qt.rgba(ic.r, ic.g, ic.b, 0.16)
            ctx.strokeStyle = dsVis.pitchBlack ? "rgba(255,255,255,0.12)" : Qt.rgba(ic.r, ic.g, ic.b, 0.24)
            ctx.lineWidth = 0.9
            roundRect(-16, -21, 32, 17, 3)
            ctx.fill()
            ctx.stroke()

            if (showGlow) {
                ctx.fillStyle = Qt.rgba(lb.r, lb.g, lb.b, 0.72 * glowAlpha)
                roundRect(-13, -19.2, 26, 1.8, 0.9)
                ctx.fill()
            }

            // Share & Options buttons
            var optCol = dsVis.pitchBlack ? "rgba(255,255,255,0.22)" : Qt.rgba(ic.r, ic.g, ic.b, 0.28)
            ctx.fillStyle = optCol
            roundRect(-22, -17, 3, 6, 1.5); ctx.fill()
            roundRect(19, -17, 3, 6, 1.5); ctx.fill()

            // Left D-Pad cross (-34, -8)
            var ctrlFill = dsVis.pitchBlack ? "#2C2C36" : Qt.rgba(ic.r, ic.g, ic.b, 0.26)
            ctx.fillStyle = ctrlFill
            roundRect(-36.5, -16, 5, 16, 1.3); ctx.fill()
            roundRect(-42, -10.5, 16, 5, 1.3); ctx.fill()

            // Right Face Buttons (+34, -8): Triangle, Circle, Cross, Square
            var faceBtns = [
                { x: 34, y: -14.5, col: "#34D399" },
                { x: 40.5, y: -8,  col: "#F87171" },
                { x: 34, y: -1.5,  col: "#60A5FA" },
                { x: 27.5, y: -8,  col: "#F472B6" }
            ]
            for (var f = 0; f < faceBtns.length; f++) {
                var fb = faceBtns[f]
                ctx.beginPath()
                ctx.arc(fb.x, fb.y, 2.5, 0, Math.PI * 2)
                ctx.fillStyle = dsVis.pitchBlack ? "#2B2B35" : Qt.rgba(ic.r, ic.g, ic.b, 0.22)
                ctx.fill()
                if (dsVis.detailed || dsVis.active) {
                    if (dsVis.monoDark || (dsVis.themeAdaptive && !btView.drawer.pitchBlack)) {
                        ctx.strokeStyle = Qt.rgba(ic.r, ic.g, ic.b, dsVis.active ? 0.58 : 0.28)
                    } else {
                        var fc = Qt.color(fb.col)
                        ctx.strokeStyle = Qt.rgba(fc.r, fc.g, fc.b, dsVis.active ? 0.85 : 0.48)
                    }
                    ctx.lineWidth = 0.85
                    ctx.stroke()
                }
            }

            // Dual Symmetrical Analog Sticks (-15, +5) & (+15, +5)
            var sticks = [-15, 15]
            for (var st = 0; st < sticks.length; st++) {
                var sx = sticks[st]
                var sy = 4.5
                ctx.beginPath()
                ctx.arc(sx, sy, 7.6, 0, Math.PI * 2)
                ctx.fillStyle = dsVis.pitchBlack ? "#111116" : Qt.rgba(ic.r, ic.g, ic.b, 0.14)
                ctx.fill()
                ctx.strokeStyle = dsVis.pitchBlack ? "rgba(255,255,255,0.12)" : Qt.rgba(ic.r, ic.g, ic.b, 0.24)
                ctx.lineWidth = 0.85
                ctx.stroke()

                ctx.beginPath()
                ctx.arc(sx, sy, 5.2, 0, Math.PI * 2)
                ctx.fillStyle = dsVis.pitchBlack ? "#2C2C37" : Qt.rgba(ic.r, ic.g, ic.b, 0.28)
                ctx.fill()
                ctx.strokeStyle = dsVis.pitchBlack ? "rgba(255,255,255,0.18)" : Qt.rgba(ic.r, ic.g, ic.b, 0.34)
                ctx.lineWidth = 0.7
                ctx.stroke()
            }

            // Center PS Home Button
            ctx.beginPath()
            ctx.arc(0, 4.5, 3.2, 0, Math.PI * 2)
            ctx.fillStyle = dsVis.pitchBlack ? "#262630" : Qt.rgba(ic.r, ic.g, ic.b, 0.25)
            ctx.fill()
            ctx.strokeStyle = showGlow
                ? Qt.rgba(lb.r, lb.g, lb.b, 0.75 * glowAlpha)
                : (dsVis.pitchBlack ? "rgba(255,255,255,0.20)" : Qt.rgba(ic.r, ic.g, ic.b, 0.32))
            ctx.lineWidth = 0.9
            ctx.stroke()

            // Speaker grill micro-dots (between touchpad and PS button)
            if (dsVis.detailed) {
                ctx.fillStyle = dsVis.pitchBlack ? "rgba(255,255,255,0.18)" : Qt.rgba(ic.r, ic.g, ic.b, 0.24)
                for (var gx = -4; gx <= 4; gx += 2) {
                    ctx.beginPath()
                    ctx.arc(gx, -1.2, 0.55, 0, Math.PI * 2)
                    ctx.fill()
                }
            }

            ctx.restore()
        }
    }

    // ── Embedded AKKO 5075B Plus Driver Plugin View ──
    component AkkoDriverView: Item {
        id: akkoView

        readonly property var kbd: btView.root.akkoData
        readonly property bool connected: btView.root.akkoConnected
        readonly property string connType: btView.root.akkoConnType
        readonly property string connLabel: btView.root.akkoConnLabel
        readonly property var battery: btView.root.akkoBattery
        readonly property bool isCharging: btView.root.akkoIsCharging
        readonly property var backlight: btView.root.akkoBacklight
        readonly property var sideLed: btView.root.akkoSideLed
        readonly property var interfaces: btView.root.akkoInterfaces

        readonly property bool wiredPresent: !!(interfaces && interfaces.wired && interfaces.wired.present)
        readonly property bool donglePresent: !!(interfaces && interfaces.wireless_24g && interfaces.wireless_24g.present)
        readonly property bool dongleOnline: !!(interfaces && interfaces.wireless_24g && interfaces.wireless_24g.online)
        readonly property bool btPaired: !!(interfaces && interfaces.bluetooth && interfaces.bluetooth.paired)
        readonly property bool btConnected: !!(interfaces && interfaces.bluetooth && interfaces.bluetooth.connected)
        readonly property string btMac: (interfaces && interfaces.bluetooth && interfaces.bluetooth.mac)
            ? String(interfaces.bluetooth.mac) : ""
        readonly property bool hidLightingReady: wiredPresent || backlight !== null || sideLed !== null
        readonly property bool lowBattery: connected && battery !== null && battery <= 20 && !isCharging
        readonly property color statusColor: !connected
            ? btView.drawer.muted
            : (lowBattery ? btView.drawer.tone("#F97316", "mid") : (connType === "bluetooth" ? btView.btAccent : btView.drawer.liveGreen))

        Process {
            id: akkoActionProc
            onExited: btView.root.refreshAkko()
        }

        Process {
            id: akkoBtProc
            onExited: {
                btView.root.refreshAkko()
                btView.refresh()
            }
        }

        function runAkkoCmd(subcmd, mode, brightness, rainbow) {
            if (akkoActionProc.running || !hidLightingReady) return
            var cmd = [Quickshell.env("HOME") + "/.local/bin/akko", subcmd]
            if (mode !== undefined && mode !== null) { cmd.push("-m"); cmd.push(String(mode)) }
            if (brightness !== undefined && brightness !== null) { cmd.push("-b"); cmd.push(String(brightness)) }
            if (rainbow === true) cmd.push("-r")
            akkoActionProc.command = cmd
            akkoActionProc.running = true
        }

        function toggleBluetoothLink() {
            if (akkoBtProc.running || !btPaired || !/^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$/.test(btMac)) return
            akkoBtProc.command = ["bluetoothctl", btConnected ? "disconnect" : "connect", btMac]
            akkoBtProc.running = true
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: 8

            // Hero Telemetry Card
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 62
                radius: 14
                color: btView.drawer.cardBg
                border.width: 1
                border.color: akkoView.connected
                    ? Qt.rgba(akkoView.statusColor.r, akkoView.statusColor.g, akkoView.statusColor.b, 0.35)
                    : btView.drawer.cardBorder

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 12
                    spacing: 12

                    Rectangle {
                        Layout.preferredWidth: 40
                        Layout.preferredHeight: 40
                        radius: 11
                        color: akkoView.connected
                            ? Qt.rgba(akkoView.statusColor.r, akkoView.statusColor.g, akkoView.statusColor.b, 0.16)
                            : btView.drawer.badgeBg
                        border.width: 1
                        border.color: akkoView.connected
                            ? Qt.rgba(akkoView.statusColor.r, akkoView.statusColor.g, akkoView.statusColor.b, 0.40)
                            : btView.drawer.cardBorder

                        Text {
                            anchors.centerIn: parent
                            textFormat: Text.PlainText
                            text: akkoView.connType === "bluetooth"
                                ? "󰂯"
                                : (akkoView.connType === "2.4g" ? "󰖩" : (akkoView.connected ? "󰌌" : "󰌐"))
                            color: akkoView.connected ? akkoView.statusColor : btView.drawer.muted
                            font.family: btView.root.mono
                            font.pixelSize: 18
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                textFormat: Text.PlainText
                                text: "Akko 5075B Plus"
                                color: btView.drawer.ink
                                font.family: "Adwaita Sans"
                                font.pixelSize: 15
                                font.weight: Font.Bold
                            }

                            Rectangle {
                                visible: akkoView.battery !== null || akkoView.isCharging
                                Layout.preferredWidth: Math.round(heroBatt.implicitWidth) + 14
                                Layout.preferredHeight: 20
                                radius: 10
                                color: Qt.rgba(akkoView.statusColor.r, akkoView.statusColor.g, akkoView.statusColor.b, 0.16)
                                border.width: 1
                                border.color: Qt.rgba(akkoView.statusColor.r, akkoView.statusColor.g, akkoView.statusColor.b, 0.42)

                                Text {
                                    id: heroBatt
                                    anchors.centerIn: parent
                                    textFormat: Text.PlainText
                                    text: (akkoView.battery !== null ? akkoView.battery + "%" : "")
                                        + (akkoView.isCharging ? (akkoView.battery !== null ? " · Charging" : "Charging") : "")
                                    color: akkoView.statusColor
                                    font.family: btView.root.mono
                                    font.pixelSize: 10
                                    font.weight: Font.Bold
                                }
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: akkoView.connected
                                ? (akkoView.connLabel + (akkoView.kbd && akkoView.kbd.firmware ? " · FW " + akkoView.kbd.firmware : ""))
                                : "Keyboard disconnected"
                            color: akkoView.connected ? btView.drawer.muted : btView.drawer.subMuted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                    }

                    RowLayout {
                        spacing: 6

                        DriverActionPill {
                            label: "Web Driver"
                            onTriggered: Quickshell.execDetached(["xdg-open", "https://app.getsharkfin.com/"])
                        }

                        DriverActionPill {
                            label: "Refresh"
                            onTriggered: btView.root.refreshAkko()
                        }
                    }
                }
            }

            // Tri-Mode Connectivity Bento Row
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 74
                spacing: 8

                // 1. USB-C Wired
                Rectangle {
                    id: usbCard
                    readonly property bool active: akkoView.connType === "wired"
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 13
                    color: active ? Qt.rgba(btView.drawer.liveGreen.r, btView.drawer.liveGreen.g, btView.drawer.liveGreen.b, 0.12) : btView.drawer.cardBg
                    border.width: 1
                    border.color: active ? Qt.rgba(btView.drawer.liveGreen.r, btView.drawer.liveGreen.g, btView.drawer.liveGreen.b, 0.48) : btView.drawer.cardBorder

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 11
                        spacing: 4

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            Text {
                                textFormat: Text.PlainText
                                text: "󰌢"
                                color: usbCard.active ? btView.drawer.liveGreen : btView.drawer.muted
                                font.family: btView.root.mono
                                font.pixelSize: 14
                            }
                            Text {
                                Layout.fillWidth: true
                                textFormat: Text.PlainText
                                text: "USB-C Wired"
                                color: btView.drawer.ink
                                font.family: "Adwaita Sans"
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                            }
                            Rectangle {
                                width: 7; height: 7; radius: 3.5
                                visible: akkoView.wiredPresent
                                color: usbCard.active ? btView.drawer.liveGreen : btView.drawer.subMuted
                            }
                        }

                        Item { Layout.fillHeight: true; Layout.preferredWidth: 1 }

                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: akkoView.wiredPresent
                                ? (usbCard.active ? "Active interface" : "Cable plugged")
                                : "Unplugged"
                            color: usbCard.active ? btView.drawer.liveGreen : btView.drawer.muted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 10
                            elide: Text.ElideRight
                        }
                    }
                }

                // 2. 2.4GHz Wireless
                Rectangle {
                    id: dongleCard
                    readonly property bool active: akkoView.connType === "2.4g"
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 13
                    color: active ? Qt.rgba(btView.drawer.liveGreen.r, btView.drawer.liveGreen.g, btView.drawer.liveGreen.b, 0.12) : btView.drawer.cardBg
                    border.width: 1
                    border.color: active ? Qt.rgba(btView.drawer.liveGreen.r, btView.drawer.liveGreen.g, btView.drawer.liveGreen.b, 0.48) : btView.drawer.cardBorder

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 11
                        spacing: 4

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            Text {
                                textFormat: Text.PlainText
                                text: "󰖩"
                                color: dongleCard.active ? btView.drawer.liveGreen : btView.drawer.muted
                                font.family: btView.root.mono
                                font.pixelSize: 14
                            }
                            Text {
                                Layout.fillWidth: true
                                textFormat: Text.PlainText
                                text: "2.4GHz Dongle"
                                color: btView.drawer.ink
                                font.family: "Adwaita Sans"
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                            }
                            Rectangle {
                                width: 7; height: 7; radius: 3.5
                                visible: akkoView.donglePresent
                                color: akkoView.dongleOnline ? btView.drawer.liveGreen : btView.drawer.subMuted
                            }
                        }

                        Item { Layout.fillHeight: true; Layout.preferredWidth: 1 }

                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: {
                                if (!akkoView.donglePresent) return "No receiver detected"
                                if (akkoView.dongleOnline) {
                                    var bat = akkoView.interfaces.wireless_24g.battery
                                    return bat !== null && bat !== undefined ? ("Active · " + bat + "% battery") : "Active wireless"
                                }
                                return "Receiver plugged · Standby"
                            }
                            color: dongleCard.active ? btView.drawer.liveGreen : btView.drawer.muted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 10
                            elide: Text.ElideRight
                        }
                    }
                }

                // 3. Bluetooth
                Rectangle {
                    id: btCard
                    readonly property bool active: akkoView.connType === "bluetooth" || akkoView.btConnected
                    readonly property bool canClick: akkoView.btPaired && akkoView.btMac !== "" && !akkoBtProc.running
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 13
                    color: active
                        ? btView.btTint(0.14)
                        : (btCardMouse.containsMouse && canClick ? btView.drawer.cardHover : btView.drawer.cardBg)
                    border.width: 1
                    border.color: active
                        ? btView.btTint(0.55)
                        : (btCardMouse.containsMouse && canClick ? Qt.rgba(1, 1, 1, 0.16) : btView.drawer.cardBorder)

                    Behavior on color { ColorAnimation { duration: 120 } }

                    MouseArea {
                        id: btCardMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: btCard.canClick
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: akkoView.toggleBluetoothLink()
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 11
                        spacing: 4

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            IconText {
                                text: IconMap.icon(btCard.active ? "bluetooth_connected" : "bluetooth")
                                color: btCard.active ? btView.btAccent : btView.drawer.muted
                                font.pixelSize: 14
                            }
                            Text {
                                Layout.fillWidth: true
                                textFormat: Text.PlainText
                                text: "Bluetooth"
                                color: btView.drawer.ink
                                font.family: "Adwaita Sans"
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                            }
                            Rectangle {
                                width: 7; height: 7; radius: 3.5
                                visible: akkoView.btPaired
                                color: btCard.active ? btView.btAccent : btView.drawer.subMuted
                            }
                        }

                        Item { Layout.fillHeight: true; Layout.preferredWidth: 1 }

                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: {
                                if (akkoBtProc.running) return akkoView.btConnected ? "Disconnecting…" : "Connecting…"
                                if (!akkoView.btPaired) return "Not paired"
                                if (akkoView.btConnected) return "Connected · Tap to disconnect"
                                return "Paired · Tap to connect"
                            }
                            color: btCard.active ? btView.btAccent : btView.drawer.muted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 10
                            elide: Text.ElideRight
                        }
                    }
                }
            }

            // Lighting & Backlight Bento Row
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 8

                Repeater {
                    model: [
                        {
                            title: "MAIN RGB BACKLIGHT",
                            subcmd: "rgb",
                            stateObj: akkoView.backlight,
                            modes: [
                                { label: "Static", cmd: "static" },
                                { label: "Breathing", cmd: "breathing" },
                                { label: "Wave", cmd: "wave" },
                                { label: "Neon", cmd: "neon" },
                                { label: "Off", cmd: "off" }
                            ]
                        },
                        {
                            title: "SIDE EDGE LED",
                            subcmd: "side",
                            stateObj: akkoView.sideLed,
                            modes: [
                                { label: "Static", cmd: "static" },
                                { label: "Breathing", cmd: "breathing" },
                                { label: "Wave", cmd: "wave" },
                                { label: "Neon", cmd: "neon" },
                                { label: "Snake", cmd: "snake" },
                                { label: "Off", cmd: "off" }
                            ]
                        }
                    ]
                    delegate: Rectangle {
                        id: lc
                        required property var modelData
                        readonly property var stateObj: modelData.stateObj
                        readonly property string curMode: stateObj && stateObj.mode_name ? String(stateObj.mode_name) : ""
                        readonly property int curBrightness: stateObj && stateObj.brightness !== undefined ? Number(stateObj.brightness) : -1
                        readonly property bool isRainbow: !!(stateObj && stateObj.is_rainbow)

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 13
                        color: btView.drawer.cardBg
                        border.width: 1
                        border.color: btView.drawer.cardBorder

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 12
                            spacing: 8

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Text {
                                    Layout.fillWidth: true
                                    textFormat: Text.PlainText
                                    text: lc.modelData.title
                                    color: btView.drawer.muted
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 10
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }

                                Rectangle {
                                    Layout.preferredWidth: Math.round(lcBadge.implicitWidth) + 12
                                    Layout.preferredHeight: 18
                                    radius: 9
                                    color: lc.curMode !== ""
                                        ? btView.btTint(0.16)
                                        : btView.drawer.badgeBg
                                    border.width: 1
                                    border.color: lc.curMode !== ""
                                        ? btView.btTint(0.38)
                                        : btView.drawer.cardBorder

                                    Text {
                                        id: lcBadge
                                        anchors.centerIn: parent
                                        textFormat: Text.PlainText
                                        text: lc.curMode !== "" ? lc.curMode : (akkoView.hidLightingReady ? "Ready" : "USB-C Required")
                                        color: lc.curMode !== "" ? btView.btAccent : btView.drawer.subMuted
                                        font.family: "Adwaita Sans"
                                        font.pixelSize: 9
                                        font.weight: Font.DemiBold
                                    }
                                }
                            }

                            Flow {
                                Layout.fillWidth: true
                                spacing: 5
                                opacity: akkoView.hidLightingReady ? 1.0 : 0.45

                                Repeater {
                                    model: lc.modelData.modes
                                    delegate: Rectangle {
                                        required property var modelData
                                        readonly property bool selected: lc.curMode.toLowerCase() === modelData.label.toLowerCase()
                                        height: 22
                                        width: Math.round(mTxt.implicitWidth) + 14
                                        radius: 11
                                        color: selected
                                            ? btView.btTint(0.22)
                                            : (mMa.containsMouse && akkoView.hidLightingReady ? btView.drawer.pillHover : btView.drawer.pillBg)
                                        border.width: 1
                                        border.color: selected ? btView.btAccent : btView.drawer.pillRim

                                        Text {
                                            id: mTxt
                                            anchors.centerIn: parent
                                            textFormat: Text.PlainText
                                            text: modelData.label
                                            color: selected ? btView.btAccent : btView.drawer.ink
                                            font.family: "Adwaita Sans"
                                            font.pixelSize: 10
                                            font.weight: selected ? Font.DemiBold : Font.Medium
                                        }

                                        MouseArea {
                                            id: mMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            enabled: akkoView.hidLightingReady && !akkoActionProc.running
                                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                            onClicked: akkoView.runAkkoCmd(lc.modelData.subcmd, modelData.cmd, null, false)
                                        }
                                    }
                                }
                            }

                            Item { Layout.fillHeight: true; Layout.preferredWidth: 1 }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 5
                                visible: akkoView.hidLightingReady

                                Text {
                                    textFormat: Text.PlainText
                                    text: "Brightness"
                                    color: btView.drawer.subMuted
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 10
                                    font.weight: Font.Medium
                                }

                                Row {
                                    spacing: 4
                                    Repeater {
                                        model: [0, 1, 2, 3, 4]
                                        delegate: Rectangle {
                                            required property int modelData
                                            readonly property bool selected: lc.curBrightness === modelData
                                            width: 22
                                            height: 22
                                            radius: 11
                                            color: selected
                                                ? btView.drawer.segmentThumbBg
                                                : (bMa.containsMouse ? btView.drawer.pillHover : btView.drawer.pillBg)
                                            border.width: 1
                                            border.color: selected ? Qt.rgba(1, 1, 1, btView.drawer.pitchBlack ? 0.16 : 0.0) : btView.drawer.pillRim

                                            Text {
                                                anchors.centerIn: parent
                                                textFormat: Text.PlainText
                                                text: String(modelData)
                                                color: selected ? btView.drawer.segmentThumbText : btView.drawer.ink
                                                font.family: btView.root.mono
                                                font.pixelSize: 10
                                                font.weight: selected ? Font.Bold : Font.Medium
                                            }

                                            MouseArea {
                                                id: bMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                enabled: !akkoActionProc.running
                                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                                onClicked: akkoView.runAkkoCmd(lc.modelData.subcmd, null, modelData, false)
                                            }
                                        }
                                    }
                                }

                                Item { Layout.fillWidth: true; Layout.preferredHeight: 1 }

                                Rectangle {
                                    height: 22
                                    width: Math.round(rbTxt.implicitWidth) + 14
                                    radius: 11
                                    color: lc.isRainbow
                                        ? (btView.drawer.monoDark ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(0.655, 0.545, 0.980, 0.22))
                                        : (rbMa.containsMouse ? btView.drawer.pillHover : btView.drawer.pillBg)
                                    border.width: 1
                                    border.color: lc.isRainbow ? btView.drawer.tone("#A78BFA") : btView.drawer.pillRim

                                    Text {
                                        id: rbTxt
                                        anchors.centerIn: parent
                                        textFormat: Text.PlainText
                                        text: "Rainbow"
                                        color: lc.isRainbow ? btView.drawer.tone("#C4B5FD") : btView.drawer.ink
                                        font.family: "Adwaita Sans"
                                        font.pixelSize: 10
                                        font.weight: lc.isRainbow ? Font.DemiBold : Font.Medium
                                    }

                                    MouseArea {
                                        id: rbMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        enabled: !akkoActionProc.running
                                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onClicked: akkoView.runAkkoCmd(lc.modelData.subcmd, null, null, true)
                                    }
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                visible: !akkoView.hidLightingReady
                                textFormat: Text.PlainText
                                text: "Connect via USB-C for live RGB readback and HID control"
                                color: btView.drawer.subMuted
                                font.family: "Adwaita Sans"
                                font.pixelSize: 10
                                elide: Text.ElideRight
                            }
                        }
                    }
                }
            }
        }
    }

    // ── Embedded Soundcore Q20i Driver Plugin View ──
    component SoundcoreDriverView: Item {
        id: scView

        readonly property var service: btView.scService
        readonly property var reading: btView.scSnapshot
        readonly property bool connected: btView.scConnected
        readonly property bool busy: btView.scBusy
        readonly property var battery: btView.scBattery
        readonly property string batteryText: battery === null ? "—" : (reading.battery_approximate ? "≈" : "") + battery + "%"
        readonly property string targetMac: {
            var mac = reading.address ? String(reading.address) : String(btView.scFallbackMac || "")
            return /^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$/.test(mac) ? mac : ""
        }
        readonly property bool lowBattery: connected && battery !== null && battery <= 20
        readonly property color statusColor: !connected
            ? btView.drawer.muted
            : (lowBattery ? btView.drawer.tone("#F97316", "mid") : btView.btAccent)

        readonly property string deviceName: btView.scName
        readonly property bool supportsAnc: btView.scSupportsAnc
        readonly property var audioProfiles: btView.scAudioProfiles
        readonly property string activeCodec: btView.scActiveCodec
        readonly property var pairedHeadphones: btView.scDevices
        readonly property string currentModeLabel: {
            if (!connected) return "Offline"
            if (!supportsAnc) return activeCodec !== "" ? activeCodec : "Bluetooth Audio"
            if (reading.noise_mode === "NoiseCanceling") return "ANC"
            if (reading.noise_mode === "Transparency") return "Transparency"
            if (reading.noise_mode === "Normal") return "Normal"
            return reading.settings_available === true ? "Ready" : "Unavailable"
        }

        Process {
            id: scBtConnProc
            onExited: {
                if (scView.service) scView.service.refresh()
                btView.refresh()
            }
        }

        function toggleBluetoothLink() {
            if (scBtConnProc.running || targetMac === "") return
            scBtConnProc.command = ["bluetoothctl", connected ? "disconnect" : "connect", targetMac]
            scBtConnProc.running = true
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: 10

            // Hero Telemetry Card
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 74
                radius: 14
                color: btView.drawer.cardBg
                border.width: 1
                border.color: scView.connected
                    ? btView.btTint(0.42)
                    : btView.drawer.cardBorder

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 12
                    spacing: 12

                    Rectangle {
                        Layout.preferredWidth: 42
                        Layout.preferredHeight: 42
                        radius: 11
                        color: scView.connected
                            ? Qt.rgba(scView.statusColor.r, scView.statusColor.g, scView.statusColor.b, 0.18)
                            : btView.drawer.badgeBg
                        border.width: 1
                        border.color: scView.connected
                            ? Qt.rgba(scView.statusColor.r, scView.statusColor.g, scView.statusColor.b, 0.42)
                            : btView.drawer.cardBorder

                        Text {
                            anchors.centerIn: parent
                            textFormat: Text.PlainText
                            text: "󰋋"
                            color: scView.connected ? scView.statusColor : btView.drawer.muted
                            font.family: btView.root.mono
                            font.pixelSize: 19
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                textFormat: Text.PlainText
                                text: scView.deviceName
                                color: btView.drawer.ink
                                font.family: "Adwaita Sans"
                                font.pixelSize: 15
                                font.weight: Font.Bold
                            }

                            Rectangle {
                                visible: scView.battery !== null
                                Layout.preferredWidth: Math.round(scHeroBatt.implicitWidth) + 14
                                Layout.preferredHeight: 20
                                radius: 10
                                color: Qt.rgba(scView.statusColor.r, scView.statusColor.g, scView.statusColor.b, 0.16)
                                border.width: 1
                                border.color: Qt.rgba(scView.statusColor.r, scView.statusColor.g, scView.statusColor.b, 0.42)

                                Text {
                                    id: scHeroBatt
                                    anchors.centerIn: parent
                                    textFormat: Text.PlainText
                                    text: scView.batteryText
                                    color: scView.statusColor
                                    font.family: btView.root.mono
                                    font.pixelSize: 10
                                    font.weight: Font.Bold
                                }
                            }

                            Rectangle {
                                visible: scView.connected && scView.activeCodec !== ""
                                Layout.preferredWidth: Math.round(codecTxt.implicitWidth) + 12
                                Layout.preferredHeight: 20
                                radius: 10
                                color: btView.drawer.badgeBg
                                border.width: 1
                                border.color: btView.drawer.cardBorder

                                Text {
                                    id: codecTxt
                                    anchors.centerIn: parent
                                    textFormat: Text.PlainText
                                    text: scView.activeCodec
                                    color: btView.drawer.muted
                                    font.family: btView.root.mono
                                    font.pixelSize: 9
                                    font.weight: Font.Medium
                                }
                            }

                            Rectangle {
                                visible: scView.connected && !!scView.reading.firmware_version
                                Layout.preferredWidth: Math.round(fwTxt.implicitWidth) + 12
                                Layout.preferredHeight: 20
                                radius: 10
                                color: btView.drawer.badgeBg
                                border.width: 1
                                border.color: btView.drawer.cardBorder

                                Text {
                                    id: fwTxt
                                    anchors.centerIn: parent
                                    textFormat: Text.PlainText
                                    text: "FW " + (scView.reading.firmware_version || "")
                                    color: btView.drawer.muted
                                    font.family: btView.root.mono
                                    font.pixelSize: 9
                                    font.weight: Font.Medium
                                }
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: {
                                var base = scView.connected
                                    ? "Connected via Bluetooth"
                                    : (scView.reading.connected === false ? "Disconnected" : "Status unavailable")
                                if (scView.battery !== null) {
                                    var src = scView.reading.battery_approximate
                                        ? ("Battery estimate · " + scView.reading.battery_level + "/5 levels")
                                        : "Battery reported by Bluetooth"
                                    return base + " · " + src
                                }
                                return scView.targetMac !== "" ? (base + " · " + scView.targetMac) : base
                            }
                            color: scView.connected ? btView.drawer.muted : btView.drawer.subMuted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                    }

                    RowLayout {
                        spacing: 6

                        DriverActionPill {
                            visible: scView.targetMac !== ""
                            label: scBtConnProc.running
                                ? (scView.connected ? "Disconnecting…" : "Connecting…")
                                : (scView.connected ? "Disconnect" : "Connect")
                            highlighted: !scView.connected && scView.targetMac !== ""
                            activeEnabled: !scBtConnProc.running
                            onTriggered: scView.toggleBluetoothLink()
                        }

                        DriverActionPill {
                            label: scView.busy ? "Reading…" : "Refresh"
                            activeEnabled: !scView.busy
                            onTriggered: if (scView.service) scView.service.refresh()
                        }
                    }
                }
            }

            // Paired Headphone Switcher (shown when multiple headphones are paired)
            RowLayout {
                visible: scView.pairedHeadphones.length > 1
                Layout.fillWidth: true
                spacing: 6

                Text {
                    textFormat: Text.PlainText
                    text: "PAIRED"
                    color: btView.drawer.subMuted
                    font.family: "Adwaita Sans"
                    font.pixelSize: 9
                    font.weight: Font.DemiBold
                }

                Repeater {
                    model: scView.pairedHeadphones
                    delegate: Rectangle {
                        id: hpChip
                        required property var modelData
                        readonly property string chipMac: String(modelData.address || "")
                        readonly property bool isCurrent: scView.targetMac.toUpperCase() === chipMac.toUpperCase()
                        readonly property bool isOnline: modelData.connected === true

                        height: 24
                        width: Math.round(hpChipRow.implicitWidth) + 16
                        radius: 12
                        color: isCurrent
                            ? btView.btTint(0.20)
                            : (hpChipM.containsMouse ? btView.drawer.pillHover : btView.drawer.badgeBg)
                        border.width: 1
                        border.color: isCurrent
                            ? btView.btTint(0.55)
                            : btView.drawer.cardBorder

                        Row {
                            id: hpChipRow
                            anchors.centerIn: parent
                            spacing: 5

                            Rectangle {
                                width: 6; height: 6; radius: 3
                                anchors.verticalCenter: parent.verticalCenter
                                color: hpChip.isOnline ? btView.btAccent : btView.drawer.subMuted
                            }

                            Text {
                                textFormat: Text.PlainText
                                text: String(hpChip.modelData.name || "Headphones")
                                    + (hpChip.isOnline && hpChip.modelData.battery_percentage !== null && hpChip.modelData.battery_percentage !== undefined
                                        ? (" · " + hpChip.modelData.battery_percentage + "%") : "")
                                color: hpChip.isCurrent ? btView.drawer.ink : btView.drawer.muted
                                font.family: "Adwaita Sans"
                                font.pixelSize: 10
                                font.weight: hpChip.isCurrent ? Font.DemiBold : Font.Medium
                            }
                        }

                        MouseArea {
                            id: hpChipM
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (!hpChip.isOnline && hpChip.chipMac !== "") {
                                    btView.connectMac(hpChip.chipMac, false)
                                }
                                if (scView.service) {
                                    scView.service.selectDevice(hpChip.isOnline ? "" : hpChip.chipMac)
                                }
                            }
                        }
                    }
                }

                Item { Layout.fillWidth: true; Layout.preferredHeight: 1 }
            }

            // Noise Control Bento Selector
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 14
                color: btView.drawer.cardBg
                border.width: 1
                border.color: btView.drawer.cardBorder

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: (scView.connected && !scView.supportsAnc && scView.audioProfiles.length > 0)
                                ? "AUDIO PROFILE & CODEC"
                                : "NOISE CONTROL"
                            color: btView.drawer.muted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                        }

                        Rectangle {
                            Layout.preferredWidth: Math.round(ncStatus.implicitWidth) + 14
                            Layout.preferredHeight: 20
                            radius: 10
                            color: scView.connected && (scView.reading.settings_available === true || scView.audioProfiles.length > 0)
                                ? btView.btTint(0.16)
                                : btView.drawer.badgeBg
                            border.width: 1
                            border.color: scView.connected && (scView.reading.settings_available === true || scView.audioProfiles.length > 0)
                                ? btView.btTint(0.42)
                                : btView.drawer.cardBorder

                            Text {
                                id: ncStatus
                                anchors.centerIn: parent
                                textFormat: Text.PlainText
                                text: scView.busy ? "Updating…" : scView.currentModeLabel
                                color: scView.connected && (scView.reading.settings_available === true || scView.audioProfiles.length > 0)
                                    ? btView.btAccent
                                    : btView.drawer.subMuted
                                font.family: "Adwaita Sans"
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                            }
                        }
                    }

                    RowLayout {
                        visible: !scView.connected || scView.supportsAnc
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 8

                        Repeater {
                            model: [
                                {
                                    label: "Normal",
                                    subtitle: "Passive isolation",
                                    value: "Normal",
                                    command: "normal",
                                    glyph: "volume_mute"
                                },
                                {
                                    label: "Transparency",
                                    subtitle: "Ambient pass-through",
                                    value: "Transparency",
                                    command: "transparency",
                                    glyph: "volume_up"
                                },
                                {
                                    label: "ANC",
                                    subtitle: "Active noise canceling",
                                    value: "NoiseCanceling",
                                    command: "noise-canceling",
                                    glyph: "volume_off"
                                }
                            ]
                            delegate: Rectangle {
                                id: modeTile
                                required property var modelData
                                readonly property bool selected: scView.connected && scView.reading.noise_mode === modelData.value
                                readonly property bool canTrigger: scView.connected
                                    && !scView.busy
                                    && Array.isArray(scView.reading.noise_modes)
                                    && scView.reading.noise_modes.indexOf(modelData.value) >= 0

                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: 12
                                opacity: canTrigger || selected ? 1.0 : 0.48
                                color: selected
                                    ? btView.drawer.accentTintBg
                                    : (tileMouse.containsMouse && canTrigger
                                        ? btView.drawer.cardHover
                                        : btView.drawer.subtleBg)
                                border.width: 1
                                border.color: selected
                                    ? btView.drawer.accent
                                    : (tileMouse.containsMouse && canTrigger ? btView.drawer.hoverRim : btView.drawer.cardBorder)

                                Behavior on color { ColorAnimation { duration: 120 } }

                                MouseArea {
                                    id: tileMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    enabled: modeTile.canTrigger
                                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: if (scView.service) scView.service.setMode(modeTile.modelData.command)
                                }

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 12
                                    spacing: 4

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 8

                                        Rectangle {
                                            Layout.preferredWidth: 28
                                            Layout.preferredHeight: 28
                                            radius: 8
                                            color: modeTile.selected
                                                ? btView.btTint(0.24)
                                                : btView.drawer.badgeBg

                                            IconText {
                                                anchors.centerIn: parent
                                                text: IconMap.icon(modeTile.modelData.glyph)
                                                color: modeTile.selected ? btView.btAccent : btView.drawer.ink
                                                font.pixelSize: 15
                                            }
                                        }

                                        Item { Layout.fillWidth: true; Layout.preferredHeight: 1 }

                                        Rectangle {
                                            width: 8; height: 8; radius: 4
                                            visible: modeTile.selected
                                            color: btView.btAccent
                                        }
                                    }

                                    Item { Layout.fillHeight: true; Layout.preferredWidth: 1 }

                                    Text {
                                        Layout.fillWidth: true
                                        textFormat: Text.PlainText
                                        text: modeTile.modelData.label
                                        color: modeTile.selected ? btView.btAccent : btView.drawer.ink
                                        font.family: "Adwaita Sans"
                                        font.pixelSize: 13
                                        font.weight: Font.Bold
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        textFormat: Text.PlainText
                                        text: modeTile.modelData.subtitle
                                        color: btView.drawer.muted
                                        font.family: "Adwaita Sans"
                                        font.pixelSize: 10
                                        elide: Text.ElideRight
                                    }
                                }
                            }
                        }
                    }

                    // Dynamic Audio Profile / Codec Bento Tiles (when connected without hardware ANC)
                    RowLayout {
                        visible: scView.connected && !scView.supportsAnc && scView.audioProfiles.length > 0
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 8

                        Repeater {
                            model: scView.audioProfiles
                            delegate: Rectangle {
                                id: profTile
                                required property var modelData
                                readonly property bool selected: modelData.active === true
                                readonly property bool canTrigger: scView.connected && !scView.busy

                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: 12
                                opacity: canTrigger || selected ? 1.0 : 0.48
                                color: selected
                                    ? btView.drawer.accentTintBg
                                    : (profMouse.containsMouse && canTrigger
                                        ? btView.drawer.cardHover
                                        : btView.drawer.subtleBg)
                                border.width: 1
                                border.color: selected
                                    ? btView.drawer.accent
                                    : (profMouse.containsMouse && canTrigger ? btView.drawer.hoverRim : btView.drawer.cardBorder)

                                Behavior on color { ColorAnimation { duration: 120 } }

                                MouseArea {
                                    id: profMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    enabled: profTile.canTrigger
                                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: if (scView.service) scView.service.setProfile(profTile.modelData.id)
                                }

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 12
                                    spacing: 4

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 8

                                        Rectangle {
                                            Layout.preferredWidth: 28
                                            Layout.preferredHeight: 28
                                            radius: 8
                                            color: profTile.selected
                                                ? btView.btTint(0.24)
                                                : btView.drawer.badgeBg

                                            IconText {
                                                anchors.centerIn: parent
                                                text: IconMap.icon(profTile.modelData.has_mic ? "mic" : "headphones")
                                                color: profTile.selected ? btView.btAccent : btView.drawer.ink
                                                font.pixelSize: 15
                                            }
                                        }

                                        Item { Layout.fillWidth: true; Layout.preferredHeight: 1 }

                                        Rectangle {
                                            width: 8; height: 8; radius: 4
                                            visible: profTile.selected
                                            color: btView.btAccent
                                        }
                                    }

                                    Item { Layout.fillHeight: true; Layout.preferredWidth: 1 }

                                    Text {
                                        Layout.fillWidth: true
                                        textFormat: Text.PlainText
                                        text: String(profTile.modelData.label || profTile.modelData.short_label || profTile.modelData.id)
                                        color: profTile.selected ? btView.btAccent : btView.drawer.ink
                                        font.family: "Adwaita Sans"
                                        font.pixelSize: 13
                                        font.weight: Font.Bold
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        textFormat: Text.PlainText
                                        text: profTile.modelData.has_mic ? "Hands-free microphone" : "High-fidelity playback"
                                        color: btView.drawer.muted
                                        font.family: "Adwaita Sans"
                                        font.pixelSize: 10
                                        elide: Text.ElideRight
                                    }
                                }
                            }
                        }
                    }

                    // Compact Audio Profile strip below ANC tiles when headset supports both
                    RowLayout {
                        visible: scView.connected && scView.supportsAnc && scView.audioProfiles.length > 0
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            textFormat: Text.PlainText
                            text: "CODEC"
                            color: btView.drawer.subMuted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 9
                            font.weight: Font.DemiBold
                        }

                        Repeater {
                            model: scView.audioProfiles
                            delegate: Rectangle {
                                required property var modelData
                                readonly property bool active: modelData.active === true
                                height: 22
                                width: Math.round(cpTxt.implicitWidth) + 12
                                radius: 11
                                color: active
                                    ? btView.btTint(0.22)
                                    : (cpM.containsMouse ? btView.drawer.pillHover : btView.drawer.badgeBg)
                                border.width: 1
                                border.color: active ? btView.btAccent : btView.drawer.cardBorder

                                Text {
                                    id: cpTxt
                                    anchors.centerIn: parent
                                    textFormat: Text.PlainText
                                    text: String(modelData.short_label || modelData.codec || modelData.id)
                                    color: active ? btView.btAccent : btView.drawer.muted
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 10
                                    font.weight: active ? Font.DemiBold : Font.Medium
                                }

                                MouseArea {
                                    id: cpM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    enabled: !scView.busy
                                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: if (scView.service) scView.service.setProfile(modelData.id)
                                }
                            }
                        }

                        Item { Layout.fillWidth: true; Layout.preferredHeight: 1 }
                    }

                    Item {
                        visible: scView.connected && !scView.supportsAnc && scView.audioProfiles.length === 0
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Column {
                            anchors.centerIn: parent
                            width: parent.width - 16
                            spacing: 4

                            Text {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                textFormat: Text.PlainText
                                text: "Hardware noise-control is not exposed by " + scView.deviceName
                                color: btView.drawer.ink
                                font.family: "Adwaita Sans"
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                wrapMode: Text.Wrap
                            }

                            Text {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                textFormat: Text.PlainText
                                text: "Bluetooth connection and battery telemetry are active. Connect a Soundcore Q20i to unlock ANC mode switching."
                                color: btView.drawer.muted
                                font.family: "Adwaita Sans"
                                font.pixelSize: 10
                                wrapMode: Text.Wrap
                            }
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        visible: scView.reading.message !== undefined && scView.reading.message !== ""
                        textFormat: Text.PlainText
                        text: String(scView.reading.message || "")
                        color: btView.drawer.muted
                        font.family: "Adwaita Sans"
                        font.pixelSize: 10
                        wrapMode: Text.WordWrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }

    // ── Embedded Sony DualShock 4 Driver Plugin View ──
    component Ds4DriverView: Item {
        id: ds4View

        readonly property var ds4: btView.ds4Data
        readonly property bool connected: btView.ds4Connected
        readonly property string connType: btView.ds4ConnType
        readonly property string connLabel: btView.ds4ConnLabel
        readonly property string modelName: btView.ds4ModelName
        readonly property var battery: btView.ds4Battery
        readonly property bool isCharging: btView.ds4Charging
        readonly property var interfaces: btView.ds4Interfaces
        readonly property var cfg: btView.ds4Config || ({
            color: "#3B82F6",
            brightness: 100,
            flash_mode: "solid",
            rumble_strength: 80,
            bt_poll_ms: 4,
            battery_reactive: false,
            auto_apply: true
        })

        readonly property bool usbPresent: !!(interfaces && interfaces.usb && interfaces.usb.present)
        readonly property bool btPaired: !!(interfaces && interfaces.bluetooth && interfaces.bluetooth.paired)
        readonly property bool btConnected: !!(interfaces && interfaces.bluetooth && interfaces.bluetooth.connected)
        readonly property string btMac: (interfaces && interfaces.bluetooth && interfaces.bluetooth.mac)
            ? String(interfaces.bluetooth.mac) : ""
        readonly property bool hidWritable: !!(ds4 && ds4.hidraw_writable)

        readonly property string cfgColor: cfg.color ? String(cfg.color) : "#3B82F6"
        readonly property int cfgBrightness: cfg.brightness !== undefined ? Number(cfg.brightness) : 100
        readonly property string cfgFlashMode: cfg.flash_mode ? String(cfg.flash_mode) : "solid"
        readonly property int cfgRumbleStrength: cfg.rumble_strength !== undefined ? Number(cfg.rumble_strength) : 80
        readonly property int cfgPollMs: cfg.bt_poll_ms !== undefined ? Number(cfg.bt_poll_ms) : 4
        readonly property bool cfgBatteryReactive: !!cfg.battery_reactive
        readonly property bool cfgAutoApply: cfg.auto_apply !== undefined ? !!cfg.auto_apply : true

        readonly property string effectiveHex: btView.ds4EffectiveHex || cfgColor
        readonly property bool lowBattery: connected && battery !== null && battery <= 20 && !isCharging
        readonly property color statusColor: !connected
            ? btView.drawer.muted
            : (lowBattery ? btView.drawer.tone("#F97316", "mid") : btView.ds4Accent)

        Process {
            id: ds4CmdProc
            stdout: StdioCollector {
                onStreamFinished: {
                    var raw = this.text.trim()
                    if (!raw) return
                    try {
                        var parsed = JSON.parse(raw)
                        if (parsed && parsed.schema_version === 1)
                            btView.root.ds4Data = parsed
                    } catch (e) {}
                }
            }
            onExited: btView.root.refreshDs4()
        }

        Process {
            id: ds4BtProc
            onExited: {
                btView.root.refreshDs4()
                btView.refresh()
            }
        }

        function runDs4(args) {
            if (ds4CmdProc.running) return
            ds4CmdProc.command = [Quickshell.env("HOME") + "/.local/bin/ds4"].concat(args)
            ds4CmdProc.running = true
        }

        function setLedHex(hexVal) {
            runDs4(["led", "--hex", hexVal])
        }

        function setLedBrightness(pct) {
            runDs4(["led", "--brightness", String(pct)])
        }

        function setFlashMode(mode) {
            runDs4(["led", "--flash", mode])
        }

        function setConfigFlag(flag, val) {
            runDs4(["config", flag, String(val)])
        }

        function toggleBluetoothLink() {
            if (ds4BtProc.running || !btPaired || !/^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$/.test(btMac)) return
            ds4BtProc.command = ["bluetoothctl", btConnected ? "disconnect" : "connect", btMac]
            ds4BtProc.running = true
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: 8

            // Hero Telemetry Card
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 62
                radius: 14
                color: btView.drawer.cardBg
                border.width: 1
                border.color: ds4View.connected
                    ? Qt.rgba(ds4View.statusColor.r, ds4View.statusColor.g, ds4View.statusColor.b, 0.38)
                    : btView.drawer.cardBorder

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 12
                    spacing: 12

                    Rectangle {
                        Layout.preferredWidth: 40
                        Layout.preferredHeight: 40
                        radius: 11
                        color: ds4View.connected
                            ? Qt.rgba(ds4View.statusColor.r, ds4View.statusColor.g, ds4View.statusColor.b, 0.16)
                            : btView.drawer.badgeBg
                        border.width: 1
                        border.color: ds4View.connected
                            ? Qt.rgba(ds4View.statusColor.r, ds4View.statusColor.g, ds4View.statusColor.b, 0.42)
                            : btView.drawer.cardBorder

                        IconText {
                            anchors.centerIn: parent
                            text: "sports_esports"
                            font.pixelSize: 20
                            color: ds4View.connected ? ds4View.statusColor : btView.drawer.muted
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 7

                            Text {
                                textFormat: Text.PlainText
                                text: "DualShock 4"
                                color: btView.drawer.ink
                                font.family: "Adwaita Sans"
                                font.pixelSize: 15
                                font.weight: Font.Bold
                            }

                            Rectangle {
                                Layout.preferredWidth: Math.round(ds4ModelTxt.implicitWidth) + 12
                                Layout.preferredHeight: 19
                                radius: 9.5
                                color: btView.drawer.badgeBg
                                border.width: 1
                                border.color: btView.drawer.cardBorder

                                Text {
                                    id: ds4ModelTxt
                                    anchors.centerIn: parent
                                    textFormat: Text.PlainText
                                    text: ds4View.modelName.indexOf("CUH-") >= 0
                                        ? ds4View.modelName.replace("DualShock 4 (", "").replace("DualShock 4 v2 (", "").replace(")", "")
                                        : "CUH-ZCT"
                                    color: btView.drawer.muted
                                    font.family: btView.root.mono
                                    font.pixelSize: 9
                                    font.weight: Font.Medium
                                }
                            }

                            Rectangle {
                                visible: ds4View.battery !== null || ds4View.isCharging
                                Layout.preferredWidth: Math.round(ds4HeroBatt.implicitWidth) + 14
                                Layout.preferredHeight: 20
                                radius: 10
                                color: Qt.rgba(ds4View.statusColor.r, ds4View.statusColor.g, ds4View.statusColor.b, 0.16)
                                border.width: 1
                                border.color: Qt.rgba(ds4View.statusColor.r, ds4View.statusColor.g, ds4View.statusColor.b, 0.42)

                                Text {
                                    id: ds4HeroBatt
                                    anchors.centerIn: parent
                                    textFormat: Text.PlainText
                                    text: (ds4View.battery !== null ? ds4View.battery + "%" : "")
                                        + (ds4View.isCharging ? (ds4View.battery !== null ? " · Charging" : "Charging") : "")
                                    color: ds4View.statusColor
                                    font.family: btView.root.mono
                                    font.pixelSize: 10
                                    font.weight: Font.Bold
                                }
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: {
                                if (ds4View.connected) {
                                    var node = ds4View.ds4 && ds4View.ds4.hidraw ? (" · " + ds4View.ds4.hidraw) : ""
                                    return "Connected via " + ds4View.connLabel + node
                                }
                                if (ds4View.btPaired && ds4View.btMac !== "")
                                    return "Paired via Bluetooth · " + ds4View.btMac + " · Disconnected"
                                return "Controller disconnected · Plug USB-C or pair Bluetooth"
                            }
                            color: ds4View.connected ? btView.drawer.muted : btView.drawer.subMuted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                    }

                    RowLayout {
                        spacing: 6

                        DriverActionPill {
                            visible: ds4View.btPaired && ds4View.btMac !== "" && ds4View.connType !== "usb"
                            label: ds4BtProc.running
                                ? (ds4View.btConnected ? "Disconnecting…" : "Connecting…")
                                : (ds4View.btConnected ? "Disconnect" : "Connect")
                            highlighted: !ds4View.btConnected
                            activeEnabled: !ds4BtProc.running
                            onTriggered: ds4View.toggleBluetoothLink()
                        }

                        DriverActionPill {
                            visible: ds4View.connected && ds4View.hidWritable
                            label: "Locate"
                            activeEnabled: !ds4CmdProc.running
                            onTriggered: ds4View.runDs4(["locate"])
                        }

                        DriverActionPill {
                            label: "Refresh"
                            onTriggered: btView.root.refreshDs4()
                        }
                    }
                }
            }

            // Main Prototype + Configurations Split
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 10

                // Left Column: Interactive Prototype & Interface Links
                Rectangle {
                    Layout.preferredWidth: 264
                    Layout.fillHeight: true
                    radius: 14
                    color: btView.drawer.cardBg
                    border.width: 1
                    border.color: btView.drawer.cardBorder

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 8

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Text {
                                Layout.fillWidth: true
                                textFormat: Text.PlainText
                                text: "HARDWARE PROTOTYPE"
                                color: btView.drawer.muted
                                font.family: "Adwaita Sans"
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                            }

                            Rectangle {
                                Layout.preferredWidth: Math.round(protoHexRow.implicitWidth) + 14
                                Layout.preferredHeight: 18
                                radius: 9
                                color: btView.drawer.badgeBg
                                border.width: 1
                                border.color: btView.drawer.cardBorder

                                Row {
                                    id: protoHexRow
                                    anchors.centerIn: parent
                                    spacing: 5
                                    Rectangle {
                                        width: 7; height: 7; radius: 3.5
                                        anchors.verticalCenter: parent.verticalCenter
                                        color: ds4View.effectiveHex
                                        border.width: 1
                                        border.color: Qt.rgba(1, 1, 1, 0.25)
                                    }
                                    Text {
                                        id: protoHexTxt
                                        anchors.verticalCenter: parent.verticalCenter
                                        textFormat: Text.PlainText
                                        text: ds4View.cfgBatteryReactive ? "Battery LED" : ds4View.effectiveHex
                                        color: btView.drawer.ink
                                        font.family: btView.root.mono
                                        font.pixelSize: 9
                                        font.weight: Font.DemiBold
                                    }
                                }
                            }
                        }

                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            Ds4ControllerVisual {
                                anchors.centerIn: parent
                                width: Math.min(parent.width - 8, 224)
                                height: Math.min(parent.height - 4, 134)
                                active: ds4View.connected
                                previewGlow: true
                                detailed: true
                                lightbarColor: Qt.color(ds4View.effectiveHex)
                                accentColor: ds4View.statusColor
                                flashMode: ds4View.cfgFlashMode
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            textFormat: Text.PlainText
                            text: ds4View.connected
                                ? (ds4View.hidWritable ? "Live HID Lightbar & Haptics Active" : "Connected (Read-only telemetry)")
                                : "Preview Mode · Config auto-applies on link"
                            color: ds4View.connected && ds4View.hidWritable ? ds4View.statusColor : btView.drawer.subMuted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 10
                            elide: Text.ElideRight
                        }

                        // Link Mode & Rumble Test Strip
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 28
                                radius: 10
                                color: ds4View.connType === "usb"
                                    ? Qt.rgba(btView.drawer.liveGreen.r, btView.drawer.liveGreen.g, btView.drawer.liveGreen.b, 0.14)
                                    : btView.drawer.subtleBg
                                border.width: 1
                                border.color: ds4View.connType === "usb"
                                    ? Qt.rgba(btView.drawer.liveGreen.r, btView.drawer.liveGreen.g, btView.drawer.liveGreen.b, 0.48)
                                    : btView.drawer.cardBorder

                                Row {
                                    anchors.centerIn: parent
                                    spacing: 5
                                    Rectangle {
                                        width: 6; height: 6; radius: 3
                                        anchors.verticalCenter: parent.verticalCenter
                                        color: ds4View.usbPresent ? btView.drawer.liveGreen : btView.drawer.subMuted
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        textFormat: Text.PlainText
                                        text: ds4View.usbPresent ? "USB Active" : "USB"
                                        color: ds4View.connType === "usb" ? btView.drawer.liveGreen : btView.drawer.muted
                                        font.family: "Adwaita Sans"
                                        font.pixelSize: 10
                                        font.weight: Font.DemiBold
                                    }
                                }
                            }

                            Rectangle {
                                readonly property bool canClick: ds4View.btPaired && ds4View.btMac !== "" && !ds4BtProc.running
                                Layout.fillWidth: true
                                Layout.preferredHeight: 28
                                radius: 10
                                color: ds4View.btConnected
                                    ? btView.btTint(0.16)
                                    : (dsBtTileM.containsMouse && canClick ? btView.drawer.pillHover : btView.drawer.subtleBg)
                                border.width: 1
                                border.color: ds4View.btConnected
                                    ? btView.btTint(0.50)
                                    : (dsBtTileM.containsMouse && canClick ? btView.drawer.hoverRim : btView.drawer.cardBorder)

                                Row {
                                    anchors.centerIn: parent
                                    spacing: 5
                                    Rectangle {
                                        width: 6; height: 6; radius: 3
                                        anchors.verticalCenter: parent.verticalCenter
                                        color: ds4View.btConnected ? btView.btAccent : (ds4View.btPaired ? btView.drawer.muted : btView.drawer.subMuted)
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        textFormat: Text.PlainText
                                        text: ds4BtProc.running ? "Wait…" : (ds4View.btConnected ? "BT Link" : "BT Pair")
                                        color: ds4View.btConnected ? btView.btAccent : btView.drawer.ink
                                        font.family: "Adwaita Sans"
                                        font.pixelSize: 10
                                        font.weight: Font.DemiBold
                                    }
                                }

                                MouseArea {
                                    id: dsBtTileM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    enabled: parent.canClick
                                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: ds4View.toggleBluetoothLink()
                                }
                            }

                            Rectangle {
                                readonly property bool canTest: ds4View.connected && ds4View.hidWritable && !ds4CmdProc.running
                                Layout.fillWidth: true
                                Layout.preferredHeight: 28
                                radius: 10
                                opacity: canTest ? 1.0 : 0.45
                                color: rmbTestM.containsMouse && canTest ? btView.drawer.pillHover : btView.drawer.pillBg
                                border.width: 1
                                border.color: btView.drawer.pillRim

                                Text {
                                    anchors.centerIn: parent
                                    textFormat: Text.PlainText
                                    text: "Rumble"
                                    color: btView.drawer.ink
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 10
                                    font.weight: Font.DemiBold
                                }

                                MouseArea {
                                    id: rmbTestM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    enabled: parent.canTest
                                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: ds4View.runDs4(["rumble"])
                                }
                            }
                        }
                    }
                }

                // Right Column: Lightbar & Controller Configurations
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 8

                    // Card 1: Lightbar RGB, Brightness & Effect
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 132
                        radius: 14
                        color: btView.drawer.cardBg
                        border.width: 1
                        border.color: btView.drawer.cardBorder

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 10
                            spacing: 6

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Text {
                                    Layout.fillWidth: true
                                    textFormat: Text.PlainText
                                    text: "LIGHTBAR LED"
                                    color: btView.drawer.muted
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 10
                                    font.weight: Font.DemiBold
                                }

                                Rectangle {
                                    Layout.preferredWidth: Math.round(batLedTxt.implicitWidth) + 14
                                    Layout.preferredHeight: 20
                                    radius: 10
                                    color: ds4View.cfgBatteryReactive
                                        ? Qt.rgba(btView.drawer.liveGreen.r, btView.drawer.liveGreen.g, btView.drawer.liveGreen.b, 0.18)
                                        : (batLedM.containsMouse ? btView.drawer.pillHover : btView.drawer.pillBg)
                                    border.width: 1
                                    border.color: ds4View.cfgBatteryReactive ? btView.drawer.liveGreen : btView.drawer.pillRim

                                    Text {
                                        id: batLedTxt
                                        anchors.centerIn: parent
                                        textFormat: Text.PlainText
                                        text: ds4View.cfgBatteryReactive ? "Battery LED · On" : "Battery LED"
                                        color: ds4View.cfgBatteryReactive ? btView.drawer.liveGreen : btView.drawer.muted
                                        font.family: "Adwaita Sans"
                                        font.pixelSize: 9
                                        font.weight: Font.DemiBold
                                    }

                                    MouseArea {
                                        id: batLedM
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: ds4View.setConfigFlag("--battery-reactive", ds4View.cfgBatteryReactive ? 0 : 1)
                                    }
                                }
                            }

                            // Preset Color Swatches
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Repeater {
                                    model: [
                                        { label: "PS Blue", hex: "#0066FF" },
                                        { label: "Sky",     hex: "#3B82F6" },
                                        { label: "Cyan",    hex: "#06B6D4" },
                                        { label: "Emerald", hex: "#22C55E" },
                                        { label: "Amber",   hex: "#F59E0B" },
                                        { label: "Crimson", hex: "#EF4444" },
                                        { label: "Violet",  hex: "#A855F7" },
                                        { label: "Rose",    hex: "#EC4899" },
                                        { label: "White",   hex: "#F8FAFC" },
                                        { label: "Off",     hex: "#000000" }
                                    ]
                                    delegate: Item {
                                        required property var modelData
                                        readonly property bool selected: !ds4View.cfgBatteryReactive
                                            && ds4View.cfgColor.toUpperCase() === modelData.hex.toUpperCase()
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 24

                                        Rectangle {
                                            width: 22
                                            height: 22
                                            radius: 11
                                            anchors.centerIn: parent
                                            color: modelData.hex === "#000000" ? "#16161B" : modelData.hex
                                            border.width: selected ? 2 : 1
                                            border.color: selected
                                                ? btView.drawer.ink
                                                : (swM.containsMouse
                                                    ? Qt.rgba(btView.drawer.ink.r, btView.drawer.ink.g, btView.drawer.ink.b, 0.55)
                                                    : Qt.rgba(btView.drawer.ink.r, btView.drawer.ink.g, btView.drawer.ink.b, 0.22))
                                            scale: swM.containsMouse ? 1.08 : 1.0
                                            Behavior on scale { NumberAnimation { duration: 100 } }

                                            Text {
                                                visible: modelData.hex === "#000000"
                                                anchors.centerIn: parent
                                                textFormat: Text.PlainText
                                                text: "×"
                                                color: btView.drawer.muted
                                                font.family: "Adwaita Sans"
                                                font.pixelSize: 12
                                                font.weight: Font.Bold
                                            }
                                        }

                                        MouseArea {
                                            id: swM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: ds4View.setLedHex(modelData.hex)
                                        }
                                    }
                                }
                            }

                            // Brightness Row
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Text {
                                    Layout.preferredWidth: 64
                                    textFormat: Text.PlainText
                                    text: "Brightness"
                                    color: btView.drawer.subMuted
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 10
                                    font.weight: Font.Medium
                                }

                                Repeater {
                                    model: [0, 25, 50, 75, 100]
                                    delegate: Rectangle {
                                        required property int modelData
                                        readonly property bool selected: ds4View.cfgBrightness === modelData
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 22
                                        radius: 11
                                        color: selected
                                            ? btView.drawer.segmentThumbBg
                                            : (brPrm.containsMouse ? btView.drawer.pillHover : btView.drawer.pillBg)
                                        border.width: 1
                                        border.color: selected ? Qt.rgba(1, 1, 1, btView.drawer.pitchBlack ? 0.16 : 0.0) : btView.drawer.pillRim

                                        Text {
                                            anchors.centerIn: parent
                                            textFormat: Text.PlainText
                                            text: modelData === 0 ? "Off" : (modelData + "%")
                                            color: selected ? btView.drawer.segmentThumbText : btView.drawer.ink
                                            font.family: btView.root.mono
                                            font.pixelSize: 9
                                            font.weight: selected ? Font.Bold : Font.Medium
                                        }

                                        MouseArea {
                                            id: brPrm
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: ds4View.setLedBrightness(modelData)
                                        }
                                    }
                                }
                            }

                            // Flash Effect Row
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Text {
                                    Layout.preferredWidth: 64
                                    textFormat: Text.PlainText
                                    text: "Pattern"
                                    color: btView.drawer.subMuted
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 10
                                    font.weight: Font.Medium
                                }

                                Repeater {
                                    model: [
                                        { id: "solid",  label: "Solid" },
                                        { id: "pulse",  label: "Pulse" },
                                        { id: "blink",  label: "Blink" },
                                        { id: "strobe", label: "Strobe" }
                                    ]
                                    delegate: Rectangle {
                                        required property var modelData
                                        readonly property bool selected: ds4View.cfgFlashMode === modelData.id
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 22
                                        radius: 11
                                        color: selected
                                            ? btView.btTint(0.22)
                                            : (flM.containsMouse ? btView.drawer.pillHover : btView.drawer.pillBg)
                                        border.width: 1
                                        border.color: selected ? btView.btAccent : btView.drawer.pillRim

                                        Text {
                                            anchors.centerIn: parent
                                            textFormat: Text.PlainText
                                            text: modelData.label
                                            color: selected ? btView.btAccent : btView.drawer.ink
                                            font.family: "Adwaita Sans"
                                            font.pixelSize: 10
                                            font.weight: selected ? Font.DemiBold : Font.Medium
                                        }

                                        MouseArea {
                                            id: flM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: ds4View.setFlashMode(modelData.id)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Card 2: Rumble, Polling & Automation Configurations
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 14
                        color: btView.drawer.cardBg
                        border.width: 1
                        border.color: btView.drawer.cardBorder

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 10
                            spacing: 6

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Text {
                                    Layout.fillWidth: true
                                    textFormat: Text.PlainText
                                    text: "CONTROLLER CONFIG"
                                    color: btView.drawer.muted
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 10
                                    font.weight: Font.DemiBold
                                }

                                Rectangle {
                                    Layout.preferredWidth: Math.round(hidBdgTxt.implicitWidth) + 12
                                    Layout.preferredHeight: 18
                                    radius: 9
                                    color: ds4View.hidWritable
                                        ? Qt.rgba(btView.drawer.liveGreen.r, btView.drawer.liveGreen.g, btView.drawer.liveGreen.b, 0.16)
                                        : btView.drawer.badgeBg
                                    border.width: 1
                                    border.color: ds4View.hidWritable
                                        ? Qt.rgba(btView.drawer.liveGreen.r, btView.drawer.liveGreen.g, btView.drawer.liveGreen.b, 0.40)
                                        : btView.drawer.cardBorder

                                    Text {
                                        id: hidBdgTxt
                                        anchors.centerIn: parent
                                        textFormat: Text.PlainText
                                        text: ds4View.hidWritable ? "HID Ready" : "Saved Profile"
                                        color: ds4View.hidWritable ? btView.drawer.liveGreen : btView.drawer.subMuted
                                        font.family: "Adwaita Sans"
                                        font.pixelSize: 9
                                        font.weight: Font.DemiBold
                                    }
                                }
                            }

                            // Rumble Strength Row
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Text {
                                    Layout.preferredWidth: 64
                                    textFormat: Text.PlainText
                                    text: "Rumble"
                                    color: btView.drawer.subMuted
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 10
                                    font.weight: Font.Medium
                                }

                                Repeater {
                                    model: [
                                        { val: 0,   label: "Off" },
                                        { val: 35,  label: "Low" },
                                        { val: 65,  label: "Med" },
                                        { val: 80,  label: "High" },
                                        { val: 100, label: "Max" }
                                    ]
                                    delegate: Rectangle {
                                        required property var modelData
                                        readonly property bool selected: ds4View.cfgRumbleStrength === modelData.val
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 22
                                        radius: 11
                                        color: selected
                                            ? btView.btTint(0.22)
                                            : (rmbM.containsMouse ? btView.drawer.pillHover : btView.drawer.pillBg)
                                        border.width: 1
                                        border.color: selected ? btView.btAccent : btView.drawer.pillRim

                                        Text {
                                            anchors.centerIn: parent
                                            textFormat: Text.PlainText
                                            text: modelData.label
                                            color: selected ? btView.btAccent : btView.drawer.ink
                                            font.family: "Adwaita Sans"
                                            font.pixelSize: 10
                                            font.weight: selected ? Font.DemiBold : Font.Medium
                                        }

                                        MouseArea {
                                            id: rmbM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: ds4View.setConfigFlag("--rumble-strength", modelData.val)
                                        }
                                    }
                                }
                            }

                            // Bluetooth Poll Interval Row
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Text {
                                    Layout.preferredWidth: 64
                                    textFormat: Text.PlainText
                                    text: "BT Poll"
                                    color: btView.drawer.subMuted
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 10
                                    font.weight: Font.Medium
                                }

                                Repeater {
                                    model: [
                                        { ms: 1,  label: "1000Hz" },
                                        { ms: 2,  label: "500Hz" },
                                        { ms: 4,  label: "250Hz" },
                                        { ms: 10, label: "100Hz" }
                                    ]
                                    delegate: Rectangle {
                                        required property var modelData
                                        readonly property bool selected: ds4View.cfgPollMs === modelData.ms
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 22
                                        radius: 11
                                        color: selected
                                            ? btView.btTint(0.22)
                                            : (pollM.containsMouse ? btView.drawer.pillHover : btView.drawer.pillBg)
                                        border.width: 1
                                        border.color: selected ? btView.btAccent : btView.drawer.pillRim

                                        Text {
                                            anchors.centerIn: parent
                                            textFormat: Text.PlainText
                                            text: modelData.label
                                            color: selected ? btView.btAccent : btView.drawer.ink
                                            font.family: btView.root.mono
                                            font.pixelSize: 9
                                            font.weight: selected ? Font.Bold : Font.Medium
                                        }

                                        MouseArea {
                                            id: pollM
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: ds4View.setConfigFlag("--poll-ms", modelData.ms)
                                        }
                                    }
                                }
                            }

                            // Auto-Apply & Manual Apply Row
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 24
                                    radius: 12
                                    color: ds4View.cfgAutoApply
                                        ? btView.btTint(0.16)
                                        : (autoAppM.containsMouse ? btView.drawer.pillHover : btView.drawer.pillBg)
                                    border.width: 1
                                    border.color: ds4View.cfgAutoApply ? btView.btTint(0.45) : btView.drawer.pillRim

                                    Row {
                                        anchors.centerIn: parent
                                        spacing: 6
                                        Rectangle {
                                            width: 7; height: 7; radius: 3.5
                                            anchors.verticalCenter: parent.verticalCenter
                                            color: ds4View.cfgAutoApply ? btView.btAccent : btView.drawer.subMuted
                                        }
                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            textFormat: Text.PlainText
                                            text: ds4View.cfgAutoApply ? "Auto-apply on connect · On" : "Auto-apply on connect · Off"
                                            color: ds4View.cfgAutoApply ? btView.btAccent : btView.drawer.muted
                                            font.family: "Adwaita Sans"
                                            font.pixelSize: 10
                                            font.weight: Font.DemiBold
                                        }
                                    }

                                    MouseArea {
                                        id: autoAppM
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: ds4View.setConfigFlag("--auto-apply", ds4View.cfgAutoApply ? 0 : 1)
                                    }
                                }

                                Rectangle {
                                    readonly property bool canApply: ds4View.connected && ds4View.hidWritable && !ds4CmdProc.running
                                    Layout.preferredWidth: Math.round(appNowTxt.implicitWidth) + 18
                                    Layout.preferredHeight: 24
                                    radius: 12
                                    opacity: canApply ? 1.0 : 0.45
                                    color: appNowM.containsMouse && canApply ? btView.drawer.pillHover : btView.drawer.pillBg
                                    border.width: 1
                                    border.color: btView.drawer.pillRim

                                    Text {
                                        id: appNowTxt
                                        anchors.centerIn: parent
                                        textFormat: Text.PlainText
                                        text: "Apply"
                                        color: btView.drawer.ink
                                        font.family: "Adwaita Sans"
                                        font.pixelSize: 10
                                        font.weight: Font.DemiBold
                                    }

                                    MouseArea {
                                        id: appNowM
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        enabled: parent.canApply
                                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onClicked: ds4View.runDs4(["apply"])
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 10

        // ── Top Sub-Tab Switcher (All | AKKO | Q20i | DS4) + Bluetooth Actions ──
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 32
            spacing: 8

            Rectangle {
                Layout.preferredWidth: Math.round(subSegRow.implicitWidth) + 10
                Layout.preferredHeight: 30
                radius: 15
                color: drawer.segmentTrackBg
                border.width: 1
                border.color: drawer.cardBorder

                Row {
                    id: subSegRow
                    anchors.centerIn: parent
                    spacing: 3

                    Repeater {
                        model: {
                            var tabs = [{
                                id: "all",
                                label: "All",
                                badge: "",
                                dotColor: btView.btOn ? btView.btAccent : drawer.subMuted,
                                showDot: false
                            }]
                            if (btView.hasAkko) {
                                tabs.push({
                                    id: "akko",
                                    label: "AKKO 5075B+",
                                    badge: btView.akkoConnected && btView.akkoBattery !== null ? (btView.akkoBattery + "%") : "",
                                    dotColor: btView.akkoConnected
                                        ? (btView.akkoConnType === "bluetooth" ? btView.btAccent : drawer.liveGreen)
                                        : drawer.subMuted,
                                    showDot: true
                                })
                            }
                            if (btView.hasSoundcore) {
                                tabs.push({
                                    id: "soundcore",
                                    label: btView.scName,
                                    badge: btView.scBatteryText,
                                    dotColor: btView.scConnected ? btView.btAccent : drawer.subMuted,
                                    showDot: true
                                })
                            }
                            if (btView.hasDs4) {
                                tabs.push({
                                    id: "ds4",
                                    label: "DS4",
                                    badge: btView.ds4BatteryText,
                                    dotColor: btView.ds4Connected
                                        ? (btView.ds4ConnType === "usb" ? drawer.liveGreen : btView.ds4Accent)
                                        : drawer.subMuted,
                                    showDot: true
                                })
                            }
                            return tabs
                        }
                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool active: btView.subTab === modelData.id
                            height: 24
                            width: Math.round(stRow.implicitWidth) + 18
                            radius: 12
                            color: active
                                ? drawer.segmentThumbBg
                                : (stM.containsMouse ? Qt.rgba(drawer.ink.r, drawer.ink.g, drawer.ink.b, 0.08) : "transparent")
                            border.width: active ? 1 : 0
                            border.color: active ? Qt.rgba(1, 1, 1, drawer.pitchBlack ? 0.14 : 0.0) : "transparent"

                            Behavior on color { ColorAnimation { duration: 120 } }

                            Row {
                                id: stRow
                                anchors.centerIn: parent
                                spacing: 5

                                Rectangle {
                                    visible: modelData.showDot
                                    width: 6
                                    height: 6
                                    radius: 3
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: (active && drawer.monoDark) ? drawer.onAccent : modelData.dotColor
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

                                Text {
                                    visible: modelData.badge !== ""
                                    anchors.verticalCenter: parent.verticalCenter
                                    textFormat: Text.PlainText
                                    text: modelData.badge
                                    color: active ? drawer.segmentThumbText : drawer.subMuted
                                    font.family: root.mono
                                    font.pixelSize: 10
                                    font.weight: Font.DemiBold
                                }
                            }

                            MouseArea {
                                id: stM
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.notchBluetoothSubTab = modelData.id
                            }
                        }
                    }
                }
            }

            Item { Layout.fillWidth: true; Layout.preferredHeight: 1 }

            // Power Toggle Pill
            Rectangle {
                Layout.preferredWidth: Math.round(pwrRow.implicitWidth) + 18
                Layout.preferredHeight: 30
                radius: 15
                color: btView.btOn
                    ? btView.btTint(0.16)
                    : (pwrM.containsMouse ? drawer.pillHover : drawer.pillBg)
                border.width: 1
                border.color: btView.btOn ? btView.btTint(0.50) : drawer.pillRim

                Row {
                    id: pwrRow
                    anchors.centerIn: parent
                    spacing: 6
                    IconText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: IconMap.icon(!btView.btOn
                            ? "bluetooth_disabled"
                            : (btView.numConnected > 0 ? "bluetooth_connected" : "bluetooth"))
                        font.pixelSize: 14
                        color: btView.btOn ? btView.btAccent : drawer.muted
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        textFormat: Text.PlainText
                        text: btView.btOn ? "On" : "Off"
                        color: btView.btOn ? btView.btAccent : drawer.ink
                        font.family: "Adwaita Sans"
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                    }
                }
                MouseArea {
                    id: pwrM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { powerProc.running = false; powerProc.running = true }
                }
            }

            Rectangle {
                visible: btView.btOn && btView.subTab === "all"
                Layout.preferredWidth: Math.round(scanLbl.implicitWidth) + 18
                Layout.preferredHeight: 30
                radius: 15
                color: btView.scanning
                    ? btView.btTint(0.18)
                    : (scanM.containsMouse ? drawer.pillHover : drawer.pillBg)
                border.width: 1
                border.color: btView.scanning ? btView.btAccent : drawer.pillRim

                Text {
                    id: scanLbl
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: btView.scanning ? "Scanning…" : "Scan Devices"
                    color: btView.scanning ? btView.btAccent : drawer.ink
                    font.family: "Adwaita Sans"
                    font.pixelSize: 11
                    font.weight: Font.Medium
                }
                MouseArea {
                    id: scanM
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: !btView.scanning
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: { scanProc.running = false; scanProc.running = true }
                }
            }

            Rectangle {
                Layout.preferredWidth: Math.round(setLbl.implicitWidth) + 18
                Layout.preferredHeight: 30
                radius: 15
                color: setM.containsMouse ? drawer.pillHover : drawer.pillBg
                border.width: 1
                border.color: drawer.pillRim

                Text {
                    id: setLbl
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: "System UI"
                    color: drawer.muted
                    font.family: "Adwaita Sans"
                    font.pixelSize: 10
                    font.weight: Font.Medium
                }
                MouseArea {
                    id: setM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.notchPinned = false
                        root.notchExpanded = false
                        btRunner.running = false
                        btRunner.running = true
                    }
                }
            }
        }

        // ── TAB 1: ALL (Supported Driver Plugins + Bluetooth Devices Grid) ──
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10
            visible: btView.subTab === "all"

            // Supported Driver Plugins Bento Row (auto-shown only when matching hardware is detected/paired)
            RowLayout {
                visible: btView.hasAnyDriverDevice
                Layout.fillWidth: true
                Layout.fillHeight: false
                Layout.preferredHeight: 144
                Layout.minimumHeight: 144
                Layout.maximumHeight: 144
                spacing: 10

                // Driver Plugin 1: AKKO 5075B Plus
                Rectangle {
                    id: akkoDriverCard
                    visible: btView.hasAkko
                    readonly property color accentCol: !btView.akkoConnected
                        ? drawer.muted
                        : (btView.akkoConnType === "bluetooth" ? btView.btAccent : drawer.liveGreen)

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 14
                    color: akkoCardM.containsMouse ? drawer.cardHover : drawer.cardBg
                    border.width: 1
                    border.color: btView.akkoConnected
                        ? Qt.rgba(accentCol.r, accentCol.g, accentCol.b, 0.40)
                        : (akkoCardM.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : drawer.cardBorder)

                    Behavior on color { ColorAnimation { duration: 120 } }

                    MouseArea {
                        id: akkoCardM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.notchBluetoothSubTab = "akko"
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 11
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            Rectangle {
                                Layout.preferredWidth: 32
                                Layout.preferredHeight: 32
                                radius: 9
                                color: btView.akkoConnected
                                    ? Qt.rgba(akkoDriverCard.accentCol.r, akkoDriverCard.accentCol.g, akkoDriverCard.accentCol.b, 0.18)
                                    : drawer.badgeBg
                                border.width: 1
                                border.color: btView.akkoConnected
                                    ? Qt.rgba(akkoDriverCard.accentCol.r, akkoDriverCard.accentCol.g, akkoDriverCard.accentCol.b, 0.35)
                                    : drawer.cardBorder

                                Text {
                                    anchors.centerIn: parent
                                    textFormat: Text.PlainText
                                    text: btView.akkoConnType === "bluetooth"
                                        ? "󰂯"
                                        : (btView.akkoConnType === "2.4g" ? "󰖩" : (btView.akkoConnected ? "󰌌" : "󰌐"))
                                    color: btView.akkoConnected ? akkoDriverCard.accentCol : drawer.muted
                                    font.family: root.mono
                                    font.pixelSize: 15
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1

                                Text {
                                    Layout.fillWidth: true
                                    textFormat: Text.PlainText
                                    text: "AKKO 5075B Plus"
                                    color: drawer.ink
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 13
                                    font.weight: Font.Bold
                                    elide: Text.ElideRight
                                }

                                Text {
                                    Layout.fillWidth: true
                                    textFormat: Text.PlainText
                                    text: btView.akkoConnected ? btView.akkoConnLabel : "Driver plugin · Disconnected"
                                    color: btView.akkoConnected ? akkoDriverCard.accentCol : drawer.muted
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 10
                                    elide: Text.ElideRight
                                }
                            }

                            Rectangle {
                                visible: btView.akkoBattery !== null || btView.akkoCharging
                                Layout.preferredWidth: Math.round(akkoBattLbl.implicitWidth) + 12
                                Layout.preferredHeight: 20
                                radius: 10
                                color: Qt.rgba(akkoDriverCard.accentCol.r, akkoDriverCard.accentCol.g, akkoDriverCard.accentCol.b, 0.16)
                                border.width: 1
                                border.color: Qt.rgba(akkoDriverCard.accentCol.r, akkoDriverCard.accentCol.g, akkoDriverCard.accentCol.b, 0.38)

                                Text {
                                    id: akkoBattLbl
                                    anchors.centerIn: parent
                                    textFormat: Text.PlainText
                                    text: (btView.akkoBattery !== null ? btView.akkoBattery + "%" : "")
                                        + (btView.akkoCharging ? " 󰂄" : "")
                                    color: akkoDriverCard.accentCol
                                    font.family: root.mono
                                    font.pixelSize: 10
                                    font.weight: Font.Bold
                                }
                            }
                        }

                        // Centered AKKO 75% Keyboard Prototype Visual
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            AkkoKeyboardVisual {
                                anchors.centerIn: parent
                                active: btView.akkoConnected
                                accentColor: akkoDriverCard.accentCol
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 4

                            Repeater {
                                model: [
                                    { key: "wired", label: "USB" },
                                    { key: "2.4g", label: "2.4G" },
                                    { key: "bluetooth", label: "BT" }
                                ]
                                delegate: Rectangle {
                                    required property var modelData
                                    readonly property bool active: btView.akkoConnType === modelData.key
                                    readonly property bool clickableBt: modelData.key === "bluetooth"
                                        && btView.akkoBtPaired && btView.akkoBtMac !== "" && !connProc.running
                                    height: 22
                                    width: Math.round(akChipTxt.implicitWidth) + 11
                                    radius: 11
                                    color: active
                                        ? Qt.rgba(akkoDriverCard.accentCol.r, akkoDriverCard.accentCol.g, akkoDriverCard.accentCol.b, 0.22)
                                        : (akChipM.containsMouse && clickableBt ? drawer.pillHover : drawer.badgeBg)
                                    border.width: 1
                                    border.color: active
                                        ? akkoDriverCard.accentCol
                                        : (clickableBt ? drawer.pillRim : drawer.cardBorder)

                                    Text {
                                        id: akChipTxt
                                        anchors.centerIn: parent
                                        textFormat: Text.PlainText
                                        text: modelData.label
                                        color: active ? akkoDriverCard.accentCol : drawer.muted
                                        font.family: "Adwaita Sans"
                                        font.pixelSize: 10
                                        font.weight: active ? Font.DemiBold : Font.Medium
                                    }

                                    MouseArea {
                                        id: akChipM
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        enabled: clickableBt
                                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onClicked: btView.connectMac(btView.akkoBtMac, btView.akkoBtConnected)
                                    }
                                }
                            }

                            Item { Layout.fillWidth: true; Layout.preferredHeight: 1 }

                            Rectangle {
                                Layout.preferredWidth: Math.round(akOpenTxt.implicitWidth) + 12
                                Layout.preferredHeight: 22
                                radius: 11
                                color: akkoCardM.containsMouse ? drawer.pillHover : drawer.pillBg
                                border.width: 1
                                border.color: drawer.pillRim

                                Text {
                                    id: akOpenTxt
                                    anchors.centerIn: parent
                                    textFormat: Text.PlainText
                                    text: "Driver →"
                                    color: drawer.ink
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 10
                                    font.weight: Font.Medium
                                }
                            }
                        }
                    }
                }

                // Driver Plugin 2: Soundcore Q20i
                Rectangle {
                    id: scDriverCard
                    visible: btView.hasSoundcore
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 14
                    color: scCardM.containsMouse ? drawer.cardHover : drawer.cardBg
                    border.width: 1
                    border.color: btView.scConnected
                        ? btView.btTint(0.45)
                        : (scCardM.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : drawer.cardBorder)

                    Behavior on color { ColorAnimation { duration: 120 } }

                    MouseArea {
                        id: scCardM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.notchBluetoothSubTab = "soundcore"
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 11
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            Rectangle {
                                Layout.preferredWidth: 32
                                Layout.preferredHeight: 32
                                radius: 9
                                color: btView.scConnected
                                    ? btView.btTint(0.20)
                                    : drawer.badgeBg
                                border.width: 1
                                border.color: btView.scConnected
                                    ? btView.btTint(0.40)
                                    : drawer.cardBorder

                                Text {
                                    anchors.centerIn: parent
                                    textFormat: Text.PlainText
                                    text: "󰋋"
                                    color: btView.scConnected ? btView.btAccent : drawer.muted
                                    font.family: root.mono
                                    font.pixelSize: 16
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1

                                Text {
                                    Layout.fillWidth: true
                                    textFormat: Text.PlainText
                                    text: btView.scName
                                    color: drawer.ink
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 13
                                    font.weight: Font.Bold
                                    elide: Text.ElideRight
                                }

                                Text {
                                    Layout.fillWidth: true
                                    textFormat: Text.PlainText
                                    text: {
                                        if (!btView.scConnected)
                                            return btView.scSnapshot.connected === false ? "Driver plugin · Disconnected" : "Driver plugin · Unavailable"
                                        var m = btView.scSnapshot.noise_mode
                                        if (m === "NoiseCanceling") return "Connected · ANC"
                                        if (m === "Transparency") return "Connected · Transparency"
                                        if (m === "Normal") return "Connected · Normal"
                                        if (btView.scActiveCodec !== "") return "Connected · " + btView.scActiveCodec
                                        return "Connected via Bluetooth"
                                    }
                                    color: btView.scConnected ? btView.btAccent : drawer.muted
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 10
                                    elide: Text.ElideRight
                                }
                            }

                            Rectangle {
                                visible: btView.scBatteryText !== ""
                                Layout.preferredWidth: Math.round(scBattLbl.implicitWidth) + 12
                                Layout.preferredHeight: 20
                                radius: 10
                                color: btView.btTint(0.16)
                                border.width: 1
                                border.color: btView.btTint(0.40)

                                Text {
                                    id: scBattLbl
                                    anchors.centerIn: parent
                                    textFormat: Text.PlainText
                                    text: btView.scBatteryText
                                    color: btView.btAccent
                                    font.family: root.mono
                                    font.pixelSize: 10
                                    font.weight: Font.Bold
                                }
                            }
                        }

                        // Centered Soundcore Q20i Over-Ear Headphone Prototype Visual
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            SoundcoreHeadphoneVisual {
                                anchors.centerIn: parent
                                active: btView.scConnected
                                noiseMode: btView.scSnapshot.noise_mode || ""
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 4

                            Repeater {
                                model: [
                                    { label: "Norm", value: "Normal", cmd: "normal" },
                                    { label: "Trans", value: "Transparency", cmd: "transparency" },
                                    { label: "ANC", value: "NoiseCanceling", cmd: "noise-canceling" }
                                ]
                                delegate: Rectangle {
                                    required property var modelData
                                    readonly property bool active: btView.scConnected && btView.scSnapshot.noise_mode === modelData.value
                                    readonly property bool canClick: btView.scConnected
                                        && !btView.scBusy
                                        && Array.isArray(btView.scSnapshot.noise_modes)
                                        && btView.scSnapshot.noise_modes.indexOf(modelData.value) >= 0

                                    visible: btView.scConnected && btView.scSupportsAnc
                                    height: 22
                                    width: Math.round(ncTxt.implicitWidth) + 10
                                    radius: 11
                                    opacity: canClick || active ? 1.0 : 0.45
                                    color: active
                                        ? btView.btTint(0.22)
                                        : (ncM.containsMouse && canClick ? drawer.pillHover : drawer.badgeBg)
                                    border.width: 1
                                    border.color: active ? btView.btAccent : drawer.pillRim

                                    Text {
                                        id: ncTxt
                                        anchors.centerIn: parent
                                        textFormat: Text.PlainText
                                        text: modelData.label
                                        color: active ? btView.btAccent : drawer.ink
                                        font.family: "Adwaita Sans"
                                        font.pixelSize: 10
                                        font.weight: active ? Font.DemiBold : Font.Medium
                                    }

                                    MouseArea {
                                        id: ncM
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        enabled: canClick
                                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onClicked: if (btView.scService) btView.scService.setMode(modelData.cmd)
                                    }
                                }
                            }

                            Repeater {
                                model: (btView.scConnected && !btView.scSupportsAnc) ? btView.scAudioProfiles : []
                                delegate: Rectangle {
                                    required property var modelData
                                    readonly property bool active: modelData.active === true
                                    readonly property bool canClick: btView.scConnected && !btView.scBusy

                                    height: 22
                                    width: Math.round(prTxt.implicitWidth) + 10
                                    radius: 11
                                    opacity: canClick || active ? 1.0 : 0.45
                                    color: active
                                        ? btView.btTint(0.22)
                                        : (prM.containsMouse && canClick ? drawer.pillHover : drawer.badgeBg)
                                    border.width: 1
                                    border.color: active ? btView.btAccent : drawer.pillRim

                                    Text {
                                        id: prTxt
                                        anchors.centerIn: parent
                                        textFormat: Text.PlainText
                                        text: String(modelData.short_label || modelData.codec || modelData.id)
                                        color: active ? btView.btAccent : drawer.ink
                                        font.family: "Adwaita Sans"
                                        font.pixelSize: 10
                                        font.weight: active ? Font.DemiBold : Font.Medium
                                    }

                                    MouseArea {
                                        id: prM
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        enabled: canClick
                                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onClicked: if (btView.scService) btView.scService.setProfile(modelData.id)
                                    }
                                }
                            }

                            Rectangle {
                                visible: btView.scConnected && !btView.scSupportsAnc && btView.scAudioProfiles.length === 0 && btView.scFallbackMac !== "" && btView.btOn
                                height: 22
                                width: Math.round(scDiscTxt.implicitWidth) + 14
                                radius: 11
                                color: scDiscM.containsMouse ? drawer.pillHover : drawer.pillBg
                                border.width: 1
                                border.color: drawer.pillRim

                                Text {
                                    id: scDiscTxt
                                    anchors.centerIn: parent
                                    textFormat: Text.PlainText
                                    text: connProc.running ? "Updating…" : "Disconnect"
                                    color: drawer.ink
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 10
                                    font.weight: Font.Medium
                                }

                                MouseArea {
                                    id: scDiscM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    enabled: !connProc.running
                                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: btView.connectMac(btView.scFallbackMac, true)
                                }
                            }

                            Rectangle {
                                visible: !btView.scConnected && btView.scFallbackMac !== "" && btView.btOn
                                height: 22
                                width: Math.round(scConnTxt.implicitWidth) + 14
                                radius: 11
                                color: scConnM.containsMouse ? drawer.pillHover : drawer.pillBg
                                border.width: 1
                                border.color: drawer.pillRim

                                Text {
                                    id: scConnTxt
                                    anchors.centerIn: parent
                                    textFormat: Text.PlainText
                                    text: connProc.running ? "Connecting…" : "Connect"
                                    color: drawer.ink
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 10
                                    font.weight: Font.Medium
                                }

                                MouseArea {
                                    id: scConnM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    enabled: !connProc.running
                                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: btView.connectMac(btView.scFallbackMac, false)
                                }
                            }

                            Item { Layout.fillWidth: true; Layout.preferredHeight: 1 }

                            Rectangle {
                                Layout.preferredWidth: Math.round(scOpenTxt.implicitWidth) + 12
                                Layout.preferredHeight: 22
                                radius: 11
                                color: scCardM.containsMouse ? drawer.pillHover : drawer.pillBg
                                border.width: 1
                                border.color: drawer.pillRim

                                Text {
                                    id: scOpenTxt
                                    anchors.centerIn: parent
                                    textFormat: Text.PlainText
                                    text: "Driver →"
                                    color: drawer.ink
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 10
                                    font.weight: Font.Medium
                                }
                            }
                        }
                    }
                }

                // Driver Plugin 3: Sony DualShock 4
                Rectangle {
                    id: ds4DriverCard
                    visible: btView.hasDs4
                    readonly property color accentCol: !btView.ds4Connected
                        ? drawer.muted
                        : btView.ds4Accent

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 14
                    color: ds4CardM.containsMouse ? drawer.cardHover : drawer.cardBg
                    border.width: 1
                    border.color: btView.ds4Connected
                        ? Qt.rgba(accentCol.r, accentCol.g, accentCol.b, 0.44)
                        : (ds4CardM.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : drawer.cardBorder)

                    Behavior on color { ColorAnimation { duration: 120 } }

                    MouseArea {
                        id: ds4CardM
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.notchBluetoothSubTab = "ds4"
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 11
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 9

                            Rectangle {
                                Layout.preferredWidth: 32
                                Layout.preferredHeight: 32
                                radius: 9
                                color: btView.ds4Connected
                                    ? Qt.rgba(ds4DriverCard.accentCol.r, ds4DriverCard.accentCol.g, ds4DriverCard.accentCol.b, 0.18)
                                    : drawer.badgeBg
                                border.width: 1
                                border.color: btView.ds4Connected
                                    ? Qt.rgba(ds4DriverCard.accentCol.r, ds4DriverCard.accentCol.g, ds4DriverCard.accentCol.b, 0.38)
                                    : drawer.cardBorder

                                IconText {
                                    anchors.centerIn: parent
                                    text: "sports_esports"
                                    font.pixelSize: 16
                                    color: btView.ds4Connected ? ds4DriverCard.accentCol : drawer.muted
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1

                                Text {
                                    Layout.fillWidth: true
                                    textFormat: Text.PlainText
                                    text: "DualShock 4"
                                    color: drawer.ink
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 13
                                    font.weight: Font.Bold
                                    elide: Text.ElideRight
                                }

                                Text {
                                    Layout.fillWidth: true
                                    textFormat: Text.PlainText
                                    text: btView.ds4Connected
                                        ? ("Connected · " + btView.ds4ConnLabel)
                                        : (btView.ds4BtPaired ? "Driver plugin · Paired" : "Driver plugin · Disconnected")
                                    color: btView.ds4Connected ? ds4DriverCard.accentCol : drawer.muted
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 10
                                    elide: Text.ElideRight
                                }
                            }

                            Rectangle {
                                visible: btView.ds4Battery !== null || btView.ds4Charging
                                Layout.preferredWidth: Math.round(ds4BattLbl.implicitWidth) + 12
                                Layout.preferredHeight: 20
                                radius: 10
                                color: Qt.rgba(ds4DriverCard.accentCol.r, ds4DriverCard.accentCol.g, ds4DriverCard.accentCol.b, 0.16)
                                border.width: 1
                                border.color: Qt.rgba(ds4DriverCard.accentCol.r, ds4DriverCard.accentCol.g, ds4DriverCard.accentCol.b, 0.38)

                                Text {
                                    id: ds4BattLbl
                                    anchors.centerIn: parent
                                    textFormat: Text.PlainText
                                    text: (btView.ds4Battery !== null ? btView.ds4Battery + "%" : "")
                                        + (btView.ds4Charging ? " 󰂄" : "")
                                    color: ds4DriverCard.accentCol
                                    font.family: root.mono
                                    font.pixelSize: 10
                                    font.weight: Font.Bold
                                }
                            }
                        }

                        // Centered DualShock 4 Prototype Visual
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            Ds4ControllerVisual {
                                anchors.centerIn: parent
                                width: 132
                                height: 54
                                active: btView.ds4Connected
                                previewGlow: false
                                themeAdaptive: true
                                lightbarColor: btView.drawer.monoDark
                                    ? Qt.color("#FFFFFF")
                                    : (btView.drawer.pitchBlack
                                        ? Qt.color(btView.ds4EffectiveHex || "#3B82F6")
                                        : btView.drawer.accent)
                                accentColor: ds4DriverCard.accentCol
                                flashMode: btView.ds4Config && btView.ds4Config.flash_mode ? String(btView.ds4Config.flash_mode) : "solid"
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 4

                            Repeater {
                                model: [
                                    { key: "usb", label: "USB" },
                                    { key: "bluetooth", label: "BT" }
                                ]
                                delegate: Rectangle {
                                    required property var modelData
                                    readonly property bool active: btView.ds4ConnType === modelData.key
                                    readonly property bool clickableBt: modelData.key === "bluetooth"
                                        && btView.ds4BtPaired && btView.ds4BtMac !== "" && !connProc.running
                                    height: 22
                                    width: Math.round(ds4ChipTxt.implicitWidth) + 11
                                    radius: 11
                                    color: active
                                        ? Qt.rgba(ds4DriverCard.accentCol.r, ds4DriverCard.accentCol.g, ds4DriverCard.accentCol.b, 0.22)
                                        : (ds4ChipM.containsMouse && clickableBt ? drawer.pillHover : drawer.badgeBg)
                                    border.width: 1
                                    border.color: active
                                        ? ds4DriverCard.accentCol
                                        : (clickableBt ? drawer.pillRim : drawer.cardBorder)

                                    Text {
                                        id: ds4ChipTxt
                                        anchors.centerIn: parent
                                        textFormat: Text.PlainText
                                        text: modelData.label
                                        color: active ? ds4DriverCard.accentCol : drawer.muted
                                        font.family: "Adwaita Sans"
                                        font.pixelSize: 10
                                        font.weight: active ? Font.DemiBold : Font.Medium
                                    }

                                    MouseArea {
                                        id: ds4ChipM
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        enabled: clickableBt
                                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onClicked: btView.connectMac(btView.ds4BtMac, btView.ds4BtConnected)
                                    }
                                }
                            }

                            Rectangle {
                                visible: !btView.ds4Connected && btView.ds4BtPaired && btView.ds4BtMac !== "" && btView.btOn
                                height: 22
                                width: Math.round(ds4ConnTxt.implicitWidth) + 11
                                radius: 11
                                color: ds4ConnM.containsMouse ? drawer.pillHover : drawer.pillBg
                                border.width: 1
                                border.color: drawer.pillRim

                                Text {
                                    id: ds4ConnTxt
                                    anchors.centerIn: parent
                                    textFormat: Text.PlainText
                                    text: connProc.running ? "…" : "Connect"
                                    color: drawer.ink
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 10
                                    font.weight: Font.Medium
                                }

                                MouseArea {
                                    id: ds4ConnM
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    enabled: !connProc.running
                                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: btView.connectMac(btView.ds4BtMac, false)
                                }
                            }

                            Item { Layout.fillWidth: true; Layout.preferredHeight: 1 }

                            Rectangle {
                                Layout.preferredWidth: Math.round(ds4OpenTxt.implicitWidth) + 12
                                Layout.preferredHeight: 22
                                radius: 11
                                color: ds4CardM.containsMouse ? drawer.pillHover : drawer.pillBg
                                border.width: 1
                                border.color: drawer.pillRim

                                Text {
                                    id: ds4OpenTxt
                                    anchors.centerIn: parent
                                    textFormat: Text.PlainText
                                    text: "Driver →"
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

            // Bluetooth Devices Bento Grid / Off State
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumHeight: 150
                radius: 15
                color: drawer.cardBg
                border.width: 1
                border.color: drawer.cardBorder
                clip: true

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 8
                    visible: btView.btOn && btView.devices.length > 0

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 2
                        Layout.rightMargin: 2

                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: "BLUETOOTH DEVICES"
                            color: drawer.muted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                        }

                        Text {
                            textFormat: Text.PlainText
                            text: btView.numConnected > 0
                                ? (btView.numConnected === 1 ? "1 connected" : btView.numConnected + " connected")
                                : (btView.devices.length + " known or nearby")
                            color: btView.numConnected > 0 ? btView.btAccent : drawer.subMuted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 10
                            font.weight: Font.Medium
                        }
                    }

                    Flickable {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        contentWidth: width
                        contentHeight: btGrid.implicitHeight
                        boundsBehavior: Flickable.StopAtBounds
                        clip: true

                        Grid {
                            id: btGrid
                            width: parent.width
                            columns: 2
                            columnSpacing: 8
                            rowSpacing: 8

                            Repeater {
                                model: btView.devices
                                delegate: Rectangle {
                                    id: devCard
                                    required property var modelData
                                    readonly property var driverTag: btView.driverTagForDevice(modelData)

                                    width: Math.floor((btGrid.width - 8) / 2)
                                    height: 54
                                    radius: 12
                                    color: modelData.connected
                                        ? drawer.accentTintBg
                                        : (devM.containsMouse ? drawer.cardHover : drawer.subtleBg)
                                    border.width: 1
                                    border.color: modelData.connected
                                        ? drawer.accentTintRim
                                        : (devM.containsMouse ? drawer.hoverRim : drawer.cardBorder)

                                    Behavior on color { ColorAnimation { duration: 120 } }

                                    MouseArea {
                                        id: devM
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: btView.activateDevice(devCard.modelData)
                                    }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 10
                                        spacing: 9

                                        Rectangle {
                                            Layout.preferredWidth: 30
                                            Layout.preferredHeight: 30
                                            radius: 8
                                            color: devCard.modelData.connected
                                                ? btView.btTint(0.22)
                                                : drawer.badgeBg

                                            IconText {
                                                anchors.centerIn: parent
                                                text: IconMap.icon(btView.deviceIconName(devCard.modelData))
                                                font.pixelSize: 15
                                                color: devCard.modelData.connected ? btView.btAccent : drawer.ink
                                            }
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 1

                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 6

                                                Text {
                                                    Layout.fillWidth: true
                                                    textFormat: Text.PlainText
                                                    text: devCard.modelData.name
                                                    color: drawer.ink
                                                    font.family: "Adwaita Sans"
                                                    font.pixelSize: 12
                                                    font.weight: Font.DemiBold
                                                    elide: Text.ElideRight
                                                }

                                                Rectangle {
                                                    visible: devCard.driverTag !== null
                                                    Layout.preferredWidth: Math.round(drvTagTxt.implicitWidth) + 10
                                                    Layout.preferredHeight: 16
                                                    radius: 8
                                                    color: drvTagM.containsMouse
                                                        ? btView.btTint(0.28)
                                                        : btView.btTint(0.14)
                                                    border.width: 1
                                                    border.color: btView.btTint(0.42)

                                                    Text {
                                                        id: drvTagTxt
                                                        anchors.centerIn: parent
                                                        textFormat: Text.PlainText
                                                        text: devCard.driverTag ? devCard.driverTag.label : ""
                                                        color: btView.btAccent
                                                        font.family: "Adwaita Sans"
                                                        font.pixelSize: 9
                                                        font.weight: Font.Bold
                                                    }

                                                    MouseArea {
                                                        id: drvTagM
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: if (devCard.driverTag) root.notchBluetoothSubTab = devCard.driverTag.id
                                                    }
                                                }
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                textFormat: Text.PlainText
                                                text: {
                                                    var bat = (devCard.modelData.battery !== undefined && devCard.modelData.battery !== null)
                                                        ? (" · " + devCard.modelData.battery + "%") : ""
                                                    if (devCard.modelData.connected) return "Connected" + bat
                                                    return devCard.modelData.paired
                                                        ? ("Paired" + bat + " · Tap to connect")
                                                        : "Available · Pair & connect"
                                                }
                                                color: devCard.modelData.connected ? btView.btAccent : drawer.muted
                                                font.family: "Adwaita Sans"
                                                font.pixelSize: 10
                                                elide: Text.ElideRight
                                            }
                                        }

                                        Rectangle {
                                            Layout.preferredWidth: Math.round(actTxt.implicitWidth) + 14
                                            Layout.preferredHeight: 22
                                            radius: 11
                                            color: devM.containsMouse ? drawer.pillHover : drawer.badgeBg
                                            border.width: 1
                                            border.color: drawer.pillRim
                                            opacity: connProc.running ? 0.5 : 1.0

                                            Text {
                                                id: actTxt
                                                anchors.centerIn: parent
                                                textFormat: Text.PlainText
                                                text: devCard.modelData.connected ? "Disconnect" : "Connect"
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
                }

                // Radio Off or Empty Device State
                Column {
                    anchors.centerIn: parent
                    spacing: 6
                    visible: !btView.btOn || btView.devices.length === 0

                    IconText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: IconMap.icon(btView.btOn ? "bluetooth_searching" : "bluetooth_disabled")
                        font.pixelSize: 24
                        color: btView.btOn ? btView.btAccent : drawer.subMuted
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        textFormat: Text.PlainText
                        text: !btView.btOn
                            ? "Bluetooth radio is turned off"
                            : (btView.scanning ? "Searching for nearby devices…" : "No Bluetooth devices found")
                        color: drawer.ink
                        font.family: "Adwaita Sans"
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                    }
                    Rectangle {
                        visible: !btView.btOn
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: turnOnLbl.implicitWidth + 22
                        height: 26
                        radius: 13
                        color: btView.btAccent
                        Text {
                            id: turnOnLbl
                            anchors.centerIn: parent
                            textFormat: Text.PlainText
                            text: "Turn On Bluetooth"
                            color: "#09090B"
                            font.family: "Adwaita Sans"
                            font.pixelSize: 11
                            font.weight: Font.Bold
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { powerProc.running = false; powerProc.running = true }
                        }
                    }
                }
            }
        }

        // ── TAB 2: AKKO 5075B Plus Driver Plugin ──
        AkkoDriverView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: btView.subTab === "akko"
        }

        // ── TAB 3: Soundcore Q20i Driver Plugin ──
        SoundcoreDriverView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: btView.subTab === "soundcore"
        }

        // ── TAB 4: Sony DualShock 4 Driver Plugin ──
        Ds4DriverView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: btView.subTab === "ds4"
        }
    }
}
