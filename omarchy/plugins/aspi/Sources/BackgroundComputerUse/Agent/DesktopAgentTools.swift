import AppKit
import Foundation

enum AgentToolError: Error, LocalizedError {
    case missing(String)
    case invalid(String)
    case stepLimitExceeded(Int)

    var errorDescription: String? {
        switch self {
        case .missing(let field):
            return "Missing required tool argument: \(field)."
        case .invalid(let message):
            return message
        case .stepLimitExceeded(let limit):
            return "Agent step limit exceeded (\(limit))."
        }
    }
}

struct AppControlResponse: Encodable {
    let contractVersion: String
    let ok: Bool
    let query: String
    let appName: String?
    let bundleID: String?
    let launched: Bool
    let activated: Bool
    let windows: [WindowDTO]
    let notes: [String]
}

struct MusicControlResponse: Encodable {
    let contractVersion: String
    let ok: Bool
    let appName: String
    let action: String
    let summary: String
    let notes: [String]
}

struct AgentDesktopObservationResponse: Encodable {
    let contractVersion: String
    let currentMouseAppKit: PointDTO
    let selectedWindowHint: String?
    let frontmostApp: RunningAppDTO?
    let runningApps: [RunningAppDTO]
    let frontmostWindows: [WindowDTO]
    let observedWindow: AgentWindowStateSummary?
    let notes: [String]
}

enum AgentCursorStatusText {
    static func toolStatus(
        name: String,
        targetWindow: String?,
        requestSummary: String?,
        index: Int
    ) -> String {
        "\(stepPrefix(index: index))\(toolAction(name: name, targetWindow: targetWindow, requestSummary: requestSummary))"
    }

    static func thinkingStatus(_ status: String, stepIndex: Int) -> String {
        let trimmed = status.trimmingCharacters(in: .whitespacesAndNewlines)
        return "\(stepPrefix(index: stepIndex + 1))\(trimmed.isEmpty ? "Thinking..." : trimmed)"
    }

    static func commandPrefix(index: Int, total: Int) -> String {
        guard total > 1 else { return stepPrefix(index: index) }
        return "Step \(index)/\(total): "
    }

    private static func stepPrefix(index: Int) -> String {
        "Step \(max(1, index)): "
    }

    private static func toolAction(name: String, targetWindow: String?, requestSummary: String?) -> String {
        switch name {
        case "observe_desktop":
            return "Reading screen..."
        case "get_window_state":
            return "Inspecting window..."
        case "list_apps":
            return "Checking apps..."
        case "list_windows":
            if let app = value(for: "app", in: requestSummary) {
                return "Checking \(prettyTarget(app)) windows..."
            }
            return "Checking windows..."
        case "open_app":
            if let app = value(for: "app", in: requestSummary) {
                return "Opening \(prettyTarget(app))..."
            }
            return "Opening app..."
        case "highlight_window":
            return "Showing window..."
        case "fetch_window":
            return "Fetching window..."
        case "click":
            return "Clicking..."
        case "type_text":
            return "Typing..."
        case "press_key":
            if let key = value(for: "key", in: requestSummary) {
                return "Pressing \(key)..."
            }
            return "Pressing key..."
        case "set_value":
            return "Setting value..."
        case "scroll":
            if let direction = value(for: "direction", in: requestSummary) {
                return "Scrolling \(direction)..."
            }
            return "Scrolling..."
        case "perform_secondary_action":
            if let action = value(for: "action", in: requestSummary) {
                return "Using \(prettyTarget(action))..."
            }
            return "Using action..."
        case "drag":
            return "Moving window..."
        case "resize":
            return "Resizing window..."
        case "set_window_frame":
            return "Arranging window..."
        case "music_control":
            return "Controlling music..."
        default:
            return targetWindow == nil ? "Working..." : "Working in window..."
        }
    }

    private static func value(for key: String, in requestSummary: String?) -> String? {
        guard let requestSummary else { return nil }
        let pattern = "\(key)="
        guard let range = requestSummary.range(of: pattern) else { return nil }
        let remainder = requestSummary[range.upperBound...]
        let rawValue = remainder
            .split(separator: ",", maxSplits: 1, omittingEmptySubsequences: false)
            .first
            .map(String.init)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let rawValue, rawValue.isEmpty == false, rawValue != "nil" else { return nil }
        return rawValue
    }

