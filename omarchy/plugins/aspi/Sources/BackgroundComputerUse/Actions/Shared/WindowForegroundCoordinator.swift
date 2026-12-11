import AppKit
import ApplicationServices
import Foundation

struct WindowForegroundAttempt {
    let frontmostChanged: Bool
    let frontmostAfter: String?
    let notes: [String]
    let warnings: [String]
}

enum WindowForegroundCoordinator {
    static func bringToFront(_ target: ResolvedWindowTarget) -> WindowForegroundAttempt {
        let before = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        let outcome = performOnMain {
            activateAndRaise(target)
        }
        sleepRunLoop(0.08)
        let after = NSWorkspace.shared.frontmostApplication?.bundleIdentifier

        var warnings = outcome.warnings
        if after != target.bundleID {
            warnings.append("Target app was not frontmost after activation; frontmost is \(after ?? "unknown").")
        }

        return WindowForegroundAttempt(
            frontmostChanged: before != after,
            frontmostAfter: after,
            notes: outcome.notes,
            warnings: warnings
        )
    }

    private static func performOnMain<T>(_ work: @escaping () -> T) -> T {
        if Thread.isMainThread {
            return work()
        }
        return DispatchQueue.main.sync(execute: work)
    }

    private static func activateAndRaise(_ target: ResolvedWindowTarget) -> (notes: [String], warnings: [String]) {
        var notes: [String] = []
        var warnings: [String] = []

        let activateSucceeded = target.app.activate(options: [.activateAllWindows])
        notes.append("NSRunningApplication.activate returned \(activateSucceeded) for \(target.bundleID).")
        if activateSucceeded == false {
            warnings.append("macOS did not confirm app activation.")
        }

        let focusStatus = AXHelpers.setAttributeValue(
            target.appElement,
            attribute: kAXFocusedWindowAttribute as CFString,
            value: target.window.element
        )
        notes.append("AX focused-window set returned \(AXActionRuntimeSupport.rawStatusString(for: focusStatus)).")

        let mainStatus = AXHelpers.setAttributeValue(
            target.appElement,
            attribute: kAXMainWindowAttribute as CFString,
            value: target.window.element
        )
        notes.append("AX main-window set returned \(AXActionRuntimeSupport.rawStatusString(for: mainStatus)).")

        let raiseStatus = AXHelpers.performAction(target.window.element, action: kAXRaiseAction as CFString)
        notes.append("AXRaise returned \(AXActionRuntimeSupport.rawStatusString(for: raiseStatus)).")

        return (notes, warnings)
    }
}
