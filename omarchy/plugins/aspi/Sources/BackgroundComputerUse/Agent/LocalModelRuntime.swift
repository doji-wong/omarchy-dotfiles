import Darwin
import Foundation

struct LocalModelConfiguration: Equatable {
    let enabled: Bool
    let modelID: String
    let serverURL: String

    var baseURL: URL? {
        URL(string: serverURL.trimmingCharacters(in: CharacterSet(charactersIn: "/")))
    }

    var chatCompletionsURL: URL? {
        baseURL?.appendingPathComponent("v1/chat/completions")
    }

    var modelsURL: URL? {
        baseURL?.appendingPathComponent("v1/models")
    }

    var host: String {
        baseURL?.host(percentEncoded: false) ?? "127.0.0.1"
    }

    var port: Int {
        baseURL?.port ?? 38287
    }

    var runner: LocalModelRunner {
        let value = modelID.lowercased()
        if value.contains("gemma-4") || value.contains("gemma4") {
            return .mlxVLM
        }
        return .mlxLM
    }
}

struct PythonRuntimeVersion: Comparable, CustomStringConvertible {
    let major: Int
    let minor: Int
    let patch: Int

    var description: String {
        "\(major).\(minor).\(patch)"
    }

    static func < (lhs: PythonRuntimeVersion, rhs: PythonRuntimeVersion) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        return lhs.patch < rhs.patch
    }
}

enum LocalModelRunner: String, CaseIterable {
    case mlxLM
    case mlxVLM

    var dto: LocalModelRunnerDTO {
        switch self {
        case .mlxLM:
            return .mlxLM
        case .mlxVLM:
            return .mlxVLM
        }
    }

    var displayName: String {
        switch self {
        case .mlxLM:
            return "MLX-LM"
        case .mlxVLM:
            return "MLX-VLM"
        }
    }

    var packageName: String {
        switch self {
        case .mlxLM:
            return "mlx-lm"
        case .mlxVLM:
            return "mlx-vlm"
        }
    }

    var moduleName: String {
        switch self {
        case .mlxLM:
            return "mlx_lm"
        case .mlxVLM:
            return "mlx_vlm"
        }
    }

    var serverModuleName: String {
        switch self {
        case .mlxLM:
            return "mlx_lm.server"
        case .mlxVLM:
            return "mlx_vlm.server"
        }
    }

    var serverExecutableName: String {
        switch self {
        case .mlxLM:
            return "mlx_lm.server"
        case .mlxVLM:
            return "mlx_vlm.server"
        }
    }

    var minimumPythonVersion: PythonRuntimeVersion {
        switch self {
        case .mlxLM:
            return PythonRuntimeVersion(major: 3, minor: 9, patch: 0)
        case .mlxVLM:
            return PythonRuntimeVersion(major: 3, minor: 10, patch: 0)
        }
    }

    var minimumPythonDescription: String {
        "\(minimumPythonVersion.major).\(minimumPythonVersion.minor)+"
    }
}

final class LocalModelRuntime: @unchecked Sendable {
    static let shared = LocalModelRuntime()

    private let lock = NSLock()
    private var process: Process?
    private var serverLogHandle: FileHandle?
    private var lastError: String?
    private var logTail = ""
    private var lastChatProbe: LocalModelChatProbe?

    private init() {}

    func status(configuration: LocalModelConfiguration) -> LocalModelStatusResponse {
        guard configuration.enabled else {
            return response(
                configuration: configuration,
                state: .disabled,
                processRunning: isProcessRunning(),
                ready: false,
                summary: "Local Gemma/MLX is disabled by configuration.",
                recovery: ["Set up or start the local model from Agent Modes to let Gemma drive desktop actions."],
                notes: []
            )
        }

        guard configuration.chatCompletionsURL != nil,
              configuration.modelsURL != nil else {
            return response(
                configuration: configuration,
                state: .failed,
                processRunning: isProcessRunning(),
                ready: false,
                summary: "Local model server URL is invalid.",
                recovery: ["Use a loopback URL like http://127.0.0.1:38287."],
                notes: []
            )
        }

        let processRunning = isProcessRunning()
        if ping(configuration: configuration) {
            if processRunning {
                return response(
                    configuration: configuration,
                    state: .ready,
                    processRunning: true,
                    ready: true,
                    summary: "\(configuration.runner.displayName) server is ready.",
                    recovery: [],
                    notes: currentNotes() + ["Aspi will send planner prompts only to \(configuration.serverURL)."]
                )
            }

            let probe = cachedChatProbe(configuration: configuration, timeout: 12)
            if probe.ok {
                return response(
                    configuration: configuration,
                    state: .ready,
                    processRunning: false,
                    ready: true,
                    summary: "\(configuration.runner.displayName) server is ready.",
                    recovery: [],
                    notes: currentNotes() + [
                        "Aspi detected an already-running local model server at \(configuration.serverURL).",
                        "Aspi will send planner prompts only to \(configuration.serverURL).",
                    ]
                )
            }

            return response(
                configuration: configuration,
                state: .failed,
                processRunning: false,
                ready: false,
                summary: "\(configuration.runner.displayName) server is reachable, but chat completions are failing.",
                recovery: [
                    "Click Start / Download to replace the stale local model server.",
                    "If another app owns \(configuration.serverURL), stop it or choose a different Server URL.",
                ],
                notes: currentNotes() + ["Chat probe failed: \(probe.message)"]
            )
        }

        if processRunning {
            return response(
                configuration: configuration,
                state: .starting,
                processRunning: true,
                ready: false,
                summary: "\(configuration.runner.displayName) server is starting.",
                recovery: ["Wait for \(configuration.runner.displayName) to finish loading or downloading \(configuration.modelID)."],
                notes: currentNotes()
            )
        }

        let storedError = currentError()
        if storedError == nil, pythonWithMLXModule(for: configuration.runner) == nil {
            return response(
                configuration: configuration,
                state: .failed,
                processRunning: false,
                ready: false,
                summary: "\(configuration.runner.displayName) is not installed for a compatible Python runtime.",
                recovery: installRecovery(for: configuration.runner),
                notes: pythonCandidateNotes(for: configuration.runner)
            )
        }
        return response(
            configuration: configuration,
            state: storedError == nil ? .notRunning : .failed,
            processRunning: false,
            ready: false,
            summary: storedError ?? "\(configuration.runner.displayName) server is not running.",
            recovery: storedError == nil
                ? ["Click Start / Download in Runtime to load the local model server."]
                : installRecovery(for: configuration.runner),
            notes: currentNotes()
        )
    }

