import AppKit
import CoreImage
import Foundation

private final class PaddedTextFieldCell: NSTextFieldCell {
    var contentInsets = NSEdgeInsets(top: 7, left: 14, bottom: 7, right: 14)

    override func drawingRect(forBounds rect: NSRect) -> NSRect {
        textRect(forBounds: rect)
    }

    override func edit(
        withFrame rect: NSRect,
        in controlView: NSView,
        editor textObj: NSText,
        delegate: Any?,
        event: NSEvent?
    ) {
        super.edit(withFrame: textRect(forBounds: rect), in: controlView, editor: textObj, delegate: delegate, event: event)
    }

    override func select(
        withFrame rect: NSRect,
        in controlView: NSView,
        editor textObj: NSText,
        delegate: Any?,
        start selStart: Int,
        length selLength: Int
    ) {
        super.select(
            withFrame: textRect(forBounds: rect),
            in: controlView,
            editor: textObj,
            delegate: delegate,
            start: selStart,
            length: selLength
        )
    }

    private func textRect(forBounds rect: NSRect) -> NSRect {
        let availableHeight = max(0, rect.height - contentInsets.top - contentInsets.bottom)
        let fontHeight = ceil((font ?? NSFont.systemFont(ofSize: NSFont.systemFontSize)).boundingRectForFont.height)
        let textHeight = min(availableHeight, max(18, fontHeight + 4))
        let verticalSlack = max(0, availableHeight - textHeight)
        return NSRect(
            x: rect.minX + contentInsets.left,
            y: rect.minY + contentInsets.top + floor(verticalSlack / 2),
            width: max(0, rect.width - contentInsets.left - contentInsets.right),
            height: textHeight
        )
    }
}

private final class PaddedTextField: NSTextField {
    init(horizontalPadding: CGFloat = 16, verticalPadding: CGFloat = 8) {
        super.init(frame: .zero)
        let paddedCell = PaddedTextFieldCell(textCell: "")
        paddedCell.contentInsets = NSEdgeInsets(
            top: verticalPadding,
            left: horizontalPadding,
            bottom: verticalPadding,
            right: horizontalPadding
        )
        paddedCell.isEditable = true
        paddedCell.isSelectable = true
        paddedCell.isEnabled = true
        paddedCell.usesSingleLineMode = true
        paddedCell.isScrollable = true
        cell = paddedCell
        isEditable = true
        isSelectable = true
        isEnabled = true
        refusesFirstResponder = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

private enum NativeDesign {
    enum ButtonKind {
        case primary
        case secondary
    }

    static let accent = NSColor.controlAccentColor
    static let background = NSColor.windowBackgroundColor
    static let surface = NSColor.controlBackgroundColor
    static let surfaceRaised = NSColor.textBackgroundColor
    static let inputSurface = NSColor.textBackgroundColor
    static let selectedSurface = NSColor.selectedContentBackgroundColor
    static let border = NSColor.separatorColor
    static let borderVisible = NSColor.gridColor
    static let textSecondary = NSColor.secondaryLabelColor
    static let textPrimary = NSColor.labelColor
    static let textDisplay = NSColor.labelColor
    static let textTertiary = NSColor.tertiaryLabelColor

    @MainActor
    static func makeRootView() -> NSView {
        let root = NSVisualEffectView()
        root.material = .contentBackground
        root.blendingMode = .withinWindow
        root.state = .active
        return root
    }

    @MainActor
    static func applyRoot(to view: NSView) {
        view.wantsLayer = true
        view.layer?.backgroundColor = background.cgColor
    }

    @MainActor
    static func applyTitle(_ label: NSTextField, size: CGFloat = 20) {
        label.font = bodyFont(size: size, weight: .semibold)
        label.textColor = textDisplay
        label.lineBreakMode = .byTruncatingTail
        label.alignment = .left
    }

    @MainActor
    static func applyLabel(_ label: NSTextField, emphasized: Bool = false) {
        label.font = bodyFont(size: 12, weight: emphasized ? .semibold : .regular)
        label.textColor = emphasized ? textPrimary : textSecondary
        label.lineBreakMode = .byTruncatingMiddle
        label.alignment = .left
    }

    @MainActor
    static func applyBody(_ label: NSTextField) {
        label.font = bodyFont(size: 13, weight: .regular)
        label.textColor = textSecondary
        label.lineBreakMode = .byWordWrapping
        label.alignment = .left
    }

    @MainActor
    static func styleButton(_ button: NSButton, kind: ButtonKind = .secondary) {
        button.controlSize = .regular
        button.font = bodyFont(size: NSFont.systemFontSize, weight: kind == .primary ? .semibold : .regular)
        button.setContentHuggingPriority(.required, for: .horizontal)
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 30).isActive = true
        let titleWidth = ceil((button.title as NSString).size(withAttributes: [.font: button.font as Any]).width)
        let minimumWidth = max(kind == .primary ? 86 : 78, titleWidth + 28)
        button.widthAnchor.constraint(greaterThanOrEqualToConstant: minimumWidth).isActive = true
        button.isBordered = true
        button.bezelStyle = .rounded
        button.wantsLayer = false
        applyButtonAppearance(button, kind: kind, enabled: button.isEnabled)
    }

    @MainActor
    static func setButtonEnabledAppearance(_ button: NSButton, enabled: Bool, kind: ButtonKind = .secondary) {
        button.isEnabled = enabled
        button.alphaValue = 1
        applyButtonAppearance(button, kind: kind, enabled: enabled)
    }

    @MainActor
    private static func applyButtonAppearance(_ button: NSButton, kind: ButtonKind, enabled: Bool) {
        button.font = bodyFont(size: NSFont.systemFontSize, weight: kind == .primary && enabled ? .semibold : .regular)
        button.contentTintColor = nil
        button.attributedTitle = NSAttributedString(string: button.title)
        button.attributedAlternateTitle = NSAttributedString(string: button.title)
    }

    @MainActor
    static func styleInput(_ field: NSTextField) {
        let textColor = inputTextColor(for: field)
        field.isBezeled = true
        field.isBordered = true
        field.bezelStyle = .roundedBezel
        field.drawsBackground = true
        field.backgroundColor = inputSurface
        field.focusRingType = .default
        field.font = bodyFont(size: 14)
        field.cell?.font = field.font
        field.textColor = textColor
        if let cell = field.cell as? NSTextFieldCell {
            cell.backgroundColor = inputSurface
            cell.textColor = textColor
        }
        field.wantsLayer = false
        field.heightAnchor.constraint(greaterThanOrEqualToConstant: 30).isActive = true
    }

    @MainActor
    static func stylePopUpButton(_ button: NSPopUpButton) {
        button.controlSize = .regular
        button.font = bodyFont(size: 14)
        button.bezelStyle = .rounded
        button.isBordered = true
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 30).isActive = true
        button.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    }

    @MainActor
    static func styleCommandInput(_ field: NSTextField) {
        styleInput(field)
        let textColor = commandInputTextColor
        let backgroundColor = commandInputBackgroundColor
        field.isBezeled = false
        field.isBordered = false
        field.drawsBackground = true
        field.backgroundColor = backgroundColor
        field.focusRingType = .none
        field.font = bodyFont(size: 20, weight: .medium)
        field.cell?.font = field.font
        field.textColor = textColor
        if let cell = field.cell as? NSTextFieldCell {
            cell.backgroundColor = backgroundColor
            cell.textColor = textColor
        }
        field.placeholderAttributedString = NSAttributedString(
            string: field.placeholderString ?? "",
            attributes: [
                .font: field.font as Any,
                .foregroundColor: textColor.withAlphaComponent(0.52),
            ]
        )
        field.wantsLayer = true
        field.layer?.backgroundColor = backgroundColor.cgColor
        field.layer?.borderColor = borderVisible.cgColor
        field.layer?.borderWidth = 1
        field.layer?.cornerRadius = 6
        field.heightAnchor.constraint(greaterThanOrEqualToConstant: 76).isActive = true
    }

    @MainActor
    static func setCommandInputFocused(_ field: NSTextField, focused: Bool) {
        field.focusRingType = .none
        field.layer?.borderColor = (focused ? accent : borderVisible).cgColor
        field.layer?.borderWidth = focused ? 1.5 : 1
        field.needsDisplay = true
    }

    @MainActor
    static func applyFieldEditorColors(to field: NSTextField) {
        let editor = (field.currentEditor() as? NSTextView) ?? (field.window?.fieldEditor(false, for: field) as? NSTextView)
        guard let editor else { return }
        let font = field.font ?? bodyFont(size: 20, weight: .medium)
        let textColor = commandInputTextColor
        editor.drawsBackground = false
        editor.backgroundColor = .clear
        editor.font = font
        editor.textColor = textColor
        editor.insertionPointColor = accent
        editor.usesAdaptiveColorMappingForDarkAppearance = false
        editor.typingAttributes = [
            .font: font,
            .foregroundColor: textColor,
        ]
        editor.selectedTextAttributes = [
            .backgroundColor: NSColor.selectedTextBackgroundColor,
            .foregroundColor: NSColor.selectedTextColor,
        ]
        if let textStorage = editor.textStorage, textStorage.length > 0 {
            textStorage.addAttributes(
                [
                    .font: font,
                    .foregroundColor: textColor,
                ],
                range: NSRange(location: 0, length: textStorage.length)
            )
        }
        editor.needsDisplay = true
    }

    @MainActor
    private static func inputTextColor(for view: NSView?) -> NSColor {
        let appearance = view?.effectiveAppearance ?? NSApp.effectiveAppearance
        return appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? .white : .black
    }

    private static var commandInputTextColor: NSColor {
        .white
    }

    private static var commandInputBackgroundColor: NSColor {
        NSColor(calibratedWhite: 0.08, alpha: 1)
    }

    @MainActor
    static func styleIconButton(_ button: NSButton) {
        button.isBordered = true
        button.bezelStyle = .rounded
        button.imagePosition = .imageOnly
        button.controlSize = .regular
        button.setContentHuggingPriority(.required, for: .horizontal)
        button.wantsLayer = false
        button.widthAnchor.constraint(equalToConstant: 44).isActive = true
        button.heightAnchor.constraint(equalToConstant: 44).isActive = true
    }

    @MainActor
    static func styleScrollView(_ scrollView: NSScrollView, cornerRadius: CGFloat = 12) {
        scrollView.borderType = .noBorder
        scrollView.drawsBackground = true
        scrollView.backgroundColor = surface
        scrollView.wantsLayer = false
    }

    @MainActor
    static func styleTable(_ table: NSTableView) {
        table.backgroundColor = surface
        table.gridColor = border
        table.usesAlternatingRowBackgroundColors = false
        table.selectionHighlightStyle = .regular
        table.intercellSpacing = NSSize(width: 0, height: 0)
    }

    @MainActor
    static func styleTextView(_ textView: NSTextView) {
        textView.drawsBackground = true
        textView.backgroundColor = surface
        textView.font = bodyFont(size: 13)
        textView.textColor = textPrimary
        textView.insertionPointColor = accent
        textView.textContainerInset = NSSize(width: 14, height: 14)
        textView.isRichText = false
    }

    static func bodyFont(size: CGFloat, weight: NSFont.Weight = .regular) -> NSFont {
        .systemFont(ofSize: size, weight: weight)
    }

    static func monoFont(size: CGFloat, weight: NSFont.Weight = .regular) -> NSFont {
        .monospacedSystemFont(ofSize: size, weight: weight)
    }

    @MainActor
    static func rowText(title: String, subtitle: String) -> NSAttributedString {
        let text = NSMutableAttributedString(
            string: title,
            attributes: [
                .font: bodyFont(size: 13, weight: .semibold),
                .foregroundColor: textPrimary,
            ]
        )
        text.append(
            NSAttributedString(
                string: "\n\(subtitle)",
                attributes: [
                    .font: bodyFont(size: 12),
                    .foregroundColor: textSecondary,
                ]
            )
        )
        return text
    }

    @MainActor
    static func applyCard(to view: NSView, radius: CGFloat = 8) {
        view.wantsLayer = true
        view.layer?.backgroundColor = surface.cgColor
        view.layer?.borderWidth = 1
        view.layer?.borderColor = border.cgColor
        view.layer?.cornerRadius = radius
        view.layer?.shadowOpacity = 0
    }
}

private final class NativeTableRowView: NSTableRowView {
    override var isEmphasized: Bool {
        get { true }
        set {}
    }

    override func drawBackground(in dirtyRect: NSRect) {
        super.drawBackground(in: dirtyRect)
    }

    override func drawSelection(in dirtyRect: NSRect) {
        NativeDesign.selectedSurface.setFill()
        dirtyRect.fill()
    }

    override func drawSeparator(in dirtyRect: NSRect) {
        NativeDesign.border.setFill()
        NSRect(x: 0, y: bounds.height - 1, width: bounds.width, height: 1).fill()
    }
}

extension Notification.Name {
    static let nativeControlSelectionChanged = Notification.Name("ASPI.NativeControlSelectionChanged")
    static let nativeControlRefreshRequested = Notification.Name("ASPI.NativeControlRefreshRequested")
    static let nativeControlDestinationRequested = Notification.Name("ASPI.NativeControlDestinationRequested")
    static let nativeAgentSettingsChanged = Notification.Name("ASPI.NativeAgentSettingsChanged")
    static let nativeAgentQuickActionRequested = Notification.Name("ASPI.NativeAgentQuickActionRequested")
}

enum NativeControlRefreshUserInfo {
    static let preferredBundleID = "preferredBundleID"
    static let selectFrontmost = "selectFrontmost"
}

enum NativeControlDestinationUserInfo {
    static let destination = "destination"
}

enum NativeAgentQuickActionUserInfo {
    static let prompt = "prompt"
}

