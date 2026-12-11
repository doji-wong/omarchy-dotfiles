import AppKit
import Foundation
import QuartzCore

private final class AgentAnswerPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

private final class AgentAnswerTextView: NSTextView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }
}

private final class AgentAnswerHoverView: NSView {
    var onHoverChanged: ((Bool) -> Void)?

    private var hoverTrackingArea: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverTrackingArea {
            removeTrackingArea(hoverTrackingArea)
        }

        let area = NSTrackingArea(
            rect: .zero,
            options: [.activeAlways, .inVisibleRect, .mouseEnteredAndExited],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        hoverTrackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        onHoverChanged?(true)
    }

    override func mouseExited(with event: NSEvent) {
        onHoverChanged?(false)
    }
}

private final class AgentAnswerCloseButton: NSButton {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }
}

private struct AgentAnswerCloseGate {
    let serial: Int
    var holdElapsed: Bool
    var speechFinished: Bool
}

@MainActor
final class AgentAnswerBubbleController {
    static let shared = AgentAnswerBubbleController()

    private let panel = AgentAnswerPanel(
        contentRect: NSRect(x: 0, y: 0, width: 320, height: 96),
        styleMask: [.borderless],
        backing: .buffered,
        defer: false
    )
    private let root = AgentAnswerHoverView()
    private let bubble = NSView()
    private let textView = AgentAnswerTextView()
    private let closeButton = AgentAnswerCloseButton()
    private let speechOutput = AgentSpeechOutputController()

    private var activeStream: LocalModelAnswerStream?
    private var closeWorkItem: DispatchWorkItem?
    private var cursorOrbitWorkItem: DispatchWorkItem?
    private var closeGate: AgentAnswerCloseGate?
    private var revealTimer: Timer?
    private var revealTargetText = ""
    private var revealDisplayedText = ""
    private var revealCompletion: (result: LocalModelAnswerStreamResult, hold: TimeInterval)?
    private var thinkingShimmerTimer: Timer?
    private var thinkingShimmerStartedAt: TimeInterval = 0
    private var thinkingPlaceholderVisible = false
    private var lastTextAnimationAt: TimeInterval = 0
    private var answerIsActive = false
    private var answerCardVisible = false
    private var anchorPoint = CGPoint.zero
    private var serial = 0
    private var completion: ((LocalModelAnswerStreamResult) -> Void)?
    private var playCompletionSound = true

    private init() {
        configurePanel()
    }

    func answer(
        prompt: String,
        completion: @escaping (LocalModelAnswerStreamResult) -> Void
    ) {
        serial += 1
        let currentSerial = serial
        self.completion = completion
        playCompletionSound = true
        closeWorkItem?.cancel()
        closeWorkItem = nil
        closeGate = nil
        cancelCursorOrbit()
        stopThinkingShimmer()
        resetRevealState()
        speechOutput.begin()
        activeStream?.cancel()
        activeStream = nil
        answerIsActive = true
        answerCardVisible = false
        anchorPoint = NSEvent.mouseLocation

        showThinkingCard()

        DispatchQueue.global(qos: .userInitiated).async {
            let configuration = AgentSettingsStore.shared.localModelConfiguration()
            let status = LocalModelRuntime.shared.status(configuration: configuration)
            guard status.ready else {
                DispatchQueue.main.async {
                    guard self.serial == currentSerial else { return }
                    let message = ([status.summary] + status.recovery)
                        .filter { $0.isEmpty == false }
                        .joined(separator: "\n")
                    self.ensureAnswerCardVisible(initialText: message.isEmpty ? "Local Gemma is not ready yet." : message)
                    self.finish(.failed(status.summary), hold: 4.5)
                }
                return
            }

            DispatchQueue.main.async {
                guard self.serial == currentSerial else { return }
                self.startStreaming(prompt: prompt, configuration: configuration, serial: currentSerial)
            }
        }
    }

    func present(
        text: String,
        playCompletionSound: Bool = false,
        completion: ((LocalModelAnswerStreamResult) -> Void)? = nil
    ) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.isEmpty == false else {
            completion?(.failed("Aspi did not produce an answer."))
            return
        }

