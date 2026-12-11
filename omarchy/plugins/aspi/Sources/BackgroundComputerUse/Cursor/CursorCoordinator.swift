import AppKit
import QuartzCore

private struct CursorFollowerPoint {
    var position: CGPoint
    var velocity: CGVector = .zero
    var history: [CGPoint]
}

private final class CursorSessionState {
    let id: String
    var visible = false
    var visibilityAlpha: CGFloat = 0
    var lastActivityAt: TimeInterval
    var attachedWindowNumber: Int?
    var attachedWindowLevelRawValue = NSWindow.Level.normal.rawValue
    var labelText: String
    var colorHex: String

    var position = CGPoint.zero
    var angle: CGFloat = CursorMotionConstants.arrowHomeAngle
    var angleVelocity: CGFloat = 0
    var forcedFacingAngle: CGFloat?
    var scale: CGFloat = 1
    var scaleVelocity: CGFloat = 0
    var alpha: CGFloat = 1
    var currentMotion: CursorMotionPlan?
    var glyph: CursorGlyph = .arrow
    var previousGlyph: CursorGlyph?
    var morphStartedAt: TimeInterval = 0
    var morphDuration: TimeInterval = CursorActionTimings.defaults.morphDurationMilliseconds / 1000
    var isPressed = false
    var releaseUntil: TimeInterval?
    var releaseExitPending = false
    var releaseExitInProgress = false
    var agentRunRetainCount = 0
    var thinkingRetainCount = 0
    var thinkingStartedAt: TimeInterval = 0
    var thinkingFloatOffsetX: CGFloat = 0
    var thinkingFloatOffsetY: CGFloat = 0
    var thinkingFollowsPointer = false
    var thinkingSoftFadeIn = false
    var statusLabelText: String?
    var statusLabelExpiresAt: TimeInterval?
    var loaderRetainCount = 0
    var glyphBeforeLoader: CursorGlyph?
    var loaderStartedAt: TimeInterval = 0
    var loaderFloatOffsetX: CGFloat = 0
    var loaderFloatOffsetY: CGFloat = 0
    var loaderFollowsPointer = false
    var loaderSoftFadeIn = false
    var agentRunInitialLoaderAnchored = false
    var primedEntrance = false
    var labelAlpha: CGFloat = 1
    var labelAlphaVelocity: CGFloat = 0
    var labelScale: CGFloat = 1
    var labelScaleVelocity: CGFloat = 0
    var caretPhase: CGFloat = 0
    var isTyping = false
    var caretStart: TimeInterval = 0
    var actionInProgress = false
    var followers: [CursorFollowerPoint] = []
    var effects: [CursorVisualEffect] = []
    var idleSeed = CGFloat.random(in: 0..<1000)
    var idleBreathOffsetX: CGFloat = 0
    var idleBreathOffsetY: CGFloat = 0
    var scrollStreakEnabledUntil: TimeInterval = 0
    var scrollStreakAxis: CursorScrollAxis = .vertical
    var scrollStreakDirection: CursorScrollDirection = .positive
    var scrollStreakColor: NSColor = .white
    var scrollStreakOrigin = CGPoint.zero
    var acquireGlowEmitted = false
    var anticipationTilt: CGFloat = 0
    var nextMotionEntersFromEdge = false

    init(descriptor: CursorSessionDescriptor, now: TimeInterval) {
        id = descriptor.id
        labelText = descriptor.name
        colorHex = descriptor.colorHex
        lastActivityAt = now
    }

    var hasPosition: Bool {
        followers.isEmpty == false
    }

    var baseColor: NSColor {
        NSColor.presenceCursorColor(hex: colorHex)
    }

    var accent: CursorAccentPalette {
        CursorAccentPalette.derive(from: baseColor)
    }

    var pivotLocal: CGPoint {
        CursorPivotKind.tip.pathPoint
    }

    func responseDTO(reused: Bool) -> CursorResponseDTO {
        CursorResponseDTO(
            id: id,
            name: labelText,
            color: colorHex,
            reused: reused
        )
    }
}

private struct CursorOverlayKey: Hashable {
    let cursorID: String
    let screenID: String
}

private enum CursorLoaderLayout {
    static let pointerOffset = CGPoint(x: 26, y: -26)
    static let fadeInDuration: TimeInterval = 0.26
}

private enum CursorThinkingLayout {
    static let pointerOffset = CGPoint(x: 30, y: -30)
    static let fadeInDuration: TimeInterval = 0.28
}

@MainActor
final class CursorCoordinator {
    static let shared = CursorCoordinator()

    private let defaultProfile = CursorProfile.aspi
    private let tuning = CursorMotionTuning.swoopy
    private let timings = CursorActionTimings.defaults

    private var sessionsByID: [String: CursorSessionState] = [:]
    private var overlaysByKey: [CursorOverlayKey: CursorOverlayController] = [:]
    private var screenObservation: NSObjectProtocol?
    private var displayLink: CADisplayLink?
    private var displayLinkProxy: CursorDisplayLinkProxy?
    private var lastTimestamp: TimeInterval?
    private var started = false

    private init() {}

    func startIfNeeded() {
        guard started == false else { return }
        started = true
        synchronizeOverlayControllers()
        observeScreens()
        startDisplayLink()
    }

    func resolveSession(requested: CursorRequestDTO?) -> CursorResponseDTO {
        startIfNeeded()

        let now = CACurrentMediaTime()
        let hasExplicitRequest = requested != nil
        let requestedID = normalizedCursorID(requested?.id)
        let sessionID = requestedID ?? (hasExplicitRequest ? generatedCursorID() : defaultProfile.id)

        if let existing = sessionsByID[sessionID] {
            applyMetadataUpdate(to: existing, requested: requested)
            existing.lastActivityAt = now
            return existing.responseDTO(reused: true)
        }

        let descriptor = CursorSessionDescriptor(
            id: sessionID,
            name: normalizedCursorName(requested?.name) ?? defaultName(for: hasExplicitRequest, sessionID: sessionID),
            colorHex: normalizedCursorHex(requested?.color) ?? defaultColorHex(for: hasExplicitRequest),
            reused: false
        )
        let session = CursorSessionState(descriptor: descriptor, now: now)
        applyMetadataUpdate(to: session, requested: requested)
        sessionsByID[descriptor.id] = session
        return session.responseDTO(reused: false)
    }

    func snap(
        to point: CGPoint,
        attachedWindowNumber: Int,
        cursorID: String,
        pressed: Bool = false
    ) {
        startIfNeeded()
        let session = session(for: cursorID)
        updateAttachment(for: session, windowNumber: attachedWindowNumber)
        session.currentMotion = nil
        cancelCompletionRelease(for: session)
        session.isPressed = pressed
        session.actionInProgress = false
        touchVisibility(session, now: CACurrentMediaTime())
        snapState(session, to: point)
        refreshPresentation()
    }

    @discardableResult
    func move(
        to point: CGPoint,
        attachedWindowNumber: Int,
        cursorID: String,
        duration: TimeInterval,
        pressed: Bool? = nil
    ) -> CursorMotionPlan {
        startIfNeeded()
        let session = session(for: cursorID)
        playMoveSoundIfChangingWindow(session, to: attachedWindowNumber)
        updateAttachment(for: session, windowNumber: attachedWindowNumber)
        cancelCompletionRelease(for: session)
        ensurePosition(for: session, near: point)
        let entrance = consumeEdgeEntranceFlag(for: session)

        if let pressed {
            session.isPressed = pressed
        }
        touchVisibility(session, now: CACurrentMediaTime())

        let plan = startMotion(
            session,
            toTip: point,
            duration: max(duration, 0.001),
            entrance: entrance
        )
        refreshPresentation()
        return plan
    }

    func approach(
        to point: CGPoint,
        attachedWindowNumber: Int,
        cursorID: String,
        pressed: Bool = false
    ) -> TimeInterval {
        startIfNeeded()
        let session = session(for: cursorID)
        playMoveSoundIfChangingWindow(session, to: attachedWindowNumber)
        updateAttachment(for: session, windowNumber: attachedWindowNumber)
        cancelCompletionRelease(for: session)
        ensurePosition(for: session, near: point)
        let entrance = consumeEdgeEntranceFlag(for: session)
        session.isPressed = pressed
        touchVisibility(session, now: CACurrentMediaTime())

        let duration = moveDuration(from: session.position, toTip: point, entrance: entrance)
        _ = startMotion(session, toTip: point, duration: duration, entrance: entrance)
        refreshPresentation()
        return duration
    }

    @discardableResult
    func performPrimaryClick(
        to point: CGPoint,
        attachedWindowNumber: Int,
        cursorID: String
    ) -> TimeInterval {
        let session = prepareActionSession(cursorID: cursorID, attachedWindowNumber: attachedWindowNumber, target: point)
        let duration = moveToTipAndWait(session, point)
        CursorSoundPlayer.shared.play(.click)
        session.isPressed = true
        emit(
            .ripple(origin: point, color: session.accent.fill, maxRadius: 26, thickness: 1.8, lifetime: 0.48, age: 0),
            in: session
        )
        sleepFor(timings.clickPressHoldMilliseconds / 1000)
        session.isPressed = false
        emit(
            .sparkRing(origin: point, color: session.accent.trail, count: 6, lifetime: 0.42, age: 0, rngSeed: UInt64.random(in: 0..<9999)),
            in: session
        )
        endAction(session)
        return duration
    }