    private static func prettyTarget(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.isEmpty == false else { return "item" }
        let limited = trimmed.count > 32 ? String(trimmed.prefix(29)) + "..." : trimmed
        let normalized = limited.normalizedAgentText
        switch normalized {
        case "google chrome", "chrome":
            return "Chrome"
        case "visual studio code", "vscode", "code":
            return "Code"
        case "apple music", "music", "itunes":
            return "Music"
        default:
            return limited
                .split(separator: " ")
                .map { word in
                    word.count <= 3 && word.uppercased() == word
                        ? String(word)
                        : word.prefix(1).uppercased() + String(word.dropFirst())
                }
                .joined(separator: " ")
        }
    }
}

final class DesktopAgentToolRuntime: @unchecked Sendable {
    let maxSteps: Int

    private let cursor: CursorRequestDTO
    private let cursorSessionID: String
    private let selectedWindow: String?
    private let runningAppService = RunningAppService()
    private let windowListService = WindowListService()
    private let windowStateService = WindowStateService()
    private let highlightWindowService = HighlightWindowRouteService()
    private let clickService = ClickRouteService()
    private let scrollService = ScrollRouteService()
    private let secondaryActionService = SecondaryActionRouteService()
    private let windowSnapshotService = WindowGeometrySnapshotService()
    private let windowDragService = WindowDragRouteService()
    private let windowResizeService = WindowResizeRouteService()
    private let setWindowFrameService = SetWindowFrameRouteService()
    private let typeTextService = TypeTextRouteService()
    private let pressKeyService = PressKeyRouteService()
    private let setValueService = SetValueRouteService()
    private let appControlService = AppControlService()
    private let musicControlService = MusicControlService()

    private let lock = NSLock()
    private var recordedSteps: [AgentStepDTO] = []
    private var recordedWarnings: [String] = []
    private var nextStepIndex = 1

    init(request: AgentRunRequest) {
        maxSteps = AgentRunLimits.clampedMaxSteps(request.maxSteps)
        let resolvedCursorRequest = request.cursor ?? .aspiDefault
        cursor = resolvedCursorRequest
        cursorSessionID = CursorRuntime.resolve(requested: resolvedCursorRequest).id
        let trimmedSelectedWindow = request.selectedWindow?.trimmingCharacters(in: .whitespacesAndNewlines)
        selectedWindow = trimmedSelectedWindow?.isEmpty == true ? nil : trimmedSelectedWindow
    }

    func beginAgentRun() {
        CursorRuntime.beginAgentRun(cursorID: cursorSessionID)
    }

    func finishAgentRun() {
        CursorRuntime.finishAgentRun(cursorID: cursorSessionID)
    }

    func showFailure(_ message: String, holdSeconds: TimeInterval = 4.5) {
        CursorRuntime.showFailureStatus(cursorID: cursorSessionID, label: message, hold: holdSeconds)
    }

    func beginThinking(status: String = "Thinking...") {
        CursorRuntime.beginThinkingStatus(cursorID: cursorSessionID, label: status)
    }

    func endThinking() {
        CursorRuntime.endThinkingStatus(cursorID: cursorSessionID)
    }

    func setCursorStatus(_ status: String?) {
        CursorRuntime.updateStatusLabel(cursorID: cursorSessionID, label: status)
    }

    func steps() -> [AgentStepDTO] {
        lock.lock()
        defer { lock.unlock() }
        return recordedSteps
    }

    func warnings() -> [String] {
        lock.lock()
        defer { lock.unlock() }
        return recordedWarnings
    }

    func recordWarning(_ warning: String) {
        lock.lock()
        recordedWarnings.append(warning)
        lock.unlock()
    }

    func listApps() throws -> ListAppsResponse {
        try runTool(name: "list_apps", targetWindow: nil, requestSummary: "{}") {
            runningAppService.listApps()
        }
    }

    func observeDesktop(maxNodes: Int = 500) throws -> AgentDesktopObservationResponse {
        try runTool(name: "observe_desktop", targetWindow: selectedWindow, requestSummary: "maxNodes=\(maxNodes)") {
            makeDesktopObservation(maxNodes: maxNodes)
        }
    }

    func initialDesktopContext(maxNodes: Int = 500) -> AgentDesktopObservationResponse {
        makeDesktopObservation(maxNodes: maxNodes)
    }

    func listWindows(app: String) throws -> ListWindowsResponse {
        try runTool(name: "list_windows", targetWindow: nil, requestSummary: "app=\(app)") {
            try windowListService.listWindows(appQuery: app)
        }
    }

    func openApp(query: String) throws -> AppControlResponse {
        try runTool(name: "open_app", targetWindow: nil, requestSummary: "app=\(query)") {
            try appControlService.openOrActivate(query: query)
        }
    }