    func install(configuration: LocalModelConfiguration) -> LocalModelStatusResponse {
        lock.lock()
        lastError = nil
        logTail = ""
        lock.unlock()

        let venvURL = Self.runtimeVenvDirectory(for: configuration.runner)
        let venvPython = venvURL.appendingPathComponent("bin/python3")
        do {
            let existingVenvIsCompatible = FileManager.default.isExecutableFile(atPath: venvPython.path)
                && pythonMeetsMinimum(venvPython, for: configuration.runner)
            let basePython = try existingVenvIsCompatible
                ? venvPython
                : compatibleBasePython(for: configuration.runner)

            try FileManager.default.createDirectory(
                at: Self.runtimeDirectory(),
                withIntermediateDirectories: true
            )

            if FileManager.default.fileExists(atPath: venvPython.path) == false {
                appendLog("Creating Aspi \(configuration.runner.displayName) Python environment with \(basePython.path)\n")
                let createResult = try runStreamingProcess(
                    executableURL: basePython,
                    arguments: ["-m", "venv", venvURL.path],
                    timeout: 120
                )
                guard createResult == 0 else {
                    throw AgentToolError.invalid("Python venv creation failed with status \(createResult).")
                }
            }

            guard pythonMeetsMinimum(venvPython, for: configuration.runner) else {
                throw AgentToolError.invalid("\(configuration.runner.displayName) requires Python \(configuration.runner.minimumPythonDescription); \(venvPython.path) is older.")
            }

            appendLog("Installing or updating \(configuration.runner.packageName) in \(venvURL.path)\n")
            appendLog("Pinning urllib3<2 for Apple's LibreSSL-backed Python runtime.\n")
            let installResult = try runStreamingProcess(
                executableURL: venvPython,
                arguments: ["-m", "pip", "install", "--upgrade", "pip", "urllib3<2", configuration.runner.packageName],
                timeout: 1_200
            )
            guard installResult == 0 else {
                throw AgentToolError.invalid("pip install \(configuration.runner.packageName) failed with status \(installResult).")
            }

            guard usableRuntimeInstalled(python: venvPython, runner: configuration.runner) else {
                throw AgentToolError.invalid("\(configuration.runner.displayName) installed, but Aspi could not find the \(configuration.runner.serverExecutableName) server entrypoint.")
            }

            lock.lock()
            lastError = nil
            lock.unlock()

            return response(
                configuration: configuration,
                state: .notRunning,
                processRunning: isProcessRunning(),
                ready: false,
                summary: "\(configuration.runner.displayName) is installed. Click Start / Download to load \(configuration.modelID).",
                recovery: [],
                notes: currentNotes()
            )
        } catch {
            lock.lock()
            lastError = "MLX installation failed: \(error.localizedDescription)"
            lock.unlock()
            return response(
                configuration: configuration,
                state: .failed,
                processRunning: isProcessRunning(),
                ready: false,
                summary: "MLX installation failed: \(error.localizedDescription)",
                recovery: installRecovery(for: configuration.runner),
                notes: currentNotes() + pythonCandidateNotes(for: configuration.runner)
            )
        }
    }