        serial += 1
        self.completion = completion
        self.playCompletionSound = playCompletionSound
        closeWorkItem?.cancel()
        closeWorkItem = nil
        closeGate = nil
        cancelCursorOrbit()
        stopThinkingShimmer()
        resetRevealState()
        speechOutput.begin()
        activeStream?.cancel()
        activeStream = nil
        answerIsActive = true
        answerCardVisible = false
        anchorPoint = NSEvent.mouseLocation

        showAnswerCard(text: "")
        enqueueStreamText(trimmed)
        finishAfterReveal(.completed(trimmed), hold: closeDelay(for: trimmed))
    }

    private func configurePanel() {
        panel.contentView = root
        panel.isReleasedWhenClosed = false
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.ignoresMouseEvents = false
        panel.hidesOnDeactivate = false
        panel.acceptsMouseMovedEvents = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        root.wantsLayer = true
        root.layer?.backgroundColor = NSColor.clear.cgColor
        root.onHoverChanged = { [weak self] hovered in
            Task { @MainActor in
                self?.setCloseButtonVisible(hovered)
            }
        }

        bubble.translatesAutoresizingMaskIntoConstraints = false
        bubble.wantsLayer = true
        bubble.layer?.backgroundColor = answerAccent.cgColor
        bubble.layer?.cornerRadius = 16
        bubble.layer?.cornerCurve = .continuous
        bubble.layer?.shadowColor = answerAccent.cgColor
        bubble.layer?.shadowOpacity = 0.22
        bubble.layer?.shadowRadius = 16
        bubble.layer?.shadowOffset = .zero
        bubble.layer?.masksToBounds = false
        bubble.isHidden = true
        root.addSubview(bubble)

        textView.translatesAutoresizingMaskIntoConstraints = false
        textView.isEditable = false
        textView.isSelectable = true
        textView.drawsBackground = false
        textView.textContainerInset = .zero
        textView.textContainer?.lineFragmentPadding = 0
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.heightTracksTextView = false
        textView.isHorizontallyResizable = false
        textView.isVerticallyResizable = true
        textView.textColor = .white
        textView.font = .systemFont(ofSize: 14, weight: .medium)
        textView.wantsLayer = true
        textView.layer?.masksToBounds = false
        textView.linkTextAttributes = [
            .foregroundColor: NSColor.white,
            .underlineStyle: NSUnderlineStyle.single.rawValue,
        ]
        textView.selectedTextAttributes = [
            .backgroundColor: NSColor.white.withAlphaComponent(0.28),
            .foregroundColor: NSColor.white,
        ]
        bubble.addSubview(textView)

        closeButton.translatesAutoresizingMaskIntoConstraints = false
        closeButton.isBordered = false
        closeButton.image = NSImage(
            systemSymbolName: "xmark",
            accessibilityDescription: "Close answer"
        )
        closeButton.imagePosition = .imageOnly
        closeButton.contentTintColor = NSColor.white.withAlphaComponent(0.88)
        closeButton.toolTip = "Close answer and stop voice"
        closeButton.target = self
        closeButton.action = #selector(closeButtonPressed)
        closeButton.wantsLayer = true
        closeButton.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.28).cgColor
        closeButton.layer?.cornerRadius = AnswerBubbleLayout.closeButtonSize / 2
        closeButton.layer?.cornerCurve = .continuous
        closeButton.alphaValue = 0
        closeButton.isHidden = true
        root.addSubview(closeButton)

        NSLayoutConstraint.activate([
            bubble.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: AnswerBubbleLayout.glowInset),
            bubble.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -AnswerBubbleLayout.glowInset),
            bubble.topAnchor.constraint(equalTo: root.topAnchor, constant: AnswerBubbleLayout.glowInset),
            bubble.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -AnswerBubbleLayout.glowInset),
            textView.leadingAnchor.constraint(equalTo: bubble.leadingAnchor, constant: AnswerBubbleLayout.horizontalPadding),
            textView.trailingAnchor.constraint(equalTo: bubble.trailingAnchor, constant: -AnswerBubbleLayout.horizontalPadding),
            textView.topAnchor.constraint(equalTo: bubble.topAnchor, constant: AnswerBubbleLayout.verticalPadding),
            textView.bottomAnchor.constraint(equalTo: bubble.bottomAnchor, constant: -AnswerBubbleLayout.verticalPadding),
            closeButton.widthAnchor.constraint(equalToConstant: AnswerBubbleLayout.closeButtonSize),
            closeButton.heightAnchor.constraint(equalToConstant: AnswerBubbleLayout.closeButtonSize),
            closeButton.trailingAnchor.constraint(equalTo: bubble.trailingAnchor, constant: AnswerBubbleLayout.closeButtonCornerOffset),
            closeButton.topAnchor.constraint(equalTo: bubble.topAnchor, constant: -AnswerBubbleLayout.closeButtonCornerOffset),
        ])

        applyAmbientEffects()
    }

    private var answerAccent: NSColor {
        NSColor.presenceCursorColor(hex: AppBranding.primaryAccentHex)
    }

    private func showThinkingCard() {
        thinkingPlaceholderVisible = true
        showAnswerCard(text: AnswerBubbleLayout.thinkingText)
        startThinkingShimmer()
        bringCursorToBubble()
    }

    private func ensureAnswerCardVisible(initialText text: String = "") {
        if answerCardVisible {
            if text.isEmpty == false {
                stopThinkingShimmer()
                updateText(text)
            }
            return
        }
        if text.isEmpty == false {
            stopThinkingShimmer()
        }
        showAnswerCard(text: text)
        bringCursorToBubble()
    }

    private func showAnswerCard(text: String) {
        let panelWasVisible = panel.isVisible && panel.alphaValue > 0.01
        answerCardVisible = true
        bubble.isHidden = false
        bubble.layer?.removeAnimation(forKey: "answerExit")
        bubble.layer?.opacity = 1
        bubble.layer?.transform = CATransform3DIdentity
        updateText(text)
        panel.orderFrontRegardless()
        setCloseButtonVisible(panel.frame.contains(NSEvent.mouseLocation), animated: false)

        if panelWasVisible {
            let scale = CABasicAnimation(keyPath: "transform.scale")
            scale.fromValue = 0.96
            scale.toValue = 1
            let opacity = CABasicAnimation(keyPath: "opacity")
            opacity.fromValue = 0
            opacity.toValue = 1
            let group = CAAnimationGroup()
            group.animations = [scale, opacity]
            group.duration = 0.18
            group.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0, 0, 1)
            bubble.layer?.add(group, forKey: "answerEnter")
            return
        }

        panel.alphaValue = 0
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.16
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0, 0, 1)
            panel.animator().alphaValue = 1
        }
    }

    @objc private func closeButtonPressed() {
        cancelCurrentAnswerAndClose()
    }

    private func setCloseButtonVisible(_ visible: Bool, animated: Bool = true) {
        let shouldShow = visible && answerCardVisible
        _ = animated
        closeButton.isHidden = shouldShow == false
        closeButton.alphaValue = shouldShow ? 1 : 0
    }

    private func cancelCurrentAnswerAndClose() {
        serial += 1
        closeWorkItem?.cancel()
        closeWorkItem = nil
        closeGate = nil
        activeStream?.cancel()
        activeStream = nil
        speechOutput.cancel()
        stopThinkingShimmer()
        resetRevealState()
        let pendingCompletion = completion
        completion = nil
        playCompletionSound = true
        pendingCompletion?(.failed("Answer was closed."))
        close()
    }

    private func startStreaming(prompt: String, configuration: LocalModelConfiguration, serial: Int) {
        resetRevealState()
        let stream = LocalModelAnswerStream(
            configuration: configuration,
            prompt: prompt,
            selectedWindow: NativeControlSelection.shared.selectedWindowID,
            onDelta: { [weak self] text in
                DispatchQueue.main.async {
                    guard let self, self.serial == serial else { return }
                    self.enqueueStreamText(text)
                }
            },
            onComplete: { [weak self] result in
                DispatchQueue.main.async {
                    guard let self, self.serial == serial else { return }
                    switch result {
                    case let .completed(text):
                        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            self.ensureAnswerCardVisible(initialText: "I did not receive a response from Local Gemma.")
                            self.finish(.failed("Local Gemma returned an empty answer."), hold: 4.5)
                        } else {
                            self.enqueueStreamText(text)
                            self.finishAfterReveal(.completed(text), hold: self.closeDelay(for: text))
                        }
                    case let .failed(message):
                        self.ensureAnswerCardVisible(initialText: message)
                        self.finish(.failed(message), hold: 5.0)
                    }
                }
            }
        )
        activeStream = stream
        stream.start()
    }

    private func updateText(_ text: String, animated: Bool = false) {
        let rendered = text
        let attributed = AgentAnswerTextRenderer.attributedString(from: rendered)
        textView.textStorage?.setAttributedString(attributed)
        resizeToFit(text: rendered, attributed: attributed)
        if animated {
            animateTextStreamStep()
        }
    }

    private func resetRevealState() {
        revealTimer?.invalidate()
        revealTimer = nil
        revealTargetText = ""
        revealDisplayedText = ""
        revealCompletion = nil
        lastTextAnimationAt = 0
    }

    private func enqueueStreamText(_ text: String) {
        if thinkingPlaceholderVisible {
            stopThinkingShimmer()
            updateText("")
        }
        ensureAnswerCardVisible()
        speechOutput.accept(accumulatedText: text)
        guard text.count >= revealTargetText.count else {
            revealTargetText = text
            revealDisplayedText = text
            updateText(text, animated: true)
            return
        }
        revealTargetText = text
        startRevealTimerIfNeeded()
    }

    private func startRevealTimerIfNeeded() {
        guard revealTimer == nil else { return }
        let timer = Timer(timeInterval: AnswerBubbleLayout.streamFrameInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.advanceRevealFrame()
            }
        }
        revealTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func advanceRevealFrame() {
        guard revealDisplayedText.count < revealTargetText.count else {
            revealTimer?.invalidate()
            revealTimer = nil
            if let revealCompletion {
                self.revealCompletion = nil
                finish(revealCompletion.result, hold: revealCompletion.hold)
            }
            return
        }

        let remaining = revealTargetText.count - revealDisplayedText.count
        let step = min(max(2, remaining / 5), AnswerBubbleLayout.maxRevealCharactersPerFrame)
        let revealStart = revealTargetText.index(
            revealTargetText.startIndex,
            offsetBy: revealDisplayedText.count,
            limitedBy: revealTargetText.endIndex
        ) ?? revealTargetText.endIndex
        let nextIndex = revealTargetText.index(
            revealStart,
            offsetBy: min(step, remaining),
            limitedBy: revealTargetText.endIndex
        ) ?? revealTargetText.endIndex
        revealDisplayedText = String(revealTargetText[..<nextIndex])
        updateText(revealDisplayedText, animated: true)
    }

    private func finishAfterReveal(_ result: LocalModelAnswerStreamResult, hold: TimeInterval) {
        guard revealDisplayedText.count < revealTargetText.count else {
            finish(result, hold: hold)
            return
        }
        revealCompletion = (result: result, hold: hold)
        startRevealTimerIfNeeded()
    }

    private func animateTextStreamStep() {
        let now = CACurrentMediaTime()
        guard now - lastTextAnimationAt > 0.09 else { return }
        lastTextAnimationAt = now

        let opacity = CABasicAnimation(keyPath: "opacity")
        opacity.fromValue = 0.82
        opacity.toValue = 1

        let lift = CABasicAnimation(keyPath: "transform.translation.y")
        lift.fromValue = -1.5
        lift.toValue = 0

        let group = CAAnimationGroup()
        group.animations = [opacity, lift]
        group.duration = 0.18
        group.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0, 0, 1)
        textView.layer?.add(group, forKey: "answerTextStream")
    }

    private func startThinkingShimmer() {
        stopThinkingShimmer(keepPlaceholderFlag: true)
        thinkingPlaceholderVisible = true
        thinkingShimmerStartedAt = CACurrentMediaTime()
        applyThinkingShimmerFrame(resize: true)

        let timer = Timer(timeInterval: AnswerBubbleLayout.thinkingShimmerFrameInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.applyThinkingShimmerFrame(resize: false)
            }
        }
        thinkingShimmerTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func stopThinkingShimmer(keepPlaceholderFlag: Bool = false) {
        thinkingShimmerTimer?.invalidate()
        thinkingShimmerTimer = nil
        if keepPlaceholderFlag == false {
            thinkingPlaceholderVisible = false
        }
    }

    private func applyThinkingShimmerFrame(resize: Bool) {
        guard thinkingPlaceholderVisible else { return }
        let phase = CGFloat(((CACurrentMediaTime() - thinkingShimmerStartedAt) / AnswerBubbleLayout.thinkingShimmerDuration)
            .truncatingRemainder(dividingBy: 1))
        let attributed = AgentAnswerTextRenderer.thinkingShimmerString(phase: phase)
        textView.textStorage?.setAttributedString(attributed)
        if resize {
            resizeToFit(text: AnswerBubbleLayout.thinkingText, attributed: attributed)
        }
    }

    private func resizeToFit(text: String, attributed: NSAttributedString) {
        let maxTextWidth = AnswerBubbleLayout.maxWidth - AnswerBubbleLayout.horizontalPadding * 2
        let measured = attributed.boundingRect(
            with: NSSize(width: maxTextWidth, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading]
        )
        let singleLine = ceil(attributed.size().width)
        let textWidth = min(max(max(measured.width, singleLine), AnswerBubbleLayout.minTextWidth), maxTextWidth)
        let textHeight = max(ceil(measured.height) + 4, AnswerBubbleLayout.minTextHeight)

        let bubbleWidth = textWidth + AnswerBubbleLayout.horizontalPadding * 2
        let bubbleHeight = textHeight + AnswerBubbleLayout.verticalPadding * 2
        let panelSize = NSSize(
            width: bubbleWidth + AnswerBubbleLayout.glowInset * 2,
            height: bubbleHeight + AnswerBubbleLayout.glowInset * 2
        )
        panel.setFrame(NSRect(origin: panel.frame.origin, size: panelSize), display: true)
        textView.textContainer?.containerSize = NSSize(width: textWidth, height: .greatestFiniteMagnitude)
        textView.setFrameSize(NSSize(width: textWidth, height: textHeight))
        positionPanel()
    }

    private func positionPanel() {
        let size = panel.frame.size
        let screen = DesktopGeometry.screenContaining(point: anchorPoint) ?? NSScreen.main ?? NSScreen.screens.first
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let preferred = CGPoint(
            x: anchorPoint.x + 18,
            y: anchorPoint.y + 16
        )
        let x: CGFloat
        if size.width >= visible.width - 24 {
            x = visible.minX + 12
        } else {
            x = min(max(preferred.x, visible.minX + 12), visible.maxX - size.width - 12)
        }
        let y: CGFloat
        if size.height >= visible.height - 24 {
            y = visible.maxY - size.height - 12
        } else {
            y = min(max(preferred.y, visible.minY + 12), visible.maxY - size.height - 12)
        }
        let origin = CGPoint(
            x: x,
            y: y
        )
        panel.setFrameOrigin(origin)
    }

    private func bringCursorToBubble() {
        guard panel.windowNumber > 0 else { return }
        let cursor = CursorRuntime.resolve(requested: .aspiDefault)
        let screen = DesktopGeometry.screenContaining(point: anchorPoint) ?? NSScreen.main ?? NSScreen.screens.first
        let frame = screen?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let start = CGPoint(x: frame.midX, y: frame.minY - 72)
        let target = cursorOrbitPoints().first ?? clampedPoint(anchorPoint, in: frame, margin: 28)
        CursorRuntime.primeEntrance(from: start, attachedWindowNumber: panel.windowNumber, cursorID: cursor.id)
        CursorRuntime.setFacingAngle(cursorFacingAngle(from: target, to: cursorFocusPoint()), cursorID: cursor.id)
        _ = CursorRuntime.move(to: target, attachedWindowNumber: panel.windowNumber, cursorID: cursor.id, duration: 0.72)
        startCursorOrbit(after: 0.72)
    }

    private func startCursorOrbit(after delay: TimeInterval) {
        let currentSerial = serial
        let workItem = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                self?.advanceCursorOrbit(serial: currentSerial, phase: 0)
            }
        }
        cursorOrbitWorkItem?.cancel()
        cursorOrbitWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: workItem)
    }

    private func advanceCursorOrbit(serial: Int, phase: Int) {
        guard self.serial == serial,
              answerIsActive,
              panel.windowNumber > 0 else {
            return
        }

        let points = cursorOrbitPoints()
        guard points.isEmpty == false else { return }
        let point = points[phase % points.count]
        let focus = cursorFocusPoint()
        let cursor = CursorRuntime.resolve(requested: .aspiDefault)
        CursorRuntime.setFacingAngle(cursorFacingAngle(from: point, to: focus), cursorID: cursor.id)
        _ = CursorRuntime.move(
            to: point,
            attachedWindowNumber: panel.windowNumber,
            cursorID: cursor.id,
            duration: AnswerBubbleLayout.cursorOrbitDuration
        )

        let next = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                self?.advanceCursorOrbit(serial: serial, phase: phase + 1)
            }
        }
        cursorOrbitWorkItem = next
        DispatchQueue.main.asyncAfter(
            deadline: .now() + AnswerBubbleLayout.cursorOrbitCadence,
            execute: next
        )
    }

    private func cancelCursorOrbit() {
        cursorOrbitWorkItem?.cancel()
        cursorOrbitWorkItem = nil
        CursorRuntime.setFacingAngle(nil, cursorID: CursorProfile.aspi.id)
    }

    private func cursorOrbitPoints() -> [CGPoint] {
        let card = panel.frame.insetBy(dx: AnswerBubbleLayout.glowInset, dy: AnswerBubbleLayout.glowInset)
        let corner = CGPoint(x: card.maxX - 10, y: card.minY + 10)
        let screen = DesktopGeometry.screenContaining(point: corner) ?? NSScreen.main ?? NSScreen.screens.first
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let rawPoints = [
            CGPoint(x: corner.x + 32, y: corner.y - 16),
            CGPoint(x: corner.x + 50, y: corner.y + 4),
            CGPoint(x: corner.x + 38, y: corner.y + 30),
            CGPoint(x: corner.x + 8, y: corner.y + 34),
            CGPoint(x: corner.x - 10, y: corner.y + 12),
            CGPoint(x: corner.x + 10, y: corner.y - 14),
        ]
        return rawPoints.map { clampedPoint($0, in: visible, margin: 18) }
    }

    private func cursorFocusPoint() -> CGPoint {
        let card = panel.frame.insetBy(dx: AnswerBubbleLayout.glowInset, dy: AnswerBubbleLayout.glowInset)
        return CGPoint(
            x: card.minX + min(card.width * 0.18, 72),
            y: card.maxY - min(card.height * 0.24, 72)
        )
    }

    private func cursorFacingAngle(from point: CGPoint, to target: CGPoint) -> CGFloat {
        let vector = CGVector(dx: target.x - point.x, dy: target.y - point.y)
        return atan2(vector.dy, vector.dx) - .pi / 2
    }

    private func clampedPoint(_ point: CGPoint, in rect: NSRect, margin: CGFloat) -> CGPoint {
        CGPoint(
            x: min(max(point.x, rect.minX + margin), rect.maxX - margin),
            y: min(max(point.y, rect.minY + margin), rect.maxY - margin)
        )
    }

    private func finish(_ result: LocalModelAnswerStreamResult, hold: TimeInterval) {
        activeStream = nil
        let closeSerial = serial
        closeGate = AgentAnswerCloseGate(
            serial: closeSerial,
            holdElapsed: hold <= 0,
            speechFinished: false
        )

        let finalSpeechText: String
        switch result {
        case let .completed(text):
            finalSpeechText = text
        case let .failed(message):
            finalSpeechText = message
        }

        speechOutput.finish(finalText: finalSpeechText) { [weak self] in
            Task { @MainActor in
                self?.markSpeechFinishedForClose(serial: closeSerial)
            }
        }

        if case .completed = result, playCompletionSound {
            CursorSoundPlayer.shared.play(.chat)
        }
        completion?(result)
        completion = nil
        playCompletionSound = true
        scheduleCloseHold(serial: closeSerial, after: hold)
    }

    private func scheduleCloseHold(serial: Int, after delay: TimeInterval) {
        closeWorkItem?.cancel()
        guard delay > 0 else {
            markCloseHoldElapsed(serial: serial)
            return
        }

        let workItem = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                self?.markCloseHoldElapsed(serial: serial)
            }
        }
        closeWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: workItem)
    }

    private func markCloseHoldElapsed(serial: Int) {
        guard closeGate?.serial == serial else { return }
        closeGate?.holdElapsed = true
        closeIfReady()
    }

    private func markSpeechFinishedForClose(serial: Int) {
        guard closeGate?.serial == serial else { return }
        closeGate?.speechFinished = true
        closeIfReady()
    }

    private func closeIfReady() {
        guard let closeGate,
              closeGate.serial == serial,
              closeGate.holdElapsed,
              closeGate.speechFinished else {
            return
        }
        self.closeGate = nil
        close()
    }

    private func closeDelay(for text: String) -> TimeInterval {
        min(24, max(8.0, Double(text.count) / 45.0))
    }

    private func close() {
        closeWorkItem?.cancel()
        closeWorkItem = nil
        closeGate = nil
        stopThinkingShimmer()
        revealTimer?.invalidate()
        revealTimer = nil
        answerCardVisible = false
        answerIsActive = false
        closeButton.alphaValue = 0
        closeButton.isHidden = true
        cancelCursorOrbit()
        let scaleX = CABasicAnimation(keyPath: "transform.scale.x")
        scaleX.fromValue = 1
        scaleX.toValue = 0.86

        let scaleY = CABasicAnimation(keyPath: "transform.scale.y")
        scaleY.fromValue = 1
        scaleY.toValue = 0.55

        let opacity = CABasicAnimation(keyPath: "opacity")
        opacity.fromValue = 1
        opacity.toValue = 0

        let exit = CAAnimationGroup()
        exit.animations = [scaleX, scaleY, opacity]
        exit.duration = 0.2
        exit.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 0.95, 0.24, 1)
        exit.fillMode = .forwards
        exit.isRemovedOnCompletion = false

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            Task { @MainActor in
                self?.panel.orderOut(nil)
                self?.bubble.layer?.removeAnimation(forKey: "answerExit")
                self?.bubble.layer?.opacity = 1
                self?.bubble.layer?.transform = CATransform3DIdentity
                CursorRuntime.release(cursorID: CursorProfile.aspi.id, afterHold: 0)
            }
        }
        bubble.layer?.add(exit, forKey: "answerExit")
        CATransaction.commit()

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.18
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            panel.animator().alphaValue = 0
        }
    }

    private func applyAmbientEffects() {
        let opacityPulse = CABasicAnimation(keyPath: "shadowOpacity")
        opacityPulse.fromValue = 0.16
        opacityPulse.toValue = 0.26

        let radiusPulse = CABasicAnimation(keyPath: "shadowRadius")
        radiusPulse.fromValue = 13
        radiusPulse.toValue = 18

        let glow = CAAnimationGroup()
        glow.animations = [opacityPulse, radiusPulse]
        glow.duration = 2.4
        glow.autoreverses = true
        glow.repeatCount = .infinity
        glow.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        bubble.layer?.add(glow, forKey: "answerGlow")

        let float = CABasicAnimation(keyPath: "transform.translation.y")
        float.fromValue = -1.2
        float.toValue = 1.8
        float.duration = 2.8
        float.autoreverses = true
        float.repeatCount = .infinity
        float.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        bubble.layer?.add(float, forKey: "answerFloat")
    }

}