    @discardableResult
    func prepareSecondaryAction(
        to point: CGPoint,
        attachedWindowNumber: Int,
        cursorID: String
    ) -> TimeInterval {
        let session = prepareActionSession(cursorID: cursorID, attachedWindowNumber: attachedWindowNumber, target: point)
        let duration = moveToTipAndWait(session, point)
        CursorSoundPlayer.shared.play(.click)
        setGlyph(.arrowWithBadge, for: session)
        sleepFor(timings.secondaryPreRippleMilliseconds / 1000)
        emit(.doubleRipple(origin: point, color: session.accent.fill, lifetime: 0.65, age: 0), in: session)
        return duration
    }

    func finishSecondaryAction(cursorID: String) {
        let session = session(for: cursorID)
        sleepFor(timings.secondaryDwellMilliseconds / 1000)
        endAction(session)
    }

    @discardableResult
    func prepareScroll(
        to point: CGPoint,
        axis: CursorScrollAxis,
        direction: CursorScrollDirection,
        attachedWindowNumber: Int,
        cursorID: String
    ) -> TimeInterval {
        let session = prepareActionSession(cursorID: cursorID, attachedWindowNumber: attachedWindowNumber, target: point)
        let duration = moveToTipAndWait(session, point)
        setGlyph(.chevronPill(axis, direction), for: session)
        session.scrollStreakOrigin = point
        session.scrollStreakAxis = axis
        session.scrollStreakDirection = direction
        session.scrollStreakColor = session.accent.trail
        session.scrollStreakEnabledUntil = CACurrentMediaTime() + timings.scrollStreakMilliseconds / 1000
        touchVisibility(session, now: CACurrentMediaTime())
        refreshPresentation()
        return duration
    }

    func finishScroll(cursorID: String) {
        let session = session(for: cursorID)
        sleepFor(timings.scrollDwellMilliseconds / 1000)
        endAction(session)
    }

    @discardableResult
    func preparePressKey(
        to point: CGPoint,
        label: String,
        attachedWindowNumber: Int,
        cursorID: String
    ) -> TimeInterval {
        let session = prepareActionSession(cursorID: cursorID, attachedWindowNumber: attachedWindowNumber, target: point)
        let duration = moveToTipAndWait(session, point)
        setGlyph(.keycap(label), for: session)
        sleepFor(timings.pressKeyPreBounceMilliseconds / 1000)
        session.isPressed = true
        emit(
            .ripple(
                origin: CGPoint(x: point.x, y: point.y + 6),
                color: session.accent.trail,
                maxRadius: 20,
                thickness: 1.2,
                lifetime: 0.4,
                age: 0
            ),
            in: session
        )
        refreshPresentation()
        return duration
    }

    func finishPressKey(cursorID: String) {
        let session = session(for: cursorID)
        sleepFor(timings.pressKeyHoldMilliseconds / 1000)
        session.isPressed = false
        touchVisibility(session, now: CACurrentMediaTime())
        refreshPresentation()
        sleepFor(timings.pressKeyReleaseMilliseconds / 1000)
        endAction(session)
    }

    @discardableResult
    func prepareSetValue(
        to point: CGPoint,
        attachedWindowNumber: Int,
        cursorID: String
    ) -> TimeInterval {
        let session = prepareActionSession(cursorID: cursorID, attachedWindowNumber: attachedWindowNumber, target: point)
        let duration = moveToTipAndWait(session, point)
        setGlyph(.crosshair, for: session)
        sleepFor(timings.setValuePreRippleMilliseconds / 1000)
        emit(.ripple(origin: point, color: session.accent.fill, maxRadius: 32, thickness: 1.1, lifetime: 0.52, age: 0), in: session)
        emit(.sparkRing(origin: point, color: session.accent.trail, count: 6, lifetime: 0.52, age: 0, rngSeed: UInt64.random(in: 0..<9999)), in: session)
        return duration
    }

    func finishSetValue(cursorID: String) {
        let session = session(for: cursorID)
        sleepFor(timings.setValueDwellMilliseconds / 1000)
        endAction(session)
    }

    @discardableResult
    func prepareTypeText(
        to point: CGPoint,
        attachedWindowNumber: Int,
        cursorID: String
    ) -> TimeInterval {
        let session = prepareActionSession(cursorID: cursorID, attachedWindowNumber: attachedWindowNumber, target: point)
        let duration = moveToTipAndWait(session, point)
        CursorSoundPlayer.shared.play(.type)
        setGlyph(.ibeam, for: session)
        sleepFor(timings.typeArrowToIBeamMilliseconds / 1000)
        setGlyph(.caret, for: session)
        session.isTyping = true
        session.caretStart = CACurrentMediaTime()
        sleepFor(timings.typeIBeamToCaretMilliseconds / 1000)
        return duration
    }

    func finishTypeText(cursorID: String, text: String) {
        let session = session(for: cursorID)
        let accent = session.accent
        for _ in text {
            emit(
                .puff(
                    origin: CGPoint(x: session.position.x + CGFloat.random(in: -2...2), y: session.position.y + 10),
                    drift: CGVector(dx: CGFloat.random(in: -0.3...0.3), dy: 1),
                    color: accent.trail,
                    radius: 2.4,
                    lifetime: 0.5,
                    age: 0
                ),
                in: session
            )
            sleepFor(timings.typeCharacterIntervalMilliseconds / 1000)
        }
        sleepFor(timings.typeTailDwellMilliseconds / 1000)
        session.isTyping = false
        endAction(session)
    }

    func setPressed(_ pressed: Bool, cursorID: String, attachedWindowNumber: Int? = nil) {
        startIfNeeded()
        let session = session(for: cursorID)
        if let attachedWindowNumber {
            updateAttachment(for: session, windowNumber: attachedWindowNumber)
        }
        cancelCompletionRelease(for: session)
        session.isPressed = pressed
        touchVisibility(session, now: CACurrentMediaTime())
        refreshPresentation()
    }

    func track(
        to point: CGPoint,
        attachedWindowNumber: Int,
        cursorID: String,
        pressed: Bool
    ) {
        startIfNeeded()

        let session = session(for: cursorID)
        playMoveSoundIfChangingWindow(session, to: attachedWindowNumber)
        updateAttachment(for: session, windowNumber: attachedWindowNumber)
        cancelCompletionRelease(for: session)

        if session.hasPosition == false {
            snapState(session, to: point)
        } else {
            session.position = point
        }

        session.currentMotion = nil
        session.isPressed = pressed
        touchVisibility(session, now: CACurrentMediaTime())
        refreshPresentation()
    }

    func setFacingAngle(_ angle: CGFloat?, cursorID: String) {
        startIfNeeded()
        let session = session(for: cursorID)
        session.forcedFacingAngle = angle
        if angle != nil {
            touchVisibility(session, now: CACurrentMediaTime())
        }
        refreshPresentation()
    }

    func release(cursorID: String, afterHold hold: TimeInterval = CursorPresenceTiming.completionHoldDuration) {
        startIfNeeded()
        let session = session(for: cursorID)
        scheduleCompletionRelease(for: session, afterHold: hold)
        refreshPresentation()
    }

    func beginAgentRun(cursorID: String) {
        startIfNeeded()
        let session = session(for: cursorID)
        if session.agentRunRetainCount == 0 {
            session.agentRunInitialLoaderAnchored = false
        }
        session.agentRunRetainCount += 1
        cancelCompletionRelease(for: session)
        refreshPresentation()
    }

    func finishAgentRun(cursorID: String, afterHold hold: TimeInterval = CursorPresenceTiming.completionHoldDuration) {
        startIfNeeded()
        let session = session(for: cursorID)
        let now = CACurrentMediaTime()
        session.agentRunRetainCount = max(0, session.agentRunRetainCount - 1)
        if session.agentRunRetainCount == 0 {
            session.agentRunInitialLoaderAnchored = false
            clearThinkingStatus(for: session)
        }
        endLoader(for: session)
        guard session.agentRunRetainCount == 0, session.hasPosition else {
            refreshPresentation()
            return
        }
        let statusHold = session.statusLabelExpiresAt.map { max(hold, $0 - now) } ?? hold
        scheduleCompletionRelease(for: session, afterHold: statusHold)
        refreshPresentation()
    }

    func beginLoader(cursorID: String) {
        startIfNeeded()
        let session = session(for: cursorID)
        beginLoader(for: session)
        refreshPresentation()
    }

    func endLoader(cursorID: String) {
        startIfNeeded()
        let session = session(for: cursorID)
        endLoader(for: session)
        refreshPresentation()
    }

    func beginThinkingStatus(cursorID: String, label: String) {
        startIfNeeded()
        let session = session(for: cursorID)
        beginThinkingStatus(for: session, label: label)
        refreshPresentation()
    }