    func getWindowState(
        window: String,
        maxNodes: Int = 250,
        imageMode: ImageMode = .omit
    ) throws -> GetWindowStateResponse {
        try runTool(
            name: "get_window_state",
            targetWindow: window,
            requestSummary: "window=\(window), maxNodes=\(maxNodes), imageMode=\(imageMode.rawValue)"
        ) {
            try windowStateService.getWindowState(
                request: GetWindowStateRequest(
                    window: window,
                    includeMenuBar: nil,
                    menuPath: nil,
                    webTraversal: nil,
                    maxNodes: maxNodes,
                    imageMode: imageMode,
                    includeRawScreenshot: nil,
                    debugMode: nil,
                    debug: nil,
                    includeRawCapture: nil,
                    includeSemanticTree: nil,
                    includeProjectedTree: nil,
                    includePlatformProfile: nil,
                    includeDiagnostics: nil
                )
            )
        }
    }

    func highlightWindow(window: String, holdSeconds: Double = 1.2) throws -> HighlightWindowResponse {
        try runTool(name: "highlight_window", targetWindow: window, requestSummary: "window=\(window)") {
            try highlightWindowService.highlightWindow(
                request: HighlightWindowRequest(
                    window: window,
                    cursor: cursor,
                    holdSeconds: holdSeconds
                )
            )
        }
    }

    func click(
        window: String,
        stateToken: String?,
        elementIndex: Int?,
        x: Double? = nil,
        y: Double? = nil,
        clickCount: Int? = nil,
        mouseButton: String? = nil
    ) throws -> ClickResponse {
        try runTool(
            name: "click",
            targetWindow: window,
            requestSummary: "window=\(window), elementIndex=\(elementIndex.map(String.init) ?? "nil")"
        ) {
            try clickService.click(
                request: ClickRequest(
                    window: window,
                    stateToken: stateToken,
                    elementIndex: elementIndex,
                    x: x,
                    y: y,
                    mode: nil,
                    clickCount: clickCount,
                    mouseButton: MouseButtonDTO(rawValue: mouseButton ?? "left"),
                    cursor: cursor,
                    includeMenuBar: nil,
                    maxNodes: nil,
                    imageMode: .omit,
                    debug: nil
                )
            )
        }
    }

    func scroll(
        window: String,
        stateToken: String?,
        elementIndex: Int,
        direction: ScrollDirectionDTO,
        pages: Int = 1
    ) throws -> ScrollResponse {
        try runTool(
            name: "scroll",
            targetWindow: window,
            requestSummary: "window=\(window), elementIndex=\(elementIndex), direction=\(direction.rawValue)"
        ) {
            try scrollService.scroll(
                request: ScrollRequest(
                    window: window,
                    stateToken: stateToken,
                    elementIndex: elementIndex,
                    direction: direction,
                    pages: pages,
                    verificationMode: nil,
                    cursor: cursor,
                    includeMenuBar: nil,
                    maxNodes: nil,
                    imageMode: .omit,
                    debug: nil
                )
            )
        }
    }

    func performSecondaryAction(
        window: String,
        stateToken: String?,
        elementIndex: Int,
        action: String,
        actionID: String? = nil
    ) throws -> PerformSecondaryActionResponse {
        try runTool(
            name: "perform_secondary_action",
            targetWindow: window,
            requestSummary: "window=\(window), elementIndex=\(elementIndex), action=\(action)"
        ) {
            try secondaryActionService.performSecondaryAction(
                request: PerformSecondaryActionRequest(
                    window: window,
                    stateToken: stateToken,
                    elementIndex: elementIndex,
                    action: action,
                    actionID: actionID,
                    menuPath: nil,
                    webTraversal: nil,
                    cursor: cursor,
                    includeMenuBar: nil,
                    maxNodes: nil,
                    imageMode: .omit,
                    debug: nil
                )
            )
        }
    }

    func drag(window: String, toX: Double, toY: Double) throws -> DragResponse {
        try runTool(
            name: "drag",
            targetWindow: window,
            requestSummary: "window=\(window), to=(\(toX), \(toY))"
        ) {
            try windowDragService.drag(
                request: DragRequest(
                    window: window,
                    toX: toX,
                    toY: toY,
                    cursor: cursor
                )
            )
        }
    }

    func fetchWindow(window: String) throws -> DragResponse {
        let mouse = Self.currentMouseLocation()
        return try runTool(
            name: "fetch_window",
            targetWindow: window,
            requestSummary: "window=\(window), titlebarTo=(\(Int(mouse.x)), \(Int(mouse.y)))"
        ) {
            let snapshot = try windowSnapshotService.snapshot(windowID: window)
            let destination = Self.fetchDestinationOrigin(
                for: snapshot.frameAppKit,
                titlebarDestination: mouse
            )
            return try windowDragService.drag(
                request: DragRequest(
                    window: window,
                    toX: Double(destination.x),
                    toY: Double(destination.y),
                    cursor: cursor
                )
            )
        }
    }

