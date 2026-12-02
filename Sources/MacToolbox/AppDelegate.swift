import AppKit
import ServiceManagement

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem?
    private let menu = NSMenu()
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
        item.button?.image = NSImage(systemSymbolName: "square.grid.2x2", accessibilityDescription: "Mac 工具箱")
        item.button?.image?.isTemplate = true
        item.button?.setAccessibilityLabel("Mac 工具箱")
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
        let symbol = NSImage(systemSymbolName: recording ? "record.circle.fill" : "square.grid.2x2", accessibilityDescription: recording ? "正在录像" : "Mac 工具箱")
        statusItem?.button?.image = recording ? symbol?.withSymbolConfiguration(.init(paletteColors: [.systemRed])) : symbol
        statusItem?.button?.image?.isTemplate = !recording
        statusItem?.button?.toolTip = (recording ? "Mac 工具箱 · 正在录像\n" : "Mac 工具箱\n") + modules.map { "\($0.title)：\($0.summary)" }.joined(separator: "\n")
    }

    private func rebuildMenu() {
        menu.removeAllItems()
        let header = NSMenuItem(title: "Mac 工具箱", action: nil, keyEquivalent: "")
        header.attributedTitle = NSAttributedString(string: "Mac 工具箱", attributes: [.font: NSFont.boldSystemFont(ofSize: 14)])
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
        let view = SwitchMenuView(title: "登录时启动", isOn: SMAppService.mainApp.status == .enabled, identifier: "app.launchAtLogin", target: self, action: #selector(toggleLogin(_:)))
        loginSwitchView = view
        let login = NSMenuItem()
        login.view = view
        menu.addItem(login)
        let loginMessage = NSMenuItem(title: loginStatusText, action: #selector(openLoginSettings(_:)), keyEquivalent: "")
        loginMessage.target = self
        loginMessage.isHidden = loginStatusText.isEmpty
        loginMessageItem = loginMessage
        menu.addItem(loginMessage)
        let about = NSMenuItem(title: "关于 Mac 工具箱…", action: #selector(showAbout(_:)), keyEquivalent: "")
        about.target = self
        menu.addItem(about)
        let quit = NSMenuItem(title: "退出 Mac 工具箱", action: #selector(quit(_:)), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
    }

    private var loginStatusText: String {
        if let loginError { return loginError }
        return SMAppService.mainApp.status == .requiresApproval ? "点此在系统设置中允许登录启动…" : ""
    }

    @objc private func toggleLogin(_ sender: IOSStyleSwitch) {
        do {
            if sender.state == .on { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch { loginError = "登录启动未更新，点此查看系统设置…" }
        loginSwitchView?.setState(isOn: SMAppService.mainApp.status == .enabled)
        loginMessageItem?.title = loginStatusText
        loginMessageItem?.isHidden = loginStatusText.isEmpty
    }

    @objc private func openLoginSettings(_ sender: Any?) { SMAppService.openSystemSettingsLoginItems() }
    @objc private func showAbout(_ sender: Any?) {
        NSApp.activate(ignoringOtherApps: true)
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        NSApp.orderFrontStandardAboutPanel(options: [.applicationName: "Mac 工具箱", .applicationVersion: version, .credits: NSAttributedString(string: "USB 自动投屏 · 可扩展的菜单栏工具")])
    }
    @objc private func quit(_ sender: Any?) { NSApp.terminate(nil) }
}