@MainActor
final class NativeControlSelection {
    static let shared = NativeControlSelection()

    var selectedWindowID: String?
    var selectedWindowDescription = "No selected window"

    func update(window: WindowDTO?) {
        if let window {
            selectedWindowID = window.windowID
            selectedWindowDescription = "\(window.title.isEmpty ? "(Untitled window)" : window.title) - \(window.bundleID)"
        } else {
            selectedWindowID = nil
            selectedWindowDescription = "No selected window"
        }
        NotificationCenter.default.post(name: .nativeControlSelectionChanged, object: self)
    }
}

final class NativeControlWindowController: NSWindowController {
    private let bootState: RuntimeBootState
    private let toolbarDelegate = NativeControlToolbarDelegate()

    init(bootState: RuntimeBootState) {
        self.bootState = bootState

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1080, height: 720),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = AppBranding.name
        window.contentViewController = NativeShellViewController(bootState: bootState)
        window.minSize = NSSize(width: 860, height: 640)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.toolbarStyle = .unified
        window.isReleasedWhenClosed = false
        let toolbar = NSToolbar(identifier: "AspiControlToolbar")
        toolbar.allowsUserCustomization = false
        toolbar.autosavesConfiguration = false
        toolbar.displayMode = .iconOnly
        toolbar.delegate = toolbarDelegate
        window.toolbar = toolbar
        window.center()

        super.init(window: window)
        shouldCascadeWindows = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func present() {
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSRunningApplication.current.activate(options: [.activateAllWindows])
    }
}

private final class NativeControlToolbarDelegate: NSObject, NSToolbarDelegate {
    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.toggleSidebar, .flexibleSpace]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.toggleSidebar, .flexibleSpace]
    }

    func toolbar(
        _ toolbar: NSToolbar,
        itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier,
        willBeInsertedIntoToolbar flag: Bool
    ) -> NSToolbarItem? {
        guard itemIdentifier == .toggleSidebar else {
            return nil
        }

        let item = NSToolbarItem(itemIdentifier: itemIdentifier)
        item.label = "Toggle Sidebar"
        item.paletteLabel = "Toggle Sidebar"
        item.toolTip = "Show or hide the sidebar"
        item.image = NSImage(systemSymbolName: "sidebar.left", accessibilityDescription: "Toggle Sidebar")
        item.target = nil
        item.action = #selector(NSSplitViewController.toggleSidebar(_:))
        return item
    }
}

private enum NativeShellDestination: String, CaseIterable {
    case agent
    case localAPI
    case permissions
    case agentModes
    case voiceOutput

    var title: String {
        switch self {
        case .agent: "Agent"
        case .localAPI: "Local API"
        case .permissions: "Permissions"
        case .agentModes: "Agent Modes"
        case .voiceOutput: "Voice Output"
        }
    }

    var subtitle: String {
        switch self {
        case .agent: "Run desktop tasks"
        case .localAPI: "Mac and phone access"
        case .permissions: "System access checks"
        case .agentModes: "Local model runtime"
        case .voiceOutput: "Read answers aloud"
        }
    }

    var systemImageName: String {
        switch self {
        case .agent: "terminal"
        case .localAPI: "network"
        case .permissions: "checkmark.shield"
        case .agentModes: "cpu"
        case .voiceOutput: "speaker.wave.2"
        }
    }

}

private enum NativeSettingsSection {
    case localAPI
    case permissions
    case agentModes
    case voiceOutput

    var title: String {
        switch self {
        case .localAPI: "Local API"
        case .permissions: "Permissions"
        case .agentModes: "Agent Modes"
        case .voiceOutput: "Voice Output"
        }
    }
}

private final class NativeSidebarViewController: NSViewController, NSTableViewDataSource, NSTableViewDelegate {
    private let tableView = NSTableView()
    private let destinations = NativeShellDestination.allCases
    var onSelection: ((NativeShellDestination) -> Void)?

    override func loadView() {
        let root = NSVisualEffectView()
        root.material = .sidebar
        root.blendingMode = .withinWindow
        root.state = .active
        view = root

        let scrollView = NSScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = false
        scrollView.borderType = .noBorder
        root.addSubview(scrollView)

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("Destination"))
        tableView.addTableColumn(column)
        tableView.headerView = nil
        tableView.rowHeight = 36
        tableView.intercellSpacing = NSSize(width: 0, height: 4)
        tableView.style = .sourceList
        tableView.backgroundColor = .clear
        tableView.dataSource = self
        tableView.delegate = self
        scrollView.documentView = tableView

        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 10),
            scrollView.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -10),
            scrollView.topAnchor.constraint(equalTo: root.topAnchor, constant: 24),
            scrollView.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -12),
        ])
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        if tableView.selectedRow < 0 {
            tableView.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        }
    }

    func select(_ destination: NativeShellDestination) {
        guard let index = destinations.firstIndex(of: destination) else { return }
        tableView.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false)
        updateVisibleRows()
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        destinations.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let destination = destinations[row]
        let identifier = NSUserInterfaceItemIdentifier("NativeSidebarCell")
        let cell = tableView.makeView(withIdentifier: identifier, owner: self) as? NSTableCellView
            ?? makeSidebarCell(identifier: identifier)

        cell.textField?.stringValue = destination.title
        cell.textField?.toolTip = destination.subtitle
        cell.imageView?.image = NSImage(systemSymbolName: destination.systemImageName, accessibilityDescription: destination.title)
        update(cell: cell, selected: tableView.selectedRow == row)
        return cell
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        NativeSidebarRowView()
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        let row = tableView.selectedRow
        guard destinations.indices.contains(row) else { return }
        updateVisibleRows()
        onSelection?(destinations[row])
    }

    private func updateVisibleRows() {
        for row in 0..<destinations.count {
            guard let cell = tableView.view(atColumn: 0, row: row, makeIfNecessary: false) as? NSTableCellView else {
                continue
            }
            update(cell: cell, selected: tableView.selectedRow == row)
        }
    }

    private func update(cell: NSTableCellView, selected: Bool) {
        cell.textField?.textColor = selected ? .alternateSelectedControlTextColor : NativeDesign.textPrimary
        cell.imageView?.contentTintColor = selected ? .alternateSelectedControlTextColor : NativeDesign.textSecondary
    }

    private func makeSidebarCell(identifier: NSUserInterfaceItemIdentifier) -> NSTableCellView {
        let cell = NSTableCellView()
        cell.identifier = identifier

        let icon = NSImageView()
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)
        icon.contentTintColor = .secondaryLabelColor
        cell.imageView = icon
        cell.addSubview(icon)

        let label = NSTextField(labelWithString: "")
        label.translatesAutoresizingMaskIntoConstraints = false
        label.font = NativeDesign.bodyFont(size: 13, weight: .semibold)
        label.lineBreakMode = .byTruncatingTail
        cell.textField = label
        cell.addSubview(label)

        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 8),
            icon.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 18),
            icon.heightAnchor.constraint(equalToConstant: 18),
            label.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 8),
            label.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -8),
            label.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
        ])
        return cell
    }
}

private final class NativeSidebarRowView: NSTableRowView {
    override var isEmphasized: Bool {
        get { true }
        set {}
    }

    override func drawSelection(in dirtyRect: NSRect) {
        guard selectionHighlightStyle != .none else { return }
        let bounds = bounds.insetBy(dx: 2, dy: 2)
        NSColor.selectedContentBackgroundColor.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 6, yRadius: 6).fill()
    }
}

private final class NativeStatusBadgeView: NSView {
    private let label = NSTextField(labelWithString: "")
    private var color: NSColor

    init(text: String, color: NSColor) {
        self.color = color
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 11
        layer?.borderWidth = 1

        label.translatesAutoresizingMaskIntoConstraints = false
        label.font = NativeDesign.bodyFont(size: 12, weight: .semibold)
        label.lineBreakMode = .byTruncatingTail
        addSubview(label)

        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            heightAnchor.constraint(equalToConstant: 24),
            widthAnchor.constraint(greaterThanOrEqualToConstant: 88),
        ])
        update(text: text, color: color)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(text: String, color: NSColor) {
        self.color = color
        label.stringValue = text
        label.textColor = color
        layer?.backgroundColor = color.withAlphaComponent(0.12).cgColor
        layer?.borderColor = color.withAlphaComponent(0.26).cgColor
    }
}

private final class NativeContentHostViewController: NSViewController {
    private var currentViewController: NSViewController?

    override func loadView() {
        let root = NSView()
        NativeDesign.applyRoot(to: root)
        view = root
    }