    func isOwnWindow(windowID: String) -> Bool {
        ownWindowIDs().contains(windowID)
    }

    private func ownWindowIDs() -> Set<String> {
        let windows = (try? windowListService.listWindows(appQuery: AppBranding.bundleIdentifier).windows) ?? []
        return Set(windows.map(\.windowID))
    }

    func resize(window: String, handle: ResizeHandleDTO, toX: Double, toY: Double) throws -> ResizeResponse {
        try runTool(
            name: "resize",
            targetWindow: window,
            requestSummary: "window=\(window), handle=\(handle.rawValue), to=(\(toX), \(toY))"
        ) {
            try windowResizeService.resize(
                request: ResizeRequest(
                    window: window,
                    handle: handle,
                    toX: toX,
                    toY: toY,
                    cursor: cursor
                )
            )
        }
    }

    func setWindowFrame(
        window: String,
        x: Double,
        y: Double,
        width: Double,
        height: Double,
        animate: Bool = true
    ) throws -> SetWindowFrameResponse {
        try runTool(name: "set_window_frame", targetWindow: window, requestSummary: "window=\(window)") {
            try setWindowFrameService.setWindowFrame(
                request: SetWindowFrameRequest(
                    window: window,
                    x: x,
                    y: y,
                    width: width,
                    height: height,
                    animate: animate,
                    cursor: cursor
                )
            )
        }
    }

    func typeText(
        window: String,
        stateToken: String?,
        elementIndex: Int?,
        text: String,
        focusAssistMode: TypeTextFocusAssistModeDTO? = nil
    ) throws -> TypeTextResponse {
        try runTool(
            name: "type_text",
            targetWindow: window,
            requestSummary: "window=\(window), textLength=\(text.count)"
        ) {
            try typeTextService.typeText(
                request: TypeTextRequest(
                    window: window,
                    stateToken: stateToken,
                    elementIndex: elementIndex,
                    text: text,
                    focusAssistMode: focusAssistMode,
                    cursor: cursor,
                    includeMenuBar: nil,
                    maxNodes: nil,
                    imageMode: .omit,
                    debug: nil
                )
            )
        }
    }

    func pressKey(window: String, stateToken: String?, key: String) throws -> PressKeyResponse {
        try runTool(
            name: "press_key",
            targetWindow: window,
            requestSummary: "window=\(window), key=\(key)"
        ) {
            try pressKeyService.pressKey(
                request: PressKeyRequest(
                    window: window,
                    stateToken: stateToken,
                    key: key,
                    cursor: cursor,
                    includeMenuBar: nil,
                    maxNodes: nil,
                    imageMode: .omit,
                    debug: nil
                )
            )
        }
    }

    func setValue(window: String, stateToken: String?, elementIndex: Int, value: String) throws -> SetValueResponse {
        try runTool(
            name: "set_value",
            targetWindow: window,
            requestSummary: "window=\(window), elementIndex=\(elementIndex), valueLength=\(value.count)"
        ) {
            try setValueService.setValue(
                request: SetValueRequest(
                    window: window,
                    stateToken: stateToken,
                    elementIndex: elementIndex,
                    value: value,
                    cursor: cursor,
                    includeMenuBar: nil,
                    maxNodes: nil,
                    imageMode: .omit,
                    debug: nil
                )
            )
        }
    }

    func musicControl(action: String, appHint: String?) throws -> MusicControlResponse {
        try runTool(
            name: "music_control",
            targetWindow: nil,
            requestSummary: "action=\(action), app=\(appHint ?? "auto")"
        ) {
            try musicControlService.control(action: action, appHint: appHint)
        }
    }

    private static func currentMouseLocation() -> CGPoint {
        if Thread.isMainThread {
            return NSEvent.mouseLocation
        }
        return DispatchQueue.main.sync {
            NSEvent.mouseLocation
        }
    }

