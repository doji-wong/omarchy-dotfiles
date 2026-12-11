import Foundation

enum AgentFollowUpSuggestionProvider {
    static func suggestedActions(
        for request: AgentRunRequest,
        response: AgentRunResponse
    ) -> [AgentSuggestedActionDTO] {
        guard response.ok,
              response.status == .completed,
              response.steps.count > 1 else {
            return []
        }

        let prompt = request.prompt.normalizedAgentText
        let tools = Set(response.steps.map(\.tool))
        let context = currentContext(for: request)
        var actions: [AgentSuggestedActionDTO] = []

        func add(_ title: String, _ prompt: String, _ symbolName: String) {
            let normalizedPrompt = prompt.normalizedAgentText
            guard normalizedPrompt.isEmpty == false,
                  actions.contains(where: { $0.prompt.normalizedAgentText == normalizedPrompt || $0.title == title }) == false else {
                return
            }
            actions.append(AgentSuggestedActionDTO(title: title, prompt: prompt, symbolName: symbolName))
        }

        add(
            "Suggest next steps",
            "look at \(context.targetDescription) and suggest the best next actions",
            "sparkles"
        )

        if isBrowserContext(context) || isWebOrSearchTask(prompt: prompt, tools: tools) {
            add(
                context.windowTitle.map { "Summarize \($0.nativeFollowUpTitle(limit: 22))" } ?? "Summarize page",
                "summarize \(context.targetDescription)",
                "doc.text.magnifyingglass"
            )
            add(
                "Find on page",
                "find something on \(context.targetDescription)",
                "magnifyingglass"
            )
            add(
                "Scroll down",
                "scroll down in \(context.targetDescription)",
                "arrow.down"
            )
        } else if isTextEntryContext(context) || isTextEntryTask(prompt: prompt, tools: tools) {
            add(
                "Check text",
                "look at \(context.targetDescription) and tell me if the text looks right",
                "checkmark.circle"
            )
            add(
                "Submit",
                "press return in \(context.targetDescription)",
                "return"
            )
            add(
                "Clear field",
                "clear the focused text field",
                "delete.left"
            )
        } else if isMusicContext(context) || isMusicTask(prompt: prompt, tools: tools) {
            add(
                "Pause",
                "pause music",
                "pause.circle"
            )
            add(
                "Next track",
                "skip to the next track",
                "forward.end"
            )
            add(
                "Check playback",
                "tell me what is currently playing",
                "music.note.list"
            )
        } else if isWindowTask(prompt: prompt, tools: tools) {
            add(
                "Inspect window",
                "look at \(context.targetDescription) and tell me what I can do next",
                "rectangle.and.text.magnifyingglass"
            )
            add(
                "Fetch here",
                "fetch \(context.targetDescription) to my cursor",
                "arrow.down.right.and.arrow.up.left"
            )
            add(
                "Resize window",
                "resize \(context.targetDescription) to a comfortable size",
                "arrow.up.left.and.arrow.down.right"
            )
        }

        if actions.count < 3 {
            add(
                "Read screen",
                "read \(context.targetDescription) and summarize what changed",
                "eye"
            )
        }
        if actions.count < 3 {
            add(
                "Highlight target",
                "highlight \(context.targetDescription)",
                "scope"
            )
        }

        return Array(actions.prefix(4))
    }

    private static func isWebOrSearchTask(prompt: String, tools: Set<String>) -> Bool {
        tools.contains("search_web") ||
            tools.contains("open_url") ||
            tools.contains("search_site") ||
            prompt.contains("web") ||
            prompt.contains("google") ||
            prompt.contains("search") ||
            prompt.contains("youtube") ||
            prompt.contains("page") ||
            prompt.contains("website")
    }

    private static func isTextEntryTask(prompt: String, tools: Set<String>) -> Bool {
        tools.contains("type_text") ||
            tools.contains("set_value") ||
            tools.contains("clear_and_type") ||
            tools.contains("type_in_terminal") ||
            prompt.contains("type") ||
            prompt.contains("write") ||
            prompt.contains("fill") ||
            prompt.contains("enter ")
    }

    private static func isMusicTask(prompt: String, tools: Set<String>) -> Bool {
        tools.contains("music_control") ||
            prompt.contains("music") ||
            prompt.contains("spotify") ||
            prompt.contains("playback") ||
            prompt.contains("song") ||
            prompt.contains("track")
    }