    func show(_ viewController: NSViewController) {
        guard viewController !== currentViewController else { return }

        currentViewController?.view.removeFromSuperview()
        currentViewController?.removeFromParent()

        addChild(viewController)
        viewController.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(viewController.view)
        NSLayoutConstraint.activate([
            viewController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            viewController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            viewController.view.topAnchor.constraint(equalTo: view.topAnchor, constant: 24),
            viewController.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        currentViewController = viewController
    }
}

private final class NativeShellViewController: NSSplitViewController {
    private let bootState: RuntimeBootState
    private let sidebarViewController = NativeSidebarViewController()
    private let contentHostViewController = NativeContentHostViewController()
    private lazy var agentViewController = NativeAgentViewController(baseURL: bootState.baseURL)
    private lazy var localAPIViewController = NativeStatusViewController(bootState: bootState, section: .localAPI)
    private lazy var permissionsViewController = NativeStatusViewController(bootState: bootState, section: .permissions)
    private lazy var agentModesViewController = NativeStatusViewController(bootState: bootState, section: .agentModes)
    private lazy var voiceOutputViewController = NativeStatusViewController(bootState: bootState, section: .voiceOutput)

    init(bootState: RuntimeBootState) {
        self.bootState = bootState
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        sidebarViewController.onSelection = { [weak self] destination in
            self?.select(destination)
        }
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(destinationRequested(_:)),
            name: .nativeControlDestinationRequested,
            object: nil
        )

        let sidebarItem = NSSplitViewItem(sidebarWithViewController: sidebarViewController)
        sidebarItem.minimumThickness = 180
        sidebarItem.maximumThickness = 240
        sidebarItem.preferredThicknessFraction = 0.22

        let contentItem = NSSplitViewItem(viewController: contentHostViewController)
        contentItem.minimumThickness = 620

        addSplitViewItem(sidebarItem)
        addSplitViewItem(contentItem)
        select(.agent)
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    @objc private func destinationRequested(_ notification: Notification) {
        guard let rawDestination = notification.userInfo?[NativeControlDestinationUserInfo.destination] as? String,
              let destination = NativeShellDestination(rawValue: rawDestination) else {
            return
        }
        sidebarViewController.select(destination)
        select(destination)
        view.window?.makeKeyAndOrderFront(nil)
    }

    private func select(_ destination: NativeShellDestination) {
        let nextViewController: NSViewController = switch destination {
        case .agent: agentViewController
        case .localAPI: localAPIViewController
        case .permissions: permissionsViewController
        case .agentModes: agentModesViewController
        case .voiceOutput: voiceOutputViewController
        }
        contentHostViewController.show(nextViewController)
    }
}

private final class NativeDesktopViewController: NSViewController, NSTableViewDataSource, NSTableViewDelegate {
    private let runningAppService = RunningAppService()
    private let windowListService = WindowListService()
    private let highlightWindowService = HighlightWindowRouteService()

    private var apps: [RunningAppDTO] = []
    private var windows: [WindowDTO] = []
    private var currentApp: RunningAppDTO?

    private let appTable = NSTableView()
    private let windowTable = NSTableView()
    private let statusLabel = NSTextField(labelWithString: "Ready")
    private let selectedLabel = NSTextField(labelWithString: "No selected window")
    private let refreshButton = NSButton(title: "Refresh", target: nil, action: nil)
    private let highlightButton = NSButton(title: "Highlight", target: nil, action: nil)

    override func loadView() {
        view = NativeDesign.makeRootView()

        let root = NSStackView()
        root.orientation = .vertical
        root.alignment = .width
        root.spacing = 14
        root.edgeInsets = NSEdgeInsets(top: 24, left: 28, bottom: 24, right: 28)
        root.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(root)

        NSLayoutConstraint.activate([
            root.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            root.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            root.topAnchor.constraint(equalTo: view.topAnchor),
            root.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])

        let header = NSStackView()
        header.orientation = .horizontal
        header.alignment = .centerY
        header.spacing = 12

        let title = NSTextField(labelWithString: "Desktop")
        NativeDesign.applyTitle(title, size: 22)
        NativeDesign.applyLabel(statusLabel)
        statusLabel.lineBreakMode = .byTruncatingMiddle

        refreshButton.target = self
        refreshButton.action = #selector(refreshButtonPressed)
        NativeDesign.styleButton(refreshButton)

        header.addArrangedSubview(title)
        header.addArrangedSubview(statusLabel)
        header.addArrangedSubview(NSView())
        header.addArrangedSubview(refreshButton)

        let splitView = NSSplitView()
        splitView.isVertical = true
        splitView.dividerStyle = .thin
        splitView.translatesAutoresizingMaskIntoConstraints = false

        let appPane = makePane(title: "Applications", table: appTable, footer: nil)
        let windowPane = makePane(title: "Windows", table: windowTable, footer: makeWindowFooter())
        splitView.addArrangedSubview(appPane)
        splitView.addArrangedSubview(windowPane)
        splitView.setHoldingPriority(.init(251), forSubviewAt: 0)

        root.addArrangedSubview(header)
        root.addArrangedSubview(splitView)

        NSLayoutConstraint.activate([
            appPane.widthAnchor.constraint(greaterThanOrEqualToConstant: 260),
            windowPane.widthAnchor.constraint(greaterThanOrEqualToConstant: 420),
            splitView.heightAnchor.constraint(greaterThanOrEqualToConstant: 420),
        ])

        configureTables()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        refresh(selectFrontmost: true)
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(refreshFromNotification(_:)),
            name: .nativeControlRefreshRequested,
            object: nil
        )
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    @objc private func refreshButtonPressed() {
        refresh(preferredBundleID: currentApp?.bundleID, selectFrontmost: false)
    }

    @objc private func refreshFromNotification(_ notification: Notification) {
        let preferredBundleID = notification.userInfo?[NativeControlRefreshUserInfo.preferredBundleID] as? String
        let selectFrontmost = notification.userInfo?[NativeControlRefreshUserInfo.selectFrontmost] as? Bool ?? true
        refresh(preferredBundleID: preferredBundleID, selectFrontmost: selectFrontmost)
    }

    private func refresh(preferredBundleID explicitPreferredBundleID: String? = nil, selectFrontmost: Bool = false) {
        setBusy(true, status: "Loading apps...")
        DispatchQueue.global(qos: .userInitiated).async { [runningAppService] in
            let response = runningAppService.listApps()
            let visibleApps = response.runningApps.filter { $0.onscreenWindowCount > 0 }
            DispatchQueue.main.async {
                self.apps = visibleApps
                self.appTable.reloadData()
                let preferredBundleID = explicitPreferredBundleID ??
                    (selectFrontmost ? response.frontmostApp?.bundleID : self.currentApp?.bundleID)
                let row = visibleApps.firstIndex { $0.bundleID == preferredBundleID } ?? (visibleApps.isEmpty ? -1 : 0)
                if row >= 0 {
                    if self.appTable.selectedRow == row {
                        self.loadWindows(for: visibleApps[row])
                    } else {
                        self.appTable.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
                    }
                } else {
                    self.currentApp = nil
                    self.windows = []
                    NativeControlSelection.shared.update(window: nil)
                    self.windowTable.reloadData()
                    self.setBusy(false, status: "No visible windows")
                }
            }
        }
    }

    private func configureTables() {
        configure(appTable, identifier: "AppColumn")
        configure(windowTable, identifier: "WindowColumn")
        appTable.rowHeight = 54
        windowTable.rowHeight = 64
    }

    private func configure(_ table: NSTableView, identifier: String) {
        table.headerView = nil
        NativeDesign.styleTable(table)
        table.dataSource = self
        table.delegate = self
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(identifier))
        column.resizingMask = .autoresizingMask
        table.addTableColumn(column)
    }

    private func makePane(title: String, table: NSTableView, footer: NSView?) -> NSView {
        let pane = NSView()
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        pane.addSubview(stack)

        let label = NSTextField(labelWithString: title)
        NativeDesign.applyLabel(label, emphasized: true)

        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        NativeDesign.styleScrollView(scrollView)
        scrollView.documentView = table

        stack.addArrangedSubview(label)
        stack.addArrangedSubview(scrollView)
        if let footer {
            stack.addArrangedSubview(footer)
        }

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: pane.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: pane.trailingAnchor, constant: -12),
            stack.topAnchor.constraint(equalTo: pane.topAnchor),
            stack.bottomAnchor.constraint(equalTo: pane.bottomAnchor),
            scrollView.heightAnchor.constraint(greaterThanOrEqualToConstant: 320),
        ])
        return pane
    }

    private func makeWindowFooter() -> NSView {
        let footer = NSStackView()
        footer.orientation = .horizontal
        footer.alignment = .centerY
        footer.spacing = 8

        NativeDesign.applyLabel(selectedLabel)
        selectedLabel.lineBreakMode = .byTruncatingMiddle
        selectedLabel.alignment = .left
        selectedLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)

        highlightButton.target = self
        highlightButton.action = #selector(highlightSelectedWindow)
        NativeDesign.styleButton(highlightButton, kind: .primary)
        highlightButton.isEnabled = false
        highlightButton.alphaValue = 0.45

        footer.addArrangedSubview(selectedLabel)
        footer.addArrangedSubview(NSView())
        footer.addArrangedSubview(highlightButton)
        return footer
    }

    private func loadWindows(for app: RunningAppDTO) {
        currentApp = app
        setBusy(true, status: "Loading \(app.name)...")
        DispatchQueue.global(qos: .userInitiated).async { [windowListService] in
            let result: Result<ListWindowsResponse, Error>
            do {
                result = .success(try windowListService.listWindows(appQuery: app.bundleID))
            } catch {
                result = .failure(error)
            }

            DispatchQueue.main.async {
                switch result {
                case .success(let response):
                    self.windows = response.windows
                    self.windowTable.reloadData()
                    if response.windows.isEmpty {
                        NativeControlSelection.shared.update(window: nil)
                        self.highlightButton.isEnabled = false
                        self.setBusy(false, status: "No windows for \(app.name)")
                    } else {
                        self.windowTable.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
                        self.updateSelectedWindow(row: 0)
                        self.setBusy(false, status: "\(response.windows.count) window\(response.windows.count == 1 ? "" : "s")")
                    }
                case .failure(let error):
                    self.windows = []
                    NativeControlSelection.shared.update(window: nil)
                    self.windowTable.reloadData()
                    self.highlightButton.isEnabled = false
                    self.setBusy(false, status: "Window load failed: \(error.localizedDescription)")
                }
            }
        }
    }

    private func updateSelectedWindow(row: Int) {
        guard windows.indices.contains(row) else {
            NativeControlSelection.shared.update(window: nil)
            selectedLabel.stringValue = "No selected window"
            highlightButton.isEnabled = false
            return
        }

        let window = windows[row]
        NativeControlSelection.shared.update(window: window)
        selectedLabel.stringValue = NativeControlSelection.shared.selectedWindowDescription
        highlightButton.isEnabled = true
    }

    @objc private func highlightSelectedWindow() {
        let row = windowTable.selectedRow
        guard windows.indices.contains(row) else { return }
        let window = windows[row]
        let windowID = window.windowID
        let windowBundleID = window.bundleID
        let windowTitle = window.title.isEmpty ? window.bundleID : window.title
        setBusy(true, status: "Highlighting \(windowTitle)...")

        DispatchQueue.global(qos: .userInitiated).async { [highlightWindowService] in
            let result: Result<HighlightWindowResponse, Error>
            do {
                result = .success(
                    try highlightWindowService.highlightWindow(
                        request: HighlightWindowRequest(
                            window: windowID,
                            cursor: .aspiDefault,
                            holdSeconds: 2.0
                        )
                    )
                )
            } catch {
                result = .failure(error)
            }

            DispatchQueue.main.async {
                switch result {
                case .success(let response):
                    self.setBusy(false, status: response.ok ? "Highlighted \(windowBundleID)" : "Highlight returned ok=false")
                case .failure(let error):
                    self.setBusy(false, status: "Highlight failed: \(error.localizedDescription)")
                }
                NotificationCenter.default.post(
                    name: .nativeControlRefreshRequested,
                    object: self,
                    userInfo: [NativeControlRefreshUserInfo.selectFrontmost: true]
                )
            }
        }
    }

    private func setBusy(_ busy: Bool, status: String) {
        refreshButton.isEnabled = !busy
        highlightButton.isEnabled = !busy && windowTable.selectedRow >= 0 && windows.indices.contains(windowTable.selectedRow)
        highlightButton.alphaValue = highlightButton.isEnabled ? 1.0 : 0.45
        statusLabel.stringValue = status
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        tableView === appTable ? apps.count : windows.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let identifier = NSUserInterfaceItemIdentifier(tableView === appTable ? "AppCell" : "WindowCell")
        let cell = tableView.makeView(withIdentifier: identifier, owner: self) as? NSTableCellView ?? makeCell(identifier: identifier)
        if tableView === appTable, apps.indices.contains(row) {
            let app = apps[row]
            cell.textField?.attributedStringValue = NativeDesign.rowText(
                title: app.name,
                subtitle: "\(app.bundleID) - \(app.onscreenWindowCount) window\(app.onscreenWindowCount == 1 ? "" : "s")"
            )
        } else if windows.indices.contains(row) {
            let window = windows[row]
            let frame = window.frameAppKit
            let title = window.title.isEmpty ? "(Untitled window)" : window.title
            cell.textField?.attributedStringValue = NativeDesign.rowText(
                title: title,
                subtitle: "\(window.windowID) - \(Int(frame.width))x\(Int(frame.height)) at \(Int(frame.x)), \(Int(frame.y))"
            )
        }
        return cell
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        NativeTableRowView()
    }

    private func makeCell(identifier: NSUserInterfaceItemIdentifier) -> NSTableCellView {
        let cell = NSTableCellView()
        cell.identifier = identifier

        let text = NSTextField(wrappingLabelWithString: "")
        text.translatesAutoresizingMaskIntoConstraints = false
        text.lineBreakMode = .byTruncatingTail
        text.maximumNumberOfLines = 2
        text.font = NativeDesign.bodyFont(size: 13)
        text.textColor = NativeDesign.textPrimary
        cell.addSubview(text)
        cell.textField = text

        NSLayoutConstraint.activate([
            text.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 12),
            text.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -12),
            text.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
        ])
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard let table = notification.object as? NSTableView else { return }
        if table === appTable {
            let row = appTable.selectedRow
            guard apps.indices.contains(row) else { return }
            loadWindows(for: apps[row])
        } else if table === windowTable {
            updateSelectedWindow(row: windowTable.selectedRow)
        }
    }
}

private enum AgentActivityTone: Equatable {
    case neutral
    case running
    case success
    case warning
    case error

    var color: NSColor {
        switch self {
        case .neutral:
            NativeDesign.textTertiary
        case .running:
            NativeDesign.accent
        case .success:
            NSColor.systemGreen
        case .warning:
            NSColor.systemYellow
        case .error:
            NSColor.systemRed
        }
    }
}

private struct AgentActivityItem {
    let id: String
    let title: String
    let detail: String
    let status: String
    let symbolName: String
    let tone: AgentActivityTone
    let quickActions: [AgentSuggestedActionDTO]

    init(
        id: String = UUID().uuidString,
        title: String,
        detail: String,
        status: String,
        symbolName: String,
        tone: AgentActivityTone,
        quickActions: [AgentSuggestedActionDTO] = []
    ) {
        self.id = id
        self.title = title
        self.detail = detail
        self.status = status
        self.symbolName = symbolName
        self.tone = tone
        self.quickActions = quickActions
    }
}

private final class AgentQuickActionButton: NSButton {
    var prompt = ""
}

private final class NativeLoadingSpinnerView: NSView {
    private let trackLayer = CAShapeLayer()
    private let arcLayer = CAShapeLayer()
    private let color: NSColor

    init(color: NSColor) {
        self.color = color
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        configureLayers()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        updateLayerFrames()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            stop()
        } else {
            start()
        }
    }

    private func configureLayers() {
        trackLayer.fillColor = NSColor.clear.cgColor
        trackLayer.strokeColor = color.withAlphaComponent(0.18).cgColor
        trackLayer.lineWidth = 2

        arcLayer.fillColor = NSColor.clear.cgColor
        arcLayer.strokeColor = color.cgColor
        arcLayer.lineWidth = 2.4
        arcLayer.lineCap = .round
        arcLayer.strokeStart = 0.08
        arcLayer.strokeEnd = 0.36

        layer?.addSublayer(trackLayer)
        layer?.addSublayer(arcLayer)
    }

    private func updateLayerFrames() {
        let pathRect = bounds.insetBy(dx: 3, dy: 3)
        let path = CGPath(ellipseIn: pathRect, transform: nil)
        for layer in [trackLayer, arcLayer] {
            layer.frame = bounds
            layer.path = path
        }
    }

    private func start() {
        updateLayerFrames()
        guard arcLayer.animation(forKey: "nativeLoadingSpin") == nil else { return }

        let spin = CABasicAnimation(keyPath: "transform.rotation.z")
        spin.fromValue = 0
        spin.toValue = CGFloat.pi * 2
        spin.duration = 0.78
        spin.repeatCount = .infinity
        spin.timingFunction = CAMediaTimingFunction(name: .linear)
        arcLayer.add(spin, forKey: "nativeLoadingSpin")

        let opacity = CABasicAnimation(keyPath: "opacity")
        opacity.fromValue = 0.6
        opacity.toValue = 1
        opacity.duration = 0.72
        opacity.autoreverses = true
        opacity.repeatCount = .infinity
        opacity.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        arcLayer.add(opacity, forKey: "nativeLoadingPulse")
    }

    private func stop() {
        arcLayer.removeAnimation(forKey: "nativeLoadingSpin")
        arcLayer.removeAnimation(forKey: "nativeLoadingPulse")
    }
}

