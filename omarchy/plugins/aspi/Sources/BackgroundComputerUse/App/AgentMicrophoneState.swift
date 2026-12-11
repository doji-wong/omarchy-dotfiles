import Foundation

extension Notification.Name {
    static let nativeAgentMicrophoneStateChanged = Notification.Name("Aspi.NativeAgentMicrophoneStateChanged")
}

@MainActor
final class NativeAgentMicrophoneState {
    static let shared = NativeAgentMicrophoneState()

    private(set) var isEnabled = false

    private init() {}

    func setEnabled(_ enabled: Bool) {
        guard isEnabled != enabled else { return }
        isEnabled = enabled
        NotificationCenter.default.post(name: .nativeAgentMicrophoneStateChanged, object: self)
    }

    func toggle() {
        setEnabled(!isEnabled)
    }
}
