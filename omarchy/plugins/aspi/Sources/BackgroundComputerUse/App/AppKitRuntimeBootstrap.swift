import AppKit
import Dispatch

enum AppKitRuntimeBootstrap {
    @MainActor
    private static var controlWindowController: NativeControlWindowController?

    static func startIfNeeded() {
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                bootstrap()
            }
            return
        }

        DispatchQueue.main.sync { @MainActor in
            bootstrap()
        }
    }

    @MainActor
    private static func bootstrap() {
        _ = NSApplication.shared
        NSApplication.shared.setActivationPolicy(.regular)
        configureMainMenu()
        CursorRuntime.startIfNeeded()
        MiniAgentCommandHotkeyController.shared.start()
    }

    static func showControlWindow(bootState: RuntimeBootState) {
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                presentControlWindow(bootState: bootState)
            }
            return
        }

        DispatchQueue.main.sync { @MainActor in
            presentControlWindow(bootState: bootState)
        }
    }

    @MainActor
    private static func presentControlWindow(bootState: RuntimeBootState) {
        if controlWindowController == nil {
            controlWindowController = NativeControlWindowController(bootState: bootState)
        }
        controlWindowController?.present()
    }

    @MainActor
    static func reopenControlWindow() {
        controlWindowController?.present()
    }

    static func runEventLoop() {
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                NSApplication.shared.run()
            }
            return
        }

        DispatchQueue.main.sync { @MainActor in
            NSApplication.shared.run()
        }
    }

    @MainActor
    private static func configureMainMenu() {
        guard NSApplication.shared.mainMenu == nil else { return }

        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu(title: AppBranding.name)
        appMenu.addItem(
            NSMenuItem(
                title: "About \(AppBranding.name)",
                action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
                keyEquivalent: ""
            )
        )
        appMenu.items.last?.target = NSApplication.shared
        appMenu.addItem(.separator())
        appMenu.addItem(
            NSMenuItem(
                title: "Voice Output...",
                action: #selector(NativeMainMenuTarget.showVoiceOutput(_:)),
                keyEquivalent: ","
            )
        )
        appMenu.items.last?.target = NativeMainMenuTarget.shared
        appMenu.addItem(.separator())
        let microphoneItem = NSMenuItem(
            title: "Listen for Agent Commands",
            action: #selector(NativeAgentMicrophoneMenuTarget.toggleMicrophone(_:)),
            keyEquivalent: ""
        )
        microphoneItem.target = NativeAgentMicrophoneMenuTarget.shared
        microphoneItem.state = NativeAgentMicrophoneState.shared.isEnabled ? .on : .off
        NativeAgentMicrophoneMenuTarget.shared.menuItem = microphoneItem
        appMenu.addItem(microphoneItem)
        appMenu.addItem(
            NSMenuItem(
                title: "Mini Agent Command (Control-Option)",
                action: #selector(MiniAgentCommandMenuTarget.showMiniCommand(_:)),
                keyEquivalent: ""
            )
        )
        appMenu.items.last?.target = MiniAgentCommandMenuTarget.shared
        appMenu.addItem(.separator())

        let servicesMenu = NSMenu(title: "Services")
        let servicesItem = NSMenuItem(title: "Services", action: nil, keyEquivalent: "")
        servicesItem.submenu = servicesMenu
        appMenu.addItem(servicesItem)
        NSApplication.shared.servicesMenu = servicesMenu
        appMenu.addItem(.separator())
        appMenu.addItem(
            NSMenuItem(
                title: "Hide \(AppBranding.name)",
                action: #selector(NSApplication.hide(_:)),
                keyEquivalent: "h"
            )
        )
        appMenu.items.last?.target = NSApplication.shared
        let hideOthersItem = NSMenuItem(
            title: "Hide Others",
            action: #selector(NSApplication.hideOtherApplications(_:)),
            keyEquivalent: "h"
        )
        hideOthersItem.keyEquivalentModifierMask = [.command, .option]
        hideOthersItem.target = NSApplication.shared
        appMenu.addItem(hideOthersItem)
        appMenu.addItem(
            NSMenuItem(
                title: "Show All",
                action: #selector(NSApplication.unhideAllApplications(_:)),
                keyEquivalent: ""
            )
        )
        appMenu.items.last?.target = NSApplication.shared
        appMenu.addItem(.separator())
        appMenu.addItem(
            NSMenuItem(
                title: "Quit \(AppBranding.name)",
                action: #selector(NSApplication.terminate(_:)),
                keyEquivalent: "q"
            )
        )
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(
            NSMenuItem(
                title: "Undo",
                action: Selector(("undo:")),
                keyEquivalent: "z"
            )
        )
        let redoItem = NSMenuItem(
            title: "Redo",
            action: Selector(("redo:")),
            keyEquivalent: "z"
        )
        redoItem.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(redoItem)
        editMenu.addItem(.separator())
        editMenu.addItem(
            NSMenuItem(
                title: "Cut",
                action: #selector(NSText.cut(_:)),
                keyEquivalent: "x"
            )
        )
        editMenu.addItem(
            NSMenuItem(
                title: "Copy",
                action: #selector(NSText.copy(_:)),
                keyEquivalent: "c"
            )
        )
        editMenu.addItem(
            NSMenuItem(
                title: "Paste",
                action: #selector(NSText.paste(_:)),
                keyEquivalent: "v"
            )
        )
        editMenu.addItem(.separator())
        editMenu.addItem(
            NSMenuItem(
                title: "Select All",
                action: #selector(NSText.selectAll(_:)),
                keyEquivalent: "a"
            )
        )
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        let viewMenuItem = NSMenuItem()
        let viewMenu = NSMenu(title: "View")
        viewMenu.addItem(
            NSMenuItem(
                title: "Show Agent",
                action: #selector(NativeMainMenuTarget.showAgent(_:)),
                keyEquivalent: "1"
            )
        )
        viewMenu.items.last?.target = NativeMainMenuTarget.shared
        viewMenu.addItem(
            NSMenuItem(
                title: "Show Local API",
                action: #selector(NativeMainMenuTarget.showLocalAPI(_:)),
                keyEquivalent: "2"
            )
        )
        viewMenu.items.last?.target = NativeMainMenuTarget.shared
        viewMenu.addItem(
            NSMenuItem(
                title: "Show Permissions",
                action: #selector(NativeMainMenuTarget.showPermissions(_:)),
                keyEquivalent: "3"
            )
        )
        viewMenu.items.last?.target = NativeMainMenuTarget.shared
        viewMenu.addItem(
            NSMenuItem(
                title: "Show Agent Modes",
                action: #selector(NativeMainMenuTarget.showAgentModes(_:)),
                keyEquivalent: "4"
            )
        )
        viewMenu.items.last?.target = NativeMainMenuTarget.shared
        viewMenu.addItem(
            NSMenuItem(
                title: "Show Voice Output",
                action: #selector(NativeMainMenuTarget.showVoiceOutput(_:)),
                keyEquivalent: "5"
            )
        )
        viewMenu.items.last?.target = NativeMainMenuTarget.shared
        viewMenu.addItem(.separator())
        viewMenu.addItem(
            NSMenuItem(
                title: "Toggle Sidebar",
                action: #selector(NSSplitViewController.toggleSidebar(_:)),
                keyEquivalent: ""
            )
        )
        viewMenuItem.submenu = viewMenu
        mainMenu.addItem(viewMenuItem)

        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(
            NSMenuItem(
                title: "Close Window",
                action: #selector(NSWindow.performClose(_:)),
                keyEquivalent: "w"
            )
        )
        windowMenu.addItem(
            NSMenuItem(
                title: "Minimize",
                action: #selector(NSWindow.performMiniaturize(_:)),
                keyEquivalent: "m"
            )
        )
        windowMenu.addItem(
            NSMenuItem(
                title: "Zoom",
                action: #selector(NSWindow.performZoom(_:)),
                keyEquivalent: ""
            )
        )
        windowMenu.addItem(.separator())
        windowMenu.addItem(
            NSMenuItem(
                title: "Bring All to Front",
                action: #selector(NSApplication.arrangeInFront(_:)),
                keyEquivalent: ""
            )
        )
        windowMenu.items.last?.target = NSApplication.shared
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)
        NSApplication.shared.windowsMenu = windowMenu

        let helpMenuItem = NSMenuItem()
        let helpMenu = NSMenu(title: "Help")
        helpMenu.addItem(
            NSMenuItem(
                title: "\(AppBranding.name) Help",
                action: #selector(NativeMainMenuTarget.showHelp(_:)),
                keyEquivalent: "?"
            )
        )
        helpMenu.items.last?.target = NativeMainMenuTarget.shared
        helpMenuItem.submenu = helpMenu
        mainMenu.addItem(helpMenuItem)
        NSApplication.shared.helpMenu = helpMenu

        NSApplication.shared.mainMenu = mainMenu
    }
}

