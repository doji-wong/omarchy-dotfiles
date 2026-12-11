import Foundation

enum LocalModelAnswerStreamResult: Equatable {
    case completed(String)
    case failed(String)
}

final class LocalModelAnswerStream: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let configuration: LocalModelConfiguration
    private let prompt: String
    private let selectedWindow: String?
    private let onDelta: @Sendable (String) -> Void
    private let onComplete: @Sendable (LocalModelAnswerStreamResult) -> Void

    private var session: URLSession?
    private var task: URLSessionDataTask?
    private var buffer = ""
    private var rawBody = ""
    private var accumulated = ""
    private var statusCode = 0
    private let lock = NSLock()
    private var completed = false

    init(
        configuration: LocalModelConfiguration,
        prompt: String,
        selectedWindow: String? = nil,
        onDelta: @escaping @Sendable (String) -> Void,
        onComplete: @escaping @Sendable (LocalModelAnswerStreamResult) -> Void
    ) {
        self.configuration = configuration
        self.prompt = prompt
        self.selectedWindow = Self.nonEmpty(selectedWindow)
        self.onDelta = onDelta
        self.onComplete = onComplete
        super.init()
    }

    func start() {
        guard let url = configuration.chatCompletionsURL else {
            finish(.failed("Local Gemma server URL is invalid."))
            return
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "content-type")

        do {
            request.httpBody = try JSONSerialization.data(withJSONObject: [
                "model": configuration.modelID,
                "messages": answerMessages(),
                "temperature": 0.25,
                "max_tokens": 900,
                "stream": true,
            ])
        } catch {
            finish(.failed(error.localizedDescription))
            return
        }

        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 60
        configuration.timeoutIntervalForResource = 180
        let session = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
        self.session = session
        let task = session.dataTask(with: request)
        self.task = task
        task.resume()
    }

    private func answerMessages() -> [[String: Any]] {
        let desktopContext = makeDesktopContext()
        let userText = """
        User question:
        \(prompt)

        Fresh desktop context captured before answering:
        \(desktopContext.text)

        Screenshot context: \(desktopContext.imagePath == nil ? "No initial screenshot was available." : "A screenshot of the observed selected/frontmost window is attached.")
        Use the desktop context when the question refers to the user's screen, current window, open apps, visible UI, or what they are looking at. If the user asks a general knowledge question, answer normally.
        """
        let userContent: Any
        if let imagePath = desktopContext.imagePath {
            userContent = [
                [
                    "type": "text",
                    "text": userText,
                ],
                [
                    "type": "image_url",
                    "image_url": [
                        "url": imagePath,
                    ],
                ],
            ]
        } else {
            userContent = userText
        }

        return [
            [
                "role": "system",
                "content": """
                You are Aspi, a concise local desktop assistant. Answer conversational questions directly.
                You receive fresh local desktop context with visible apps/windows and, when available, a screenshot of the selected or frontmost window.
                Use short paragraphs and markdown when it improves readability. Do not claim live web access.
                If the user asks for a desktop action, say they can phrase it as a command instead of pretending it was done.
                """,
            ],
            [
                "role": "user",
                "content": userContent,
            ],
        ]
    }

    private func makeDesktopContext() -> (text: String, imagePath: String?) {
        let runtime = DesktopAgentToolRuntime(
            request: AgentRunRequest(
                prompt: prompt,
                selectedWindow: selectedWindow,
                mode: nil,
                cursor: nil,
                maxSteps: nil
            )
        )
        let context = runtime.initialDesktopContext(maxNodes: 650)
        let text = (try? compactJSON(context).agentPreview(limit: 6_000)) ?? "{}"
        let imagePath = context.observedWindow?.screenshot.imagePath?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedImagePath = Self.nonEmpty(imagePath)
        return (text, trimmedImagePath)
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              value.isEmpty == false else {
            return nil
        }
        return value
    }

    func cancel() {
        task?.cancel()
        session?.invalidateAndCancel()
        finish(.failed("Answer was cancelled."))
    }

    func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive response: URLResponse,
        completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
    ) {
        statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard let fragment = String(data: data, encoding: .utf8), fragment.isEmpty == false else {
            return
        }

        rawBody += fragment
        buffer += fragment.replacingOccurrences(of: "\r\n", with: "\n")
        processBufferedEvents()
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error = error as NSError?, error.code != NSURLErrorCancelled {
            finish(.failed(error.localizedDescription))
            return
        }

        processBufferedEvents(flush: true)
        if completed == false {
            if (200..<300).contains(statusCode) == false {
                let body = rawBody.trimmingCharacters(in: .whitespacesAndNewlines)
                finish(.failed("Local Gemma returned HTTP \(statusCode): \(body.agentPreview(limit: 500))"))
            } else {
                finish(.completed(accumulated.trimmingCharacters(in: .whitespacesAndNewlines)))
            }
        }
    }

    private func processBufferedEvents(flush: Bool = false) {
        while let range = buffer.range(of: "\n\n") {
            let event = String(buffer[..<range.lowerBound])
            buffer.removeSubrange(buffer.startIndex..<range.upperBound)
            handle(event: event)
        }

        if flush, buffer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false {
            handle(event: buffer)
            buffer = ""
        }
    }

    private func handle(event: String) {
        let dataLines = event
            .split(separator: "\n", omittingEmptySubsequences: false)
            .compactMap { line -> String? in
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                guard trimmed.hasPrefix("data:") else { return nil }
                return String(trimmed.dropFirst("data:".count)).trimmingCharacters(in: .whitespaces)
            }

        guard dataLines.isEmpty == false else { return }
        let payload = dataLines.joined(separator: "\n")
        if payload == "[DONE]" {
            finish(.completed(accumulated.trimmingCharacters(in: .whitespacesAndNewlines)))
            return
        }

        guard let data = payload.data(using: .utf8) else { return }
        if let error = try? JSONDecoder().decode(LocalModelStreamError.self, from: data) {
            finish(.failed(error.error))
            return
        }
        guard let chunk = try? JSONDecoder().decode(LocalModelStreamChunk.self, from: data) else {
            return
        }

        for choice in chunk.choices {
            let text = choice.delta?.content ?? choice.message?.content ?? ""
            guard text.isEmpty == false else { continue }
            accumulated += text
            onDelta(accumulated)
        }
    }

    private func finish(_ result: LocalModelAnswerStreamResult) {
        lock.lock()
        guard completed == false else {
            lock.unlock()
            return
        }
        completed = true
        lock.unlock()

        session?.finishTasksAndInvalidate()
        onComplete(result)
    }
}

private struct LocalModelStreamChunk: Decodable {
    let choices: [Choice]

    struct Choice: Decodable {
        let delta: Message?
        let message: Message?
        let finishReason: String?

        enum CodingKeys: String, CodingKey {
            case delta
            case message
            case finishReason = "finish_reason"
        }
    }

    struct Message: Decodable {
        let content: String?
    }
}

private struct LocalModelStreamError: Decodable {
    let error: String
}
