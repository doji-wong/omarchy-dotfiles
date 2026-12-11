import QtQuick
import QtQuick.Effects

WidgetCard {
  id: root

  property string musicStyle: "artwork" // "artwork" (180x180) | "wide" (344x180)
  property string linkedApp: "auto"     // "auto" | "spotify" | "youtube-music"
  property bool useBrandColors: false
  readonly property color brandAccentColor: effectiveBrand === "spotify"
    ? "#1DB954"
    : (effectiveBrand === "youtube-music" ? "#FF0033" : "#FA243C")
  showAmbientGlow: useBrandColors
  ambientGlowColor: brandAccentColor
  property string trackTitle: ""
  property string trackArtist: ""
  property string trackAlbum: ""
  property string trackArtUrl: ""
  property string playerName: ""
  property bool isPlaying: false
  property bool hasPlayer: false
  property bool canPlayPause: false
  property bool canGoNext: false
  property bool canGoPrevious: false
  property bool canSeek: false
  property bool canRaise: false
  property bool hasMultiplePlayers: false
  property real positionSec: 0
  property real durationSec: 0
  property bool liked: false

  property color accentColor: "#FFFFFF"
  property color mutedColor: Qt.rgba(1.0, 1.0, 1.0, 0.65)
  property color pillBgColor: Qt.rgba(1.0, 1.0, 1.0, 0.14)
  property color pillBorderColor: Qt.rgba(1.0, 1.0, 1.0, 0.22)

  signal playPauseRequested()
  signal nextRequested()
  signal previousRequested()
  signal seekRequested(real targetSeconds)
  signal raiseOrCycleRequested()
  signal likeToggled()
  signal styleCycleRequested()

  baseWidth: musicStyle === "wide" ? 344 : 180
  baseHeight: 180
  baseRadius: 24

  readonly property string uiFont: "Adwaita Sans"
  readonly property bool hasArtwork: trackArtUrl.length > 0
    && (musicStyle === "wide" ? wideArtImage.status === Image.Ready : compactArtImage.status === Image.Ready)

  readonly property string effectiveBrand: {
    var pn = String(playerName || "").toLowerCase()
    if (pn.indexOf("spotify") !== -1) return "spotify"
    if (pn.indexOf("youtube") !== -1 || pn.indexOf("ytm") !== -1) return "youtube-music"
    if (linkedApp === "spotify") return "spotify"
    if (linkedApp === "youtube-music") return "youtube-music"
    if (pn.indexOf("chromium") !== -1 || pn.indexOf("chrome") !== -1 || pn.indexOf("brave") !== -1) return "youtube-music"
    return "generic"
  }

  readonly property string linkedSourceLabel: linkedApp === "spotify"
    ? "Spotify"
    : (linkedApp === "youtube-music" ? "YouTube Music" : "")

  readonly property string displayTitle: trackTitle.length > 0
    ? trackTitle
    : (hasPlayer && playerName.length > 0
      ? playerName
      : (linkedSourceLabel.length > 0 ? linkedSourceLabel : "Nothing Playing"))

  readonly property string displaySubtitle: trackArtist.length > 0
    ? trackArtist
    : (trackAlbum.length > 0
      ? trackAlbum
      : (hasPlayer
        ? "Active Player"
        : (linkedSourceLabel.length > 0 ? "Click Play to open" : "No active player")))

  readonly property bool canTriggerPlay: root.canPlayPause || (!root.hasPlayer && root.linkedApp !== "auto")
  readonly property bool canTriggerOpen: root.canRaise || root.hasMultiplePlayers || root.linkedApp !== "auto"

  property bool scrubbing: false
  property real scrubRatio: 0

  readonly property real liveRatio: durationSec > 0
    ? Math.max(0, Math.min(1, positionSec / durationSec))
    : 0
  readonly property real displayRatio: scrubbing ? scrubRatio : liveRatio
  readonly property real displayPositionSec: scrubbing ? (scrubRatio * durationSec) : positionSec

  function formatTime(sec) {
    if (typeof sec !== "number" || !isFinite(sec) || sec < 0) return "0:00"
    var total = Math.floor(sec)
    var h = Math.floor(total / 3600)
    var m = Math.floor((total % 3600) / 60)
    var s2 = total % 60
    var ss = s2 < 10 ? "0" + s2 : String(s2)
    if (h > 0) {
      var mm = m < 10 ? "0" + m : String(m)
      return h + ":" + mm + ":" + ss
    }
    return m + ":" + ss
  }

  onIsPlayingChanged: repaintCanvases()
  onCanGoNextChanged: repaintCanvases()
  onCanGoPreviousChanged: repaintCanvases()
  onCanPlayPauseChanged: repaintCanvases()
  onMusicStyleChanged: repaintCanvases()
  onEffectiveBrandChanged: repaintCanvases()
  onInkColorChanged: repaintCanvases()
  onMutedColorChanged: repaintCanvases()
  onSChanged: repaintCanvases()

  function repaintCanvases() {
    brandCanvas.requestPaint()
    prevCanvas.requestPaint()
    playCanvas.requestPaint()
    nextCanvas.requestPaint()
    artFallbackCanvas.requestPaint()
    wideBrandCanvas.requestPaint()
    widePrevCanvas.requestPaint()
    widePlayCanvas.requestPaint()
    wideNextCanvas.requestPaint()
    wideArtFallbackCanvas.requestPaint()
  }

  function drawBrandIcon(ctx, w, h, brand) {
    ctx.clearRect(0, 0, w, h)
    var cx = w * 0.5
    var cy = h * 0.5
    var r = Math.min(w, h) * 0.46

    if (brand === "spotify") {
      ctx.fillStyle = "#1DB954"
      ctx.beginPath()
      ctx.arc(cx, cy, r, 0, Math.PI * 2)
      ctx.fill()

      ctx.strokeStyle = "#0B0D0F"
      ctx.lineCap = "round"

      // Top wave
      ctx.lineWidth = Math.max(1.4, w * 0.095)
      ctx.beginPath()
      ctx.arc(cx - r * 0.06, cy + r * 0.52, r * 0.78, -Math.PI * 0.72, -Math.PI * 0.25)
      ctx.stroke()

      // Middle wave
      ctx.lineWidth = Math.max(1.2, w * 0.08)
      ctx.beginPath()
      ctx.arc(cx - r * 0.05, cy + r * 0.54, r * 0.56, -Math.PI * 0.70, -Math.PI * 0.27)
      ctx.stroke()

      // Bottom wave
      ctx.lineWidth = Math.max(1.0, w * 0.065)
      ctx.beginPath()
      ctx.arc(cx - r * 0.04, cy + r * 0.56, r * 0.35, -Math.PI * 0.68, -Math.PI * 0.29)
      ctx.stroke()
    } else if (brand === "youtube-music") {
      ctx.fillStyle = "#FF0033"
      ctx.beginPath()
      ctx.arc(cx, cy, r, 0, Math.PI * 2)
      ctx.fill()

      ctx.strokeStyle = "#FFFFFF"
      ctx.lineWidth = Math.max(1.1, w * 0.065)
      ctx.beginPath()
      ctx.arc(cx, cy, r * 0.56, 0, Math.PI * 2)
      ctx.stroke()

      ctx.fillStyle = "#FFFFFF"
      ctx.beginPath()
      ctx.moveTo(cx - r * 0.16, cy - r * 0.24)
      ctx.lineTo(cx + r * 0.26, cy)
      ctx.lineTo(cx - r * 0.16, cy + r * 0.24)
      ctx.closePath()
      ctx.fill()
    } else {
      ctx.fillStyle = "rgba(" + Math.round(root.inkColor.r * 255) + "," + Math.round(root.inkColor.g * 255) + "," + Math.round(root.inkColor.b * 255) + ",0.14)"
      ctx.beginPath()
      ctx.arc(cx, cy, r, 0, Math.PI * 2)
      ctx.fill()
      drawMusicNoteIcon(ctx, w * 0.72, h * 0.72, root.inkColor.toString(), w * 0.14, h * 0.14)
    }
  }

  function drawRewindIcon(ctx, w, h, colorStr) {
    ctx.clearRect(0, 0, w, h)
    ctx.fillStyle = colorStr
    var topY = h * 0.22
    var botY = h * 0.78
    var midY = h * 0.50
    // Left chevron
    ctx.beginPath()
    ctx.moveTo(w * 0.10, midY)
    ctx.lineTo(w * 0.50, topY)
    ctx.lineTo(w * 0.50, botY)
    ctx.closePath()
    ctx.fill()
    // Right chevron
    ctx.beginPath()
    ctx.moveTo(w * 0.48, midY)
    ctx.lineTo(w * 0.88, topY)
    ctx.lineTo(w * 0.88, botY)
    ctx.closePath()
    ctx.fill()
  }

  function drawForwardIcon(ctx, w, h, colorStr) {
    ctx.clearRect(0, 0, w, h)
    ctx.fillStyle = colorStr
    var topY = h * 0.22
    var botY = h * 0.78
    var midY = h * 0.50
    // Left chevron
    ctx.beginPath()
    ctx.moveTo(w * 0.52, midY)
    ctx.lineTo(w * 0.12, topY)
    ctx.lineTo(w * 0.12, botY)
    ctx.closePath()
    ctx.fill()
    // Right chevron
    ctx.beginPath()
    ctx.moveTo(w * 0.90, midY)
    ctx.lineTo(w * 0.50, topY)
    ctx.lineTo(w * 0.50, botY)
    ctx.closePath()
    ctx.fill()
  }

  function drawPlayPauseIcon(ctx, w, h, playing, colorStr) {
    ctx.clearRect(0, 0, w, h)
    ctx.fillStyle = colorStr
    if (playing) {
      var barW = w * 0.22
      var gap = w * 0.16
      var startX = (w - barW * 2 - gap) * 0.5
      var topY = h * 0.18
      var barH = h * 0.64
      var rad = barW * 0.3
      ctx.beginPath()
      ctx.roundedRect(startX, topY, barW, barH, rad, rad)
      ctx.roundedRect(startX + barW + gap, topY, barW, barH, rad, rad)
      ctx.fill()
    } else {
      ctx.beginPath()
      ctx.moveTo(w * 0.26, h * 0.16)
      ctx.lineTo(w * 0.84, h * 0.50)
      ctx.lineTo(w * 0.26, h * 0.84)
      ctx.closePath()
      ctx.fill()
    }
  }

  function drawMusicNoteIcon(ctx, w, h, colorStr, ox, oy) {
    var x0 = ox || 0
    var y0 = oy || 0
    if (!ox && !oy) ctx.clearRect(0, 0, w, h)
    ctx.fillStyle = colorStr
    ctx.strokeStyle = colorStr
    ctx.lineWidth = Math.max(1.4, w * 0.085)
    ctx.lineCap = "round"
    ctx.lineJoin = "round"
    ctx.beginPath()
    ctx.moveTo(x0 + w * 0.38, y0 + h * 0.68)
    ctx.lineTo(x0 + w * 0.38, y0 + h * 0.28)
    ctx.lineTo(x0 + w * 0.72, y0 + h * 0.22)
    ctx.lineTo(x0 + w * 0.72, y0 + h * 0.62)
    ctx.stroke()
    ctx.beginPath()
    ctx.ellipse(x0 + w * 0.30, y0 + h * 0.70, w * 0.11, h * 0.085, -0.3, 0, Math.PI * 2)
    ctx.fill()
    ctx.beginPath()
    ctx.ellipse(x0 + w * 0.64, y0 + h * 0.64, w * 0.11, h * 0.085, -0.3, 0, Math.PI * 2)
    ctx.fill()
  }

  // =========================================================================
  // STYLE 1: "artwork" — 180x180 compact card matching Clock/Calendar/Weather
  // =========================================================================
  Item {
    id: compactLayout
    anchors.fill: parent
    visible: root.musicStyle !== "wide"

    // Lightweight tinted veil (blurred artwork MultiEffect removed to save VRAM/RAM)
    Rectangle {
      anchors.fill: parent
      visible: root.hasArtwork
      radius: Math.max(1, root.cardRadius - 1)
      gradient: Gradient {
        GradientStop { position: 0.0; color: Qt.rgba(root.surfaceColor.r, root.surfaceColor.g, root.surfaceColor.b, 0.08) }
        GradientStop { position: 1.0; color: Qt.rgba(root.surfaceColor.r, root.surfaceColor.g, root.surfaceColor.b, 0.28) }
      }
    }

    // Inner layout
    Item {
      anchors.fill: parent
      anchors.margins: 14 * root.sFit

      // Top Row: Rounded-square album art (left) + Brand icon (right)
      Item {
        id: topRow
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: Math.max(42, Math.min(parent.width * 0.45, parent.height - 90 * root.sFit))

        // Album Art Thumbnail
        Item {
          id: artThumbWrap
          anchors.left: parent.left
          anchors.top: parent.top
          width: parent.height
          height: parent.height

          Rectangle {
            id: artThumbMask
            anchors.fill: parent
            radius: 10 * root.s
            color: "#FFFFFF"
            visible: false
            layer.enabled: compactLayout.visible && root.hasArtwork
          }

          Item {
            anchors.fill: parent
            layer.enabled: compactLayout.visible && root.hasArtwork
            layer.smooth: true
            layer.effect: MultiEffect {
              maskEnabled: true
              maskSource: artThumbMask
              maskThresholdMin: 0.3
              maskSpreadAtMin: 0.3
            }

            Rectangle {
              anchors.fill: parent
              visible: !root.hasArtwork
              color: root.pillBgColor

              Canvas {
                id: artFallbackCanvas
                anchors.centerIn: parent
                width: 28 * root.s
                height: 28 * root.s
                opacity: 0.72
                onPaint: root.drawMusicNoteIcon(getContext("2d"), width, height, root.inkColor.toString())
                Component.onCompleted: requestPaint()
              }
            }

            Image {
              id: compactArtImage
              anchors.fill: parent
              visible: root.hasArtwork
              source: compactLayout.visible ? root.trackArtUrl : ""
              sourceSize.width: 128
              sourceSize.height: 128
              fillMode: Image.PreserveAspectCrop
              asynchronous: true
              smooth: true
            }
          }
        }

        // Top-Right Brand / Open Button
        Item {
          anchors.right: parent.right
          anchors.top: parent.top
          width: 24 * root.s
          height: 24 * root.s
          scale: brandMouse.pressed ? 0.90 : 1.0
          opacity: root.canTriggerOpen ? 1.0 : 0.60
          Behavior on scale { NumberAnimation { duration: 90 } }

          Canvas {
            id: brandCanvas
            anchors.fill: parent
            onPaint: root.drawBrandIcon(getContext("2d"), width, height, root.effectiveBrand)
            Component.onCompleted: requestPaint()
          }

          MouseArea {
            id: brandMouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton
            cursorShape: root.canTriggerOpen ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: root.raiseOrCycleRequested()
          }
        }
      }

      // Middle: Track Title + Artist
      Column {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: topRow.bottom
        anchors.topMargin: 10 * root.s
        spacing: 2 * root.s

        Text {
          width: parent.width
          textFormat: Text.PlainText
          text: root.displayTitle
          color: root.inkColor
          font.family: root.uiFont
          font.pixelSize: Math.max(11, Math.round(14 * root.s))
          font.weight: Font.Bold
          elide: Text.ElideRight
          maximumLineCount: 1
        }

        Text {
          width: parent.width
          textFormat: Text.PlainText
          text: root.displaySubtitle
          color: root.mutedColor
          font.family: root.uiFont
          font.pixelSize: Math.max(10, Math.round(11.5 * root.s))
          font.weight: Font.Normal
          elide: Text.ElideRight
          maximumLineCount: 1
        }
      }

      // Subtle hairline progress bar
      Rectangle {
        id: compactProgressBg
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: controlsRow.top
        anchors.bottomMargin: 7 * root.s
        height: 2 * root.s
        radius: height / 2
        color: Qt.rgba(root.inkColor.r, root.inkColor.g, root.inkColor.b, 0.18)
        visible: root.durationSec > 0

        Rectangle {
          anchors.left: parent.left
          anchors.top: parent.top
          anchors.bottom: parent.bottom
          width: Math.max(0, Math.min(parent.width, parent.width * root.displayRatio))
          radius: parent.radius
          color: Qt.alpha(root.useBrandColors ? root.brandAccentColor : root.accentColor, 0.85)
        }
      }

      // Bottom Transport Controls: Rewind | Play/Pause | Forward
      Item {
        id: controlsRow
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 30 * root.s

        // Previous / Rewind
        Item {
          anchors.left: parent.left
          anchors.leftMargin: 4 * root.s
          anchors.verticalCenter: parent.verticalCenter
          width: 30 * root.s
          height: 30 * root.s
          opacity: root.canGoPrevious ? (prevMouse.containsMouse ? 1.0 : 0.90) : 0.32
          scale: prevMouse.pressed ? 0.88 : 1.0
          Behavior on scale { NumberAnimation { duration: 90 } }

          Canvas {
            id: prevCanvas
            anchors.centerIn: parent
            width: 22 * root.s
            height: 22 * root.s
            onPaint: root.drawRewindIcon(getContext("2d"), width, height, root.inkColor.toString())
            Component.onCompleted: requestPaint()
          }

          MouseArea {
            id: prevMouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton
            enabled: root.canGoPrevious
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: root.previousRequested()
          }
        }

        // Play / Pause
        Item {
          anchors.centerIn: parent
          width: 34 * root.s
          height: 30 * root.s
          opacity: root.canTriggerPlay ? (playMouse.containsMouse ? 1.0 : 0.95) : 0.35
          scale: playMouse.pressed ? 0.88 : 1.0
          Behavior on scale { NumberAnimation { duration: 90 } }

          Canvas {
            id: playCanvas
            anchors.centerIn: parent
            width: 24 * root.s
            height: 24 * root.s
            onPaint: root.drawPlayPauseIcon(getContext("2d"), width, height, root.isPlaying, root.inkColor.toString())
            Component.onCompleted: requestPaint()
          }

          MouseArea {
            id: playMouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton
            enabled: root.canTriggerPlay
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: root.playPauseRequested()
          }
        }

        // Next / Forward
        Item {
          anchors.right: parent.right
          anchors.rightMargin: 4 * root.s
          anchors.verticalCenter: parent.verticalCenter
          width: 30 * root.s
          height: 30 * root.s
          opacity: root.canGoNext ? (nextMouse.containsMouse ? 1.0 : 0.90) : 0.32
          scale: nextMouse.pressed ? 0.88 : 1.0
          Behavior on scale { NumberAnimation { duration: 90 } }

          Canvas {
            id: nextCanvas
            anchors.centerIn: parent
            width: 22 * root.s
            height: 22 * root.s
            onPaint: root.drawForwardIcon(getContext("2d"), width, height, root.inkColor.toString())
            Component.onCompleted: requestPaint()
          }

          MouseArea {
            id: nextMouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton
            enabled: root.canGoNext
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: root.nextRequested()
          }
        }
      }
    }
  }

  // =========================================================================
  // STYLE 2: "wide" — 344x180 card with side artwork + scrubber + controls
  // =========================================================================
  Item {
    id: wideLayout
    anchors.fill: parent
    visible: root.musicStyle === "wide"

    Item {
      id: wideArtWrap
      anchors.left: parent.left
      anchors.top: parent.top
      anchors.bottom: parent.bottom
      anchors.margins: 14 * root.sFit
      width: Math.min(height, Math.round(parent.width * 0.42))

      Rectangle {
        id: wideArtMask
        anchors.fill: parent
        radius: 14 * root.s
        color: "#FFFFFF"
        visible: false
        layer.enabled: wideLayout.visible && root.hasArtwork
      }

      Item {
        anchors.fill: parent
        layer.enabled: wideLayout.visible && root.hasArtwork
        layer.smooth: true
        layer.effect: MultiEffect {
          maskEnabled: true
          maskSource: wideArtMask
          maskThresholdMin: 0.3
          maskSpreadAtMin: 0.3
        }

        Rectangle {
          anchors.fill: parent
          visible: !root.hasArtwork
          color: Qt.rgba(0.14, 0.14, 0.17, 0.65)
          Canvas {
            id: wideArtFallbackCanvas
            anchors.centerIn: parent
            width: 48 * root.s
            height: 48 * root.s
            opacity: 0.40
            onPaint: root.drawMusicNoteIcon(getContext("2d"), width, height, "#FFFFFF")
            Component.onCompleted: requestPaint()
          }
        }

        Image {
          id: wideArtImage
          anchors.fill: parent
          visible: root.hasArtwork
          source: wideLayout.visible ? root.trackArtUrl : ""
          sourceSize.width: 256
          sourceSize.height: 256
          fillMode: Image.PreserveAspectCrop
          asynchronous: true
          smooth: true
        }
      }
    }

    Item {
      anchors.left: wideArtWrap.right
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.bottom: parent.bottom
      anchors.leftMargin: 14 * root.s
      anchors.rightMargin: 16 * root.s
      anchors.topMargin: 16 * root.s
      anchors.bottomMargin: 14 * root.s

      Item {
        id: wideTop
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: 44 * root.s

        Column {
          anchors.left: parent.left
          anchors.right: wideBrandBtn.left
          anchors.rightMargin: 8 * root.s
          anchors.verticalCenter: parent.verticalCenter
          spacing: 2 * root.s

          Text {
            width: parent.width
            textFormat: Text.PlainText
            text: root.displayTitle
            color: root.inkColor
            font.family: root.uiFont
            font.pixelSize: Math.max(11, Math.round(14 * root.s))
            font.weight: Font.Bold
            elide: Text.ElideRight
            maximumLineCount: 1
          }

          Text {
            width: parent.width
            textFormat: Text.PlainText
            text: root.displaySubtitle
            color: root.mutedColor
            font.family: root.uiFont
            font.pixelSize: Math.max(9, Math.round(11.5 * root.s))
            font.weight: Font.Normal
            elide: Text.ElideRight
            maximumLineCount: 1
          }
        }

        Item {
          id: wideBrandBtn
          anchors.right: parent.right
          anchors.top: parent.top
          width: 24 * root.s
          height: 24 * root.s
          scale: wideBrandMouse.pressed ? 0.90 : 1.0
          opacity: root.canTriggerOpen ? 1.0 : 0.60

          Canvas {
            id: wideBrandCanvas
            anchors.fill: parent
            onPaint: root.drawBrandIcon(getContext("2d"), width, height, root.effectiveBrand)
            Component.onCompleted: requestPaint()
          }

          MouseArea {
            id: wideBrandMouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton
            cursorShape: root.canTriggerOpen ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: root.raiseOrCycleRequested()
          }
        }
      }

      Column {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: 8 * root.s
        spacing: 4 * root.s

        Item {
          width: parent.width
          height: 14 * root.s

          Text {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: root.durationSec > 0 ? root.formatTime(root.displayPositionSec) : "0:00"
            color: root.mutedColor
            font.family: root.uiFont
            font.pixelSize: Math.max(9, Math.round(10 * root.s))
            font.weight: Font.Medium
            font.features: ({ "tnum": 1 })
          }

          Text {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: root.durationSec > 0
              ? "-" + root.formatTime(Math.max(0, root.durationSec - root.displayPositionSec))
              : "--:--"
            color: root.mutedColor
            font.family: root.uiFont
            font.pixelSize: Math.max(9, Math.round(10 * root.s))
            font.weight: Font.Medium
            font.features: ({ "tnum": 1 })
          }
        }

        Item {
          width: parent.width
          height: 12 * root.s

          Rectangle {
            id: wideTrackBg
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: 3.5 * root.s
            radius: height / 2
            color: Qt.rgba(root.inkColor.r, root.inkColor.g, root.inkColor.b, 0.24)

            Rectangle {
              anchors.left: parent.left
              anchors.top: parent.top
              anchors.bottom: parent.bottom
              width: Math.max(0, Math.min(parent.width, parent.width * root.displayRatio))
              radius: parent.radius
              color: root.useBrandColors ? root.brandAccentColor : root.accentColor
            }
          }

          Rectangle {
            width: (wideScrubberMouse.containsMouse || root.scrubbing ? 10 : 8) * root.s
            height: width
            radius: width / 2
            color: root.useBrandColors ? root.brandAccentColor : root.accentColor
            anchors.verticalCenter: wideTrackBg.verticalCenter
            x: Math.max(0, Math.min(wideTrackBg.width - width, wideTrackBg.width * root.displayRatio - width / 2))
            visible: root.durationSec > 0
          }

          MouseArea {
            id: wideScrubberMouse
            anchors.fill: parent
            hoverEnabled: true
            preventStealing: true
            acceptedButtons: Qt.LeftButton
            enabled: root.canSeek && root.durationSec > 0
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor

            function updateRatio(mx) {
              root.scrubRatio = Math.max(0, Math.min(1, mx / Math.max(1, width)))
            }

            onPressed: function(mouse) {
              root.scrubbing = true
              updateRatio(mouse.x)
            }
            onPositionChanged: function(mouse) {
              if (root.scrubbing) updateRatio(mouse.x)
            }
            onReleased: function(mouse) {
              if (!root.scrubbing) return
              updateRatio(mouse.x)
              root.scrubbing = false
              root.seekRequested(root.scrubRatio * root.durationSec)
            }
            onCanceled: {
              root.scrubbing = false
            }
          }
        }
      }

      Item {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 30 * root.s

        Row {
          anchors.centerIn: parent
          spacing: 22 * root.s

          Item {
            width: 26 * root.s
            height: 26 * root.s
            anchors.verticalCenter: parent.verticalCenter
            opacity: root.canGoPrevious ? 0.92 : 0.35
            scale: widePrevMouse.pressed ? 0.88 : 1.0

            Canvas {
              id: widePrevCanvas
              anchors.centerIn: parent
              width: 20 * root.s
              height: 20 * root.s
              onPaint: root.drawRewindIcon(getContext("2d"), width, height, root.inkColor.toString())
              Component.onCompleted: requestPaint()
            }

            MouseArea {
              id: widePrevMouse
              anchors.fill: parent
              hoverEnabled: true
              acceptedButtons: Qt.LeftButton
              enabled: root.canGoPrevious
              cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
              onClicked: root.previousRequested()
            }
          }

          Item {
            width: 30 * root.s
            height: 30 * root.s
            anchors.verticalCenter: parent.verticalCenter
            opacity: root.canTriggerPlay ? 1.0 : 0.35
            scale: widePlayMouse.pressed ? 0.88 : 1.0

            Canvas {
              id: widePlayCanvas
              anchors.centerIn: parent
              width: 22 * root.s
              height: 22 * root.s
              onPaint: root.drawPlayPauseIcon(getContext("2d"), width, height, root.isPlaying, root.inkColor.toString())
              Component.onCompleted: requestPaint()
            }

            MouseArea {
              id: widePlayMouse
              anchors.fill: parent
              hoverEnabled: true
              acceptedButtons: Qt.LeftButton
              enabled: root.canTriggerPlay
              cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
              onClicked: root.playPauseRequested()
            }
          }

          Item {
            width: 26 * root.s
            height: 26 * root.s
            anchors.verticalCenter: parent.verticalCenter
            opacity: root.canGoNext ? 0.92 : 0.35
            scale: wideNextMouse.pressed ? 0.88 : 1.0

            Canvas {
              id: wideNextCanvas
              anchors.centerIn: parent
              width: 20 * root.s
              height: 20 * root.s
              onPaint: root.drawForwardIcon(getContext("2d"), width, height, root.inkColor.toString())
              Component.onCompleted: requestPaint()
            }

            MouseArea {
              id: wideNextMouse
              anchors.fill: parent
              hoverEnabled: true
              acceptedButtons: Qt.LeftButton
              enabled: root.canGoNext
              cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
              onClicked: root.nextRequested()
            }
          }
        }
      }
    }
  }
}
