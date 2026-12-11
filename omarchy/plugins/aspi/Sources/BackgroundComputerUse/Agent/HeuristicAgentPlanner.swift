import AppKit
import Foundation

enum HeuristicIntent: Equatable {
    case openApp
    case highlight
    case fetchWindow
    case click
    case typeText
    case pressKey
    case scroll
    case setValue
    case secondaryAction
    case musicControl
    case moveWindow
    case resizeWindow
    case setWindowFrame
}

struct HeuristicCommand: Equatable {
    let intent: HeuristicIntent
    let targetPhrase: String?
    let elementPhrase: String?
    let text: String?
    let key: String?
    let direction: ScrollDirectionDTO?
    let value: String?
    let secondaryAction: String?
    let numbers: [Double]
    let clickCount: Int?

    init(
        intent: HeuristicIntent,
        targetPhrase: String?,
        elementPhrase: String?,
        text: String?,
        key: String?,
        direction: ScrollDirectionDTO?,
        value: String?,
        secondaryAction: String?,
        numbers: [Double],
        clickCount: Int? = nil
    ) {
        self.intent = intent
        self.targetPhrase = targetPhrase
        self.elementPhrase = elementPhrase
        self.text = text
        self.key = key
        self.direction = direction
        self.value = value
        self.secondaryAction = secondaryAction
        self.numbers = numbers
        self.clickCount = clickCount
    }
}

enum HeuristicCommandParser {
    static func parsePlan(_ prompt: String) -> [HeuristicCommand] {
        let commandPrompt = canonicalCommandPrompt(prompt)
        if let macro = parseWholePromptMacro(original: commandPrompt, normalized: commandPrompt.normalizedAgentText) {
            return macro
        }
        let clauses = splitCommandClauses(commandPrompt)
        let commands = clauses.flatMap { clause -> [HeuristicCommand] in
            let original = clause.trimmingCharacters(in: .whitespacesAndNewlines)
            guard original.isEmpty == false else { return [] }
            if let macro = parseMacro(original: original, normalized: original.normalizedAgentText) {
                return macro
            }
            return [parse(original)]
        }
        return commands.isEmpty ? [parse(commandPrompt)] : commands
    }

    static func isReliablePlan(_ prompt: String) -> Bool {
        let commandPrompt = canonicalCommandPrompt(prompt)
        let normalized = commandPrompt.normalizedAgentText
        guard normalized.isEmpty == false,
              AgentPromptClassifier.classify(prompt) == .command,
              AgentPromptClassifier.isDesktopObservationPrompt(prompt) == false else {
            return false
        }

        let clauses = splitCommandClauses(commandPrompt)
        let commands = parsePlan(commandPrompt)
        guard commands.isEmpty == false else { return false }

        let originalClauses = clauses.isEmpty ? [commandPrompt] : clauses
        return zip(commands, paddedClauses(originalClauses, count: commands.count)).allSatisfy { command, clause in
            isReliable(command: command, originalClause: clause)
        }
    }

    static func parse(_ prompt: String) -> HeuristicCommand {
        let original = canonicalCommandPrompt(prompt)
        let normalized = original.normalizedAgentText

        if let command = parseNamedWindowShortcut(original: original, normalized: normalized) {
            return command
        }
        if let command = parseCommonShortcut(original: original, normalized: normalized) {
            return command
        }
        if let command = parseKeyboardShortcut(original: original, normalized: normalized) {
            return command
        }
        if let command = parseClear(original: original, normalized: normalized) {
            return command
        }
        if let command = parseFill(original: original, normalized: normalized) {
            return command
        }
        if let command = parseType(original: original, normalized: normalized) {
            return command
        }
        if let command = parseSearch(original: original, normalized: normalized) {
            return command
        }
        if let command = parseMusicControl(original: original, normalized: normalized) {
            return command
        }
        if let command = parseScroll(original: original, normalized: normalized) {
            return command
        }
        if let command = parseSetValue(original: original, normalized: normalized) {
            return command
        }
        if let command = parseSecondaryAction(original: original, normalized: normalized) {
            return command
        }
        if let command = parseFetchWindow(original: original, normalized: normalized) {
            return command
        }
        if let command = parseWindowMotion(original: original, normalized: normalized) {
            return command
        }
        if let command = parseClick(original: original, normalized: normalized) {
            return command
        }
        if let command = parseOpenOrSwitch(original: original, normalized: normalized) {
            return command
        }
        if let command = parseHighlight(original: original, normalized: normalized) {
            return command
        }

        return HeuristicCommand(
            intent: .highlight,
            targetPhrase: cleanedTarget(original),
            elementPhrase: nil,
            text: nil,
            key: nil,
            direction: nil,
            value: nil,
            secondaryAction: nil,
            numbers: []
        )
    }

    private static func isReliable(command: HeuristicCommand, originalClause: String) -> Bool {
        switch command.intent {
        case .openApp, .fetchWindow, .click, .scroll, .musicControl:
            return true
        case .highlight:
            return startsWithPresentationPhrase(originalClause.normalizedAgentText)
        case .typeText:
            return command.text?.nilIfBlank != nil
        case .pressKey:
            return command.key?.nilIfBlank != nil
        case .setValue:
            return command.value != nil
        case .secondaryAction:
            return command.secondaryAction?.nilIfBlank != nil
        case .moveWindow, .resizeWindow:
            return command.numbers.count >= 2
        case .setWindowFrame:
            return command.numbers.count >= 4
        }
    }

    private static func paddedClauses(_ clauses: [String], count: Int) -> [String] {
        guard clauses.isEmpty == false else { return Array(repeating: "", count: count) }
        if clauses.count >= count {
            return Array(clauses.prefix(count))
        }
        return clauses + Array(repeating: clauses.last ?? "", count: count - clauses.count)
    }

    private static func startsWithPresentationPhrase(_ normalized: String) -> Bool {
        [
            "highlight ", "show me ", "show ", "focus ", "focus on ",
            "bring me to ", "take me to ", "bring "
        ].contains { normalized.hasPrefix($0) }
    }

