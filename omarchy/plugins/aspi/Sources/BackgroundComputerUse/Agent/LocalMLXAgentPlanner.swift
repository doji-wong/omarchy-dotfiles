import Foundation

struct LocalMLXAgentPlanner: AgentPlanning {
    private let settingsStore: AgentSettingsStore

    init(settingsStore: AgentSettingsStore = .shared) {
        self.settingsStore = settingsStore
    }

    func run(request: AgentRunRequest) -> AgentRunResponse {
        let configuration = settingsStore.localModelConfiguration()
        let status = LocalModelRuntime.shared.status(configuration: configuration)
        guard status.ready else {
            return AgentRunResponse(
                contractVersion: ContractVersion.current,
                ok: false,
                status: .unavailable,
                summary: status.summary,
                steps: [],
                warnings: status.recovery
            )
        }

        let runtime = DesktopAgentToolRuntime(request: request)
        runtime.beginAgentRun()
        defer { runtime.finishAgentRun() }

        let client = LocalModelChatClient(configuration: configuration)
        let isDesktopQuestion = AgentPromptClassifier.isDesktopObservationPrompt(request.prompt)
        var messages = [
            LocalModelChatMessage(role: "system", content: instructions(maxSteps: runtime.maxSteps)),
            initialUserMessage(for: request, runtime: runtime),
        ]
        var finalSummary: String?
        var warnings: [String] = []
        var lastTool: String?
        var lastArgs = LocalModelToolArgs(raw: [:])

        do {
            for stepIndex in 0..<runtime.maxSteps {
                runtime.beginThinking(
                    status: thinkingStatus(
                        stepIndex: stepIndex,
                        lastTool: lastTool,
                        lastArgs: lastArgs,
                        isDesktopQuestion: isDesktopQuestion
                    )
                )
                let plan: LocalModelStepPlan
                do {
                    plan = try nextPlan(client: client, messages: &messages)
                    runtime.endThinking()
                } catch {
                    runtime.endThinking()
                    throw error
                }

                if plan.isFinish {
                    runtime.setCursorStatus(
                        AgentCursorStatusText.thinkingStatus("Creating response...", stepIndex: stepIndex)
                    )
                    finalSummary = plan.summary?.localNonEmpty ?? "Completed."
                    break
                }

                guard let tool = plan.tool?.localNonEmpty else {
                    throw AgentToolError.invalid("Local model did not choose a tool.")
                }

                runtime.setCursorStatus(
                    AgentCursorStatusText.thinkingStatus(
                        actionStatus(tool: tool, args: plan.args, summary: plan.summary),
                        stepIndex: stepIndex
                    )
                )
                let result = try execute(tool: tool, args: plan.args, runtime: runtime)
                lastTool = tool
                lastArgs = plan.args
                messages.append(LocalModelChatMessage(role: "assistant", content: plan.compactContent))
                messages.append(result.followUpMessage(tool: tool))
            }

            if finalSummary == nil {
                warnings.append("Local Gemma stopped because it reached the \(runtime.maxSteps)-step limit.")
                finalSummary = isDesktopQuestion
                    ? desktopQuestionFallbackSummary(for: request, runtime: runtime)
                    : "Local Gemma completed \(runtime.steps().count) desktop step\(runtime.steps().count == 1 ? "" : "s")."
            }

            return AgentRunResponse(
                contractVersion: ContractVersion.current,
                ok: true,
                status: .completed,
                summary: finalSummary ?? "Completed.",
                steps: runtime.steps(),
                warnings: runtime.warnings() + warnings
            )
        } catch {
            if isDesktopQuestion {
                var fallbackWarnings = runtime.warnings() + warnings
                fallbackWarnings.append("Local Gemma could not finish the answer, so Aspi used the latest desktop observation.")
                fallbackWarnings.append("Local model error: \(error.localizedDescription)")
                return AgentRunResponse(
                    contractVersion: ContractVersion.current,
                    ok: true,
                    status: .completed,
                    summary: desktopQuestionFallbackSummary(for: request, runtime: runtime),
                    steps: runtime.steps(),
                    warnings: fallbackWarnings
                )
            }
            let summary = "Local Gemma could not complete the request: \(error.localizedDescription)"
            runtime.showFailure(summary)
            return AgentRunResponse(
                contractVersion: ContractVersion.current,
                ok: false,
                status: .failed,
                summary: summary,
                steps: runtime.steps(),
                warnings: runtime.warnings() + warnings + ["Local model error: \(error.localizedDescription)"]
            )
        }
    }

    private func desktopQuestionFallbackSummary(
        for request: AgentRunRequest,
        runtime: DesktopAgentToolRuntime
    ) -> String {
        let context = runtime.initialDesktopContext(maxNodes: 350)
        let normalized = request.prompt.normalizedAgentText
        let visibleApps = context.runningApps
            .filter { $0.isHidden == false && $0.onscreenWindowCount > 0 }
            .prefix(8)
            .map(\.name)
        let frontmostApp = context.frontmostApp?.name
        let visibleWindowTitles = context.frontmostWindows
            .filter(\.isOnScreen)
            .prefix(6)
            .map { window -> String in
                let title = window.title.trimmingCharacters(in: .whitespacesAndNewlines)
                return title.isEmpty ? window.bundleID : title
            }
        let observedTitle = context.observedWindow?.window.title
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let renderedText = context.observedWindow?.tree.renderedTextPreview
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .agentPreview(limit: 260)

        if normalized.contains("window") || normalized.contains("open") {
            if visibleWindowTitles.isEmpty == false {
                return "I can see these visible windows: \(visibleWindowTitles.joined(separator: ", "))."
            }
            if visibleApps.isEmpty == false {
                return "I can see these apps with visible windows: \(visibleApps.joined(separator: ", "))."
            }
        }

        if normalized.contains("app") || normalized.contains("application") || normalized.contains("running") {
            if visibleApps.isEmpty == false {
                return "I can see these apps open: \(visibleApps.joined(separator: ", "))."
            }
        }

        var parts: [String] = []
        if let frontmostApp {
            parts.append("The frontmost app looks like \(frontmostApp).")
        }
        if let observedTitle, observedTitle.isEmpty == false {
            parts.append("The active window is \(observedTitle).")
        }
        if let renderedText, renderedText.isEmpty == false {
            parts.append("Visible text includes: \(renderedText)")
        }
        if parts.isEmpty == false {
            return parts.joined(separator: "\n")
        }
        if visibleApps.isEmpty == false {
            return "I can see these apps open: \(visibleApps.joined(separator: ", "))."
        }
        return "I could not identify a visible desktop window from the current context."
    }

    private func thinkingStatus(
        stepIndex: Int,
        lastTool: String?,
        lastArgs: LocalModelToolArgs,
        isDesktopQuestion: Bool
    ) -> String {
        func stepStatus(_ status: String) -> String {
            AgentCursorStatusText.thinkingStatus(status, stepIndex: stepIndex)
        }

        guard stepIndex > 0, let lastTool else {
            return stepStatus("Thinking...")
        }

        switch lastTool {
        case "search_web", "open_url", "search_site", "find_in_app":
            return stepStatus("Checking page...")
        case "clear_and_type", "type_in_terminal":
            return stepStatus("Checking text...")
        case "observe_desktop":
            return stepStatus(isDesktopQuestion ? "Reading screen..." : "Checking desktop...")
        case "get_window_state":
            if let target = cursorStatusTarget(from: lastArgs) {
                return stepStatus("Reading \(target)...")
            }
            return stepStatus("Reading window...")
        case "list_apps":
            return stepStatus("Checking open apps...")
        case "list_windows":
            if let target = cursorStatusTarget(from: lastArgs) {
                return stepStatus("Looking for \(target)...")
            }
            return stepStatus("Looking for windows...")
        case "open_app":
            if let target = cursorStatusTarget(from: lastArgs) {
                return stepStatus("Checking \(target)...")
            }
            return stepStatus("Checking app...")
        case "click", "type_text", "press_key", "set_value", "scroll", "perform_secondary_action":
            return stepStatus("Checking result...")
        case "highlight_window", "fetch_window", "drag", "resize", "set_window_frame":
            return stepStatus("Checking window...")
        case "music_control":
            return stepStatus("Checking playback...")
        default:
            return stepStatus(isDesktopQuestion ? "Creating response..." : "Thinking...")
        }
    }