    private func makeDesktopObservation(maxNodes: Int) -> AgentDesktopObservationResponse {
        let apps = runningAppService.listApps()
        let selfWindowIDs = ownWindowIDs()
        let contextApp = apps.frontmostApp?.bundleID == AppBranding.bundleIdentifier
            ? apps.runningApps.first { app in
                app.bundleID != AppBranding.bundleIdentifier &&
                    app.isHidden == false &&
                    app.onscreenWindowCount > 0
            }
            : apps.frontmostApp
        let frontmostQuery = contextApp?.bundleID ?? contextApp?.name
        let frontmostWindows = frontmostQuery.flatMap { try? windowListService.listWindows(appQuery: $0).windows } ?? []
        let safeSelectedWindow = selectedWindow.flatMap { selfWindowIDs.contains($0) ? nil : $0 }
        let observedWindowID = safeSelectedWindow
            ?? frontmostWindows.first(where: { $0.isFocused || $0.isMain || $0.isOnScreen })?.windowID
        let observedWindow = observedWindowID.flatMap { windowID -> AgentWindowStateSummary? in
            guard selfWindowIDs.contains(windowID) == false else {
                return nil
            }
            guard let response = try? windowStateService.getWindowState(
                request: GetWindowStateRequest(
                    window: windowID,
                    includeMenuBar: false,
                    menuPath: nil,
                    webTraversal: nil,
                    maxNodes: maxNodes,
                    imageMode: .path,
                    includeRawScreenshot: nil,
                    debugMode: nil,
                    debug: nil,
                    includeRawCapture: nil,
                    includeSemanticTree: nil,
                    includeProjectedTree: nil,
                    includePlatformProfile: nil,
                    includeDiagnostics: nil
                )
            ) else {
                return nil
            }
            return AgentWindowStateSummary(response: response)
        }

        return AgentDesktopObservationResponse(
            contractVersion: ContractVersion.current,
            currentMouseAppKit: PointDTO(
                x: Double(Self.currentMouseLocation().x),
                y: Double(Self.currentMouseLocation().y)
            ),
            selectedWindowHint: safeSelectedWindow,
            frontmostApp: contextApp,
            runningApps: Array(apps.runningApps.filter { $0.bundleID != AppBranding.bundleIdentifier }.prefix(24)),
            frontmostWindows: frontmostWindows,
            observedWindow: observedWindow,
            notes: [
                apps.frontmostApp?.bundleID == AppBranding.bundleIdentifier
                    ? "Skipped Aspi's own control window while observing the desktop."
                    : nil,
                observedWindow == nil
                    ? "No selected/frontmost window screenshot was available. Use list_windows and get_window_state for a specific window."
                    : "Observed the selected/frontmost window and captured a model-facing screenshot for visual context."
            ].compactMap { $0 }
        )
    }

    private static func fetchDestinationOrigin(
        for currentFrame: CGRect,
        titlebarDestination: CGPoint
    ) -> CGPoint {
        let frame = currentFrame.standardized
        let titlebarHeight = min(max(28.0, frame.height * 0.06), 48.0)
        let desiredOrigin = CGPoint(
            x: titlebarDestination.x - (frame.width / 2),
            y: titlebarDestination.y - frame.height + (titlebarHeight / 2)
        )

        guard let screen = DesktopGeometry.screenContaining(point: titlebarDestination)
            ?? DesktopGeometry.screenMatching(frame: frame)
            ?? NSScreen.main
            ?? NSScreen.screens.first else {
            return desiredOrigin
        }

        let visible = screen.visibleFrame.standardized
        return CGPoint(
            x: clampedOriginValue(
                desiredOrigin.x,
                lowerBound: visible.minX,
                upperBound: visible.maxX - frame.width
            ),
            y: clampedOriginValue(
                desiredOrigin.y,
                lowerBound: visible.minY,
                upperBound: visible.maxY - frame.height
            )
        )
    }

    private static func clampedOriginValue(
        _ value: CGFloat,
        lowerBound: CGFloat,
        upperBound: CGFloat
    ) -> CGFloat {
        let lower = min(lowerBound, upperBound)
        let upper = max(lowerBound, upperBound)
        return min(max(value, lower), upper)
    }

    private func runTool<T: Encodable>(
        name: String,
        targetWindow: String?,
        requestSummary: String?,
        body: () throws -> T
    ) throws -> T {
        let index = try reserveStep()
        setCursorStatus(
            AgentCursorStatusText.toolStatus(
                name: name,
                targetWindow: targetWindow,
                requestSummary: requestSummary,
                index: index
            )
        )
        do {
            let output = try body()
            let preview = (try? compactJSON(output).agentPreview()) ?? String(describing: output)
            recordStep(
                index: index,
                tool: name,
                ok: true,
                summary: "Succeeded",
                targetWindow: targetWindow,
                request: requestSummary,
                responsePreview: preview
            )
            return output
        } catch {
            recordStep(
                index: index,
                tool: name,
                ok: false,
                summary: error.localizedDescription,
                targetWindow: targetWindow,
                request: requestSummary,
                responsePreview: nil
            )
            throw error
        }
    }