    private static func isWindowTask(prompt: String, tools: Set<String>) -> Bool {
        tools.contains("open_app") ||
            tools.contains("highlight_window") ||
            tools.contains("fetch_window") ||
            tools.contains("list_windows") ||
            tools.contains("drag") ||
            tools.contains("resize") ||
            tools.contains("set_window_frame") ||
            prompt.contains("window") ||
            prompt.contains("app") ||
            prompt.contains("open") ||
            prompt.contains("fetch") ||
            prompt.contains("highlight")
    }

    private static func currentContext(for request: AgentRunRequest) -> FollowUpContext {
        let runtime = DesktopAgentToolRuntime(
            request: AgentRunRequest(
                prompt: request.prompt,
                selectedWindow: request.selectedWindow,
                mode: nil,
                cursor: nil,
                maxSteps: 1
            )
        )
        let observation = runtime.initialDesktopContext(maxNodes: 260)
        let observedWindow = observation.observedWindow?.window
        let windowTitle = observedWindow?.title.nilIfEmpty ?? observation.frontmostWindows.first?.title.nilIfEmpty
        let bundleID = observedWindow?.bundleID ?? observation.frontmostApp?.bundleID
        let appName = observation.frontmostApp?.name.nilIfEmpty ?? appNameFromBundleID(bundleID)
        let renderedText = observation.observedWindow?.tree.renderedTextPreview.nilIfEmpty
        let focusedRole = observation.observedWindow?.focusedElement.displayRole?.nilIfEmpty
        return FollowUpContext(
            appName: appName,
            bundleID: bundleID,
            windowTitle: windowTitle,
            renderedText: renderedText,
            focusedRole: focusedRole
        )
    }

    private static func isBrowserContext(_ context: FollowUpContext) -> Bool {
        let value = [
            context.appName,
            context.bundleID,
            context.windowTitle
        ].compactMap { $0?.normalizedAgentText }.joined(separator: " ")
        return [
            "safari", "chrome", "google chrome", "arc", "firefox", "browser", "webkit",
            "youtube", "google search", "search results"
        ].contains { value.contains($0) }
    }

    private static func isTextEntryContext(_ context: FollowUpContext) -> Bool {
        let focusedRole = context.focusedRole?.normalizedAgentText ?? ""
        let app = [context.appName, context.bundleID].compactMap { $0?.normalizedAgentText }.joined(separator: " ")
        return focusedRole.contains("text") ||
            focusedRole.contains("edit") ||
            app.contains("terminal") ||
            app.contains("notes") ||
            app.contains("textedit") ||
            app.contains("code")
    }

    private static func isMusicContext(_ context: FollowUpContext) -> Bool {
        let value = [
            context.appName,
            context.bundleID,
            context.windowTitle,
            context.renderedText
        ].compactMap { $0?.normalizedAgentText }.joined(separator: " ")
        return value.contains("spotify") ||
            value.contains("music") ||
            value.contains("now playing") ||
            value.contains("playlist")
    }

    private static func appNameFromBundleID(_ bundleID: String?) -> String? {
        guard let bundleID else { return nil }
        let normalized = bundleID.normalizedAgentText
        if normalized.contains("safari") { return "Safari" }
        if normalized.contains("chrome") { return "Chrome" }
        if normalized.contains("arc") { return "Arc" }
        if normalized.contains("firefox") { return "Firefox" }
        if normalized.contains("terminal") { return "Terminal" }
        if normalized.contains("spotify") { return "Spotify" }
        if normalized.contains("music") { return "Music" }
        if normalized.contains("notes") { return "Notes" }
        if normalized.contains("finder") { return "Finder" }
        if normalized.contains("vscode") || normalized.contains("code") { return "Code" }
        return nil
    }
}

private struct FollowUpContext {
    let appName: String?
    let bundleID: String?
    let windowTitle: String?
    let renderedText: String?
    let focusedRole: String?

    var targetDescription: String {
        if let appName = appName?.nilIfEmpty, let windowTitle = windowTitle?.nilIfEmpty {
            return "the current \(appName) window titled \(windowTitle.nativeFollowUpTitle(limit: 36))"
        }
        if let appName = appName?.nilIfEmpty {
            return "the current \(appName) window"
        }
        if let windowTitle = windowTitle?.nilIfEmpty {
            return "the current window titled \(windowTitle.nativeFollowUpTitle(limit: 36))"
        }
        return "the current screen"
    }
}

private extension String {
    var nilIfEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    func nativeFollowUpTitle(limit: Int) -> String {
        let collapsed = replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard collapsed.count > limit else { return collapsed }
        let end = collapsed.index(collapsed.startIndex, offsetBy: limit)
        return String(collapsed[..<end]) + "..."
    }
}
