import AppKit
import Foundation
import QuartzCore

@MainActor
final class MiniAgentCommandHotkeyController {
    static let shared = MiniAgentCommandHotkeyController()

    private var localMonitor: Any?
    private var globalFlagsMonitor: Any?
    private var shortcutIsDown = false
    private var holdWorkItem: DispatchWorkItem?

    private init() {}

    func start() {
        guard localMonitor == nil else { return }

        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            Task { @MainActor in
                self?.handle(modifierFlags: event.modifierFlags)
            }
            return event
        }

        globalFlagsMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            Task { @MainActor in
                self?.handle(modifierFlags: event.modifierFlags)
            }
        }
    }

    func showFromMenu() {
        showPalette()
    }

    private func handle(modifierFlags: NSEvent.ModifierFlags) {
        let isPressed = Self.isControlOption(modifierFlags)
        guard isPressed != shortcutIsDown else { return }
        shortcutIsDown = isPressed

        if isPressed {
            if MiniAgentCommandController.shared.isVisible {
                holdWorkItem?.cancel()
                holdWorkItem = nil
                MiniAgentCommandController.shared.closeFromShortcut()
                return
            }
            showPalette()
            scheduleHoldDictation()
        } else {
            holdWorkItem?.cancel()
            holdWorkItem = nil
            MiniAgentCommandController.shared.endShortcutHoldDictation()
        }
    }

    private func showPalette() {
        MiniAgentCommandController.shared.show(at: NSEvent.mouseLocation)
    }

    private func scheduleHoldDictation() {
        holdWorkItem?.cancel()
        let workItem = DispatchWorkItem {
            Task { @MainActor in
                guard self.shortcutIsDown else { return }
                MiniAgentCommandController.shared.beginShortcutHoldDictation()
            }
        }
        holdWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.42, execute: workItem)
    }

    private static func isControlOption(_ flags: NSEvent.ModifierFlags) -> Bool {
        let normalized = flags.intersection(.deviceIndependentFlagsMask)
        return normalized.contains(.control) && normalized.contains(.option)
    }
}

@MainActor
final class MiniAgentCommandMenuTarget: NSObject {
    static let shared = MiniAgentCommandMenuTarget()

    private override init() {}

    @objc func showMiniCommand(_ sender: Any?) {
        MiniAgentCommandHotkeyController.shared.showFromMenu()
    }
}

@MainActor
private final class MiniAgentCommandController: NSObject, NSTextFieldDelegate {
    static let shared = MiniAgentCommandController()

    private let panel = MiniAgentCommandPanel()
    private let root = NSView()
    private let bubble = NSView()
    private let promptField = MiniCommandTextField()
    private let dictationIndicator = NSImageView()

    private var activeRunCount = 0
    private var nextAgentCursorSerial = 1
    private var isDictating = false
    private var shouldRestoreGlobalMic = false
    private var closeWorkItem: DispatchWorkItem?
    private var followTimer: Timer?
    private var isClosing = false
    private var closeAnimationSerial = 0
    private var placeholderText = "Ask Aspi..."

    private lazy var speechTranscriber = AgentSpeechTranscriber(
        onTranscript: { [weak self] transcript in
            self?.dictationTranscriptChanged(transcript)
        },
        onStatus: { [weak self] status in
            self?.setStatus(status)
        },
        onError: { [weak self] message in
            self?.setStatus(message)
            self?.setDictating(false)
        }
    )

    private override init() {
        super.init()
        configurePanel()
    }

    var isVisible: Bool {
        panel.isVisible
    }

