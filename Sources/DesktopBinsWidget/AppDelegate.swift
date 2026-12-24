import AppKit

/// Quits Desktop Bins Widget without asking: for quitting itself (installing an update, ending a test).
@MainActor
enum QuitConfirmation {
    private(set) static var confirmed = false

    static func quitNow() {
        confirmed = true
        NSApp.terminate(nil)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var store: BinStore!
    private var panelController: BinPanelController!
    private var statusItemController: StatusItemController!

    func applicationDidFinishLaunching(_ notification: Notification) {
        AppPresence.followWindows()
        #if DEBUG
        // A test run of the agent CLI (APP_STORE): its own bins, folders and settings, and the
        // agent socket. Nothing else starts: no panels on screen, menu bar item, Dock icon,
        // ToolHUD menu hub, settings sync or updater.
        if AgentSocket.isTestRun {
            NSApp.setActivationPolicy(.prohibited)
            store = BinStore()
            panelController = BinPanelController(store: store, showsWindows: false)
            AgentApp.store = store
            AgentApp.panels = panelController
            AgentSocket.listen { AgentRouter.handle($0) }
            return
        }
        #endif
        // Before anything saves a setting: an empty domain means a brand-new install.
        let newInstall = SettingsSync.domainIsEmpty()
        // A menu bar app; it has a Dock icon only if the user turned one on.
        NSApp.setActivationPolicy(AppPresence.showInDock ? .regular : .accessory)
        AppAppearance.start()
        let mainMenu = AppPresence.mainMenu(appName: "Desktop Bins Widget", settingsTitle: "Settings…",
                                            target: self, settings: #selector(showSettings))
        // Right below About in the app menu.
        let otherApps = NSMenuItem(title: "Our other apps…", action: #selector(showOtherApps), keyEquivalent: "")
        otherApps.target = self
        mainMenu.items.first?.submenu?.insertItem(otherApps, at: 1)
        // Help menu, with the standard ⌘? (macOS adds its search field).
        let helpItem = NSMenuItem()
        let help = NSMenu(title: "Help")
        let helpOpen = NSMenuItem(title: "Desktop Bins Widget Help", action: #selector(showHelp), keyEquivalent: "?")
        helpOpen.target = self
        help.addItem(helpOpen)
        helpItem.submenu = help
        mainMenu.addItem(helpItem)
        NSApp.helpMenu = help
        NSApp.mainMenu = mainMenu

        #if DEBUG
        // A test run shares the installed app's settings, so it checks Help or quitting and
        // stops before sync or anything else starts.
        if let snapshot = ProcessInfo.processInfo.environment["DESKTOPBINS_DEBUG_HELP_TEST"] {
            DebugHelpTest.run(snapshot: snapshot, delegate: nil)
            return
        }
        if let how = ProcessInfo.processInfo.environment["DESKTOPBINS_DEBUG_QUIT_TEST"] {
            DebugQuitTest.run(how)
            return
        }
        // The update prompt, What's New and Settings drawn to PNGs; starts nothing else.
        if let folder = ProcessInfo.processInfo.environment["DESKTOPBINS_DEBUG_UPDATE_NOTES"] {
            DebugUpdateNotes.run(folder: folder)
            return
        }
        #endif
        store = BinStore()
        panelController = BinPanelController(store: store)
        statusItemController = StatusItemController(panelController: panelController)

        if store.bins.isEmpty {
            panelController.addBinAtCenterOfMainScreen()
        }
        // `bins` and the MCP server talk to the app through this.
        AgentApp.store = store
        AgentApp.panels = panelController
        AgentSocket.listen { AgentRouter.handle($0) }

        SettingsSync.shared.onApply = { SettingsStore.shared.reload() }
        if newInstall { SettingsSync.shared.adoptOnNewInstall() }
        SettingsSync.shared.start()
        AutoUpdater.shared.start(newInstall: newInstall)
    }

    /// Quitting asks first, while "Ask before quitting" is on in Settings › General. Not when
    /// the Mac is logging out, restarting or shutting down (macOS gives the quit a reason
    /// then), and not when Desktop Bins Widget quits itself to install an update.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let systemQuit = NSAppleEventManager.shared().currentAppleEvent?
            .attributeDescriptor(forKeyword: AEKeyword(kAEQuitReason)) != nil
        guard SettingsStore.shared.confirmQuit, !QuitConfirmation.confirmed, !systemQuit else { return .terminateNow }

        // A menu bar app needs to be a regular one for the alert to come to the front; the
        // old policy goes back a runloop turn later, once the alert is gone (AppKit ignores
        // it while the modal still holds the app active).
        let previousPolicy = NSApp.activationPolicy()
        NSApp.setActivationPolicy(.regular)
        defer { DispatchQueue.main.async { NSApp.setActivationPolicy(previousPolicy) } }

        let alert = NSAlert()
        alert.messageText = "Quit Desktop Bins Widget?"
        alert.informativeText = "Your bins leave the desktop until you open Desktop Bins Widget again."
        // NSAlert puts a Cancel button on Esc, and Quit has no key, so Return does nothing:
        // quitting takes a click on Quit, never a stray keystroke.
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Quit").keyEquivalent = ""
        alert.showsSuppressionButton = true
        alert.suppressionButton?.title = "Don't ask again"
        alert.layout()
        NSApp.activate(ignoringOtherApps: true)
        alert.window.makeKeyAndOrderFront(nil)

        guard alert.runModal() == .alertSecondButtonReturn else { return .terminateCancel }
        if alert.suppressionButton?.state == .on { SettingsStore.shared.confirmQuit = false }
        return .terminateNow
    }

    /// The Dock icon's right-click menu, when "Show in Dock" is on.
    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        AppPresence.dockMenu(title: "Settings…", target: self, action: #selector(showSettings))
    }

    /// Clicking the Dock icon, or opening the app again from Applications or
    /// Spotlight, opens Settings — the way back when both icons are hidden.
    /// Always, not only when no window is visible: the bins themselves are
    /// windows and are usually on screen.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return true
    }

    @MainActor @objc func showHelp() { HelpWindow.shared.show() }

    @objc func showSettings() {
        // Optional: an agent CLI test copy has no menu bar item and no Settings.
        statusItemController?.showSettings()
    }

    /// The developer's site, which lists every app.
    @objc func showOtherApps() {
        if let url = URL(string: "https://stevemanke.com/") { NSWorkspace.shared.open(url) }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// `desktopbins://new-bin`, `toggle` (show or hide every bin) and `folder` (from ToolHUD,
    /// Shortcuts or a script) do what the menu items do; anything else opens Settings.
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls where url.scheme == "desktopbins" {
            switch url.host {
            case "new-bin": panelController.addBinAtCenterOfMainScreen()
            case "toggle": panelController.setAllVisible(!panelController.isVisible)
            case "folder":
                let folder = LocalBinFolder.url
                try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                NSWorkspace.shared.activateFileViewerSelecting([folder])
            default: showSettings()
            }
        }
    }
}