    private func actionStatus(tool: String, args: LocalModelToolArgs, summary: String?) -> String {
        if let summary = summary?.localNonEmpty {
            return statusPhrase(fromSummary: summary)
        }

        switch tool {
        case "search_web":
            return cursorStatusTarget(from: args).map { "Searching \($0)..." } ?? "Searching web..."
        case "open_url":
            return cursorStatusTarget(from: args).map { "Opening \($0)..." } ?? "Opening site..."
        case "search_site":
            return cursorStatusTarget(from: args).map { "Searching \($0)..." } ?? "Searching site..."
        case "clear_and_type":
            return "Typing..."
        case "find_in_app":
            return cursorStatusTarget(from: args).map { "Finding \($0)..." } ?? "Searching in app..."
        case "type_in_terminal":
            return "Typing in Terminal..."
        case "observe_desktop":
            return "Reading screen..."
        case "get_window_state":
            return cursorStatusTarget(from: args).map { "Reading \($0)..." } ?? "Reading window..."
        case "list_apps":
            return "Checking open apps..."
        case "list_windows":
            return cursorStatusTarget(from: args).map { "Looking for \($0)..." } ?? "Looking for windows..."
        case "open_app":
            return cursorStatusTarget(from: args).map { "Opening \($0)..." } ?? "Opening app..."
        case "highlight_window":
            return cursorStatusTarget(from: args).map { "Showing \($0)..." } ?? "Showing window..."
        case "fetch_window":
            return cursorStatusTarget(from: args).map { "Fetching \($0)..." } ?? "Fetching window..."
        case "click":
            return "Clicking..."
        case "type_text":
            return "Typing..."
        case "press_key":
            return "Pressing key..."
        case "scroll":
            return "Scrolling..."
        case "set_value":
            return "Setting value..."
        case "perform_secondary_action":
            return "Using action..."
        case "drag", "resize", "set_window_frame":
            return "Arranging window..."
        case "music_control":
            return "Controlling music..."
        default:
            return "Working..."
        }
    }

    private func statusPhrase(fromSummary summary: String) -> String {
        let trimmed = summary.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.isEmpty == false else { return "Working..." }
        let withoutPunctuation = trimmed.trimmingCharacters(in: CharacterSet(charactersIn: ".! "))
        return withoutPunctuation.hasSuffix("...")
            ? withoutPunctuation
            : "\(withoutPunctuation)..."
    }

    private func cursorStatusTarget(from args: LocalModelToolArgs) -> String? {
        for key in ["app", "appHint", "query", "url"] {
            if let value = args.optionalString(key)?.localNonEmpty {
                return prettyCursorTarget(value)
            }
        }

        if let windowID = args.optionalString("window")?.localNonEmpty {
            return prettyWindowTarget(windowID)
        }

        return nil
    }

    private func prettyWindowTarget(_ raw: String) -> String {
        let normalized = raw.normalizedAgentText
        let known: [(needle: String, name: String)] = [
            ("safari", "Safari"),
            ("terminal", "Terminal"),
            ("spotify", "Spotify"),
            ("notes", "Notes"),
            ("finder", "Finder"),
            ("visual studio code", "Code"),
            ("vscode", "Code"),
            ("com.microsoft.vscode", "Code"),
            ("chrome", "Chrome"),
            ("google chrome", "Chrome"),
            ("arc", "Arc"),
            ("firefox", "Firefox"),
            ("messages", "Messages"),
            ("mail", "Mail"),
            ("calendar", "Calendar"),
            ("figma", "Figma"),
        ]

        if let match = known.first(where: { normalized.contains($0.needle) }) {
            return match.name
        }

        return "window"
    }

    private func prettyCursorTarget(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.isEmpty == false else { return "window" }

        let normalized = trimmed.normalizedAgentText
        switch normalized {
        case "google chrome", "chrome":
            return "Chrome"
        case "visual studio code", "vscode", "code":
            return "Code"
        case "apple music", "music", "itunes":
            return "Music"
        default:
            return trimmed
                .split(separator: " ")
                .map { word in
                    word.count <= 3 && word.uppercased() == word
                        ? String(word)
                        : word.prefix(1).uppercased() + String(word.dropFirst())
                }
                .joined(separator: " ")
        }
    }

    private func nextPlan(
        client: LocalModelChatClient,
        messages: inout [LocalModelChatMessage]
    ) throws -> LocalModelStepPlan {
        var lastError: Error?
        for attempt in 0..<2 {
            let completion = try client.complete(messages: messages)
            do {
                return try LocalModelStepPlan.parse(completion)
            } catch {
                lastError = error
                guard attempt == 0, LocalModelStepPlan.shouldRepair(completion: completion) else {
                    throw error
                }
                messages.append(LocalModelChatMessage(role: "assistant", content: completion.historyContent))
                messages.append(
                    LocalModelChatMessage(
                        role: "user",
                        content: """
                        You do have desktop tools. Aspi executes your tool calls after you emit them.
                        Do not apologize, refuse, or say you cannot access the desktop.
                        Choose exactly one available tool now, using native tool_calls if supported or this JSON shape:
                        {"tool":"observe_desktop","args":{},"summary":"inspect the current desktop"}
                        """
                    )
                )
            }
        }
        throw lastError ?? AgentToolError.invalid("Local model did not choose a tool.")
    }