    func updateStatusLabel(cursorID: String, label: String?) {
        startIfNeeded()
        let session = session(for: cursorID)
        session.statusLabelText = normalizedStatusLabel(label)
        session.statusLabelExpiresAt = nil
        if session.statusLabelText != nil {
            anchorStatusLabelIfNeeded(for: session)
            if session.hasPosition {
                touchVisibility(session, now: CACurrentMediaTime())
            }
        }
        refreshPresentation()
    }

    func showFailureStatus(cursorID: String, label: String, hold: TimeInterval) {
        startIfNeeded()
        let session = session(for: cursorID)
        showFailureStatus(for: session, label: label, hold: hold)
        refreshPresentation()
    }

    func endThinkingStatus(cursorID: String) {
        startIfNeeded()
        let session = session(for: cursorID)
        endThinkingStatus(for: session)
        refreshPresentation()
    }

    func primeEntrance(
        from point: CGPoint,
        attachedWindowNumber: Int,
        cursorID: String
    ) {
        startIfNeeded()
        let session = session(for: cursorID)
        updateAttachment(for: session, windowNumber: attachedWindowNumber)
        cancelCompletionRelease(for: session)
        snapState(session, to: point)
        session.primedEntrance = true
        session.visible = false
        session.visibilityAlpha = 0
        session.isPressed = false
        session.actionInProgress = false
        session.lastActivityAt = CACurrentMediaTime()
        refreshPresentation()
    }

    func snapshots(forWindowNumber windowNumber: Int) -> [CursorSnapshot] {
        startIfNeeded()

        return sessionsByID.values
            .filter { session in
                session.attachedWindowNumber == windowNumber && session.visibilityAlpha > 0.01
            }
            .sorted { $0.id < $1.id }
            .map(snapshot(for:))
    }

    func isMotionSettled(cursorID: String) -> Bool {
        startIfNeeded()
        return session(for: cursorID).currentMotion == nil
    }

    func currentPosition(cursorID: String) -> CGPoint? {
        startIfNeeded()
        guard let session = sessionsByID[cursorID],
              session.hasPosition,
              session.visible,
              session.visibilityAlpha > 0.01 else {
            return nil
        }
        return session.position
    }

    fileprivate func displayLinkTick(_ link: CADisplayLink) {
        let now = CACurrentMediaTime()
        let dt = CGFloat(min(max(now - (lastTimestamp ?? now), 1.0 / 240.0), 1.0 / 24.0))
        lastTimestamp = now

        purgeExpiredSessions(now: now)

        for session in sessionsByID.values {
            advance(session, now: now, dt: dt)
        }

        refreshPresentation()
    }

    private func session(for cursorID: String) -> CursorSessionState {
        if let session = sessionsByID[cursorID] {
            return session
        }

        let descriptor = CursorSessionDescriptor(
            id: defaultProfile.id,
            name: defaultProfile.name,
            colorHex: defaultProfile.colorHex,
            reused: false
        )
        let session = CursorSessionState(descriptor: descriptor, now: CACurrentMediaTime())
        sessionsByID[descriptor.id] = session
        return session
    }

    private func applyMetadataUpdate(to session: CursorSessionState, requested: CursorRequestDTO?) {
        if let name = normalizedCursorName(requested?.name) {
            session.labelText = name
        }
        if let colorHex = normalizedCursorHex(requested?.color) {
            session.colorHex = colorHex
        }
    }

    private func defaultName(for hasExplicitRequest: Bool, sessionID: String) -> String {
        if hasExplicitRequest == false || sessionID == defaultProfile.id {
            return defaultProfile.name
        }
        return "Cursor"
    }

    private func defaultColorHex(for hasExplicitRequest: Bool) -> String {
        if hasExplicitRequest == false {
            return defaultProfile.colorHex
        }
        return defaultProfile.colorHex
    }

    private func generatedCursorID() -> String {
        let suffix = UUID().uuidString
            .replacingOccurrences(of: "-", with: "")
            .prefix(12)
        return "cur_\(suffix)"
    }

    private func updateAttachment(for session: CursorSessionState, windowNumber: Int) {
        session.attachedWindowNumber = windowNumber
        session.attachedWindowLevelRawValue = windowLevelRawValue(for: windowNumber)
    }

    private func playMoveSoundIfChangingWindow(_ session: CursorSessionState, to windowNumber: Int) {
        guard session.attachedWindowNumber != windowNumber else { return }
        CursorSoundPlayer.shared.play(.move)
    }

    private func prepareActionSession(
        cursorID: String,
        attachedWindowNumber: Int,
        target: CGPoint
    ) -> CursorSessionState {
        startIfNeeded()
        let session = session(for: cursorID)
        playMoveSoundIfChangingWindow(session, to: attachedWindowNumber)
        updateAttachment(for: session, windowNumber: attachedWindowNumber)
        ensurePosition(for: session, near: target)
        session.actionInProgress = true
        cancelCompletionRelease(for: session)
        session.isPressed = false
        session.isTyping = false
        setGlyph(.arrow, for: session)
        touchVisibility(session, now: CACurrentMediaTime())
        refreshPresentation()
        return session
    }

    private func endAction(_ session: CursorSessionState) {
        session.isPressed = false
        session.isTyping = false
        session.scrollStreakEnabledUntil = 0
        setGlyph(.arrow, for: session)
        session.actionInProgress = false
        scheduleCompletionRelease(for: session, afterHold: CursorPresenceTiming.completionHoldDuration)
        refreshPresentation()
    }

    private func setGlyph(_ glyph: CursorGlyph, for session: CursorSessionState) {
        guard glyph != session.glyph else { return }
        session.previousGlyph = session.glyph
        session.glyph = glyph
        session.morphStartedAt = CACurrentMediaTime()
        session.morphDuration = timings.morphDurationMilliseconds / 1000
    }

    private func emit(_ effect: CursorVisualEffect, in session: CursorSessionState) {
        session.effects.append(effect)
        touchVisibility(session, now: CACurrentMediaTime())
        refreshPresentation()
    }

    private func ensurePosition(for session: CursorSessionState, near point: CGPoint) {
        if session.primedEntrance {
            session.primedEntrance = false
            touchVisibility(session, now: CACurrentMediaTime())
            return
        }

        guard session.hasPosition == false || session.visible == false || session.visibilityAlpha <= 0.01 else { return }
        let initial = initialPoint(for: point, session: session)
        snapState(session, to: initial.point)
        session.nextMotionEntersFromEdge = initial.entersFromEdge
    }

    private func snapState(_ session: CursorSessionState, to point: CGPoint) {
        session.position = point
        session.angle = CursorMotionConstants.arrowHomeAngle
        session.angleVelocity = 0
        session.forcedFacingAngle = nil
        session.scale = 1
        session.scaleVelocity = 0
        session.alpha = 1
        session.currentMotion = nil
        session.acquireGlowEmitted = false
        session.anticipationTilt = 0
        session.primedEntrance = false
        session.followers = (0..<CursorMotionConstants.followerCount).map { _ in
            CursorFollowerPoint(
                position: point,
                velocity: .zero,
                history: Array(repeating: point, count: CursorMotionConstants.trailHistoryLength)
            )
        }
    }

    private func startMotion(
        _ session: CursorSessionState,
        toTip tipTarget: CGPoint,
        duration: TimeInterval,
        entrance: Bool
    ) -> CursorMotionPlan {
        let pivotTarget = pivotTarget(forTip: tipTarget, session: session)
        let plan = CursorMotionPlanner.plan(
            from: session.position,
            to: pivotTarget,
            tuning: tuning,
            now: CACurrentMediaTime(),
            entrance: entrance,
            forcedDuration: duration
        )
        session.currentMotion = plan
        session.acquireGlowEmitted = false
        session.anticipationTilt = 0
        return plan
    }

    private func cancelCompletionRelease(for session: CursorSessionState) {
        session.releaseUntil = nil
        session.releaseExitPending = false
        session.releaseExitInProgress = false
    }

    private func scheduleCompletionRelease(for session: CursorSessionState, afterHold hold: TimeInterval) {
        guard session.agentRunRetainCount == 0,
              session.thinkingRetainCount == 0,
              session.loaderRetainCount == 0 else {
            session.releaseUntil = nil
            session.releaseExitPending = false
            session.releaseExitInProgress = false
            session.isPressed = false
            session.actionInProgress = false
            if session.hasPosition {
                touchVisibility(session, now: CACurrentMediaTime())
            }
            return
        }
        let now = CACurrentMediaTime()
        session.releaseUntil = now + max(hold, 0)
        session.releaseExitPending = true
        session.releaseExitInProgress = false
        session.isPressed = false
        touchVisibility(session, now: now)
    }

