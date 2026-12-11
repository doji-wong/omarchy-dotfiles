import AppKit
import QuartzCore

private final class AgentFollowUpPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

private final class AgentFollowUpActionButton: NSButton {
    var prompt = ""
}

@MainActor
final class AgentFollowUpPanelController {
    static let shared = AgentFollowUpPanelController()

    private let panel = AgentFollowUpPanel(
        contentRect: NSRect(x: 0, y: 0, width: 360, height: 180),
        styleMask: [.borderless],
        backing: .buffered,
        defer: false
    )
    private let root = NSView()
    private let card = NSVisualEffectView()
    private let stack = NSStackView()
    private var closeWorkItem: DispatchWorkItem?

    private init() {
        configurePanel()
    }

    func present(actions: [AgentSuggestedActionDTO], completedSummary: String? = nil) {
        let actions = Array(actions.prefix(4))
        guard actions.isEmpty == false else { return }
        closeWorkItem?.cancel()
        render(actions: actions, completedSummary: completedSummary)
        positionNearMouse()
        panel.orderFrontRegardless()
        animateIn()

        let workItem = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                self?.dismiss()
            }
        }
        closeWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 18, execute: workItem)
    }

    func dismiss() {
        closeWorkItem?.cancel()
        closeWorkItem = nil
        guard panel.isVisible else { return }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.14
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.4, 0, 1, 1)
            panel.animator().alphaValue = 0
        } completionHandler: { [weak self] in
            Task { @MainActor in
                self?.panel.orderOut(nil)
                self?.panel.alphaValue = 1
            }
        }
    }

    private func configurePanel() {
        panel.contentView = root
        panel.isReleasedWhenClosed = false
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        root.wantsLayer = true
        root.layer?.backgroundColor = NSColor.clear.cgColor

        card.translatesAutoresizingMaskIntoConstraints = false
        card.material = .popover
        card.blendingMode = .withinWindow
        card.state = .active
        card.wantsLayer = true
        card.layer?.cornerRadius = 14
        card.layer?.cornerCurve = .continuous
        card.layer?.borderWidth = 1
        card.layer?.borderColor = NSColor.separatorColor.withAlphaComponent(0.7).cgColor
        card.layer?.shadowColor = NSColor.black.cgColor
        card.layer?.shadowOpacity = 0.18
        card.layer?.shadowRadius = 18
        card.layer?.shadowOffset = NSSize(width: 0, height: -4)
        root.addSubview(card)

        stack.orientation = .vertical
        stack.alignment = .width
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)

        NSLayoutConstraint.activate([
            card.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 10),
            card.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -10),
            card.topAnchor.constraint(equalTo: root.topAnchor, constant: 10),
            card.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -10),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 14),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -14),
        ])
    }

    private func render(actions: [AgentSuggestedActionDTO], completedSummary: String?) {
        stack.arrangedSubviews.forEach { view in
            stack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }

        let title = NSTextField(labelWithString: "Want a next move?")
        title.font = .systemFont(ofSize: 14, weight: .semibold)
        title.textColor = .labelColor
        title.lineBreakMode = .byTruncatingTail

        let subtitle = NSTextField(wrappingLabelWithString: subtitleText(completedSummary))
        subtitle.font = .systemFont(ofSize: 12, weight: .regular)
        subtitle.textColor = .secondaryLabelColor
        subtitle.maximumNumberOfLines = 2

        stack.addArrangedSubview(title)
        stack.addArrangedSubview(subtitle)

        for action in actions {
            let button = AgentFollowUpActionButton(title: action.title, target: self, action: #selector(actionPressed(_:)))
            button.prompt = action.prompt
            button.toolTip = action.prompt
            button.bezelStyle = .rounded
            button.controlSize = .regular
            button.font = .systemFont(ofSize: 13, weight: .medium)
            button.alignment = .left
            button.setContentHuggingPriority(.defaultLow, for: .horizontal)
            if let image = NSImage(systemSymbolName: action.symbolName, accessibilityDescription: action.title) {
                let configuration = NSImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
                button.image = image.withSymbolConfiguration(configuration) ?? image
                button.imagePosition = .imageLeading
            }
            stack.addArrangedSubview(button)
            button.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
    }

    private func subtitleText(_ completedSummary: String?) -> String {
        guard let completedSummary = completedSummary?.trimmingCharacters(in: .whitespacesAndNewlines),
              completedSummary.isEmpty == false else {
            return "Aspi checked the current screen and can continue from here."
        }
        let collapsed = completedSummary
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        guard collapsed.count > 92 else { return collapsed }
        let end = collapsed.index(collapsed.startIndex, offsetBy: 89)
        return String(collapsed[..<end]) + "..."
    }

    @objc private func actionPressed(_ sender: NSButton) {
        guard let button = sender as? AgentFollowUpActionButton,
              button.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false else {
            return
        }
        dismiss()
        NotificationCenter.default.post(
            name: .nativeAgentQuickActionRequested,
            object: self,
            userInfo: [NativeAgentQuickActionUserInfo.prompt: button.prompt]
        )
    }

    private func positionNearMouse() {
        root.layoutSubtreeIfNeeded()
        let contentHeight = max(132, min(260, stack.fittingSize.height + 48))
        let size = NSSize(width: 380, height: contentHeight)
        let mouse = NSEvent.mouseLocation
        let screen = DesktopGeometry.screenContaining(point: mouse) ?? NSScreen.main ?? NSScreen.screens.first
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let desired = CGPoint(x: mouse.x + 18, y: mouse.y - size.height - 12)
        let origin = CGPoint(
            x: min(max(desired.x, visible.minX + 12), visible.maxX - size.width - 12),
            y: min(max(desired.y, visible.minY + 12), visible.maxY - size.height - 12)
        )
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
    }

    private func animateIn() {
        panel.alphaValue = 0
        card.layer?.removeAnimation(forKey: "followUpIn")
        card.layer?.transform = CATransform3DMakeScale(0.96, 0.96, 1)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.16
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0, 0, 1)
            panel.animator().alphaValue = 1
        }

        let scale = CABasicAnimation(keyPath: "transform.scale")
        scale.fromValue = 0.96
        scale.toValue = 1
        scale.duration = 0.18
        scale.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0, 0, 1)
        card.layer?.transform = CATransform3DIdentity
        card.layer?.add(scale, forKey: "followUpIn")
    }
}