private final class AgentActivityTimelineView: NSView {
    private let stack = NSStackView()
    private(set) var isPlaceholder = true
    private var items: [AgentActivityItem] = []
    var onQuickAction: ((String) -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor

        stack.orientation = .vertical
        stack.alignment = .width
        stack.spacing = 12
        stack.edgeInsets = NSEdgeInsets(top: 18, left: 18, bottom: 18, right: 18)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor),
        ])

        showEmpty()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isFlipped: Bool { true }

    override var intrinsicContentSize: NSSize {
        let height = max(220, stack.fittingSize.height)
        return NSSize(width: NSView.noIntrinsicMetric, height: height)
    }

    func showEmpty() {
        isPlaceholder = true
        setItems([
            AgentActivityItem(
                title: "Ready when you are",
                detail: "Try a command like \"open Safari\", \"highlight Terminal\", or \"type hello into the frontmost text field\".",
                status: "Idle",
                symbolName: "terminal",
                tone: .neutral
            ),
        ])
    }

    func showRunning(prompt: String, id: String = UUID().uuidString) {
        isPlaceholder = false
        replaceRunItems(id: id, with: [
            AgentActivityItem(
                id: id,
                title: "Planning the next steps",
                detail: prompt,
                status: "Thinking",
                symbolName: "arrow.triangle.2.circlepath",
                tone: .running
            ),
        ])
    }

    func showUnavailable(reason: String, recovery: [String]) {
        isPlaceholder = true
        let detail = ([reason] + recovery).filter { $0.isEmpty == false }.joined(separator: "\n")
        setItems([
            AgentActivityItem(
                title: "Aspi is not ready yet",
                detail: detail.isEmpty ? "Check Settings and permissions, then try again." : detail,
                status: "Needs attention",
                symbolName: "exclamationmark.triangle",
                tone: .warning
            ),
        ])
    }

    func showMessage(title: String, detail: String, tone: AgentActivityTone = .neutral, symbolName: String = "info.circle") {
        isPlaceholder = true
        setItems([
            AgentActivityItem(
                title: title,
                detail: detail,
                status: tone == .error ? "Error" : "Info",
                symbolName: symbolName,
                tone: tone
            ),
        ])
    }

    func showResponse(_ response: AgentRunResponse, baseURL: URL, replacing runID: String? = nil, prompt: String? = nil) {
        isPlaceholder = false
        let idPrefix = runID ?? UUID().uuidString
        let summaryDetail = [
            prompt.map { "Command: \($0)" },
            response.summary
        ].compactMap { $0 }.joined(separator: "\n")
        var responseItems = [
            AgentActivityItem(
                id: "\(idPrefix).summary",
                title: response.ok ? "Completed" : response.status.rawValue.capitalized,
                detail: summaryDetail,
                status: response.ok ? "Done" : response.status.rawValue.capitalized,
                symbolName: response.ok ? "checkmark.circle" : "xmark.circle",
                tone: response.ok ? .success : .error
            ),
        ]

        if response.warnings.isEmpty == false {
            responseItems.append(
                AgentActivityItem(
                    id: "\(idPrefix).warnings",
                    title: "Warnings",
                    detail: response.warnings.joined(separator: "\n"),
                    status: "\(response.warnings.count)",
                    symbolName: "exclamationmark.triangle",
                    tone: .warning
                )
            )
        }

        responseItems.append(contentsOf: response.steps.map { step in
            var detail = [step.summary]
            if let request = step.request, request.isEmpty == false {
                detail.append("Request: \(request.nativePreview(limit: 140))")
            }
            if let target = step.targetWindow, target.isEmpty == false {
                detail.append("Window: \(target)")
            }
            if let preview = step.responsePreview, preview.isEmpty == false {
                detail.append("Details: \(preview.nativePreview(limit: 180))")
            }

            return AgentActivityItem(
                id: "\(idPrefix).step.\(step.index)",
                title: "\(step.index). \(step.tool.nativeToolTitle)",
                detail: detail.joined(separator: "\n"),
                status: step.ok ? "Done" : "Failed",
                symbolName: step.ok ? "checkmark" : "xmark",
                tone: step.ok ? .success : .error
            )
        })

        if response.suggestedActions.isEmpty == false {
            responseItems.append(
                AgentActivityItem(
                    id: "\(idPrefix).suggestions",
                    title: "Want a next move?",
                    detail: "Based on the completed steps and current screen, Aspi can continue with one of these quick actions.",
                    status: "Suggestions",
                    symbolName: "sparkles",
                    tone: .neutral,
                    quickActions: response.suggestedActions
                )
            )
        }

        responseItems.append(
            AgentActivityItem(
                id: "\(idPrefix).api",
                title: "Local API",
                detail: baseURL.absoluteString,
                status: "Trace",
                symbolName: "link",
                tone: .neutral
            )
        )
        if let runID {
            replaceRunItems(id: runID, with: responseItems)
        } else {
            setItems(responseItems)
        }
    }

    private func setItems(_ items: [AgentActivityItem]) {
        self.items = items
        renderItems()
    }

    private func replaceRunItems(id: String, with replacement: [AgentActivityItem]) {
        if isPlaceholder {
            items.removeAll()
        }

        let belongsToRun: (AgentActivityItem) -> Bool = { item in
            item.id == id || item.id.hasPrefix("\(id).")
        }

        if let index = items.firstIndex(where: belongsToRun) {
            items.removeAll(where: belongsToRun)
            items.insert(contentsOf: replacement, at: index)
        } else {
            items.insert(contentsOf: replacement, at: 0)
        }
        renderItems()
    }

    private func renderItems() {
        stack.arrangedSubviews.forEach { view in
            stack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        for (index, item) in items.enumerated() {
            let row = makeRow(item: item, isLast: index == items.count - 1)
            stack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -36).isActive = true
        }
        invalidateIntrinsicContentSize()
        needsLayout = true
        revealUpdatedItems()
    }

    func revealUpdatedItems() {
        layoutSubtreeIfNeeded()
        displayIfNeeded()
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.layoutSubtreeIfNeeded()
            self.enclosingScrollView?.contentView.scroll(to: NSPoint(x: 0, y: 0))
            if let scrollView = self.enclosingScrollView {
                scrollView.reflectScrolledClipView(scrollView.contentView)
            }
            self.displayIfNeeded()
        }
    }

    private func makeRow(item: AgentActivityItem, isLast: Bool) -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.alignment = .top
        row.distribution = .fill
        row.spacing = 12

        let rail = makeRail(color: item.tone.color, isLast: isLast)
        let card = makeCard(item: item)

        row.addArrangedSubview(rail)
        row.addArrangedSubview(card)
        card.setContentHuggingPriority(.defaultLow, for: .horizontal)
        card.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        NSLayoutConstraint.activate([
            rail.widthAnchor.constraint(equalToConstant: 24),
            card.widthAnchor.constraint(equalTo: row.widthAnchor, constant: -36),
        ])
        return row
    }

    private func makeRail(color: NSColor, isLast: Bool) -> NSView {
        let rail = NSView()
        rail.translatesAutoresizingMaskIntoConstraints = false

        let line = NSView()
        line.translatesAutoresizingMaskIntoConstraints = false
        line.wantsLayer = true
        line.layer?.backgroundColor = (isLast ? NSColor.clear : NativeDesign.borderVisible.withAlphaComponent(0.55)).cgColor
        rail.addSubview(line)

        let dot = NSView()
        dot.translatesAutoresizingMaskIntoConstraints = false
        dot.wantsLayer = true
        dot.layer?.backgroundColor = color.cgColor
        dot.layer?.cornerRadius = 5
        dot.layer?.shadowColor = color.cgColor
        dot.layer?.shadowOpacity = 0.35
        dot.layer?.shadowRadius = 5
        dot.layer?.shadowOffset = .zero
        rail.addSubview(dot)

        NSLayoutConstraint.activate([
            line.widthAnchor.constraint(equalToConstant: 2),
            line.centerXAnchor.constraint(equalTo: rail.centerXAnchor),
            line.topAnchor.constraint(equalTo: rail.topAnchor, constant: 18),
            line.bottomAnchor.constraint(equalTo: rail.bottomAnchor, constant: 10),
            dot.widthAnchor.constraint(equalToConstant: 10),
            dot.heightAnchor.constraint(equalToConstant: 10),
            dot.centerXAnchor.constraint(equalTo: rail.centerXAnchor),
            dot.topAnchor.constraint(equalTo: rail.topAnchor, constant: 16),
        ])
        return rail
    }

    private func makeCard(item: AgentActivityItem) -> NSView {
        let card = NSView()
        card.translatesAutoresizingMaskIntoConstraints = false
        card.wantsLayer = true
        card.layer?.backgroundColor = NativeDesign.surface.cgColor
        card.layer?.borderColor = NativeDesign.border.withAlphaComponent(0.9).cgColor
        card.layer?.borderWidth = 1
        card.layer?.cornerRadius = 8
        card.layer?.shadowOpacity = 0

        let content = NSStackView()
        content.orientation = .vertical
        content.alignment = .width
        content.spacing = 8
        content.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(content)

        let header = NSStackView()
        header.orientation = .horizontal
        header.alignment = .centerY
        header.spacing = 8

        let leadingView: NSView
        if item.tone == .running {
            leadingView = NativeLoadingSpinnerView(color: item.tone.color)
        } else {
            let icon = NSImageView()
            icon.image = NSImage(systemSymbolName: item.symbolName, accessibilityDescription: nil)
            icon.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 13, weight: .semibold)
            icon.contentTintColor = item.tone.color
            icon.translatesAutoresizingMaskIntoConstraints = false
            leadingView = icon
        }

        let title = NSTextField(labelWithString: item.title)
        NativeDesign.applyLabel(title, emphasized: true)
        title.font = NativeDesign.bodyFont(size: 13, weight: .semibold)
        title.lineBreakMode = .byTruncatingTail

        let pill = makeStatusPill(text: item.status, color: item.tone.color)

        header.addArrangedSubview(leadingView)
        header.addArrangedSubview(title)
        header.addArrangedSubview(NSView())
        header.addArrangedSubview(pill)

        let detail = NSTextField(wrappingLabelWithString: item.detail)
        NativeDesign.applyBody(detail)
        detail.font = NativeDesign.bodyFont(size: 12)
        detail.lineBreakMode = .byWordWrapping
        detail.isSelectable = true

        content.addArrangedSubview(header)
        content.addArrangedSubview(detail)
        if item.quickActions.isEmpty == false {
            content.addArrangedSubview(makeQuickActionsView(item.quickActions))
        }

        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
            content.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),
            content.topAnchor.constraint(equalTo: card.topAnchor, constant: 12),
            content.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -12),
            leadingView.widthAnchor.constraint(equalToConstant: 18),
            leadingView.heightAnchor.constraint(equalToConstant: 18),
        ])
        return card
    }

    private func makeQuickActionsView(_ actions: [AgentSuggestedActionDTO]) -> NSView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 7

        for action in actions {
            let button = AgentQuickActionButton(title: action.title, target: self, action: #selector(quickActionPressed(_:)))
            button.prompt = action.prompt
            button.toolTip = action.prompt
            if let image = NSImage(systemSymbolName: action.symbolName, accessibilityDescription: action.title) {
                let configuration = NSImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
                button.image = image.withSymbolConfiguration(configuration) ?? image
                button.imagePosition = .imageLeading
            }
            NativeDesign.styleButton(button)
            stack.addArrangedSubview(button)
        }

        return stack
    }

    @objc private func quickActionPressed(_ sender: NSButton) {
        guard let button = sender as? AgentQuickActionButton,
              button.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false else {
            return
        }
        onQuickAction?(button.prompt)
    }

    private func makeStatusPill(text: String, color: NSColor) -> NSView {
        let pill = NSView()
        pill.translatesAutoresizingMaskIntoConstraints = false
        pill.wantsLayer = true
        pill.layer?.backgroundColor = color.withAlphaComponent(0.12).cgColor
        pill.layer?.borderColor = color.withAlphaComponent(0.24).cgColor
        pill.layer?.borderWidth = 1
        pill.layer?.cornerRadius = 9
        pill.setContentHuggingPriority(.required, for: .horizontal)

        let label = NSTextField(labelWithString: text)
        label.translatesAutoresizingMaskIntoConstraints = false
        label.font = NativeDesign.bodyFont(size: 11, weight: .semibold)
        label.textColor = color
        label.alignment = .center
        label.lineBreakMode = .byTruncatingTail
        pill.addSubview(label)

        let titleWidth = ceil((text as NSString).size(withAttributes: [.font: label.font as Any]).width)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: pill.leadingAnchor, constant: 12),
            label.trailingAnchor.constraint(equalTo: pill.trailingAnchor, constant: -12),
            label.centerYAnchor.constraint(equalTo: pill.centerYAnchor),
            pill.widthAnchor.constraint(greaterThanOrEqualToConstant: max(58, titleWidth + 24)),
            pill.heightAnchor.constraint(equalToConstant: 26),
        ])
        return pill
    }
}

private final class NativeAgentViewController: NSViewController, NSTextFieldDelegate {
    private let baseURL: URL

    private let availabilityBadge = NativeStatusBadgeView(text: "Checking", color: NativeDesign.textSecondary)
    private let selectedLabel = NSTextField(labelWithString: "Aspi will choose the best visible window when needed.")
    private let promptField = PaddedTextField(horizontalPadding: 26, verticalPadding: 20)
    private let runButton = NSButton(title: "Run", target: nil, action: nil)
    private let checkButton = NSButton(title: "Check", target: nil, action: nil)
    private let micButton = NSButton(title: "", target: nil, action: nil)
    private let activityTimeline = AgentActivityTimelineView()

    private var agentAvailable = false
    private var activeRunCount = 0
    private var nextAgentCursorSerial = 1
    private var voicePendingPrompt: String?
    private var voiceAutoRunWorkItem: DispatchWorkItem?
    private var speechOutputResumeWorkItem: DispatchWorkItem?
    private var microphonePausedForSpeechOutput = false
    private lazy var speechTranscriber = AgentSpeechTranscriber(
        onTranscript: { [weak self] transcript in
            self?.voiceTranscriptChanged(transcript)
        },
        onStatus: { [weak self] status in
            self?.micButton.toolTip = status
        },
        onError: { [weak self] message in
            self?.activityTimeline.showMessage(
                title: "Microphone needs attention",
                detail: message,
                tone: .warning,
                symbolName: "mic.slash"
            )
            self?.updateMicrophoneAppearance()
        }
    )