    private func beginThinkingStatus(for session: CursorSessionState, label: String) {
        let now = CACurrentMediaTime()
        if session.thinkingRetainCount == 0 {
            session.thinkingStartedAt = now
            session.thinkingFloatOffsetX = 0
            session.thinkingFloatOffsetY = 0
            session.thinkingFollowsPointer = shouldAnchorInitialThinkingToPointer(session)
            if session.thinkingFollowsPointer {
                if let windowNumber = preferredLoaderAttachmentWindowNumber() {
                    updateAttachment(for: session, windowNumber: windowNumber)
                }
                let pointerOffset = CursorThinkingLayout.pointerOffset
                session.thinkingFloatOffsetX = -pointerOffset.x
                session.thinkingFloatOffsetY = -pointerOffset.y
                snapState(session, to: NSEvent.mouseLocation)
                session.visible = true
                session.visibilityAlpha = 0
                session.thinkingSoftFadeIn = true
                session.agentRunInitialLoaderAnchored = true
            } else if session.hasPosition == false {
                if let windowNumber = preferredLoaderAttachmentWindowNumber() {
                    updateAttachment(for: session, windowNumber: windowNumber)
                }
                snapState(session, to: NSEvent.mouseLocation)
                session.thinkingSoftFadeIn = true
                session.visible = true
                session.visibilityAlpha = 0
            } else {
                session.thinkingSoftFadeIn = false
            }
            session.isPressed = false
            session.isTyping = false
            session.actionInProgress = false
            session.scrollStreakEnabledUntil = 0
            cancelCompletionRelease(for: session)
            setGlyph(.arrow, for: session)
            session.previousGlyph = nil
        }
        session.statusLabelText = normalizedStatusLabel(label) ?? "Thinking..."
        session.thinkingRetainCount += 1
        if session.hasPosition, session.thinkingSoftFadeIn == false {
            touchVisibility(session, now: now)
        }
    }

    private func endThinkingStatus(for session: CursorSessionState) {
        guard session.thinkingRetainCount > 0 else { return }
        session.thinkingRetainCount = max(0, session.thinkingRetainCount - 1)
        guard session.thinkingRetainCount == 0 else { return }

        session.thinkingFollowsPointer = false
        session.thinkingSoftFadeIn = false
        session.thinkingFloatOffsetX = 0
        session.thinkingFloatOffsetY = 0
        if session.statusLabelExpiresAt == nil {
            session.statusLabelText = nil
        }
        if session.hasPosition {
            touchVisibility(session, now: CACurrentMediaTime())
        }
    }

    private func clearThinkingStatus(for session: CursorSessionState) {
        session.thinkingRetainCount = 0
        session.thinkingFollowsPointer = false
        session.thinkingSoftFadeIn = false
        session.thinkingFloatOffsetX = 0
        session.thinkingFloatOffsetY = 0
        if session.statusLabelExpiresAt == nil {
            session.statusLabelText = nil
        }
    }

    private func showFailureStatus(for session: CursorSessionState, label: String, hold: TimeInterval) {
        let now = CACurrentMediaTime()
        session.statusLabelText = failureStatusLabel(label)
        session.statusLabelExpiresAt = now + max(hold, 1.5)
        session.thinkingRetainCount = 0
        session.thinkingFollowsPointer = false
        session.thinkingSoftFadeIn = false
        session.thinkingFloatOffsetX = 0
        session.thinkingFloatOffsetY = 0
        session.loaderRetainCount = 0
        session.loaderFollowsPointer = false
        session.loaderSoftFadeIn = false
        session.loaderFloatOffsetX = 0
        session.loaderFloatOffsetY = 0
        session.glyphBeforeLoader = nil
        session.isPressed = false
        session.isTyping = false
        session.actionInProgress = false
        session.scrollStreakEnabledUntil = 0
        setGlyph(.arrow, for: session)
        if session.hasPosition == false {
            if let windowNumber = preferredLoaderAttachmentWindowNumber() {
                updateAttachment(for: session, windowNumber: windowNumber)
            }
            snapState(session, to: NSEvent.mouseLocation)
        }
        touchVisibility(session, now: now)
    }

    private func failureStatusLabel(_ raw: String) -> String {
        let trimmed = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        let message = trimmed.isEmpty ? "I couldn't finish that." : trimmed
        if message.count <= 90 {
            return message
        }
        let end = message.index(message.startIndex, offsetBy: 87)
        return String(message[..<end]) + "..."
    }

    private func shouldAnchorInitialThinkingToPointer(_ session: CursorSessionState) -> Bool {
        session.agentRunRetainCount > 0 &&
            session.agentRunInitialLoaderAnchored == false &&
            session.currentMotion == nil &&
            session.actionInProgress == false
    }

    private func normalizedStatusLabel(_ label: String?) -> String? {
        guard let value = label?.trimmingCharacters(in: .whitespacesAndNewlines), value.isEmpty == false else {
            return nil
        }
        return value
    }

    private func anchorStatusLabelIfNeeded(for session: CursorSessionState) {
        guard session.hasPosition == false || session.visible == false || session.visibilityAlpha <= 0.01 else {
            return
        }
        if let windowNumber = preferredLoaderAttachmentWindowNumber() {
            updateAttachment(for: session, windowNumber: windowNumber)
        }
        snapState(session, to: NSEvent.mouseLocation)
        session.primedEntrance = false
        session.agentRunInitialLoaderAnchored = true
    }

    private func beginLoader(for session: CursorSessionState) {
        let now = CACurrentMediaTime()
        if session.loaderRetainCount == 0 {
            session.glyphBeforeLoader = session.glyph == .spinner ? .arrow : session.glyph
            session.loaderStartedAt = now
            session.loaderFloatOffsetX = 0
            session.loaderFloatOffsetY = 0
            session.loaderFollowsPointer = shouldAnchorInitialLoaderToPointer(session)
            if session.loaderFollowsPointer {
                if let windowNumber = preferredLoaderAttachmentWindowNumber() {
                    updateAttachment(for: session, windowNumber: windowNumber)
                }
                let pointerOffset = CursorLoaderLayout.pointerOffset
                session.loaderFloatOffsetX = -pointerOffset.x
                session.loaderFloatOffsetY = -pointerOffset.y
                snapState(session, to: NSEvent.mouseLocation)
                session.primedEntrance = false
                session.agentRunInitialLoaderAnchored = true
                session.loaderSoftFadeIn = true
                session.visible = true
                session.visibilityAlpha = 0
                session.lastActivityAt = now
            } else {
                session.loaderSoftFadeIn = false
            }
            session.isPressed = false
            session.isTyping = false
            session.actionInProgress = false
            session.scrollStreakEnabledUntil = 0
            cancelCompletionRelease(for: session)
            setGlyph(.spinner, for: session)
            session.previousGlyph = nil
        }
        session.loaderRetainCount += 1
        if session.hasPosition, session.loaderSoftFadeIn == false {
            touchVisibility(session, now: now)
        }
    }

    private func endLoader(for session: CursorSessionState) {
        guard session.loaderRetainCount > 0 else { return }
        session.loaderRetainCount = max(0, session.loaderRetainCount - 1)
        guard session.loaderRetainCount == 0 else { return }

        let restored = session.glyphBeforeLoader ?? .arrow
        session.glyphBeforeLoader = nil
        if session.loaderFollowsPointer {
            session.position = pointerLoaderAnchorPoint()
        } else {
            session.position = CGPoint(
                x: session.position.x - session.loaderFloatOffsetX,
                y: session.position.y - session.loaderFloatOffsetY
            )
        }
        session.loaderFollowsPointer = false
        session.loaderSoftFadeIn = false
        session.loaderFloatOffsetX = 0
        session.loaderFloatOffsetY = 0
        if session.glyph == .spinner {
            setGlyph(restored, for: session)
        }
        if session.hasPosition {
            touchVisibility(session, now: CACurrentMediaTime())
        }
    }

    private func shouldAnchorInitialLoaderToPointer(_ session: CursorSessionState) -> Bool {
        session.agentRunRetainCount > 0 &&
            session.agentRunInitialLoaderAnchored == false &&
            session.currentMotion == nil &&
            session.actionInProgress == false
    }

    private func pointerLoaderAnchorPoint() -> CGPoint {
        let mouse = NSEvent.mouseLocation
        let offset = CursorLoaderLayout.pointerOffset
        return CGPoint(x: mouse.x + offset.x, y: mouse.y + offset.y)
    }

    private func preferredLoaderAttachmentWindowNumber() -> Int? {
        let visibleWindows = NSApp.windows.filter {
            $0.isVisible && $0.windowNumber > 0 && $0.ignoresMouseEvents == false
        }
        return NSApp.keyWindow?.windowNumber ??
            NSApp.mainWindow?.windowNumber ??
            visibleWindows.first(where: { $0.level == .floating })?.windowNumber ??
            visibleWindows.first?.windowNumber
    }

    private func beginCompletionExit(for session: CursorSessionState, now: TimeInterval) {
        session.releaseExitPending = false
        session.releaseExitInProgress = true
        session.actionInProgress = false
        session.isTyping = false
        session.isPressed = false
        session.scrollStreakEnabledUntil = 0
        setGlyph(.arrow, for: session)

        guard session.hasPosition else {
            finishCompletionExit(for: session, now: now)
            return
        }

        CursorSoundPlayer.shared.play(.move)
        _ = startMotion(
            session,
            toTip: completionExitTarget(from: session.position),
            duration: CursorPresenceTiming.completionExitDuration,
            entrance: false
        )
        touchVisibility(session, now: now)
    }

