import Foundation

extension Notification.Name {
    static let agentSpeechOutputStarted = Notification.Name("ASPI.AgentSpeechOutputStarted")
    static let agentSpeechOutputEnded = Notification.Name("ASPI.AgentSpeechOutputEnded")
}

struct LocalSpeechConfiguration: Equatable {
    let enabled: Bool
    let modelID: String
    let serverURL: String
    let voice: String
    let speed: Double

    var baseURL: URL? {
        URL(string: serverURL.trimmingCharacters(in: CharacterSet(charactersIn: "/")))
    }

    var speechURL: URL? {
        baseURL?.appendingPathComponent("v1/audio/speech")
    }

    var host: String {
        baseURL?.host(percentEncoded: false) ?? "127.0.0.1"
    }

    var port: Int {
        baseURL?.port ?? 38288
    }
}

struct AgentSpeechVoiceOption: Equatable {
    let id: String
    let displayName: String
}

struct AgentSpeechSettingsStore: @unchecked Sendable {
    private let defaults: UserDefaults
    private let enabledKey = "ASPI.AgentSpeech.enabled"
    private let modelIDKey = "ASPI.AgentSpeech.modelID"
    private let serverURLKey = "ASPI.AgentSpeech.serverURL"
    private let voiceKey = "ASPI.AgentSpeech.voice"
    private let speedKey = "ASPI.AgentSpeech.speed"

    static let defaultEnabled = true
    static let defaultModelID = "mlx-community/Kokoro-82M-4bit"
    static let defaultServerURL = "http://127.0.0.1:38288"
    static let defaultVoice = "am_michael"
    static let defaultSpeed = 1.0
    static let voiceOptions: [AgentSpeechVoiceOption] = [
        AgentSpeechVoiceOption(id: "am_michael", displayName: "Michael - US male"),
        AgentSpeechVoiceOption(id: "am_adam", displayName: "Adam - US male"),
        AgentSpeechVoiceOption(id: "am_echo", displayName: "Echo - US male"),
        AgentSpeechVoiceOption(id: "am_eric", displayName: "Eric - US male"),
        AgentSpeechVoiceOption(id: "am_fenrir", displayName: "Fenrir - US male"),
        AgentSpeechVoiceOption(id: "am_liam", displayName: "Liam - US male"),
        AgentSpeechVoiceOption(id: "am_onyx", displayName: "Onyx - US male"),
        AgentSpeechVoiceOption(id: "am_puck", displayName: "Puck - US male"),
        AgentSpeechVoiceOption(id: "bm_daniel", displayName: "Daniel - UK male"),
        AgentSpeechVoiceOption(id: "bm_george", displayName: "George - UK male"),
        AgentSpeechVoiceOption(id: "bm_lewis", displayName: "Lewis - UK male"),
        AgentSpeechVoiceOption(id: "im_nicola", displayName: "Nicola - Italian male"),
        AgentSpeechVoiceOption(id: "pm_alex", displayName: "Alex - Portuguese male"),
        AgentSpeechVoiceOption(id: "af_bella", displayName: "Bella - US female"),
        AgentSpeechVoiceOption(id: "af_sarah", displayName: "Sarah - US female"),
        AgentSpeechVoiceOption(id: "bf_emma", displayName: "Emma - UK female"),
        AgentSpeechVoiceOption(id: "bf_isabella", displayName: "Isabella - UK female"),
    ]

    static let shared = AgentSpeechSettingsStore(defaults: .standard)

    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    var enabled: Bool {
        if defaults.object(forKey: enabledKey) == nil {
            return Self.defaultEnabled
        }
        return defaults.bool(forKey: enabledKey)
    }

    var modelID: String {
        cleaned(defaults.string(forKey: modelIDKey), fallback: Self.defaultModelID)
    }