    func start(configuration: LocalModelConfiguration) -> LocalModelStatusResponse {
        guard configuration.baseURL != nil else {
            return response(
                configuration: configuration,
                state: .failed,
                processRunning: false,
                ready: false,
                summary: "Local model server URL is invalid.",
                recovery: ["Use a loopback URL like http://127.0.0.1:38287."],
                notes: []
            )
        }

        if ping(configuration: configuration) {
            if isProcessRunning() || cachedChatProbe(configuration: configuration, timeout: 12).ok {
                return status(configuration: configuration)
            }
            appendLog("Detected a stale \(configuration.runner.displayName) server on port \(configuration.port). Attempting to replace it.\n")
            if terminateAspiServerOnConfiguredPort(configuration: configuration) == false, ping(configuration: configuration) {
                lock.lock()
                lastError = "\(configuration.runner.displayName) is listening on port \(configuration.port), but Aspi could not replace it."
                lock.unlock()
                return status(configuration: configuration)
            }
        }

        guard pythonWithMLXModule(for: configuration.runner) != nil else {
            lock.lock()
            lastError = "\(configuration.runner.displayName) is not installed for a compatible Python runtime."
            logTail = "\(configuration.runner.displayName) requires Python \(configuration.runner.minimumPythonDescription) and the \(configuration.runner.serverExecutableName) server entrypoint. Click Set Up Local Model so Aspi can prepare the runtime."
            lock.unlock()
            return status(configuration: configuration)
        }

        lock.lock()
        if let process, process.isRunning {
            lock.unlock()
            return status(configuration: configuration)
        }
        lastError = nil
        logTail = ""
        lock.unlock()

        let launched = launchServer(configuration: configuration)
        if launched == false {
            return status(configuration: configuration)
        }

        let deadline = Date().addingTimeInterval(1.6)
        while Date() < deadline {
            if ping(configuration: configuration) {
                break
            }
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.05))
        }
        return status(configuration: configuration)
    }

    func stop(configuration: LocalModelConfiguration) -> LocalModelStatusResponse {
        lock.lock()
        let process = self.process
        self.process = nil
        let logHandle = serverLogHandle
        serverLogHandle = nil
        lock.unlock()

        if process?.isRunning == true {
            process?.terminate()
        }
        try? logHandle?.close()
        return status(configuration: configuration)
    }

    func uninstall(configuration: LocalModelConfiguration) -> LocalModelStatusResponse {
        _ = stop(configuration: configuration)
        let venvURL = Self.runtimeVenvDirectory(for: configuration.runner)
        let cacheURL = Self.runtimeDirectory()
            .deletingLastPathComponent()
            .appendingPathComponent("huggingface", isDirectory: true)
        do {
            if FileManager.default.fileExists(atPath: venvURL.path) {
                try FileManager.default.removeItem(at: venvURL)
            }
            if FileManager.default.fileExists(atPath: cacheURL.path) {
                try FileManager.default.removeItem(at: cacheURL)
            }
            lock.lock()
            lastError = nil
            logTail = "\(configuration.runner.displayName) runtime and Aspi model cache were removed.\n"
            lock.unlock()
            return response(
                configuration: configuration,
                state: .notRunning,
                processRunning: false,
                ready: false,
                summary: "\(configuration.runner.displayName) runtime was removed.",
                recovery: ["Click Set Up Local Model to install it again."],
                notes: currentNotes()
            )
        } catch {
            lock.lock()
            lastError = "Could not remove \(configuration.runner.displayName): \(error.localizedDescription)"
            logTail = "Failed to remove \(venvURL.path): \(error.localizedDescription)\n"
            lock.unlock()
            return response(
                configuration: configuration,
                state: .failed,
                processRunning: false,
                ready: false,
                summary: "Could not remove \(configuration.runner.displayName).",
                recovery: ["Quit any running local model process and try Remove again."],
                notes: currentNotes()
            )
        }
    }

    private func launchServer(configuration: LocalModelConfiguration) -> Bool {
        guard let python = pythonWithMLXModule(for: configuration.runner) else {
            lock.lock()
            lastError = "\(configuration.runner.displayName) is not installed for a compatible Python runtime."
            lock.unlock()
            return false
        }
        let process = Process()
        let command = serverCommand(python: python, runner: configuration.runner)
        guard let logHandle = openServerLog(configuration: configuration) else {
            lock.lock()
            lastError = "Could not open the \(configuration.runner.displayName) server log."
            lock.unlock()
            return false
        }
        process.executableURL = command.executable
        process.arguments = command.arguments + [
            "--host",
            configuration.host,
            "--port",
            String(configuration.port),
            "--model",
            configuration.modelID,
        ]
        process.standardOutput = logHandle
        process.standardError = logHandle
        process.environment = environment()

        process.terminationHandler = { [weak self] process in
            self?.recordTermination(process)
        }

        do {
            try process.run()
            lock.lock()
            self.process = process
            self.serverLogHandle = logHandle
            lock.unlock()
            return true
        } catch {
            try? logHandle.close()
            lock.lock()
            lastError = "Could not start \(configuration.runner.displayName): \(error.localizedDescription)"
            lock.unlock()
            return false
        }
    }

    private func environment() -> [String: String] {
        var environment = ProcessInfo.processInfo.environment
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first?
            .appendingPathComponent("Aspi", isDirectory: true)
            .appendingPathComponent("Models", isDirectory: true)
        if let appSupport {
            try? FileManager.default.createDirectory(at: appSupport, withIntermediateDirectories: true)
            environment["HF_HOME"] = appSupport.appendingPathComponent("huggingface", isDirectory: true).path
            environment["HF_HUB_CACHE"] = appSupport.appendingPathComponent("huggingface/hub", isDirectory: true).path
        }
        let defaultPath = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        environment["PATH"] = [environment["PATH"], defaultPath].compactMap { $0 }.joined(separator: ":")
        environment["PYTHONUNBUFFERED"] = "1"
        return environment
    }

    private static func runtimeDirectory() -> URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first!
            .appendingPathComponent("Aspi", isDirectory: true)
            .appendingPathComponent("MLXRuntime", isDirectory: true)
    }

    private static func runtimeVenvDirectory(for runner: LocalModelRunner) -> URL {
        runtimeDirectory().appendingPathComponent(
            runner == .mlxVLM ? "venv-py310" : "venv",
            isDirectory: true
        )
    }

    private static func logsDirectory() -> URL {
        runtimeDirectory().appendingPathComponent("Logs", isDirectory: true)
    }

    private static func serverLogURL(for runner: LocalModelRunner) -> URL {
        logsDirectory().appendingPathComponent("\(runner.rawValue)-server.log")
    }

    private static func managedPythonDirectory() -> URL {
        runtimeDirectory().appendingPathComponent("Python", isDirectory: true)
    }

    private static func downloadsDirectory() -> URL {
        runtimeDirectory().appendingPathComponent("Downloads", isDirectory: true)
    }

    private func pythonWithMLXModule(for runner: LocalModelRunner) -> URL? {
        pythonCandidates(for: runner).first { usableRuntimeInstalled(python: $0, runner: runner) }
    }

    private func compatibleBasePython(for runner: LocalModelRunner) throws -> URL {
        if let candidate = basePythonCandidate(for: runner) {
            return candidate
        }
        return try installManagedPython(for: runner)
    }

    private func basePythonCandidate(for runner: LocalModelRunner) -> URL? {
        basePythonCandidates(for: runner).first { pythonMeetsMinimum($0, for: runner) }
    }

    private func pythonCandidates(for runner: LocalModelRunner? = nil) -> [URL] {
        var candidates: [URL] = []
        if let configured = ProcessInfo.processInfo.environment["ASPI_MLX_PYTHON"], configured.isEmpty == false {
            candidates.append(URL(fileURLWithPath: configured))
        }
        if let runner {
            candidates.append(Self.runtimeVenvDirectory(for: runner).appendingPathComponent("bin/python3"))
        } else {
            candidates.append(Self.runtimeVenvDirectory(for: .mlxVLM).appendingPathComponent("bin/python3"))
            candidates.append(Self.runtimeVenvDirectory(for: .mlxLM).appendingPathComponent("bin/python3"))
        }
        candidates.append(contentsOf: basePythonCandidates(for: runner ?? .mlxVLM))

        var seen = Set<String>()
        return candidates.filter { url in
            guard seen.contains(url.path) == false else { return false }
            seen.insert(url.path)
            return FileManager.default.isExecutableFile(atPath: url.path)
        }
    }

    private func basePythonCandidates(for runner: LocalModelRunner) -> [URL] {
        var candidates = managedPythonCandidates(for: runner)
        candidates.append(contentsOf: externalPythonCandidates())
        return uniqueExecutableCandidates(candidates)
    }

    private func managedPythonCandidates(for runner: LocalModelRunner) -> [URL] {
        let parent = Self.managedPythonDirectory()
        guard let contents = try? FileManager.default.contentsOfDirectory(
            at: parent,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        return contents
            .map { $0.appendingPathComponent("bin/python3") }
            .filter { pythonMeetsMinimum($0, for: runner) }
            .sorted { $0.path > $1.path }
    }

    private func externalPythonCandidates() -> [URL] {
        var candidates: [URL] = []
        if let configured = ProcessInfo.processInfo.environment["ASPI_MLX_PYTHON"], configured.isEmpty == false {
            candidates.append(URL(fileURLWithPath: configured))
        }
        candidates.append(URL(fileURLWithPath: "/opt/homebrew/bin/python3"))
        candidates.append(URL(fileURLWithPath: "/usr/local/bin/python3"))
        candidates.append(URL(fileURLWithPath: "/Library/Frameworks/Python.framework/Versions/Current/bin/python3"))
        candidates.append(URL(fileURLWithPath: "/usr/bin/python3"))
        return uniqueExecutableCandidates(candidates)
    }

    private func uniqueExecutableCandidates(_ candidates: [URL]) -> [URL] {
        var seen = Set<String>()
        return candidates.filter { url in
            guard seen.contains(url.path) == false else { return false }
            seen.insert(url.path)
            return FileManager.default.isExecutableFile(atPath: url.path)
        }
    }

    private func installManagedPython(for runner: LocalModelRunner) throws -> URL {
        let asset = try latestStandalonePythonAsset()
        let installRoot = Self.managedPythonDirectory()
            .appendingPathComponent(asset.name.removingTarGzSuffix, isDirectory: true)
            .appendingPathComponent("python", isDirectory: true)
        let installedPython = installRoot.appendingPathComponent("bin/python3")
        if pythonMeetsMinimum(installedPython, for: runner) {
            appendLog("Using Aspi's private Python at \(installedPython.path)\n")
            return installedPython
        }

        try FileManager.default.createDirectory(
            at: Self.downloadsDirectory(),
            withIntermediateDirectories: true
        )
        try FileManager.default.createDirectory(
            at: Self.managedPythonDirectory(),
            withIntermediateDirectories: true
        )

        let archive = Self.downloadsDirectory().appendingPathComponent(asset.name)
        appendLog("Downloading private Python \(asset.displayVersion) for Aspi...\n")
        appendLog("Source: python-build-standalone \(asset.releaseTag)\n")
        try downloadFile(from: asset.downloadURL, to: archive)

        let extractRoot = Self.runtimeDirectory()
            .appendingPathComponent("Extracting-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.removeItem(at: extractRoot)
        try FileManager.default.createDirectory(at: extractRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: extractRoot) }

        appendLog("Preparing Aspi's private Python runtime...\n")
        let tarResult = try runStreamingProcess(
            executableURL: URL(fileURLWithPath: "/usr/bin/tar"),
            arguments: ["-xzf", archive.path, "-C", extractRoot.path],
            timeout: 180
        )
        guard tarResult == 0 else {
            try? FileManager.default.removeItem(at: archive)
            throw AgentToolError.invalid("Python archive extraction failed with status \(tarResult).")
        }

        let extractedPython = try findPythonExecutable(under: extractRoot)
        let extractedRoot = extractedPython
            .deletingLastPathComponent()
            .deletingLastPathComponent()

        try? FileManager.default.removeItem(at: installRoot.deletingLastPathComponent())
        try FileManager.default.createDirectory(
            at: installRoot.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try FileManager.default.moveItem(
            at: extractedRoot,
            to: installRoot
        )

        guard pythonMeetsMinimum(installedPython, for: runner) else {
            throw AgentToolError.invalid("Downloaded Python did not satisfy \(runner.minimumPythonDescription).")
        }
        appendLog("Private Python is ready at \(installedPython.path)\n")
        return installedPython
    }

    private func latestStandalonePythonAsset() throws -> StandalonePythonAsset {
        let releaseURL = URL(string: "https://api.github.com/repos/astral-sh/python-build-standalone/releases/latest")!
        var request = URLRequest(url: releaseURL)
        request.httpMethod = "GET"
        request.addValue("Aspi", forHTTPHeaderField: "User-Agent")
        request.addValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let result = try LocalModelHTTPTransport.request(request, timeout: 45)
        guard (200..<300).contains(result.statusCode) else {
            throw AgentToolError.invalid("Could not read the latest standalone Python release from GitHub.")
        }

        let release = try JSONDecoder().decode(GitHubReleaseDTO.self, from: result.data)
        let target = pythonStandaloneTargetTriple()
        let suffix = "-\(target)-install_only.tar.gz"
        guard let asset = release.assets
            .filter({ $0.name.hasPrefix("cpython-3.12.") && $0.name.hasSuffix(suffix) })
            .sorted(by: { $0.name > $1.name })
            .first,
            let downloadURL = URL(string: asset.browserDownloadURL) else {
            throw AgentToolError.invalid("No Python 3.12 standalone build was found for \(target).")
        }

        return StandalonePythonAsset(
            name: asset.name,
            releaseTag: release.tagName,
            downloadURL: downloadURL
        )
    }

    private func pythonStandaloneTargetTriple() -> String {
        var systemInfo = utsname()
        uname(&systemInfo)
        let machine = withUnsafePointer(to: &systemInfo.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: 1) {
                String(cString: $0)
            }
        }
        return machine == "x86_64" ? "x86_64-apple-darwin" : "aarch64-apple-darwin"
    }

    private func downloadFile(from source: URL, to destination: URL) throws {
        if FileManager.default.fileExists(atPath: destination.path) {
            appendLog("Using cached download \(destination.lastPathComponent)\n")
            return
        }

        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 60
        configuration.timeoutIntervalForResource = 900
        let session = URLSession(configuration: configuration)
        let semaphore = DispatchSemaphore(value: 0)
        let box = LocalFileDownloadBox()
        var request = URLRequest(url: source)
        request.addValue("Aspi", forHTTPHeaderField: "User-Agent")

        let task = session.downloadTask(with: request) { temporaryURL, response, error in
            defer { semaphore.signal() }
            if let error {
                box.store(.failure(error))
                return
            }
            if let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) == false {
                box.store(.failure(AgentToolError.invalid("Python download returned HTTP \(http.statusCode).")))
                return
            }
            guard let temporaryURL else {
                box.store(.failure(AgentToolError.invalid("Python download did not produce a file.")))
                return
            }
            do {
                try? FileManager.default.removeItem(at: destination)
                try FileManager.default.moveItem(at: temporaryURL, to: destination)
                box.store(.success(()))
            } catch {
                box.store(.failure(error))
            }
        }
        task.resume()
        semaphore.wait()
        session.invalidateAndCancel()
        try box.result().get()
    }

    private func findPythonExecutable(under root: URL) throws -> URL {
        let preferred = root.appendingPathComponent("python/bin/python3")
        if FileManager.default.isExecutableFile(atPath: preferred.path) {
            return preferred
        }

        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else {
            throw AgentToolError.invalid("Could not inspect extracted Python archive.")
        }

        for case let url as URL in enumerator {
            if url.lastPathComponent == "python3",
               url.deletingLastPathComponent().lastPathComponent == "bin",
               FileManager.default.isExecutableFile(atPath: url.path) {
                return url
            }
        }
        throw AgentToolError.invalid("Downloaded Python archive did not contain bin/python3.")
    }

    private func moduleInstalled(python: URL, runner: LocalModelRunner) -> Bool {
        moduleInstalled(python: python, moduleName: runner.moduleName)
    }

    private func moduleInstalled(python: URL, moduleName: String) -> Bool {
        (try? runStreamingProcess(
            executableURL: python,
            arguments: [
                "-c",
                "import importlib.util, sys; sys.exit(0 if importlib.util.find_spec('\(moduleName)') else 1)",
            ],
            timeout: 5,
            appendOutput: false
        )) == 0
    }

    private func usableRuntimeInstalled(python: URL, runner: LocalModelRunner) -> Bool {
        pythonMeetsMinimum(python, for: runner)
            && moduleInstalled(python: python, runner: runner)
            && serverCommandAvailable(python: python, runner: runner)
    }

    private func serverCommandAvailable(python: URL, runner: LocalModelRunner) -> Bool {
        let script = python
            .deletingLastPathComponent()
            .appendingPathComponent(runner.serverExecutableName)
        if FileManager.default.isExecutableFile(atPath: script.path) {
            return true
        }
        return moduleInstalled(python: python, moduleName: runner.serverModuleName)
    }

    private func pythonMeetsMinimum(_ python: URL, for runner: LocalModelRunner) -> Bool {
        guard let version = pythonVersion(python) else { return false }
        return version >= runner.minimumPythonVersion
    }

    private func pythonVersion(_ python: URL) -> PythonRuntimeVersion? {
        guard let output = try? runCapturingProcess(
            executableURL: python,
            arguments: [
                "-c",
                "import sys; print(f'{sys.version_info.major}.{sys.version_info.minor}.{sys.version_info.micro}')",
            ],
            timeout: 5
        ) else {
            return nil
        }
        let pieces = output.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ".")
        guard pieces.count >= 2,
              let major = Int(pieces[0]),
              let minor = Int(pieces[1]) else {
            return nil
        }
        let patch = pieces.count >= 3 ? Int(pieces[2]) ?? 0 : 0
        return PythonRuntimeVersion(major: major, minor: minor, patch: patch)
    }

    private func serverCommand(
        python: URL,
        runner: LocalModelRunner
    ) -> (executable: URL, arguments: [String]) {
        let script = python
            .deletingLastPathComponent()
            .appendingPathComponent(runner.serverExecutableName)
        if FileManager.default.isExecutableFile(atPath: script.path) {
            return (script, [])
        }
        return (python, ["-m", runner.serverModuleName])
    }

    private func runStreamingProcess(
        executableURL: URL,
        arguments: [String],
        timeout: TimeInterval,
        appendOutput: Bool = true
    ) throws -> Int32 {
        let pipe = Pipe()
        let process = Process()
        process.executableURL = executableURL
        process.arguments = arguments
        process.standardOutput = pipe
        process.standardError = pipe
        process.environment = environment()

        if appendOutput {
            pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
                let data = handle.availableData
                guard data.isEmpty == false,
                      let text = String(data: data, encoding: .utf8) else {
                    return
                }
                self?.appendLog(text)
            }
        }

        let semaphore = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in semaphore.signal() }
        try process.run()

        let deadline = DispatchTime.now() + timeout
        if semaphore.wait(timeout: deadline) == .timedOut {
            process.terminate()
            throw AgentToolError.invalid("\(executableURL.lastPathComponent) timed out after \(Int(timeout)) seconds.")
        }

        if appendOutput == false {
            _ = pipe.fileHandleForReading.readDataToEndOfFile()
        }
        pipe.fileHandleForReading.readabilityHandler = nil
        return process.terminationStatus
    }

    private func runCapturingProcess(
        executableURL: URL,
        arguments: [String],
        timeout: TimeInterval
    ) throws -> String {
        let pipe = Pipe()
        let process = Process()
        process.executableURL = executableURL
        process.arguments = arguments
        process.standardOutput = pipe
        process.standardError = pipe
        process.environment = environment()

        let semaphore = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in semaphore.signal() }
        try process.run()

        let deadline = DispatchTime.now() + timeout
        if semaphore.wait(timeout: deadline) == .timedOut {
            process.terminate()
            throw AgentToolError.invalid("\(executableURL.lastPathComponent) timed out after \(Int(timeout)) seconds.")
        }

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        guard process.terminationStatus == 0 else {
            throw AgentToolError.invalid("\(executableURL.lastPathComponent) exited with status \(process.terminationStatus).")
        }
        return String(data: data, encoding: .utf8) ?? ""
    }

    private func ping(configuration: LocalModelConfiguration) -> Bool {
        guard let url = configuration.modelsURL else { return false }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        do {
            let result = try LocalModelHTTPTransport.request(request, timeout: 0.55)
            return (200..<300).contains(result.statusCode)
        } catch {
            return false
        }
    }

    private func cachedChatProbe(
        configuration: LocalModelConfiguration,
        timeout: TimeInterval
    ) -> LocalModelChatProbe {
        let now = Date()
        lock.lock()
        if let lastChatProbe,
           lastChatProbe.serverURL == configuration.serverURL,
           lastChatProbe.modelID == configuration.modelID,
           now.timeIntervalSince(lastChatProbe.checkedAt) < 30 {
            lock.unlock()
            return lastChatProbe
        }
        lock.unlock()

        let probe = chatProbe(configuration: configuration, timeout: timeout)
        lock.lock()
        lastChatProbe = probe
        lock.unlock()
        return probe
    }

    private func chatProbe(
        configuration: LocalModelConfiguration,
        timeout: TimeInterval
    ) -> LocalModelChatProbe {
        guard let url = configuration.chatCompletionsURL else {
            return LocalModelChatProbe(
                serverURL: configuration.serverURL,
                modelID: configuration.modelID,
                checkedAt: Date(),
                ok: false,
                message: "Local model server URL is invalid."
            )
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        do {
            request.httpBody = try JSONSerialization.data(withJSONObject: [
                "model": configuration.modelID,
                "messages": [
                    [
                        "role": "user",
                        "content": "Respond with ok.",
                    ],
                ],
                "temperature": 0,
                "max_tokens": 1,
                "stream": false,
            ])
            let result = try LocalModelHTTPTransport.request(request, timeout: timeout)
            if (200..<300).contains(result.statusCode) {
                return LocalModelChatProbe(
                    serverURL: configuration.serverURL,
                    modelID: configuration.modelID,
                    checkedAt: Date(),
                    ok: true,
                    message: "Chat completions responded successfully."
                )
            }
            let body = String(data: result.data, encoding: .utf8) ?? ""
            return LocalModelChatProbe(
                serverURL: configuration.serverURL,
                modelID: configuration.modelID,
                checkedAt: Date(),
                ok: false,
                message: "HTTP \(result.statusCode): \(body.agentPreview(limit: 400))"
            )
        } catch {
            return LocalModelChatProbe(
                serverURL: configuration.serverURL,
                modelID: configuration.modelID,
                checkedAt: Date(),
                ok: false,
                message: error.localizedDescription
            )
        }
    }

    private func response(
        configuration: LocalModelConfiguration,
        state: LocalModelRuntimeStateDTO,
        processRunning: Bool,
        ready: Bool,
        summary: String,
        recovery: [String],
        notes: [String]
    ) -> LocalModelStatusResponse {
        LocalModelStatusResponse(
            contractVersion: ContractVersion.current,
            enabled: configuration.enabled,
            installed: pythonWithMLXModule(for: configuration.runner) != nil,
            state: state,
            runner: configuration.runner.dto,
            modelID: configuration.modelID,
            serverURL: configuration.serverURL,
            chatCompletionsURL: configuration.chatCompletionsURL?.absoluteString ?? "",
            processRunning: processRunning,
            ready: ready,
            summary: summary,
            recovery: recovery,
            notes: notes
        )
    }

    private func isProcessRunning() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return process?.isRunning == true
    }

    private func currentError() -> String? {
        lock.lock()
        defer { lock.unlock() }
        return lastError
    }

    private func currentNotes() -> [String] {
        lock.lock()
        let text = logTail.trimmingCharacters(in: .whitespacesAndNewlines)
        lock.unlock()

        var notes: [String] = []
        if text.isEmpty == false {
            notes.append("MLX log: \(text.agentPreview(limit: 1_200))")
        }
        let serverText = serverLogTail().trimmingCharacters(in: .whitespacesAndNewlines)
        if serverText.isEmpty == false {
            notes.append("Server log: \(serverText.agentPreview(limit: 1_200))")
        }
        return notes
    }

    private func installRecovery(for runner: LocalModelRunner) -> [String] {
        var recovery = [
            "Click Set Up Local Model in Settings so Aspi can download a private Python runtime and install the MLX runner.",
            "No Terminal commands are needed; Aspi stores the runtime under Application Support.",
            "If setup fails, check the internet connection and try Set Up Local Model again.",
        ]
        if runner == .mlxVLM {
            recovery.append("Gemma 4 uses MLX-VLM, so Aspi prepares a private Python 3.12 runtime when needed.")
        }
        return recovery
    }

    private func pythonCandidateNotes(for runner: LocalModelRunner) -> [String] {
        let descriptions = pythonCandidates(for: runner).map { url -> String in
            if let version = pythonVersion(url) {
                return "\(url.path) (\(version.description))"
            }
            return "\(url.path) (unknown version)"
        }
        guard descriptions.isEmpty == false else {
            return ["Aspi has not prepared a compatible private Python runtime yet."]
        }
        return ["Compatible Python requirement: \(runner.minimumPythonDescription). Checked \(descriptions.joined(separator: ", "))."]
    }

    private func appendLog(_ text: String) {
        let cleaned = sanitizedLogFragment(text)
        guard cleaned.isEmpty == false else { return }
        lock.lock()
        logTail += cleaned
        if logTail.count > 4_000 {
            logTail = String(logTail.suffix(4_000))
        }
        lock.unlock()
    }

    private func sanitizedLogFragment(_ text: String) -> String {
        let lines = text
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: .newlines)
        let kept = lines.filter { line in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if line.contains("NotOpenSSLWarning: urllib3 v2 only supports OpenSSL") {
                return false
            }
            if trimmed == "warnings.warn(" {
                return false
            }
            if trimmed.hasPrefix("Fetching ") && trimmed.contains("%|") {
                return false
            }
            return true
        }
        return kept.joined(separator: "\n")
    }

    private func openServerLog(configuration: LocalModelConfiguration) -> FileHandle? {
        let url = Self.serverLogURL(for: configuration.runner)
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let existingSize = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.uint64Value ?? 0
            if FileManager.default.fileExists(atPath: url.path) == false {
                FileManager.default.createFile(atPath: url.path, contents: nil)
            }
            let handle = try FileHandle(forWritingTo: url)
            if existingSize > 2_000_000 {
                try handle.truncate(atOffset: 0)
            }
            try handle.seekToEnd()
            if let data = "\n\n--- Aspi \(configuration.runner.displayName) server \(Date()) ---\n".data(using: .utf8) {
                try handle.write(contentsOf: data)
            }
            return handle
        } catch {
            appendLog("Could not open server log \(url.path): \(error.localizedDescription)\n")
            return nil
        }
    }

    private func serverLogTail() -> String {
        let urls = LocalModelRunner.allCases.map(Self.serverLogURL(for:))
        let tails = urls.compactMap { url -> String? in
            guard FileManager.default.fileExists(atPath: url.path) else { return nil }
            return tail(url: url, byteLimit: 1_200)
        }
        return sanitizedLogFragment(tails.joined(separator: "\n"))
    }

    private func tail(url: URL, byteLimit: UInt64) -> String? {
        do {
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            let size = try handle.seekToEnd()
            let offset = size > byteLimit ? size - byteLimit : 0
            try handle.seek(toOffset: offset)
            let data = try handle.readToEnd() ?? Data()
            return String(data: data, encoding: .utf8)
        } catch {
            return nil
        }
    }

    private func terminateAspiServerOnConfiguredPort(configuration: LocalModelConfiguration) -> Bool {
        let candidates = listeningProcessIDs(on: configuration.port)
        var terminated = false
        for pid in candidates {
            guard pid > 0,
                  let command = commandLine(for: pid),
                  isAspiLocalModelServer(commandLine: command, configuration: configuration) else {
                continue
            }
            if Darwin.kill(pid, SIGTERM) == 0 {
                terminated = true
            }
        }
        guard terminated else { return false }

        let deadline = Date().addingTimeInterval(4)
        while Date() < deadline {
            if ping(configuration: configuration) == false {
                return true
            }
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.1))
        }

        for pid in candidates {
            guard pid > 0,
                  let command = commandLine(for: pid),
                  isAspiLocalModelServer(commandLine: command, configuration: configuration) else {
                continue
            }
            _ = Darwin.kill(pid, SIGKILL)
        }
        return ping(configuration: configuration) == false
    }

    private func listeningProcessIDs(on port: Int) -> [pid_t] {
        guard let output = try? runCapturingProcess(
            executableURL: URL(fileURLWithPath: "/usr/sbin/lsof"),
            arguments: ["-nP", "-iTCP:\(port)", "-sTCP:LISTEN", "-Fp"],
            timeout: 3
        ) else {
            return []
        }
        return output
            .components(separatedBy: .newlines)
            .compactMap { line -> pid_t? in
                guard line.first == "p" else { return nil }
                return pid_t(Int32(line.dropFirst()) ?? 0)
            }
            .filter { $0 > 0 }
    }

    private func commandLine(for pid: pid_t) -> String? {
        try? runCapturingProcess(
            executableURL: URL(fileURLWithPath: "/bin/ps"),
            arguments: ["-p", "\(pid)", "-o", "command="],
            timeout: 3
        )
        .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func isAspiLocalModelServer(
        commandLine: String,
        configuration: LocalModelConfiguration
    ) -> Bool {
        let command = commandLine.lowercased()
        return command.contains("/aspi/mlxruntime/")
            && command.contains(configuration.runner.serverExecutableName.lowercased())
            && command.contains("--port \(configuration.port)")
    }

    private func recordTermination(_ process: Process) {
        lock.lock()
        if self.process === process {
            self.process = nil
            try? serverLogHandle?.close()
            serverLogHandle = nil
        }
        if process.terminationStatus != 0 {
            lastError = "MLX server exited with status \(process.terminationStatus)."
        }
        lock.unlock()
    }
}

