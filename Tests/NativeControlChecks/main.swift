import AppKit
import Foundation

@MainActor final class PreviewBackground: NSView {
    override func draw(_ dirtyRect: NSRect) {
        NSColor.windowBackgroundColor.setFill()
        NSBezierPath(rect: bounds).fill()
        super.draw(dirtyRect)
    }
}
@MainActor final class NoAction: NSObject { @objc func change(_ sender: IOSStyleSwitch) { } }

@MainActor final class LanguageLifecycleProbe: ToolModule {
    let title = "Probe"
    let summary = ""
    var onChange: (() -> Void)?
    var lifecycleCalls = 0
    func start() { lifecycleCalls += 1 }
    func stop() { lifecycleCalls += 1 }
    func refresh() { lifecycleCalls += 1 }
    func makeMenuItems() -> [NSMenuItem] { [] }
}

@main struct ControlVerification {
    @MainActor static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let domain = "MacToolboxUIVerification." + UUID().uuidString
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        L10n.defaults = defaults
        L10n.resourceDirectory = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Resources")
        L10n.selection = .simplifiedChinese
        let module = AndroidMirrorModule(defaults: defaults)
        defer { module.stop() }
        let items = module.makeMenuItems()
        guard items.contains(where: { $0.identifier?.rawValue == "android.record" }),
              items.compactMap(\.view).compactMap({ $0 as? SwitchMenuView }).contains(where: { $0.toggle.accessibilityIdentifier() == "android.alwaysOnTop" }) else {
            print("FAIL missing recording action or pin switch")
            exit(1)
        }
        let pinView = items.compactMap(\.view).compactMap { $0 as? SwitchMenuView }.first { $0.toggle.accessibilityIdentifier() == "android.alwaysOnTop" }!
        for desired in [true, false, true] {
            pinView.toggle.performClick(nil)
            precondition(defaults.bool(forKey: "android.alwaysOnTop") == desired)
            precondition(pinView.toggle.state == (desired ? .on : .off))
        }
        let pinRestoredModule = AndroidMirrorModule(defaults: defaults)
        let pinRestored = pinRestoredModule.makeMenuItems().compactMap(\.view).compactMap { $0 as? SwitchMenuView }.first { $0.toggle.accessibilityIdentifier() == "android.alwaysOnTop" }!
        precondition(pinRestored.toggle.state == .on)
        pinRestoredModule.stop()
        pinView.toggle.performClick(nil)
        print("PASS pin switch action and saved preference")
        guard let screenView = items.compactMap(\.view).compactMap({ $0 as? SwitchMenuView }).first(where: { $0.toggle.accessibilityIdentifier() == "android.screenOff" }) else {
            print("FAIL missing phone-screen switch")
            exit(1)
        }
        precondition(screenView.toggle.state == .off)
        for desired in [true, false, true, false] {
            screenView.toggle.performClick(nil)
            precondition(defaults.bool(forKey: "android.turnScreenOff") == desired)
            precondition(screenView.toggle.state == (desired ? .on : .off))
        }
        let restoredModule = AndroidMirrorModule(defaults: defaults)
        screenView.toggle.performClick(nil)
        let restoredItems = restoredModule.makeMenuItems()
        let restoredScreen = restoredItems.compactMap(\.view).compactMap { $0 as? SwitchMenuView }.first { $0.toggle.accessibilityIdentifier() == "android.screenOff" }!
        precondition(restoredScreen.toggle.state == .on)
        restoredModule.stop()
        print("PASS phone-screen switch saves and restores its preference")
        let view = items[0].view as! SwitchMenuView
        precondition(view.subviews.compactMap { ($0 as? NSTextField)?.stringValue } == ["USB 自动投屏"])
        for desired in [false, true, false, true] {
            view.toggle.performClick(nil)
            precondition(defaults.bool(forKey: "android.autoMirrorEnabled") == desired)
            precondition(view.toggle.state == (desired ? .on : .off))
            precondition(view.toggle.visualProgress == (desired ? 1 : 0))
            precondition((view.toggle.accessibilityValue() as? NSNumber)?.boolValue == desired)
            print("PASS click -> saved=\(desired), thumb=\(desired ? "right" : "left")")
        }
        view.toggle.isEnabled = false
        view.toggle.performClick(nil)
        precondition(defaults.bool(forKey: "android.autoMirrorEnabled"))
        view.toggle.isEnabled = true
        precondition(view.toggle.accessibilityPerformPress())
        precondition(!defaults.bool(forKey: "android.autoMirrorEnabled"))
        let key = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, characters: " ", charactersIgnoringModifiers: " ", isARepeat: false, keyCode: 49)!
        view.toggle.keyDown(with: key)
        precondition(defaults.bool(forKey: "android.autoMirrorEnabled"))
        print("PASS disabled, VoiceOver and space-key actions")

        let noop = NoAction()
        let regressionWindow = NSWindow(contentRect: NSRect(x: -8000, y: -8000, width: 51, height: 31), styleMask: .borderless, backing: .buffered, defer: false)
        let regression = IOSStyleSwitch(frame: NSRect(x: 0, y: 0, width: 51, height: 31))
        regression.target = noop
        regression.action = #selector(NoAction.change(_:))
        regressionWindow.contentView = regression
        regressionWindow.orderBack(nil)
        regressionWindow.setFrameOrigin(NSPoint(x: -8000, y: -8000))
        regression.state = .on
        regression.state = .off
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        var regressionFailures = 0
        if regression.state != .off || abs(regression.visualProgress) > 0.001 {
            print("FAIL immediate rollback: state=\(regression.state.rawValue), visual=\(regression.visualProgress)")
            regressionFailures += 1
        } else { print("PASS immediate animation rollback") }
        regression.state = .off
        RunLoop.main.run(until: Date().addingTimeInterval(0.25))
        func mouse(_ type: NSEvent.EventType, x: CGFloat) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: NSPoint(x: x, y: 15.5), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: regressionWindow.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
        }
        app.postEvent(mouse(.leftMouseDragged, x: 10), atStart: false)
        app.postEvent(mouse(.leftMouseUp, x: 40), atStart: false)
        regression.mouseDown(with: mouse(.leftMouseDown, x: 5))
        if regression.state != .on {
            print("FAIL release coordinate was ignored")
            regressionFailures += 1
        } else { print("PASS final drag release position") }
        regressionWindow.orderOut(nil)
        if regressionFailures != 0 { exit(1) }
        let probe = LanguageLifecycleProbe()
        let host = AppDelegate(modules: [module, probe])
        host.rebuildMenu()
        for (language, header, label) in [("en", "Mac Toolbox", "USB auto mirroring"), ("zh-Hans", "Mac 工具箱", "USB 自动投屏")] {
            let languageMenu = host.menu.items.first { $0.identifier?.rawValue == "app.language" }!.submenu!
            let choice = languageMenu.items.first { ($0.representedObject as? String) == language }!
            precondition(app.sendAction(choice.action!, to: choice.target, from: choice))
            precondition(defaults.string(forKey: "app.language") == language)
            precondition(host.menu.items.first?.title == header)
            let switchView = host.menu.items.compactMap(\.view).compactMap { $0 as? SwitchMenuView }.first!
            precondition(switchView.toggle.accessibilityLabel() == label)
            for row in host.menu.items.compactMap(\.view).compactMap({ $0 as? SwitchMenuView }) {
                for text in row.subviews.compactMap({ $0 as? NSTextField }) {
                    precondition(text.stringValue.size(withAttributes: [.font: text.font!]).width <= text.frame.width)
                }
            }
            precondition(host.menu.items.first { $0.identifier?.rawValue == "app.language" }!.submenu!.items.first { ($0.representedObject as? String) == language }!.state == .on)
        }
        precondition(probe.lifecycleCalls == 0)
        print("PASS language menu persists selection and updates all native rows without tool lifecycle calls")
        guard CommandLine.arguments.count > 1 else { print("10 native control checks passed"); return }
        let canvas = PreviewBackground(frame: NSRect(x: 0, y: 0, width: 320, height: 104))
        let on = SwitchMenuView(title: "USB 自动投屏", isOn: true, identifier: "preview.on", target: noop, action: #selector(NoAction.change(_:)))
        on.frame.origin = NSPoint(x: 10, y: 56)
        canvas.addSubview(on)
        let off = SwitchMenuView(title: "USB 自动投屏", isOn: false, identifier: "preview.off", target: noop, action: #selector(NoAction.change(_:)))
        off.frame.origin = NSPoint(x: 10, y: 8)
        canvas.addSubview(off)
        let window = NSWindow(contentRect: canvas.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = canvas
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", NSAppearance.Name.darkAqua)] {
            window.appearance = NSAppearance(named: appearance)
            canvas.layoutSubtreeIfNeeded()
            let bitmap = canvas.bitmapImageRepForCachingDisplay(in: canvas.bounds)!
            canvas.cacheDisplay(in: canvas.bounds, to: bitmap)
            let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true).appendingPathComponent("MacToolbox-switch-\(name).png")
            try bitmap.representation(using: .png, properties: [:])!.write(to: output)
        }
        print("Native iOS-style control previews written")
    }
}