private enum AnswerBubbleLayout {
    static let glowInset: CGFloat = 26
    static let horizontalPadding: CGFloat = 16
    static let verticalPadding: CGFloat = 12
    static let closeButtonSize: CGFloat = 20
    static let closeButtonCornerOffset: CGFloat = 8
    static let minTextWidth: CGFloat = 120
    static let maxWidth: CGFloat = 520
    static let minTextHeight: CGFloat = 22
    static let streamFrameInterval: TimeInterval = 1.0 / 30.0
    static let thinkingText = "Thinking..."
    static let thinkingShimmerFrameInterval: TimeInterval = 1.0 / 60.0
    static let thinkingShimmerDuration: TimeInterval = 1.35
    static let maxRevealCharactersPerFrame = 16
    static let cursorOrbitDuration: TimeInterval = 0.46
    static let cursorOrbitCadence: TimeInterval = 0.5
}

private enum AgentAnswerTextRenderer {
    static func thinkingShimmerString(phase: CGFloat) -> NSAttributedString {
        let text = AnswerBubbleLayout.thinkingText
        let output = NSMutableAttributedString()
        let characters = Array(text)
        let count = max(characters.count - 1, 1)

        for (index, character) in characters.enumerated() {
            let progress = CGFloat(index) / CGFloat(count)
            let distance = min(abs(progress - phase), 1 - abs(progress - phase))
            let shimmer = pow(max(0, 1 - distance / 0.34), 2)
            let shadow = NSShadow()
            shadow.shadowOffset = .zero
            shadow.shadowBlurRadius = 2 + shimmer * 8
            shadow.shadowColor = NSColor.white.withAlphaComponent(0.16 + shimmer * 0.42)

            output.append(
                NSAttributedString(
                    string: String(character),
                    attributes: [
                        .font: NSFont.systemFont(ofSize: 15.5, weight: .semibold),
                        .foregroundColor: NSColor.white.withAlphaComponent(0.68 + shimmer * 0.32),
                        .shadow: shadow,
                    ]
                )
            )
        }

        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byWordWrapping
        output.addAttribute(.paragraphStyle, value: paragraph, range: NSRange(location: 0, length: output.length))
        return output
    }