    var serverURL: String {
        cleaned(defaults.string(forKey: serverURLKey), fallback: Self.defaultServerURL)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    var voice: String {
        cleaned(defaults.string(forKey: voiceKey), fallback: Self.defaultVoice)
    }

    var speed: Double {
        let value = defaults.double(forKey: speedKey)
        return value > 0 ? min(max(value, 0.5), 2.0) : Self.defaultSpeed
    }

    func setEnabled(_ enabled: Bool) {
        defaults.set(enabled, forKey: enabledKey)
    }

    func setModelID(_ modelID: String) {
        defaults.set(cleaned(modelID, fallback: Self.defaultModelID), forKey: modelIDKey)
    }

    func setServerURL(_ serverURL: String) {
        let value = cleaned(serverURL, fallback: Self.defaultServerURL)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        defaults.set(value, forKey: serverURLKey)
    }

    func setVoice(_ voice: String) {
        defaults.set(cleaned(voice, fallback: Self.defaultVoice), forKey: voiceKey)
    }

    func setSpeed(_ speed: Double) {
        defaults.set(min(max(speed, 0.5), 2.0), forKey: speedKey)
    }

    func configuration() -> LocalSpeechConfiguration {
        LocalSpeechConfiguration(
            enabled: enabled,
            modelID: modelID,
            serverURL: serverURL,
            voice: voice,
            speed: speed
        )
    }

    private func cleaned(_ value: String?, fallback: String) -> String {
        let cleaned = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return cleaned.isEmpty ? fallback : cleaned
    }
}

final class LocalSpeechRuntime: @unchecked Sendable {
    static let shared = LocalSpeechRuntime()

    private let lock = NSLock()
    private var process: Process?
    private var logHandle: FileHandle?
    private var lastLaunchAttempt = Date.distantPast

    private init() {}

    func ensureStarted(configuration: LocalSpeechConfiguration) {
        guard configuration.enabled else { return }
        if serverReachable(configuration: configuration) {
            return
        }
        if isProcessRunning() || Date().timeIntervalSince(lastLaunchAttempt) < 4 {
            return
        }

        lock.lock()
        lastLaunchAttempt = Date()
        lock.unlock()

        guard let command = serverCommand() else {
            return
        }

        let process = Process()
        process.executableURL = command.executable
        process.arguments = command.arguments + [
            "--host",
            configuration.host,
            "--port",
            String(configuration.port),
            "--log-dir",
            Self.serverLogDirectory().path,
        ]
        process.environment = environment()

        let log = openLog()
        process.standardOutput = log
        process.standardError = log
        process.terminationHandler = { [weak self] process in
            self?.recordTermination(process)
        }

        do {
            try process.run()
            lock.lock()
            self.process = process
            self.logHandle = log
            lock.unlock()
        } catch {
            try? log?.close()
        }
    }

    func synthesize(text: String, configuration: LocalSpeechConfiguration) throws -> Data {
        guard configuration.enabled, let url = configuration.speechURL else {
            throw AgentSpeechOutputError.localSpeechUnavailable
        }

        ensureStarted(configuration: configuration)
        guard waitUntilServerReachable(configuration: configuration, timeout: 8) else {
            throw AgentSpeechOutputError.localSpeechUnavailable
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "model": configuration.modelID,
            "input": text,
            "voice": configuration.voice,
            "speed": configuration.speed,
            "response_format": "wav",
        ])

        let result = try LocalModelHTTPTransport.request(request, timeout: 24)
        guard (200..<300).contains(result.statusCode), result.data.isEmpty == false else {
            throw AgentSpeechOutputError.localSpeechHTTP(status: result.statusCode)
        }
        return result.data
    }

    private func isProcessRunning() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return process?.isRunning == true
    }

    private func serverReachable(configuration: LocalSpeechConfiguration) -> Bool {
        guard let url = configuration.baseURL?.appendingPathComponent("v1/models") else {
            return false
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        do {
            let result = try LocalModelHTTPTransport.request(request, timeout: 0.45)
            return (200..<300).contains(result.statusCode)
        } catch {
            return false
        }
    }

    private func waitUntilServerReachable(configuration: LocalSpeechConfiguration, timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            if serverReachable(configuration: configuration) {
                return true
            }
            Thread.sleep(forTimeInterval: 0.2)
        } while Date() < deadline
        return false
    }

    private func serverCommand() -> (executable: URL, arguments: [String])? {
        let python = Self.venvPythonURL()
        let script = python
            .deletingLastPathComponent()
            .appendingPathComponent("mlx_audio.server")
        if FileManager.default.isExecutableFile(atPath: script.path) {
            return (script, [])
        }
        if FileManager.default.isExecutableFile(atPath: python.path) {
            return (python, ["-m", "mlx_audio.server"])
        }
        return nil
    }

    private func environment() -> [String: String] {
        var environment = ProcessInfo.processInfo.environment
        let support = Self.runtimeDirectory()
        try? FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        environment["HF_HOME"] = support.appendingPathComponent("huggingface", isDirectory: true).path
        environment["HF_HUB_CACHE"] = support.appendingPathComponent("huggingface/hub", isDirectory: true).path
        let homebrewUserBin = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".local/bin")
            .path
        let defaultPath = "\(homebrewUserBin):/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        environment["PATH"] = [environment["PATH"], defaultPath].compactMap { $0 }.joined(separator: ":")
        environment["PYTHONUNBUFFERED"] = "1"
        return environment
    }

    private func openLog() -> FileHandle? {
        let url = Self.logURL()
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: url.path) == false {
                FileManager.default.createFile(atPath: url.path, contents: nil)
            }
            let handle = try FileHandle(forWritingTo: url)
            try handle.seekToEnd()
            if let data = "\n\n--- Aspi speech server \(Date()) ---\n".data(using: .utf8) {
                try handle.write(contentsOf: data)
            }
            return handle
        } catch {
            return nil
        }
    }

    private func recordTermination(_ process: Process) {
        lock.lock()
        if self.process === process {
            self.process = nil
            try? logHandle?.close()
            logHandle = nil
        }
        lock.unlock()
    }

    static func runtimeDirectory() -> URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first!
            .appendingPathComponent("Aspi", isDirectory: true)
            .appendingPathComponent("TTSRuntime", isDirectory: true)
    }

    static func venvPythonURL() -> URL {
        runtimeDirectory()
            .appendingPathComponent("venv", isDirectory: true)
            .appendingPathComponent("bin/python3")
    }

    private static func logURL() -> URL {
        serverLogDirectory()
            .appendingPathComponent("mlx-audio-server.log")
    }

    private static func serverLogDirectory() -> URL {
        runtimeDirectory()
            .appendingPathComponent("Logs", isDirectory: true)
    }
}