    private func reserveStep() throws -> Int {
        lock.lock()
        defer { lock.unlock() }

        guard nextStepIndex <= maxSteps else {
            recordedWarnings.append("Agent stopped because it reached the \(maxSteps)-step limit.")
            throw AgentToolError.stepLimitExceeded(maxSteps)
        }
        defer { nextStepIndex += 1 }
        return nextStepIndex
    }

    private func recordStep(
        index: Int,
        tool: String,
        ok: Bool,
        summary: String,
        targetWindow: String?,
        request: String?,
        responsePreview: String?
    ) {
        lock.lock()
        recordedSteps.append(
            AgentStepDTO(
                index: index,
                tool: tool,
                ok: ok,
                summary: summary,
                targetWindow: targetWindow,
                request: request,
                responsePreview: responsePreview
            )
        )
        lock.unlock()
    }
}

private struct AppControlService {
    private static let applicationCache = ApplicationLookupCache()

    private let runningAppService = RunningAppService()
    private let windowListService = WindowListService()

    func openOrActivate(query: String) throws -> AppControlResponse {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.isEmpty == false else {
            throw AgentToolError.missing("app")
        }

        var notes: [String] = []
        var launched = false
        var activated = false
        var app = runningAppService.resolveApp(query: trimmed)
        var appName = app?.localizedName
        var bundleID = app?.bundleIdentifier

        if let app {
            activated = activate(app)
            notes.append("Activated running app \(app.localizedName ?? trimmed).")
        } else if let appURL = findApplicationURL(query: trimmed) {
            launched = true
            notes.append("Opening application at \(appURL.path).")
            try openApplication(at: appURL)
            sleepRunLoop(0.7)
            bundleID = Bundle(url: appURL)?.bundleIdentifier
            appName = appURL.deletingPathExtension().lastPathComponent
            app = bundleID.flatMap { runningAppService.resolveApp(query: $0) }
                ?? runningAppService.resolveApp(query: appName ?? trimmed)
            if let app {
                activated = activate(app)
                appName = app.localizedName ?? appName
                bundleID = app.bundleIdentifier ?? bundleID
            }
        } else {
            throw AgentToolError.invalid("No installed application matched '\(trimmed)'.")
        }

        var windows: [WindowDTO]
        if let query = bundleID ?? appName {
            windows = (try? windowListService.listWindows(appQuery: query).windows) ?? []
        } else {
            windows = []
        }

        if windows.isEmpty,
           let appURL = findApplicationURL(query: bundleID ?? appName ?? trimmed) {
            notes.append("No visible windows were available after activation, so Aspi asked macOS to reopen \(appName ?? trimmed).")
            try? openApplication(at: appURL)
            sleepRunLoop(0.7)
            app = bundleID.flatMap { runningAppService.resolveApp(query: $0) }
                ?? runningAppService.resolveApp(query: appName ?? trimmed)
            if let app {
                activated = activate(app) || activated
                appName = app.localizedName ?? appName
                bundleID = app.bundleIdentifier ?? bundleID
            }
            if let query = bundleID ?? appName {
                windows = (try? windowListService.listWindows(appQuery: query).windows) ?? []
            }
        }

        return AppControlResponse(
            contractVersion: ContractVersion.current,
            ok: activated || launched,
            query: trimmed,
            appName: appName,
            bundleID: bundleID,
            launched: launched,
            activated: activated,
            windows: windows,
            notes: notes
        )
    }

    private func activate(_ app: NSRunningApplication) -> Bool {
        let options: NSApplication.ActivationOptions = [.activateAllWindows]
        if Thread.isMainThread {
            return app.activate(options: options)
        }
        return DispatchQueue.main.sync {
            app.activate(options: options)
        }
    }

    private func openApplication(at url: URL) throws {
        let box = AppOpenResultBox()
        let semaphore = DispatchSemaphore(value: 0)
        let work: @Sendable () -> Void = {
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = true
            NSWorkspace.shared.openApplication(at: url, configuration: configuration) { _, error in
                box.complete(error: error)
                semaphore.signal()
            }
        }
        if Thread.isMainThread {
            work()
            while box.isComplete == false {
                RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.01))
            }
        } else {
            DispatchQueue.main.async(execute: work)
            semaphore.wait()
        }
        if let openedError = box.error {
            throw openedError
        }
    }

    private func findApplicationURL(query: String) -> URL? {
        if query.contains("."),
           let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: query) {
            return url
        }

        return Self.applicationCache.find(query: query)
    }
}

private final class ApplicationLookupCache: @unchecked Sendable {
    private let lock = NSLock()
    private var cachedApplications: [URL] = []
    private var cachedAt = Date.distantPast
    private let refreshInterval: TimeInterval = 30