    init(baseURL: URL) {
        self.baseURL = baseURL
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func loadView() {
        view = NativeDesign.makeRootView()

        let root = NSStackView()
        root.orientation = .vertical
        root.alignment = .width
        root.spacing = 18
        root.edgeInsets = NSEdgeInsets(top: 28, left: 32, bottom: 28, right: 32)
        root.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(root)

        NSLayoutConstraint.activate([
            root.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            root.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            root.topAnchor.constraint(equalTo: view.topAnchor),
            root.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])

        let header = NSStackView()
        header.orientation = .horizontal
        header.alignment = .centerY
        header.spacing = 14

        let logoView = NSImageView()
        logoView.image = Self.logoImage()
        logoView.imageScaling = .scaleProportionallyUpOrDown
        logoView.wantsLayer = true
        logoView.layer?.cornerRadius = 9
        logoView.layer?.masksToBounds = true
        logoView.widthAnchor.constraint(equalToConstant: 36).isActive = true
        logoView.heightAnchor.constraint(equalToConstant: 36).isActive = true

        let brandStack = NSStackView()
        brandStack.orientation = .vertical
        brandStack.alignment = .leading
        brandStack.spacing = 0

        let title = NSTextField(labelWithString: AppBranding.name)
        NativeDesign.applyTitle(title, size: 21)
        let screenLabel = NSTextField(labelWithString: "Agent")
        NativeDesign.applyLabel(screenLabel)

        availabilityBadge.setContentHuggingPriority(.required, for: .horizontal)

        checkButton.target = self
        checkButton.action = #selector(checkAvailability)
        NativeDesign.styleButton(checkButton)

        brandStack.addArrangedSubview(title)
        brandStack.addArrangedSubview(screenLabel)
        header.addArrangedSubview(logoView)
        header.addArrangedSubview(brandStack)
        header.addArrangedSubview(availabilityBadge)
        header.addArrangedSubview(NSView())
        header.addArrangedSubview(checkButton)

        let composerCard = NSView()
        NativeDesign.applyCard(to: composerCard)
        composerCard.translatesAutoresizingMaskIntoConstraints = false
        composerCard.setContentHuggingPriority(.required, for: .vertical)
        composerCard.setContentCompressionResistancePriority(.required, for: .vertical)

        let composerStack = NSStackView()
        composerStack.orientation = .vertical
        composerStack.alignment = .width
        composerStack.spacing = 12
        composerStack.translatesAutoresizingMaskIntoConstraints = false
        composerCard.addSubview(composerStack)

        let composerTitle = NSTextField(labelWithString: "What should Aspi do?")
        NativeDesign.applyTitle(composerTitle, size: 24)

        let composerSubtitle = NSTextField(labelWithString: "Type a desktop task, or use the microphone to speak it.")
        NativeDesign.applyBody(composerSubtitle)

        let promptRow = NSStackView()
        promptRow.orientation = .horizontal
        promptRow.alignment = .centerY
        promptRow.spacing = 12

        micButton.target = self
        micButton.action = #selector(toggleMicrophone)
        micButton.setButtonType(.toggle)
        micButton.toolTip = "Toggle voice instructions"
        NativeDesign.styleIconButton(micButton)
        updateMicrophoneAppearance()

        promptField.placeholderString = "Tell Aspi what to do"
        promptField.target = self
        promptField.action = #selector(runAgent)
        promptField.delegate = self
        promptField.setContentHuggingPriority(.defaultLow, for: .horizontal)
        promptField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        NativeDesign.styleCommandInput(promptField)

        runButton.target = self
        runButton.action = #selector(runAgent)
        NativeDesign.styleButton(runButton, kind: .primary)
        runButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 48).isActive = true

        promptRow.addArrangedSubview(micButton)
        promptRow.addArrangedSubview(promptField)
        promptRow.addArrangedSubview(runButton)

        NativeDesign.applyLabel(selectedLabel)
        selectedLabel.lineBreakMode = .byTruncatingMiddle
        selectedLabel.alignment = .left
        selectedLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let transcriptScroll = NSScrollView()
        transcriptScroll.hasVerticalScroller = true
        transcriptScroll.autohidesScrollers = true
        transcriptScroll.setContentHuggingPriority(.defaultLow, for: .vertical)
        transcriptScroll.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        NativeDesign.styleScrollView(transcriptScroll)
        transcriptScroll.documentView = activityTimeline

        let activityLabel = NSTextField(labelWithString: "Activity")
        NativeDesign.applyLabel(activityLabel, emphasized: true)
        activityLabel.alignment = .left

        composerStack.addArrangedSubview(composerTitle)
        composerStack.addArrangedSubview(composerSubtitle)
        composerStack.addArrangedSubview(promptRow)
        composerStack.addArrangedSubview(selectedLabel)

        root.addArrangedSubview(header)
        root.addArrangedSubview(composerCard)
        root.addArrangedSubview(activityLabel)
        root.addArrangedSubview(transcriptScroll)

        NSLayoutConstraint.activate([
            composerStack.leadingAnchor.constraint(equalTo: composerCard.leadingAnchor, constant: 20),
            composerStack.trailingAnchor.constraint(equalTo: composerCard.trailingAnchor, constant: -20),
            composerStack.topAnchor.constraint(equalTo: composerCard.topAnchor, constant: 18),
            composerStack.bottomAnchor.constraint(equalTo: composerCard.bottomAnchor, constant: -18),
            composerCard.widthAnchor.constraint(equalTo: view.widthAnchor, constant: -64),
            composerTitle.widthAnchor.constraint(equalTo: composerStack.widthAnchor),
            composerSubtitle.widthAnchor.constraint(equalTo: composerStack.widthAnchor),
            promptField.widthAnchor.constraint(greaterThanOrEqualToConstant: 380),
            selectedLabel.widthAnchor.constraint(equalTo: composerCard.widthAnchor, constant: -40),
            activityLabel.widthAnchor.constraint(equalTo: view.widthAnchor, constant: -64),
            transcriptScroll.widthAnchor.constraint(equalTo: view.widthAnchor, constant: -64),
            transcriptScroll.heightAnchor.constraint(greaterThanOrEqualToConstant: 320),
            activityTimeline.widthAnchor.constraint(equalTo: transcriptScroll.contentView.widthAnchor),
            activityTimeline.heightAnchor.constraint(greaterThanOrEqualTo: transcriptScroll.contentView.heightAnchor),
        ])
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        activityTimeline.onQuickAction = { [weak self] prompt in
            self?.promptField.stringValue = prompt
            self?.updateRunState()
            self?.submitAgentPrompt(prompt, clearInput: true)
        }
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(selectionChanged),
            name: .nativeControlSelectionChanged,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(checkAvailability),
            name: .nativeAgentSettingsChanged,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(microphoneStateChanged),
            name: .nativeAgentMicrophoneStateChanged,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(agentSpeechOutputStarted),
            name: .agentSpeechOutputStarted,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(agentSpeechOutputEnded),
            name: .agentSpeechOutputEnded,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(quickActionRequested(_:)),
            name: .nativeAgentQuickActionRequested,
            object: nil
        )
        selectionChanged()
        checkAvailability()
        microphoneStateChanged()
    }

    private static func logoImage() -> NSImage? {
        guard let url = Bundle.module.url(forResource: "aspi_logo", withExtension: "png") else {
            return NSImage(named: NSImage.applicationIconName)
        }
        return NSImage(contentsOf: url)
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    @objc private func selectionChanged() {
        if NativeControlSelection.shared.selectedWindowID == nil {
            selectedLabel.stringValue = "Aspi will choose the best visible window when needed."
        } else {
            selectedLabel.stringValue = "Target hint: \(NativeControlSelection.shared.selectedWindowDescription)"
        }
    }

    @objc private func checkAvailability() {
        availabilityBadge.update(text: "Checking", color: NativeDesign.textSecondary)
        availabilityBadge.toolTip = "Checking agent availability"
        DispatchQueue.global(qos: .userInitiated).async {
            let availability = AgentRouteService().availability()
            DispatchQueue.main.async {
                let defaultModeReady: Bool
                let unavailableMessage: String
                let recovery: [String]
                switch availability.defaultMode {
                case .localMLX:
                    defaultModeReady = availability.localModelAvailable
                    unavailableMessage = availability.localModelUnavailableReason ?? "Local Gemma is not ready"
                    recovery = availability.localModelRecovery
                case .instant, .invalid:
                    defaultModeReady = availability.available
                    unavailableMessage = availability.unavailableReason ?? "unavailable"
                    recovery = availability.recovery
                }

                self.agentAvailable = availability.available && defaultModeReady
                if self.agentAvailable {
                    self.availabilityBadge.update(text: "Ready to run", color: NativeDesign.accent)
                    self.availabilityBadge.toolTip = "Aspi is ready to run desktop tasks."
                    if self.activityTimeline.isPlaceholder {
                        self.activityTimeline.showEmpty()
                    }
                } else {
                    self.availabilityBadge.update(text: "Needs setup", color: AgentActivityTone.warning.color)
                    self.availabilityBadge.toolTip = unavailableMessage
                    self.activityTimeline.showUnavailable(reason: unavailableMessage, recovery: recovery)
                }
                self.updateRunState()
            }
        }
    }

    @objc private func runAgent() {
        let prompt = promptField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard prompt.isEmpty == false else { return }
        submitAgentPrompt(prompt, clearInput: true)
    }

    @objc private func quickActionRequested(_ notification: Notification) {
        guard let prompt = notification.userInfo?[NativeAgentQuickActionUserInfo.prompt] as? String else {
            return
        }
        promptField.stringValue = prompt
        updateRunState()
        submitAgentPrompt(prompt, clearInput: true)
    }

    private func submitAgentPrompt(_ prompt: String, clearInput: Bool) {
        let prompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard prompt.isEmpty == false else { return }

        if AgentPromptClassifier.classify(prompt) == .answer {
            submitAnswerPrompt(prompt, clearInput: clearInput)
            return
        }

        let runID = makeRunID(prefix: "agent")
        let cursor = makeAgentCursorRequest()
        beginConcurrentRun()
        voicePendingPrompt = nil
        voiceAutoRunWorkItem?.cancel()
        if clearInput {
            promptField.stringValue = ""
            speechTranscriber.resetForNextUtterance()
        }
        updateRunState()
        activityTimeline.showRunning(prompt: prompt, id: runID)
        activityTimeline.revealUpdatedItems()
        view.window?.displayIfNeeded()

        let selectedWindow = NativeControlSelection.shared.selectedWindowID
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            DispatchQueue.global(qos: .userInitiated).async {
                let response = AgentRouteService().run(
                    request: AgentRunRequest(
                        prompt: prompt,
                        selectedWindow: selectedWindow,
                        mode: nil,
                        cursor: cursor,
                        maxSteps: nil
                    )
                )

                DispatchQueue.main.async {
                    self.finishConcurrentRun()
                    self.activityTimeline.showResponse(response, baseURL: self.baseURL, replacing: runID, prompt: prompt)
                    if AgentPromptClassifier.isDesktopObservationPrompt(prompt) {
                        AgentAnswerBubbleController.shared.present(
                            text: response.ok ? response.summary : "I could not answer that yet: \(response.summary)"
                        )
                    }
                    if response.suggestedActions.isEmpty == false {
                        AgentFollowUpPanelController.shared.present(
                            actions: response.suggestedActions,
                            completedSummary: response.summary
                        )
                    }
                    self.updateRunState()
                    self.scheduleVoiceIfNeededAfterRun()
                    NotificationCenter.default.post(
                        name: .nativeControlRefreshRequested,
                        object: self,
                        userInfo: [NativeControlRefreshUserInfo.selectFrontmost: true]
                    )
                }
            }
        }
    }

    private func submitAnswerPrompt(_ prompt: String, clearInput: Bool) {
        beginConcurrentRun()
        voicePendingPrompt = nil
        voiceAutoRunWorkItem?.cancel()
        if clearInput {
            promptField.stringValue = ""
            speechTranscriber.resetForNextUtterance()
        }
        updateRunState()
        activityTimeline.showMessage(
            title: "Aspi is answering",
            detail: prompt,
            tone: .running,
            symbolName: "text.bubble"
        )

        AgentAnswerBubbleController.shared.answer(prompt: prompt) { [weak self] result in
            guard let self else { return }
            self.finishConcurrentRun()
            switch result {
            case let .completed(answer):
                self.activityTimeline.showMessage(
                    title: "Aspi replied",
                    detail: answer,
                    tone: .success,
                    symbolName: "text.bubble.fill"
                )
            case let .failed(message):
                self.activityTimeline.showMessage(
                    title: "Aspi could not answer",
                    detail: message,
                    tone: .warning,
                    symbolName: "exclamationmark.bubble"
                )
            }
            self.updateRunState()
            self.scheduleVoiceIfNeededAfterRun()
        }
    }

    @objc private func toggleMicrophone() {
        NativeAgentMicrophoneState.shared.setEnabled(micButton.state == .on)
    }

    @objc private func microphoneStateChanged() {
        let enabled = NativeAgentMicrophoneState.shared.isEnabled
        updateMicrophoneAppearance()
        if enabled {
            speechTranscriber.start()
        } else {
            speechOutputResumeWorkItem?.cancel()
            speechOutputResumeWorkItem = nil
            microphonePausedForSpeechOutput = false
            voiceAutoRunWorkItem?.cancel()
            voicePendingPrompt = nil
            speechTranscriber.stop()
        }
    }

    @objc private func agentSpeechOutputStarted() {
        speechOutputResumeWorkItem?.cancel()
        speechOutputResumeWorkItem = nil
        guard NativeAgentMicrophoneState.shared.isEnabled else { return }
        microphonePausedForSpeechOutput = true
        voiceAutoRunWorkItem?.cancel()
        voicePendingPrompt = nil
        speechTranscriber.stop()
        micButton.toolTip = "Paused while Aspi speaks"
    }

    @objc private func agentSpeechOutputEnded() {
        guard microphonePausedForSpeechOutput,
              NativeAgentMicrophoneState.shared.isEnabled else {
            microphonePausedForSpeechOutput = false
            return
        }

        let workItem = DispatchWorkItem { [weak self] in
            DispatchQueue.main.async {
                guard let self,
                      self.microphonePausedForSpeechOutput,
                      NativeAgentMicrophoneState.shared.isEnabled else {
                    return
                }
                self.microphonePausedForSpeechOutput = false
                self.speechTranscriber.start()
                self.micButton.toolTip = "Listening for voice instructions"
            }
        }
        speechOutputResumeWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.65, execute: workItem)
    }

    private func updateMicrophoneAppearance() {
        let enabled = NativeAgentMicrophoneState.shared.isEnabled
        micButton.state = enabled ? .on : .off
        micButton.image = NSImage(
            systemSymbolName: enabled ? "mic.fill" : "mic",
            accessibilityDescription: enabled ? "Microphone on" : "Microphone off"
        )
        micButton.contentTintColor = enabled ? NativeDesign.accent : NativeDesign.textPrimary
        micButton.toolTip = enabled ? "Listening for voice instructions" : "Turn on voice instructions"
    }

    private func voiceTranscriptChanged(_ transcript: String) {
        let prompt = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard NativeAgentMicrophoneState.shared.isEnabled,
              microphonePausedForSpeechOutput == false,
              prompt.isEmpty == false else { return }
        voicePendingPrompt = prompt
        promptField.stringValue = prompt
        updateRunState()
        scheduleVoiceAutoRun()
    }

    private func scheduleVoiceAutoRun(delay: TimeInterval = 1.05) {
        voiceAutoRunWorkItem?.cancel()
        guard NativeAgentMicrophoneState.shared.isEnabled,
              let prompt = voicePendingPrompt?.trimmingCharacters(in: .whitespacesAndNewlines),
              prompt.isEmpty == false else {
            return
        }

        let workItem = DispatchWorkItem { [weak self] in
            DispatchQueue.main.async {
                guard let self,
                      NativeAgentMicrophoneState.shared.isEnabled,
                      self.voicePendingPrompt == prompt else {
                    return
                }
                self.submitAgentPrompt(prompt, clearInput: true)
            }
        }
        voiceAutoRunWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: workItem)
    }

    private func makeRunID(prefix: String) -> String {
        let suffix = UUID().uuidString
            .replacingOccurrences(of: "-", with: "")
            .prefix(10)
        return "\(prefix)-\(suffix)"
    }

    private func makeAgentCursorRequest() -> CursorRequestDTO {
        let serial = nextAgentCursorSerial
        nextAgentCursorSerial += 1
        let suffix = UUID().uuidString
            .replacingOccurrences(of: "-", with: "")
            .prefix(8)
        return CursorRequestDTO(
            id: "aspi-agent-\(serial)-\(suffix)",
            name: AppBranding.name,
            color: AppBranding.cursorAccentHex(forSerial: serial)
        )
    }

    private func beginConcurrentRun() {
        activeRunCount += 1
        updateRunState()
    }

    private func finishConcurrentRun() {
        activeRunCount = max(0, activeRunCount - 1)
        if activeRunCount == 0 {
            nextAgentCursorSerial = 1
        }
        updateRunState()
    }

    private func scheduleVoiceIfNeededAfterRun() {
        if NativeAgentMicrophoneState.shared.isEnabled {
            scheduleVoiceAutoRun(delay: 0.25)
        }
    }

    private func updateRunState() {
        promptField.isEnabled = true
        let canRun = agentAvailable && promptField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
        NativeDesign.setButtonEnabledAppearance(runButton, enabled: canRun, kind: .primary)
        NativeDesign.setButtonEnabledAppearance(checkButton, enabled: true)
    }

    func controlTextDidChange(_ obj: Notification) {
        NativeDesign.applyFieldEditorColors(to: promptField)
        updateRunState()
    }

    func controlTextDidBeginEditing(_ obj: Notification) {
        NativeDesign.setCommandInputFocused(promptField, focused: true)
        NativeDesign.applyFieldEditorColors(to: promptField)
    }

    func controlTextDidEndEditing(_ obj: Notification) {
        NativeDesign.setCommandInputFocused(promptField, focused: false)
        updateRunState()
    }

    private func format(response: AgentRunResponse) -> String {
        var lines: [String] = []
        lines.append(response.ok ? "Completed" : response.status.rawValue.capitalized)
        lines.append(response.summary)
        if response.warnings.isEmpty == false {
            lines.append("")
            lines.append("Warnings")
            lines.append(contentsOf: response.warnings)
        }
        if response.steps.isEmpty == false {
            lines.append("")
            lines.append("Steps")
            for step in response.steps {
                lines.append("\(step.index). \(step.tool) - \(step.ok ? "completed" : "failed")")
                if let request = step.request, request.isEmpty == false {
                    lines.append("   Request: \(request.nativePreview(limit: 180))")
                }
                if let target = step.targetWindow, target.isEmpty == false {
                    lines.append("   Window: \(target)")
                }
                lines.append("   Result: \(step.summary)")
                if let preview = step.responsePreview, preview.isEmpty == false {
                    lines.append("   Details: \(preview.nativePreview(limit: 260))")
                }
            }
        }
        if response.suggestedActions.isEmpty == false {
            lines.append("")
            lines.append("Suggested actions")
            for action in response.suggestedActions {
                lines.append("- \(action.title): \(action.prompt)")
            }
        }
        lines.append("")
        lines.append("Local API: \(baseURL.absoluteString)")
        return lines.joined(separator: "\n")
    }
}