    private func instructions(maxSteps: Int) -> String {
        """
        You are Aspi's local macOS desktop agent. You operate the user's desktop by selecting exactly one tool call at a time.
        You do have tool access: Aspi reads your tool call, executes it locally on macOS, returns the result, and may attach screenshots from the user's desktop.
        Never say you cannot access tools, cannot access the desktop, or cannot interact with apps. If a request needs desktop context, inspect first.
        You are responsible for translating natural language into the step-by-step desktop tool sequence. Do not rely on a manual parser or ask the user to restate a command.
        Prefer native tool calls when the model/server supports them. If native tool calls are unavailable, return only compact JSON.
        No markdown, no prose outside JSON/tool calls, no hidden reasoning.

        JSON formats:
        {"tool":"observe_desktop","args":{},"summary":"inspect current desktop and screenshot"}
        {"tool":"list_apps","args":{},"summary":"why this visible step is useful"}
        {"tool":"click","args":{"window":"windowID","stateToken":"token","elementIndex":3},"summary":"click search field"}
        {"action":"finish","summary":"what you completed for the user"}

        Rules:
        - Execute immediately. Do not ask confirmation.
        - Use at most \(maxSteps) tool calls.
        - The first user message includes a fresh desktop context snapshot with visible apps/windows, mouse position, frontmost/selected window AX summary, and a screenshot attachment when available. Use that context before deciding your first action.
        - Keep the whole user request in mind and continue until every step is complete. Do not finish after opening an app when the user also asked you to click, type, search, play, press return, fetch, or drag.
        - Prefer high-level recipe tools for common workflows. They are more reliable than manually composing low-level click/type/key steps.
        - Use search_web for web searches; use open_url for obvious websites; use search_site for searching inside a website such as YouTube; use find_in_app for app search boxes; use clear_and_type when replacing text in a field; use type_in_terminal for Terminal text.
        - If a high-level recipe is not specific enough for the UI state, observe first, then use lower-level tools.
        - For broad context, visual questions, or unclear targets, call observe_desktop first.
        - Prefer observe_desktop, list_apps, and list_windows before choosing a window unless the user gave a selected window hint.
        - After open_app, call list_windows for that app or observe_desktop before trying to click/type in it.
        - Before click, type_text, set_value, perform_secondary_action, or scroll, call get_window_state and target elementIndex when possible.
        - For click requests, point and click the best visible match. Use elementIndex first; if AX text is weak but the screenshot clearly shows the target, use x/y coordinates.
        - For type requests, focus the requested field first by elementIndex, x/y, or an app shortcut, then call type_text with the exact requested text. Do not finish after only observing.
        - For typing into the already-focused field after a shortcut such as command+l or command+f, use type_text with elementIndex omitted and focusAssistMode "focus_and_caret_end".
        - Re-observe with get_window_state after a mutating action if the next step depends on changed UI.
        - get_window_state and observe_desktop can attach screenshots. Use attached screenshots as visual context and AX nodes for precise elementIndex targeting.
        - If the user asks a question about the visible UI, inspect with observe_desktop or get_window_state, then finish with the answer in summary.
        - Use fetch_window to drag a requested window to the user's physical cursor.
        - Use music_control for play, pause, next, and previous media commands.
        - For websites or web searches, prefer search_web, open_url, or search_site. Those recipes activate a browser, clear the address field, type one final query/URL, and press return.
        - For "open YouTube" or a named website, use open_url with the obvious destination, such as youtube.com, openai.com, github.com, or spotify.com.
        - For "search YouTube for dogs", "find YouTube videos of dogs", or "open YouTube then search for dogs", use search_site {"site":"YouTube","query":"dogs"}. Do not open_url YouTube and then clear_and_type into the browser address bar.
        - For "search the web for mlx gemma", use search_web {"query":"mlx gemma"}.
        - For "open Spotify then play music", open_app Spotify, list_windows Spotify, optionally highlight_window the best Spotify window, then music_control play.
        - For "bring/fetch Terminal here then type echo hello", list_windows Terminal, fetch_window the best Terminal window, then type_in_terminal {"text":"echo hello"} or type_text into that Terminal window.
        - For "open Safari then click the address bar then type openai.com then press return", use open_url {"url":"openai.com","browser":"Safari"}.

        Available tools and required args:
        search_web {"query":"search text","browser":"Safari optional"}
        open_url {"url":"website or URL","browser":"Safari optional"}
        search_site {"site":"YouTube","query":"search text","browser":"Safari optional"}
        clear_and_type {"window":"windowID","stateToken":"token optional","elementIndex":1 optional,"text":"text to type","submit":false optional}
        find_in_app {"window":"windowID","query":"text to find"}
        type_in_terminal {"text":"text to type","submit":false optional}
        observe_desktop {"maxNodes":500 optional}
        list_apps {}
        list_windows {"app":"name or bundle id"}
        open_app {"app":"name or bundle id"}
        get_window_state {"window":"windowID","maxNodes":250}
        highlight_window {"window":"windowID","holdSeconds":1.2}
        fetch_window {"window":"windowID"}
        click {"window":"windowID","stateToken":"token optional","elementIndex":1 optional,"x":100 optional,"y":100 optional,"clickCount":1 optional,"mouseButton":"left optional"}
        scroll {"window":"windowID","stateToken":"token","elementIndex":1,"direction":"up|down|left|right","pages":1}
        perform_secondary_action {"window":"windowID","stateToken":"token","elementIndex":1,"action":"label","actionID":"optional"}
        drag {"window":"windowID","toX":100,"toY":100}
        resize {"window":"windowID","handle":"left|right|top|bottom|topLeft|topRight|bottomLeft|bottomRight","toX":100,"toY":100}
        set_window_frame {"window":"windowID","x":100,"y":100,"width":900,"height":700,"animate":true}
        type_text {"window":"windowID","stateToken":"token optional","elementIndex":1 optional,"text":"text to type","focusAssistMode":"focus_and_caret_end optional"}
        press_key {"window":"windowID","stateToken":"token optional","key":"command+f or return"}
        set_value {"window":"windowID","stateToken":"token","elementIndex":1,"value":"new value"}
        music_control {"action":"play|pause|playPause|next|previous","appHint":"Spotify optional"}
        """
    }

    private func initialUserMessage(for request: AgentRunRequest, runtime: DesktopAgentToolRuntime) -> LocalModelChatMessage {
        let context = runtime.initialDesktopContext(maxNodes: 650)
        let screenshotPath = context.observedWindow?.screenshot.imagePath?.trimmingCharacters(in: .whitespacesAndNewlines)
        let contextJSON = (try? compactJSON(context).agentPreview(limit: 6_000)) ?? "{}"
        let text = userPrompt(
            for: request,
            maxSteps: runtime.maxSteps,
            desktopContext: contextJSON,
            hasScreenshot: screenshotPath?.isEmpty == false
        )

        guard let screenshotPath, screenshotPath.isEmpty == false else {
            return LocalModelChatMessage(role: "user", content: text)
        }

        return LocalModelChatMessage(
            role: "user",
            parts: [
                .text(text + "\nThe screenshot for the observed window is attached. Use it as visual context."),
                .imageURL(screenshotPath),
            ]
        )
    }

    private func userPrompt(for request: AgentRunRequest, maxSteps: Int, desktopContext: String, hasScreenshot: Bool) -> String {
        let selected = request.selectedWindow?.isEmpty == false
            ? "Selected window hint: \(request.selectedWindow!)"
            : "No selected window hint."
        return """
        User request: \(request.prompt)
        \(selected)
        Step limit: \(maxSteps)

        Fresh desktop context captured before planning:
        \(desktopContext)

        Screenshot context: \(hasScreenshot ? "A screenshot of the observed selected/frontmost window is attached to this message." : "No initial screenshot was available. Call observe_desktop or get_window_state if visual context is needed.")
        """
    }

    private func runSearchWeb(args: LocalModelToolArgs, runtime: DesktopAgentToolRuntime) throws -> LocalModelToolResult {
        let query = try args.requiredString("query", "text")
        let browser = args.optionalString("browser")?.localNonEmpty ?? "Safari"
        let window = try activateBestWindow(app: browser, runtime: runtime)
        _ = try runtime.pressKey(window: window.windowID, stateToken: nil, key: "command+l")
        try clearFocusedField(window: window.windowID, runtime: runtime)
        let typeResponse = try runtime.typeText(
            window: window.windowID,
            stateToken: nil,
            elementIndex: nil,
            text: query,
            focusAssistMode: TypeTextFocusAssistModeDTO.none
        )
        guard typeResponse.ok else {
            throw AgentToolError.invalid(typeResponse.summary)
        }
        _ = try runtime.pressKey(window: window.windowID, stateToken: nil, key: "return")
        return try recipeToolResult(
            ok: true,
            recipe: "search_web",
            summary: "Searched the web for \(query).",
            windowID: window.windowID
        )
    }

    private func runOpenURL(args: LocalModelToolArgs, runtime: DesktopAgentToolRuntime) throws -> LocalModelToolResult {
        let rawURL = try args.requiredString("url", "query")
        let destination = normalizedWebDestination(rawURL)
        let browser = args.optionalString("browser")?.localNonEmpty ?? "Safari"
        let window = try activateBestWindow(app: browser, runtime: runtime)
        _ = try runtime.pressKey(window: window.windowID, stateToken: nil, key: "command+l")
        try clearFocusedField(window: window.windowID, runtime: runtime)
        let typeResponse = try runtime.typeText(
            window: window.windowID,
            stateToken: nil,
            elementIndex: nil,
            text: destination,
            focusAssistMode: TypeTextFocusAssistModeDTO.none
        )
        guard typeResponse.ok else {
            throw AgentToolError.invalid(typeResponse.summary)
        }
        _ = try runtime.pressKey(window: window.windowID, stateToken: nil, key: "return")
        return try recipeToolResult(
            ok: true,
            recipe: "open_url",
            summary: "Opened \(destination).",
            windowID: window.windowID
        )
    }