final class AgentSpeechOutputController: @unchecked Sendable {
    private static let macOSFallbackVoice = "Daniel"

    private let queue = DispatchQueue(label: "Aspi.AgentSpeechOutput")
    private let lock = NSLock()
    private var generation = UUID()
    private var acceptedText = ""
    private var pendingText = ""
    private var activePlaybackProcess: Process?

    func begin() {
        cancel()
        let configuration = AgentSpeechSettingsStore.shared.configuration()
        if configuration.enabled {
            queue.async {
                LocalSpeechRuntime.shared.ensureStarted(configuration: configuration)
            }
        }
    }

    func speak(_ text: String) {
        begin()
        finish(finalText: text)
    }

    func accept(accumulatedText text: String) {
        let configuration = AgentSpeechSettingsStore.shared.configuration()
        guard configuration.enabled else { return }

        let chunks: [String]
        let currentGeneration: UUID
        lock.lock()
        if text.hasPrefix(acceptedText) == false {
            acceptedText = ""
            pendingText = ""
        }
        let delta = String(text.dropFirst(acceptedText.count))
        acceptedText = text
        pendingText += delta
        chunks = Self.popSpeakableChunks(from: &pendingText, force: false)
        currentGeneration = generation
        lock.unlock()

        enqueue(chunks: chunks, generation: currentGeneration, configuration: configuration)
    }

    func finish(finalText: String? = nil, completion: (@Sendable () -> Void)? = nil) {
        if let finalText {
            accept(accumulatedText: finalText)
        }

        let chunks: [String]
        let currentGeneration: UUID
        let configuration = AgentSpeechSettingsStore.shared.configuration()
        lock.lock()
        chunks = Self.popSpeakableChunks(from: &pendingText, force: true)
        currentGeneration = generation
        lock.unlock()

        enqueue(chunks: chunks, generation: currentGeneration, configuration: configuration)

        if let completion {
            queue.async { [weak self] in
                guard let self, self.isCurrent(currentGeneration) else { return }
                DispatchQueue.main.async {
                    guard self.isCurrent(currentGeneration) else { return }
                    completion()
                }
            }
        }
    }

    func cancel() {
        lock.lock()
        generation = UUID()
        acceptedText = ""
        pendingText = ""
        activePlaybackProcess?.terminate()
        activePlaybackProcess = nil
        lock.unlock()
    }

    private func enqueue(
        chunks: [String],
        generation: UUID,
        configuration: LocalSpeechConfiguration
    ) {
        let prepared = chunks
            .map(Self.cleanForSpeech)
            .filter { $0.isEmpty == false }
        guard prepared.isEmpty == false else { return }

        for chunk in prepared {
            queue.async { [weak self] in
                guard let self, self.isCurrent(generation) else { return }
                self.play(chunk: chunk, generation: generation, configuration: configuration)
            }
        }
    }