    func show(at cursorPoint: CGPoint) {
        closeWorkItem?.cancel()
        isClosing = false
        closeAnimationSerial += 1
        panel.alphaValue = 1
        bubble.layer?.removeAnimation(forKey: "liquidClose")
        bubble.layer?.opacity = 1
        bubble.layer?.transform = CATransform3DIdentity
        resizePanelToFitContent()
        positionPanel(near: cursorPoint)
        let wasVisible = panel.isVisible
        panel.alphaValue = wasVisible ? 1 : 0
        panel.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKey()
        promptField.selectText(nil)
        configureFieldEditor()
        MiniUserPointerVisibility.keepVisible()
        startFollowingCursor()
        if wasVisible == false {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.14
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().alphaValue = 1
            }
        }
    }

    func closeFromShortcut() {
        close()
    }

    func beginShortcutHoldDictation() {
        if panel.isVisible == false {
            show(at: NSEvent.mouseLocation)
        }
        beginDictation()
    }

    func endShortcutHoldDictation() {
        guard isDictating else { return }
        endDictation(status: "")
    }

    private func configurePanel() {
        panel.contentView = root
        panel.isReleasedWhenClosed = false
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.onEscape = { [weak self] in
            self?.close()
        }

        root.wantsLayer = true
        root.layer?.backgroundColor = NSColor.clear.cgColor

        bubble.translatesAutoresizingMaskIntoConstraints = false
        bubble.wantsLayer = true
        bubble.layer?.cornerRadius = 15
        bubble.layer?.cornerCurve = .continuous
        bubble.layer?.masksToBounds = false
        bubble.layer?.backgroundColor = miniCommandAccent.cgColor
        root.addSubview(bubble)
        root.wantsLayer = true
        applyAmbientFloatingEffect()
        applyFloatingLoop()

        applyPlaceholderText()
        promptField.isBezeled = false
        promptField.isBordered = false
        promptField.drawsBackground = false
        promptField.focusRingType = .none
        promptField.font = .systemFont(ofSize: 14, weight: .medium)
        promptField.textColor = .white
        promptField.delegate = self
        promptField.target = self
        promptField.action = #selector(submit)
        promptField.cell?.sendsActionOnEndEditing = false
        promptField.cell?.lineBreakMode = .byTruncatingTail
        promptField.cell?.usesSingleLineMode = true
        promptField.onEscape = { [weak self] in
            self?.close()
        }

        dictationIndicator.image = NSImage(systemSymbolName: "mic.fill", accessibilityDescription: "Dictating")
        dictationIndicator.contentTintColor = .white
        dictationIndicator.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 13, weight: .semibold)
        dictationIndicator.isHidden = true
        dictationIndicator.setContentHuggingPriority(.required, for: .horizontal)

        let row = NSStackView(views: [dictationIndicator, promptField])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 8
        row.edgeInsets = NSEdgeInsets(top: 3, left: 12, bottom: 0, right: 12)
        row.translatesAutoresizingMaskIntoConstraints = false
        bubble.addSubview(row)

        NSLayoutConstraint.activate([
            bubble.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: MiniCommandLayout.glowInset),
            bubble.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -MiniCommandLayout.glowInset),
            bubble.topAnchor.constraint(equalTo: root.topAnchor, constant: MiniCommandLayout.glowInset),
            bubble.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -MiniCommandLayout.glowInset),
            row.leadingAnchor.constraint(equalTo: bubble.leadingAnchor),
            row.trailingAnchor.constraint(equalTo: bubble.trailingAnchor),
            row.topAnchor.constraint(equalTo: bubble.topAnchor),
            row.bottomAnchor.constraint(equalTo: bubble.bottomAnchor),
            dictationIndicator.widthAnchor.constraint(equalToConstant: 18),
            dictationIndicator.heightAnchor.constraint(equalToConstant: 22),
            promptField.heightAnchor.constraint(greaterThanOrEqualToConstant: 22),
        ])

        panel.setFrame(NSRect(origin: .zero, size: desiredPanelSize()), display: false)
    }

    private func applyAmbientFloatingEffect() {
        let layer = bubble.layer
        layer?.borderWidth = 0
        layer?.shadowColor = miniCommandAccent.cgColor
        layer?.shadowOpacity = 0.18
        layer?.shadowRadius = 13
        layer?.shadowOffset = CGSize(width: 0, height: 0)

        let opacityPulse = CABasicAnimation(keyPath: "shadowOpacity")
        opacityPulse.fromValue = 0.14
        opacityPulse.toValue = 0.26

        let radiusPulse = CABasicAnimation(keyPath: "shadowRadius")
        radiusPulse.fromValue = 11
        radiusPulse.toValue = 16

        let glow = CAAnimationGroup()
        glow.animations = [opacityPulse, radiusPulse]
        glow.duration = 2.2
        glow.autoreverses = true
        glow.repeatCount = .infinity
        glow.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        layer?.add(glow, forKey: "ambientGlow")
    }

    private func applyFloatingLoop() {
        let float = CABasicAnimation(keyPath: "transform.translation.y")
        float.fromValue = -1.5
        float.toValue = 2.0
        float.duration = 2.6
        float.autoreverses = true
        float.repeatCount = .infinity
        float.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        bubble.layer?.add(float, forKey: "ambientFloat")
    }

    private var miniCommandAccent: NSColor {
        NSColor.presenceCursorColor(hex: AppBranding.primaryAccentHex)
    }

    private func applyPlaceholderText() {
        promptField.placeholderAttributedString = NSAttributedString(
            string: placeholderText,
            attributes: [
                .foregroundColor: NSColor.white.withAlphaComponent(0.72),
                .font: NSFont.systemFont(ofSize: 14, weight: .medium),
            ]
        )
    }

    private func startFollowingCursor() {
        guard followTimer == nil else { return }
        let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.followCursor()
            }
        }
        followTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func stopFollowingCursor() {
        followTimer?.invalidate()
        followTimer = nil
    }

    private func followCursor() {
        guard panel.isVisible else {
            stopFollowingCursor()
            return
        }
        positionPanel(near: NSEvent.mouseLocation)
    }

    private func resizePanelToFitContent() {
        let size = desiredPanelSize()
        guard abs(panel.frame.width - size.width) > 0.5 ||
            abs(panel.frame.height - size.height) > 0.5 else {
            return
        }
        panel.setFrame(NSRect(origin: panel.frame.origin, size: size), display: true)
    }

    private func desiredPanelSize() -> CGSize {
        CGSize(
            width: desiredBubbleWidth() + MiniCommandLayout.glowInset * 2,
            height: MiniCommandLayout.bubbleHeight + MiniCommandLayout.glowInset * 2
        )
    }

    private func desiredBubbleWidth() -> CGFloat {
        let text = promptField.stringValue.isEmpty ? placeholderText : promptField.stringValue
        let font = promptField.font ?? .systemFont(ofSize: 14, weight: .medium)
        let textWidth = ceil((text as NSString).size(withAttributes: [.font: font]).width)
        let iconWidth = dictationIndicator.isHidden ? 0 : MiniCommandLayout.dictationWidth + MiniCommandLayout.rowSpacing
        let contentWidth = textWidth + MiniCommandLayout.textHorizontalPadding + iconWidth
        return min(max(contentWidth, MiniCommandLayout.minBubbleWidth), MiniCommandLayout.maxBubbleWidth)
    }

    private func positionPanel(near cursorPoint: CGPoint) {
        resizePanelToFitContent()
        let size = panel.frame.size
        let desired = CGPoint(
            x: cursorPoint.x - MiniCommandLayout.glowInset + 4,
            y: cursorPoint.y - size.height + 8
        )
        let screen = DesktopGeometry.screenContaining(point: cursorPoint) ?? NSScreen.main ?? NSScreen.screens.first
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let origin = CGPoint(
            x: min(max(desired.x, visible.minX + 10), visible.maxX - size.width - 10),
            y: min(max(desired.y, visible.minY + 10), visible.maxY - size.height - 10)
        )
        panel.setFrameOrigin(origin)
    }

    @objc private func submit() {
        let prompt = promptField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard prompt.isEmpty == false else { return }
        if isDictating {
            endDictation(status: "Running command")
        }

        beginConcurrentRun()
        setStatus("Running...")
        updateEnabledState()

        if AgentPromptClassifier.classify(prompt) == .answer {
            promptField.stringValue = ""
            AgentAnswerBubbleController.shared.answer(prompt: prompt) { [weak self] result in
                guard let self else { return }
                self.finishConcurrentRun()
                self.updateEnabledState()
                switch result {
                case .completed:
                    self.setStatus("")
                case let .failed(message):
                    self.setStatus(message)
                }
            }
            close()
            return
        }

        let cursor = makeAgentCursorRequest()
        primeAgentCursorBehindInput(cursor: cursor)
        close()

        let selectedWindow = NativeControlSelection.shared.selectedWindowID
        DispatchQueue.global(qos: .userInitiated).async {
            let response = AgentRouteService().run(
                request: AgentRunRequest(
                    prompt: prompt,
                    selectedWindow: selectedWindow,
                    mode: nil,
                    cursor: cursor,
                    maxSteps: nil
                )
            )

            DispatchQueue.main.async {
                self.finishConcurrentRun()
                self.updateEnabledState()
                if AgentPromptClassifier.isDesktopObservationPrompt(prompt) {
                    AgentAnswerBubbleController.shared.present(
                        text: response.ok ? response.summary : "I could not answer that yet: \(response.summary)"
                    )
                }
                if response.suggestedActions.isEmpty == false {
                    AgentFollowUpPanelController.shared.present(
                        actions: response.suggestedActions,
                        completedSummary: response.summary
                    )
                }
                if self.panel.isVisible {
                    self.setStatus(response.ok ? response.summary : "Could not run: \(response.summary)")
                } else {
                    self.setStatus("")
                }
                NotificationCenter.default.post(
                    name: .nativeControlRefreshRequested,
                    object: self,
                    userInfo: [NativeControlRefreshUserInfo.selectFrontmost: true]
                )
                if response.ok {
                    self.scheduleClose()
                }
            }
        }
    }

    private func primeAgentCursorBehindInput(cursor: CursorRequestDTO) {
        guard panel.windowNumber > 0 else { return }
        let cursor = CursorRuntime.resolve(requested: cursor)
        let bubbleFrameInWindow = bubble.convert(bubble.bounds, to: nil)
        let bubbleFrameOnScreen = panel.convertToScreen(bubbleFrameInWindow)
        let startPoint = CGPoint(
            x: bubbleFrameOnScreen.midX,
            y: bubbleFrameOnScreen.midY
        )
        CursorRuntime.primeEntrance(
            from: startPoint,
            attachedWindowNumber: panel.windowNumber,
            cursorID: cursor.id
        )
    }

    private func makeAgentCursorRequest() -> CursorRequestDTO {
        let serial = nextAgentCursorSerial
        nextAgentCursorSerial += 1
        let suffix = UUID().uuidString
            .replacingOccurrences(of: "-", with: "")
            .prefix(8)
        return CursorRequestDTO(
            id: "aspi-mini-\(serial)-\(suffix)",
            name: AppBranding.name,
            color: AppBranding.cursorAccentHex(forSerial: serial)
        )
    }

    private func beginConcurrentRun() {
        activeRunCount += 1
    }

    private func finishConcurrentRun() {
        activeRunCount = max(0, activeRunCount - 1)
        if activeRunCount == 0 {
            nextAgentCursorSerial = 1
        }
    }

    private func beginDictation() {
        guard isDictating == false else { return }
        shouldRestoreGlobalMic = NativeAgentMicrophoneState.shared.isEnabled
        if shouldRestoreGlobalMic {
            NativeAgentMicrophoneState.shared.setEnabled(false)
        }
        setDictating(true)
        setStatus("Listening...")
        speechTranscriber.start()
    }

    private func endDictation(status: String) {
        speechTranscriber.stop()
        setDictating(false)
        setStatus(status)
        if shouldRestoreGlobalMic {
            NativeAgentMicrophoneState.shared.setEnabled(true)
        }
        shouldRestoreGlobalMic = false
        panel.makeFirstResponder(promptField)
    }

    private func dictationTranscriptChanged(_ transcript: String) {
        let prompt = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard prompt.isEmpty == false else { return }
        promptField.stringValue = prompt
        updateEnabledState()
        resizePanelToFitContent()
    }

    private func setDictating(_ dictating: Bool) {
        isDictating = dictating
        dictationIndicator.isHidden = dictating == false
        dictationIndicator.alphaValue = dictating ? 1 : 0
        resizePanelToFitContent()
    }

    private func setStatus(_ status: String) {
        placeholderText = status.isEmpty ? "Ask Aspi..." : status
        applyPlaceholderText()
        promptField.toolTip = status.isEmpty ? nil : status
        resizePanelToFitContent()
    }

    private func updateEnabledState() {
        promptField.isEnabled = true
        promptField.alphaValue = 1
    }

    private func scheduleClose() {
        closeWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                self?.close()
            }
        }
        closeWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.85, execute: workItem)
    }

    private func close() {
        closeWorkItem?.cancel()
        if isDictating {
            endDictation(status: "")
        }
        stopFollowingCursor()
        guard panel.isVisible, isClosing == false else {
            resetAfterClose()
            return
        }

        isClosing = true
        closeAnimationSerial += 1
        let serial = closeAnimationSerial
        bubble.layer?.removeAnimation(forKey: "liquidClose")

        let scaleX = CABasicAnimation(keyPath: "transform.scale.x")
        scaleX.fromValue = 1
        scaleX.toValue = 0.82

        let scaleY = CABasicAnimation(keyPath: "transform.scale.y")
        scaleY.fromValue = 1
        scaleY.toValue = 0.34

        let opacity = CABasicAnimation(keyPath: "opacity")
        opacity.fromValue = 1
        opacity.toValue = 0

        let drift = CABasicAnimation(keyPath: "transform.translation.y")
        drift.fromValue = 0
        drift.toValue = -4

        let liquid = CAAnimationGroup()
        liquid.animations = [scaleX, scaleY, opacity, drift]
        liquid.duration = 0.24
        liquid.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 0.95, 0.24, 1)
        liquid.fillMode = .forwards
        liquid.isRemovedOnCompletion = false

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            Task { @MainActor in
                guard self?.closeAnimationSerial == serial else { return }
                self?.resetAfterClose()
            }
        }
        bubble.layer?.add(liquid, forKey: "liquidClose")
        CATransaction.commit()

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.22
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            panel.animator().alphaValue = 0
        }
    }

    private func resetAfterClose() {
        promptField.stringValue = ""
        setStatus("")
        bubble.layer?.removeAnimation(forKey: "liquidClose")
        bubble.layer?.opacity = 1
        bubble.layer?.transform = CATransform3DIdentity
        panel.alphaValue = 1
        panel.orderOut(nil)
        isClosing = false
    }

    func controlTextDidChange(_ obj: Notification) {
        updateEnabledState()
        resizePanelToFitContent()
        MiniUserPointerVisibility.keepVisible()
    }

    func controlTextDidBeginEditing(_ obj: Notification) {
        configureFieldEditor(obj.userInfo?["NSFieldEditor"] as? NSTextView)
        MiniUserPointerVisibility.keepVisible()
    }

    private func configureFieldEditor(_ editor: NSTextView? = nil) {
        let textView = editor ?? promptField.currentEditor() as? NSTextView
        textView?.insertionPointColor = .white
        MiniUserPointerVisibility.keepVisible()
    }
}

private enum MiniUserPointerVisibility {
    static func keepVisible() {
        NSCursor.setHiddenUntilMouseMoves(false)
        DispatchQueue.main.async {
            NSCursor.setHiddenUntilMouseMoves(false)
        }
    }
}

private enum MiniCommandLayout {
    static let glowInset: CGFloat = 28
    static let bubbleHeight: CGFloat = 32
    static let minBubbleWidth: CGFloat = 106
    static let maxBubbleWidth: CGFloat = 520
    static let textHorizontalPadding: CGFloat = 24
    static let rowSpacing: CGFloat = 8
    static let dictationWidth: CGFloat = 18
}

private final class MiniAgentCommandPanel: NSPanel {
    var onEscape: (() -> Void)?

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 430, height: 68),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        onEscape?()
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {
            onEscape?()
            return
        }
        MiniUserPointerVisibility.keepVisible()
        super.keyDown(with: event)
        MiniUserPointerVisibility.keepVisible()
    }
}

private final class MiniCommandTextField: NSTextField {
    var onEscape: (() -> Void)?

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {
            onEscape?()
            return
        }
        MiniUserPointerVisibility.keepVisible()
        super.keyDown(with: event)
        MiniUserPointerVisibility.keepVisible()
    }
}