private extension String {
    var nativeToolTitle: String {
        split(separator: "_")
            .map { word in
                word.prefix(1).uppercased() + String(word.dropFirst())
            }
            .joined(separator: " ")
    }

    func nativePreview(limit: Int) -> String {
        let collapsed = replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if collapsed.hasPrefix("{") || collapsed.hasPrefix("[") {
            return "Structured response captured (\(collapsed.count) characters)"
        }
        guard collapsed.count > limit else { return collapsed }
        let end = collapsed.index(collapsed.startIndex, offsetBy: limit)
        return String(collapsed[..<end]) + "..."
    }
}

private final class NativeQRCodeWindowController: NSWindowController {
    private let phoneURL: URL
    private let copyButton = NSButton(title: "Copy Link", target: nil, action: nil)

    init(phoneURL: URL, qrImage: NSImage) {
        self.phoneURL = phoneURL

        let contentView = NativeDesign.makeRootView()
        contentView.frame = NSRect(x: 0, y: 0, width: 380, height: 474)

        let root = NSStackView()
        root.orientation = .vertical
        root.alignment = .centerX
        root.spacing = 14
        root.edgeInsets = NSEdgeInsets(top: 24, left: 24, bottom: 24, right: 24)
        root.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(root)

        let title = NSTextField(labelWithString: "Scan to open Aspi")
        NativeDesign.applyTitle(title, size: 22)
        title.alignment = .center

        let subtitle = NSTextField(wrappingLabelWithString: "Use a phone connected to the same Wi-Fi network.")
        NativeDesign.applyBody(subtitle)
        subtitle.alignment = .center

        let qrSurface = NSView()
        qrSurface.wantsLayer = true
        qrSurface.layer?.backgroundColor = NSColor.white.cgColor
        qrSurface.layer?.cornerRadius = 22
        qrSurface.layer?.borderWidth = 1
        qrSurface.layer?.borderColor = NSColor.black.withAlphaComponent(0.1).cgColor
        qrSurface.translatesAutoresizingMaskIntoConstraints = false

        let qrView = NSImageView(image: qrImage)
        qrView.imageScaling = .scaleProportionallyUpOrDown
        qrView.translatesAutoresizingMaskIntoConstraints = false
        qrSurface.addSubview(qrView)

        let urlLabel = NSTextField(wrappingLabelWithString: phoneURL.absoluteString)
        NativeDesign.applyBody(urlLabel)
        urlLabel.isSelectable = true
        urlLabel.alignment = .center

        let buttonRow = NSStackView()
        buttonRow.orientation = .horizontal
        buttonRow.alignment = .centerY
        buttonRow.spacing = 10

        let closeButton = NSButton(title: "Done", target: nil, action: nil)
        NativeDesign.styleButton(copyButton, kind: .primary)
        NativeDesign.styleButton(closeButton)

        buttonRow.addArrangedSubview(copyButton)
        buttonRow.addArrangedSubview(closeButton)

        root.addArrangedSubview(title)
        root.addArrangedSubview(subtitle)
        root.addArrangedSubview(qrSurface)
        root.addArrangedSubview(urlLabel)
        root.addArrangedSubview(buttonRow)

        NSLayoutConstraint.activate([
            root.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            root.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            root.topAnchor.constraint(equalTo: contentView.topAnchor),
            root.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            title.widthAnchor.constraint(equalTo: contentView.widthAnchor, constant: -48),
            subtitle.widthAnchor.constraint(equalTo: contentView.widthAnchor, constant: -48),
            qrSurface.widthAnchor.constraint(equalToConstant: 286),
            qrSurface.heightAnchor.constraint(equalToConstant: 286),
            qrView.centerXAnchor.constraint(equalTo: qrSurface.centerXAnchor),
            qrView.centerYAnchor.constraint(equalTo: qrSurface.centerYAnchor),
            qrView.widthAnchor.constraint(equalToConstant: 248),
            qrView.heightAnchor.constraint(equalToConstant: 248),
            urlLabel.widthAnchor.constraint(equalTo: contentView.widthAnchor, constant: -48),
        ])

        let window = NSWindow(
            contentRect: contentView.frame,
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "Aspi QR Code"
        window.contentView = contentView
        window.isReleasedWhenClosed = false
        window.center()
        super.init(window: window)

        copyButton.target = self
        copyButton.action = #selector(copyLink)
        closeButton.target = self
        closeButton.action = #selector(closeQRCodeWindow)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func copyLink() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(phoneURL.absoluteString, forType: .string)
        copyButton.title = "Copied"
        NativeDesign.styleButton(copyButton, kind: .primary)
    }

    @objc private func closeQRCodeWindow() {
        close()
    }
}

private final class NativeStatusViewController: NSViewController {
    private var bootState: RuntimeBootState
    private let section: NativeSettingsSection
    private var qrWindowController: NativeQRCodeWindowController?
    private let runtimeEndpointValue = NSTextField(wrappingLabelWithString: "")
    private let runtimePhoneValue = NSTextField(wrappingLabelWithString: "")
    private let runtimeLANAccessToggle = NSButton(checkboxWithTitle: "Allow access from devices on this network", target: nil, action: nil)
    private let runtimeShowQRButton = NSButton(title: "Show QR", target: nil, action: nil)
    private let runtimeNetworkStatusLabel = NSTextField(wrappingLabelWithString: "")
    private let localModelField = PaddedTextField()
    private let localServerField = PaddedTextField()
    private let localStatusLabel = NSTextField(wrappingLabelWithString: "Local Gemma is the default agent.")
    private let localRunnerLabel = NSTextField(labelWithString: "MLX-VLM")
    private let localLogView = NSTextView()
    private let localLogScroll = NSScrollView()
    private let localInstallButton = NSButton(title: "Set Up Local Model", target: nil, action: nil)
    private let localStartButton = NSButton(title: "Start / Download", target: nil, action: nil)
    private let localStopButton = NSButton(title: "Stop", target: nil, action: nil)
    private let localUninstallButton = NSButton(title: "Remove", target: nil, action: nil)
    private let speechOutputController = AgentSpeechOutputController()
    private let speechEnabledToggle = NSButton(checkboxWithTitle: "Read answers aloud", target: nil, action: nil)
    private let speechModelField = PaddedTextField()
    private let speechServerField = PaddedTextField()
    private let speechVoicePopUp = NSPopUpButton(frame: .zero, pullsDown: false)
    private let speechSpeedField = PaddedTextField()
    private let speechStatusLabel = NSTextField(wrappingLabelWithString: "")
    private let speechSaveButton = NSButton(title: "Save Voice", target: nil, action: nil)
    private let speechTestButton = NSButton(title: "Test Voice", target: nil, action: nil)
    private static let speechSpeedFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 2
        formatter.minimum = 0.5
        formatter.maximum = 2.0
        return formatter
    }()