    private func completionExitTarget(from point: CGPoint) -> CGPoint {
        let screen = DesktopGeometry.screenContaining(point: point) ?? NSScreen.main ?? NSScreen.screens.first
        let frame = screen?.frame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        return CGPoint(
            x: frame.midX,
            y: frame.minY + CursorPresenceTiming.completionExitBottomInset
        )
    }

    private func finishCompletionExit(for session: CursorSessionState, now: TimeInterval) {
        session.releaseExitInProgress = false
        session.releaseExitPending = false
        session.releaseUntil = nil
        session.statusLabelText = nil
        session.statusLabelExpiresAt = nil
        session.primedEntrance = false
        session.isPressed = false
        session.actionInProgress = false
        session.isTyping = false
        session.effects.removeAll()
        session.visible = false
        session.visibilityAlpha = 0
        session.lastActivityAt = now - CursorPresenceTiming.idleHideDelay - CursorPresenceTiming.fadeOutDuration
    }

    private func moveToTipAndWait(_ session: CursorSessionState, _ tipTarget: CGPoint) -> TimeInterval {
        let entrance = consumeEdgeEntranceFlag(for: session)
        let duration = moveDuration(from: session.position, toTip: tipTarget, entrance: entrance)
        _ = startMotion(session, toTip: tipTarget, duration: duration, entrance: entrance)
        touchVisibility(session, now: CACurrentMediaTime())
        refreshPresentation()
        waitForMotionCompletion(session, timeout: duration + 0.35)
        return duration
    }

