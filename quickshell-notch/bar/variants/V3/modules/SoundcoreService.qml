import QtQuick
import Quickshell
import Quickshell.Io

// One controller per Theme, shared by every output's Q20i widget.
Item {
    id: service
    width: 0
    height: 0
    property bool autoRefresh: true
    property var openOwners: []
    property string selectedMac: ""
    property var snapshot: ({
            name: "Headphones",
            connected: null,
            battery_percentage: null,
            supports_noise_control: false,
            devices: [],
            message: "Reading headset…"
        })
    property var pendingResult: null
    readonly property bool busy: query.running
    readonly property string backend: Quickshell.env("HOME") + "/Documents/soundcore-q20i/plugin/q20i.py"

    function setPanelOpen(owner, open) {
        var owners = openOwners.filter(function (item) {
            return item !== owner;
        });
        if (open)
            owners.push(owner);
        openOwners = owners;
    }
    function run(args) {
        if (query.running)
            return;
        pendingResult = null;
        var cmd = ["/usr/bin/python", backend].concat(args);
        var mac = String(selectedMac || "").trim();
        if (mac !== "")
            cmd = cmd.concat(["--mac", mac]);
        query.command = cmd;
        query.running = true;
    }
    function selectDevice(mac) {
        selectedMac = String(mac || "").trim();
        refresh();
    }
    function refresh() {
        run(["status"]);
    }
    function setMode(mode) {
        run(["mode", mode]);
    }
    function setProfile(profile) {
        run(["profile", profile]);
    }
    function poll() {
        var useBatteryOnly = snapshot.control_unavailable === true && snapshot.driver_kind === "soundcore-q20i";
        run(useBatteryOnly ? ["status", "--battery-only"] : ["status"]);
    }

    Process {
        id: query
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                try {
                    var value = JSON.parse(text);
                    if (value && value.schema_version === 1)
                        service.pendingResult = value;
                } catch (e) {
                    service.pendingResult = null;
                }
            }
        }
        onExited: {
            var wasAvailable = service.snapshot.settings_available === true;
            var previousMessage = service.snapshot.message;
            service.snapshot = service.pendingResult || {
                connected: null,
                battery_percentage: null,
                message: "Headset query failed. Refresh to try again."
            };
            var devName = (service.snapshot && service.snapshot.name) ? service.snapshot.name : "Headphones";
            if (!wasAvailable && service.snapshot.settings_available === true)
                console.info(devName + " settings available");
            else if (service.snapshot.connected && service.snapshot.status === "partial" && service.snapshot.message !== previousMessage)
                console.warn(devName + " settings: " + service.snapshot.message + (service.snapshot.error_detail ? " (" + service.snapshot.error_detail + ")" : ""));
        }
    }
    Timer {
        interval: 45000
        running: query.running
        onTriggered: query.signal(15)
    }
    Timer {
        interval: service.openOwners.length > 0 ? 20000 : 60000
        running: service.autoRefresh
        triggeredOnStart: true
        repeat: true
        onTriggered: service.poll()
    }
}