    private func play(
        chunk: String,
        generation: UUID,
        configuration: LocalSpeechConfiguration
    ) {
        if let audio = try? LocalSpeechRuntime.shared.synthesize(text: chunk, configuration: configuration),
           isCurrent(generation) {
            let url = temporaryAudioURL()
            do {
                try audio.write(to: url, options: .atomic)
                runPlaybackProcess(executable: "/usr/bin/afplay", arguments: [url.path], generation: generation)
                try? FileManager.default.removeItem(at: url)
                return
            } catch {
                try? FileManager.default.removeItem(at: url)
            }
        }

        guard isCurrent(generation) else { return }
        runPlaybackProcess(executable: "/usr/bin/say", arguments: ["-v", Self.macOSFallbackVoice, chunk], generation: generation)
    }

    private func runPlaybackProcess(
        executable: String,
        arguments: [String],
        generation: UUID
    ) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments

        lock.lock()
        guard self.generation == generation else {
            lock.unlock()
            return
        }
        activePlaybackProcess = process
        lock.unlock()

        do {
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: .agentSpeechOutputStarted, object: self)
            }
            try process.run()
            process.waitUntilExit()
        } catch {}
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .agentSpeechOutputEnded, object: self)
        }

        lock.lock()
        if activePlaybackProcess === process {
            activePlaybackProcess = nil
        }
        lock.unlock()
    }

    private func isCurrent(_ value: UUID) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return generation == value
    }

    private func temporaryAudioURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("aspi-tts-\(UUID().uuidString)")
            .appendingPathExtension("wav")
    }

    private static func popSpeakableChunks(from text: inout String, force: Bool) -> [String] {
        var chunks: [String] = []

        while let range = nextSentenceRange(in: text) {
            let chunk = String(text[range]).trimmingCharacters(in: .whitespacesAndNewlines)
            text.removeSubrange(text.startIndex..<range.upperBound)
            if chunk.isEmpty == false {
                chunks.append(chunk)
            }
        }

        if force {
            let rest = text.trimmingCharacters(in: .whitespacesAndNewlines)
            text = ""
            if rest.isEmpty == false {
                chunks.append(rest)
            }
            return chunks
        }

        let softLimit = 220
        if text.count >= softLimit,
           let split = preferredSoftSplitIndex(in: text, limit: softLimit) {
            let chunk = String(text[..<split]).trimmingCharacters(in: .whitespacesAndNewlines)
            text.removeSubrange(text.startIndex..<split)
            if chunk.isEmpty == false {
                chunks.append(chunk)
            }
        }

        return chunks
    }

    private static func nextSentenceRange(in text: String) -> Range<String.Index>? {
        var previous: Character?
        for index in text.indices {
            let character = text[index]
            if character == "\n" {
                let next = text.index(after: index)
                let prefix = text[text.startIndex..<next]
                if prefix.trimmingCharacters(in: .whitespacesAndNewlines).count >= 24 {
                    return text.startIndex..<next
                }
            }
            if ".!?。？！".contains(character) {
                if previous?.isNumber == true,
                   text.index(after: index) < text.endIndex,
                   text[text.index(after: index)].isNumber {
                    previous = character
                    continue
                }
                var upper = text.index(after: index)
                while upper < text.endIndex, text[upper].isWhitespace {
                    upper = text.index(after: upper)
                }
                return text.startIndex..<upper
            }
            previous = character
        }
        return nil
    }

    private static func preferredSoftSplitIndex(in text: String, limit: Int) -> String.Index? {
        let capped = text.index(text.startIndex, offsetBy: min(limit, text.count), limitedBy: text.endIndex) ?? text.endIndex
        let prefix = text[text.startIndex..<capped]
        for marker in [", ", "; ", ": ", " - "] {
            if let range = prefix.range(of: marker, options: .backwards) {
                return range.upperBound
            }
        }
        if let space = prefix.lastIndex(where: { $0.isWhitespace }) {
            return text.index(after: space)
        }
        return capped
    }

    private static func cleanForSpeech(_ text: String) -> String {
        text
            .replacingOccurrences(of: #"\[([^\]]+)\]\([^)]+\)"#, with: "$1", options: .regularExpression)
            .replacingOccurrences(of: #"(?m)^\s{0,3}#{1,6}\s+"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"(?m)^\s*[-*]\s+"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"`([^`]+)`"#, with: "$1", options: .regularExpression)
            .replacingOccurrences(of: "**", with: "")
            .replacingOccurrences(of: "__", with: "")
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

private enum AgentSpeechOutputError: Error {
    case localSpeechUnavailable
    case localSpeechHTTP(status: Int)
}