    init(bootState: RuntimeBootState, section: NativeSettingsSection) {
        self.bootState = bootState
        self.section = section
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func loadView() {
        view = NativeDesign.makeRootView()

        let scrollView = NSScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        view.addSubview(scrollView)

        let contentView = NSView()
        contentView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.documentView = contentView

        let root = NSStackView()
        root.orientation = .vertical
        root.alignment = .width
        root.spacing = 18
        root.edgeInsets = NSEdgeInsets(top: 24, left: 24, bottom: 24, right: 24)
        root.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(root)

        let title = NSTextField(labelWithString: section.title)
        NativeDesign.applyTitle(title, size: 22)

        let permissions = RuntimePermissionsSnapshot.current().dto
        let instructions = RuntimePermissionInstructions.make(permissions: permissions, baseURL: bootState.baseURL)

        localModelField.stringValue = AgentSettingsStore.shared.localModelID
        localModelField.placeholderString = AgentSettingsStore.defaultLocalModelID
        NativeDesign.styleInput(localModelField)

        localServerField.stringValue = AgentSettingsStore.shared.localModelServerURL
        localServerField.placeholderString = AgentSettingsStore.defaultLocalModelServerURL
        NativeDesign.styleInput(localServerField)

        NativeDesign.applyBody(localStatusLabel)
        NativeDesign.applyLabel(localRunnerLabel, emphasized: true)

        localLogView.isEditable = false
        localLogView.isSelectable = true
        NativeDesign.styleTextView(localLogView)
        localLogView.font = NativeDesign.monoFont(size: 11)
        localLogScroll.hasVerticalScroller = true
        localLogScroll.autohidesScrollers = true
        NativeDesign.styleScrollView(localLogScroll, cornerRadius: 12)
        localLogScroll.documentView = localLogView
        localLogScroll.isHidden = true

        localInstallButton.target = self
        localInstallButton.action = #selector(installLocalModel)
        NativeDesign.styleButton(localInstallButton)

        localStartButton.target = self
        localStartButton.action = #selector(startLocalModel)
        NativeDesign.styleButton(localStartButton, kind: .primary)

        localStopButton.target = self
        localStopButton.action = #selector(stopLocalModel)
        NativeDesign.styleButton(localStopButton)

        localUninstallButton.target = self
        localUninstallButton.action = #selector(uninstallLocalModel)
        NativeDesign.styleButton(localUninstallButton)

        configureSpeechControls()

        runtimeEndpointValue.stringValue = bootState.baseURL.absoluteString
        NativeDesign.applyBody(runtimeEndpointValue)
        runtimeEndpointValue.isSelectable = true

        runtimePhoneValue.stringValue = phoneURLText()
        NativeDesign.applyBody(runtimePhoneValue)
        runtimePhoneValue.isSelectable = true

        runtimeLANAccessToggle.state = bootState.allowsLANAccess ? .on : .off
        runtimeLANAccessToggle.target = self
        runtimeLANAccessToggle.action = #selector(toggleRuntimeLANAccess)
        runtimeLANAccessToggle.font = NativeDesign.bodyFont(size: 13, weight: .semibold)
        runtimeLANAccessToggle.contentTintColor = NativeDesign.accent

        runtimeShowQRButton.target = self
        runtimeShowQRButton.action = #selector(showPhoneQRCode)
        NativeDesign.styleButton(runtimeShowQRButton)

        NativeDesign.applyBody(runtimeNetworkStatusLabel)
        runtimeNetworkStatusLabel.stringValue = runtimeNetworkStatusText()

        let contentViews = makeContentViews(
            permissions: permissions,
            permissionSummary: instructions.summary.replacingOccurrences(of: "Runtime is", with: "Aspi is")
        )

        root.addArrangedSubview(title)
        contentViews.forEach { root.addArrangedSubview($0) }
        root.addArrangedSubview(NSView())

        var constraints = [
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            contentView.leadingAnchor.constraint(equalTo: scrollView.contentView.leadingAnchor),
            contentView.trailingAnchor.constraint(equalTo: scrollView.contentView.trailingAnchor),
            contentView.topAnchor.constraint(equalTo: scrollView.contentView.topAnchor),
            contentView.widthAnchor.constraint(equalTo: scrollView.contentView.widthAnchor),
            root.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            root.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            root.topAnchor.constraint(equalTo: contentView.topAnchor),
            root.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            title.widthAnchor.constraint(equalTo: contentView.widthAnchor, constant: -56),
        ]
        constraints.append(contentsOf: contentViews.map {
            $0.widthAnchor.constraint(equalTo: contentView.widthAnchor, constant: -56)
        })
        NSLayoutConstraint.activate(constraints)

        if section == .agentModes {
            refreshLocalModelStatus()
        }
    }

    private func makeContentViews(permissions: RuntimePermissionsDTO, permissionSummary: String) -> [NSView] {
        switch section {
        case .localAPI:
            return [makeRuntimeCard()]
        case .permissions:
            let summary = NSTextField(wrappingLabelWithString: permissionSummary)
            NativeDesign.applyBody(summary)
            return [makePermissionsCard(permissions: permissions), summary]
        case .agentModes:
            return [makeAgentCard()]
        case .voiceOutput:
            return [makeSpeechCard()]
        }
    }

    private func makeRuntimeCard() -> NSView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .width
        stack.spacing = 11

        let endpointRow = makeInfoRow(label: "Mac", valueField: runtimeEndpointValue, symbolName: "desktopcomputer")
        let phoneRow = makeInfoRow(label: "Phone", valueField: runtimePhoneValue, symbolName: "iphone")
        let manifestRow = makeInfoRow(label: "Manifest", value: bootState.manifestPath, symbolName: "doc.text")

        let toggleRow = NSStackView()
        toggleRow.orientation = .horizontal
        toggleRow.alignment = .centerY
        toggleRow.spacing = 10
        toggleRow.addArrangedSubview(runtimeLANAccessToggle)
        toggleRow.addArrangedSubview(runtimeShowQRButton)
        toggleRow.addArrangedSubview(NSView())

        stack.addArrangedSubview(endpointRow)
        stack.addArrangedSubview(phoneRow)
        stack.addArrangedSubview(manifestRow)
        stack.addArrangedSubview(toggleRow)
        stack.addArrangedSubview(runtimeNetworkStatusLabel)
        return makeSettingsCard(contentView: stack)
    }

    private func updateRuntimeNetworkFields() {
        runtimeEndpointValue.stringValue = bootState.baseURL.absoluteString
        runtimePhoneValue.stringValue = phoneURLText()
        runtimeLANAccessToggle.state = bootState.allowsLANAccess ? .on : .off
        runtimeNetworkStatusLabel.stringValue = runtimeNetworkStatusText()
    }

    private func phoneURLText() -> String {
        if let phoneURL = phoneControlURL() {
            return phoneURL.absoluteString
        }
        return "Turn on LAN access to show a phone URL."
    }

    private func phoneControlURL() -> URL? {
        bootState.lanURL?.appendingPathComponent("control")
    }

    private func runtimeNetworkStatusText() -> String {
        if bootState.allowsLANAccess {
            if let phoneURL = phoneControlURL() {
                return "Open \(phoneURL.absoluteString) on a phone connected to the same Wi-Fi."
            }
            return "LAN access is on, but Aspi could not find this Mac's network IP."
        }
        return "LAN access is off. The API only accepts connections from this Mac."
    }

    @objc private func showPhoneQRCode() {
        guard bootState.allowsLANAccess else {
            let alert = NSAlert()
            alert.messageText = "Turn on LAN access first"
            alert.informativeText = "Aspi needs network access enabled before your phone can open the control screen."
            alert.addButton(withTitle: "Turn On LAN Access")
            alert.addButton(withTitle: "Cancel")
            if alert.runModal() == .alertFirstButtonReturn {
                enableRuntimeLANAccessAndShowQRCode()
            }
            return
        }

        guard let phoneURL = phoneControlURL() else {
            let alert = NSAlert()
            alert.messageText = "Phone URL unavailable"
            alert.informativeText = "LAN access is on, but Aspi could not find this Mac's network IP."
            alert.addButton(withTitle: "OK")
            alert.runModal()
            return
        }

        guard let qrImage = makeQRCodeImage(for: phoneURL.absoluteString) else {
            let alert = NSAlert()
            alert.messageText = "Could not create QR code"
            alert.informativeText = "Open \(phoneURL.absoluteString) on your phone instead."
            alert.addButton(withTitle: "OK")
            alert.runModal()
            return
        }

        let qrWindowController = NativeQRCodeWindowController(phoneURL: phoneURL, qrImage: qrImage)
        self.qrWindowController = qrWindowController
        qrWindowController.showWindow(self)
        qrWindowController.window?.makeKeyAndOrderFront(self)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func makeQRCodeImage(for value: String, size: CGFloat = 248) -> NSImage? {
        guard let data = value.data(using: .utf8),
              let filter = CIFilter(name: "CIQRCodeGenerator") else {
            return nil
        }
        filter.setValue(data, forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        guard let outputImage = filter.outputImage else {
            return nil
        }

        let scale = size / outputImage.extent.width
        let scaledImage = outputImage.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        guard let cgImage = CIContext().createCGImage(scaledImage, from: scaledImage.extent) else {
            return nil
        }
        return NSImage(cgImage: cgImage, size: NSSize(width: size, height: size))
    }

    private func enableRuntimeLANAccessAndShowQRCode() {
        runtimeLANAccessToggle.state = .on
        runtimeLANAccessToggle.isEnabled = false
        runtimeShowQRButton.isEnabled = false
        runtimeNetworkStatusLabel.stringValue = "Turning on LAN access..."

        Task.detached {
            do {
                let updatedState = try await RuntimeBootstrap.shared.setLANAccessAllowed(true)
                await MainActor.run {
                    self.bootState = updatedState
                    self.runtimeLANAccessToggle.isEnabled = true
                    self.runtimeShowQRButton.isEnabled = true
                    self.updateRuntimeNetworkFields()
                    self.showPhoneQRCode()
                }
            } catch {
                await MainActor.run {
                    self.runtimeLANAccessToggle.isEnabled = true
                    self.runtimeShowQRButton.isEnabled = true
                    self.runtimeLANAccessToggle.state = self.bootState.allowsLANAccess ? .on : .off
                    self.runtimeNetworkStatusLabel.stringValue = "Could not turn on LAN access: \(error.localizedDescription)"
                }
            }
        }
    }

    private func configureSpeechControls() {
        let settings = AgentSpeechSettingsStore.shared
        speechEnabledToggle.state = settings.enabled ? .on : .off
        speechEnabledToggle.target = self
        speechEnabledToggle.action = #selector(toggleSpeechOutput)
        speechEnabledToggle.font = NativeDesign.bodyFont(size: 13, weight: .semibold)
        speechEnabledToggle.contentTintColor = NativeDesign.accent

        speechModelField.stringValue = settings.modelID
        speechModelField.placeholderString = AgentSpeechSettingsStore.defaultModelID
        NativeDesign.styleInput(speechModelField)

        speechServerField.stringValue = settings.serverURL
        speechServerField.placeholderString = AgentSpeechSettingsStore.defaultServerURL
        NativeDesign.styleInput(speechServerField)

        configureSpeechVoicePopUp(selectedVoice: settings.voice)
        speechVoicePopUp.target = self
        speechVoicePopUp.action = #selector(speechVoiceSelectionChanged)
        NativeDesign.stylePopUpButton(speechVoicePopUp)

        speechSpeedField.stringValue = Self.speechSpeedFormatter.string(from: NSNumber(value: settings.speed)) ?? "\(settings.speed)"
        speechSpeedField.placeholderString = "\(AgentSpeechSettingsStore.defaultSpeed)"
        NativeDesign.styleInput(speechSpeedField)

        NativeDesign.applyBody(speechStatusLabel)

        speechSaveButton.target = self
        speechSaveButton.action = #selector(saveSpeechSettings)
        NativeDesign.styleButton(speechSaveButton, kind: .primary)

        speechTestButton.target = self
        speechTestButton.action = #selector(testSpeechOutput)
        NativeDesign.styleButton(speechTestButton)

        updateSpeechControls()
    }

    private func configureSpeechVoicePopUp(selectedVoice: String) {
        speechVoicePopUp.removeAllItems()
        AgentSpeechSettingsStore.voiceOptions.forEach { option in
            speechVoicePopUp.addItem(withTitle: option.displayName)
            speechVoicePopUp.lastItem?.representedObject = option.id
        }

        if speechVoicePopUp.itemArray.contains(where: { ($0.representedObject as? String) == selectedVoice }) == false {
            speechVoicePopUp.addItem(withTitle: selectedVoice)
            speechVoicePopUp.lastItem?.representedObject = selectedVoice
        }

        selectSpeechVoice(selectedVoice)
    }

    private func selectSpeechVoice(_ voice: String) {
        guard let item = speechVoicePopUp.itemArray.first(where: { ($0.representedObject as? String) == voice }) else {
            speechVoicePopUp.selectItem(at: 0)
            return
        }
        speechVoicePopUp.select(item)
    }

    private var selectedSpeechVoiceID: String {
        (speechVoicePopUp.selectedItem?.representedObject as? String) ?? AgentSpeechSettingsStore.defaultVoice
    }

    @objc private func toggleSpeechOutput() {
        persistSpeechFields()
        updateSpeechControls()
    }

    @objc private func speechVoiceSelectionChanged() {
        AgentSpeechSettingsStore.shared.setVoice(selectedSpeechVoiceID)
        speechStatusLabel.stringValue = "Voice set to \(selectedSpeechVoiceID)."
        updateSpeechControls()
    }

    @objc private func saveSpeechSettings() {
        persistSpeechFields()
        speechStatusLabel.stringValue = speechEnabledToggle.state == .on
            ? "Voice output is on. Aspi will read answer bubbles aloud."
            : "Voice output is off."
        updateSpeechControls()
    }

    @objc private func testSpeechOutput() {
        persistSpeechFields()
        updateSpeechControls()
        guard AgentSpeechSettingsStore.shared.enabled else {
            speechStatusLabel.stringValue = "Turn on voice output before testing."
            return
        }
        speechStatusLabel.stringValue = "Playing a short voice test..."
        speechOutputController.speak("Aspi voice output is ready.")
    }

    private func persistSpeechFields() {
        let store = AgentSpeechSettingsStore.shared
        store.setEnabled(speechEnabledToggle.state == .on)
        store.setModelID(speechModelField.stringValue)
        store.setServerURL(speechServerField.stringValue)
        store.setVoice(selectedSpeechVoiceID)
        store.setSpeed(Double(speechSpeedField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)) ?? AgentSpeechSettingsStore.defaultSpeed)
        speechModelField.stringValue = store.modelID
        speechServerField.stringValue = store.serverURL
        selectSpeechVoice(store.voice)
        speechSpeedField.stringValue = Self.speechSpeedFormatter.string(from: NSNumber(value: store.speed)) ?? "\(store.speed)"
    }

    private func updateSpeechControls() {
        let enabled = speechEnabledToggle.state == .on
        NativeDesign.setButtonEnabledAppearance(speechSaveButton, enabled: true, kind: .primary)
        NativeDesign.setButtonEnabledAppearance(speechTestButton, enabled: enabled)
        speechModelField.isEnabled = enabled
        speechServerField.isEnabled = enabled
        speechVoicePopUp.isEnabled = enabled
        speechSpeedField.isEnabled = enabled
        if speechStatusLabel.stringValue.isEmpty {
            speechStatusLabel.stringValue = enabled
                ? "Voice output is on. Local Kokoro/MLX is used when available, with macOS speech as fallback."
                : "Voice output is off."
        }
    }

    private func makeAgentCard() -> NSView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .width
        stack.spacing = 12

        let localHelp = NSTextField(wrappingLabelWithString: "When on, default commands use a local MLX server. Set Up Local Model downloads a private Python runtime when needed, installs the MLX runner, and keeps everything under Application Support.")
        NativeDesign.applyBody(localHelp)

        let modelRow = makeEditableInfoRow(label: "Model", field: localModelField, symbolName: "cpu")
        let serverRow = makeEditableInfoRow(label: "Server", field: localServerField, symbolName: "server.rack")
        let runnerRow = makeInfoRow(label: "Runner", valueField: localRunnerLabel, symbolName: "shippingbox")

        let localButtons = NSStackView()
        localButtons.orientation = .horizontal
        localButtons.alignment = .centerY
        localButtons.spacing = 10
        localButtons.addArrangedSubview(localInstallButton)
        localButtons.addArrangedSubview(localStartButton)
        localButtons.addArrangedSubview(localStopButton)
        localButtons.addArrangedSubview(localUninstallButton)
        localButtons.addArrangedSubview(NSView())

        stack.addArrangedSubview(modelRow)
        stack.addArrangedSubview(serverRow)
        stack.addArrangedSubview(runnerRow)
        stack.addArrangedSubview(localButtons)
        stack.addArrangedSubview(localStatusLabel)
        stack.addArrangedSubview(localLogScroll)
        stack.addArrangedSubview(localHelp)

        localLogScroll.heightAnchor.constraint(equalToConstant: 112).isActive = true
        return makeSettingsCard(contentView: stack)
    }