    private func waitForMotionCompletion(_ session: CursorSessionState, timeout: TimeInterval) {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if session.currentMotion == nil {
                return
            }
            sleepRunLoop(1.0 / 120.0)
        }
    }

    private func moveDuration(from start: CGPoint, toTip tipTarget: CGPoint, entrance: Bool = false) -> TimeInterval {
        let pivotTarget = pivotTarget(forTip: tipTarget, pivotLocal: CursorPivotKind.tip.pathPoint)
        return MotionPacing.transitDuration(for: start.distance(to: pivotTarget), tuning: tuning, entrance: entrance)
    }

    private func consumeEdgeEntranceFlag(for session: CursorSessionState) -> Bool {
        let entrance = session.nextMotionEntersFromEdge
        session.nextMotionEntersFromEdge = false
        return entrance
    }

    private func pivotTarget(forTip tipTarget: CGPoint, session: CursorSessionState) -> CGPoint {
        pivotTarget(forTip: tipTarget, pivotLocal: session.pivotLocal)
    }

    private func pivotTarget(forTip tipTarget: CGPoint, pivotLocal: CGPoint) -> CGPoint {
        let effectiveAngle = CursorMotionConstants.arrowHomeAngle + CursorMotionConstants.drawAngleOffset
        let c = cos(effectiveAngle)
        let s = sin(effectiveAngle)
        let vx = -pivotLocal.x
        let vy = -pivotLocal.y
        let offset = CGPoint(x: c * vx - s * vy, y: s * vx + c * vy)
        return CGPoint(x: tipTarget.x - offset.x, y: tipTarget.y - offset.y)
    }

    private func initialPoint(for targetPoint: CGPoint, session: CursorSessionState) -> (point: CGPoint, entersFromEdge: Bool) {
        if session.agentRunRetainCount > 0 {
            return (NSEvent.mouseLocation, false)
        }
        let screen = DesktopGeometry.screenContaining(point: targetPoint) ?? NSScreen.main ?? NSScreen.screens.first
        let frame = screen?.frame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        return (CursorMotionPlanner.edgeEntrancePoint(for: frame), true)
    }

    private func sleepFor(_ seconds: TimeInterval) {
        guard seconds > 0 else { return }
        sleepRunLoop(seconds)
    }

    private func advance(_ session: CursorSessionState, now: TimeInterval, dt: CGFloat) {
        if let plan = session.currentMotion {
            session.position = plan.samplePoint(at: now)
            let targetAngle: CGFloat
            if let forcedFacingAngle = session.forcedFacingAngle {
                targetAngle = forcedFacingAngle
            } else {
                let tangent = plan.sampleTangent(at: now, lookAhead: CursorMotionConstants.rotationLookAhead)
                targetAngle = atan2(tangent.dy, tangent.dx) + .pi / 2
            }
            var angle = session.angle
            var angleVelocity = session.angleVelocity
            cursorAngularSpring(
                angle: &angle,
                velocity: &angleVelocity,
                target: targetAngle,
                stiffness: CursorMotionConstants.rotationStiffness,
                damping: CursorMotionConstants.rotationDamping,
                dt: dt
            )
            session.angle = angle
            session.angleVelocity = angleVelocity

            if plan.progress(at: now) > 0.88,
               CursorMotionConstants.glowOnAcquire,
               session.acquireGlowEmitted == false,
               plan.entrance == false {
                session.acquireGlowEmitted = true
                session.effects.append(.glowPulse(origin: plan.end, color: session.accent.fill, lifetime: 0.4, age: 0))
            }

            if plan.isFinished(at: now) {
                session.currentMotion = nil
                session.position = plan.end
                session.acquireGlowEmitted = false
                session.anticipationTilt = 0
                if session.releaseExitInProgress {
                    finishCompletionExit(for: session, now: now)
                }
            }
        } else if session.loaderRetainCount > 0, session.hasPosition {
            stepLoaderFloat(session, now: now, dt: dt)
        } else if session.thinkingRetainCount > 0, session.hasPosition {
            stepThinkingPresence(session, now: now, dt: dt)
        } else if CursorMotionConstants.idleBreathing, session.hasPosition {
            session.idleSeed += dt * 0.6
            let breathX = sin(session.idleSeed * 0.9) * 1.6
            let breathY = cos(session.idleSeed * 0.7) * 1.2
            session.position = CGPoint(
                x: session.position.x + (breathX - session.idleBreathOffsetX) * 0.08,
                y: session.position.y + (breathY - session.idleBreathOffsetY) * 0.08
            )
            session.idleBreathOffsetX = breathX
            session.idleBreathOffsetY = breathY
            let wobble = sin(session.idleSeed * 1.3) * 0.05
            var angle = session.angle
            var angleVelocity = session.angleVelocity
            cursorAngularSpring(
                angle: &angle,
                velocity: &angleVelocity,
                target: session.forcedFacingAngle ?? (wobble + CursorMotionConstants.arrowHomeAngle),
                stiffness: 8,
                damping: 4,
                dt: dt
            )
            session.angle = angle
            session.angleVelocity = angleVelocity
        }

        let atRest = session.currentMotion == nil && session.actionInProgress == false
        let labelTarget: CGFloat = atRest && labelVisible(for: session.glyph) ? 1 : 0
        cursorScalarSpring(
            value: &session.labelAlpha,
            velocity: &session.labelAlphaVelocity,
            target: labelTarget,
            stiffness: 240,
            damping: 22,
            dt: dt
        )
        cursorScalarSpring(
            value: &session.labelScale,
            velocity: &session.labelScaleVelocity,
            target: labelTarget,
            stiffness: 180,
            damping: 16,
            dt: dt
        )
        cursorScalarSpring(
            value: &session.scale,
            velocity: &session.scaleVelocity,
            target: targetScale(for: session, now: now),
            stiffness: 120,
            damping: 14,
            dt: dt
        )

        if CursorMotionConstants.anticipationEnabled,
           let plan = session.currentMotion,
           plan.progress(at: now) < 0.08 {
            session.anticipationTilt = 0.24
        } else {
            session.anticipationTilt *= 0.85
        }

        updateFollowers(session, dt: dt)
        stepTyping(session, now: now)
        stepScrollStreak(session, now: now)
        stepEffects(session, dt: TimeInterval(dt))
        stepReleaseState(session, now: now)
        stepVisibility(session, now: now)
    }

    private func labelVisible(for glyph: CursorGlyph) -> Bool {
        switch glyph {
        case .arrow, .arrowWithBadge:
            return true
        case .chevronPill, .keycap, .crosshair, .ibeam, .caret, .spinner:
            return false
        }
    }

    private func targetScale(for session: CursorSessionState, now: TimeInterval) -> CGFloat {
        if session.loaderRetainCount > 0 {
            let elapsed = CGFloat(now - session.loaderStartedAt)
            return 1 + sin(elapsed * 2.0 * .pi / 1.35) * 0.035
        }
        if session.isPressed {
            return 0.92
        }
        return 1
    }

    private func updateFollowers(_ session: CursorSessionState, dt: CGFloat) {
        guard session.followers.isEmpty == false else { return }
        var target = session.position
        for index in session.followers.indices {
            let stiffness: CGFloat = 220 - CGFloat(index) * 22
            let damping: CGFloat = 20 - CGFloat(index) * 1.4
            var follower = session.followers[index]
            let ax = (target.x - follower.position.x) * stiffness - follower.velocity.dx * damping
            let ay = (target.y - follower.position.y) * stiffness - follower.velocity.dy * damping
            follower.velocity.dx += ax * dt
            follower.velocity.dy += ay * dt
            follower.position.x += follower.velocity.dx * dt
            follower.position.y += follower.velocity.dy * dt

            follower.history.append(follower.position)
            if follower.history.count > CursorMotionConstants.trailHistoryLength {
                follower.history.removeFirst()
            }

            session.followers[index] = follower
            target = follower.position
        }
    }

    private func stepLoaderFloat(_ session: CursorSessionState, now: TimeInterval, dt: CGFloat) {
        let elapsed = CGFloat(now - session.loaderStartedAt)
        let floatX = sin(elapsed * 2.0 * .pi / 2.65) * 3.2
        let floatY = cos(elapsed * 2.0 * .pi / 2.05) * 4.1
        let wiggleX = sin(elapsed * 2.0 * .pi / 0.68) * 1.05
        let wiggleY = sin(elapsed * 2.0 * .pi / 0.82 + .pi / 3) * 0.85
        let targetX = floatX + wiggleX
        let targetY = floatY + wiggleY
        let smoothing = min(1, dt * 11)
        let nextX = session.loaderFloatOffsetX + (targetX - session.loaderFloatOffsetX) * smoothing
        let nextY = session.loaderFloatOffsetY + (targetY - session.loaderFloatOffsetY) * smoothing

        if session.loaderFollowsPointer {
            let anchor = pointerLoaderAnchorPoint()
            session.position = CGPoint(x: anchor.x + nextX, y: anchor.y + nextY)
        } else {
            session.position = CGPoint(
                x: session.position.x + (nextX - session.loaderFloatOffsetX),
                y: session.position.y + (nextY - session.loaderFloatOffsetY)
            )
        }
        session.loaderFloatOffsetX = nextX
        session.loaderFloatOffsetY = nextY

        var angle = session.angle
        var angleVelocity = session.angleVelocity
        cursorAngularSpring(
            angle: &angle,
            velocity: &angleVelocity,
            target: CursorMotionConstants.arrowHomeAngle + sin(elapsed * 2.0 * .pi / 0.9) * 0.08,
            stiffness: 10,
            damping: 5,
            dt: dt
        )
        session.angle = angle
        session.angleVelocity = angleVelocity
    }

    private func stepThinkingPresence(_ session: CursorSessionState, now: TimeInterval, dt: CGFloat) {
        let elapsed = CGFloat(now - session.thinkingStartedAt)
        let baseOffset = session.thinkingFollowsPointer ? CursorThinkingLayout.pointerOffset : .zero
        let floatX = sin(elapsed * 2.0 * .pi / 2.8) * 2.0
        let floatY = cos(elapsed * 2.0 * .pi / 2.2) * 2.4
        let targetX = baseOffset.x + floatX
        let targetY = baseOffset.y + floatY
        let smoothing = min(1, dt * 10)
        let nextX = session.thinkingFloatOffsetX + (targetX - session.thinkingFloatOffsetX) * smoothing
        let nextY = session.thinkingFloatOffsetY + (targetY - session.thinkingFloatOffsetY) * smoothing

        if session.thinkingFollowsPointer {
            let anchor = NSEvent.mouseLocation
            session.position = CGPoint(x: anchor.x + nextX, y: anchor.y + nextY)
        } else {
            session.position = CGPoint(
                x: session.position.x + (nextX - session.thinkingFloatOffsetX),
                y: session.position.y + (nextY - session.thinkingFloatOffsetY)
            )
        }
        session.thinkingFloatOffsetX = nextX
        session.thinkingFloatOffsetY = nextY

        var angle = session.angle
        var angleVelocity = session.angleVelocity
        cursorAngularSpring(
            angle: &angle,
            velocity: &angleVelocity,
            target: session.forcedFacingAngle ?? CursorMotionConstants.arrowHomeAngle,
            stiffness: 9,
            damping: 4.5,
            dt: dt
        )
        session.angle = angle
        session.angleVelocity = angleVelocity
    }

    private func stepTyping(_ session: CursorSessionState, now: TimeInterval) {
        if session.isTyping {
            let elapsed = now - session.caretStart
            session.caretPhase = CGFloat((elapsed * 1.3).truncatingRemainder(dividingBy: 1))
        } else {
            session.caretPhase = 0
        }
    }

    private func stepScrollStreak(_ session: CursorSessionState, now: TimeInterval) {
        if now < session.scrollStreakEnabledUntil, Int.random(in: 0..<2) == 0 {
            session.effects.append(
                .chevronStreak(
                    origin: session.scrollStreakOrigin,
                    axis: session.scrollStreakAxis,
                    direction: session.scrollStreakDirection,
                    color: session.scrollStreakColor,
                    speed: 140,
                    lifetime: 0.42,
                    age: 0
                )
            )
        }
    }

    private func stepEffects(_ session: CursorSessionState, dt: TimeInterval) {
        session.effects = session.effects
            .map { $0.advanced(by: dt) }
            .filter { $0.finished == false }
    }

    private func stepReleaseState(_ session: CursorSessionState, now: TimeInterval) {
        if let releaseUntil = session.releaseUntil, now >= releaseUntil {
            guard session.currentMotion == nil else { return }
            session.releaseUntil = nil
            session.isPressed = false
            if session.releaseExitPending {
                beginCompletionExit(for: session, now: now)
            }
        }
    }

    private func stepVisibility(_ session: CursorSessionState, now: TimeInterval) {
        let agentRunKeepsCurrentCursorVisible = session.agentRunRetainCount > 0 &&
            session.hasPosition &&
            session.visible &&
            session.visibilityAlpha > 0.01
        if let statusLabelExpiresAt = session.statusLabelExpiresAt,
           now >= statusLabelExpiresAt,
           session.releaseExitPending == false,
           session.releaseExitInProgress == false {
            session.statusLabelExpiresAt = nil
            session.statusLabelText = nil
        }
        let isActive = session.currentMotion != nil ||
            session.actionInProgress ||
            agentRunKeepsCurrentCursorVisible ||
            session.thinkingRetainCount > 0 ||
            session.loaderRetainCount > 0 ||
            session.statusLabelExpiresAt != nil ||
            session.isPressed ||
            session.releaseUntil != nil ||
            session.releaseExitPending ||
            session.releaseExitInProgress ||
            session.effects.isEmpty == false
        if isActive {
            if session.thinkingRetainCount > 0, session.thinkingSoftFadeIn {
                let duration = CursorThinkingLayout.fadeInDuration
                let rawProgress = max(0, min((now - session.thinkingStartedAt) / duration, 1))
                let eased = 1 - pow(1 - rawProgress, 3)
                session.visible = true
                session.visibilityAlpha = max(session.visibilityAlpha, CGFloat(eased))
                session.lastActivityAt = now
                if rawProgress >= 1 {
                    session.thinkingSoftFadeIn = false
                    session.visibilityAlpha = 1
                }
                return
            }
            if session.loaderRetainCount > 0, session.loaderSoftFadeIn {
                let duration = CursorLoaderLayout.fadeInDuration
                let rawProgress = max(0, min((now - session.loaderStartedAt) / duration, 1))
                let eased = 1 - pow(1 - rawProgress, 3)
                session.visible = true
                session.visibilityAlpha = max(session.visibilityAlpha, CGFloat(eased))
                session.lastActivityAt = now
                if rawProgress >= 1 {
                    session.loaderSoftFadeIn = false
                    session.visibilityAlpha = 1
                }
                return
            }
            touchVisibility(session, now: now)
            return
        }

        let idleFor = now - session.lastActivityAt
        if idleFor <= CursorPresenceTiming.idleHideDelay {
            session.visible = true
            session.visibilityAlpha = 1
            return
        }

        let fadeProgress = min(
            max((idleFor - CursorPresenceTiming.idleHideDelay) / CursorPresenceTiming.fadeOutDuration, 0),
            1
        )
        session.visibilityAlpha = max(0, 1 - CGFloat(fadeProgress))
        session.visible = session.visibilityAlpha > 0.01

        if session.visible == false {
            session.followers = session.followers.map { follower in
                var next = follower
                next.history = Array(follower.history.suffix(1))
                return next
            }
        }
    }

    private func touchVisibility(_ session: CursorSessionState, now: TimeInterval) {
        session.visible = true
        session.visibilityAlpha = 1
        session.lastActivityAt = now
    }

    private func snapshot(for session: CursorSessionState) -> CursorSnapshot {
        let now = CACurrentMediaTime()
        let morphProgress: CGFloat
        if session.previousGlyph == nil {
            morphProgress = 1
        } else {
            let t = CGFloat((now - session.morphStartedAt) / max(0.001, session.morphDuration))
            morphProgress = min(max(t, 0), 1)
        }

        let accent = session.accent
        let spinnerPhase = CGFloat(((now - session.loaderStartedAt) * 1.18).truncatingRemainder(dividingBy: 1))
        let labelShimmerPhase = CGFloat(((now - session.thinkingStartedAt) / 1.65).truncatingRemainder(dividingBy: 1))
        return CursorSnapshot(
            cursorID: session.id,
            attachedWindowNumber: session.attachedWindowNumber ?? 0,
            attachedWindowLevelRawValue: session.attachedWindowLevelRawValue,
            position: session.position,
            angle: session.angle,
            scale: session.scale,
            alpha: session.alpha * session.visibilityAlpha,
            glyph: session.glyph,
            previousGlyph: morphProgress < 1 ? session.previousGlyph : nil,
            morphProgress: morphProgress,
            isPressed: session.isPressed,
            accent: accent,
            baseColor: accent.fill,
            pivotLocal: session.pivotLocal,
            labelText: session.statusLabelText ?? session.labelText,
            labelAlpha: session.labelAlpha,
            labelScale: session.labelScale,
            labelShimmerEnabled: session.statusLabelText != nil,
            labelShimmerPhase: labelShimmerPhase,
            trailHistories: session.followers.map(\.history),
            trailVisible: CursorMotionConstants.trailVisible,
            caretPhase: session.caretPhase,
            spinnerPhase: spinnerPhase,
            anticipationTilt: session.anticipationTilt,
            effects: session.effects
        )
    }

    private func refreshPresentation() {
        synchronizeOverlayControllers()

        let screens = NSScreen.screens
        let screensByID = Dictionary(uniqueKeysWithValues: screens.map { ($0.cursorOverlayID, $0) })
        var activeKeys = Set<CursorOverlayKey>()

        for session in sessionsByID.values.sorted(by: { $0.id < $1.id }) {
            guard let attachedWindowNumber = session.attachedWindowNumber,
                  session.visible else {
                continue
            }

            let snapshot = snapshot(for: session)
            for screen in screens {
                let screenID = screen.cursorOverlayID
                let visibleRect = screen.frame.insetBy(dx: -160, dy: -160)
                let pointVisible = visibleRect.contains(snapshot.position)
                let trailVisible = snapshot.trailHistories.contains { history in
                    history.contains { visibleRect.contains($0) }
                }
                let effectsVisible = snapshot.effects.contains { effect in
                    effectContainsVisiblePoint(effect, in: visibleRect)
                }
                guard pointVisible || trailVisible || effectsVisible else {
                    continue
                }

                let key = CursorOverlayKey(cursorID: session.id, screenID: screenID)
                activeKeys.insert(key)
                overlayController(for: key, screen: screen).setPresentation(
                    CursorOverlayPresentation(
                        attachedWindowNumber: attachedWindowNumber,
                        attachedWindowLevelRawValue: session.attachedWindowLevelRawValue,
                        snapshot: snapshot
                    )
                )
            }
        }

        for (key, controller) in overlaysByKey where activeKeys.contains(key) == false {
            if screensByID[key.screenID] != nil {
                controller.setPresentation(nil)
            }
        }
    }

    private func effectContainsVisiblePoint(_ effect: CursorVisualEffect, in rect: CGRect) -> Bool {
        switch effect {
        case let .ripple(origin, _, _, _, _, _),
             let .doubleRipple(origin, _, _, _),
             let .chevronStreak(origin, _, _, _, _, _, _),
             let .puff(origin, _, _, _, _, _),
             let .glowPulse(origin, _, _, _),
             let .sparkRing(origin, _, _, _, _, _):
            return rect.contains(origin)
        }
    }

    private func synchronizeOverlayControllers() {
        let screensByID = Dictionary(uniqueKeysWithValues: NSScreen.screens.map { ($0.cursorOverlayID, $0) })
        for (key, controller) in overlaysByKey {
            guard let screen = screensByID[key.screenID] else {
                controller.teardown()
                overlaysByKey.removeValue(forKey: key)
                continue
            }
            controller.updateScreen(screen)
        }
    }

    private func overlayController(for key: CursorOverlayKey, screen: NSScreen) -> CursorOverlayController {
        if let existing = overlaysByKey[key] {
            existing.updateScreen(screen)
            return existing
        }

        let controller = CursorOverlayController(screen: screen)
        overlaysByKey[key] = controller
        return controller
    }

    private func purgeExpiredSessions(now: TimeInterval) {
        let expiredSessionIDs = sessionsByID.values.compactMap { session -> String? in
            let isActive = session.currentMotion != nil ||
                session.actionInProgress ||
                session.agentRunRetainCount > 0 ||
                session.thinkingRetainCount > 0 ||
                session.loaderRetainCount > 0 ||
                session.isPressed ||
                session.releaseUntil != nil ||
                session.releaseExitPending ||
                session.releaseExitInProgress ||
                session.effects.isEmpty == false
            guard isActive == false,
                  now - session.lastActivityAt >= CursorPresenceTiming.idleExpireDelay else {
                return nil
            }
            return session.id
        }

        for sessionID in expiredSessionIDs {
            sessionsByID.removeValue(forKey: sessionID)
            teardownOverlays(for: sessionID)
        }
    }

    private func teardownOverlays(for cursorID: String) {
        for (key, controller) in overlaysByKey where key.cursorID == cursorID {
            controller.teardown()
            overlaysByKey.removeValue(forKey: key)
        }
    }

    private func observeScreens() {
        screenObservation = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.synchronizeOverlayControllers()
                self?.refreshPresentation()
            }
        }
    }

    private func startDisplayLink() {
        guard displayLink == nil else { return }
        let proxy = CursorDisplayLinkProxy(target: self)
        let link = NSScreen.main?.displayLink(target: proxy, selector: #selector(CursorDisplayLinkProxy.tick(_:)))
        link?.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        link?.add(to: .main, forMode: .common)
        displayLink = link
        displayLinkProxy = proxy
    }

    private func windowLevelRawValue(for windowNumber: Int) -> Int {
        guard let infoList = CGWindowListCopyWindowInfo(
            [.optionIncludingWindow],
            CGWindowID(windowNumber)
        ) as? [[String: Any]],
              let layer = infoList.first?[kCGWindowLayer as String] as? Int else {
            return NSWindow.Level.normal.rawValue
        }
        return layer
    }
}

