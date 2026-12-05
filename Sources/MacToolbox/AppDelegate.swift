import AppKit
import ServiceManagement
import ToolboxCore

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem?
    let menu = NSMenu()
    private var modules: [any ToolModule]
    private weak var loginSwitchView: SwitchMenuView?
    private weak var loginMessageItem: NSMenuItem?
    private var loginError: String?

    init(modules: [any ToolModule]? = nil) {
        self.modules = modules ?? [AndroidMirrorModule()]
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let bundleID = Bundle.main.bundleIdentifier,
           NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .contains(where: { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }) {
            NSApp.terminate(nil)
            return
        }
        NSApp.setActivationPolicy(.accessory)
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "square.grid.2x2", accessibilityDescription: L10n.text("Mac Toolbox"))
        item.button?.image?.isTemplate = true
        item.button?.setAccessibilityLabel(L10n.text("Mac Toolbox"))
        item.button?.setAccessibilityIdentifier("macToolbox.statusItem")
        item.menu = menu
        menu.delegate = self
        menu.autoenablesItems = false
        statusItem = item
        for module in modules {
            module.onChange = { [weak self] in self?.updateStatus() }
            module.start()
        }
        rebuildMenu()
        updateStatus()
    }

    private var waitingToQuit = false

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if !waitingToQuit { modules.forEach { $0.prepareToQuit() } }
        guard modules.contains(where: \.hasPendingAction) else { return .terminateNow }
        if !waitingToQuit {
            waitingToQuit = true
            Task { @MainActor in
                while modules.contains(where: \.hasPendingAction) {
                    try? await Task.sleep(for: .milliseconds(100))
                }
                sender.reply(toApplicationShouldTerminate: true)
            }
        }
        return .terminateLater
    }

    func applicationWillTerminate(_ notification: Notification) {
        modules.forEach { $0.stop() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        statusItem?.button?.performClick(nil)
        return true
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        modules.forEach { $0.refresh() }
        rebuildMenu()
    }

    private func updateStatus() {
        let recording = modules.contains(where: \.isRecording)
        let symbol = NSImage(systemSymbolName: recording ? "record.circle.fill" : "square.grid.2x2", accessibilityDescription: L10n.text(recording ? "Recording" : "Mac Toolbox"))
        statusItem?.button?.image = recording ? symbol?.withSymbolConfiguration(.init(paletteColors: [.systemRed])) : symbol
        statusItem?.button?.image?.isTemplate = !recording
        statusItem?.button?.setAccessibilityLabel(L10n.text(recording ? "Mac Toolbox · Recording" : "Mac Toolbox"))
        statusItem?.button?.toolTip = L10n.text(recording ? "Mac Toolbox · Recording" : "Mac Toolbox") + "\n" + modules.map { L10n.format("%@: %@", $0.title, $0.summary) }.joined(separator: "\n")
    }

    func rebuildMenu() {
        menu.removeAllItems()
        let header = NSMenuItem(title: L10n.text("Mac Toolbox"), action: nil, keyEquivalent: "")
        header.attributedTitle = NSAttributedString(string: L10n.text("Mac Toolbox"), attributes: [.font: NSFont.boldSystemFont(ofSize: 14)])
        header.isEnabled = false
        menu.addItem(header)
        menu.addItem(.separator())
        for module in modules {
            let title = NSMenuItem(title: module.title, action: nil, keyEquivalent: "")
            title.isEnabled = false
            title.attributedTitle = NSAttributedString(string: module.title, attributes: [.font: NSFont.systemFont(ofSize: 11, weight: .semibold)])
            menu.addItem(title)
            module.makeMenuItems().forEach { menu.addItem($0) }
            menu.addItem(.separator())
        }
        let view = SwitchMenuView(title: L10n.text("Launch at login"), isOn: SMAppService.mainApp.status == .enabled, identifier: "app.launchAtLogin", target: self, action: #selector(toggleLogin(_:)))
        loginSwitchView = view
        let login = NSMenuItem()
        login.view = view
        menu.addItem(login)
        let loginMessage = NSMenuItem(title: loginStatusText, action: #selector(openLoginSettings(_:)), keyEquivalent: "")
        loginMessage.target = self
        loginMessage.isHidden = loginStatusText.isEmpty
        loginMessageItem = loginMessage
        menu.addItem(loginMessage)
        menu.addItem(makeLanguageMenu())
        let about = NSMenuItem(title: L10n.text("About Mac Toolbox…"), action: #selector(showAbout(_:)), keyEquivalent: "")
        about.target = self
        menu.addItem(about)
        let quit = NSMenuItem(title: L10n.text("Quit Mac Toolbox"), action: #selector(quit(_:)), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
    }

    private var loginStatusText: String {
        if let loginError { return L10n.text(loginError) }
        return SMAppService.mainApp.status == .requiresApproval ? L10n.text("Allow launch at login in System Settings…") : ""
    }

    private func makeLanguageMenu() -> NSMenuItem {
        let item = NSMenuItem(title: L10n.text("Language"), action: nil, keyEquivalent: "")
        item.identifier = .init("app.language")
        let submenu = NSMenu()
        for language in AppLanguage.allCases {
            let title: String
            switch language {
            case .system: title = L10n.text("Follow System")
            case .english: title = "English"
            case .simplifiedChinese: title = "简体中文"
            }
            let choice = NSMenuItem(title: title, action: #selector(chooseLanguage(_:)), keyEquivalent: "")
            choice.target = self
            choice.representedObject = language.rawValue
            choice.state = L10n.selection == language ? .on : .off
            submenu.addItem(choice)
        }
        item.submenu = submenu
        return item
    }

    @objc private func chooseLanguage(_ sender: NSMenuItem) {
        guard let value = sender.representedObject as? String, let language = AppLanguage(rawValue: value) else { return }
        L10n.selection = language
        rebuildMenu()
        updateStatus()
    }

    @objc private func toggleLogin(_ sender: IOSStyleSwitch) {
        do {
            if sender.state == .on { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch { loginError = "Login item did not update. Open System Settings…" }
        loginSwitchView?.setState(isOn: SMAppService.mainApp.status == .enabled)
        loginMessageItem?.title = loginStatusText
        loginMessageItem?.isHidden = loginStatusText.isEmpty
    }

    @objc private func openLoginSettings(_ sender: Any?) { SMAppService.openSystemSettingsLoginItems() }
    @objc private func showAbout(_ sender: Any?) {
        NSApp.activate(ignoringOtherApps: true)
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        NSApp.orderFrontStandardAboutPanel(options: [.applicationName: L10n.text("Mac Toolbox"), .applicationVersion: version, .credits: NSAttributedString(string: L10n.text("USB auto mirroring · Extensible menu bar tools"))])
    }
    @objc private func quit(_ sender: Any?) { NSApp.terminate(nil) }
}
