// One notification card. Layout.js decides where it goes and the scene animates
// it there; the card owns only what happens inside its own edges.

import QtQuick
import QtQuick.Effects
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui

import "Security.js" as Security
import "Delivery.js" as Delivery
import "Store.js" as Store
import "Icons.js" as Icons

Item {
  id: card

  property var row: ({})
  property var place: ({ y: 0, scale: 1, opacity: 1, z: 1, front: true, hidden: false })
  property var scene: null                   // owns the clock; without it the card stands still
  property var riseAppearance: null          // live Rise Bar V3 appearance bridge
  property bool expanded: false
  property bool sole: false                  // the only card on screen
  property bool paused: false
  property bool hovered: false
  property bool selected: false              // the keyboard's card
  property double now: Date.now()
  property real baseWidth: Style.space(340)
  property real minWidth: Style.space(156)
  property real maxWidth: Style.space(520)
  property var actions: []                   // what the sender put on the wire

  // The pointer in the deck's coordinates: the deck owns hover, so cards and
  // their buttons work out what is under it themselves.
  property real hoverX: -1
  property real hoverY: -1
  readonly property real localHoverX: hoverX - x
  readonly property real localHoverY: hoverY - y

  function pointerOver(item) {
    if (!hovered) return false
    var origin = item.mapToItem(card, 0, 0)
    return localHoverX >= origin.x && localHoverX <= origin.x + item.width
        && localHoverY >= origin.y && localHoverY <= origin.y + item.height
  }

  // Nothing while it is fresh, then minutes, then the clock time, then
  // "yesterday", then the day.
  function ago() {
    var t = Number(row.ts || 0) * 1000
    if (!t) return ""
    var s = Math.max(0, (now - t) / 1000)
    if (s < 300) return ""
    if (s < 3600) return I18n.t("notifications.minutesAgo").arg(I18n.formatNumber(Math.round(s / 60)))
    var then = new Date(t)
    var locale = Qt.locale(I18n.formatLocale)
    var sameDay = new Date(now).toDateString() === then.toDateString()
    if (sameDay) return locale.toString(then, "HH:mm")
    var yest = new Date(now - 86400000).toDateString() === then.toDateString()
    if (yest) return I18n.t("notifications.yesterday")
    return locale.toString(then, "ddd")
  }

  // The card's only duration: crossfades inside its own edges.
  readonly property int fade: Style.duration(150)

  signal expired()
  signal activated()
  signal dismissed()
  signal codeCopied(string code)
  signal actionInvoked(string identifier)
  signal execInvoked(int index)
  signal linkOpened()

  readonly property bool critical: row.urgency === 2
  readonly property bool riseAvailable: riseAppearance !== null && riseAppearance.available
  readonly property bool risePitchBlack: riseAvailable && riseAppearance.pitchBlack
  readonly property bool riseDark: riseAvailable && (riseAppearance.pitchBlack || riseAppearance.darkMode)
  readonly property bool riseLiquidGlass: riseAvailable && riseAppearance.liquidGlass
  readonly property bool isDarkSurface: riseAvailable
      ? riseDark
      : ((Commons.Color.notifications.text.r * 0.299
        + Commons.Color.notifications.text.g * 0.587
        + Commons.Color.notifications.text.b * 0.114) > 0.5)

  readonly property color surfaceBg: {
    if (risePitchBlack) return Qt.rgba(0.039, 0.039, 0.051, 0.94)
    if (riseDark) return riseLiquidGlass ? Qt.rgba(0.055, 0.059, 0.075, 0.84) : Qt.rgba(0.067, 0.071, 0.086, 0.92)
    if (riseLiquidGlass) return Qt.rgba(1.0, 1.0, 1.0, 0.82)
    return Commons.Color.notifications.background
  }
  readonly property color inkColor: riseAvailable
      ? (riseDark ? "#FFFFFF" : "#111318")
      : Commons.Color.notifications.text
  readonly property color dimColor: Qt.rgba(inkColor.r, inkColor.g, inkColor.b, isDarkSurface ? 0.54 : 0.56)
  readonly property color bodyColor: Qt.rgba(inkColor.r, inkColor.g, inkColor.b, isDarkSurface ? 0.80 : 0.76)
  readonly property color riseAccent: riseAvailable ? riseAppearance.accent : Commons.Color.notifications.countdown
  readonly property color accentColor: critical ? Commons.Color.urgent
                                                : (row.urgency === 0 ? dimColor : riseAccent)
  readonly property color rimColor: critical
      ? Qt.rgba(Commons.Color.urgent.r, Commons.Color.urgent.g, Commons.Color.urgent.b, isDarkSurface ? 0.52 : 0.45)
      : Qt.rgba(inkColor.r, inkColor.g, inkColor.b, isDarkSurface ? 0.14 : 0.13)
  readonly property color hoverFillColor: Qt.rgba(accentColor.r, accentColor.g, accentColor.b, isDarkSurface ? 0.16 : 0.12)
  readonly property real cardRadius: Style.cornerRadius > 0
      ? Math.min(Style.space(16), Math.max(Style.cornerRadius, Style.space(14)))
      : 0

  readonly property string uiFont: "Adwaita Sans"
  readonly property string monoFont: "JetBrainsMono Nerd Font"
  readonly property bool hasBody: String(row.body || "").length > 0
  readonly property string ageText: ago()
  readonly property bool redacted: Store.redacted(row)
  // Omarchy's own toasts and bare notify-send calls name no source worth a
  // letter, and a summary that opens with its own glyph already has its mark.
  readonly property bool anonymous: row.app === "omarchy-action" || row.app === "notify-send"
  readonly property string sourceLabel: !anonymous ? Icons.displayNameFor(row.source || row.app || "") : ""
  readonly property bool showSourceHeader: sourceLabel.length > 0 && hasBody && !redacted
  readonly property bool glyphLed: Delivery.summaryStartsWithGlyph(row.summary)
  readonly property real contentPaddingX: Style.space(11)
  readonly property real contentPaddingY: hasBody ? Style.space(9) : Style.space(7)
  readonly property real totalDuration: Math.max(1, Number(row.duration || 0))
  readonly property bool hasCountdown: Number(row.duration || 0) > 0
  readonly property real countdownRatio: hasCountdown ? Math.max(0, Math.min(1, remaining / totalDuration)) : 0
  // A card behind the front of a collapsed deck is a shape: the cards are
  // translucent, so its text would read through the one in front. The text
  // fades as the deck moves (opening, closing, a card arriving over it or
  // leaving it the front) and jumps with it when a keypress skips the move.
  // It goes out in half the time it comes in, so a card arriving over this one
  // doesn't show both texts at once.
  property real contentOpacity: expanded || place.front ? 1 : 0
  Behavior on contentOpacity {
    id: contentFade
    enabled: !(card.scene && card.scene.jumping)
    NumberAnimation {
      duration: contentFade.targetValue > 0 ? card.fade : card.fade / 2
      easing.type: Easing.OutCubic
    }
  }

  // The body opens in an open deck, or on hover when nothing else is on
  // screen. Never in a collapsed stack: every card there is drawn at the front
  // one's height, so a tall one would hang out of it.
  readonly property bool bodyOpen: expanded || (hovered && sole)
  readonly property int bodyLines: bodyOpen ? 8 : 2

  // Every code the body carried; two or more have to say which they copy.
  readonly property var foundCodes: {
    var all = String(row.codes || row.code || "").split(" ")
    var out = []
    for (var i = 0; i < all.length; i++) if (all[i]) out.push(all[i])
    return out
  }

  // Buttons an Omarchy sender asked for (--action), as commands the shell runs.
  readonly property var execActions: Security.parseExecActions(row.execActions) || []

  // Every button, in Delivery.deeds' order, with the code labels translated.
  readonly property var allDeeds: {
    var out = Delivery.deeds(row, actions)
    for (var i = 0; i < out.length; i++)
      if (out[i].kind === "code")
        out[i].label = foundCodes.length > 1 ? I18n.t("notifications.copyThisCode").arg(out[i].value)
                                             : I18n.t("notifications.copyCode")
    return out
  }

  // Marks on the headline. Buttons say for themselves that a card can be
  // acted on; a verification code is marked even where they are hidden.
  readonly property var marks: {
    var out = []
    if (String(row.code || "")) out.push("\u{f0306}")
    return out
  }

  function doDeed(deed) {
    var kind = String(deed.kind || "")
    if (kind === "action") { actionInvoked(String(deed.value)); return }
    if (kind === "exec") { execInvoked(Number(deed.value)); return }
    codeCopied(String(deed.value))
    copiedCode = String(deed.value)
    tick.restart()
  }

  // The code last copied, ticked for a moment: copying is silent.
  property string copiedCode: ""
  Timer { id: tick; interval: 1400; onTriggered: card.copiedCode = "" }

  // Pausing holds the remaining time rather than restarting it.
  // An update (replaces_id) rewrites the row in place with a new arrival
  // time, and gets a fresh display period of its own duration. Its picture
  // may be new at the same path, so the image is read again too.
  property real remaining: Number(row.duration || 0)
  readonly property bool ticking: Number(row.duration || 0) > 0 && !paused
  readonly property string arrival: String(row.ts) + ":" + String(row.duration)
  property bool reloading: false
  onArrivalChanged: {
    remaining = Number(row.duration || 0)
    thumb.failed = 0
    reloading = true
    Qt.callLater(function() { card.reloading = false })
  }

  // Smooth countdown tick (50ms) driving both expiry and the bottom progress bar.
  Timer {
    interval: 50
    repeat: true
    running: card.ticking && card.remaining > 0
    onTriggered: {
      card.remaining = Math.max(0, card.remaining - interval)
      if (card.remaining <= 0) card.expired()
    }
  }

  // Single-line toasts without action buttons hug their text (within
  // [minWidth, maxWidth]); body and button cards keep the standard column.
  // At rest, single-line toasts omit the right-side stamp/close slot so left
  // and right padding stay even, expanding smoothly on hover for the close mark.
  readonly property bool dynamicWidth: !hasBody && allDeeds.length === 0
  readonly property bool rightSideReserved: !dynamicWidth || hovered || ageText.length > 0
  readonly property real naturalWidth: Math.ceil(
    plate.contentLeftInset + plate.contentRightInset
    + card.contentPaddingX * 2
    + (thumb.visible ? thumb.width + layout.spacing : 0)
    + titleProbe.implicitWidth + 1
    + (titleMarks.visible ? titleMarks.width + Style.space(7) : 0)
    + (rightSideReserved ? rightSide.width + Style.space(8) : 0)
  )
  readonly property real targetWidth: dynamicWidth
      ? Math.min(maxWidth, Math.max(minWidth, naturalWidth))
      : baseWidth
  property real drawnWidth: targetWidth

  width: drawnWidth > 0 ? drawnWidth : targetWidth
  height: body.height

  LayoutMirroring.enabled: Commons.I18n.rightToLeft
  LayoutMirroring.childrenInherit: true

  // ---------------------------------------------------- what the scene reads
  //
  // Summed explicitly rather than taken from the laid-out height minus the
  // action area: that area's height derives from the card's, so subtracting it
  // back out is a binding loop. hasBody, not bodyBox.visible: Item.visible
  // includes ancestors, and an inactive output must not shrink the measurement.
  readonly property real textBlock:
      (showSourceHeader ? sourceHeaderRow.height + column.spacing : 0)
      + headline.height + (hasBody ? column.spacing + bodyBox.height : 0)

  // The same block at its two-line height: the icon is centred on this so a
  // body opening on hover does not walk it down the card.
  readonly property real restingBlock:
      (showSourceHeader ? sourceHeaderRow.height + column.spacing : 0)
      + headline.height + (hasBody ? column.spacing + bodyBox.restHeight : 0)

  // A block shorter than the mark is centred against it, measured at rest.
  readonly property real textOffset: Math.max(0, (thumb.height - restingBlock) / 2)

  readonly property real fixedHeight: plate.borderTop + plate.borderBottom
      + contentPaddingY * 2 + Math.max(thumb.height, textOffset + textBlock)
      + (hasCountdown ? Style.space(3) : 0)

  // The height this card's *state* implies, a step function the deck lays out
  // from. Feeding a mid-animation height back into the layout stalls the stack.
  readonly property real targetHeight: fixedHeight + deedArea.wanted

  // The height the scene says it is right now, on the way there.
  property real drawnHeight: targetHeight


  y: scene ? scene.at(row.key, "y") : 0
  z: place.z
  scale: scene ? scene.at(row.key, "scale") : 1
  opacity: place.hidden ? 0 : (scene ? scene.at(row.key, "opacity") : 1)
  transformOrigin: Item.Bottom

  // `visible` is deliberately unbound: anything derived from layout output
  // (opacity, place.hidden) closes a binding loop through `heights`. A hidden
  // card is at opacity 0 and costs no drawing; `enabled` refuses the pointer.
  enabled: !place.hidden && !place.leaving

  // Rise-synced dark / glass hardware surface with urgency-aware crisp rim.
  Rectangle {
    id: plate
    readonly property real borderLeft: 1
    readonly property real borderRight: 1
    readonly property real borderTop: 1
    readonly property real borderBottom: 1
    readonly property real contentLeftInset: 1
    readonly property real contentRightInset: 1
    readonly property real contentTopInset: 1
    readonly property real contentBottomInset: 1

    width: body.width
    height: body.height
    radius: card.cardRadius
    color: card.surfaceBg
    border.width: 1
    border.color: card.rimColor

    // Subtle top edge highlight sheen for tactile depth
    Rectangle {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.leftMargin: card.cardRadius * 0.5
      anchors.rightMargin: card.cardRadius * 0.5
      anchors.topMargin: 1
      height: 1
      color: card.critical
          ? Qt.rgba(Commons.Color.urgent.r, Commons.Color.urgent.g, Commons.Color.urgent.b, 0.35)
          : Qt.rgba(1, 1, 1, card.isDarkSurface ? 0.10 : 0.45)
    }
  }

  // The keyboard's card is tinted with the active accent hover fill.
  Rectangle {
    anchors.fill: plate
    anchors.margins: 1
    radius: Math.max(0, card.cardRadius - 1)
    visible: card.selected
    color: card.hoverFillColor
  }

  Item {
    id: body
    width: parent.width
    height: card.drawnHeight
    clip: true

    Row {
      id: layout
      // Top-anchored: centred content would slide up as the card grows.
      // Always measure at targetWidth so cards collapsed behind a wider or
      // narrower front card keep a stable wrapped height across deck motion.
      anchors { left: parent.left; top: parent.top
                leftMargin: plate.contentLeftInset + card.contentPaddingX
                topMargin: plate.contentTopInset + card.contentPaddingY }
      width: Math.max(1, card.targetWidth
             - plate.contentLeftInset - plate.contentRightInset - card.contentPaddingX * 2)
      spacing: thumb.compact ? Style.space(8) : Style.space(10)

      // The sender's image, else the icon resolved for its source, else the
      // glyph an Omarchy sender asked for, else the first letter of the source.
      Item {
        id: thumb
        readonly property bool pictured: picture.status === Image.Ready && best !== ""
        readonly property bool glyphed: !pictured && String(card.row.glyph || "").length > 0
        readonly property bool lettered: !pictured && !glyphed && !card.anonymous && !card.glyphLed
        // A one-line toast keeps its glyph at text size beside the line.
        readonly property bool compact: glyphed && !card.hasBody
        readonly property real slot: Style.space(36)
        readonly property real wellRadius: card.cardRadius > 0 ? Math.min(card.cardRadius - 4, Style.space(10)) : 0
        width: pictured || lettered ? slot : glyphed ? (compact ? glyphText.implicitWidth : slot) : 0
        height: width > 0 ? (compact ? glyphText.implicitHeight : slot) : 0
        visible: width > 0
        y: Math.max(0, (card.restingBlock - height) / 2)
        opacity: card.contentOpacity

        function entryIcon(icon) {
          var value = String(icon || "")
          if (value.charAt(0) === "/") return Util.fileUrl(value)
          if (!value) return ""
          var library = card.scene && card.scene.shell ? card.scene.shell.appLibrary : null
          var indexed = library && library.iconIndex && Object.prototype.hasOwnProperty.call(library.iconIndex, value)
            ? library.iconIndex[value] : ""
          // User icon sets (Papercraft/Arcade) override Qt's cached themed lookup
          // and carry ?theme= so they redraw live on theme switches.
          if (indexed && library.userIconsPath && indexed.indexOf(library.userIconsPath) === 0)
            return library.iconSource(value)
          var themed = Quickshell.iconPath(value, true)
          if (themed) return themed
          // Qt can keep missing an installed icon; the app library's index
          // refreshes on app changes and keeps these icons available live.
          return indexed ? library.iconSource(value) : ""
        }

        // Only what the sender handed over and what is installed for its source:
        // Quickshell.iconPath answers "" for a missing icon when asked to check,
        // where a bare image://icon/ URL would draw a checkerboard.
        readonly property string sent: /^image:\/\/qsimage\/[0-9]+\/[0-9]+$/.test(String(card.row.image || ""))
                                       ? String(card.row.image) : Security.localImageUrl(card.row.image)

        // Best first: the sender's picture, then the icon theme, then a
        // desktop entry's icon (Icons.candidates has the names). A file that will not load gives way to the next.
        function firstOf(names, look) {
          for (var i = 0; i < names.length; i++) {
            var found = look(names[i])
            if (found) return found
          }
          return ""
        }
        readonly property var sources: {
          var appsRevision = DesktopEntries.applications.values.length
          var want = Icons.candidates(card.row)
          var found = [sent,
            firstOf(want.themed, function(name) { return thumb.entryIcon(name) }),
            firstOf(want.entries, function(name) {
              var entry = DesktopEntries.heuristicLookup(name)
              return entry ? thumb.entryIcon(entry.icon) : ""
            })]
          return found.filter(function(url, i) { return url && found.indexOf(url) === i })
        }
        readonly property string sourcesKey: sources.join("\n")
        property int failed: 0
        onSourcesKeyChanged: failed = 0
        readonly property string best: sources[failed] || ""
        readonly property bool photo: best !== "" && best === sent
        readonly property bool mono: !photo && Icons.isSymbolic(best)

        // Tinted urgency-aware icon well (omitted for full-bleed photos and compact 1-line glyphs)
        Rectangle {
          anchors.fill: parent
          visible: !thumb.compact && !thumb.photo
          radius: thumb.wellRadius
          color: card.critical
              ? Qt.rgba(Commons.Color.urgent.r, Commons.Color.urgent.g, Commons.Color.urgent.b, card.isDarkSurface ? 0.16 : 0.12)
              : Qt.rgba(card.inkColor.r, card.inkColor.g, card.inkColor.b, card.isDarkSurface ? 0.075 : 0.065)
          border.width: 1
          border.color: card.critical
              ? Qt.rgba(Commons.Color.urgent.r, Commons.Color.urgent.g, Commons.Color.urgent.b, card.isDarkSurface ? 0.34 : 0.28)
              : Qt.rgba(card.inkColor.r, card.inkColor.g, card.inkColor.b, card.isDarkSurface ? 0.11 : 0.10)
        }

        Rectangle {
          anchors.fill: parent
          visible: thumb.lettered
          radius: thumb.wellRadius
          color: "transparent"

          Text {
            textFormat: Text.PlainText
            anchors.centerIn: parent
            text: String(card.row.source || card.row.app || "?").substring(0, 1).toUpperCase()
            color: card.critical ? Commons.Color.urgent : card.accentColor
            font.family: card.uiFont
            font.pixelSize: Style.font.body
            font.weight: Font.Bold
          }
        }

        Text {
          id: glyphText
          textFormat: Text.PlainText
          anchors.centerIn: parent
          visible: thumb.glyphed
          text: String(card.row.glyph || "")
          color: card.critical ? Commons.Color.urgent : card.inkColor
          font.family: Delivery.omarchyGlyph(card.row.glyph) ? "omarchy" : Style.font.family
          font.pixelSize: (thumb.compact ? Style.font.icon : Style.space(20))
        }

        Image {
          id: picture
          anchors.fill: parent
          anchors.margins: thumb.photo ? 0 : Style.space(5)
          visible: thumb.pictured
          source: card.reloading ? "" : thumb.best
          onStatusChanged: if (status === Image.Error && thumb.failed < thumb.sources.length) thumb.failed += 1
          // A photo fills its square; an app icon keeps its own shape.
          fillMode: thumb.photo ? Image.PreserveAspectCrop : Image.PreserveAspectFit
          // Constant, so the slot resizing never reloads the image.
          sourceSize.width: thumb.slot * Screen.devicePixelRatio
          sourceSize.height: thumb.slot * Screen.devicePixelRatio
          asynchronous: true
          // A sender may write each picture to the same path (cover art, say).
          cache: !(thumb.photo && thumb.best.indexOf("file:") === 0)
          // A one-colour icon is brightened to a silhouette and tinted with the
          // theme's text colour, keeping its anti-aliased edge. A photo is
          // rounded like the card, only when the theme rounds at all.
          readonly property bool rounded: thumb.photo && thumb.wellRadius > 0
          opacity: thumb.mono ? 0.92 : 1
          layer.enabled: visible && (thumb.mono || rounded)
          layer.effect: MultiEffect {
            maskEnabled: picture.rounded
            maskSource: mask
            brightness: thumb.mono ? 1.0 : 0.0
            colorization: thumb.mono ? 1.0 : 0.0
            colorizationColor: card.critical ? Commons.Color.urgent : card.inkColor
          }
        }

        Rectangle {
          id: mask
          anchors.fill: parent
          visible: false
          layer.enabled: true
          radius: thumb.wellRadius
          color: "black"
        }
      }

      Column {
        id: column
        y: card.textOffset
        width: layout.width - (thumb.visible ? thumb.width + layout.spacing : 0)
        spacing: Style.space(2)

        // Compact uppercase monospace source micro-header (shown on body toasts with a named app)
        Item {
          id: sourceHeaderRow
          visible: card.showSourceHeader
          width: parent.width
          height: visible ? Style.space(13) : 0
          opacity: card.contentOpacity

          Row {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(5)

            Rectangle {
              visible: card.critical || card.row.urgency === 1
              width: Style.space(5)
              height: Style.space(5)
              radius: width / 2
              anchors.verticalCenter: parent.verticalCenter
              color: card.accentColor
            }

            Text {
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: card.sourceLabel.toUpperCase()
              color: card.dimColor
              font.family: card.monoFont
              font.pixelSize: Style.space(8.5)
              font.weight: Font.DemiBold
              font.letterSpacing: 0.8
              elide: Text.ElideRight
              maximumLineCount: 1
              width: Math.min(implicitWidth, sourceHeaderRow.width - Style.space(42))
            }
          }
        }

        // Title, marks, and when it arrived.
        Item {
          id: headline
          width: parent.width
          height: Math.max(title.implicitHeight, rightSide.height)
          opacity: card.contentOpacity

          Text {
            textFormat: Text.PlainText
            id: title
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(1, parent.width
                   - (card.rightSideReserved ? rightSide.width + Style.space(8) : 0)
                   - (titleMarks.visible ? titleMarks.width + Style.space(7) : 0))
            text: card.redacted ? I18n.t("notifications.redactedSummary") : String(card.row.summary || "")
            color: card.inkColor
            font.family: card.uiFont
            font.pixelSize: Style.space(13)
            font.weight: Font.DemiBold
            wrapMode: Text.Wrap
            maximumLineCount: card.bodyOpen ? 8 : 2
            elide: Text.ElideRight
          }

          // Unwrapped measure of the headline so a single-line card can size
          // itself to its words without feeding back into title.width. Text
          // (not TextMetrics) shapes fallback glyphs like Nerd Font arrows at
          // their real advance.
          Text {
            id: titleProbe
            visible: false
            textFormat: Text.PlainText
            text: title.text
            font: title.font
          }

          Row {
            id: titleMarks
            visible: card.marks.length > 0
            anchors.verticalCenter: title.verticalCenter
            // Placed by arithmetic, so it follows a right-to-left card itself.
            readonly property real titleInk: Math.min(title.implicitWidth, title.width)
            x: card.LayoutMirroring.enabled
               ? title.x + title.width - titleInk - Style.space(7) - width
               : title.x + titleInk + Style.space(7)
            spacing: Style.space(5)

            Repeater {
              model: card.marks
              Text {
                textFormat: Text.PlainText
                required property var modelData
                text: modelData
                color: card.accentColor
                opacity: 0.9
                font.family: Style.font.family
                font.pixelSize: Style.font.body
              }
            }
          }

          Row {
            id: rightSide
            anchors.right: parent.right
            anchors.verticalCenter: title.verticalCenter
            spacing: Style.space(5)

            // The time and the circular hover close button share one slot and
            // crossfade, so nothing in the headline moves.
            Item {
              width: Math.max(stamp.implicitWidth, shut.implicitWidth)
              height: Math.max(stamp.implicitHeight, shut.implicitHeight)
              anchors.verticalCenter: parent.verticalCenter

              Text {
                textFormat: Text.PlainText
                id: stamp
                anchors.centerIn: parent
                text: card.ageText
                color: card.dimColor
                opacity: card.hovered ? 0 : 1
                visible: opacity > 0.01
                font.family: card.monoFont
                font.pixelSize: Style.space(9)
                Behavior on opacity { NumberAnimation { duration: card.fade; easing.type: Easing.InOutQuad } }
              }

              Rectangle {
                id: shut
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                implicitWidth: Style.space(18)
                implicitHeight: Style.space(18)
                radius: implicitWidth / 2
                enabled: card.hovered
                opacity: card.hovered ? 1 : 0
                visible: opacity > 0.01
                readonly property bool hot: card.pointerOver(shut)
                color: hot
                    ? Qt.rgba(card.inkColor.r, card.inkColor.g, card.inkColor.b, card.isDarkSurface ? 0.16 : 0.12)
                    : Qt.rgba(card.inkColor.r, card.inkColor.g, card.inkColor.b, card.isDarkSurface ? 0.07 : 0.06)
                Behavior on opacity { NumberAnimation { duration: card.fade; easing.type: Easing.InOutQuad } }

                Text {
                  id: closeMark
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: "✕"
                  color: shut.hot ? card.inkColor : card.dimColor
                  font.pixelSize: Style.space(9)
                  font.weight: Font.Bold
                }

                MouseArea {
                  anchors.fill: parent
                  anchors.margins: -Style.space(3)
                  cursorShape: Qt.PointingHandCursor
                  onClicked: card.dismissed()
                }
              }
            }
          }
        }

        FontMetrics {
          id: metrics
          font.family: card.uiFont
          font.pixelSize: Style.space(12)
        }

        // StyledText, not RichText: it covers the tags Markup lets through,
        // keeps links clickable, and can still end a long body in an ellipsis.
        Text {
          id: bodyBox
          width: parent.width
          // The closed height, read only by the icon so it does not move.
          readonly property real restHeight: Math.ceil(Math.max(1, metrics.height) * Math.min(2, lineCount))
          visible: card.hasBody
          opacity: card.contentOpacity

          textFormat: Text.StyledText
          text: card.redacted ? I18n.t("notifications.redactedBody") : String(card.row.bodyRich || "")
          color: card.bodyColor
          linkColor: card.accentColor
          font.family: card.uiFont
          font.pixelSize: Style.space(12)
          wrapMode: Text.Wrap
          maximumLineCount: card.bodyLines
          elide: Text.ElideRight
          // Second gate: Markup already drops anchors it will not vouch for.
          onLinkActivated: function(url) { card.linkOpened(); Security.openExternalUrl(url) }
        }
      }
    }

    // Smooth expiry countdown progress bar along the bottom edge (pauses on hover)
    Rectangle {
      id: countdownTrack
      visible: card.hasCountdown && !deedArea.shown && card.contentOpacity > 0.05
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.bottom: parent.bottom
      anchors.leftMargin: card.contentPaddingX + 2
      anchors.rightMargin: card.contentPaddingX + 2
      anchors.bottomMargin: Style.space(4)
      height: 2
      radius: 1
      opacity: card.contentOpacity
      color: Qt.rgba(card.inkColor.r, card.inkColor.g, card.inkColor.b, card.isDarkSurface ? 0.08 : 0.09)

      Rectangle {
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: Math.max(0, parent.width * card.countdownRatio)
        radius: 1
        color: card.accentColor
        opacity: card.paused ? 0.42 : 0.85
        Behavior on opacity { NumberAnimation { duration: Style.duration(140) } }
      }
    }

    // The buttons, as a bar along the card's bottom edge: a hairline above,
    // equal segments split by hairlines, three to a line, and a short last line
    // stretched across. Drawn in the card because the surface is clipped. In
    // an open deck only the card under the pointer, or the keyboard, has them;
    // otherwise the front card of each deck does.
    Item {
      id: deedArea
      anchors { left: parent.left; right: parent.right; bottom: parent.bottom
                leftMargin: plate.borderLeft; rightMargin: plate.borderRight
                bottomMargin: plate.borderBottom }

      readonly property bool shown: card.allDeeds.length > 0 && (card.expanded ? card.hovered : card.place.front)
      readonly property int columns: Math.max(1, Math.min(3, card.allDeeds.length))
      readonly property int rows: Math.ceil(card.allDeeds.length / columns)
      readonly property real rule: 1
      readonly property color ruleColor: Qt.rgba(card.dimColor.r, card.dimColor.g, card.dimColor.b, 0.35)
      readonly property real segmentHeight: Style.spacing.controlHeight + Style.space(6)
      readonly property real barHeight: rows * (rule + segmentHeight)
      // What the state asks for; the drawn height is whatever slack the
      // scene has given the card so far.
      readonly property real wanted: shown ? barHeight : 0
      height: Math.max(0, card.drawnHeight - card.fixedHeight)
      visible: height > 0
      clip: true

      Item {
        id: deedRow
        anchors.bottom: parent.bottom
        width: parent.width
        height: deedArea.barHeight
        opacity: deedArea.shown ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: card.fade; easing.type: Easing.InOutQuad } }

        Repeater {
          model: card.allDeeds
          DeedButton {
            required property var modelData
            required property int index
            readonly property int line: Math.floor(index / deedArea.columns)
            readonly property int slot: index % deedArea.columns
            readonly property int perLine: line < deedArea.rows - 1 ? deedArea.columns
                                           : card.allDeeds.length - line * deedArea.columns
            // Where the segment starts in reading order; the first action
            // sits on the right in a right-to-left language.
            readonly property real start: Math.round(slot * deedRow.width / perLine)
            deed: modelData
            toast: card
            hint: card.selected && index < 9 ? String(index + 1) : ""
            rule: deedArea.rule
            ruleColor: deedArea.ruleColor
            leftRule: slot > 0
            width: Math.round((slot + 1) * deedRow.width / perLine) - start
            x: card.LayoutMirroring.enabled ? deedRow.width - start - width : start
            y: line * (deedArea.rule + deedArea.segmentHeight)
            height: deedArea.rule + deedArea.segmentHeight
          }
        }
      }
    }

    // Under the content (z: -1) so buttons get their clicks first; anything
    // that does not accept a click falls through to here.
    MouseArea {
      anchors.fill: parent
      z: -1
      // Not hoverEnabled: a card taking hover would starve the deck's region.
      hoverEnabled: false
      acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
      cursorShape: Qt.PointingHandCursor

      onClicked: function(mouse) {
        if (mouse.button === Qt.LeftButton) card.activated()
        else card.dismissed()
      }
    }
  }
}