    func find(query: String) -> URL? {
        let normalized = query.normalizedAgentText
        guard normalized.isEmpty == false else { return nil }
        var containsMatch: URL?

        for url in cachedApplicationURLs() {
            let name = url.deletingPathExtension().lastPathComponent.normalizedAgentText
            if name == normalized {
                return url
            }
            if containsMatch == nil, name.contains(normalized) || normalized.contains(name) {
                containsMatch = url
            }
        }
        return containsMatch
    }

    private func cachedApplicationURLs() -> [URL] {
        lock.lock()
        let isFresh = Date().timeIntervalSince(cachedAt) < refreshInterval
        if isFresh, cachedApplications.isEmpty == false {
            let applications = cachedApplications
            lock.unlock()
            return applications
        }
        lock.unlock()

        let applications = scanApplicationURLs()

        lock.lock()
        cachedApplications = applications
        cachedAt = Date()
        lock.unlock()

        return applications
    }

    private func scanApplicationURLs() -> [URL] {
        let roots = [
            URL(fileURLWithPath: "/Applications"),
            URL(fileURLWithPath: "/System/Applications"),
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications")
        ]

        return roots.flatMap { root -> [URL] in
            guard let enumerator = FileManager.default.enumerator(
                at: root,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            ) else {
                return []
            }

            var applications: [URL] = []
            for case let url as URL in enumerator where url.pathExtension.lowercased() == "app" {
                applications.append(url)
                enumerator.skipDescendants()
            }
            return applications
        }
    }
}

private final class AppOpenResultBox: @unchecked Sendable {
    private let lock = NSLock()
    private var storedError: Error?
    private var completed = false

    var error: Error? {
        lock.lock()
        defer { lock.unlock() }
        return storedError
    }

    var isComplete: Bool {
        lock.lock()
        defer { lock.unlock() }
        return completed
    }

    func complete(error: Error?) {
        lock.lock()
        storedError = error
        completed = true
        lock.unlock()
    }
}

private struct MusicControlService {
    func control(action: String, appHint: String?) throws -> MusicControlResponse {
        guard let key = mediaKey(for: action) else {
            throw AgentToolError.invalid("Unsupported music action '\(action)'.")
        }
        try postMediaKey(key)

        let trimmedAppHint = appHint?.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanedAppHint = trimmedAppHint?.isEmpty == false ? trimmedAppHint : nil
        let appNote = cleanedAppHint.map { " App hint '\($0)' was ignored because media keys follow the active macOS media session." } ?? ""

        return MusicControlResponse(
            contractVersion: ContractVersion.current,
            ok: true,
            appName: "System Media",
            action: action,
            summary: summary(for: key),
            notes: ["Posted the same system media-key event as the keyboard \(key.displayName) control.\(appNote)"]
        )
    }

    private func mediaKey(for action: String) -> MediaKey? {
        switch action.normalizedAgentText {
        case "play", "resume", "pause", "stop":
            return .playPause
        case "playpause", "play pause", "toggle":
            return .playPause
        case "next", "skip":
            return .next
        case "previous", "back", "last":
            return .previous
        default:
            return nil
        }
    }

    private func postMediaKey(_ key: MediaKey) throws {
        let posted: Bool
        if Thread.isMainThread {
            posted = postMediaKeyEvents(key)
        } else {
            posted = DispatchQueue.main.sync {
                postMediaKeyEvents(key)
            }
        }
        guard posted else {
            throw AgentToolError.invalid("Could not post the system \(key.displayName) media key event.")
        }
    }

    private func postMediaKeyEvents(_ key: MediaKey) -> Bool {
        postMediaKeyEvent(key, keyDown: true) && postMediaKeyEvent(key, keyDown: false)
    }

    private func postMediaKeyEvent(_ key: MediaKey, keyDown: Bool) -> Bool {
        let status = keyDown ? 0xA00 : 0xB00
        guard let event = NSEvent.otherEvent(
            with: .systemDefined,
            location: .zero,
            modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(status)),
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: 0,
            context: nil,
            subtype: 8,
            data1: (key.code << 16) | status,
            data2: -1
        ), let cgEvent = event.cgEvent else {
            return false
        }

        cgEvent.post(tap: CGEventTapLocation.cghidEventTap)
        return true
    }

    private func summary(for key: MediaKey) -> String {
        "Pressed the system \(key.displayName) media key."
    }

    private enum MediaKey {
        case playPause
        case next
        case previous

        var code: Int {
            switch self {
            case .playPause:
                return 16
            case .next:
                return 17
            case .previous:
                return 18
            }
        }

        var displayName: String {
            switch self {
            case .playPause:
                return "Play/Pause"
            case .next:
                return "Next"
            case .previous:
                return "Previous"
            }
        }
    }
}