    private func runSearchSite(args: LocalModelToolArgs, runtime: DesktopAgentToolRuntime) throws -> LocalModelToolResult {
        let site = try args.requiredString("site", "website")
        let query = try args.requiredString("query", "text")
        let destination = try siteSearchDestination(site: site, query: query)
        let browser = args.optionalString("browser")?.localNonEmpty ?? "Safari"
        let window = try activateBestWindow(app: browser, runtime: runtime)
        _ = try runtime.pressKey(window: window.windowID, stateToken: nil, key: "command+l")
        try clearFocusedField(window: window.windowID, runtime: runtime)
        let typeResponse = try runtime.typeText(
            window: window.windowID,
            stateToken: nil,
            elementIndex: nil,
            text: destination,
            focusAssistMode: TypeTextFocusAssistModeDTO.none
        )
        guard typeResponse.ok else {
            throw AgentToolError.invalid(typeResponse.summary)
        }
        _ = try runtime.pressKey(window: window.windowID, stateToken: nil, key: "return")
        return try recipeToolResult(
            ok: true,
            recipe: "search_site",
            summary: "Searched \(site) for \(query).",
            windowID: window.windowID
        )
    }

    private func runClearAndType(args: LocalModelToolArgs, runtime: DesktopAgentToolRuntime) throws -> LocalModelToolResult {
        let window = try args.requiredString("window")
        let text = try args.requiredString("text", "value")
        let submit = args.optionalBool("submit") ?? false
        var warnings: [String] = []

        if let elementIndex = args.optionalInt("elementIndex") {
            let clearResponse = try runtime.setValue(
                window: window,
                stateToken: args.optionalString("stateToken"),
                elementIndex: elementIndex,
                value: ""
            )
            if clearResponse.ok == false {
                warnings.append("AX value clearing was not verified; fell back to keyboard selection before typing.")
                _ = try runtime.click(
                    window: window,
                    stateToken: args.optionalString("stateToken"),
                    elementIndex: elementIndex
                )
                try clearFocusedField(window: window, runtime: runtime)
                let response = try runtime.typeText(
                    window: window,
                    stateToken: nil,
                    elementIndex: nil,
                    text: text,
                    focusAssistMode: TypeTextFocusAssistModeDTO.none
                )
                guard response.ok else {
                    throw AgentToolError.invalid(response.summary)
                }
            } else {
                let response = try runtime.typeText(
                    window: window,
                    stateToken: nil,
                    elementIndex: elementIndex,
                    text: text,
                    focusAssistMode: .focusAndCaretEnd
                )
                guard response.ok else {
                    throw AgentToolError.invalid(response.summary)
                }
            }
        } else {
            try clearFocusedField(window: window, runtime: runtime)
            let response = try runtime.typeText(
                window: window,
                stateToken: nil,
                elementIndex: nil,
                text: text,
                focusAssistMode: TypeTextFocusAssistModeDTO.none
            )
            guard response.ok else {
                throw AgentToolError.invalid(response.summary)
            }
        }

        if submit {
            _ = try runtime.pressKey(window: window, stateToken: nil, key: "return")
        }

        warnings.forEach(runtime.recordWarning)
        return try recipeToolResult(
            ok: true,
            recipe: "clear_and_type",
            summary: submit ? "Replaced text and submitted it." : "Replaced text in the focused field.",
            windowID: window,
            warnings: warnings
        )
    }

    private func runFindInApp(args: LocalModelToolArgs, runtime: DesktopAgentToolRuntime) throws -> LocalModelToolResult {
        let window = try args.requiredString("window")
        let query = try args.requiredString("query", "text")
        _ = try runtime.pressKey(window: window, stateToken: nil, key: "command+f")
        try clearFocusedField(window: window, runtime: runtime)
        let response = try runtime.typeText(
            window: window,
            stateToken: nil,
            elementIndex: nil,
            text: query,
            focusAssistMode: TypeTextFocusAssistModeDTO.none
        )
        guard response.ok else {
            throw AgentToolError.invalid(response.summary)
        }
        return try recipeToolResult(
            ok: true,
            recipe: "find_in_app",
            summary: "Searched within the app for \(query).",
            windowID: window
        )
    }

    private func runTypeInTerminal(args: LocalModelToolArgs, runtime: DesktopAgentToolRuntime) throws -> LocalModelToolResult {
        let text = try args.requiredString("text", "command")
        let submit = args.optionalBool("submit") ?? false
        let window = try activateBestWindow(app: "Terminal", runtime: runtime)
        let response = try runtime.typeText(
            window: window.windowID,
            stateToken: nil,
            elementIndex: nil,
            text: text,
            focusAssistMode: .focusAndCaretEnd
        )
        guard response.ok else {
            throw AgentToolError.invalid(response.summary)
        }
        if submit {
            _ = try runtime.pressKey(window: window.windowID, stateToken: nil, key: "return")
        }
        return try recipeToolResult(
            ok: true,
            recipe: "type_in_terminal",
            summary: submit ? "Typed and submitted text in Terminal." : "Typed text in Terminal.",
            windowID: window.windowID
        )
    }

    private func activateBestWindow(app: String, runtime: DesktopAgentToolRuntime) throws -> WindowDTO {
        let openResponse = try runtime.openApp(query: app)
        if let window = bestUsableWindow(openResponse.windows) {
            return window
        }

        Thread.sleep(forTimeInterval: 0.35)
        let query = openResponse.bundleID ?? openResponse.appName ?? app
        let windows = try runtime.listWindows(app: query).windows
        if let window = bestUsableWindow(windows) {
            return window
        }

        throw AgentToolError.invalid("Opened \(openResponse.appName ?? app), but no visible window was available.")
    }

    private func bestUsableWindow(_ windows: [WindowDTO]) -> WindowDTO? {
        windows.first(where: { $0.isOnScreen && ($0.isFocused || $0.isMain) })
            ?? windows.first(where: { $0.isOnScreen && $0.isMinimized == false })
            ?? windows.first
    }

    private func clearFocusedField(window: String, runtime: DesktopAgentToolRuntime) throws {
        _ = try runtime.pressKey(window: window, stateToken: nil, key: "command+a")
        _ = try runtime.pressKey(window: window, stateToken: nil, key: "BackSpace")
    }

    private func normalizedWebDestination(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.isEmpty == false else { return raw }
        if trimmed.range(of: #"^[a-zA-Z][a-zA-Z0-9+\-.]*://"#, options: .regularExpression) != nil {
            return trimmed
        }

        let normalized = trimmed.normalizedAgentText
        let knownSites: [String: String] = [
            "youtube": "youtube.com",
            "you tube": "youtube.com",
            "openai": "openai.com",
            "chatgpt": "chatgpt.com",
            "google": "google.com",
            "gmail": "gmail.com",
            "github": "github.com",
            "spotify": "open.spotify.com",
            "figma": "figma.com",
            "notion": "notion.so",
            "reddit": "reddit.com",
            "x": "x.com",
            "twitter": "x.com",
        ]
        if let site = knownSites[normalized] {
            return site
        }
        if normalized.contains(" ") == false, normalized.contains(".") == false {
            return "\(normalized).com"
        }
        return trimmed
    }

    private func siteSearchDestination(site: String, query: String) throws -> String {
        let normalizedSite = site.normalizedAgentText
        let normalizedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard normalizedQuery.isEmpty == false else {
            throw AgentToolError.missing("query")
        }
        switch normalizedSite {
        case "youtube", "you tube", "youtube.com":
            return "youtube.com/results?search_query=\(urlQueryEscaped(normalizedQuery))"
        default:
            throw AgentToolError.invalid("Unsupported site search target: \(site). Supported target: YouTube.")
        }
    }

    private func urlQueryEscaped(_ raw: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        return raw.addingPercentEncoding(withAllowedCharacters: allowed) ?? raw
    }