private struct LocalModelChatProbe {
    let serverURL: String
    let modelID: String
    let checkedAt: Date
    let ok: Bool
    let message: String
}

private struct StandalonePythonAsset {
    let name: String
    let releaseTag: String
    let downloadURL: URL

    var displayVersion: String {
        name
            .replacingOccurrences(of: "cpython-", with: "")
            .components(separatedBy: "+")
            .first ?? "3.12"
    }
}

private struct GitHubReleaseDTO: Decodable {
    let tagName: String
    let assets: [GitHubAssetDTO]

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case assets
    }
}

private struct GitHubAssetDTO: Decodable {
    let name: String
    let browserDownloadURL: String

    enum CodingKeys: String, CodingKey {
        case name
        case browserDownloadURL = "browser_download_url"
    }
}

private extension String {
    var removingTarGzSuffix: String {
        if hasSuffix(".tar.gz") {
            return String(dropLast(".tar.gz".count))
        }
        return self
    }
}

struct LocalModelHTTPResult {
    let statusCode: Int
    let data: Data
}

enum LocalModelHTTPTransport {
    static func request(_ request: URLRequest, timeout: TimeInterval) throws -> LocalModelHTTPResult {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = timeout
        configuration.timeoutIntervalForResource = timeout
        let session = URLSession(configuration: configuration)
        let semaphore = DispatchSemaphore(value: 0)
        let box = LocalModelHTTPResultBox()

        let task = session.dataTask(with: request) { data, response, error in
            defer { semaphore.signal() }
            if let error {
                box.store(.failure(error))
                return
            }
            guard let http = response as? HTTPURLResponse else {
                box.store(.failure(AgentToolError.invalid("Local model server returned a non-HTTP response.")))
                return
            }
            box.store(.success(LocalModelHTTPResult(statusCode: http.statusCode, data: data ?? Data())))
        }
        task.resume()
        semaphore.wait()
        session.invalidateAndCancel()
        return try box.result().get()
    }
}

private final class LocalModelHTTPResultBox: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Result<LocalModelHTTPResult, Error>?

    func store(_ result: Result<LocalModelHTTPResult, Error>) {
        lock.lock()
        stored = result
        lock.unlock()
    }

    func result() -> Result<LocalModelHTTPResult, Error> {
        lock.lock()
        defer { lock.unlock() }
        return stored ?? .failure(AgentToolError.invalid("Local model server did not respond."))
    }
}

private final class LocalFileDownloadBox: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Result<Void, Error>?

    func store(_ result: Result<Void, Error>) {
        lock.lock()
        stored = result
        lock.unlock()
    }

    func result() -> Result<Void, Error> {
        lock.lock()
        defer { lock.unlock() }
        return stored ?? .failure(AgentToolError.invalid("Python download did not finish."))
    }
}