struct AgentWindowStateSummary: Encodable {
    let stateToken: String
    let window: ResolvedWindowDTO
    let screenshot: AgentScreenshotSummary
    let focusedElement: FocusedElementDTO
    let tree: AgentTreeSummary
    let notes: [String]

    init(response: GetWindowStateResponse) {
        stateToken = response.stateToken
        window = response.window
        screenshot = AgentScreenshotSummary(screenshot: response.screenshot)
        focusedElement = response.focusedElement
        tree = AgentTreeSummary(tree: response.tree)
        notes = response.notes
    }
}

struct AgentScreenshotSummary: Encodable {
    let status: String
    let imagePath: String?
    let pixelWidth: Int?
    let pixelHeight: Int?
    let coordinateOrigin: CoordinateOrigin?
    let coordinateSpace: CoordinateSpaceName?
    let captureKind: String?
    let captureError: String?
    let attachedToModel: Bool

    init(screenshot: ScreenshotDTO) {
        status = screenshot.status
        imagePath = screenshot.image?.imagePath
        pixelWidth = screenshot.image?.pixelWidth
        pixelHeight = screenshot.image?.pixelHeight
        coordinateOrigin = screenshot.image?.coordinateOrigin
        coordinateSpace = screenshot.image?.coordinateSpace
        captureKind = screenshot.image?.captureKind
        captureError = screenshot.captureError
        attachedToModel = screenshot.image?.imagePath?.isEmpty == false
    }
}

struct AgentTreeSummary: Encodable {
    let nodeCount: Int
    let truncated: Bool
    let renderedTextPreview: String
    let importantNodes: [AgentNodeSummary]
    let nodes: [AgentNodeSummary]

    init(tree: AXPipelineV2TreeDTO) {
        nodeCount = tree.nodeCount
        truncated = tree.truncated
        renderedTextPreview = tree.renderedText.agentPreview(limit: 1_500)
        importantNodes = tree.nodes
            .filter(Self.isImportantNode)
            .prefix(80)
            .map(AgentNodeSummary.init)
        nodes = tree.nodes.prefix(200).map(AgentNodeSummary.init)
    }

    private static func isImportantNode(_ node: AXPipelineV2SurfaceNodeDTO) -> Bool {
        let role = node.displayRole.normalizedAgentText
        let text = [
            node.title,
            node.description,
            node.value?.preview
        ]
            .compactMap { $0?.normalizedAgentText }
            .joined(separator: " ")
        let hasVisibleText = text.isEmpty == false
        let hasAction = node.secondaryActions.isEmpty == false ||
            node.flags.contains { flag in
                let normalized = flag.normalizedAgentText
                return normalized.contains("action") ||
                    normalized.contains("focused") ||
                    normalized.contains("selected") ||
                    normalized.contains("settable")
            }

        return role.contains("button") ||
            role.contains("text field") ||
            role.contains("search") ||
            role.contains("combo") ||
            role.contains("link") ||
            role.contains("menu") ||
            role.contains("checkbox") ||
            role.contains("radio") ||
            role.contains("tab") ||
            role.contains("cell") ||
            role.contains("row") ||
            (hasVisibleText && hasAction)
    }
}

struct AgentNodeSummary: Encodable {
    let index: Int
    let role: String
    let title: String?
    let description: String?
    let valuePreview: String?
    let flags: [String]
    let secondaryActions: [String]
    let frameAppKit: RectDTO?

    init(node: AXPipelineV2SurfaceNodeDTO) {
        index = node.index
        role = node.displayRole
        title = node.title?.agentPreview(limit: 160)
        description = node.description?.agentPreview(limit: 160)
        valuePreview = node.value?.preview?.agentPreview(limit: 160)
        flags = node.flags
        secondaryActions = node.secondaryActions
        frameAppKit = node.frameAppKit
    }
}

func compactJSON<T: Encodable>(_ value: T) throws -> String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    let data = try encoder.encode(value)
    return String(data: data, encoding: .utf8) ?? "{}"
}

extension String {
    var normalizedAgentText: String {
        lowercased()
            .replacingOccurrences(of: #"[^\p{L}\p{N}\s\+\._-]+"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func agentPreview(limit: Int = 700) -> String {
        if count <= limit { return self }
        let end = index(startIndex, offsetBy: limit)
        return String(self[..<end]) + "...[truncated]"
    }
}