    private func recipeToolResult(
        ok: Bool,
        recipe: String,
        summary: String,
        windowID: String?,
        warnings: [String] = []
    ) throws -> LocalModelToolResult {
        try LocalModelToolResult(text: compactJSON(
            LocalModelRecipeResponse(
                contractVersion: ContractVersion.current,
                ok: ok,
                recipe: recipe,
                summary: summary,
                windowID: windowID,
                warnings: warnings
            )
        ).agentPreview(limit: 4_000))
    }

    private func execute(
        tool: String,
        args: LocalModelToolArgs,
        runtime: DesktopAgentToolRuntime
    ) throws -> LocalModelToolResult {
        switch tool {
        case "search_web":
            return try runSearchWeb(args: args, runtime: runtime)
        case "open_url":
            return try runOpenURL(args: args, runtime: runtime)
        case "search_site":
            return try runSearchSite(args: args, runtime: runtime)
        case "clear_and_type":
            return try runClearAndType(args: args, runtime: runtime)
        case "find_in_app":
            return try runFindInApp(args: args, runtime: runtime)
        case "type_in_terminal":
            return try runTypeInTerminal(args: args, runtime: runtime)
        case "observe_desktop":
            let observation = try runtime.observeDesktop(maxNodes: args.optionalInt("maxNodes") ?? 500)
            return try LocalModelToolResult(
                text: compactJSON(observation).agentPreview(limit: 4_000),
                imageURL: observation.observedWindow?.screenshot.imagePath
            )
        case "list_apps":
            return try LocalModelToolResult(text: compactJSON(runtime.listApps()).agentPreview(limit: 4_000))
        case "list_windows":
            return try LocalModelToolResult(text: compactJSON(runtime.listWindows(app: args.requiredString("app"))).agentPreview(limit: 4_000))
        case "open_app":
            return try LocalModelToolResult(text: compactJSON(runtime.openApp(query: args.requiredString("app", "query"))).agentPreview(limit: 4_000))
        case "get_window_state":
            let response = try runtime.getWindowState(
                window: args.requiredString("window"),
                maxNodes: args.optionalInt("maxNodes") ?? 650,
                imageMode: .path
            )
            let summary = AgentWindowStateSummary(response: response)
            return try LocalModelToolResult(
                text: compactJSON(summary).agentPreview(limit: 4_000),
                imageURL: summary.screenshot.imagePath
            )
        case "highlight_window":
            return try LocalModelToolResult(text: compactJSON(
                runtime.highlightWindow(
                    window: args.requiredString("window"),
                    holdSeconds: args.optionalDouble("holdSeconds") ?? 1.2
                )
            ).agentPreview(limit: 4_000))
        case "fetch_window":
            return try LocalModelToolResult(text: compactJSON(runtime.fetchWindow(window: args.requiredString("window"))).agentPreview(limit: 4_000))
        case "click":
            return try LocalModelToolResult(text: compactJSON(
                runtime.click(
                    window: args.requiredString("window"),
                    stateToken: args.optionalString("stateToken"),
                    elementIndex: args.optionalInt("elementIndex"),
                    x: args.optionalDouble("x"),
                    y: args.optionalDouble("y"),
                    clickCount: args.optionalInt("clickCount"),
                    mouseButton: args.optionalString("mouseButton")
                )
            ).agentPreview(limit: 4_000))
        case "scroll":
            let rawDirection = try args.requiredString("direction")
            guard let direction = ScrollDirectionDTO(rawValue: rawDirection) else {
                throw AgentToolError.invalid("Unsupported scroll direction: \(rawDirection).")
            }
            return try LocalModelToolResult(text: compactJSON(
                runtime.scroll(
                    window: args.requiredString("window"),
                    stateToken: args.optionalString("stateToken"),
                    elementIndex: args.requiredInt("elementIndex"),
                    direction: direction,
                    pages: args.optionalInt("pages") ?? 1
                )
            ).agentPreview(limit: 4_000))
        case "perform_secondary_action":
            return try LocalModelToolResult(text: compactJSON(
                runtime.performSecondaryAction(
                    window: args.requiredString("window"),
                    stateToken: args.optionalString("stateToken"),
                    elementIndex: args.requiredInt("elementIndex"),
                    action: args.requiredString("action"),
                    actionID: args.optionalString("actionID")
                )
            ).agentPreview(limit: 4_000))
        case "drag":
            return try LocalModelToolResult(text: compactJSON(
                runtime.drag(
                    window: args.requiredString("window"),
                    toX: args.requiredDouble("toX"),
                    toY: args.requiredDouble("toY")
                )
            ).agentPreview(limit: 4_000))
        case "resize":
            let rawHandle = try args.requiredString("handle")
            guard let handle = ResizeHandleDTO(rawValue: rawHandle) else {
                throw AgentToolError.invalid("Unsupported resize handle: \(rawHandle).")
            }
            return try LocalModelToolResult(text: compactJSON(
                runtime.resize(
                    window: args.requiredString("window"),
                    handle: handle,
                    toX: args.requiredDouble("toX"),
                    toY: args.requiredDouble("toY")
                )
            ).agentPreview(limit: 4_000))
        case "set_window_frame":
            return try LocalModelToolResult(text: compactJSON(
                runtime.setWindowFrame(
                    window: args.requiredString("window"),
                    x: args.requiredDouble("x"),
                    y: args.requiredDouble("y"),
                    width: args.requiredDouble("width"),
                    height: args.requiredDouble("height"),
                    animate: args.optionalBool("animate") ?? true
                )
            ).agentPreview(limit: 4_000))
        case "type_text":
            return try LocalModelToolResult(text: compactJSON(
                runtime.typeText(
                    window: args.requiredString("window"),
                    stateToken: args.optionalString("stateToken"),
                    elementIndex: args.optionalInt("elementIndex"),
                    text: args.requiredString("text"),
                    focusAssistMode: args.optionalFocusAssistMode("focusAssistMode")
                )
            ).agentPreview(limit: 4_000))
        case "press_key":
            return try LocalModelToolResult(text: compactJSON(
                runtime.pressKey(
                    window: args.requiredString("window"),
                    stateToken: args.optionalString("stateToken"),
                    key: args.requiredString("key")
                )
            ).agentPreview(limit: 4_000))
        case "set_value":
            return try LocalModelToolResult(text: compactJSON(
                runtime.setValue(
                    window: args.requiredString("window"),
                    stateToken: args.optionalString("stateToken"),
                    elementIndex: args.requiredInt("elementIndex"),
                    value: args.requiredString("value")
                )
            ).agentPreview(limit: 4_000))
        case "music_control":
            return try LocalModelToolResult(text: compactJSON(
                runtime.musicControl(
                    action: args.requiredString("action"),
                    appHint: args.optionalString("appHint")
                )
            ).agentPreview(limit: 4_000))
        default:
            throw AgentToolError.invalid("Unsupported local model tool '\(tool)'.")
        }
    }
}

private struct LocalModelRecipeResponse: Encodable {
    let contractVersion: String
    let ok: Bool
    let recipe: String
    let summary: String
    let windowID: String?
    let warnings: [String]
}

private struct LocalModelToolResult {
    let text: String
    let imageURL: String?