    static func attributedString(from markdown: String) -> NSAttributedString {
        let output = NSMutableAttributedString()
        let lines = markdown.components(separatedBy: .newlines)

        for (index, line) in lines.enumerated() {
            if index > 0 {
                output.append(NSAttributedString(string: "\n", attributes: baseAttributes()))
            }

            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("### ") || trimmed.hasPrefix("## ") || trimmed.hasPrefix("# ") {
                let title = trimmed.replacingOccurrences(of: #"^#{1,3}\s+"#, with: "", options: .regularExpression)
                output.append(inlineAttributed(title, font: .systemFont(ofSize: 14.5, weight: .semibold)))
            } else if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
                output.append(NSAttributedString(string: "• ", attributes: baseAttributes(weight: .semibold)))
                output.append(inlineAttributed(String(trimmed.dropFirst(2))))
            } else {
                output.append(inlineAttributed(line))
            }
        }

        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 3
        paragraph.paragraphSpacing = 5
        paragraph.lineBreakMode = .byWordWrapping
        if output.length > 0 {
            output.addAttribute(.paragraphStyle, value: paragraph, range: NSRange(location: 0, length: output.length))
        }
        return output
    }

    private static func inlineAttributed(
        _ text: String,
        font: NSFont = .systemFont(ofSize: 14, weight: .medium)
    ) -> NSAttributedString {
        let result = NSMutableAttributedString(string: "", attributes: baseAttributes(font: font))
        var remaining = text[...]

        while let range = remaining.range(of: #"`([^`]+)`|\*\*([^*]+)\*\*"#, options: .regularExpression) {
            if range.lowerBound > remaining.startIndex {
                result.append(NSAttributedString(string: String(remaining[..<range.lowerBound]), attributes: baseAttributes(font: font)))
            }

            let token = String(remaining[range])
            if token.hasPrefix("`"), token.hasSuffix("`") {
                let value = String(token.dropFirst().dropLast())
                result.append(NSAttributedString(string: value, attributes: baseAttributes(font: .monospacedSystemFont(ofSize: 13, weight: .medium))))
            } else if token.hasPrefix("**"), token.hasSuffix("**") {
                let value = String(token.dropFirst(2).dropLast(2))
                result.append(NSAttributedString(string: value, attributes: baseAttributes(font: .systemFont(ofSize: 14, weight: .bold))))
            }

            remaining = remaining[range.upperBound...]
        }

        if remaining.isEmpty == false {
            result.append(NSAttributedString(string: String(remaining), attributes: baseAttributes(font: font)))
        }
        return result
    }

    private static func baseAttributes(
        font: NSFont = .systemFont(ofSize: 14, weight: .medium),
        weight: NSFont.Weight? = nil
    ) -> [NSAttributedString.Key: Any] {
        [
            .font: weight.map { NSFont.systemFont(ofSize: 14, weight: $0) } ?? font,
            .foregroundColor: NSColor.white,
        ]
    }
}
