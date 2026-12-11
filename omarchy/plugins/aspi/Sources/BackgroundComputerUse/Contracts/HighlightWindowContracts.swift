import Foundation

struct HighlightWindowPointDTO: Encodable {
    let name: String
    let pointAppKit: PointDTO
}

struct HighlightWindowDTO: Encodable {
    let windowID: String
    let title: String
    let bundleID: String
    let pid: Int32
    let windowNumber: Int
    let frameAppKit: RectDTO
}

struct HighlightWindowResponse: Encodable {
    let contractVersion: String
    let ok: Bool
    let cursor: CursorResponseDTO
    let window: HighlightWindowDTO
    let points: [HighlightWindowPointDTO]
    let backgroundSafety: BackgroundSafetyDTO
    let notes: [String]
}