    init(text: String, imageURL: String? = nil) {
        self.text = text
        self.imageURL = imageURL?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func followUpMessage(tool: String) -> LocalModelChatMessage {
        let body = """
        Tool result for \(tool):
        \(text.agentPreview(limit: 4_000))

        Continue with exactly one native tool call or compact JSON tool call. If the request is complete, finish with {"action":"finish","summary":"..."}.
        """
        guard let imageURL, imageURL.isEmpty == false else {
            return LocalModelChatMessage(role: "user", content: body)
        }
        return LocalModelChatMessage(
            role: "user",
            parts: [
                .text(body + "\nA screenshot from this observation is attached for visual context."),
                .imageURL(imageURL),
            ]
        )
    }
}

private enum LocalModelDesktopToolSchema {
    static var tools: [[String: Any]] {
        [
            tool("search_web", "High-level recipe: open or activate a browser, clear its address/search field, type a web search query, and press return.", [
                "query": string("Search query to type exactly."),
                "browser": string("Optional browser app name or bundle ID, default Safari."),
            ], required: ["query"]),
            tool("open_url", "High-level recipe: open or activate a browser, clear its address field, type an obvious website/URL, and press return.", [
                "url": string("Website, domain, or URL to open."),
                "browser": string("Optional browser app name or bundle ID, default Safari."),
            ], required: ["url"]),
            tool("search_site", "High-level recipe: search inside a supported website such as YouTube by navigating directly to that site's search results. Use instead of open_url plus typing when the user asks for YouTube videos or site-specific search.", [
                "site": string("Supported website name, currently YouTube."),
                "query": string("Search query to run on the site."),
                "browser": string("Optional browser app name or bundle ID, default Safari."),
            ], required: ["site", "query"]),
            tool("clear_and_type", "High-level recipe: replace text in a focused field or AX text element, optionally pressing return afterwards.", [
                "window": string("Window ID."),
                "stateToken": string("Optional state token from get_window_state."),
                "elementIndex": integer("Optional AX text element index."),
                "text": string("Text to type exactly."),
                "submit": boolean("Whether to press return after typing."),
            ], required: ["window", "text"]),
            tool("find_in_app", "High-level recipe: press Command-F in a window, clear the find/search field, and type a query.", [
                "window": string("Window ID."),
                "query": string("Find/search query to type exactly."),
            ], required: ["window", "query"]),
            tool("type_in_terminal", "High-level recipe: open or activate Terminal and type text into the active terminal prompt, optionally pressing return.", [
                "text": string("Text to type exactly."),
                "submit": boolean("Whether to press return after typing."),
            ], required: ["text"]),
            tool("observe_desktop", "Observe the current desktop, frontmost app/windows, mouse location, and selected/frontmost window screenshot when available.", [
                "maxNodes": integer("Maximum AX nodes for the observed window."),
            ]),
            tool("list_apps", "List visible and targetable running macOS apps.", [:]),
            tool("list_windows", "List live windows for an app name or bundle ID.", [
                "app": string("App name or bundle ID."),
            ], required: ["app"]),
            tool("open_app", "Open or activate an installed macOS application.", [
                "app": string("App name or bundle ID."),
            ], required: ["app"]),
            tool("get_window_state", "Read Accessibility state and attach a screenshot for a window. Use before element-targeted actions.", [
                "window": string("Window ID."),
                "maxNodes": integer("Maximum AX nodes to return."),
            ], required: ["window"]),
            tool("highlight_window", "Bring visual attention to a window.", [
                "window": string("Window ID."),
                "holdSeconds": number("How long to keep the highlight visible."),
            ], required: ["window"]),
            tool("fetch_window", "Drag a window smoothly to the user's current physical cursor.", [
                "window": string("Window ID."),
            ], required: ["window"]),
            tool("click", "Click an AX elementIndex or model-facing screenshot coordinate inside a window.", [
                "window": string("Window ID."),
                "stateToken": string("Optional state token from get_window_state."),
                "elementIndex": integer("AX element index to click."),
                "x": number("Model-facing screenshot x coordinate."),
                "y": number("Model-facing screenshot y coordinate."),
                "clickCount": integer("Click count, usually 1."),
                "mouseButton": string("Mouse button.", enumValues: ["left"]),
            ], required: ["window"]),
            tool("scroll", "Scroll a target element in a window.", [
                "window": string("Window ID."),
                "stateToken": string("State token from get_window_state."),
                "elementIndex": integer("AX element index to scroll."),
                "direction": string("Scroll direction.", enumValues: ["up", "down", "left", "right"]),
                "pages": integer("Number of pages to scroll."),
            ], required: ["window", "elementIndex", "direction"]),
            tool("perform_secondary_action", "Run a semantic secondary/default AX action on an element.", [
                "window": string("Window ID."),
                "stateToken": string("State token from get_window_state."),
                "elementIndex": integer("AX element index."),
                "action": string("Visible action label."),
                "actionID": string("Optional action identifier."),
            ], required: ["window", "elementIndex", "action"]),
            tool("drag", "Drag/move a window to an AppKit point.", [
                "window": string("Window ID."),
                "toX": number("Destination AppKit x coordinate."),
                "toY": number("Destination AppKit y coordinate."),
            ], required: ["window", "toX", "toY"]),
            tool("resize", "Resize a window by dragging a resize handle to an AppKit point.", [
                "window": string("Window ID."),
                "handle": string("Resize handle.", enumValues: ["left", "right", "top", "bottom", "topLeft", "topRight", "bottomLeft", "bottomRight"]),
                "toX": number("Destination AppKit x coordinate."),
                "toY": number("Destination AppKit y coordinate."),
            ], required: ["window", "handle", "toX", "toY"]),
            tool("set_window_frame", "Set a window frame directly.", [
                "window": string("Window ID."),
                "x": number("AppKit x coordinate."),
                "y": number("AppKit y coordinate."),
                "width": number("Window width."),
                "height": number("Window height."),
                "animate": boolean("Whether to animate the move/resize."),
            ], required: ["window", "x", "y", "width", "height"]),
            tool("type_text", "Type text into a text element or the focused text field.", [
                "window": string("Window ID."),
                "stateToken": string("Optional state token from get_window_state."),
                "elementIndex": integer("AX text element index."),
                "text": string("Text to type."),
                "focusAssistMode": string("Optional focus assist mode.", enumValues: ["focus_and_caret_end"]),
            ], required: ["window", "text"]),
            tool("press_key", "Press a keyboard key or shortcut chord in a window.", [
                "window": string("Window ID."),
                "stateToken": string("Optional state token from get_window_state."),
                "key": string("Key or shortcut chord, such as command+f or return."),
            ], required: ["window", "key"]),
            tool("set_value", "Set the value of an AX text/value element.", [
                "window": string("Window ID."),
                "stateToken": string("State token from get_window_state."),
                "elementIndex": integer("AX element index."),
                "value": string("New value."),
            ], required: ["window", "elementIndex", "value"]),
            tool("music_control", "Use the system media key behavior for play, pause, next, or previous.", [
                "action": string("Music action.", enumValues: ["play", "pause", "playPause", "next", "previous"]),
                "appHint": string("Optional app hint, such as Spotify."),
            ], required: ["action"]),
        ]
    }

    private static func tool(
        _ name: String,
        _ description: String,
        _ properties: [String: Any],
        required: [String] = []
    ) -> [String: Any] {
        [
            "type": "function",
            "function": [
                "name": name,
                "description": description,
                "parameters": [
                    "type": "object",
                    "properties": properties,
                    "required": required,
                ],
            ],
        ]
    }

    private static func string(_ description: String, enumValues: [String]? = nil) -> [String: Any] {
        var schema: [String: Any] = [
            "type": "string",
            "description": description,
        ]
        if let enumValues {
            schema["enum"] = enumValues
        }
        return schema
    }

    private static func integer(_ description: String) -> [String: Any] {
        [
            "type": "integer",
            "description": description,
        ]
    }

    private static func number(_ description: String) -> [String: Any] {
        [
            "type": "number",
            "description": description,
        ]
    }

    private static func boolean(_ description: String) -> [String: Any] {
        [
            "type": "boolean",
            "description": description,
        ]
    }
}

private struct LocalModelChatClient {
    let configuration: LocalModelConfiguration

    func complete(messages: [LocalModelChatMessage]) throws -> LocalModelCompletion {
        do {
            return try complete(messages: messages, includeTools: true)
        } catch {
            if isLikelyToolSchemaRejection(error) {
                return try complete(messages: messages, includeTools: false)
            }
            throw error
        }
    }