    private func makeSpeechCard() -> NSView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .width
        stack.spacing = 12

        let modelRow = makeEditableInfoRow(label: "TTS Model", field: speechModelField, symbolName: "waveform")
        let serverRow = makeEditableInfoRow(label: "TTS Server", field: speechServerField, symbolName: "server.rack")
        let voiceRow = makePopUpInfoRow(label: "Voice", popUp: speechVoicePopUp, symbolName: "person.wave.2")
        let speedRow = makeEditableInfoRow(label: "Speed", field: speechSpeedField, symbolName: "speedometer")

        let buttonRow = NSStackView()
        buttonRow.orientation = .horizontal
        buttonRow.alignment = .centerY
        buttonRow.spacing = 10
        buttonRow.addArrangedSubview(speechEnabledToggle)
        buttonRow.addArrangedSubview(speechSaveButton)
        buttonRow.addArrangedSubview(speechTestButton)
        buttonRow.addArrangedSubview(NSView())

        stack.addArrangedSubview(buttonRow)
        stack.addArrangedSubview(modelRow)
        stack.addArrangedSubview(serverRow)
        stack.addArrangedSubview(voiceRow)
        stack.addArrangedSubview(speedRow)
        stack.addArrangedSubview(speechStatusLabel)

        return makeSettingsCard(contentView: stack)
    }

    private func makePermissionsCard(permissions: RuntimePermissionsDTO) -> NSView {
        makeRowsCard(rows: [
            ("Accessibility", permissions.accessibility.granted ? "Granted" : "Missing", "accessibility"),
            ("Screen Recording", permissions.screenRecording.granted ? "Granted" : "Missing", "record.circle"),
        ])
    }

    private func makeRowsCard(rows: [(String, String, String)]) -> NSView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .width
        stack.spacing = 10

        for row in rows {
            let infoRow = makeInfoRow(label: row.0, value: row.1, symbolName: row.2)
            stack.addArrangedSubview(infoRow)
        }

        return makeSettingsCard(contentView: stack)
    }

    private func makeSettingsCard(contentView: NSView) -> NSView {
        let card = NSView()
        NativeDesign.applyCard(to: card)

        contentView.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(contentView)

        NSLayoutConstraint.activate([
            contentView.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            contentView.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),
            contentView.topAnchor.constraint(equalTo: card.topAnchor, constant: 14),
            contentView.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -14),
        ])
        return card
    }

    private func makeSettingsIcon(symbolName: String, highlighted: Bool = false) -> NSImageView {
        let icon = NSImageView()
        icon.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)
        icon.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: highlighted ? 13 : 12, weight: .semibold)
        icon.contentTintColor = highlighted ? NativeDesign.accent : NativeDesign.textSecondary
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.widthAnchor.constraint(equalToConstant: 18).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 18).isActive = true
        return icon
    }

    private func makeInfoRow(label: String, value: String, symbolName: String? = nil) -> NSView {
        let valueField = NSTextField(wrappingLabelWithString: value)
        NativeDesign.applyBody(valueField)
        valueField.isSelectable = true
        valueField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return makeInfoRow(label: label, valueField: valueField, symbolName: symbolName)
    }

    private func makeInfoRow(label: String, valueField: NSTextField, symbolName: String? = nil) -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.alignment = .firstBaseline
        row.spacing = 10

        if let symbolName {
            row.addArrangedSubview(makeSettingsIcon(symbolName: symbolName))
        }

        let key = NSTextField(labelWithString: label)
        NativeDesign.applyLabel(key)
        key.widthAnchor.constraint(equalToConstant: 104).isActive = true

        valueField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        row.addArrangedSubview(key)
        row.addArrangedSubview(valueField)
        return row
    }

    private func makeEditableInfoRow(label: String, field: NSTextField, symbolName: String? = nil) -> NSView {
        let row = NSStackView()
        row.orientation = .vertical
        row.alignment = .width
        row.spacing = 7

        let keyRow = NSStackView()
        keyRow.orientation = .horizontal
        keyRow.alignment = .centerY
        keyRow.spacing = 8

        if let symbolName {
            keyRow.addArrangedSubview(makeSettingsIcon(symbolName: symbolName))
        }

        let key = NSTextField(labelWithString: label)
        NativeDesign.applyLabel(key)
        keyRow.addArrangedSubview(key)
        keyRow.addArrangedSubview(NSView())

        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        row.addArrangedSubview(keyRow)
        row.addArrangedSubview(field)
        keyRow.widthAnchor.constraint(equalTo: row.widthAnchor).isActive = true
        field.widthAnchor.constraint(equalTo: row.widthAnchor).isActive = true
        return row
    }

    private func makePopUpInfoRow(label: String, popUp: NSPopUpButton, symbolName: String? = nil) -> NSView {
        let row = NSStackView()
        row.orientation = .vertical
        row.alignment = .width
        row.spacing = 7

        let keyRow = NSStackView()
        keyRow.orientation = .horizontal
        keyRow.alignment = .centerY
        keyRow.spacing = 8

        if let symbolName {
            keyRow.addArrangedSubview(makeSettingsIcon(symbolName: symbolName))
        }

        let key = NSTextField(labelWithString: label)
        NativeDesign.applyLabel(key)
        keyRow.addArrangedSubview(key)
        keyRow.addArrangedSubview(NSView())

        popUp.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        row.addArrangedSubview(keyRow)
        row.addArrangedSubview(popUp)
        keyRow.widthAnchor.constraint(equalTo: row.widthAnchor).isActive = true
        popUp.widthAnchor.constraint(equalTo: row.widthAnchor).isActive = true
        return row
    }

    @objc private func toggleRuntimeLANAccess() {
        let allowed = runtimeLANAccessToggle.state == .on
        runtimeLANAccessToggle.isEnabled = false
        runtimeShowQRButton.isEnabled = false
        runtimeNetworkStatusLabel.stringValue = allowed
            ? "Turning on LAN access..."
            : "Turning off LAN access..."

        Task.detached {
            do {
                let updatedState = try await RuntimeBootstrap.shared.setLANAccessAllowed(allowed)
                await MainActor.run {
                    self.bootState = updatedState
                    self.runtimeLANAccessToggle.isEnabled = true
                    self.runtimeShowQRButton.isEnabled = true
                    self.updateRuntimeNetworkFields()
                }
            } catch {
                await MainActor.run {
                    self.runtimeLANAccessToggle.isEnabled = true
                    self.runtimeShowQRButton.isEnabled = true
                    self.runtimeLANAccessToggle.state = self.bootState.allowsLANAccess ? .on : .off
                    self.runtimeNetworkStatusLabel.stringValue = "Could not update LAN access: \(error.localizedDescription)"
                }
            }
        }
    }

    @objc private func installLocalModel() {
        persistLocalModelFields()
        AgentSettingsStore.shared.setLocalModelEnabled(true)
        setLocalModelControlsEnabled(false)
        localStatusLabel.stringValue = "Setting up the local model runtime. Aspi may download private Python and MLX packages..."
        localLogView.string = ""
        localLogScroll.isHidden = true

        DispatchQueue.global(qos: .userInitiated).async {
            let status = LocalModelRuntime.shared.install(configuration: AgentSettingsStore.shared.localModelConfiguration())
            DispatchQueue.main.async {
                self.setLocalModelControlsEnabled(true)
                self.apply(localModelStatus: status)
                NotificationCenter.default.post(name: .nativeAgentSettingsChanged, object: self)
            }
        }
    }

    @objc private func startLocalModel() {
        persistLocalModelFields()
        AgentSettingsStore.shared.setLocalModelEnabled(true)
        setLocalModelControlsEnabled(false)
        localStatusLabel.stringValue = "Starting Local Gemma/MLX. The first run may download the model..."
        localLogView.string = ""
        localLogScroll.isHidden = true

        DispatchQueue.global(qos: .userInitiated).async {
            let status = LocalModelRuntime.shared.start(configuration: AgentSettingsStore.shared.localModelConfiguration())
            DispatchQueue.main.async {
                self.setLocalModelControlsEnabled(true)
                self.apply(localModelStatus: status)
                NotificationCenter.default.post(name: .nativeAgentSettingsChanged, object: self)
            }
        }
    }

    @objc private func stopLocalModel() {
        persistLocalModelFields()
        setLocalModelControlsEnabled(false)
        DispatchQueue.global(qos: .userInitiated).async {
            let status = LocalModelRuntime.shared.stop(configuration: AgentSettingsStore.shared.localModelConfiguration())
            DispatchQueue.main.async {
                self.setLocalModelControlsEnabled(true)
                self.apply(localModelStatus: status)
                NotificationCenter.default.post(name: .nativeAgentSettingsChanged, object: self)
            }
        }
    }

    @objc private func uninstallLocalModel() {
        persistLocalModelFields()

        let alert = NSAlert()
        alert.messageText = "Remove local model runtime?"
        alert.informativeText = "Aspi will remove its local MLX runtime and cached model files from Application Support. You can set it up again later from Agent Modes."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Remove")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        setLocalModelControlsEnabled(false)
        localStatusLabel.stringValue = "Removing local model runtime..."
        localLogView.string = ""
        localLogScroll.isHidden = true

        DispatchQueue.global(qos: .userInitiated).async {
            let status = LocalModelRuntime.shared.uninstall(configuration: AgentSettingsStore.shared.localModelConfiguration())
            DispatchQueue.main.async {
                self.setLocalModelControlsEnabled(true)
                self.apply(localModelStatus: status)
                NotificationCenter.default.post(name: .nativeAgentSettingsChanged, object: self)
            }
        }
    }

    private func refreshLocalModelStatus() {
        DispatchQueue.global(qos: .userInitiated).async {
            let status = LocalModelRuntime.shared.status(configuration: AgentSettingsStore.shared.localModelConfiguration())
            DispatchQueue.main.async {
                self.apply(localModelStatus: status)
            }
        }
    }

    private func apply(localModelStatus status: LocalModelStatusResponse) {
        localRunnerLabel.stringValue = status.runner == .mlxVLM ? "MLX-VLM" : "MLX-LM"
        var pieces = [status.summary].filter { $0.isEmpty == false }
        if let recovery = status.recovery.first, recovery.isEmpty == false {
            pieces.append(recovery)
        }
        localStatusLabel.stringValue = pieces.joined(separator: " ")
        let notes = status.notes
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { note in
                note.isEmpty == false && note.hasPrefix("Aspi will send planner prompts only") == false
            }
            .joined(separator: "\n\n")
        localLogView.string = notes
        localLogScroll.isHidden = notes.isEmpty
        localInstallButton.title = status.installed ? "Installed" : "Set Up Local Model"
        localStartButton.title = status.installed ? "Start" : "Start / Download"
        NativeDesign.setButtonEnabledAppearance(localInstallButton, enabled: status.installed == false && status.processRunning == false)
        NativeDesign.setButtonEnabledAppearance(
            localStartButton,
            enabled: status.installed && status.enabled && status.ready == false && status.processRunning == false,
            kind: .primary
        )
        NativeDesign.setButtonEnabledAppearance(localStopButton, enabled: status.processRunning)
        NativeDesign.setButtonEnabledAppearance(localUninstallButton, enabled: status.installed && status.processRunning == false)
    }

    private func setLocalModelControlsEnabled(_ enabled: Bool) {
        NativeDesign.setButtonEnabledAppearance(localInstallButton, enabled: enabled)
        NativeDesign.setButtonEnabledAppearance(localStartButton, enabled: enabled, kind: .primary)
        NativeDesign.setButtonEnabledAppearance(localStopButton, enabled: false)
        NativeDesign.setButtonEnabledAppearance(localUninstallButton, enabled: false)
        localModelField.isEnabled = enabled
        localServerField.isEnabled = enabled
    }

    private func persistLocalModelFields() {
        AgentSettingsStore.shared.setLocalModelID(localModelField.stringValue)
        AgentSettingsStore.shared.setLocalModelServerURL(localServerField.stringValue)
    }

}
