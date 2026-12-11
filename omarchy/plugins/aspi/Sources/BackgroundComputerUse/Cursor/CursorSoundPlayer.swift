import AppKit
import Foundation

enum CursorSoundEffect: String, CaseIterable, Sendable {
    case move
    case drag
    case click
    case type
    case chat
}

@MainActor
final class CursorSoundPlayer {
    static let shared = CursorSoundPlayer()
    static let defaultVolume: Float = 0.2
    static let moveVolume: Float = 0.08

    private var sounds: [CursorSoundEffect: NSSound] = [:]

    private init() {}

    func play(_ effect: CursorSoundEffect) {
        guard let sound = sound(for: effect) else { return }
        sound.stop()
        sound.currentTime = 0
        sound.play()
    }

    private func sound(for effect: CursorSoundEffect) -> NSSound? {
        if let cached = sounds[effect] {
            return cached
        }

        guard let url = soundURL(for: effect),
              let sound = NSSound(contentsOf: url, byReference: false) else {
            return nil
        }
        sound.volume = volume(for: effect)
        sounds[effect] = sound
        return sound
    }

    private func volume(for effect: CursorSoundEffect) -> Float {
        switch effect {
        case .move:
            return Self.moveVolume
        case .drag, .click, .type, .chat:
            return Self.defaultVolume
        }
    }

    private func soundURL(for effect: CursorSoundEffect) -> URL? {
        let resourceName = effect.rawValue
        let bundles = [Bundle.main, Bundle.module]
        for bundle in bundles {
            if let url = bundle.url(
                forResource: resourceName,
                withExtension: "mp3",
                subdirectory: "Sounds"
            ) {
                return url
            }
            if let url = bundle.url(forResource: resourceName, withExtension: "mp3") {
                return url
            }
        }
        return nil
    }
}