    private func complete(messages: [LocalModelChatMessage], includeTools: Bool) throws -> LocalModelCompletion {
        guard let url = configuration.chatCompletionsURL else {
            throw AgentToolError.invalid("Local model server URL is invalid.")
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        var body: [String: Any] = [
            "model": configuration.modelID,
            "messages": messages.map(\.jsonObject),
            "temperature": 0,
            "max_tokens": 1_100,
            "stream": false,
        ]
        if includeTools {
            body["tools"] = LocalModelDesktopToolSchema.tools
            body["tool_choice"] = "auto"
            body["parallel_tool_calls"] = false
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let result = try LocalModelHTTPTransport.request(request, timeout: 90)
        guard (200..<300).contains(result.statusCode) else {
            let body = String(data: result.data, encoding: .utf8) ?? ""
            throw AgentToolError.invalid("Local model server returned HTTP \(result.statusCode): \(body.agentPreview(limit: 500))")
        }
        let decoded = try JSONDecoder().decode(LocalModelChatResponse.self, from: result.data)
        guard let message = decoded.choices.first?.message else {
            throw AgentToolError.invalid("Local model response did not include a message.")
        }
        return LocalModelCompletion(
            content: message.content?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
            toolCalls: message.toolCalls ?? []
        )
    }

    private func isLikelyToolSchemaRejection(_ error: Error) -> Bool {
        let message = error.localizedDescription.normalizedAgentText
        return message.contains("tool") ||
            message.contains("tools") ||
            message.contains("tool_choice") ||
            message.contains("chat template") ||
            message.contains("template") ||
            message.contains("schema") ||
            message.contains("http 400") ||
            message.contains("http 422") ||
            message.contains("http 500")
    }
}

private struct LocalModelChatMessage {
    let role: String
    let content: LocalModelChatContent

    init(role: String, content: String) {
        self.role = role
        self.content = .text(content)
    }

    init(role: String, parts: [LocalModelChatPart]) {
        self.role = role
        self.content = .parts(parts)
    }

    var jsonObject: [String: Any] {
        [
            "role": role,
            "content": content.jsonValue,
        ]
    }
}

private enum LocalModelChatContent {
    case text(String)
    case parts([LocalModelChatPart])

    var jsonValue: Any {
        switch self {
        case let .text(text):
            return text
        case let .parts(parts):
            return parts.map(\.jsonObject)
        }
    }
}

private enum LocalModelChatPart {
    case text(String)
    case imageURL(String)

    var jsonObject: [String: Any] {
        switch self {
        case let .text(text):
            return [
                "type": "text",
                "text": text,
            ]
        case let .imageURL(url):
            return [
                "type": "image_url",
                "image_url": [
                    "url": url,
                ],
            ]
        }
    }
}

private struct LocalModelCompletion {
    let content: String
    let toolCalls: [LocalModelToolCall]

    var historyContent: String {
        if content.isEmpty == false {
            return content
        }
        guard toolCalls.isEmpty == false else { return "" }
        let calls = toolCalls
            .map { "\($0.function.name)(\($0.function.arguments))" }
            .joined(separator: ", ")
        return "Tool calls: \(calls)"
    }
}

private struct LocalModelChatResponse: Decodable {
    let choices: [Choice]

    struct Choice: Decodable {
        let message: Message
    }

    struct Message: Decodable {
        let content: String?
        let toolCalls: [LocalModelToolCall]?

        enum CodingKeys: String, CodingKey {
            case content
            case toolCalls = "tool_calls"
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            if let value = try? container.decodeIfPresent(String.self, forKey: .content) {
                content = value
            } else if let value = try? container.decodeIfPresent(LocalModelJSONValue.self, forKey: .content) {
                content = value.compactString
            } else {
                content = nil
            }
            toolCalls = try? container.decodeIfPresent([LocalModelToolCall].self, forKey: .toolCalls)
        }
    }
}

private struct LocalModelToolCall: Decodable {
    let function: Function

    struct Function: Decodable {
        let name: String
        let arguments: String

        enum CodingKeys: String, CodingKey {
            case name
            case arguments
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            name = try container.decode(String.self, forKey: .name)
            if let value = try? container.decodeIfPresent(String.self, forKey: .arguments) {
                arguments = value
            } else if let value = try? container.decodeIfPresent(LocalModelJSONValue.self, forKey: .arguments) {
                arguments = value.jsonString
            } else {
                arguments = "{}"
            }
        }
    }
}

private enum LocalModelJSONValue: Decodable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case object([String: LocalModelJSONValue])
    case array([LocalModelJSONValue])
    case null

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([String: LocalModelJSONValue].self) {
            self = .object(value)
        } else if let value = try? container.decode([LocalModelJSONValue].self) {
            self = .array(value)
        } else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unsupported JSON value.")
        }
    }

    var compactString: String {
        switch self {
        case let .string(value):
            return value
        case .null:
            return ""
        default:
            return jsonString
        }
    }

    var jsonString: String {
        guard JSONSerialization.isValidJSONObject(jsonObject),
              let data = try? JSONSerialization.data(withJSONObject: jsonObject, options: [.sortedKeys]),
              let string = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return string
    }

    private var jsonObject: Any {
        switch self {
        case let .string(value):
            return value
        case let .number(value):
            return value
        case let .bool(value):
            return value
        case let .object(value):
            return value.mapValues(\.jsonObject)
        case let .array(value):
            return value.map(\.jsonObject)
        case .null:
            return NSNull()
        }
    }
}

private struct LocalModelStepPlan {
    let action: String?
    let tool: String?
    let args: LocalModelToolArgs
    let summary: String?
    let compactContent: String

    var isFinish: Bool {
        let normalizedAction = action?.normalizedAgentText
        let normalizedTool = tool?.normalizedAgentText
        return normalizedAction == "finish" ||
            normalizedAction == "done" ||
            normalizedTool == "finish" ||
            normalizedTool == "done"
    }

    static func parse(_ completion: LocalModelCompletion) throws -> LocalModelStepPlan {
        if let toolCall = completion.toolCalls.first {
            return try parse(toolCall)
        }
        if let nativeCall = try GemmaNativeToolCallParser.parseFirst(in: completion.content) {
            return LocalModelStepPlan(
                action: nil,
                tool: nativeCall.name,
                args: LocalModelToolArgs(raw: nativeCall.arguments),
                summary: nil,
                compactContent: nativeCall.compactContent
            )
        }
        return try parseJSONContent(completion.content)
    }

    static func shouldRepair(completion: LocalModelCompletion) -> Bool {
        guard completion.toolCalls.isEmpty else { return false }
        let normalized = completion.content.normalizedAgentText
        return normalized.isEmpty ||
            normalized.contains("no tool") ||
            normalized.contains("cannot access") ||
            normalized.contains("can t access") ||
            normalized.contains("do not have access") ||
            normalized.contains("don t have access") ||
            normalized.contains("unable to interact") ||
            normalized.contains("i cannot") ||
            normalized.contains("i can t")
    }

    private static func parse(_ toolCall: LocalModelToolCall) throws -> LocalModelStepPlan {
        let data = Data(toolCall.function.arguments.utf8)
        let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        return LocalModelStepPlan(
            action: nil,
            tool: toolCall.function.name,
            args: LocalModelToolArgs(raw: object ?? [:]),
            summary: nil,
            compactContent: "{\"tool\":\"\(toolCall.function.name)\",\"args\":\(toolCall.function.arguments)}".agentPreview(limit: 1_200)
        )
    }