@MainActor
private final class CursorDisplayLinkProxy: NSObject {
    weak var target: CursorCoordinator?

    init(target: CursorCoordinator) {
        self.target = target
    }

    @objc func tick(_ link: CADisplayLink) {
        target?.displayLinkTick(link)
    }
}

enum CursorRuntime {
    static func startIfNeeded() {
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                CursorCoordinator.shared.startIfNeeded()
            }
            return
        }
        DispatchQueue.main.sync { @MainActor in
            CursorCoordinator.shared.startIfNeeded()
        }
    }

    static func resolve(requested: CursorRequestDTO?) -> CursorResponseDTO {
        if Thread.isMainThread {
            return MainActor.assumeIsolated {
                CursorCoordinator.shared.resolveSession(requested: requested)
            }
        }
        return DispatchQueue.main.sync { @MainActor in
            CursorCoordinator.shared.resolveSession(requested: requested)
        }
    }

    static func snap(to point: CGPoint, attachedWindowNumber: Int, cursorID: String, pressed: Bool = false) {
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                CursorCoordinator.shared.snap(
                    to: point,
                    attachedWindowNumber: attachedWindowNumber,
                    cursorID: cursorID,
                    pressed: pressed
                )
            }
            return
        }
        DispatchQueue.main.sync { @MainActor in
            CursorCoordinator.shared.snap(
                to: point,
                attachedWindowNumber: attachedWindowNumber,
                cursorID: cursorID,
                pressed: pressed
            )
        }
    }

    @discardableResult
    static func move(
        to point: CGPoint,
        attachedWindowNumber: Int,
        cursorID: String,
        duration: TimeInterval,
        pressed: Bool? = nil
    ) -> CursorMotionPlan {
        if Thread.isMainThread {
            return MainActor.assumeIsolated {
                CursorCoordinator.shared.move(
                    to: point,
                    attachedWindowNumber: attachedWindowNumber,
                    cursorID: cursorID,
                    duration: duration,
                    pressed: pressed
                )
            }
        }
        return DispatchQueue.main.sync { @MainActor in
            CursorCoordinator.shared.move(
                to: point,
                attachedWindowNumber: attachedWindowNumber,
                cursorID: cursorID,
                duration: duration,
                pressed: pressed
            )
        }
    }

    static func approach(
        to point: CGPoint,
        attachedWindowNumber: Int,
        cursorID: String,
        pressed: Bool = false
    ) -> TimeInterval {
        if Thread.isMainThread {
            return MainActor.assumeIsolated {
                CursorCoordinator.shared.approach(
                    to: point,
                    attachedWindowNumber: attachedWindowNumber,
                    cursorID: cursorID,
                    pressed: pressed
                )
            }
        }
        return DispatchQueue.main.sync { @MainActor in
            CursorCoordinator.shared.approach(
                to: point,
                attachedWindowNumber: attachedWindowNumber,
                cursorID: cursorID,
                pressed: pressed
            )
        }
    }

    static func prepareSecondaryAction(to point: CGPoint, attachedWindowNumber: Int, cursorID: String) -> TimeInterval {
        runOnMain {
            CursorCoordinator.shared.prepareSecondaryAction(
                to: point,
                attachedWindowNumber: attachedWindowNumber,
                cursorID: cursorID
            )
        }
    }

    static func finishSecondaryAction(cursorID: String) {
        runOnMain {
            CursorCoordinator.shared.finishSecondaryAction(cursorID: cursorID)
        }
    }

    static func prepareScroll(
        to point: CGPoint,
        axis: CursorScrollAxis,
        direction: CursorScrollDirection,
        attachedWindowNumber: Int,
        cursorID: String
    ) -> TimeInterval {
        runOnMain {
            CursorCoordinator.shared.prepareScroll(
                to: point,
                axis: axis,
                direction: direction,
                attachedWindowNumber: attachedWindowNumber,
                cursorID: cursorID
            )
        }
    }

    static func finishScroll(cursorID: String) {
        runOnMain {
            CursorCoordinator.shared.finishScroll(cursorID: cursorID)
        }
    }

    static func preparePressKey(
        to point: CGPoint,
        label: String,
        attachedWindowNumber: Int,
        cursorID: String
    ) -> TimeInterval {
        runOnMain {
            CursorCoordinator.shared.preparePressKey(
                to: point,
                label: label,
                attachedWindowNumber: attachedWindowNumber,
                cursorID: cursorID
            )
        }
    }

    static func finishPressKey(cursorID: String) {
        runOnMain {
            CursorCoordinator.shared.finishPressKey(cursorID: cursorID)
        }
    }

    static func prepareSetValue(to point: CGPoint, attachedWindowNumber: Int, cursorID: String) -> TimeInterval {
        runOnMain {
            CursorCoordinator.shared.prepareSetValue(
                to: point,
                attachedWindowNumber: attachedWindowNumber,
                cursorID: cursorID
            )
        }
    }

    static func finishSetValue(cursorID: String) {
        runOnMain {
            CursorCoordinator.shared.finishSetValue(cursorID: cursorID)
        }
    }

    static func prepareTypeText(to point: CGPoint, attachedWindowNumber: Int, cursorID: String) -> TimeInterval {
        runOnMain {
            CursorCoordinator.shared.prepareTypeText(
                to: point,
                attachedWindowNumber: attachedWindowNumber,
                cursorID: cursorID
            )
        }
    }

    static func finishTypeText(cursorID: String, text: String) {
        runOnMain {
            CursorCoordinator.shared.finishTypeText(cursorID: cursorID, text: text)
        }
    }

    static func pressLeadDuration() -> TimeInterval {
        MotionPacing.pressLead
    }

    static func releaseHoldDuration() -> TimeInterval {
        MotionPacing.releaseHold
    }

    static func setPressed(_ pressed: Bool, cursorID: String, attachedWindowNumber: Int? = nil) {
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                CursorCoordinator.shared.setPressed(
                    pressed,
                    cursorID: cursorID,
                    attachedWindowNumber: attachedWindowNumber
                )
            }
            return
        }
        DispatchQueue.main.sync { @MainActor in
            CursorCoordinator.shared.setPressed(
                pressed,
                cursorID: cursorID,
                attachedWindowNumber: attachedWindowNumber
            )
        }
    }

    static func playSound(_ effect: CursorSoundEffect) {
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                CursorSoundPlayer.shared.play(effect)
            }
            return
        }
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                CursorSoundPlayer.shared.play(effect)
            }
        }
    }

    static func track(
        to point: CGPoint,
        attachedWindowNumber: Int,
        cursorID: String,
        pressed: Bool = true
    ) {
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                CursorCoordinator.shared.track(
                    to: point,
                    attachedWindowNumber: attachedWindowNumber,
                    cursorID: cursorID,
                    pressed: pressed
                )
            }
            return
        }
        DispatchQueue.main.sync { @MainActor in
            CursorCoordinator.shared.track(
                to: point,
                attachedWindowNumber: attachedWindowNumber,
                cursorID: cursorID,
                pressed: pressed
            )
        }
    }

    static func setFacingAngle(_ angle: CGFloat?, cursorID: String) {
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                CursorCoordinator.shared.setFacingAngle(angle, cursorID: cursorID)
            }
            return
        }
        DispatchQueue.main.sync { @MainActor in
            CursorCoordinator.shared.setFacingAngle(angle, cursorID: cursorID)
        }
    }

    static func release(cursorID: String, afterHold hold: TimeInterval = CursorPresenceTiming.completionHoldDuration) {
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                CursorCoordinator.shared.release(cursorID: cursorID, afterHold: hold)
            }
            return
        }
        DispatchQueue.main.sync { @MainActor in
            CursorCoordinator.shared.release(cursorID: cursorID, afterHold: hold)
        }
    }

    static func beginAgentRun(cursorID: String) {
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                CursorCoordinator.shared.beginAgentRun(cursorID: cursorID)
            }
            return
        }
        DispatchQueue.main.sync { @MainActor in
            CursorCoordinator.shared.beginAgentRun(cursorID: cursorID)
        }
    }

    static func finishAgentRun(cursorID: String, afterHold hold: TimeInterval = CursorPresenceTiming.completionHoldDuration) {
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                CursorCoordinator.shared.finishAgentRun(cursorID: cursorID, afterHold: hold)
            }
            return
        }
        DispatchQueue.main.sync { @MainActor in
            CursorCoordinator.shared.finishAgentRun(cursorID: cursorID, afterHold: hold)
        }
    }

    static func beginLoader(cursorID: String) {
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                CursorCoordinator.shared.beginLoader(cursorID: cursorID)
            }
            return
        }
        DispatchQueue.main.sync { @MainActor in
            CursorCoordinator.shared.beginLoader(cursorID: cursorID)
        }
    }

    static func endLoader(cursorID: String) {
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                CursorCoordinator.shared.endLoader(cursorID: cursorID)
            }
            return
        }
        DispatchQueue.main.sync { @MainActor in
            CursorCoordinator.shared.endLoader(cursorID: cursorID)
        }
    }

    static func beginThinkingStatus(cursorID: String, label: String) {
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                CursorCoordinator.shared.beginThinkingStatus(cursorID: cursorID, label: label)
            }
            return
        }
        DispatchQueue.main.sync { @MainActor in
            CursorCoordinator.shared.beginThinkingStatus(cursorID: cursorID, label: label)
        }
    }

    static func updateStatusLabel(cursorID: String, label: String?) {
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                CursorCoordinator.shared.updateStatusLabel(cursorID: cursorID, label: label)
            }
            return
        }
        DispatchQueue.main.sync { @MainActor in
            CursorCoordinator.shared.updateStatusLabel(cursorID: cursorID, label: label)
        }
    }

    static func showFailureStatus(cursorID: String, label: String, hold: TimeInterval = 4.5) {
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                CursorCoordinator.shared.showFailureStatus(cursorID: cursorID, label: label, hold: hold)
            }
            return
        }
        DispatchQueue.main.sync { @MainActor in
            CursorCoordinator.shared.showFailureStatus(cursorID: cursorID, label: label, hold: hold)
        }
    }

    static func endThinkingStatus(cursorID: String) {
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                CursorCoordinator.shared.endThinkingStatus(cursorID: cursorID)
            }
            return
        }
        DispatchQueue.main.sync { @MainActor in
            CursorCoordinator.shared.endThinkingStatus(cursorID: cursorID)
        }
    }

    static func primeEntrance(from point: CGPoint, attachedWindowNumber: Int, cursorID: String) {
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                CursorCoordinator.shared.primeEntrance(
                    from: point,
                    attachedWindowNumber: attachedWindowNumber,
                    cursorID: cursorID
                )
            }
            return
        }
        DispatchQueue.main.sync { @MainActor in
            CursorCoordinator.shared.primeEntrance(
                from: point,
                attachedWindowNumber: attachedWindowNumber,
                cursorID: cursorID
            )
        }
    }

    static func snapshots(forWindowNumber windowNumber: Int) -> [CursorSnapshot] {
        if Thread.isMainThread {
            return MainActor.assumeIsolated {
                CursorCoordinator.shared.snapshots(forWindowNumber: windowNumber)
            }
        }
        return DispatchQueue.main.sync { @MainActor in
            CursorCoordinator.shared.snapshots(forWindowNumber: windowNumber)
        }
    }

    static func currentPosition(cursorID: String) -> CGPoint? {
        if Thread.isMainThread {
            return MainActor.assumeIsolated {
                CursorCoordinator.shared.currentPosition(cursorID: cursorID)
            }
        }
        return DispatchQueue.main.sync { @MainActor in
            CursorCoordinator.shared.currentPosition(cursorID: cursorID)
        }
    }

    static func waitUntilSettled(cursorID: String, timeout: TimeInterval = 1.5) {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            let settled: Bool
            if Thread.isMainThread {
                settled = MainActor.assumeIsolated {
                    CursorCoordinator.shared.isMotionSettled(cursorID: cursorID)
                }
            } else {
                settled = DispatchQueue.main.sync { @MainActor in
                    CursorCoordinator.shared.isMotionSettled(cursorID: cursorID)
                }
            }

            if settled {
                return
            }
            sleepRunLoop(1.0 / 120.0)
        }
    }

    private static func runOnMain<T: Sendable>(_ body: @MainActor () -> T) -> T {
        if Thread.isMainThread {
            return MainActor.assumeIsolated {
                body()
            }
        }
        return DispatchQueue.main.sync {
            MainActor.assumeIsolated {
                body()
            }
        }
    }
}