@MainActor
final class NativeMainMenuTarget: NSObject {
    static let shared = NativeMainMenuTarget()

    private override init() {
        super.init()
    }

    @objc func showAgent(_ sender: Any?) {
        show(destination: "agent")
    }

    @objc func showLocalAPI(_ sender: Any?) {
        show(destination: "localAPI")
    }

    @objc func showPermissions(_ sender: Any?) {
        show(destination: "permissions")
    }

    @objc func showAgentModes(_ sender: Any?) {
        show(destination: "agentModes")
    }

    @objc func showVoiceOutput(_ sender: Any?) {
        show(destination: "voiceOutput")
    }

    @objc func showHelp(_ sender: Any?) {
        show(destination: "permissions")
    }

    private func show(destination: String) {
        AppKitRuntimeBootstrap.reopenControlWindow()
        NotificationCenter.default.post(
            name: .nativeControlDestinationRequested,
            object: self,
            userInfo: [NativeControlDestinationUserInfo.destination: destination]
        )
    }
}

@MainActor
final class NativeAgentMicrophoneMenuTarget: NSObject {
    static let shared = NativeAgentMicrophoneMenuTarget()

    weak var menuItem: NSMenuItem? {
        didSet {
            updateMenuState()
        }
    }

    private override init() {
        super.init()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(stateChanged),
            name: .nativeAgentMicrophoneStateChanged,
            object: nil
        )
    }

    @objc func toggleMicrophone(_ sender: NSMenuItem) {
        NativeAgentMicrophoneState.shared.toggle()
        sender.state = NativeAgentMicrophoneState.shared.isEnabled ? .on : .off
    }

    @objc private func stateChanged() {
        updateMenuState()
    }

    private func updateMenuState() {
        menuItem?.state = NativeAgentMicrophoneState.shared.isEnabled ? .on : .off
    }
}
