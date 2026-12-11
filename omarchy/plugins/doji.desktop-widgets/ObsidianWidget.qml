import QtQuick
import qs.Commons as Commons

WidgetCard {
  id: root

  property string obsidianStyle: "compact" // "minimal" | "compact" | "full"
  property string colorMode: "amber"       // "amber" | "theme"
  property bool useBrandColors: false
  readonly property color brandAccentColor: "#8A5CF5"
  showAmbientGlow: useBrandColors
  ambientGlowColor: brandAccentColor
  property color accentColor: Commons.Color.accent
  property color mutedColor: Qt.rgba(1.0, 1.0, 1.0, 0.70)
  property color subtleColor: Qt.rgba(1.0, 1.0, 1.0, 0.38)
  property color dividerColor: Qt.rgba(1.0, 1.0, 1.0, 0.16)
  property color pillBgColor: Qt.rgba(1.0, 1.0, 1.0, 0.14)
  property color pillBorderColor: Qt.rgba(1.0, 1.0, 1.0, 0.24)
  property color hoverBgColor: Qt.rgba(1.0, 1.0, 1.0, 0.20)

  // Vault & Note state from ObsidianData
  property var vaults: []
  property string activeVaultPath: ""
  property string activeVaultName: "Obsidian"
  property int vaultNoteCount: 0
  property var recentNotes: []

  property string activeNoteRelPath: "Inbox.md"
  property string activeNoteName: "Inbox"
  property string activeNoteTitle: "Inbox"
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
  // Daily pin state (see ObsidianData): stale = showing an earlier day's note
  property bool dailyMode: false
  property bool dailyStale: false
  property string dailySourceDate: ""
  property string captureTargetPath: "Inbox.md"

  property bool loading: false
  property bool saving: false
  property string errorText: ""
  property string statusToast: ""

  // Internal UI state
  property string minimalSubMode: "auto" // "auto" | "checklist" | "focus" | "memo"
  property int focusedTaskIndex: 0
  property string activeTab: "note"      // "note" | "recent"
  property bool editing: false
  property bool quickAddActive: false
  readonly property bool inputActive: quickAddInput.activeFocus || editorInput.activeFocus

  signal vaultCycleRequested()
  signal vaultSelected(string vaultPath)
  signal noteSelected(string relPath)
  signal taskToggled(int lineIndex)
  signal noteSaved(string newContent)
  signal quickCaptureSubmitted(string text, string mode)
  signal openInObsidianRequested(string relPath)
  signal refreshRequested()
  signal styleCycleRequested()
  signal startTodayRequested()

  baseWidth: obsidianStyle === "minimal" ? 180 : 344
  baseHeight: obsidianStyle === "full" ? 344 : 180
  baseRadius: 26

  readonly property var sfProFamilies: ["SF Pro Display", "SF Pro Text", "SF Pro", "San Francisco", "Adwaita Sans"]
  readonly property var sfRoundedFamilies: ["SF Pro Rounded", "SF Compact Rounded", "SF Rounded", "SF Pro Display", "SF Pro", "San Francisco", "Adwaita Sans"]
  readonly property var noteWriterFamilies: ["Adwaita Sans", "Noto Sans"]
  readonly property var noteTitleFamilies: ["iA Writer Duo S", "iA Writer Quattro S", "Noto Serif Display", "Adwaita Sans"]

  function resolveFontFamily(candidates, fallback) {
    var available = Qt.fontFamilies()
    for (var i = 0; i < candidates.length; i++) {
      if (available.indexOf(candidates[i]) !== -1) return candidates[i]
    }
    return fallback
  }

  readonly property string uiFont: resolveFontFamily(sfProFamilies, "Adwaita Sans")
  readonly property string roundedFont: resolveFontFamily(sfRoundedFamilies, "Adwaita Sans")
  readonly property string noteBodyFont: resolveFontFamily(noteWriterFamilies, "Adwaita Sans")
  readonly property string noteTitleFont: resolveFontFamily(noteTitleFamilies, "Adwaita Sans")
  readonly property string monoFont: "JetBrainsMono Nerd Font"

  readonly property bool isMinimal: obsidianStyle === "minimal"
  readonly property bool isCompact: obsidianStyle === "compact"
  readonly property bool isFull: obsidianStyle === "full"
  readonly property bool isDarkSurface: (inkColor.r * 0.299 + inkColor.g * 0.587 + inkColor.b * 0.114) > 0.5
  readonly property bool useAmberPalette: colorMode !== "theme"

  // Semantic Color Tokens (Obsidian Purple in Brand mode, Warm Amber, or Clean Editorial)
  readonly property color taskAccentColor: useBrandColors
    ? "#A882FF"
    : (useAmberPalette
      ? (isDarkSurface ? "#FF951A" : "#D97706")
      : "#FFFFFF")
  readonly property color taskMutedAccentColor: useBrandColors
    ? "#7C3AED"
    : (useAmberPalette
      ? (isDarkSurface ? "#A35D19" : "#92400E")
      : Qt.rgba(1.0, 1.0, 1.0, 0.72))
  readonly property color progressTrackColor: useBrandColors
    ? Qt.rgba(0.54, 0.36, 0.96, 0.24)
    : (useAmberPalette
      ? (isDarkSurface ? Qt.rgba(0.55, 0.29, 0.05, 0.42) : Qt.rgba(0.85, 0.47, 0.02, 0.20))
      : Qt.rgba(root.inkColor.r, root.inkColor.g, root.inkColor.b, 0.16))
  readonly property color circleRingColor: isDarkSurface
    ? Qt.rgba(1.0, 1.0, 1.0, 0.32)
    : Qt.rgba(0.0, 0.0, 0.0, 0.30)
  readonly property color tagPillBg: useBrandColors
    ? Qt.rgba(0.54, 0.36, 0.96, 0.18)
    : (useAmberPalette
      ? (isDarkSurface ? Qt.rgba(1.0, 0.58, 0.10, 0.16) : "#FEF3C7")
      : Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.16))
  readonly property color tagPillInk: useBrandColors
    ? "#C4B5FD"
    : (useAmberPalette
      ? (isDarkSurface ? "#FFB042" : "#B45309")
      : "#FFFFFF")

  // Task & Content State
  readonly property int totalTaskCount: activeNoteTasks ? activeNoteTasks.length : 0
  readonly property int doneTaskCount: activeNoteDoneTasks
  readonly property int openTaskCount: activeNoteOpenTasks
  readonly property bool hasTasks: totalTaskCount > 0
  readonly property real taskCompletionRatio: totalTaskCount > 0
    ? Math.max(0.0, Math.min(1.0, doneTaskCount / totalTaskCount))
    : 0.0

  // "Now" is always the first open task: file order is the priority order.
  readonly property var nowTask: {
    var list = root.activeNoteTasks || []
    for (var i = 0; i < list.length; i++) {
      if (!list[i].checked) return list[i]
    }
    return null
  }

  // Per-section progress, in note order: [{ name, done, total }]
  readonly property var sectionStats: {
    var list = root.activeNoteTasks || []
    var order = []
    var byName = {}
    for (var i = 0; i < list.length; i++) {
      var name = String(list[i].category || "")
      if (!(name in byName)) {
        byName[name] = { name: name, done: 0, total: 0 }
        order.push(byName[name])
      }
      byName[name].total++
      if (list[i].checked) byName[name].done++
    }
    return order
  }

  function isoToDate(iso) {
    var m = String(iso || "").match(/^(\d{4})-(\d{2})-(\d{2})$/)
    return m ? new Date(Number(m[1]), Number(m[2]) - 1, Number(m[3])) : null
  }

  // Header line for the Today card: "Today · Mon 30", "Friday's list", or the note title.
  readonly property string todayHeaderText: {
    if (root.dailyMode && root.dailyStale) {
      var src = root.isoToDate(root.dailySourceDate)
      return src ? Qt.formatDate(src, "dddd") + "'s list" : "Earlier list"
    }
    if (root.dailyMode) return "Today · " + Qt.formatDate(new Date(), "ddd d")
    return root.activeNoteTitle !== "" ? root.activeNoteTitle : "Tasks"
  }

  readonly property var currentFocusedTask: {
    var list = root.activeNoteTasks || []
    if (list.length === 0) return null
    var idx = Math.max(0, Math.min(list.length - 1, root.focusedTaskIndex))
    return list[idx]
  }

  readonly property string formattedDateDot: {
    if (root.activeNoteDateText !== "") return root.activeNoteDateText
    var d = new Date()
    var dd = d.getDate() < 10 ? "0" + d.getDate() : String(d.getDate())
    var mm = (d.getMonth() + 1) < 10 ? "0" + (d.getMonth() + 1) : String(d.getMonth() + 1)
    return dd + "." + mm + "." + d.getFullYear()
  }

  readonly property string formattedTimeShort: {
    if (root.activeNoteTimeText !== "") return root.activeNoteTimeText
    var d = new Date()
    var hh = d.getHours() < 10 ? "0" + d.getHours() : String(d.getHours())
    var mm = d.getMinutes() < 10 ? "0" + d.getMinutes() : String(d.getMinutes())
    return hh + ":" + mm
  }

  readonly property string editorialSummaryText: {
    if (root.activeNotePreview && root.activeNotePreview.trim().length > 0) {
      return root.activeNotePreview.trim()
    }
    if (root.activeNoteBodyLines && root.activeNoteBodyLines.length > 0) {
      return root.activeNoteBodyLines.slice(0, 2).join(" ")
    }
    return "No content in this note yet. Double-click to write or right-click to switch notes."
  }

  onActiveNoteTasksChanged: {
    var list = root.activeNoteTasks || []
    if (list.length === 0) {
      root.focusedTaskIndex = 0
      return
    }
    if (root.focusedTaskIndex >= list.length || root.focusedTaskIndex < 0) {
      var firstOpen = 0
      for (var i = 0; i < list.length; i++) {
        if (!list[i].checked) {
          firstOpen = i
          break
        }
      }
      root.focusedTaskIndex = firstOpen
    }
  }

  onActiveNoteRelPathChanged: {
    if (!editing) {
      editorInput.text = root.activeNoteContent
    }
    var list = root.activeNoteTasks || []
    var firstOpen = 0
    for (var i = 0; i < list.length; i++) {
      if (!list[i].checked) {
        firstOpen = i
        break
      }
    }
    root.focusedTaskIndex = firstOpen
  }

  onActiveNoteContentChanged: {
    if (!editing) {
      editorInput.text = root.activeNoteContent
    }
  }

  onInkColorChanged: gridDotsCanvas.requestPaint()
  onIsDarkSurfaceChanged: gridDotsCanvas.requestPaint()
  onObsidianStyleChanged: gridDotsCanvas.requestPaint()
  onSChanged: gridDotsCanvas.requestPaint()

  function stepFocusedTask(delta) {
    var list = root.activeNoteTasks || []
    if (list.length <= 1) return
    root.focusedTaskIndex = (root.focusedTaskIndex + delta + list.length) % list.length
  }

  function toggleFocusedTask() {
    var t = root.currentFocusedTask
    if (!t) return
    var wasChecked = !!t.checked
    root.taskToggled(Number(t.line))
    if (!wasChecked) {
      var list = root.activeNoteTasks || []
      for (var offset = 1; offset < list.length; offset++) {
        var candidateIdx = (root.focusedTaskIndex + offset) % list.length
        if (!list[candidateIdx].checked) {
          root.focusedTaskIndex = candidateIdx
          break
        }
      }
    }
  }

  function openQuickAdd() {
    root.quickAddActive = true
    Qt.callLater(function() {
      quickAddInput.forceActiveFocus()
    })
  }

  function submitQuickAdd() {
    var txt = quickAddInput.text.trim()
    quickAddInput.text = ""
    quickAddInput.focus = false
    root.quickAddActive = false
    if (txt !== "") {
      root.quickCaptureSubmitted(txt, "task")
    }
  }

  function startEditing() {
    root.activeTab = "note"
    editorInput.text = root.activeNoteContent
    root.editing = true
    Qt.callLater(function() {
      editorInput.forceActiveFocus()
    })
  }

  function cancelEditing() {
    root.editing = false
    editorInput.focus = false
    editorInput.text = root.activeNoteContent
  }

  function commitEditing() {
    var updated = editorInput.text
    root.editing = false
    editorInput.focus = false
    root.noteSaved(updated)
  }

  function clearAllFocus() {
    quickAddInput.focus = false
    root.quickAddActive = false
    if (root.editing) {
      cancelEditing()
    } else {
      editorInput.focus = false
    }
  }

  // =========================================================================
  // REUSABLE COMPONENT A: Editorial Memo Card (Reference 3 Right: "Jonny Medison 04:11")
  // Clean 2-3 sentence prose at the top, generous whitespace in the middle,
  // 2-line bold title on bottom-left + large timestamp on bottom-right,
  // and subtle caption + date row at the very bottom.
  // =========================================================================
  component EditorialMemoPane: Item {
    id: memoPane
    property bool isLargeCard: false

    // Top Summary Prose (2-4 clean lines, Reference 3 Right)
    Column {
      id: topSummaryCol
      anchors.top: parent.top
      anchors.topMargin: Math.round(2 * root.s)
      anchors.left: parent.left
      anchors.right: parent.right
      spacing: Math.round(10 * root.s)

      Text {
        width: parent.width
        textFormat: Text.PlainText
        text: root.editorialSummaryText
        color: Qt.rgba(root.inkColor.r, root.inkColor.g, root.inkColor.b, 0.82)
        font.family: root.noteBodyFont
        font.pixelSize: Math.max(11, Math.round((memoPane.isLargeCard ? 13.5 : 12) * root.s))
        font.weight: Font.Light
        font.styleName: "Light"
        lineHeight: 1.42
        wrapMode: Text.WordWrap
        maximumLineCount: memoPane.isLargeCard ? 6 : 3
        elide: Text.ElideRight
      }

      // Optional subtle tag pills if the note has #tags
      Flow {
        visible: root.activeNoteTags && root.activeNoteTags.length > 0
        width: parent.width
        spacing: Math.round(6 * root.s)

        Repeater {
          model: root.activeNoteTags ? root.activeNoteTags.slice(0, 4) : []
          delegate: Rectangle {
            required property string modelData
            height: Math.round(20 * root.s)
            width: memoTagTxt.implicitWidth + Math.round(12 * root.s)
            radius: Math.round(6 * root.s)
            color: root.tagPillBg

            Text {
              id: memoTagTxt
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: modelData
              color: root.tagPillInk
              font.family: root.noteBodyFont
              font.pixelSize: Math.max(9, Math.round(10.5 * root.s))
              font.weight: Font.DemiBold
            }
          }
        }
      }
    }

    // Bottom Anchored Title + Big Time + Subtitle + Date (Reference 3 Right)
    Item {
      id: bottomHeroBlock
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.bottom: parent.bottom
      height: titleHeroText.implicitHeight + bottomCaptionRow.height + Math.round(10 * root.s)

      // 2-Line Bold Note Title spanning full width ("Uni-Vanguard\nInsurance Agency Inc.")
      Text {
        id: titleHeroText
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: bottomCaptionRow.top
        anchors.bottomMargin: Math.round(8 * root.s)
        textFormat: Text.PlainText
        text: root.statusToast !== ""
          ? root.statusToast
          : (root.activeNoteTitle !== "" ? root.activeNoteTitle : "Daily Memo")
        color: root.inkColor
        font.family: root.uiFont
        font.pixelSize: Math.max(15, Math.round((memoPane.isLargeCard ? 22 : 17.5) * root.s))
        font.weight: Font.DemiBold
        font.letterSpacing: -0.3 * root.s
        lineHeight: 1.12
        wrapMode: Text.WordWrap
        maximumLineCount: 2
        elide: Text.ElideRight
      }

      // Bottom Caption Row ("ActiveVault · Note" on left, "21.02.2025" on right)
      Item {
        id: bottomCaptionRow
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: Math.round(15 * root.s)

        Text {
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          width: parent.width - dateCaptionText.implicitWidth - Math.round(12 * root.s)
          textFormat: Text.PlainText
          text: (root.activeVaultName || "Obsidian") + (root.vaultNoteCount > 0 ? (" · " + root.vaultNoteCount + " notes") : "")
          color: root.subtleColor
          font.family: root.noteBodyFont
          font.pixelSize: Math.max(9, Math.round((memoPane.isLargeCard ? 11 : 10) * root.s))
          font.weight: Font.Light
          font.styleName: "Light"
          elide: Text.ElideRight
        }

        Text {
          id: dateCaptionText
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: root.formattedDateDot
          color: root.subtleColor
          font.family: root.noteBodyFont
          font.pixelSize: Math.max(9, Math.round((memoPane.isLargeCard ? 11 : 10) * root.s))
          font.weight: Font.Light
          font.styleName: "Light"
          font.features: ({ "tnum": 1 })
        }
      }
    }

    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton
      cursorShape: Qt.PointingHandCursor
      onDoubleClicked: root.startEditing()
    }
  }

  // =========================================================================
  // REUSABLE COMPONENT B: Focus Task Stepper Pane (Reference 1 Left)
  // =========================================================================
  component FocusStepperPane: Item {
    id: focusPane
    property bool compactPadding: false
    property bool showModeSwitch: false
    signal modeSwitchClicked()

    // Top Header: Centered Warm Amber Title + "1 OF 5 TASKS DONE"
    Column {
      id: focusHeaderCol
      anchors.top: parent.top
      anchors.topMargin: Math.round((focusPane.compactPadding ? 2 : 4) * root.s)
      anchors.left: parent.left
      anchors.right: parent.right
      spacing: Math.round(4 * root.s)

      Text {
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        textFormat: Text.PlainText
        text: root.statusToast !== ""
          ? root.statusToast
          : (root.activeNoteTitle !== "" ? root.activeNoteTitle : "Production Sync")
        color: root.taskAccentColor
        font.family: root.uiFont
        font.pixelSize: Math.max(12, Math.round((focusPane.compactPadding ? 15 : 16) * root.s))
        font.weight: Font.DemiBold
        font.letterSpacing: -0.2 * root.s
        elide: Text.ElideRight

        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            if (focusPane.showModeSwitch) focusPane.modeSwitchClicked()
            else root.activeTab = (root.activeTab === "recent" ? "note" : "recent")
          }
        }
      }

      Row {
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: Math.round(3 * root.s)

        Text {
          textFormat: Text.PlainText
          text: root.totalTaskCount > 0
            ? (root.doneTaskCount + " OF " + root.totalTaskCount)
            : (root.vaultNoteCount > 0 ? String(root.vaultNoteCount) : "0 OF 0")
          color: root.taskAccentColor
          font.family: root.roundedFont
          font.pixelSize: Math.max(8, Math.round(9.5 * root.s))
          font.weight: Font.Bold
          font.letterSpacing: 0.5 * root.s
        }

        Text {
          textFormat: Text.PlainText
          text: root.totalTaskCount > 0 ? "TASKS DONE" : "NOTES"
          color: root.taskMutedAccentColor
          font.family: root.roundedFont
          font.pixelSize: Math.max(8, Math.round(9.5 * root.s))
          font.weight: Font.Bold
          font.letterSpacing: 0.5 * root.s
        }
      }
    }

    // Center Progress Bar with Indicator Dot + Time/Task Sub-labels
    Item {
      id: focusProgressSection
      anchors.top: focusHeaderCol.bottom
      anchors.topMargin: Math.round(12 * root.s)
      anchors.left: parent.left
      anchors.right: parent.right
      height: Math.round(38 * root.s)

      Text {
        id: focusedTaskLabel
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        horizontalAlignment: Text.AlignHCenter
        textFormat: Text.PlainText
        text: root.currentFocusedTask
          ? String(root.currentFocusedTask.text || "")
          : (root.editorialSummaryText)
        color: root.currentFocusedTask && root.currentFocusedTask.checked
          ? root.subtleColor
          : root.mutedColor
        font.family: root.noteBodyFont
        font.pixelSize: Math.max(8, Math.round(10 * root.s))
        font.weight: Font.Normal
        font.strikeout: !!(root.currentFocusedTask && root.currentFocusedTask.checked)
        wrapMode: Text.WordWrap
        maximumLineCount: 2
        elide: Text.ElideRight
      }

      Rectangle {
        id: progressTrack
        anchors.top: focusedTaskLabel.bottom
        anchors.topMargin: Math.round(6 * root.s)
        anchors.left: parent.left
        anchors.right: parent.right
        height: Math.round(8 * root.s)
        radius: Math.round(4 * root.s)
        color: root.progressTrackColor

        readonly property real fillRatio: {
          if (root.totalTaskCount <= 0) return 0.35
          if (root.doneTaskCount > 0) return Math.max(0.14, Math.min(0.90, root.taskCompletionRatio))
          return Math.max(0.14, Math.min(0.90, (root.focusedTaskIndex + 1) / root.totalTaskCount))
        }

        Rectangle {
          id: progressFill
          anchors.left: parent.left
          anchors.top: parent.top
          anchors.bottom: parent.bottom
          width: Math.max(parent.height, Math.round((parent.width - Math.round(12 * root.s)) * progressTrack.fillRatio))
          radius: parent.radius
          color: root.taskAccentColor

          Behavior on width {
            NumberAnimation { duration: Commons.Style.duration(180); easing.type: Easing.OutCubic }
          }
        }

        Rectangle {
          id: progressDot
          width: Math.round(8 * root.s)
          height: Math.round(8 * root.s)
          radius: Math.round(4 * root.s)
          anchors.verticalCenter: parent.verticalCenter
          x: Math.min(parent.width - width, progressFill.width + Math.round(3 * root.s))
          color: root.taskAccentColor

          Behavior on x {
            NumberAnimation { duration: Commons.Style.duration(180); easing.type: Easing.OutCubic }
          }
        }
      }

      Item {
        anchors.top: progressTrack.bottom
        anchors.topMargin: Math.round(5 * root.s)
        anchors.left: parent.left
        anchors.right: parent.right
        height: Math.round(12 * root.s)

        Text {
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: {
            var t = root.currentFocusedTask
            if (t && t.startTime && t.startTime !== "") return String(t.startTime)
            if (root.totalTaskCount > 0) return "#" + (root.focusedTaskIndex + 1)
            return root.formattedTimeShort
          }
          color: root.taskAccentColor
          font.family: root.roundedFont
          font.pixelSize: Math.max(8, Math.round(9.5 * root.s))
          font.weight: Font.DemiBold
          font.features: ({ "tnum": 1 })
        }

        Text {
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: {
            var t = root.currentFocusedTask
            if (t && t.endTime && t.endTime !== "") return String(t.endTime)
            return root.formattedTimeShort
          }
          color: root.taskAccentColor
          font.family: root.roundedFont
          font.pixelSize: Math.max(8, Math.round(9.5 * root.s))
          font.weight: Font.DemiBold
          font.features: ({ "tnum": 1 })
        }
      }
    }

    // Bottom Control Bar:  <   [ ✓ ]   >
    Item {
      id: stepperActionBar
      anchors.bottom: parent.bottom
      anchors.left: parent.left
      anchors.right: parent.right
      height: Math.round(32 * root.s)

      Rectangle {
        width: Math.round(28 * root.s)
        height: Math.round(28 * root.s)
        radius: Math.round(9 * root.s)
        anchors.left: parent.left
        anchors.leftMargin: Math.round(4 * root.s)
        anchors.verticalCenter: parent.verticalCenter
        color: prevTaskMouse.containsMouse ? root.hoverBgColor : "transparent"

        Canvas {
          id: prevChevronCanvas
          anchors.centerIn: parent
          width: Math.round(12 * root.s)
          height: Math.round(12 * root.s)
          onPaint: {
            var ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            var c = root.inkColor
            var alpha = root.totalTaskCount > 1 ? 0.85 : 0.25
            ctx.strokeStyle = "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + "," + alpha + ")"
            ctx.lineWidth = Math.max(1.5, 1.8 * root.s)
            ctx.lineCap = "round"
            ctx.lineJoin = "round"
            ctx.beginPath()
            ctx.moveTo(width * 0.68, height * 0.18)
            ctx.lineTo(width * 0.30, height * 0.50)
            ctx.lineTo(width * 0.68, height * 0.82)
            ctx.stroke()
          }
          Component.onCompleted: requestPaint()
          Connections {
            target: root
            function onTotalTaskCountChanged() { prevChevronCanvas.requestPaint() }
            function onInkColorChanged() { prevChevronCanvas.requestPaint() }
            function onSChanged() { prevChevronCanvas.requestPaint() }
          }
        }

        MouseArea {
          id: prevTaskMouse
          anchors.fill: parent
          hoverEnabled: true
          preventStealing: true
          cursorShape: root.totalTaskCount > 1 ? Qt.PointingHandCursor : Qt.ArrowCursor
          onClicked: root.stepFocusedTask(-1)
        }
      }

      Rectangle {
        id: checkActionButton
        width: Math.round(52 * root.s)
        height: Math.round(30 * root.s)
        radius: Math.round(11 * root.s)
        anchors.centerIn: parent
        scale: checkBtnMouse.pressed ? 0.95 : 1.0
        color: {
          var isDone = !!(root.currentFocusedTask && root.currentFocusedTask.checked)
          if (isDone) return root.taskAccentColor
          return root.isDarkSurface ? "#FFFFFF" : "#18181B"
        }

        Behavior on scale {
          NumberAnimation { duration: Commons.Style.duration(120); easing.type: Easing.OutCubic }
        }
        Behavior on color {
          ColorAnimation { duration: Commons.Style.duration(140) }
        }

        Canvas {
          id: bigCheckCanvas
          anchors.centerIn: parent
          width: Math.round(16 * root.s)
          height: Math.round(16 * root.s)
          onPaint: {
            var ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            var isDone = !!(root.currentFocusedTask && root.currentFocusedTask.checked)
            ctx.strokeStyle = isDone
              ? "#FFFFFF"
              : (root.isDarkSurface ? "#111113" : "#FFFFFF")
            ctx.lineWidth = Math.max(1.8, 2.2 * root.s)
            ctx.lineCap = "round"
            ctx.lineJoin = "round"
            ctx.beginPath()
            ctx.moveTo(width * 0.18, height * 0.54)
            ctx.lineTo(width * 0.42, height * 0.78)
            ctx.lineTo(width * 0.84, height * 0.22)
            ctx.stroke()
          }
          Component.onCompleted: requestPaint()
          Connections {
            target: root
            function onCurrentFocusedTaskChanged() { bigCheckCanvas.requestPaint() }
            function onIsDarkSurfaceChanged() { bigCheckCanvas.requestPaint() }
            function onSChanged() { bigCheckCanvas.requestPaint() }
          }
        }

        MouseArea {
          id: checkBtnMouse
          anchors.fill: parent
          hoverEnabled: true
          preventStealing: true
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            if (root.totalTaskCount > 0) {
              root.toggleFocusedTask()
            } else {
              root.openQuickAdd()
            }
          }
        }
      }

      Rectangle {
        width: Math.round(28 * root.s)
        height: Math.round(28 * root.s)
        radius: Math.round(9 * root.s)
        anchors.right: parent.right
        anchors.rightMargin: Math.round(4 * root.s)
        anchors.verticalCenter: parent.verticalCenter
        color: nextTaskMouse.containsMouse ? root.hoverBgColor : "transparent"

        Canvas {
          id: nextChevronCanvas
          anchors.centerIn: parent
          width: Math.round(12 * root.s)
          height: Math.round(12 * root.s)
          onPaint: {
            var ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            var c = root.inkColor
            var alpha = root.totalTaskCount > 1 ? 0.85 : 0.25
            ctx.strokeStyle = "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + "," + alpha + ")"
            ctx.lineWidth = Math.max(1.5, 1.8 * root.s)
            ctx.lineCap = "round"
            ctx.lineJoin = "round"
            ctx.beginPath()
            ctx.moveTo(width * 0.32, height * 0.18)
            ctx.lineTo(width * 0.70, height * 0.50)
            ctx.lineTo(width * 0.32, height * 0.82)
            ctx.stroke()
          }
          Component.onCompleted: requestPaint()
          Connections {
            target: root
            function onTotalTaskCountChanged() { nextChevronCanvas.requestPaint() }
            function onInkColorChanged() { nextChevronCanvas.requestPaint() }
            function onSChanged() { nextChevronCanvas.requestPaint() }
          }
        }

        MouseArea {
          id: nextTaskMouse
          anchors.fill: parent
          hoverEnabled: true
          preventStealing: true
          cursorShape: root.totalTaskCount > 1 ? Qt.PointingHandCursor : Qt.ArrowCursor
          onClicked: root.stepFocusedTask(1)
        }
      }
    }
  }

  // =========================================================================
  // REUSABLE COMPONENT B2: Today "Now" Pane (compact left half)
  // Glance-first: the one task to do now, then where each section stands.
  // On a stale daily note, the section bars give way to a single "Start today".
  // =========================================================================
  component TodayNowPane: Item {
    id: nowPane

    readonly property int maxSections: 3
    readonly property bool allDone: root.hasTasks && root.nowTask === null
    readonly property color barTrack: root.progressTrackColor

    // Header: "Today · Mon 30" / "Friday's list" / note title (wraps, never cut mid-word)
    Text {
      id: nowHeader
      anchors.top: parent.top
      anchors.topMargin: Math.round(2 * root.s)
      anchors.left: parent.left
      anchors.right: parent.right
      textFormat: Text.PlainText
      text: root.statusToast !== "" ? root.statusToast : root.todayHeaderText
      color: root.dailyStale ? root.inkColor : root.taskAccentColor
      font.family: root.uiFont
      font.pixelSize: Math.max(12, Math.round(14.5 * root.s))
      font.weight: Font.DemiBold
      font.letterSpacing: -0.2 * root.s
      wrapMode: Text.WordWrap
      maximumLineCount: 2
      elide: Text.ElideRight
    }

    // NOW block
    Item {
      id: nowBlock
      anchors.top: nowHeader.bottom
      anchors.topMargin: Math.round(10 * root.s)
      anchors.left: parent.left
      anchors.right: parent.right
      height: nowColumn.implicitHeight

      Column {
        id: nowColumn
        anchors.left: parent.left
        anchors.right: nowCheck.left
        anchors.rightMargin: Math.round(8 * root.s)
        spacing: Math.round(3 * root.s)

        Text {
          textFormat: Text.PlainText
          text: nowPane.allDone ? "DONE" : "NOW"
          color: root.taskAccentColor
          font.family: root.roundedFont
          font.pixelSize: Math.max(8, Math.round(9 * root.s))
          font.weight: Font.Bold
          font.letterSpacing: 0.8 * root.s
        }

        Text {
          width: parent.width
          textFormat: Text.PlainText
          text: nowPane.allDone
            ? "Day cleared"
            : String(root.nowTask ? root.nowTask.text : "")
          color: root.inkColor
          font.family: root.uiFont
          font.pixelSize: Math.max(12, Math.round(15 * root.s))
          font.weight: Font.DemiBold
          font.letterSpacing: -0.2 * root.s
          lineHeight: 1.08
          wrapMode: Text.WordWrap
          maximumLineCount: 3
          elide: Text.ElideRight
        }

        Text {
          width: parent.width
          visible: text !== ""
          textFormat: Text.PlainText
          text: nowPane.allDone
            ? (root.totalTaskCount + " of " + root.totalTaskCount + " done")
            : String(root.nowTask && root.nowTask.category ? root.nowTask.category : "")
          color: root.mutedColor
          font.family: root.uiFont
          font.pixelSize: Math.max(9, Math.round(10 * root.s))
          font.weight: Font.Medium
          elide: Text.ElideRight
        }
      }

      // Single ✓ for the Now task (ticking advances Now to the next open task)
      Rectangle {
        id: nowCheck
        visible: !nowPane.allDone
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: Math.round(14 * root.s)
        width: Math.round(22 * root.s)
        height: width
        radius: width / 2
        color: nowCheckMouse.containsMouse
          ? Qt.rgba(root.taskAccentColor.r, root.taskAccentColor.g, root.taskAccentColor.b, 0.22)
          : "transparent"
        border.width: Math.max(1.4, 1.6 * root.s)
        border.color: nowCheckMouse.containsMouse ? root.taskAccentColor : root.circleRingColor
        scale: nowCheckMouse.pressed ? 0.92 : 1.0

        Accessible.role: Accessible.Button
        Accessible.name: "Mark done: " + String(root.nowTask ? root.nowTask.text : "")

        Behavior on color { ColorAnimation { duration: Commons.Style.duration(140) } }
        Behavior on scale { NumberAnimation { duration: Commons.Style.duration(120); easing.type: Easing.OutCubic } }

        Text {
          anchors.centerIn: parent
          visible: nowCheckMouse.containsMouse
          textFormat: Text.PlainText
          text: "✓"
          color: root.taskAccentColor
          font.family: root.uiFont
          font.pixelSize: Math.max(9, Math.round(11 * root.s))
          font.weight: Font.Bold
        }

        MouseArea {
          id: nowCheckMouse
          anchors.fill: parent
          hoverEnabled: true
          preventStealing: true
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            if (root.nowTask) root.taskToggled(Number(root.nowTask.line))
          }
        }
      }
    }

    // Section overview (fresh day) — one thin bar per section, max 3 + "+N more"
    Column {
      id: sectionBars
      visible: !root.dailyStale
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.bottom: parent.bottom
      spacing: Math.round(6 * root.s)

      Repeater {
        model: root.sectionStats.slice(0, nowPane.maxSections)

        delegate: Column {
          required property var modelData
          width: sectionBars.width
          spacing: Math.round(3 * root.s)

          Accessible.role: Accessible.ProgressBar
          Accessible.name: (modelData.name || "Tasks") + ": " + modelData.done + " of " + modelData.total + " done"

          Item {
            width: parent.width
            height: Math.round(12 * root.s)

            Text {
              anchors.left: parent.left
              anchors.right: sectionCount.left
              anchors.rightMargin: Math.round(6 * root.s)
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: modelData.name !== "" ? modelData.name : "Tasks"
              color: modelData.done === modelData.total ? root.subtleColor : root.mutedColor
              font.family: root.uiFont
              font.pixelSize: Math.max(8, Math.round(9.5 * root.s))
              font.weight: Font.Medium
              elide: Text.ElideRight
            }

            Text {
              id: sectionCount
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: modelData.done + "/" + modelData.total
              color: root.mutedColor
              font.family: root.roundedFont
              font.pixelSize: Math.max(8, Math.round(9.5 * root.s))
              font.weight: Font.DemiBold
              font.features: ({ "tnum": 1 })
            }
          }

          Rectangle {
            width: parent.width
            height: Math.max(2, Math.round(3 * root.s))
            radius: height / 2
            color: nowPane.barTrack

            Rectangle {
              anchors.left: parent.left
              anchors.top: parent.top
              anchors.bottom: parent.bottom
              width: parent.width * (modelData.total > 0 ? modelData.done / modelData.total : 0)
              radius: parent.radius
              color: root.taskAccentColor
              Behavior on width { NumberAnimation { duration: Commons.Style.duration(180); easing.type: Easing.OutCubic } }
            }
          }
        }
      }

      Text {
        visible: root.sectionStats.length > nowPane.maxSections
        textFormat: Text.PlainText
        text: "+" + (root.sectionStats.length - nowPane.maxSections) + " more"
        color: root.subtleColor
        font.family: root.uiFont
        font.pixelSize: Math.max(8, Math.round(9 * root.s))
        font.weight: Font.Medium
      }
    }

    // Stale day — one action: carry unfinished tasks into today's note
    Column {
      visible: root.dailyStale
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.bottom: parent.bottom
      spacing: Math.round(6 * root.s)

      Text {
        width: parent.width
        textFormat: Text.PlainText
        text: root.openTaskCount + (root.openTaskCount === 1 ? " task left" : " tasks left") + " · not started today"
        color: root.mutedColor
        font.family: root.uiFont
        font.pixelSize: Math.max(8, Math.round(9.5 * root.s))
        font.weight: Font.Medium
        wrapMode: Text.WordWrap
      }

      Rectangle {
        width: parent.width
        height: Math.round(28 * root.s)
        radius: Math.round(9 * root.s)
        color: root.isDarkSurface ? "#FFFFFF" : "#18181B"
        opacity: root.saving ? 0.6 : 1.0
        scale: startTodayMouse.pressed ? 0.97 : 1.0

        Accessible.role: Accessible.Button
        Accessible.name: "Start today with " + root.openTaskCount + " unfinished tasks"

        Behavior on scale { NumberAnimation { duration: Commons.Style.duration(120); easing.type: Easing.OutCubic } }

        Text {
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: root.saving ? "Starting…" : "Start today"
          color: root.isDarkSurface ? "#111113" : "#FFFFFF"
          font.family: root.uiFont
          font.pixelSize: Math.max(10, Math.round(11.5 * root.s))
          font.weight: Font.DemiBold
        }

        MouseArea {
          id: startTodayMouse
          anchors.fill: parent
          enabled: !root.saving
          preventStealing: true
          cursorShape: Qt.PointingHandCursor
          onClicked: root.startTodayRequested()
        }
      }
    }
  }

  // =========================================================================
  // REUSABLE COMPONENT C: Tasks Today Checklist Pane (Reference 1 Right)
  // Large circular checkboxes, warm amber header + large count badge on top-right,
  // and clean "1 OF 8 IS DONE" footer at the bottom (no clunky input box).
  // =========================================================================
  component TasksTodayChecklistPane: Item {
    id: checklistPane
    property bool isLargeCard: false
    property bool showSwitchToFocus: false
    signal focusSwitchClicked()

    // Top Row: "Tasks today" (or note title) + Large Bold Count Badge ("8")
    Item {
      id: checklistHeader
      anchors.top: parent.top
      anchors.left: parent.left
      anchors.right: parent.right
      height: Math.round((checklistPane.isLargeCard ? 28 : 24) * root.s)

      Text {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width - countHeroBadge.implicitWidth - addTaskBtn.width - Math.round(18 * root.s)
        textFormat: Text.PlainText
        text: root.statusToast !== ""
          ? root.statusToast
          : (root.isCompact ? "Tasks" : (root.activeNoteTitle || "Tasks today"))
        color: root.taskAccentColor
        font.family: root.uiFont
        font.pixelSize: Math.max(13, Math.round((checklistPane.isLargeCard ? 19 : 14.5) * root.s))
        font.weight: Font.DemiBold
        font.letterSpacing: -0.2 * root.s
        elide: Text.ElideRight

        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            if (checklistPane.showSwitchToFocus) checklistPane.focusSwitchClicked()
            else root.activeTab = (root.activeTab === "note" ? "recent" : "note")
          }
        }
      }

      Rectangle {
        id: addTaskBtn
        anchors.right: countHeroBadge.left
        anchors.rightMargin: Math.round(8 * root.s)
        anchors.verticalCenter: parent.verticalCenter
        width: Math.round((checklistPane.isLargeCard ? 22 : 19) * root.s)
        height: width
        radius: width / 2
        color: addTaskMouse.containsMouse
          ? Qt.rgba(root.taskAccentColor.r, root.taskAccentColor.g, root.taskAccentColor.b, 0.22)
          : Qt.rgba(root.inkColor.r, root.inkColor.g, root.inkColor.b, 0.08)

        Text {
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: "+"
          color: addTaskMouse.containsMouse ? root.taskAccentColor : root.inkColor
          font.family: root.uiFont
          font.pixelSize: Math.max(12, Math.round((checklistPane.isLargeCard ? 15 : 13) * root.s))
          font.weight: Font.Medium
        }

        MouseArea {
          id: addTaskMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            Quickshell.execDetached(["bash", "-c", "cd /home/doji/Documents/Vault/to-do && exec xdg-terminal-exec agy"])
          }
        }
      }

      Text {
        id: countHeroBadge
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        // Compact shows the one count for the card ("0/6"); other styles keep the total.
        text: root.isCompact ? (root.doneTaskCount + "/" + root.totalTaskCount) : String(root.totalTaskCount)
        color: root.inkColor
        font.family: root.roundedFont
        font.pixelSize: Math.max(13, Math.round((checklistPane.isLargeCard ? 22 : (root.isCompact ? 14.5 : 17.5)) * root.s))
        font.weight: Font.Bold
        font.features: ({ "tnum": 1 })

        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            if (checklistPane.showSwitchToFocus) checklistPane.focusSwitchClicked()
            else root.activeTab = (root.activeTab === "note" ? "recent" : "note")
          }
        }
      }
    }

    // Center Circular Checkbox List
    ListView {
      id: circularTaskList
      anchors.top: checklistHeader.bottom
      anchors.topMargin: Math.round((checklistPane.isLargeCard ? 14 : 9) * root.s)
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.bottom: checklistFooter.top
      anchors.bottomMargin: Math.round(8 * root.s)
      spacing: Math.round((checklistPane.isLargeCard ? 11 : 7) * root.s)
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      model: root.activeNoteTasks || []

      section.property: "category"
      section.criteria: ViewSection.FullString
      section.delegate: Item {
        required property string section
        width: circularTaskList.width
        height: section !== "" ? Math.max(Math.round(22 * root.s), sectionLabel.implicitHeight + Math.round(8 * root.s)) : 0
        visible: section !== ""

        Text {
          id: sectionLabel
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.bottom: parent.bottom
          anchors.bottomMargin: Math.round(2 * root.s)
          textFormat: Text.PlainText
          wrapMode: Text.WordWrap
          maximumLineCount: 2
          text: section.toUpperCase()
          color: root.taskAccentColor
          font.family: root.uiFont
          font.pixelSize: Math.max(9, Math.round(10 * root.s))
          font.weight: Font.DemiBold
          font.letterSpacing: 0.6 * root.s
          elide: Text.ElideRight
          opacity: 0.85
        }
      }

      delegate: Item {
        id: taskRowItem
        required property var modelData
        required property int index
        width: circularTaskList.width
        height: Math.max(
          Math.round((checklistPane.isLargeCard ? 28 : 24) * root.s),
          taskLabelText.implicitHeight + Math.round(6 * root.s)
        )

        Row {
          anchors.fill: parent
          spacing: Math.round((checklistPane.isLargeCard ? 12 : 9) * root.s)

          // Large Circular Checkbox (Reference 1 Right)
          Rectangle {
            width: Math.round((checklistPane.isLargeCard ? 22 : 19) * root.s)
            height: Math.round((checklistPane.isLargeCard ? 22 : 19) * root.s)
            radius: width / 2
            anchors.top: parent.top
            anchors.topMargin: Math.round(2 * root.s)
            color: taskRowItem.modelData.checked
              ? root.taskAccentColor
              : (circleTaskMouse.containsMouse ? Qt.rgba(root.inkColor.r, root.inkColor.g, root.inkColor.b, 0.08) : "transparent")
            border.width: Math.max(1.4, 1.6 * root.s)
            border.color: taskRowItem.modelData.checked
              ? root.taskAccentColor
              : (circleTaskMouse.containsMouse ? root.taskAccentColor : root.circleRingColor)

            Behavior on color { ColorAnimation { duration: Commons.Style.duration(140) } }

            Text {
              visible: !!taskRowItem.modelData.checked
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: "✓"
              color: "#111113"
              font.family: root.uiFont
              font.pixelSize: Math.max(9, Math.round((checklistPane.isLargeCard ? 12 : 10.5) * root.s))
              font.weight: Font.Bold
            }
          }

          Text {
            id: taskLabelText
            width: parent.width - Math.round((checklistPane.isLargeCard ? 36 : 28) * root.s)
            anchors.top: parent.top
            anchors.topMargin: Math.round(2 * root.s)
            textFormat: Text.PlainText
            text: String(taskRowItem.modelData.text || "")
            color: taskRowItem.modelData.checked ? root.subtleColor : root.inkColor
            font.family: root.noteBodyFont
            font.pixelSize: Math.max(11, Math.round((checklistPane.isLargeCard ? 14 : 12) * root.s))
            font.weight: Font.Light
            font.styleName: "Light"
            font.strikeout: !!taskRowItem.modelData.checked
            wrapMode: Text.WordWrap
          }
        }

        MouseArea {
          id: circleTaskMouse
          anchors.fill: parent
          hoverEnabled: true
          preventStealing: true
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            root.focusedTaskIndex = taskRowItem.index
            root.taskToggled(Number(taskRowItem.modelData.line))
          }
        }
      }
    }

    // Bottom Footer: "1 OF 8 IS DONE" (Reference 1 Right)
    // Hidden in compact: the header count and the Now pane already say this.
    Item {
      id: checklistFooter
      visible: !root.isCompact
      anchors.bottom: parent.bottom
      anchors.left: parent.left
      anchors.right: parent.right
      height: root.isCompact ? 0 : Math.round(18 * root.s)

      Row {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: Math.round(4 * root.s)

        Text {
          textFormat: Text.PlainText
          text: root.doneTaskCount + " OF " + root.totalTaskCount
          color: root.taskAccentColor
          font.family: root.roundedFont
          font.pixelSize: Math.max(9, Math.round((checklistPane.isLargeCard ? 11.5 : 10) * root.s))
          font.weight: Font.Bold
          font.letterSpacing: 0.6 * root.s
        }

        Text {
          textFormat: Text.PlainText
          text: "IS DONE"
          color: root.taskMutedAccentColor
          font.family: root.roundedFont
          font.pixelSize: Math.max(9, Math.round((checklistPane.isLargeCard ? 11.5 : 10) * root.s))
          font.weight: Font.Bold
          font.letterSpacing: 0.6 * root.s
        }
      }

      // Optional date / tag indicator on bottom right in large mode
      Text {
        visible: checklistPane.isLargeCard
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: root.formattedDateDot
        color: root.subtleColor
        font.family: root.roundedFont
        font.pixelSize: Math.max(9, Math.round(11 * root.s))
        font.weight: Font.Medium
        font.features: ({ "tnum": 1 })
      }
    }
  }

  // =========================================================================
  // SUBTLE GRID DOTS BACKGROUND TEXTURE
  // =========================================================================
  Canvas {
    id: gridDotsCanvas
    anchors.fill: parent
    anchors.margins: Math.round(14 * root.s)
    onWidthChanged: if (visible) requestPaint()
    onHeightChanged: if (visible) requestPaint()
    onPaint: {
      var ctx = getContext("2d")
      ctx.clearRect(0, 0, width, height)
      var step = Math.max(12, Math.round(15 * root.s))
      var dotR = Math.max(0.75, 0.95 * root.s)
      var c = root.inkColor
      var alpha = root.isDarkSurface ? 0.085 : 0.13
      ctx.fillStyle = "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + "," + alpha + ")"
      var cols = Math.floor(width / step)
      var rows = Math.floor(height / step)
      var offsetX = Math.round((width - cols * step) * 0.5)
      var offsetY = Math.round((height - rows * step) * 0.5)
      for (var r = 0; r <= rows; r++) {
        var py = offsetY + r * step
        for (var col = 0; col <= cols; col++) {
          var px = offsetX + col * step
          ctx.beginPath()
          ctx.arc(px, py, dotR, 0, Math.PI * 2)
          ctx.fill()
        }
      }
    }
    Component.onCompleted: requestPaint()
  }

  // =========================================================================
  // MAIN CONTENT LAYER (Clean Borderless Card with Generous Padding)
  // =========================================================================
  Item {
    id: cardBody
    anchors.fill: parent
    anchors.margins: Math.round((root.isFull ? 22 : (root.isMinimal ? 16 : 16)) * root.s)

    // ── A. Recent Notes Switcher Overlay (when toggled via hover •••) ──
    Item {
      visible: root.activeTab === "recent" && !root.editing
      anchors.fill: parent

      Item {
        id: recentHeaderRow
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: Math.round(24 * root.s)

        Text {
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: (root.activeVaultName || "Obsidian")
          color: root.taskAccentColor
          font.family: root.uiFont
          font.pixelSize: Math.max(12, Math.round(14.5 * root.s))
          font.weight: Font.DemiBold
          elide: Text.ElideRight

          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.vaultCycleRequested()
          }
        }

        Text {
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: "Done"
          color: root.inkColor
          font.family: root.uiFont
          font.pixelSize: Math.max(10, Math.round(12 * root.s))
          font.weight: Font.DemiBold

          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.activeTab = "note"
          }
        }
      }

      ListView {
        id: recentNotesList
        anchors.top: recentHeaderRow.bottom
        anchors.topMargin: Math.round(8 * root.s)
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        spacing: Math.round(5 * root.s)
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: root.recentNotes || []

        delegate: Rectangle {
          id: recentDelegateItem
          required property var modelData
          width: recentNotesList.width
          height: Math.round(30 * root.s)
          radius: Math.round(8 * root.s)
          color: recentItemMouse.containsMouse
            ? root.hoverBgColor
            : (recentDelegateItem.modelData.relPath === root.activeNoteRelPath
                ? Qt.rgba(root.taskAccentColor.r, root.taskAccentColor.g, root.taskAccentColor.b, 0.16)
                : "transparent")

          Row {
            anchors.fill: parent
            anchors.leftMargin: Math.round(8 * root.s)
            anchors.rightMargin: Math.round(8 * root.s)
            spacing: Math.round(6 * root.s)

            Text {
              width: parent.width - recentAgeTxt.implicitWidth - Math.round(10 * root.s)
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: String(recentDelegateItem.modelData.title || recentDelegateItem.modelData.name || "Untitled")
              color: recentDelegateItem.modelData.relPath === root.activeNoteRelPath ? root.taskAccentColor : root.inkColor
              font.family: root.uiFont
              font.pixelSize: Math.max(10, Math.round(12 * root.s))
              font.weight: recentDelegateItem.modelData.relPath === root.activeNoteRelPath ? Font.DemiBold : Font.Normal
              elide: Text.ElideRight
            }

            Text {
              id: recentAgeTxt
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: String(recentDelegateItem.modelData.ageText || "")
              color: root.subtleColor
              font.family: root.roundedFont
              font.pixelSize: Math.max(8, Math.round(10 * root.s))
            }
          }

          MouseArea {
            id: recentItemMouse
            anchors.fill: parent
            hoverEnabled: true
            preventStealing: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              root.noteSelected(String(recentDelegateItem.modelData.relPath || ""))
              root.activeTab = "note"
            }
          }
        }
      }
    }

    // ── B. Inline Editor Overlay (when double-clicked) ──
    Item {
      visible: root.editing
      anchors.fill: parent

      Item {
        id: editorHeader
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: Math.round(22 * root.s)

        Text {
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: root.activeNoteName || "Edit Note"
          color: root.mutedColor
          font.family: root.uiFont
          font.pixelSize: Math.max(10, Math.round(11.5 * root.s))
          font.weight: Font.DemiBold
        }

        Row {
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          spacing: Math.round(10 * root.s)

          Text {
            textFormat: Text.PlainText
            text: "Cancel"
            color: root.subtleColor
            font.family: root.uiFont
            font.pixelSize: Math.max(10, Math.round(11.5 * root.s))
            font.weight: Font.Medium
            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: root.cancelEditing()
            }
          }

          Text {
            textFormat: Text.PlainText
            text: "Save"
            color: root.taskAccentColor
            font.family: root.uiFont
            font.pixelSize: Math.max(10, Math.round(11.5 * root.s))
            font.weight: Font.Bold
            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: root.commitEditing()
            }
          }
        }
      }

      Flickable {
        id: editorFlick
        anchors.top: editorHeader.bottom
        anchors.topMargin: Math.round(8 * root.s)
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        contentWidth: width
        contentHeight: Math.max(height, editorInput.implicitHeight)
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        TextEdit {
          id: editorInput
          width: editorFlick.width
          color: root.inkColor
          selectionColor: root.taskAccentColor
          selectedTextColor: "#111113"
          font.family: root.monoFont
          font.pixelSize: Math.max(10, Math.round(11.5 * root.s))
          wrapMode: TextEdit.Wrap
          selectByMouse: true

          Keys.onPressed: function(event) {
            if (event.key === Qt.Key_Escape) {
              root.cancelEditing()
              event.accepted = true
            } else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_S) {
              root.commitEditing()
              event.accepted = true
            }
          }
        }
      }
    }

    // ── C. Active Note View (Minimal, Compact, Full) ──
    Item {
      visible: root.activeTab === "note" && !root.editing
      anchors.fill: parent

      // 1. MINIMAL (180×180):
      // Shows Checklist or Focus Stepper when note has tasks; Editorial Memo when note is prose
      Loader {
        active: root.visible && root.activeTab === "note" && !root.editing && root.isMinimal
        anchors.fill: parent
        sourceComponent: Item {
          TasksTodayChecklistPane {
            visible: root.hasTasks && root.minimalSubMode !== "focus"
            anchors.fill: parent
            isLargeCard: false
            showSwitchToFocus: true
            onFocusSwitchClicked: root.minimalSubMode = "focus"
          }

          FocusStepperPane {
            visible: root.hasTasks && root.minimalSubMode === "focus"
            anchors.fill: parent
            compactPadding: false
            showModeSwitch: true
            onModeSwitchClicked: root.minimalSubMode = "checklist"
          }

          EditorialMemoPane {
            visible: !root.hasTasks
            anchors.fill: parent
            isLargeCard: false
          }
        }
      }

      // 2. COMPACT (344×180):
      // When note has tasks: split card (Left: Today "Now" + section overview | Right: checklist)
      // When note has prose only: Full-width Editorial Memo Card
      Loader {
        active: root.visible && root.activeTab === "note" && !root.editing && root.isCompact
        anchors.fill: parent
        sourceComponent: Item {
          Row {
            visible: root.hasTasks
            anchors.fill: parent
            spacing: Math.round(14 * root.s)

            TodayNowPane {
              width: Math.round(Math.min(164 * root.sFit, parent.width * 0.43))
              height: parent.height
            }

            Rectangle {
              width: 1
              height: parent.height - Math.round(8 * root.s)
              anchors.verticalCenter: parent.verticalCenter
              color: root.dividerColor
            }

            TasksTodayChecklistPane {
              width: Math.max(80, parent.width - Math.round(Math.min(164 * root.sFit, parent.width * 0.43)) - Math.round(28 * root.s) - 1)
              height: parent.height
              isLargeCard: false
              showSwitchToFocus: false
            }
          }

          EditorialMemoPane {
            visible: !root.hasTasks
            anchors.fill: parent
            isLargeCard: false
          }
        }
      }

      // 3. FULL (344×344):
      // Clean borderless card with generous whitespace:
      // - If note has tasks: Spacious Tasks Today Checklist Card
      // - If note is prose (like Uni-Vanguard Insurance): Editorial Memo Card (Reference 3 Right)
      Loader {
        active: root.visible && root.activeTab === "note" && !root.editing && root.isFull
        anchors.fill: parent
        sourceComponent: Item {
          TasksTodayChecklistPane {
            visible: root.hasTasks
            anchors.fill: parent
            isLargeCard: true
            showSwitchToFocus: false
          }

          EditorialMemoPane {
            visible: !root.hasTasks
            anchors.fill: parent
            isLargeCard: true
          }
        }
      }
    }

    // ── D. Subtle On-Demand Quick-Add Pill (only shown when '+' is clicked) ──
    Rectangle {
      visible: root.quickAddActive
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.bottom: parent.bottom
      height: Math.round(30 * root.s)
      radius: Math.round(10 * root.s)
      color: root.isDarkSurface ? "#18181B" : "#FFFFFF"
      border.width: 1.5
      border.color: root.taskAccentColor

      TextInput {
        id: quickAddInput
        anchors.fill: parent
        anchors.leftMargin: Math.round(10 * root.s)
        anchors.rightMargin: Math.round(10 * root.s)
        verticalAlignment: TextInput.AlignVCenter
        color: root.inkColor
        selectionColor: root.taskAccentColor
        selectedTextColor: "#111113"
        font.family: root.uiFont
        font.pixelSize: Math.max(10, Math.round(11.5 * root.s))
        clip: true
        selectByMouse: true
        onAccepted: root.submitQuickAdd()
        Keys.onEscapePressed: {
          quickAddInput.text = ""
          quickAddInput.focus = false
          root.quickAddActive = false
        }
      }
    }
  }

  // ── Subtle Hover Action Pills (invisible at rest so the card stays 100% clean) ──
  Row {
    anchors.top: parent.top
    anchors.right: parent.right
    anchors.topMargin: Math.round(10 * root.s)
    anchors.rightMargin: Math.round(12 * root.s)
    spacing: Math.round(5 * root.s)
    opacity: (root.hovered || hoverMenuMouse.containsMouse || hoverAddMouse.containsMouse || hoverOpenMouse.containsMouse)
      && !root.dragging && !root.resizing && !root.editing ? 1.0 : 0.0
    visible: opacity > 0.01

    Behavior on opacity { NumberAnimation { duration: 140 } }

    // "+" Quick add task
    Rectangle {
      width: Math.round(22 * root.s)
      height: Math.round(20 * root.s)
      radius: Math.round(10 * root.s)
      color: hoverAddMouse.containsMouse ? root.hoverBgColor : root.pillBgColor
      border.width: 1
      border.color: root.pillBorderColor

      Text {
        anchors.centerIn: parent
        textFormat: Text.PlainText
        text: "+"
        color: root.inkColor
        font.family: root.uiFont
        font.pixelSize: Math.max(10, Math.round(11.5 * root.s))
        font.weight: Font.Bold
      }

      MouseArea {
        id: hoverAddMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.openQuickAdd()
      }
    }

    // "•••" Switch Recent Note
    Rectangle {
      width: Math.round(24 * root.s)
      height: Math.round(20 * root.s)
      radius: Math.round(10 * root.s)
      color: hoverMenuMouse.containsMouse ? root.hoverBgColor : root.pillBgColor
      border.width: 1
      border.color: root.pillBorderColor

      Text {
        anchors.centerIn: parent
        textFormat: Text.PlainText
        text: "•••"
        color: root.inkColor
        font.family: root.uiFont
        font.pixelSize: Math.max(7, Math.round(8.5 * root.s))
        font.weight: Font.Bold
      }

      MouseArea {
        id: hoverMenuMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.activeTab = (root.activeTab === "note" ? "recent" : "note")
      }
    }

    // "↗" Open in Obsidian
    Rectangle {
      width: Math.round(22 * root.s)
      height: Math.round(20 * root.s)
      radius: Math.round(10 * root.s)
      color: hoverOpenMouse.containsMouse ? root.hoverBgColor : root.pillBgColor
      border.width: 1
      border.color: root.pillBorderColor

      Text {
        anchors.centerIn: parent
        textFormat: Text.PlainText
        text: "↗"
        color: root.inkColor
        font.family: root.uiFont
        font.pixelSize: Math.max(9, Math.round(10 * root.s))
        font.weight: Font.Bold
      }

      MouseArea {
        id: hoverOpenMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.openInObsidianRequested(root.activeNoteRelPath)
      }
    }
  }
}
