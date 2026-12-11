@preconcurrency import AVFoundation
import Foundation
@preconcurrency import Speech

private enum AgentSpeechPermissionRequester {
    enum PermissionResult {
        case success
        case failure(String)
    }

    static func request(_ completion: @escaping @Sendable (PermissionResult) -> Void) {
        SFSpeechRecognizer.requestAuthorization { speechStatus in
            guard speechStatus == .authorized else {
                completion(.failure("Speech recognition permission was not granted."))
                return
            }

            AVCaptureDevice.requestAccess(for: .audio) { granted in
                guard granted else {
                    completion(.failure("Microphone permission was not granted."))
                    return
                }
                completion(.success)
            }
        }
    }
}

@MainActor
final class AgentSpeechTranscriber {
    typealias TranscriptHandler = @MainActor (String) -> Void
    typealias MessageHandler = @MainActor (String) -> Void

    private let onTranscript: TranscriptHandler
    private let onStatus: MessageHandler
    private let onError: MessageHandler

    private let audioEngine = AVAudioEngine()
    private let recognizer = SFSpeechRecognizer()
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var restartWorkItem: DispatchWorkItem?
    private var tapInstalled = false
    private var shouldListen = false

    init(
        onTranscript: @escaping TranscriptHandler,
        onStatus: @escaping MessageHandler,
        onError: @escaping MessageHandler
    ) {
        self.onTranscript = onTranscript
        self.onStatus = onStatus
        self.onError = onError
    }

    func start() {
        guard shouldListen == false else { return }
        shouldListen = true
        onStatus("Requesting microphone...")
        requestPermissions()
    }

    func stop() {
        shouldListen = false
        restartWorkItem?.cancel()
        restartWorkItem = nil
        stopRecognition(cancelTask: true)
        onStatus("Microphone off")
    }

    func resetForNextUtterance() {
        guard shouldListen else { return }
        restartRecognition(after: 0.12)
    }

    nonisolated private static func installInputTap(
        on inputNode: AVAudioInputNode,
        format: AVAudioFormat,
        request: SFSpeechAudioBufferRecognitionRequest
    ) {
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
        }
    }

    nonisolated private static func makeRecognitionTask(
        recognizer: SFSpeechRecognizer,
        request: SFSpeechAudioBufferRecognitionRequest,
        owner: AgentSpeechTranscriber
    ) -> SFSpeechRecognitionTask {
        recognizer.recognitionTask(with: request) { [weak owner] result, error in
            let transcript = result?.bestTranscription.formattedString
            let isFinal = result?.isFinal == true
            let hasError = error != nil
            Task { @MainActor in
                owner?.handleRecognition(transcript: transcript, isFinal: isFinal, hasError: hasError)
            }
        }
    }

    private func requestPermissions() {
        AgentSpeechPermissionRequester.request { [weak self] result in
            Task { @MainActor in
                guard let self else { return }
                switch result {
                case .success:
                    self.startRecognition()
                case .failure(let message):
                    self.shouldListen = false
                    self.onError(message)
                    NativeAgentMicrophoneState.shared.setEnabled(false)
                }
            }
        }
    }

    private func startRecognition() {
        guard shouldListen else { return }
        guard let recognizer else {
            fail("Speech recognition is unavailable on this Mac.")
            return
        }
        guard recognizer.isAvailable else {
            fail("Speech recognition is not ready yet.")
            return
        }
        guard recognizer.supportsOnDeviceRecognition else {
            fail("On-device speech recognition is unavailable for the current language.")
            return
        }

        stopRecognition(cancelTask: true)

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.requiresOnDeviceRecognition = true
        recognitionRequest = request

        let inputNode = audioEngine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            fail("No microphone input format was available.")
            return
        }

        Self.installInputTap(on: inputNode, format: format, request: request)
        tapInstalled = true

        audioEngine.prepare()
        do {
            try audioEngine.start()
        } catch {
            fail("Could not start microphone capture: \(error.localizedDescription)")
            return
        }

        onStatus("Listening...")
        recognitionTask = Self.makeRecognitionTask(recognizer: recognizer, request: request, owner: self)
    }

    private func handleRecognition(transcript: String?, isFinal: Bool, hasError: Bool) {
        if let transcript,
           transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false {
            onTranscript(transcript)
        }

        if hasError || isFinal {
            let wasListening = shouldListen
            stopRecognition(cancelTask: false)
            if wasListening {
                restartRecognition(after: 0.25)
            }
        }
    }

    private func restartRecognition(after delay: TimeInterval) {
        restartWorkItem?.cancel()
        stopRecognition(cancelTask: true)

        let workItem = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                guard let self, self.shouldListen else { return }
                self.startRecognition()
            }
        }
        restartWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: workItem)
    }

    private func stopRecognition(cancelTask: Bool) {
        if audioEngine.isRunning {
            audioEngine.stop()
        }
        if tapInstalled {
            audioEngine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        recognitionRequest?.endAudio()
        if cancelTask {
            recognitionTask?.cancel()
        }
        recognitionTask = nil
        recognitionRequest = nil
    }

    private func fail(_ message: String) {
        shouldListen = false
        stopRecognition(cancelTask: true)
        onError(message)
        NativeAgentMicrophoneState.shared.setEnabled(false)
    }
}