    private static func canonicalCommandPrompt(_ prompt: String) -> String {
        var value = prompt
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: #"(?i)^(hey|hi|hello)\s+aspi[:,]?\s+"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)^(please|pls)\s+"#, with: "", options: .regularExpression)

        for prefix in politeCommandPrefixes {
            if value.normalizedAgentText.hasPrefix(prefix) {
                value = String(value.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
                break
            }
        }

        value = value
            .replacingOccurrences(of: #"(?i)^(please|pls)\s+"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)\s+(for me|please|pls)\??$"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: commandTrimCharacters.union(CharacterSet(charactersIn: "?")))
        return value
    }

    private static func parseOpenOrSwitch(original: String, normalized: String) -> HeuristicCommand? {
        if normalized.contains("new tab") {
            let target = splitTrailingTarget(original).target
            return command(.pressKey, target: target, key: "command+t")
        }
        if normalized.contains("new window") {
            let target = splitTrailingTarget(original).target
            return command(.pressKey, target: target, key: "command+n")
        }

        for prefix in ["switch to ", "open up ", "open ", "launch ", "start ", "activate ", "go to ", "bring up "] {
            if normalized.hasPrefix(prefix) {
                let rest = original.dropFirst(prefix.count)
                return command(.openApp, target: cleanedTarget(String(rest)))
            }
        }
        return nil
    }

    private static func parseHighlight(original: String, normalized: String) -> HeuristicCommand? {
        for prefix in ["highlight ", "show me ", "show ", "focus ", "focus on ", "bring me to ", "take me to ", "bring "] {
            if normalized.hasPrefix(prefix) {
                var rest = String(original.dropFirst(prefix.count))
                rest = rest.replacingOccurrences(of: #"(?i)\s+(to\s+)?(the\s+)?front$"#, with: "", options: .regularExpression)
                return command(.highlight, target: cleanedTarget(rest))
            }
        }
        return nil
    }

    private static func parseFetchWindow(original: String, normalized: String) -> HeuristicCommand? {
        for prefix in ["fetch ", "grab ", "pull ", "bring over "] {
            if normalized.hasPrefix(prefix) {
                let rest = String(original.dropFirst(prefix.count))
                return command(.fetchWindow, target: cleanedTarget(strippingFetchDestination(from: rest)))
            }
        }

        if normalized.hasPrefix("drag ") {
            let rest = String(original.dropFirst("drag ".count))
            if hasFetchDestination(rest) || extractNumbers(rest).isEmpty {
                return command(.fetchWindow, target: cleanedTarget(strippingFetchDestination(from: rest)))
            }
        }

        for prefix in ["bring ", "pull ", "drag ", "move ", "get "] {
            guard normalized.hasPrefix(prefix) else { continue }
            if prefix == "bring ", normalized.hasPrefix("bring up ") {
                continue
            }
            let rest = String(original.dropFirst(prefix.count))
            guard hasFetchDestination(rest) else { continue }
            return command(.fetchWindow, target: cleanedTarget(strippingFetchDestination(from: rest)))
        }

        return nil
    }

    private static func parseClick(original: String, normalized: String) -> HeuristicCommand? {
        for prefix in ["double click on ", "double click ", "double-click on ", "double-click "] {
            if normalized.hasPrefix(prefix) {
                let rest = String(original.dropFirst(prefix.count))
                let split = splitTrailingTarget(rest)
                return command(.click, target: split.target, element: cleanedElement(split.main), clickCount: 2)
            }
        }
        for prefix in ["click on ", "click ", "select ", "choose ", "pick ", "tap ", "open item "] {
            if normalized.hasPrefix(prefix) {
                let rest = String(original.dropFirst(prefix.count))
                let split = splitTrailingTarget(rest)
                let element = cleanedElement(split.main)
                if Self.isAddressFieldReference(element) {
                    return command(.pressKey, target: split.target, key: "command+l")
                }
                return command(.click, target: split.target, element: element)
            }
        }
        if normalized.hasPrefix("press "),
           normalized.contains("command") == false,
           normalized.contains("cmd") == false,
           normalized.contains("control") == false,
           normalized.contains("option") == false,
           normalized.contains("shift") == false {
            let rest = String(original.dropFirst("press ".count))
            let split = splitTrailingTarget(rest)
            return command(.click, target: split.target, element: cleanedElement(split.main))
        }
        return nil
    }

    private static func parseClear(original: String, normalized: String) -> HeuristicCommand? {
        for prefix in ["clear out ", "clear ", "empty "] {
            if normalized.hasPrefix(prefix) {
                let rest = String(original.dropFirst(prefix.count))
                let split = splitTrailingTarget(rest)
                return HeuristicCommand(
                    intent: .setValue,
                    targetPhrase: split.target,
                    elementPhrase: cleanedElement(split.main),
                    text: nil,
                    key: nil,
                    direction: nil,
                    value: "",
                    secondaryAction: nil,
                    numbers: []
                )
            }
        }
        return nil
    }

    private static func parseFill(original: String, normalized: String) -> HeuristicCommand? {
        for prefix in ["fill in ", "fill "] {
            if normalized.hasPrefix(prefix) {
                let rest = String(original.dropFirst(prefix.count))
                let split = splitTrailingTarget(rest)
                let valueSplit = splitAroundAny(split.main, separators: [" with ", " to "])
                guard let element = valueSplit.left, let text = valueSplit.right else {
                    return nil
                }
                return HeuristicCommand(
                    intent: .typeText,
                    targetPhrase: split.target,
                    elementPhrase: cleanedElement(element),
                    text: unquote(text),
                    key: nil,
                    direction: nil,
                    value: nil,
                    secondaryAction: nil,
                    numbers: []
                )
            }
        }
        return nil
    }

    private static func parseType(original: String, normalized: String) -> HeuristicCommand? {
        for prefix in ["type ", "write ", "enter ", "input ", "put "] {
            if normalized.hasPrefix(prefix) {
                let rest = String(original.dropFirst(prefix.count))
                let split = splitTrailingTarget(rest)
                let destinationSplit = splitAroundAny(split.main, separators: [" into ", " in ", " on "])
                let text = unquote(destinationSplit.left ?? split.main)
                let element = destinationSplit.right.map(cleanedElement)
                return HeuristicCommand(
                    intent: .typeText,
                    targetPhrase: split.target,
                    elementPhrase: element,
                    text: text,
                    key: nil,
                    direction: nil,
                    value: nil,
                    secondaryAction: nil,
                    numbers: []
                )
            }
        }
        return nil
    }

    private static func parseSearch(original: String, normalized: String) -> HeuristicCommand? {
        for prefix in ["look up ", "google "] {
            if normalized.hasPrefix(prefix) {
                let rest = String(original.dropFirst(prefix.count))
                let split = splitTrailingTarget(rest)
                let query = unquote(split.main)
                guard query.isEmpty == false else { return nil }
                return HeuristicCommand(
                    intent: .typeText,
                    targetPhrase: split.target,
                    elementPhrase: "search",
                    text: query,
                    key: nil,
                    direction: nil,
                    value: nil,
                    secondaryAction: nil,
                    numbers: []
                )
            }
        }
        if normalized.hasPrefix("search for ") {
            let rest = String(original.dropFirst("search for ".count))
            let split = splitTrailingTarget(rest)
            let query = unquote(split.main)
            guard query.isEmpty == false else { return nil }
            return HeuristicCommand(
                intent: .typeText,
                targetPhrase: split.target,
                elementPhrase: "search",
                text: query,
                key: nil,
                direction: nil,
                value: nil,
                secondaryAction: nil,
                numbers: []
            )
        }
        if normalized.hasPrefix("search ") {
            let rest = String(original.dropFirst("search ".count))
            let targetSplit = splitAroundAny(rest, separators: [" for "])
            if let target = targetSplit.left, let query = targetSplit.right {
                return HeuristicCommand(
                    intent: .typeText,
                    targetPhrase: cleanedTarget(target),
                    elementPhrase: "search",
                    text: unquote(query),
                    key: nil,
                    direction: nil,
                    value: nil,
                    secondaryAction: nil,
                    numbers: []
                )
            }

            let split = splitTrailingTarget(rest)
            let query = unquote(split.main)
            guard query.isEmpty == false else { return nil }
            return HeuristicCommand(
                intent: .typeText,
                targetPhrase: split.target,
                elementPhrase: "search",
                text: query,
                key: nil,
                direction: nil,
                value: nil,
                secondaryAction: nil,
                numbers: []
            )
        }
        return nil
    }

    private static func parseMacro(original: String, normalized: String) -> [HeuristicCommand]? {
        if let macro = parseSiteSearchMacro(original: original, normalized: normalized) {
            return macro
        }
        if let macro = parseWebMacro(original: original, normalized: normalized) {
            return macro
        }
        if let macro = parseFindMacro(original: original, normalized: normalized) {
            return macro
        }
        return nil
    }

    private static func parseWholePromptMacro(original: String, normalized: String) -> [HeuristicCommand]? {
        if let macro = parseSiteSearchMacro(original: original, normalized: normalized) {
            return macro
        }
        return nil
    }

    private static func parseSiteSearchMacro(original: String, normalized: String) -> [HeuristicCommand]? {
        let split = splitTrailingBrowserTarget(original)
        let searchableText = split.main.trimmingCharacters(in: .whitespacesAndNewlines)
        guard searchableText.isEmpty == false else { return nil }

        for site in siteSearchTargets {
            guard let query = siteSearchQuery(in: searchableText, site: site) else { continue }
            return siteSearchPlan(site: site, query: query, browser: split.browser)
        }

        return nil
    }

    private static func parseWebMacro(original: String, normalized: String) -> [HeuristicCommand]? {
        for prefix in [
            "search the web for ",
            "search web for ",
            "search the internet for ",
            "search internet for ",
            "search online for ",
            "search google for ",
            "google search for ",
            "web search ",
            "internet search ",
            "find online for ",
        ] {
            if normalized.hasPrefix(prefix) {
                let split = splitTrailingBrowserTarget(String(original.dropFirst(prefix.count)))
                let query = unquote(split.main)
                guard query.isEmpty == false else { return nil }
                return browserSearchPlan(query: query, browser: split.browser)
            }
        }

        for prefix in ["google ", "look up ", "find online "] {
            if normalized.hasPrefix(prefix) {
                let rest = String(original.dropFirst(prefix.count))
                let split = splitTrailingBrowserTarget(rest)
                guard split.browser != nil || splitTrailingTarget(rest).target == nil else { return nil }
                let query = unquote(split.main)
                guard query.isEmpty == false else { return nil }
                return browserSearchPlan(query: query, browser: split.browser)
            }
        }

        for prefix in ["go to ", "visit ", "open website ", "open site ", "open "] {
            if normalized.hasPrefix(prefix) {
                let split = splitTrailingBrowserTarget(String(original.dropFirst(prefix.count)))
                let destination = unquote(split.main)
                guard looksLikeWebDestination(destination) else { return nil }
                return browserSearchPlan(query: normalizedWebDestination(destination), browser: split.browser)
            }
        }
        return nil
    }

    private static func browserSearchPlan(query: String, browser: String? = nil) -> [HeuristicCommand] {
        let targetBrowser = browser ?? "Safari"
        return [
            command(.openApp, target: targetBrowser),
            command(.pressKey, target: targetBrowser, key: "command+l"),
            HeuristicCommand(intent: .typeText, targetPhrase: targetBrowser, elementPhrase: nil, text: query, key: nil, direction: nil, value: nil, secondaryAction: nil, numbers: []),
            command(.pressKey, target: targetBrowser, key: "return"),
        ]
    }

    private static func siteSearchPlan(site: SiteSearchTarget, query: String, browser: String?) -> [HeuristicCommand] {
        browserSearchPlan(query: site.searchURL(for: query), browser: browser)
    }

    private static func parseFindMacro(original: String, normalized: String) -> [HeuristicCommand]? {
        for prefix in ["find for ", "find "] {
            if normalized.hasPrefix(prefix) {
                let rest = String(original.dropFirst(prefix.count))
                let split = splitTrailingTarget(rest)
                let query = unquote(split.main)
                guard query.isEmpty == false else { return nil }
                return [
                    command(.pressKey, target: split.target, key: "command+f"),
                    HeuristicCommand(
                        intent: .typeText,
                        targetPhrase: split.target,
                        elementPhrase: nil,
                        text: query,
                        key: nil,
                        direction: nil,
                        value: nil,
                        secondaryAction: nil,
                        numbers: []
                    ),
                ]
            }
        }
        return nil
    }

    private static func parseMusicControl(original: String, normalized: String) -> HeuristicCommand? {
        let split = splitTrailingTarget(original)
        let phrase = split.main.normalizedAgentText
        let target = split.target ?? inferredMusicTarget(from: normalized)

        if ["play music", "start music", "resume music", "start playing", "resume playback"].contains(phrase) {
            return musicCommand(action: "play", target: target, query: nil)
        }
        if ["pause music", "pause playback", "stop music", "stop playback"].contains(phrase) {
            return musicCommand(action: "pause", target: target, query: nil)
        }
        if ["play pause", "play/pause", "toggle music", "toggle playback"].contains(phrase) {
            return musicCommand(action: "playPause", target: target, query: nil)
        }
        if ["next song", "next track", "skip song", "skip track", "skip"].contains(phrase) {
            return musicCommand(action: "next", target: target, query: nil)
        }
        if ["previous song", "previous track", "last song", "last track", "go back a song"].contains(phrase) {
            return musicCommand(action: "previous", target: target, query: nil)
        }

        let appOnlyActions: [(prefix: String, action: String)] = [
            ("pause ", "pause"),
            ("stop ", "pause"),
            ("resume ", "play"),
            ("toggle ", "playPause"),
            ("skip ", "next"),
        ]
        for item in appOnlyActions where normalized.hasPrefix(item.prefix) {
            let rest = cleanedTarget(String(original.dropFirst(item.prefix.count)))
            if isMusicAppReference(rest) {
                return musicCommand(action: item.action, target: rest, query: nil)
            }
        }

        for prefix in ["play ", "listen to "] {
            if normalized.hasPrefix(prefix) {
                let rest = String(original.dropFirst(prefix.count))
                if isMusicAppReference(rest) {
                    return musicCommand(action: "play", target: cleanedTarget(rest), query: nil)
                }
                let querySplit = splitTrailingTarget(rest)
                let query = unquote(querySplit.main)
                let appTarget = querySplit.target ?? target
                guard query.isEmpty == false,
                      query.normalizedAgentText != "music",
                      appTarget != nil || normalized.contains("spotify") || normalized.contains("music") else {
                    continue
                }
                return musicCommand(action: "playQuery", target: appTarget ?? inferredMusicTarget(from: normalized), query: query)
            }
        }

        return nil
    }

    private static func parseKeyboardShortcut(original: String, normalized: String) -> HeuristicCommand? {
        guard normalized.hasPrefix("press ") ||
            normalized.hasPrefix("hit ") ||
            normalized.hasPrefix("send ") ||
            normalized.hasPrefix("use shortcut ") ||
            looksLikeBareShortcut(normalized) else {
            return nil
        }

        let prefix = ["use shortcut ", "press ", "hit ", "send "].first { normalized.hasPrefix($0) }
        let rest = prefix.map { String(original.dropFirst($0.count)) } ?? original
        let split = splitTrailingTarget(rest)
        let key = normalizedKey(split.main)
        guard key.isEmpty == false else { return nil }
        return command(.pressKey, target: split.target, key: key)
    }

    private static func parseNamedWindowShortcut(original: String, normalized: String) -> HeuristicCommand? {
        let shortcuts: [(prefix: String, key: String)] = [
            ("minimize ", "command+m"),
            ("minimise ", "command+m"),
            ("close ", "command+w"),
            ("hide ", "command+h"),
            ("quit ", "command+q"),
            ("reload ", "command+r"),
            ("refresh ", "command+r"),
            ("save ", "command+s"),
            ("print ", "command+p"),
        ]

        for shortcut in shortcuts where normalized.hasPrefix(shortcut.prefix) {
            let rest = String(original.dropFirst(shortcut.prefix.count))
            return command(.pressKey, target: cleanedTarget(rest), key: shortcut.key)
        }

        return nil
    }

    private static func parseCommonShortcut(original: String, normalized: String) -> HeuristicCommand? {
        let split = splitTrailingTarget(original)
        let phrase = split.main.normalizedAgentText
        let shortcut: String?

        switch phrase {
        case "address bar", "search bar", "url bar", "location bar",
            "open address bar", "open search bar", "open url bar", "open location bar",
            "focus address bar", "focus search bar", "focus url bar", "focus location bar",
            "go to address bar", "go to search bar":
            shortcut = "command+l"
        case "find", "find on page", "find in page", "search page", "search this page":
            shortcut = "command+f"
        case "back", "go back", "previous page", "go to previous page":
            shortcut = "command+["
        case "forward", "go forward", "next page", "go to next page":
            shortcut = "command+]"
        case "reload", "refresh", "refresh page", "reload page":
            shortcut = "command+r"
        case "close", "close tab", "close window":
            shortcut = "command+w"
        case "quit", "quit app", "quit application", "exit app":
            shortcut = "command+q"
        case "hide", "hide app", "hide application":
            shortcut = "command+h"
        case "minimize", "minimise", "minimize window", "minimise window":
            shortcut = "command+m"
        case "save", "save this", "save file":
            shortcut = "command+s"
        case "print", "print this", "print file":
            shortcut = "command+p"
        case "copy", "copy selection", "copy selected text":
            shortcut = "command+c"
        case "paste", "paste clipboard":
            shortcut = "command+v"
        case "cut", "cut selection":
            shortcut = "command+x"
        case "select all", "select everything":
            shortcut = "command+a"
        case "undo":
            shortcut = "command+z"
        case "redo":
            shortcut = "command+shift+z"
        case "new tab", "open new tab":
            shortcut = "command+t"
        case "new window", "open new window":
            shortcut = "command+n"
        case "new line", "line break", "insert line break":
            shortcut = "shift+return"
        case "tab", "next field", "next input", "go to next field", "go to next input":
            shortcut = "tab"
        case "previous field", "previous input", "go to previous field", "go to previous input", "shift tab":
            shortcut = "shift+tab"
        case "delete", "delete text", "delete selection", "backspace", "erase":
            shortcut = "BackSpace"
        case "forward delete":
            shortcut = "delete"
        case "space", "spacebar":
            shortcut = "space"
        case "take screenshot", "screenshot":
            shortcut = "command+shift+5"
        case "lock screen":
            shortcut = "command+control+q"
        case "submit", "confirm", "accept", "press return", "press enter",
            "send", "send it", "send message", "send the message", "post", "post it":
            shortcut = "return"
        case "cancel", "dismiss":
            shortcut = "escape"
        default:
            shortcut = nil
        }

        guard let shortcut else { return nil }
        return command(.pressKey, target: split.target, key: shortcut)
    }

    private static func parseScroll(original: String, normalized: String) -> HeuristicCommand? {
        let scrollPrefix: String
        if normalized.hasPrefix("scroll ") {
            scrollPrefix = "scroll "
        } else if normalized.hasPrefix("page ") {
            scrollPrefix = "page "
        } else if normalized.hasPrefix("swipe ") {
            scrollPrefix = "swipe "
        } else {
            return nil
        }
        let rest = String(original.dropFirst(scrollPrefix.count))
        let split = splitTrailingTarget(rest)
        let direction: ScrollDirectionDTO
        if normalized.contains(" up") {
            direction = .up
        } else if normalized.contains(" left") {
            direction = .left
        } else if normalized.contains(" right") {
            direction = .right
        } else {
            direction = .down
        }
        let element = cleanedElement(
            split.main
                .replacingOccurrences(of: #"(?i)\b(up|down|left|right|page|pages)\b"#, with: " ", options: .regularExpression)
        )
        return command(.scroll, target: split.target, element: element.isEmpty ? nil : element, direction: direction)
    }

    private static func parseSetValue(original: String, normalized: String) -> HeuristicCommand? {
        guard normalized.hasPrefix("set ") || normalized.hasPrefix("change ") else { return nil }
        let split = splitTrailingTarget(original)
        let assignment = splitAroundAny(split.main, separators: [" to "])
        guard let toSplit = assignment.left,
              let value = assignment.right else {
            return nil
        }
        return HeuristicCommand(
            intent: .setValue,
            targetPhrase: split.target,
            elementPhrase: cleanedElement(toSplit.replacingOccurrences(of: #"(?i)^(set|change)\s+"#, with: "", options: .regularExpression)),
            text: nil,
            key: nil,
            direction: nil,
            value: unquote(value),
            secondaryAction: nil,
            numbers: []
        )
    }

    private static func parseSecondaryAction(original: String, normalized: String) -> HeuristicCommand? {
        guard normalized.hasPrefix("perform ") ||
            normalized.hasPrefix("use action ") ||
            normalized.hasPrefix("secondary action ") else {
            return nil
        }
        let rest = original
            .replacingOccurrences(of: #"(?i)^(perform|use action|secondary action)\s+"#, with: "", options: .regularExpression)
        let split = splitTrailingTarget(rest)
        let actionSplit = splitAroundAny(split.main, separators: [" on ", " for "])
        return HeuristicCommand(
            intent: .secondaryAction,
            targetPhrase: split.target,
            elementPhrase: actionSplit.right.map(cleanedElement),
            text: nil,
            key: nil,
            direction: nil,
            value: nil,
            secondaryAction: cleanedElement(actionSplit.left ?? split.main),
            numbers: []
        )
    }

    private static func parseWindowMotion(original: String, normalized: String) -> HeuristicCommand? {
        let numbers = extractNumbers(original)
        if normalized.hasPrefix("move ") || normalized.hasPrefix("drag ") {
            let rest = original.replacingOccurrences(of: #"(?i)^move\s+"#, with: "", options: .regularExpression)
                .replacingOccurrences(of: #"(?i)^drag\s+"#, with: "", options: .regularExpression)
            let target = splitAroundAny(rest, separators: [" to ", " at "]).left ?? rest
            return HeuristicCommand(intent: .moveWindow, targetPhrase: cleanedTarget(target), elementPhrase: nil, text: nil, key: nil, direction: nil, value: nil, secondaryAction: nil, numbers: numbers)
        }
        if normalized.hasPrefix("resize ") {
            let rest = original.replacingOccurrences(of: #"(?i)^resize\s+"#, with: "", options: .regularExpression)
            let target = splitAroundAny(rest, separators: [" to ", " at "]).left ?? rest
            return HeuristicCommand(intent: .resizeWindow, targetPhrase: cleanedTarget(target), elementPhrase: nil, text: nil, key: nil, direction: nil, value: nil, secondaryAction: nil, numbers: numbers)
        }
        if normalized.contains(" frame ") || normalized.hasPrefix("set frame ") {
            return HeuristicCommand(intent: .setWindowFrame, targetPhrase: cleanedTarget(original), elementPhrase: nil, text: nil, key: nil, direction: nil, value: nil, secondaryAction: nil, numbers: numbers)
        }
        return nil
    }

    private static func command(
        _ intent: HeuristicIntent,
        target: String? = nil,
        element: String? = nil,
        key: String? = nil,
        direction: ScrollDirectionDTO? = nil,
        clickCount: Int? = nil
    ) -> HeuristicCommand {
        HeuristicCommand(
            intent: intent,
            targetPhrase: target,
            elementPhrase: element,
            text: nil,
            key: key,
            direction: direction,
            value: nil,
            secondaryAction: nil,
            numbers: [],
            clickCount: clickCount
        )
    }

    private static func musicCommand(action: String, target: String?, query: String?) -> HeuristicCommand {
        HeuristicCommand(
            intent: .musicControl,
            targetPhrase: target,
            elementPhrase: nil,
            text: query,
            key: nil,
            direction: nil,
            value: action,
            secondaryAction: nil,
            numbers: []
        )
    }

    private static func splitTrailingTarget(_ raw: String) -> (main: String, target: String?) {
        let separators = [" into ", " inside ", " within ", " in ", " on ", " of "]
        let lower = raw.lowercased()
        let bestRange = separators
            .compactMap { lower.range(of: $0, options: .backwards) }
            .max { lhs, rhs in lhs.lowerBound < rhs.lowerBound }
        if let range = bestRange {
            let main = String(raw[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            let target = String(raw[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            if target.isEmpty == false {
                return (main, cleanedTarget(target))
            }
        }
        return (raw.trimmingCharacters(in: .whitespacesAndNewlines), nil)
    }

    private static func splitTrailingBrowserTarget(_ raw: String) -> (main: String, browser: String?) {
        let split = splitTrailingTarget(raw)
        guard let target = split.target,
              let browser = browserAppNameIfReference(target) else {
            return (raw.trimmingCharacters(in: .whitespacesAndNewlines), nil)
        }
        return (split.main, browser)
    }

    private static func splitAroundAny(_ raw: String, separators: [String]) -> (left: String?, right: String?) {
        let lower = raw.lowercased()
        for separator in separators {
            if let range = lower.range(of: separator, options: .backwards) {
                let left = String(raw[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                let right = String(raw[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
                return (left.isEmpty ? nil : left, right.isEmpty ? nil : right)
            }
        }
        return (nil, nil)
    }

    private static func hasFetchDestination(_ raw: String) -> Bool {
        let normalized = fetchDestinationNormalizedText(raw)
        return fetchDestinationSuffixes.contains { normalized.hasSuffix($0) }
    }

    private static func strippingFetchDestination(from raw: String) -> String {
        fetchDestinationPatterns.reduce(raw) { result, pattern in
            result.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
        }
    }

    private static func fetchDestinationNormalizedText(_ raw: String) -> String {
        raw.normalizedAgentText
            .replacingOccurrences(of: #"(?i)\s+please$"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func cleanedTarget(_ raw: String) -> String {
        raw
            .replacingOccurrences(of: #"(?i)^\s*(to|at|on)\s+"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)\b(please|the|a|an|app|application|window|me|to front|front)\b"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: commandTrimCharacters)
    }

    private static func cleanedElement(_ raw: String) -> String {
        raw
            .replacingOccurrences(of: #"(?i)^\s*(on|at|into)\s+"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)\b(please|the|a|an|button|field|element|item|called|named)\b"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: commandTrimCharacters)
    }

    fileprivate static func isAddressFieldReference(_ raw: String) -> Bool {
        let value = raw.normalizedAgentText
        return [
            "address",
            "address bar",
            "url",
            "url bar",
            "location",
            "location bar",
        ].contains(value)
    }

    fileprivate static func isSearchFieldReference(_ raw: String) -> Bool {
        let value = raw.normalizedAgentText
        return [
            "search",
            "search bar",
            "search field",
            "find",
            "find field",
        ].contains(value)
    }

    private static func unquote(_ raw: String) -> String {
        raw.trimmingCharacters(in: CharacterSet(charactersIn: " \"'`").union(commandPunctuationCharacters))
    }

    private static func normalizedKey(_ raw: String) -> String {
        let cleaned = raw
            .replacingOccurrences(of: #"(?i)\b(key|shortcut)\b"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: "+", with: " ")
            .replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: #"(?i)\bplus\b"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = cleaned.normalizedAgentText
            .split(separator: " ")
            .map(String.init)
            .filter { $0 != "and" }
        guard parts.isEmpty == false else { return "" }
        let phrase = parts.joined(separator: " ")
        switch phrase {
        case "backspace":
            return "BackSpace"
        case "spacebar":
            return "space"
        case "left arrow":
            return "left"
        case "right arrow":
            return "right"
        case "up arrow":
            return "up"
        case "down arrow":
            return "down"
        case "page up":
            return "pageup"
        case "page down":
            return "pagedown"
        default:
            break
        }
        let mapped = parts.map { part -> String in
            switch part {
            case "cmd", "command", "super", "meta": return "command"
            case "ctrl", "control": return "control"
            case "opt", "option", "alt": return "option"
            case "esc": return "escape"
            case "enter": return "return"
            case "spacebar": return "space"
            case "backspace": return "BackSpace"
            case "arrow": return ""
            default: return part
            }
        }.filter { $0.isEmpty == false }
        return mapped.joined(separator: "+")
    }

    private static func splitCommandClauses(_ prompt: String) -> [String] {
        hardSplitOutsideQuotes(prompt)
            .flatMap(splitSoftCommandClauses)
            .map { $0.trimmingCharacters(in: commandTrimCharacters) }
            .filter { $0.isEmpty == false }
    }

    private static func hardSplitOutsideQuotes(_ prompt: String) -> [String] {
        var pieces: [String] = []
        var current = ""
        var quote: Character?

        for character in prompt {
            if character == "\"" || character == "'" || character == "`" {
                if quote == character {
                    quote = nil
                } else if quote == nil {
                    quote = character
                }
                current.append(character)
                continue
            }

            if quote == nil, character == ";" || character == "\n" {
                pieces.append(current)
                current = ""
            } else {
                current.append(character)
            }
        }

        pieces.append(current)
        return pieces
    }

    private static func splitSoftCommandClauses(_ raw: String) -> [String] {
        var pending = [raw]
        var output: [String] = []

        while let piece = pending.first {
            pending.removeFirst()
            guard let split = firstSoftCommandSplit(in: piece) else {
                output.append(piece)
                continue
            }
            pending.insert(split.right, at: 0)
            pending.insert(split.left, at: 0)
        }

        return output
    }

    private static func firstSoftCommandSplit(in raw: String) -> (left: String, right: String)? {
        let lower = raw.lowercased()
        let separators = [" and then ", " then ", " after that ", " next ", ", ", " and "]
        var best: (range: Range<String.Index>, left: String, right: String)?

        for separator in separators {
            var searchRange = lower.startIndex..<lower.endIndex
            while let range = lower.range(of: separator, range: searchRange) {
                let left = String(raw[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                let right = String(raw[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
                if left.isEmpty == false, startsWithActionPhrase(right) {
                    if best == nil || range.lowerBound < best!.range.lowerBound {
                        best = (range, left, right)
                    }
                }
                searchRange = range.upperBound..<lower.endIndex
            }
        }

        guard let best else { return nil }
        return (best.left, best.right)
    }

    private static func startsWithActionPhrase(_ raw: String) -> Bool {
        let normalized = raw.normalizedAgentText
        guard normalized.isEmpty == false else { return false }
        let prefixes = [
            "open ", "launch ", "start ", "switch ", "switch to ", "activate ", "go to ", "bring up ",
            "highlight ", "show ", "show me ", "focus ", "focus on ", "bring ", "take me to ",
            "fetch ", "grab ", "pull ", "drag ", "get ",
            "click ", "click on ", "select ", "choose ", "pick ", "tap ",
            "press ", "hit ", "send ", "use shortcut ",
            "scroll ", "page ", "swipe ",
            "type ", "write ", "enter ", "input ", "put ", "fill ", "fill in ",
            "clear ", "clear out ", "empty ",
            "set ", "change ", "perform ", "use action ", "secondary action ",
            "move ", "resize ", "find ", "search ", "search for ", "look up ", "google ",
            "play ", "pause ", "stop ", "resume ", "listen to ", "skip ",
            "next song", "next track", "previous song", "previous track",
            "reload", "refresh", "go back", "go forward", "copy", "paste", "save", "undo", "redo",
        ]
        return prefixes.contains { normalized.hasPrefix($0) } || looksLikeBareShortcut(normalized)
    }

    private static func looksLikeBareShortcut(_ normalized: String) -> Bool {
        let first = normalized.split(separator: " ").first.map(String.init) ?? normalized
        return ["cmd", "command", "ctrl", "control", "opt", "option", "alt", "shift"].contains(first) ||
            normalized.hasPrefix("cmd+") ||
            normalized.hasPrefix("command+") ||
            normalized.hasPrefix("ctrl+") ||
            normalized.hasPrefix("control+")
    }

    private static func extractNumbers(_ raw: String) -> [Double] {
        let nsRange = NSRange(raw.startIndex..<raw.endIndex, in: raw)
        return numberRegex.matches(in: raw, range: nsRange).compactMap { match in
            guard let range = Range(match.range, in: raw) else { return nil }
            return Double(raw[range])
        }
    }

    private static func inferredMusicTarget(from normalized: String) -> String? {
        if normalized.contains("spotify") {
            return "Spotify"
        }
        if normalized.contains("apple music") || normalized.contains("music") || normalized.contains("itunes") {
            return "Music"
        }
        return nil
    }

    private static func isMusicAppReference(_ raw: String) -> Bool {
        let value = cleanedTarget(raw).normalizedAgentText
        return ["spotify", "music", "apple music", "itunes"].contains(value)
    }

    private static func browserAppNameIfReference(_ raw: String) -> String? {
        switch cleanedTarget(raw).normalizedAgentText {
        case "safari":
            return "Safari"
        case "chrome", "google chrome":
            return "Google Chrome"
        case "arc":
            return "Arc"
        case "firefox", "mozilla firefox":
            return "Firefox"
        case "brave", "brave browser":
            return "Brave Browser"
        case "edge", "microsoft edge":
            return "Microsoft Edge"
        default:
            return nil
        }
    }

    private struct SiteSearchTarget: Sendable {
        let displayName: String
        let aliases: [String]

        func searchURL(for query: String) -> String {
            switch displayName.normalizedAgentText {
            case "youtube":
                return "youtube.com/results?search_query=\(urlQueryEscaped(query))"
            default:
                return query
            }
        }
    }

    private static let siteSearchTargets = [
        SiteSearchTarget(
            displayName: "YouTube",
            aliases: ["youtube", "you tube", "youtube.com"]
        ),
    ]

    private static let knownWebDestinations: [String: String] = [
        "youtube": "youtube.com",
        "you tube": "youtube.com",
        "openai": "openai.com",
        "chatgpt": "chatgpt.com",
        "google": "google.com",
        "gmail": "gmail.com",
        "github": "github.com",
        "figma": "figma.com",
        "notion": "notion.so",
        "reddit": "reddit.com",
        "x": "x.com",
        "twitter": "x.com",
    ]

    private static func siteSearchQuery(in raw: String, site: SiteSearchTarget) -> String? {
        let aliasPattern = site.aliases
            .map { NSRegularExpression.escapedPattern(for: $0) }
            .joined(separator: "|")
        let patterns = [
            #"(?i)^(?:find|show|get)\s+(?:me\s+)?(?:(?:"# + aliasPattern + #")\s+)?videos?\s+(?:of|about|for)\s+(.+)$"#,
            #"(?i)^(?:open|go to|visit)\s+(?:"# + aliasPattern + #")\s+(?:then\s+)?(?:search|find|look up)(?:\s+for)?\s+(.+)$"#,
            #"(?i)^(?:search|look up|find)\s+(?:for\s+)?(.+?)\s+(?:on|in)\s+(?:"# + aliasPattern + #")$"#,
            #"(?i)^(?:search|look up|find)\s+(?:"# + aliasPattern + #")\s+(?:for\s+)?(.+)$"#,
            #"(?i)^(?:"# + aliasPattern + #")\s+(?:search\s+)?(?:for\s+)?(.+)$"#,
        ]

        for pattern in patterns {
            guard let match = firstRegexCapture(in: raw, pattern: pattern) else { continue }
            let query = cleanedSiteSearchQuery(match)
            if query.isEmpty == false {
                return query
            }
        }
        return nil
    }

    private static func firstRegexCapture(in raw: String, pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(raw.startIndex..<raw.endIndex, in: raw)
        guard let match = regex.firstMatch(in: raw, range: range),
              match.numberOfRanges > 1,
              let captureRange = Range(match.range(at: 1), in: raw) else {
            return nil
        }
        return String(raw[captureRange])
    }

    private static func cleanedSiteSearchQuery(_ raw: String) -> String {
        unquote(raw)
            .replacingOccurrences(
                of: #"(?i)^(?:videos?|clips?)\s+(?:of|about|for)\s+"#,
                with: "",
                options: .regularExpression
            )
            .trimmingCharacters(in: commandTrimCharacters)
    }

    private static func normalizedWebDestination(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = trimmed.normalizedAgentText
        if let known = knownWebDestinations[normalized] {
            return known
        }
        return trimmed
    }

    private static func looksLikeWebDestination(_ raw: String) -> Bool {
        let value = raw.normalizedAgentText
        if knownWebDestinations[value] != nil {
            return true
        }
        guard value.contains(" ") == false else { return false }
        return value.hasPrefix("http") ||
            value.hasPrefix("www.") ||
            value.contains(".com") ||
            value.contains(".net") ||
            value.contains(".org") ||
            value.contains(".io") ||
            value.contains(".ai") ||
            value.contains(".dev") ||
            value.contains(".app")
    }

    private static func urlQueryEscaped(_ raw: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        return raw.addingPercentEncoding(withAllowedCharacters: allowed) ?? raw
    }

    private static let commandPunctuationCharacters = CharacterSet(charactersIn: ",.;:")
    private static let commandTrimCharacters = CharacterSet.whitespacesAndNewlines.union(commandPunctuationCharacters)
    private static let politeCommandPrefixes = [
        "can you ", "could you ", "would you ", "will you ",
        "i need you to ", "i want you to ", "help me "
    ]
    private static let fetchDestinationSuffixes = [
        "here",
        "over here",
        "to me",
        "to my cursor",
        "to the cursor",
        "to cursor",
        "to my mouse",
        "to the mouse",
        "to my pointer",
        "to the pointer",
        "to where my cursor is",
        "to where the cursor is",
        "to this spot",
        "to this position",
        "to this place",
    ]
    private static let fetchDestinationPatterns = [
        #"(?i)\s+(?:over\s+)?here(?:\s+please)?\s*$"#,
        #"(?i)\s+to\s+(?:me|this\s+(?:spot|position|place))(?:\s+please)?\s*$"#,
        #"(?i)\s+to\s+(?:(?:where\s+)?(?:my|the)\s+)?(?:cursor|mouse|pointer)(?:\s+is)?(?:\s+please)?\s*$"#,
    ]
    private static let numberRegex = try! NSRegularExpression(pattern: #"-?\d+(?:\.\d+)?"#)
}

private struct HeuristicExecutionContext {
    var currentWindowID: String?
    var replacementTextWindowID: String?
}

private struct HeuristicExecutionResult {
    let summary: String
    let windowID: String?
}

private func waitForWindowsIfNeeded(
    response: AppControlResponse,
    runtime: DesktopAgentToolRuntime
) -> [WindowDTO] {
    if response.windows.isEmpty == false {
        return response.windows
    }

    guard let query = response.bundleID ?? response.appName else {
        return []
    }

    for _ in 0..<8 {
        Thread.sleep(forTimeInterval: 0.18)
        let windows = (try? runtime.listWindows(app: query).windows) ?? []
        if windows.isEmpty == false {
            return windows
        }
    }

    return []
}

struct HeuristicAgentPlanner: AgentPlanning {
    func run(request: AgentRunRequest) -> AgentRunResponse {
        let runtime = DesktopAgentToolRuntime(request: request)
        runtime.beginAgentRun()
        defer { runtime.finishAgentRun() }

        let commands = HeuristicCommandParser.parsePlan(request.prompt)
        var context = HeuristicExecutionContext(currentWindowID: request.selectedWindow, replacementTextWindowID: nil)
        var summaries: [String] = []

        do {
            for (offset, command) in commands.enumerated() {
                runtime.setCursorStatus(
                    commandStatus(
                        command,
                        index: offset + 1,
                        total: commands.count
                    )
                )
                let result = try execute(command: command, request: request, runtime: runtime, context: &context)
                summaries.append(result.summary)
                if let windowID = result.windowID {
                    context.currentWindowID = windowID
                }
            }
            let summary = formatSummary(summaries)
            return AgentRunResponse(
                contractVersion: ContractVersion.current,
                ok: true,
                status: .completed,
                summary: summary,
                steps: runtime.steps(),
                warnings: runtime.warnings()
            )
        } catch {
            let summary = commands.count > 1
                ? "Instant parser stopped after \(summaries.count) of \(commands.count) actions: \(error.localizedDescription)"
                : "Instant parser could not complete the request: \(error.localizedDescription)"
            runtime.showFailure(summary)
            return AgentRunResponse(
                contractVersion: ContractVersion.current,
                ok: false,
                status: .failed,
                summary: summary,
                steps: runtime.steps(),
                warnings: runtime.warnings() + ["Instant parser error: \(error.localizedDescription)"]
            )
        }
    }

    private func formatSummary(_ summaries: [String]) -> String {
        guard summaries.isEmpty == false else { return "Completed." }
        if summaries.count == 1 {
            return summaries[0]
        }
        return "Completed \(summaries.count) actions. " + summaries.joined(separator: " ")
    }

    private func commandStatus(_ command: HeuristicCommand, index: Int, total: Int) -> String {
        let prefix = AgentCursorStatusText.commandPrefix(index: index, total: total)
        switch command.intent {
        case .openApp:
            return prefix + (command.targetPhrase?.nilIfBlank.map { "Opening \(cursorTargetName($0))..." } ?? "Opening app...")
        case .highlight:
            return prefix + (command.targetPhrase?.nilIfBlank.map { "Showing \(cursorTargetName($0))..." } ?? "Showing window...")
        case .fetchWindow:
            return prefix + (command.targetPhrase?.nilIfBlank.map { "Fetching \(cursorTargetName($0))..." } ?? "Fetching window...")
        case .click:
            return prefix + (command.elementPhrase?.nilIfBlank.map { "Clicking \(cursorTargetName($0))..." } ?? "Clicking...")
        case .typeText:
            return prefix + "Typing..."
        case .pressKey:
            return prefix + (command.key?.nilIfBlank.map { "Pressing \($0)..." } ?? "Pressing key...")
        case .scroll:
            return prefix + (command.direction.map { "Scrolling \($0.rawValue)..." } ?? "Scrolling...")
        case .setValue:
            return prefix + "Setting value..."
        case .secondaryAction:
            return prefix + (command.secondaryAction?.nilIfBlank.map { "Using \(cursorTargetName($0))..." } ?? "Using action...")
        case .musicControl:
            return prefix + musicStatus(action: command.value?.nilIfBlank, query: command.text?.nilIfBlank)
        case .moveWindow:
            return prefix + "Moving window..."
        case .resizeWindow:
            return prefix + "Resizing window..."
        case .setWindowFrame:
            return prefix + "Arranging window..."
        }
    }

    private func musicStatus(action: String?, query: String?) -> String {
        switch action {
        case "play":
            return "Playing music..."
        case "pause":
            return "Pausing music..."
        case "playPause":
            return "Toggling playback..."
        case "next":
            return "Skipping track..."
        case "previous":
            return "Going back a track..."
        case "playQuery":
            return query.map { "Searching music for \(cursorTargetName($0))..." } ?? "Searching music..."
        default:
            return "Controlling music..."
        }
    }

    private func cursorTargetName(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.isEmpty == false else { return "item" }
        let limited = trimmed.count > 32 ? String(trimmed.prefix(29)) + "..." : trimmed
        return limited
            .split(separator: " ")
            .map { word in
                word.count <= 3 && word.uppercased() == word
                    ? String(word)
                    : word.prefix(1).uppercased() + String(word.dropFirst())
            }
            .joined(separator: " ")
    }

    private func shouldClearExistingTextBeforeTyping(_ phrase: String) -> Bool {
        HeuristicCommandParser.isAddressFieldReference(phrase) ||
            HeuristicCommandParser.isSearchFieldReference(phrase)
    }

    private func isTextReplacementShortcut(_ key: String) -> Bool {
        let compact = key
            .lowercased()
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "+", with: "")
            .replacingOccurrences(of: "-", with: "")
        switch compact {
        case "commandl", "cmdl", "commandf", "cmdf":
            return true
        default:
            return false
        }
    }

    private func clearFocusedTextBeforeTyping(window: String, runtime: DesktopAgentToolRuntime) throws {
        _ = try runtime.pressKey(window: window, stateToken: nil, key: "command+a")
        _ = try runtime.pressKey(window: window, stateToken: nil, key: "BackSpace")
    }

    private func execute(
        command: HeuristicCommand,
        request: AgentRunRequest,
        runtime: DesktopAgentToolRuntime,
        context: inout HeuristicExecutionContext
    ) throws -> HeuristicExecutionResult {
        switch command.intent {
        case .openApp:
            context.replacementTextWindowID = nil
            let query = command.targetPhrase?.nilIfBlank ?? request.prompt
            let response = try runtime.openApp(query: query)
            let windows = waitForWindowsIfNeeded(response: response, runtime: runtime)
            if let window = windows.first {
                _ = try? runtime.highlightWindow(window: window.windowID, holdSeconds: 1.0)
                context.currentWindowID = window.windowID
            }
            return HeuristicExecutionResult(
                summary: response.launched
                ? "Opened \(response.appName ?? query)."
                : "Switched to \(response.appName ?? query).",
                windowID: windows.first?.windowID
            )
        case .highlight:
            context.replacementTextWindowID = nil
            let resolved = try resolveWindowOrOpenApp(command.targetPhrase, selectedWindow: context.currentWindowID, runtime: runtime)
            warnIfNeeded(resolved, runtime: runtime)
            _ = try runtime.highlightWindow(window: resolved.windowID, holdSeconds: 1.2)
            return HeuristicExecutionResult(summary: "Highlighted \(resolved.displayName).", windowID: resolved.windowID)
        case .fetchWindow:
            context.replacementTextWindowID = nil
            let resolved = try resolveWindowOrOpenApp(command.targetPhrase, selectedWindow: context.currentWindowID, runtime: runtime)
            warnIfNeeded(resolved, runtime: runtime)
            _ = try runtime.fetchWindow(window: resolved.windowID)
            _ = try? runtime.highlightWindow(window: resolved.windowID, holdSeconds: 0.25)
            return HeuristicExecutionResult(summary: "Fetched \(resolved.displayName) to the cursor.", windowID: resolved.windowID)
        case .click:
            let resolved = try resolveWindow(command.targetPhrase, selectedWindow: context.currentWindowID, runtime: runtime)
            if let phrase = command.elementPhrase?.nilIfBlank,
               HeuristicCommandParser.isAddressFieldReference(phrase) {
                _ = try runtime.pressKey(window: resolved.windowID, stateToken: nil, key: "command+l")
                context.replacementTextWindowID = resolved.windowID
                return HeuristicExecutionResult(summary: "Focused the address bar in \(resolved.displayName).", windowID: resolved.windowID)
            }
            let state = try runtime.getWindowState(window: resolved.windowID, maxNodes: 450)
            let element = resolveElement(command.elementPhrase, in: state, purpose: .click)
            if let phrase = command.elementPhrase?.nilIfBlank,
               HeuristicCommandParser.isSearchFieldReference(phrase),
               element.confidence < 20 {
                runtime.recordWarning("Search field was not visible in AX; used Command-F as a best-effort search focus.")
                _ = try runtime.pressKey(window: resolved.windowID, stateToken: nil, key: "command+f")
                context.replacementTextWindowID = resolved.windowID
                return HeuristicExecutionResult(summary: "Focused search in \(resolved.displayName).", windowID: resolved.windowID)
            }
            warnIfNeeded(element, runtime: runtime)
            _ = try runtime.click(
                window: resolved.windowID,
                stateToken: state.stateToken,
                elementIndex: element.node.index,
                clickCount: command.clickCount
            )
            if let phrase = command.elementPhrase?.nilIfBlank,
               shouldClearExistingTextBeforeTyping(phrase) {
                context.replacementTextWindowID = resolved.windowID
            } else {
                context.replacementTextWindowID = nil
            }
            return HeuristicExecutionResult(summary: "Clicked \(element.displayName) in \(resolved.displayName).", windowID: resolved.windowID)
        case .typeText:
            let resolved = try resolveWindow(command.targetPhrase, selectedWindow: context.currentWindowID, runtime: runtime)
            let text = command.text?.nilIfBlank ?? ""
            guard text.isEmpty == false else {
                throw AgentToolError.missing("text")
            }

            guard let elementPhrase = command.elementPhrase?.nilIfBlank else {
                let shouldReplaceFocusedText = context.replacementTextWindowID == resolved.windowID
                if shouldReplaceFocusedText {
                    try clearFocusedTextBeforeTyping(window: resolved.windowID, runtime: runtime)
                }
                let response = try runtime.typeText(
                    window: resolved.windowID,
                    stateToken: nil,
                    elementIndex: nil,
                    text: text,
                    focusAssistMode: shouldReplaceFocusedText ? TypeTextFocusAssistModeDTO.none : .focusAndCaretEnd
                )
                context.replacementTextWindowID = nil
                guard response.ok else {
                    throw AgentToolError.invalid(response.summary)
                }
                return HeuristicExecutionResult(summary: "Typed into the focused text field in \(resolved.displayName).", windowID: resolved.windowID)
            }

            var state = try runtime.getWindowState(window: resolved.windowID, maxNodes: 450)
            var element = resolveElement(elementPhrase, in: state, purpose: .textEntry)
            warnIfNeeded(element, runtime: runtime)
            if shouldClearExistingTextBeforeTyping(elementPhrase) {
                let clearResponse = try runtime.setValue(
                    window: resolved.windowID,
                    stateToken: state.stateToken,
                    elementIndex: element.node.index,
                    value: ""
                )
                if clearResponse.ok {
                    state = try runtime.getWindowState(window: resolved.windowID, maxNodes: 450)
                    element = resolveElement(elementPhrase, in: state, purpose: .textEntry)
                } else {
                    runtime.recordWarning("Could not clear \(element.displayName) through AX before typing; using keyboard selection as a fallback.")
                    _ = try runtime.click(
                        window: resolved.windowID,
                        stateToken: state.stateToken,
                        elementIndex: element.node.index,
                        clickCount: nil
                    )
                    try clearFocusedTextBeforeTyping(window: resolved.windowID, runtime: runtime)
                    let response = try runtime.typeText(
                        window: resolved.windowID,
                        stateToken: nil,
                        elementIndex: nil,
                        text: text,
                        focusAssistMode: TypeTextFocusAssistModeDTO.none
                    )
                    context.replacementTextWindowID = nil
                    guard response.ok else {
                        throw AgentToolError.invalid(response.summary)
                    }
                    return HeuristicExecutionResult(summary: "Typed into \(element.displayName) in \(resolved.displayName).", windowID: resolved.windowID)
                }
            }
            let response = try runtime.typeText(
                window: resolved.windowID,
                stateToken: state.stateToken,
                elementIndex: element.node.index,
                text: text,
                focusAssistMode: .focusAndCaretEnd
            )
            context.replacementTextWindowID = nil
            guard response.ok else {
                throw AgentToolError.invalid(response.summary)
            }
            return HeuristicExecutionResult(summary: "Typed into \(element.displayName) in \(resolved.displayName).", windowID: resolved.windowID)
        case .pressKey:
            let resolved = try resolveWindow(command.targetPhrase, selectedWindow: context.currentWindowID, runtime: runtime)
            let key = command.key?.nilIfBlank ?? ""
            guard key.isEmpty == false else {
                throw AgentToolError.missing("key")
            }
            _ = try runtime.pressKey(window: resolved.windowID, stateToken: nil, key: key)
            if isTextReplacementShortcut(key) {
                context.replacementTextWindowID = resolved.windowID
            } else {
                context.replacementTextWindowID = nil
            }
            return HeuristicExecutionResult(summary: "Pressed \(key) in \(resolved.displayName).", windowID: resolved.windowID)
        case .scroll:
            context.replacementTextWindowID = nil
            let resolved = try resolveWindow(command.targetPhrase, selectedWindow: context.currentWindowID, runtime: runtime)
            let state = try runtime.getWindowState(window: resolved.windowID, maxNodes: 450)
            let element = resolveElement(command.elementPhrase, in: state, purpose: .scroll)
            warnIfNeeded(element, runtime: runtime)
            _ = try runtime.scroll(
                window: resolved.windowID,
                stateToken: state.stateToken,
                elementIndex: element.node.index,
                direction: command.direction ?? .down,
                pages: 1
            )
            return HeuristicExecutionResult(summary: "Scrolled \(command.direction?.rawValue ?? "down") in \(resolved.displayName).", windowID: resolved.windowID)
        case .setValue:
            let resolved = try resolveWindow(command.targetPhrase, selectedWindow: context.currentWindowID, runtime: runtime)
            let state = try runtime.getWindowState(window: resolved.windowID, maxNodes: 450)
            let element = resolveElement(command.elementPhrase, in: state, purpose: .setValue)
            warnIfNeeded(element, runtime: runtime)
            guard let value = command.value else {
                throw AgentToolError.missing("value")
            }
            _ = try runtime.setValue(window: resolved.windowID, stateToken: state.stateToken, elementIndex: element.node.index, value: value)
            return HeuristicExecutionResult(summary: "Set \(element.displayName) in \(resolved.displayName).", windowID: resolved.windowID)
        case .secondaryAction:
            let resolved = try resolveWindow(command.targetPhrase, selectedWindow: context.currentWindowID, runtime: runtime)
            let state = try runtime.getWindowState(window: resolved.windowID, maxNodes: 450)
            let element = resolveElement(command.elementPhrase, in: state, purpose: .secondaryAction(command.secondaryAction))
            warnIfNeeded(element, runtime: runtime)
            let action = command.secondaryAction?.nilIfBlank
                ?? element.node.secondaryActions.first
                ?? element.node.curatedSecondaryActions?.first
            guard let action else {
                throw AgentToolError.missing("secondaryAction")
            }
            _ = try runtime.performSecondaryAction(
                window: resolved.windowID,
                stateToken: state.stateToken,
                elementIndex: element.node.index,
                action: action
            )
            return HeuristicExecutionResult(summary: "Performed \(action) on \(element.displayName).", windowID: resolved.windowID)
        case .musicControl:
            let action = command.value?.nilIfBlank ?? "play"
            if action == "playQuery", let query = command.text?.nilIfBlank {
                let app = command.targetPhrase?.nilIfBlank ?? "Spotify"
                let response = try runtime.openApp(query: app)
                if let window = response.windows.first {
                    context.currentWindowID = window.windowID
                    _ = try? runtime.pressKey(window: window.windowID, stateToken: nil, key: "command+l")
                    try? clearFocusedTextBeforeTyping(window: window.windowID, runtime: runtime)
                    _ = try? runtime.typeText(
                        window: window.windowID,
                        stateToken: nil,
                        elementIndex: nil,
                        text: query,
                        focusAssistMode: TypeTextFocusAssistModeDTO.none
                    )
                    _ = try? runtime.pressKey(window: window.windowID, stateToken: nil, key: "return")
                    runtime.recordWarning("Music search is best-effort; the target app may show results instead of immediately playing the exact item.")
                    return HeuristicExecutionResult(summary: "Searched \(app) for \(query).", windowID: window.windowID)
                }
                return HeuristicExecutionResult(summary: "Opened \(response.appName ?? app) for \(query).", windowID: nil)
            }

            if command.targetPhrase?.nilIfBlank == nil, let windowID = context.currentWindowID {
                _ = try? runtime.highlightWindow(window: windowID, holdSeconds: 0.15)
            }
            let response = try runtime.musicControl(action: action, appHint: command.targetPhrase)
            if response.ok == false {
                throw AgentToolError.invalid(response.notes.joined(separator: " "))
            }
            return HeuristicExecutionResult(summary: response.summary, windowID: nil)
        case .moveWindow:
            let resolved = try resolveWindow(command.targetPhrase, selectedWindow: context.currentWindowID, runtime: runtime)
            guard command.numbers.count >= 2 else {
                throw AgentToolError.missing("x/y coordinates")
            }
            _ = try runtime.drag(window: resolved.windowID, toX: command.numbers[0], toY: command.numbers[1])
            return HeuristicExecutionResult(summary: "Moved \(resolved.displayName).", windowID: resolved.windowID)
        case .resizeWindow:
            let resolved = try resolveWindow(command.targetPhrase, selectedWindow: context.currentWindowID, runtime: runtime)
            let state = try runtime.getWindowState(window: resolved.windowID, maxNodes: 80)
            guard command.numbers.count >= 2 else {
                throw AgentToolError.missing("width/height")
            }
            _ = try runtime.setWindowFrame(
                window: resolved.windowID,
                x: state.window.frameAppKit.x,
                y: state.window.frameAppKit.y,
                width: command.numbers[0],
                height: command.numbers[1]
            )
            return HeuristicExecutionResult(summary: "Resized \(resolved.displayName).", windowID: resolved.windowID)
        case .setWindowFrame:
            let resolved = try resolveWindow(command.targetPhrase, selectedWindow: context.currentWindowID, runtime: runtime)
            guard command.numbers.count >= 4 else {
                throw AgentToolError.missing("x/y/width/height")
            }
            _ = try runtime.setWindowFrame(
                window: resolved.windowID,
                x: command.numbers[0],
                y: command.numbers[1],
                width: command.numbers[2],
                height: command.numbers[3]
            )
            return HeuristicExecutionResult(summary: "Set the frame for \(resolved.displayName).", windowID: resolved.windowID)
        }
    }
}

private enum ElementPurpose {
    case click
    case textEntry
    case scroll
    case setValue
    case secondaryAction(String?)
}

private struct ResolvedAgentWindow {
    let windowID: String
    let displayName: String
    let confidence: Int
    let candidateCount: Int
}

private struct ResolvedAgentElement {
    let node: AXPipelineV2SurfaceNodeDTO
    let displayName: String
    let confidence: Int
    let candidateCount: Int
}

private func resolveWindow(
    _ targetPhrase: String?,
    selectedWindow: String?,
    runtime: DesktopAgentToolRuntime
) throws -> ResolvedAgentWindow {
    let matcher = AgentTextMatcher(query: targetPhrase)
    let query = matcher.query
    let usesImplicitWindow = query.isEmpty || currentWindowAliases.contains(query)
    if let selectedWindow,
       usesImplicitWindow {
        if runtime.isOwnWindow(windowID: selectedWindow) {
            runtime.recordWarning("Ignored Aspi's own control window as the implicit target.")
        } else {
            return ResolvedAgentWindow(windowID: selectedWindow, displayName: "the selected window", confidence: 100, candidateCount: 1)
        }
    }

    let apps = try runtime.listApps()
    var candidates: [(WindowDTO, Int)] = []

    let appPool = apps.runningApps.filter { app in
        guard app.bundleID != AppBranding.bundleIdentifier else {
            return false
        }
        return app.onscreenWindowCount > 0 || query.isEmpty == false
    }

    for app in appPool {
        let appScore = matcher.score(haystack: "\(app.name) \(app.bundleID)")
        guard usesImplicitWindow || appScore > 0 else { continue }
        let windows = (try? runtime.listWindows(app: app.bundleID).windows) ?? []
        for window in windows where window.isOnScreen {
            let windowScore = matcher.score(haystack: "\(window.title) \(window.bundleID)") + appScore
            let frontmostBoost = app.isFrontmost && usesImplicitWindow ? 40 : 0
            candidates.append((window, windowScore + frontmostBoost))
        }
    }

    if candidates.isEmpty,
       usesImplicitWindow,
       let frontmost = apps.frontmostApp,
       frontmost.bundleID != AppBranding.bundleIdentifier {
        let windows = (try? runtime.listWindows(app: frontmost.bundleID).windows) ?? []
        candidates.append(contentsOf: windows.filter(\.isOnScreen).map { ($0, 35) })
    }

    guard let best = candidates.max(by: { $0.1 < $1.1 }) else {
        throw AgentToolError.invalid("No visible window matched '\(targetPhrase ?? "current window")'.")
    }

    let closeCandidates = candidates.filter { candidate in
        candidate.1 >= best.1 - 12
    }
    return ResolvedAgentWindow(
        windowID: best.0.windowID,
        displayName: best.0.title.isEmpty ? best.0.bundleID : best.0.title,
        confidence: best.1,
        candidateCount: closeCandidates.count
    )
}

private func resolveWindowOrOpenApp(
    _ targetPhrase: String?,
    selectedWindow: String?,
    runtime: DesktopAgentToolRuntime
) throws -> ResolvedAgentWindow {
    do {
        return try resolveWindow(targetPhrase, selectedWindow: selectedWindow, runtime: runtime)
    } catch {
        let target = targetPhrase?.nilIfBlank
        guard let target,
              currentWindowAliases.contains(target.normalizedAgentText) == false else {
            throw error
        }

        let response = try runtime.openApp(query: target)
        let windows = waitForWindowsIfNeeded(response: response, runtime: runtime)
        let matcher = AgentTextMatcher(query: target)
        let candidates = windows
            .filter { $0.isOnScreen && $0.isMinimized == false }
            .map { window in
                let baseScore = matcher.score(haystack: "\(window.title) \(window.bundleID)")
                let focusScore = (window.isFocused || window.isMain) ? 20 : 0
                return (window, max(baseScore, 55) + focusScore)
            }

        guard let best = candidates.max(by: { $0.1 < $1.1 }) else {
            throw AgentToolError.invalid("Opened \(response.appName ?? target), but no visible window appeared.")
        }

        return ResolvedAgentWindow(
            windowID: best.0.windowID,
            displayName: best.0.title.isEmpty ? (response.appName ?? best.0.bundleID) : best.0.title,
            confidence: best.1,
            candidateCount: max(1, candidates.count)
        )
    }
}

private let currentWindowAliases: Set<String> = [
    "selected",
    "current",
    "this",
    "active",
    "it",
    "that",
    "there",
    "same",
    "same one",
    "same app",
    "frontmost",
    "frontmost app",
]

private func resolveElement(
    _ elementPhrase: String?,
    in state: GetWindowStateResponse,
    purpose: ElementPurpose
) -> ResolvedAgentElement {
    let matcher = AgentTextMatcher(query: elementPhrase)
    let query = matcher.query
    let focusedIndex = state.focusedElement.index
    var candidates: [(AXPipelineV2SurfaceNodeDTO, Int)] = []

    for node in state.tree.nodes {
        var score = matcher.score(
            haystack: [
                node.displayRole,
                node.title,
                node.description,
                node.help,
                node.identifier,
                node.value?.preview,
                node.secondaryActions.joined(separator: " "),
                node.curatedSecondaryActions?.joined(separator: " "),
            ].compactMap { $0 }.joined(separator: " ")
        )

        if node.index == focusedIndex {
            score += query.isEmpty ? 35 : 10
        }
        score += roleBoost(for: node, purpose: purpose)
        if node.flags.contains("disabled") {
            score -= 60
        }
        if query.isEmpty == false || score > 0 {
            candidates.append((node, score))
        }
    }

    let fallback = state.tree.nodes.first ?? AXPipelineV2SurfaceNodeDTO.placeholder
    guard let best = candidates.max(by: { $0.1 < $1.1 }), best.1 > 0 else {
        return ResolvedAgentElement(
            node: fallback,
            displayName: fallback.title ?? fallback.description ?? fallback.displayRole,
            confidence: 0,
            candidateCount: state.tree.nodes.isEmpty ? 0 : 1
        )
    }

    let closeCandidates = candidates.filter { candidate in
        candidate.1 >= best.1 - 12
    }
    return ResolvedAgentElement(
        node: best.0,
        displayName: best.0.title ?? best.0.description ?? best.0.displayRole,
        confidence: best.1,
        candidateCount: closeCandidates.count
    )
}

private func roleBoost(for node: AXPipelineV2SurfaceNodeDTO, purpose: ElementPurpose) -> Int {
    let role = node.displayRole.normalizedAgentText
    switch purpose {
    case .click:
        if ["button", "link", "menu item", "tab", "checkbox", "radio", "pop up", "row"].contains(where: { role.contains($0) }) {
            return 45
        }
        return ["text field", "search text field", "combo box", "text entry"].contains { role.contains($0) } ? 28 : 0
    case .textEntry:
        var score = ["text field", "search text field", "text entry", "combo box"].contains { role.contains($0) } ? 80 : 0
        if node.flags.contains("settable") { score += 20 }
        return score
    case .scroll:
        return ["scroll", "table", "list", "outline", "html content", "standard window"].contains { role.contains($0) } ? 35 : 0
    case .setValue:
        var score = node.flags.contains("settable") ? 70 : 0
        if role.contains("text") || role.contains("combo") || role.contains("slider") { score += 30 }
        return score
    case .secondaryAction(let action):
        let actions = (node.secondaryActions + (node.curatedSecondaryActions ?? [])).joined(separator: " ").normalizedAgentText
        return action.map { scoreText(query: $0.normalizedAgentText, haystack: actions) + 30 } ?? (actions.isEmpty ? 0 : 40)
    }
}

private func scoreText(query: String, haystack: String) -> Int {
    AgentTextMatcher(query: query).score(haystack: haystack)
}

private struct AgentTextMatcher {
    let query: String
    private let variants: [Variant]

    init(query: String?) {
        self.query = query?.normalizedAgentText ?? ""
        variants = Self.buildVariants(for: self.query)
    }

    func score(haystack: String) -> Int {
        guard query.isEmpty == false else { return 0 }
        let normalizedHaystack = haystack.normalizedAgentText
        guard normalizedHaystack.isEmpty == false else { return 0 }
        let words = normalizedHaystack.split(separator: " ")
        return variants.map { score($0, haystack: normalizedHaystack, words: words) }.max() ?? 0
    }

    private func score(_ variant: Variant, haystack: String, words: [Substring]) -> Int {
        if haystack == variant.text { return 120 }
        var score = haystack.contains(variant.text) ? 80 : 0
        for token in variant.tokens where haystack.contains(token) {
            score += 18
        }
        if score == 0,
           variant.tokens.contains(where: { token in
               words.contains { word in
                   word.hasPrefix(token) || token.hasPrefix(word)
               }
           }) {
            score += 12
        }
        return score
    }

    private static func buildVariants(for query: String) -> [Variant] {
        guard query.isEmpty == false else { return [] }
        return queryVariants(for: query).map(Variant.init)
    }

    private struct Variant {
        let text: String
        let tokens: [String]

        init(_ text: String) {
            self.text = text
            tokens = text.split(separator: " ").map(String.init).filter { $0.count > 1 }
        }
    }
}

private func queryVariants(for normalizedQuery: String) -> [String] {
    var variants = Set([normalizedQuery])
    let aliasGroups: [[String]] = [
        ["address", "address bar", "url", "url bar", "location", "location bar", "search", "smart search"],
        ["email", "mail", "e mail", "username", "user name", "login", "account"],
        ["password", "passcode", "pass phrase", "secret"],
        ["message", "chat", "reply", "comment", "body", "text"],
        ["name", "full name", "first name", "last name"],
        ["browser", "safari", "chrome", "web"],
        ["music", "spotify", "song", "track", "playlist", "playback"],
        ["terminal", "shell", "console", "command line"],
        ["code", "editor", "vscode", "visual studio code"],
        ["settings", "preferences", "options"],
        ["ok", "okay", "confirm", "done"],
        ["cancel", "close", "dismiss"],
        ["find", "search"],
    ]

    for group in aliasGroups {
        let matchingAliases = group.filter { normalizedQuery.contains($0) }
        guard matchingAliases.isEmpty == false else { continue }
        for alias in matchingAliases {
            for replacement in group where replacement != alias {
                variants.insert(normalizedQuery.replacingOccurrences(of: alias, with: replacement))
                if normalizedQuery == alias {
                    variants.insert(replacement)
                }
            }
        }
    }

    return Array(variants)
}

private func warnIfNeeded(_ resolved: ResolvedAgentWindow, runtime: DesktopAgentToolRuntime) {
    if resolved.confidence < 45 {
        runtime.recordWarning("Best-effort window match used low confidence for \(resolved.displayName).")
    }
    if resolved.candidateCount > 1 {
        runtime.recordWarning("Multiple plausible windows matched; used \(resolved.displayName).")
    }
}

private func warnIfNeeded(_ resolved: ResolvedAgentElement, runtime: DesktopAgentToolRuntime) {
    if resolved.confidence < 45 {
        runtime.recordWarning("Best-effort element match used low confidence for \(resolved.displayName).")
    }
    if resolved.candidateCount > 1 {
        runtime.recordWarning("Multiple plausible elements matched; used \(resolved.displayName).")
    }
}

private extension Optional where Wrapped == String {
    var nilIfBlank: String? {
        guard let value = self?.trimmingCharacters(in: .whitespacesAndNewlines), value.isEmpty == false else {
            return nil
        }
        return value
    }
}

private extension String {
    var nilIfBlank: String? {
        let value = trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}

private extension AXPipelineV2SurfaceNodeDTO {
    static var placeholder: AXPipelineV2SurfaceNodeDTO {
        AXPipelineV2SurfaceNodeDTO(
            index: 0,
            displayIndex: nil,
            projectedIndex: 0,
            parentIndex: nil,
            depth: 0,
            primaryCanonicalIndex: 0,
            canonicalIndices: [],
            childIndices: [],
            displayRole: "window",
            rawRole: nil,
            rawSubrole: nil,
            title: nil,
            description: nil,
            help: nil,
            identifier: nil,
            url: nil,
            nodeID: nil,
            identity: nil,
            refetch: nil,
            refetchFingerprint: nil,
            value: nil,
            valueKind: nil,
            isValueSettable: nil,
            flags: [],
            secondaryActions: [],
            secondaryActionBindings: nil,
            affordances: nil,
            availableActions: nil,
            curatedSecondaryActions: nil,
            curatedAvailableActions: nil,
            parameterizedAttributes: nil,
            frameAppKit: nil,
            activationPointAppKit: nil,
            suggestedInteractionPointAppKit: nil,
            childCount: 0,
            interactionTraits: nil,
            profileHint: nil,
            transformNotes: []
        )
    }
}
