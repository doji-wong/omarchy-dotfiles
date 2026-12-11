import Foundation

enum AgentPromptKind: Equatable {
    case command
    case answer
}

enum AgentPromptClassifier {
    static func classify(_ prompt: String) -> AgentPromptKind {
        let normalized = normalizedPrompt(prompt)
        guard normalized.isEmpty == false else { return .answer }

        if looksLikeDesktopCommand(normalized) {
            return .command
        }

        for prefix in politeCommandPrefixes where normalized.hasPrefix(prefix) {
            let rest = String(normalized.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            if looksLikeDesktopCommand(rest) {
                return .command
            }
        }

        return .answer
    }

    static func isDesktopObservationPrompt(_ prompt: String) -> Bool {
        let normalized = normalizedPrompt(prompt)
        guard normalized.isEmpty == false else { return false }
        if looksLikeDesktopObservationQuestion(normalized) {
            return true
        }

        for prefix in politeCommandPrefixes where normalized.hasPrefix(prefix) {
            let rest = String(normalized.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            if looksLikeDesktopObservationQuestion(rest) {
                return true
            }
        }

        return false
    }

    private static func normalizedPrompt(_ prompt: String) -> String {
        prompt.normalizedAgentText
            .replacingOccurrences(of: #"^(hey|hi|hello)\s+aspi\s+"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"^(please|pls)\s+"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func looksLikeDesktopCommand(_ normalized: String) -> Bool {
        if looksLikeBareShortcut(normalized) {
            return true
        }

        if looksLikeDesktopObservationQuestion(normalized) {
            return true
        }

        if let presentationTarget = desktopPresentationTarget(in: normalized) {
            return looksLikeDesktopTarget(presentationTarget)
        }

        if desktopCommandPrefixes.contains(where: { normalized.hasPrefix($0) }) {
            if normalized.hasPrefix("write ") {
                return normalized.contains(" into ") || normalized.contains(" in ") || normalized.contains(" on ")
            }
            return true
        }

        if commonShortcutPhrases.contains(normalized) {
            return true
        }

        if normalized.hasPrefix("minimize ") ||
            normalized.hasPrefix("minimise ") ||
            normalized.hasPrefix("close ") ||
            normalized.hasPrefix("hide ") ||
            normalized.hasPrefix("quit ") ||
            normalized.hasPrefix("reload ") ||
            normalized.hasPrefix("refresh ") {
            return true
        }

        if normalized.contains(" window") || normalized.contains(" app") || normalized.contains(" application") {
            return windowCommandVerbs.contains { normalized.hasPrefix($0) }
        }

        return false
    }

    private static func looksLikeDesktopObservationQuestion(_ normalized: String) -> Bool {
        if desktopCommandPrefixes.contains(where: { normalized.hasPrefix($0) }) ||
            commonShortcutPhrases.contains(normalized) ||
            looksLikeBareShortcut(normalized) {
            return false
        }

        if desktopObservationPhrases.contains(where: { normalized == $0 || normalized.hasPrefix($0 + " ") }) {
            return true
        }

        if desktopInventoryQuestionPrefixes.contains(where: { normalized == $0 || normalized.hasPrefix($0 + " ") }) {
            return true
        }

        if desktopInventoryQuestionFragments.contains(where: { normalized.contains($0) }) {
            return true
        }

        let mentionsDesktopContext = [
            "screen", "desktop", "window", "app", "application", "browser", "page",
            "what i am looking at", "what am i looking at", "frontmost", "active window",
            "active app", "current window", "current app", "selected window"
        ].contains { normalized.contains($0) }
        guard mentionsDesktopContext else { return false }

        let observationVerbs = [
            "look", "see", "read", "describe", "summarize", "summarise",
            "inspect", "analyze", "analyse", "tell me what", "what is", "what s",
            "what are", "which", "what can you see"
        ]
        if observationVerbs.contains(where: { normalized.hasPrefix($0) || normalized.contains(" \($0)") }) {
            return true
        }

        let politePrefixes = ["can you ", "could you ", "please ", "tell me "]
        for prefix in politePrefixes where normalized.hasPrefix(prefix) {
            let rest = String(normalized.dropFirst(prefix.count))
            if observationVerbs.contains(where: { rest.hasPrefix($0) || rest.contains(" \($0)") }) {
                return true
            }
        }

        return false
    }

    private static func desktopPresentationTarget(in normalized: String) -> String? {
        for prefix in desktopPresentationPrefixes where normalized.hasPrefix(prefix) {
            return String(normalized.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return nil
    }

    private static func looksLikeDesktopTarget(_ target: String) -> Bool {
        let cleaned = target
            .replacingOccurrences(of: #"^(the|a|an)\s+"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleaned.isEmpty == false else { return false }
        if cleaned.contains("window") ||
            cleaned.contains("app") ||
            cleaned.contains("application") ||
            cleaned.contains("frontmost") ||
            cleaned.contains("active") ||
            cleaned.contains("selected") {
            return true
        }
        return knownDesktopTargets.contains { target in
            cleaned == target || cleaned.contains(" \(target)") || cleaned.contains("\(target) ")
        }
    }

    private static func looksLikeBareShortcut(_ normalized: String) -> Bool {
        let first = normalized.split(separator: " ").first.map(String.init) ?? normalized
        return ["cmd", "command", "ctrl", "control", "opt", "option", "alt", "shift"].contains(first) ||
            normalized.hasPrefix("cmd+") ||
            normalized.hasPrefix("command+") ||
            normalized.hasPrefix("ctrl+") ||
            normalized.hasPrefix("control+")
    }

    private static let politeCommandPrefixes = [
        "can you ", "could you ", "would you ", "will you ", "please ",
        "i need you to ", "i want you to ", "help me "
    ]

    private static let desktopCommandPrefixes = [
        "open ", "open up ", "launch ", "start ", "activate ", "switch to ", "go to ",
        "bring up ", "bring me to ", "fetch ", "grab ", "pull ", "drag ", "get ",
        "click ", "click on ", "double click ", "double-click ", "select ", "choose ", "pick ", "tap ",
        "press ", "hit ", "send ", "use shortcut ",
        "scroll ", "page ", "swipe ",
        "type ", "enter ", "input ", "put ", "fill ", "fill in ", "clear ", "clear out ", "empty ",
        "set ", "change ", "perform ", "use action ", "secondary action ",
        "move ", "resize ", "set frame ",
        "find ", "search ", "search for ", "search the web for ", "search web for ",
        "search the internet for ", "search internet for ", "search online for ", "search google for ",
        "google search for ", "web search ", "internet search ", "find online for ",
        "look up ", "google ",
        "visit ", "open website ", "open site ",
        "play music", "start music", "resume music", "pause music", "pause playback",
        "stop music", "stop playback", "play pause", "play/pause", "toggle music",
        "toggle playback", "next song", "next track", "skip song", "skip track",
        "previous song", "previous track", "last song", "last track",
    ]

    private static let commonShortcutPhrases: Set<String> = [
        "address bar", "search bar", "url bar", "location bar",
        "find", "find on page", "search page", "back", "go back",
        "forward", "go forward", "reload", "refresh", "copy", "paste",
        "cut", "select all", "undo", "redo", "save", "print",
        "new tab", "new window", "tab", "previous field", "next field",
        "delete", "backspace", "space", "spacebar", "take screenshot", "screenshot",
        "lock screen", "submit", "confirm", "cancel", "dismiss",
    ]

    private static let windowCommandVerbs = [
        "minimize ", "minimise ", "maximize ", "maximise ", "close ", "hide ", "quit ",
        "resize ", "move ", "fetch ", "grab ", "bring ", "pull ", "drag ", "highlight ",
        "show ", "focus ", "open ", "switch "
    ]

    private static let desktopPresentationPrefixes = [
        "highlight ", "show me ", "show ", "focus ", "focus on ", "bring ", "take me to "
    ]

    private static let desktopObservationPhrases: Set<String> = [
        "what is on my screen",
        "what s on my screen",
        "what is on the screen",
        "what s on the screen",
        "what am i looking at",
        "what i am looking at",
        "describe my screen",
        "describe the screen",
        "describe this screen",
        "describe this window",
        "summarize my screen",
        "summarise my screen",
        "summarize this window",
        "summarise this window",
        "look at my screen",
        "look at the screen",
        "look at this window",
        "read my screen",
        "read this screen",
        "read this window",
        "inspect my screen",
        "inspect this window",
        "describe this",
        "summarize this",
        "summarise this",
        "read this",
        "inspect this",
        "look at this",
        "what is this",
        "what s this",
        "what is that",
        "what s that",
        "what do you see",
        "what can you see",
        "can you see this",
    ]

    private static let desktopInventoryQuestionPrefixes: Set<String> = [
        "what windows are open",
        "which windows are open",
        "what windows do i have open",
        "what windows are visible",
        "which windows are visible",
        "what apps are open",
        "which apps are open",
        "what applications are open",
        "which applications are open",
        "what apps are running",
        "which apps are running",
        "what applications are running",
        "which applications are running",
        "what is open",
        "what s open",
        "what is currently open",
        "what s currently open",
        "what window is active",
        "which window is active",
        "what app is active",
        "which app is active",
        "what application is active",
        "which application is active",
        "what window am i on",
        "which window am i on",
        "what app am i on",
        "which app am i on",
        "what is the active window",
        "what s the active window",
        "what is the current window",
        "what s the current window",
        "what is the frontmost window",
        "what s the frontmost window",
        "tell me what windows are open",
        "tell me which windows are open",
        "tell me what apps are open",
        "tell me which apps are open",
        "tell me what is on my screen",
        "tell me what s on my screen",
    ]

    private static let desktopInventoryQuestionFragments: Set<String> = [
        "open windows",
        "visible windows",
        "running windows",
        "open apps",
        "open applications",
        "running apps",
        "running applications",
        "active window",
        "frontmost window",
        "current window",
        "selected window",
        "active app",
        "frontmost app",
        "current app",
        "active application",
        "frontmost application",
        "current application",
    ]

    private static let knownDesktopTargets: Set<String> = [
        "safari", "terminal", "finder", "code", "visual studio code", "vscode",
        "chrome", "google chrome", "arc", "firefox", "brave", "edge",
        "spotify", "music", "apple music", "notes", "mail", "calendar",
        "messages", "facetime", "photos", "preview", "system settings",
        "settings", "xcode", "figma", "slack", "discord", "notion",
    ]
}
