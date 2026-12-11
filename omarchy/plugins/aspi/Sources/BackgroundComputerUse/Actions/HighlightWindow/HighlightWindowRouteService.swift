import AppKit
import ApplicationServices
import Foundation

struct HighlightWindowRouteService {
    private let snapshotService = WindowGeometrySnapshotService()

    func highlightWindow(request: HighlightWindowRequest) throws -> HighlightWindowResponse {
        let cursor = CursorRuntime.resolve(requested: request.cursor)
        let frontmostBefore = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        let snapshot = try snapshotService.snapshot(windowID: request.window)
        let points = highlightPoints(in: snapshot.frameAppKit)
        let duration = 0.42

        for point in points {
            _ = CursorRuntime.move(
                to: CGPoint(x: point.pointAppKit.x, y: point.pointAppKit.y),
                attachedWindowNumber: snapshot.target.windowNumber,
                cursorID: cursor.id,
                duration: duration,
                pressed: false
            )
            CursorRuntime.waitUntilSettled(cursorID: cursor.id, timeout: duration + 0.35)
        }

        let foreground = bringWindowToFront(snapshot.target)
        let hold = min(max(request.holdSeconds ?? 1.2, 0.2), 6.0)
        CursorRuntime.release(cursorID: cursor.id, afterHold: hold)

        let frontmostAfter = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        return HighlightWindowResponse(
            contractVersion: ContractVersion.current,
            ok: true,
            cursor: cursor,
            window: HighlightWindowDTO(
                windowID: snapshot.target.windowID,
                title: snapshot.target.title,
                bundleID: snapshot.target.bundleID,
                pid: snapshot.target.app.processIdentifier,
                windowNumber: snapshot.target.windowNumber,
                frameAppKit: RectDTO(
                    x: snapshot.frameAppKit.minX,
                    y: snapshot.frameAppKit.minY,
                    width: snapshot.frameAppKit.width,
                    height: snapshot.frameAppKit.height
                )
            ),
            points: points,
            backgroundSafety: BackgroundSafetyDTO(
                frontmostBefore: FrontmostAppObservationDTO(bundleID: frontmostBefore),
                frontmostAfter: FrontmostAppObservationDTO(bundleID: frontmostAfter),
                backgroundSafeObserved: foreground.frontmostChanged == false
            ),
            notes: snapshot.notes + foreground.notes + foreground.warnings + [
                "Highlight moves the visible agent cursor overlay to the target titlebar, then activates and raises the target window.",
                "The route does not click, type, move, resize, or otherwise edit the target window."
            ]
        )
    }

    private func bringWindowToFront(_ target: ResolvedWindowTarget) -> ForegroundAttempt {
        let before = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        let foreground = WindowForegroundCoordinator.bringToFront(target)

        return ForegroundAttempt(
            frontmostChanged: before != foreground.frontmostAfter,
            notes: foreground.notes,
            warnings: foreground.warnings
        )
    }

    private func highlightPoints(in frame: CGRect) -> [HighlightWindowPointDTO] {
        let safeFrame = frame.standardized
        let titlebar = CursorTargetProjector.titlebarAnchor(for: safeFrame)

        return [
            point("titlebar", titlebar),
        ]
    }

    private func point(_ name: String, _ value: CGPoint) -> HighlightWindowPointDTO {
        HighlightWindowPointDTO(
            name: name,
            pointAppKit: PointDTO(x: value.x, y: value.y)
        )
    }
}

private struct ForegroundAttempt {
    let frontmostChanged: Bool
    let notes: [String]
    let warnings: [String]
}
