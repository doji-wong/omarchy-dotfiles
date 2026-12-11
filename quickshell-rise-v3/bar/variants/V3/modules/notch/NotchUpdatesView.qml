import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import ".."
import "../../IconMap.js" as IconMap

Item {
    id: updView

    required property var root
    required property var drawer

    readonly property string subTab: root.activeUpdateTab || "packages"

    readonly property url packageFrontendUrl: Qt.resolvedUrl("../../../core/qs-system-update.sh")
    readonly property string packageFrontendScript: decodeURIComponent(String(packageFrontendUrl).replace(/^file:\/\//, ""))
    readonly property string packageApplyScript: Quickshell.env("HOME") + "/.local/bin/qs-arch-apply-update.sh"
    readonly property string themeCheckScript: Quickshell.env("HOME") + "/.config/quickshell/bin/qs-theme-update-check.sh"
    readonly property string themeApplyScript: Quickshell.env("HOME") + "/.config/quickshell/bin/qs-theme-apply-update.sh"
    readonly property string shellApplyScript: Quickshell.env("HOME") + "/.config/quickshell/bin/qs-shell-apply-update.sh"

    property string packageUpdateBackend: "detecting"
    property string packageUpdateMode: ""
    property string packageUpdateCommand: ""
    property string packageApplyProtocol: ""
    property bool packageBackendProbeResolved: false
    property int nowEpoch: Math.floor(Date.now() / 1000)

    readonly property bool usesOmarchyUpdater: packageUpdateBackend === "omarchy"
    readonly property bool packageUpdateBackendAvailable: usesOmarchyUpdater
        ? packageUpdateCommand !== ""
        : (packageUpdateBackend === "arch" && packageUpdateCommand !== "" && packageApplyProtocol === "2")

    readonly property var gateMap: {
        var m = ({})
        var r = root.archGateResults || []
        for (var i = 0; i < r.length; i++) m[r[i].pkg] = r[i]
        return m
    }

    readonly property int repoUpdatePackages: {
        var n = 0, u = root.archUpdates || []
        for (var i = 0; i < u.length; i++) if (u[i].source !== "aur") n++
        return n
    }
    readonly property int aurUpdatePackages: Math.max(0, (root.archUpdates || []).length - repoUpdatePackages)
    readonly property int repoOkPackages: {
        var n = 0, r = root.archGateResults || []
        for (var i = 0; i < r.length; i++) if (r[i].repo !== "aur" && r[i].verdict === "OK") n++
        return n
    }
    readonly property int aurReviewPackages: {
        var n = 0, r = root.archGateResults || []
        for (var i = 0; i < r.length; i++) if (r[i].repo === "aur" && r[i].verdict === "WARN") n++
        return n
    }

    readonly property bool repoScanFresh: root.archScanCheckedEpoch > 0
        && (nowEpoch - root.archScanCheckedEpoch) >= 0
        && (nowEpoch - root.archScanCheckedEpoch) <= root.archScanMaxAge
    readonly property bool repoScanMatchesUpdates: root.archScanSystemCount === repoUpdatePackages
    readonly property bool repoGateComplete: (root.archGateResults || []).length === (root.archUpdates || []).length
    readonly property bool repoGateAllowsFullUpgrade: repoUpdatePackages > 0
        && repoScanFresh
        && repoScanMatchesUpdates
        && repoGateComplete
        && repoOkPackages === repoUpdatePackages
        && (root.archGateState === "clean" || root.archGateState === "warn")
        && !root.archGateDegraded
    readonly property bool canUpdatePackages: packageUpdateBackendAvailable
        && (usesOmarchyUpdater || repoGateAllowsFullUpgrade)

    readonly property string packageUpdateButtonText: {
        if (canUpdatePackages) {
            return usesOmarchyUpdater
                ? "Open Omarchy Update"
                : ("Upgrade Repo (" + repoUpdatePackages + ")")
        }
        if (packageUpdateBackend === "detecting") return "Detecting…"
        if (packageUpdateBackend === "probe-failed") return "Probe Failed"
        if (packageUpdateBackend === "omarchy-broken") return "Updater Missing"
        if (packageUpdateBackend === "unsupported") return "Unavailable"
        if (repoUpdatePackages === 0) return "Up to date"
        if (!repoScanFresh) return "Refresh Required"
        if (!repoScanMatchesUpdates) return "Scan Drift"
        if (root.archGateState === "scanning") return "Scanning…"
        if (!repoGateComplete) return "Scan Incomplete"
        if (root.archGateDegraded) return "Protection Limited"
        if (root.archGateFail > 0 || root.archGateState === "blocked") return "Package Blocked"
        return "Unverified"
    }

    readonly property int cleanThemeCount: cleanThemeNames().length
    readonly property bool canApplyShell: root.shellUpdateBehind > 0
        && root.shellUpdateRepository !== ""
        && root.shellUpdateUpstreamRef !== ""
        && root.shellUpdateBaseCommit !== ""
        && root.shellUpdateTargetCommit !== ""
        && !root.shellUpdateChecking
        && !root.shellProgressRunning

    function shellQuote(value) {
        return "'" + String(value).replace(/'/g, "'\"'\"'") + "'"
    }
    function hexColor(c) {
        function h(v) {
            var x = Math.round(Math.max(0, Math.min(1, v)) * 255).toString(16)
            return x.length < 2 ? "0" + x : x
        }
        return "#" + h(c.r) + h(c.g) + h(c.b)
    }
    function themedGumEnvironment() {
        return [
            "GUM_CONFIRM_PROMPT_FOREGROUND=" + hexColor(root.ink),
            "GUM_CONFIRM_PROMPT_BACKGROUND=" + hexColor(root.bg),
            "GUM_CONFIRM_SELECTED_FOREGROUND=" + hexColor(root.paper),
            "GUM_CONFIRM_SELECTED_BACKGROUND=" + hexColor(root.seal),
            "GUM_CONFIRM_UNSELECTED_FOREGROUND=" + hexColor(root.ink),
            "GUM_CONFIRM_UNSELECTED_BACKGROUND=" + hexColor(root.bg)
        ]
    }
    function isPinnedThemeUpdate(t) {
        t = t || {}
        return !root.themeUpdChecking
            && t.state === "clean"
            && t.behind > 0
            && /^[A-Za-z0-9._-]+$/.test(t.name || "")
            && typeof t.baseCommit === "string" && t.baseCommit.length > 0
            && typeof t.targetCommit === "string" && t.targetCommit.length > 0
    }
    function cleanThemeNames() {
        var out = [], list = root.themeUpdList || []
        for (var i = 0; i < list.length; i++) {
            var t = list[i] || {}
            if (isPinnedThemeUpdate(t)) out.push(t.name)
        }
        return out
    }
    function launchPackageUpdate(command) {
        updateRunner.command = ["env", "-u", "NO_COLOR"]
            .concat(themedGumEnvironment())
            .concat([packageFrontendScript, "--launch"])
            .concat(command)
        root.notchPinned = false
        root.notchExpanded = false
        updateRunner.running = false
        updateRunner.running = true
    }
    function launchThemeTerminal(inner) {
        updateRunner.command = ["bash", "-c", "omarchy-launch-floating-terminal-with-presentation " + shellQuote(inner)]
        root.notchPinned = false
        root.notchExpanded = false
        updateRunner.running = false
        updateRunner.running = true
    }
    function updateAllThemes() {
        if (root.themeUpdChecking || cleanThemeCount <= 0) return
        launchThemeTerminal("set +e; " + shellQuote(themeApplyScript) + " --all; rc=$?; " + shellQuote(themeCheckScript) + "; exit $rc")
    }
    function updateOneTheme(name) {
        if (root.themeUpdChecking || !/^[A-Za-z0-9._-]+$/.test(name || "")) return
        launchThemeTerminal("set +e; " + shellQuote(themeApplyScript) + " " + shellQuote(name) + "; rc=$?; " + shellQuote(themeCheckScript) + "; exit $rc")
    }
    function startShellApply() {
        if (!canApplyShell) return
        root.setShellProgressPanelOpen(true)
        var cmd = [
            "systemd-run", "--user", "--collect", "--quiet",
            "--unit=qs-shell-apply-" + Date.now(), "--property=Type=exec"
        ]
        var screenName = root.activePopupScreenName || (root.activePopupScreen && root.activePopupScreen.name) || ""
        var vars = [
            ["QS_SHELL_PROGRESS_SCREEN", screenName],
            ["DISPLAY", Quickshell.env("DISPLAY")],
            ["WAYLAND_DISPLAY", Quickshell.env("WAYLAND_DISPLAY")],
            ["XDG_RUNTIME_DIR", Quickshell.env("XDG_RUNTIME_DIR")],
            ["XDG_SESSION_ID", Quickshell.env("XDG_SESSION_ID")],
            ["XDG_SESSION_TYPE", Quickshell.env("XDG_SESSION_TYPE")],
            ["XDG_CURRENT_DESKTOP", Quickshell.env("XDG_CURRENT_DESKTOP")],
            ["QT_QPA_PLATFORM", Quickshell.env("QT_QPA_PLATFORM")],
            ["QT_QUICK_CONTROLS_STYLE", Quickshell.env("QT_QUICK_CONTROLS_STYLE")],
            ["HYPRLAND_INSTANCE_SIGNATURE", Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")],
            ["OMARCHY_PATH", Quickshell.env("OMARCHY_PATH")],
            ["PATH", Quickshell.env("PATH")]
        ]
        for (var i = 0; i < vars.length; i++) {
            if (vars[i][1] && String(vars[i][1]).length > 0)
                cmd.push("--setenv=" + vars[i][0] + "=" + vars[i][1])
        }
        cmd.push("bash", shellApplyScript)
        shellApplyProc.command = cmd
        shellApplyProc.running = false
        shellApplyProc.running = true
    }

    function refreshCurrentTab() {
        if (subTab === "packages") {
            nowEpoch = Math.floor(Date.now() / 1000)
            root.archGateRescan()
            root.archRefreshTick++
        } else if (subTab === "themes") {
            root.themeCheckTick++
        } else {
            if (root.shellUpdateChecking || root.shellProgressRunning) return
            root.shellUpdateChecking = true
            shellCheckProc.running = false
            shellCheckProc.running = true
        }
    }

    Component.onCompleted: {
        nowEpoch = Math.floor(Date.now() / 1000)
        root.archGateRescan()
        if ((root.archUpdates || []).length === 0) root.archRefreshTick++
    }

    Process {
        id: packageBackendProbe
        command: [updView.packageFrontendScript, "--probe", updView.packageApplyScript]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                var line = String(this.text || "").split("\n")[0].replace(/\r$/, "")
                var parts = line.split("\t")
                if (parts.length !== 4) return
                updView.packageUpdateBackend = parts[0]
                updView.packageUpdateMode = parts[1]
                updView.packageUpdateCommand = parts[2]
                updView.packageApplyProtocol = parts[3]
                updView.packageBackendProbeResolved = true
            }
        }
        onExited: (exitCode) => {
            if (exitCode !== 0 && !updView.packageBackendProbeResolved)
                updView.packageUpdateBackend = "probe-failed"
        }
    }

    Process { id: updateRunner; command: [] }
    Process {
        id: shellCheckProc
        command: ["systemctl", "--user", "start", "--wait", "qs-shell-update-check.service"]
        onExited: {
            updView.root.shellUpdateChecking = false
            updView.root.reloadShellUpdateState()
        }
    }
    Process { id: shellApplyProc; command: ["true"] }

    Timer {
        interval: 30000
        repeat: true
        running: updView.visible
        onTriggered: updView.nowEpoch = Math.floor(Date.now() / 1000)
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 10

        // ── Top Sub-Tab Switcher (Packages | Themes | Shell) + Refresh ──
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 32
            spacing: 8

            Rectangle {
                Layout.preferredWidth: Math.round(updSegRow.implicitWidth) + 10
                Layout.preferredHeight: 30
                radius: 15
                color: drawer.segmentTrackBg
                border.width: 1
                border.color: drawer.cardBorder

                Row {
                    id: updSegRow
                    anchors.centerIn: parent
                    spacing: 3

                    Repeater {
                        model: [
                            { id: "packages", label: "Packages", count: (root.archUpdates || []).length },
                            { id: "themes",   label: "Themes",   count: root.themeUpdOutdated + root.themeUpdLocalEdits },
                            { id: "shell",    label: "Shell",    count: root.shellUpdateBehind > 0 ? root.shellUpdateBehind : 0 }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool active: updView.subTab === modelData.id
                            height: 24
                            width: Math.round(utRow.implicitWidth) + 18
                            radius: 12
                            color: active
                                ? drawer.segmentThumbBg
                                : (utM.containsMouse ? Qt.rgba(drawer.ink.r, drawer.ink.g, drawer.ink.b, 0.08) : "transparent")
                            border.width: active ? 1 : 0
                            border.color: active ? Qt.rgba(1, 1, 1, drawer.pitchBlack ? 0.14 : 0.0) : "transparent"

                            Behavior on color { ColorAnimation { duration: 120 } }

                            Row {
                                id: utRow
                                anchors.centerIn: parent
                                spacing: 5

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    textFormat: Text.PlainText
                                    text: modelData.label
                                    color: active ? drawer.segmentThumbText : drawer.muted
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 11
                                    font.weight: active ? Font.DemiBold : Font.Medium
                                }

                                Rectangle {
                                    visible: modelData.count > 0
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.max(16, cntTxt.implicitWidth + 8)
                                    height: 15
                                    radius: 7.5
                                    color: active ? Qt.rgba(drawer.onAccent.r, drawer.onAccent.g, drawer.onAccent.b, 0.18) : drawer.accentTintBg

                                    Text {
                                        id: cntTxt
                                        anchors.centerIn: parent
                                        textFormat: Text.PlainText
                                        text: modelData.count > 99 ? "99+" : String(modelData.count)
                                        color: active ? drawer.segmentThumbText : drawer.accent
                                        font.family: root.mono
                                        font.pixelSize: 9
                                        font.weight: Font.Bold
                                    }
                                }
                            }

                            MouseArea {
                                id: utM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: root.activeUpdateTab = modelData.id
                            }
                        }
                    }
                }
            }

            Item { Layout.fillWidth: true; Layout.preferredHeight: 1 }

            // Summary Status Pill
            Rectangle {
                readonly property int totalUpdates: (root.archUpdates || []).length + updView.cleanThemeCount + (root.shellUpdateBehind > 0 ? 1 : 0)
                Layout.preferredWidth: Math.round(sumTxt.implicitWidth) + 18
                Layout.preferredHeight: 28
                radius: 14
                color: totalUpdates === 0
                    ? Qt.rgba(drawer.liveGreen.r, drawer.liveGreen.g, drawer.liveGreen.b, 0.15)
                    : (drawer.monoDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0.376, 0.647, 0.980, 0.16))
                border.width: 1
                border.color: totalUpdates === 0
                    ? Qt.rgba(drawer.liveGreen.r, drawer.liveGreen.g, drawer.liveGreen.b, 0.42)
                    : (drawer.monoDark ? Qt.rgba(1, 1, 1, 0.36) : Qt.rgba(0.376, 0.647, 0.980, 0.42))

                Text {
                    id: sumTxt
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: parent.totalUpdates === 0 ? "Up to date" : (parent.totalUpdates + " pending")
                    color: parent.totalUpdates === 0 ? drawer.liveGreen : drawer.tone("#60A5FA")
                    font.family: "Adwaita Sans"
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                }
            }

            // Refresh Current Tab Pill
            Rectangle {
                Layout.preferredWidth: Math.round(refLbl.implicitWidth) + 18
                Layout.preferredHeight: 28
                radius: 14
                color: refM.containsMouse ? drawer.pillHover : drawer.pillBg
                border.width: 1
                border.color: drawer.pillRim

                Text {
                    id: refLbl
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: "Refresh"
                    color: drawer.ink
                    font.family: "Adwaita Sans"
                    font.pixelSize: 11
                    font.weight: Font.Medium
                }
                MouseArea {
                    id: refM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: updView.refreshCurrentTab()
                }
            }
        }

        // ── TAB 1: PACKAGES ──
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10
            visible: updView.subTab === "packages"

            // Summary & Action Bento Strip
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: false
                Layout.preferredHeight: 56
                Layout.minimumHeight: 56
                Layout.maximumHeight: 56
                radius: 14
                color: drawer.cardBg
                border.width: 1
                border.color: drawer.cardBorder

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 12
                    spacing: 10

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1

                        Text {
                            textFormat: Text.PlainText
                            text: (root.archUpdates || []).length === 0
                                ? "System packages are up to date"
                                : (updView.repoUpdatePackages + " system · " + updView.aurUpdatePackages + " AUR updates")
                            color: drawer.ink
                            font.family: "Adwaita Sans"
                            font.pixelSize: 13
                            font.weight: Font.Bold
                        }

                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: {
                                if ((root.archUpdates || []).length === 0)
                                    return root.archGateBlacklist > 0 ? ("Protection gate active · " + root.archGateBlacklist + " tracked") : "No pending package upgrades"
                                var parts = []
                                if (root.archGateOk > 0) parts.push("✓ " + root.archGateOk + " OK")
                                if (root.archGateWarn > 0) parts.push("⚠ " + root.archGateWarn + " review")
                                if (root.archGateFail > 0) parts.push("✗ " + root.archGateFail + " blocked")
                                if (root.archGateDegraded) parts.push("protection limited")
                                return parts.length > 0 ? parts.join(" · ") : "Gate idle"
                            }
                            color: root.archGateFail > 0 ? "#F97316" : drawer.muted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 10
                            elide: Text.ElideRight
                        }
                    }

                    Rectangle {
                        visible: updView.aurReviewPackages > 0
                        Layout.preferredWidth: Math.round(revTxt.implicitWidth) + 16
                        Layout.preferredHeight: 28
                        radius: 14
                        color: revM.containsMouse ? drawer.pillHover : drawer.pillBg
                        border.width: 1
                        border.color: drawer.pillRim

                        Text {
                            id: revTxt
                            anchors.centerIn: parent
                            textFormat: Text.PlainText
                            text: "Review " + updView.aurReviewPackages + " AUR"
                            color: drawer.ink
                            font.family: "Adwaita Sans"
                            font.pixelSize: 10
                            font.weight: Font.Medium
                        }
                        MouseArea {
                            id: revM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                updateRunner.command = ["bash", "-c",
                                    "omarchy-launch-floating-terminal-with-presentation 'echo \"AUR review — no packages are installed by this view.\"; echo; AUR=$(command -v paru || command -v yay || echo yay); \"$AUR\" -Qum; echo; echo \"Review each PKGBUILD before building these manually.\"'"]
                                root.notchPinned = false
                                root.notchExpanded = false
                                updateRunner.running = false
                                updateRunner.running = true
                            }
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: Math.round(upBtnTxt.implicitWidth) + 20
                        Layout.preferredHeight: 30
                        radius: 15
                        opacity: updView.canUpdatePackages ? 1.0 : 0.45
                        color: updView.canUpdatePackages
                            ? (upBtnM.containsMouse ? Qt.lighter(drawer.accent, 1.12) : drawer.accent)
                            : drawer.pillBg
                        border.width: updView.canUpdatePackages ? 0 : 1
                        border.color: drawer.pillRim

                        Text {
                            id: upBtnTxt
                            anchors.centerIn: parent
                            textFormat: Text.PlainText
                            text: updView.packageUpdateButtonText
                            color: updView.canUpdatePackages ? drawer.onAccent : drawer.muted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 11
                            font.weight: Font.Bold
                        }

                        MouseArea {
                            id: upBtnM; anchors.fill: parent; hoverEnabled: true
                            enabled: updView.canUpdatePackages
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: {
                                var command = [updView.packageUpdateCommand]
                                if (updView.usesOmarchyUpdater) {
                                    if (updView.packageUpdateMode === "cli") command.push("update")
                                } else {
                                    command.push(
                                        "--run",
                                        root.archScanId,
                                        root.archScanHash,
                                        String(root.archScanSystemCount),
                                        String(root.archScanCheckedEpoch),
                                        String(updView.aurReviewPackages)
                                    )
                                }
                                updView.launchPackageUpdate(command)
                            }
                        }
                    }
                }
            }

            // Package List Bento Container
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 15
                color: drawer.cardBg
                border.width: 1
                border.color: drawer.cardBorder
                clip: true

                Flickable {
                    anchors.fill: parent
                    anchors.margins: 10
                    visible: (root.archUpdates || []).length > 0
                    contentWidth: width
                    contentHeight: pkgCol.implicitHeight
                    boundsBehavior: Flickable.StopAtBounds
                    clip: true

                    Column {
                        id: pkgCol
                        width: parent.width
                        spacing: 6

                        Repeater {
                            model: root.archUpdates || []
                            delegate: Rectangle {
                                id: pkgRow
                                required property var modelData
                                readonly property var gv: updView.gateMap[modelData.name]
                                readonly property bool vBlocked: gv !== undefined && gv.verdict === "FAIL"
                                readonly property bool vReview: gv !== undefined && gv.verdict === "WARN"
                                readonly property bool vOk: gv !== undefined && gv.verdict === "OK"

                                width: pkgCol.width
                                height: 38
                                radius: 10
                                color: drawer.subtleBg
                                border.width: 1
                                border.color: vBlocked ? Qt.rgba(0.976, 0.451, 0.086, 0.45) : drawer.cardBorder

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    spacing: 8

                                    Text {
                                        textFormat: Text.PlainText
                                        text: pkgRow.vBlocked ? "✗" : (pkgRow.vReview ? "⚠" : (pkgRow.vOk ? "✓" : "•"))
                                        color: pkgRow.vBlocked ? drawer.tone("#F97316", "mid") : (pkgRow.vReview ? drawer.tone("#F59E0B", "soft") : (pkgRow.vOk ? drawer.liveGreen : drawer.subMuted))
                                        font.family: root.mono
                                        font.pixelSize: 12
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        textFormat: Text.PlainText
                                        text: pkgRow.modelData.name
                                        color: drawer.ink
                                        font.family: "Adwaita Sans"
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                    }

                                    Rectangle {
                                        Layout.preferredWidth: Math.round(srcTag.implicitWidth) + 10
                                        Layout.preferredHeight: 18
                                        radius: 9
                                        color: pkgRow.modelData.source === "aur"
                                            ? (drawer.monoDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0.655, 0.545, 0.980, 0.16))
                                            : drawer.badgeBg
                                        Text {
                                            id: srcTag
                                            anchors.centerIn: parent
                                            textFormat: Text.PlainText
                                            text: pkgRow.modelData.source === "aur" ? "AUR" : "SYS"
                                            color: pkgRow.modelData.source === "aur" ? drawer.tone("#C4B5FD", "soft") : drawer.muted
                                            font.family: root.mono
                                            font.pixelSize: 9
                                            font.weight: Font.Bold
                                        }
                                    }

                                    Text {
                                        textFormat: Text.PlainText
                                        text: pkgRow.modelData.oldVer + " → " + pkgRow.modelData.newVer
                                        color: drawer.tone("#60A5FA")
                                        font.family: root.mono
                                        font.pixelSize: 10
                                        elide: Text.ElideRight
                                    }
                                }
                            }
                        }
                    }
                }

                Column {
                    anchors.centerIn: parent
                    spacing: 6
                    visible: (root.archUpdates || []).length === 0

                    IconText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "\uE86C"
                        font.pixelSize: 28
                        color: drawer.liveGreen
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        textFormat: Text.PlainText
                        text: "Everything is up to date"
                        color: drawer.ink
                        font.family: "Adwaita Sans"
                        font.pixelSize: 13
                        font.weight: Font.Bold
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        textFormat: Text.PlainText
                        text: "No system or AUR package updates pending"
                        color: drawer.muted
                        font.family: "Adwaita Sans"
                        font.pixelSize: 11
                    }
                }
            }
        }

        // ── TAB 2: THEMES ──
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10
            visible: updView.subTab === "themes"

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: false
                Layout.preferredHeight: 52
                Layout.minimumHeight: 52
                Layout.maximumHeight: 52
                radius: 14
                color: drawer.cardBg
                border.width: 1
                border.color: drawer.cardBorder

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 12
                    spacing: 10

                    Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: root.themeUpdChecked === ""
                            ? "Themes not checked yet"
                            : (root.themeUpdOutdated + (root.themeUpdOutdated === 1 ? " theme update available" : " theme updates available")
                                + (root.themeUpdLocalEdits > 0 ? " · " + root.themeUpdLocalEdits + " local edits" : ""))
                        color: drawer.ink
                        font.family: "Adwaita Sans"
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }

                    Rectangle {
                        readonly property bool canApply: updView.cleanThemeCount > 0 && !root.themeUpdChecking
                        Layout.preferredWidth: Math.round(thAllTxt.implicitWidth) + 20
                        Layout.preferredHeight: 28
                        radius: 14
                        opacity: canApply ? 1.0 : 0.45
                        color: canApply ? drawer.accent : drawer.pillBg
                        Text {
                            id: thAllTxt
                            anchors.centerIn: parent
                            textFormat: Text.PlainText
                            text: root.themeUpdChecking ? "Checking…" : (parent.canApply ? ("Update Clean (" + updView.cleanThemeCount + ")") : "Themes Current")
                            color: parent.canApply ? drawer.onAccent : drawer.muted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 11
                            font.weight: Font.Bold
                        }
                        MouseArea {
                            anchors.fill: parent
                            enabled: parent.canApply
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: updView.updateAllThemes()
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 15
                color: drawer.cardBg
                border.width: 1
                border.color: drawer.cardBorder
                clip: true

                Flickable {
                    anchors.fill: parent
                    anchors.margins: 10
                    visible: (root.themeUpdList || []).length > 0
                    contentWidth: width
                    contentHeight: thCol.implicitHeight
                    boundsBehavior: Flickable.StopAtBounds
                    clip: true

                    Column {
                        id: thCol
                        width: parent.width
                        spacing: 6

                        Repeater {
                            model: root.themeUpdList || []
                            delegate: Rectangle {
                                id: thRow
                                required property var modelData
                                readonly property bool canUpd: updView.isPinnedThemeUpdate(modelData)

                                width: thCol.width
                                height: 38
                                radius: 10
                                color: drawer.subtleBg
                                border.width: 1
                                border.color: drawer.cardBorder

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    spacing: 8

                                    Text {
                                        Layout.fillWidth: true
                                        textFormat: Text.PlainText
                                        text: thRow.modelData.name || "Theme"
                                        color: drawer.ink
                                        font.family: "Adwaita Sans"
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        textFormat: Text.PlainText
                                        text: thRow.modelData.behind > 0
                                            ? (thRow.modelData.behind + (thRow.modelData.behind === 1 ? " commit behind" : " commits behind"))
                                            : (thRow.modelData.state || "clean")
                                        color: thRow.modelData.behind > 0 ? drawer.tone("#60A5FA") : drawer.muted
                                        font.family: "Adwaita Sans"
                                        font.pixelSize: 10
                                    }

                                    Rectangle {
                                        visible: thRow.canUpd
                                        Layout.preferredWidth: Math.round(thUpdTxt.implicitWidth) + 14
                                        Layout.preferredHeight: 22
                                        radius: 11
                                        color: thUpdM.containsMouse ? drawer.pillHover : drawer.pillBg
                                        border.width: 1
                                        border.color: drawer.pillRim
                                        Text {
                                            id: thUpdTxt
                                            anchors.centerIn: parent
                                            textFormat: Text.PlainText
                                            text: "Update"
                                            color: drawer.tone("#60A5FA")
                                            font.family: "Adwaita Sans"
                                            font.pixelSize: 10
                                            font.weight: Font.DemiBold
                                        }
                                        MouseArea {
                                            id: thUpdM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: updView.updateOneTheme(thRow.modelData.name)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                Text {
                    anchors.centerIn: parent
                    visible: (root.themeUpdList || []).length === 0
                    textFormat: Text.PlainText
                    text: root.themeUpdChecked === "" ? "Click Refresh to scan installed themes" : "All themes up to date"
                    color: drawer.muted
                    font.family: "Adwaita Sans"
                    font.pixelSize: 12
                }
            }
        }

        // ── TAB 3: SHELL ──
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 15
            color: drawer.cardBg
            border.width: 1
            border.color: drawer.cardBorder
            visible: updView.subTab === "shell"

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    Rectangle {
                        Layout.preferredWidth: 42
                        Layout.preferredHeight: 42
                        radius: 11
                        color: root.shellUpdateBehind > 0
                            ? (drawer.monoDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0.376, 0.647, 0.980, 0.16))
                            : Qt.rgba(drawer.liveGreen.r, drawer.liveGreen.g, drawer.liveGreen.b, 0.16)
                        border.width: 1
                        border.color: root.shellUpdateBehind > 0
                            ? (drawer.monoDark ? Qt.rgba(1, 1, 1, 0.36) : Qt.rgba(0.376, 0.647, 0.980, 0.40))
                            : Qt.rgba(drawer.liveGreen.r, drawer.liveGreen.g, drawer.liveGreen.b, 0.40)

                        IconText {
                            anchors.centerIn: parent
                            text: IconMap.icon("package_2")
                            font.pixelSize: 20
                            color: root.shellUpdateBehind > 0 ? drawer.tone("#60A5FA") : drawer.liveGreen
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            textFormat: Text.PlainText
                            text: root.shellUpdateBehind > 0
                                ? ("Shell update available (" + root.shellUpdateBehind + " behind)")
                                : "Quickshell bar is up to date"
                            color: drawer.ink
                            font.family: "Adwaita Sans"
                            font.pixelSize: 15
                            font.weight: Font.Bold
                        }

                        Text {
                            textFormat: Text.PlainText
                            text: {
                                var base = root.shellUpdateBaseCommit ? String(root.shellUpdateBaseCommit).substring(0, 10) : "—"
                                var tgt = root.shellUpdateTargetCommit ? String(root.shellUpdateTargetCommit).substring(0, 10) : "—"
                                return "Current " + base + " · Upstream " + tgt
                            }
                            color: drawer.muted
                            font.family: root.mono
                            font.pixelSize: 11
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: Math.round(shBtnTxt.implicitWidth) + 22
                        Layout.preferredHeight: 32
                        radius: 16
                        opacity: updView.canApplyShell ? 1.0 : 0.45
                        color: updView.canApplyShell ? drawer.accent : drawer.pillBg
                        border.width: updView.canApplyShell ? 0 : 1
                        border.color: drawer.pillRim

                        Text {
                            id: shBtnTxt
                            anchors.centerIn: parent
                            textFormat: Text.PlainText
                            text: root.shellProgressRunning
                                ? "Updating…"
                                : (root.shellUpdateChecking ? "Checking…" : (updView.canApplyShell ? "Update Shell" : "Up to date"))
                            color: updView.canApplyShell ? drawer.onAccent : drawer.muted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 11
                            font.weight: Font.Bold
                        }
                        MouseArea {
                            anchors.fill: parent
                            enabled: updView.canApplyShell
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: updView.startShellApply()
                        }
                    }
                }

                Item { Layout.fillHeight: true; Layout.preferredWidth: 1 }

                Text {
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                    text: root.shellUpdateChecked
                        ? ("Last checked: " + Qt.formatDateTime(new Date(root.shellUpdateChecked), "yyyy-MM-dd HH:mm"))
                        : "Click Refresh in the top right to check for upstream shell updates."
                    color: drawer.subMuted
                    font.family: "Adwaita Sans"
                    font.pixelSize: 11
                }
            }
        }
    }
}