    private static func parseJSONContent(_ content: String) throws -> LocalModelStepPlan {
        let jsonText = try extractJSONObject(from: content)
        guard let data = jsonText.data(using: .utf8),
              let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw AgentToolError.invalid("Local model returned invalid JSON.")
        }
        return LocalModelStepPlan(
            action: object["action"] as? String,
            tool: object["tool"] as? String,
            args: LocalModelToolArgs(raw: object["args"] as? [String: Any] ?? [:]),
            summary: object["summary"] as? String,
            compactContent: jsonText.agentPreview(limit: 1_200)
        )
    }

    private static func extractJSONObject(from content: String) throws -> String {
        if let start = content.firstIndex(of: "{"),
           let end = content.lastIndex(of: "}"),
           start <= end {
            return String(content[start...end])
        }
        throw AgentToolError.invalid("Local model response was not a JSON object: \(content.agentPreview(limit: 300))")
    }
}

struct GemmaNativeToolCall {
    let name: String
    let arguments: [String: Any]

    var compactContent: String {
        let object: [String: Any] = [
            "tool": name,
            "args": arguments,
        ]
        guard JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]),
              let string = String(data: data, encoding: .utf8) else {
            return "{\"tool\":\"\(name)\",\"args\":{}}"
        }
        return string.agentPreview(limit: 1_200)
    }
}

enum GemmaNativeToolCallParser {
    static func parseFirst(in content: String) throws -> GemmaNativeToolCall? {
        let markerPairs = [
            ("<|tool_call>", "<tool_call|>"),
            ("<start_function_call>", "<end_function_call>"),
        ]

        for markers in markerPairs {
            guard let start = content.range(of: markers.0),
                  let end = content.range(of: markers.1, range: start.upperBound..<content.endIndex) else {
                continue
            }
            let body = String(content[start.upperBound..<end.lowerBound])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if let call = try parseBody(body) {
                return call
            }
        }

        return nil
    }

    private static func parseBody(_ body: String) throws -> GemmaNativeToolCall? {
        guard body.hasPrefix("call:") else { return nil }
        let afterPrefix = body.index(body.startIndex, offsetBy: 5)
        guard let openBrace = body[afterPrefix...].firstIndex(of: "{") else {
            let name = String(body[afterPrefix...]).trimmingCharacters(in: .whitespacesAndNewlines)
            return name.isEmpty ? nil : GemmaNativeToolCall(name: name, arguments: [:])
        }
        guard let closeBrace = body.lastIndex(of: "}"), closeBrace > openBrace else {
            throw AgentToolError.invalid("Gemma native tool call had malformed arguments.")
        }

        let name = String(body[afterPrefix..<openBrace]).trimmingCharacters(in: .whitespacesAndNewlines)
        guard name.isEmpty == false else {
            throw AgentToolError.invalid("Gemma native tool call did not include a function name.")
        }

        let argsStart = body.index(after: openBrace)
        let argsText = String(body[argsStart..<closeBrace])
        return GemmaNativeToolCall(
            name: name,
            arguments: parseArguments(argsText)
        )
    }

    private static func parseArguments(_ text: String) -> [String: Any] {
        var result: [String: Any] = [:]
        var cursor = text.startIndex

        while cursor < text.endIndex {
            skipSeparators(in: text, cursor: &cursor)
            guard cursor < text.endIndex else { break }
            guard let colon = text[cursor...].firstIndex(of: ":") else { break }

            let key = String(text[cursor..<colon])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            cursor = text.index(after: colon)
            skipWhitespace(in: text, cursor: &cursor)

            let value = parseValue(in: text, cursor: &cursor)
            if key.isEmpty == false {
                result[key] = cast(value)
            }

            if cursor < text.endIndex, text[cursor] == "," {
                cursor = text.index(after: cursor)
            }
        }

        return result
    }

    private static func parseValue(in text: String, cursor: inout String.Index) -> String {
        let quoteToken = "<|\"|>"
        let escapeToken = "<escape>"

        if text[cursor...].hasPrefix(quoteToken) {
            cursor = text.index(cursor, offsetBy: quoteToken.count)
            let start = cursor
            if let end = text[cursor...].range(of: quoteToken)?.lowerBound {
                cursor = text.index(end, offsetBy: quoteToken.count)
                return String(text[start..<end])
            }
            cursor = text.endIndex
            return String(text[start..<text.endIndex])
        }

        if text[cursor...].hasPrefix(escapeToken) {
            cursor = text.index(cursor, offsetBy: escapeToken.count)
            let start = cursor
            if let end = text[cursor...].range(of: escapeToken)?.lowerBound {
                cursor = text.index(end, offsetBy: escapeToken.count)
                return String(text[start..<end])
            }
            cursor = text.endIndex
            return String(text[start..<text.endIndex])
        }

        let start = cursor
        var depth = 0
        while cursor < text.endIndex {
            let character = text[cursor]
            if character == "{" || character == "[" {
                depth += 1
            } else if character == "}" || character == "]" {
                depth = max(0, depth - 1)
            } else if character == "," && depth == 0 {
                break
            }
            cursor = text.index(after: cursor)
        }
        return String(text[start..<cursor]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func skipSeparators(in text: String, cursor: inout String.Index) {
        while cursor < text.endIndex {
            let character = text[cursor]
            if character == "," || character.isWhitespace {
                cursor = text.index(after: cursor)
            } else {
                break
            }
        }
    }

    private static func skipWhitespace(in text: String, cursor: inout String.Index) {
        while cursor < text.endIndex, text[cursor].isWhitespace {
            cursor = text.index(after: cursor)
        }
    }

    private static func cast(_ rawValue: String) -> Any {
        let value = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("\""), value.hasSuffix("\""), value.count >= 2 {
            return String(value.dropFirst().dropLast())
        }
        switch value.normalizedAgentText {
        case "true":
            return true
        case "false":
            return false
        default:
            break
        }
        if let intValue = Int(value) {
            return intValue
        }
        if let doubleValue = Double(value) {
            return doubleValue
        }
        if let data = value.data(using: .utf8),
           let jsonValue = try? JSONSerialization.jsonObject(with: data) {
            return jsonValue
        }
        return value
    }
}

private struct LocalModelToolArgs {
    let raw: [String: Any]

    func requiredString(_ names: String...) throws -> String {
        for name in names {
            if let value = optionalString(name), value.isEmpty == false {
                return value
            }
        }
        throw AgentToolError.missing(names.first ?? "string")
    }

    func requiredInt(_ name: String) throws -> Int {
        guard let value = optionalInt(name) else {
            throw AgentToolError.missing(name)
        }
        return value
    }

    func requiredDouble(_ name: String) throws -> Double {
        guard let value = optionalDouble(name) else {
            throw AgentToolError.missing(name)
        }
        return value
    }

    func optionalString(_ name: String) -> String? {
        if let value = raw[name] as? String {
            return value.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let value = raw[name] as? NSNumber {
            return value.stringValue
        }
        return nil
    }

    func optionalInt(_ name: String) -> Int? {
        if let value = raw[name] as? Int {
            return value
        }
        if let value = raw[name] as? NSNumber {
            return value.intValue
        }
        if let value = raw[name] as? String {
            return Int(value.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return nil
    }

    func optionalDouble(_ name: String) -> Double? {
        if let value = raw[name] as? Double {
            return value
        }
        if let value = raw[name] as? NSNumber {
            return value.doubleValue
        }
        if let value = raw[name] as? String {
            return Double(value.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return nil
    }

    func optionalBool(_ name: String) -> Bool? {
        if let value = raw[name] as? Bool {
            return value
        }
        if let value = raw[name] as? NSNumber {
            return value.boolValue
        }
        if let value = raw[name] as? String {
            switch value.normalizedAgentText {
            case "true", "yes", "1":
                return true
            case "false", "no", "0":
                return false
            default:
                return nil
            }
        }
        return nil
    }

    func optionalFocusAssistMode(_ name: String) -> TypeTextFocusAssistModeDTO? {
        guard let raw = optionalString(name), raw.isEmpty == false else {
            return nil
        }
        return TypeTextFocusAssistModeDTO(rawValue: raw)
    }
}

private extension String {
    var localNonEmpty: String? {
        let value = trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}
