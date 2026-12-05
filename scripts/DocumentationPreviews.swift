import AppKit
import ToolboxCore

// Documentation-only fixtures. The real module supplies the menu and controls;
// no watcher, mirror, recorder, login item or phone operation is started here.
@MainActor final class DocumentationModule: ToolModule {
    enum Scene { case idle, recording(Int), saving }
    let module: AndroidMirrorModule
    let scene: Scene
    var onChange: (() -> Void)?
    var title: String { module.title }
    var summary: String { L10n.format("Mirroring · %@", L10n.language == .english ? "Demo phone" : "演示手机") }
    var isRecording: Bool { if case .idle = scene { return false }; return true }

    init(defaults: UserDefaults, scene: Scene) {
        self.scene = scene
        module = AndroidMirrorModule(defaults: defaults, bridge: nil)
    }
    func start() { }
    func refresh() { }
    func stop() { module.stop() }
    func makeMenuItems() -> [NSMenuItem] {
        let items = module.makeMenuItems()
        for item in items {
            if item.view == nil, item.action == nil { item.title = summary }
            if item.identifier?.rawValue == "android.record" {
                switch scene {
                case .idle: item.title = L10n.text("Start Recording"); item.isEnabled = true
                case .recording(let seconds): item.title = L10n.format("Stop Recording · %@", RecordingCommand.elapsedText(seconds)); item.isEnabled = true
                case .saving: item.title = L10n.text("Saving recording…"); item.isEnabled = false
                }
                item.image = NSImage(systemSymbolName: isRecording ? "stop.circle.fill" : "record.circle", accessibilityDescription: nil)?.withSymbolConfiguration(.init(paletteColors: [.systemRed]))
            }
        }
        return items
    }
}

@MainActor final class MenuPreview: NSView {
    override var isFlipped: Bool { true }
    let dark: Bool
    let contentHeight: CGFloat

    init(menu: NSMenu, dark: Bool) {
        self.dark = dark
        let items = menu.items.filter { !$0.isHidden }
        var rows: [(NSMenuItem, CGFloat, CGFloat)] = []
        var y: CGFloat = 10
        for item in items {
            let height: CGFloat = item.isSeparatorItem ? 13 : (item.view?.frame.height ?? 25)
            rows.append((item, y, height)); y += height
        }
        contentHeight = y + 10
        super.init(frame: NSRect(x: 0, y: 0, width: 300, height: contentHeight))
        appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        for (item, y, height) in rows {
            if let view = item.view {
                // NSMenu owns the custom view's frame while attached. Detach
                // the fixture view before laying it out for an offscreen image.
                item.view = nil
                view.autoresizingMask = []
                view.translatesAutoresizingMaskIntoConstraints = true
                view.frame.origin = NSPoint(x: 0, y: y)
                addSubview(view)
            } else if item.isSeparatorItem {
                let line = NSBox(frame: NSRect(x: 14, y: y + 6, width: 272, height: 1))
                line.boxType = .separator
                addSubview(line)
            } else {
                let hasImage = item.image != nil
                let label = NSTextField(labelWithString: item.title)
                label.font = item.attributedTitle?.attribute(.font, at: 0, effectiveRange: nil) as? NSFont ?? .menuFont(ofSize: 13)
                label.textColor = item.isEnabled ? .labelColor : .secondaryLabelColor
                let x: CGFloat = hasImage ? 38 : 17
                label.frame = NSRect(x: x, y: y + (height - 18) / 2, width: 278 - x, height: 18)
                addSubview(label)
                if let image = item.image {
                    let icon = NSImageView(frame: NSRect(x: 17, y: y + (height - 16) / 2, width: 16, height: 16))
                    icon.image = image
                    if image.isTemplate { icon.contentTintColor = item.isEnabled ? .labelColor : .tertiaryLabelColor }
                    addSubview(icon)
                }
                if item.submenu != nil {
                    let arrow = NSImageView(frame: NSRect(x: 277, y: y + 7, width: 7, height: 11))
                    arrow.image = NSImage(systemSymbolName: "chevron.right", accessibilityDescription: nil)
                    arrow.contentTintColor = .secondaryLabelColor
                    addSubview(arrow)
                }
            }
        }
    }
    required init?(coder: NSCoder) { nil }
    override func draw(_ dirtyRect: NSRect) {
        let fill = dark ? NSColor(srgbRed: 0.16, green: 0.17, blue: 0.19, alpha: 1) : NSColor(srgbRed: 0.98, green: 0.98, blue: 0.99, alpha: 1)
        fill.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 13, yRadius: 13).fill()
        (dark ? NSColor.white.withAlphaComponent(0.12) : NSColor.black.withAlphaComponent(0.10)).setStroke()
        let border = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 13, yRadius: 13)
        border.lineWidth = 1; border.stroke()
    }
}

@MainActor final class DocumentationCanvas: NSView {
    override var isFlipped: Bool { true }
    let dark: Bool
    var paint: (() -> Void)?
    init(size: NSSize, dark: Bool) {
        self.dark = dark
        super.init(frame: NSRect(origin: .zero, size: size))
        appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    }
    required init?(coder: NSCoder) { nil }
    override func draw(_ dirtyRect: NSRect) {
        let start = dark ? NSColor(srgbRed: 0.07, green: 0.09, blue: 0.14, alpha: 1) : NSColor(srgbRed: 0.95, green: 0.97, blue: 1, alpha: 1)
        let end = dark ? NSColor(srgbRed: 0.13, green: 0.16, blue: 0.23, alpha: 1) : NSColor(srgbRed: 0.87, green: 0.92, blue: 0.98, alpha: 1)
        NSGradient(starting: start, ending: end)!.draw(in: bounds, angle: 30)
        paint?()
    }
}

@main struct DocumentationPreviews {
    @MainActor static func text(_ value: String, at point: NSPoint, size: CGFloat, weight: NSFont.Weight = .regular, color: NSColor = .labelColor, width: CGFloat = 600) {
        let style = NSMutableParagraphStyle(); style.lineSpacing = 5
        (value as NSString).draw(in: NSRect(x: point.x, y: point.y, width: width, height: 220), withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color, .paragraphStyle: style])
    }

    @MainActor static func symbol(_ name: String, rect: NSRect, color: NSColor) {
        NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(paletteColors: [color]))?
            .draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }

    @MainActor static func write(_ view: NSView, to output: URL) throws {
        // Paint the view into a bitmap; never capture the user's screen.
        let window = NSWindow(contentRect: view.bounds, styleMask: .borderless, backing: .buffered, defer: false)
        window.appearance = view.appearance
        window.contentView = view
        view.layoutSubtreeIfNeeded()
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(view.bounds.width * 2), pixelsHigh: Int(view.bounds.height * 2), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        bitmap.size = view.bounds.size
        view.cacheDisplay(in: view.bounds, to: bitmap)
        try bitmap.representation(using: .png, properties: [:])!.write(to: output)
    }

    @MainActor static func main() throws {
        NSApplication.shared.setActivationPolicy(.prohibited)
        let repo = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let output = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
        let frames = output.appendingPathComponent("frames")
        try FileManager.default.createDirectory(at: frames, withIntermediateDirectories: true)
        let domain = "MacToolbox.Documentation." + UUID().uuidString
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        L10n.defaults = defaults
        L10n.resourceDirectory = repo.appendingPathComponent("Resources")
        defaults.set(true, forKey: "android.autoMirrorEnabled")
        defaults.set(true, forKey: "android.alwaysOnTop")
        defaults.set(false, forKey: "android.turnScreenOff")

        for language in [AppLanguage.english, .simplifiedChinese] {
            L10n.selection = language
            let english = language == .english
            let fixture = DocumentationModule(defaults: defaults, scene: .idle)
            defer { fixture.stop() }
            let host = AppDelegate(modules: [fixture]); host.rebuildMenu()
            let panel = MenuPreview(menu: host.menu, dark: false)
            let canvas = DocumentationCanvas(size: NSSize(width: 1024, height: 672), dark: false)
            panel.frame.origin = NSPoint(x: 660, y: 76)
            canvas.addSubview(panel)
            canvas.paint = {
                let blue = NSColor(srgbRed: 0.12, green: 0.34, blue: 0.72, alpha: 1)
                symbol("square.grid.2x2.fill", rect: NSRect(x: 64, y: 78, width: 42, height: 42), color: blue)
                text("MAC TOOLBOX", at: NSPoint(x: 122, y: 88), size: 16, weight: .semibold, color: blue)
                text(english ? "Mac Toolbox" : "Mac 工具箱", at: NSPoint(x: 60, y: 176), size: 55, weight: .bold, width: 580)
                text(english ? "Android mirroring,\nright in your menu bar." : "Android 投屏，\n就在 Mac 菜单栏。", at: NSPoint(x: 64, y: 260), size: 28, weight: .medium, color: NSColor(srgbRed: 0.22, green: 0.29, blue: 0.39, alpha: 1), width: 555)
                for (index, feature) in [("cable.connector", english ? "Connect USB. Start mirroring." : "连接 USB，自动开启投屏"), ("record.circle", english ? "Record your phone in one click." : "一键录像，保存手机画面"), ("pin", english ? "Pin windows. Remember your layout." : "窗口置顶，记住大小与位置")].enumerated() {
                    let y = CGFloat(385 + index * 48)
                    symbol(feature.0, rect: NSRect(x: 65, y: y + 1, width: 23, height: 23), color: blue)
                    text(feature.1, at: NSPoint(x: 104, y: y), size: 18, weight: .medium, width: 515)
                }
                text("Swift + AppKit  ·  macOS 13+  ·  MIT", at: NSPoint(x: 64, y: 573), size: 14, weight: .medium, color: .secondaryLabelColor)
                text(english ? "Requires scrcpy + ADB" : "配合 scrcpy + ADB 使用", at: NSPoint(x: 64, y: 604), size: 12, color: .secondaryLabelColor)
                text(english ? "Your menu bar" : "从顶部四格图标打开", at: NSPoint(x: 660, y: 37), size: 13, color: .secondaryLabelColor, width: 240)
                symbol("square.grid.2x2", rect: NSRect(x: 917, y: 30, width: 21, height: 21), color: blue)
                text(english ? "Native UI preview · demo device" : "原生界面预览 · 使用演示数据", at: NSPoint(x: 660, y: 76 + panel.contentHeight + 18), size: 11, color: .secondaryLabelColor, width: 310)
            }
            try write(canvas, to: output.appendingPathComponent(english ? "hero-en.png" : "hero-zh.png"))

            let dark = !english
            let gallery = DocumentationModule(defaults: defaults, scene: dark ? .recording(42) : .idle)
            defer { gallery.stop() }
            let galleryHost = AppDelegate(modules: [gallery]); galleryHost.rebuildMenu()
            let galleryPanel = MenuPreview(menu: galleryHost.menu, dark: dark)
            let portrait = DocumentationCanvas(size: NSSize(width: 380, height: galleryPanel.contentHeight + 128), dark: dark)
            galleryPanel.frame.origin = NSPoint(x: 40, y: 63); portrait.addSubview(galleryPanel)
            portrait.paint = {
                text(english ? "English · Light" : "简体中文 · 深色", at: NSPoint(x: 40, y: 24), size: 16, weight: .semibold, width: 300)
                symbol(dark ? "record.circle.fill" : "square.grid.2x2", rect: NSRect(x: 308, y: 22, width: 22, height: 22), color: dark ? .systemRed : .secondaryLabelColor)
                text(english ? "Native controls · demo device" : "原生控件 · 演示手机与录像状态", at: NSPoint(x: 40, y: 83 + galleryPanel.contentHeight), size: 10, color: .secondaryLabelColor, width: 310)
            }
            try write(portrait, to: output.appendingPathComponent(english ? "menu-en-light.png" : "menu-zh-dark.png"))
        }

        L10n.selection = .english
        let scenes: [DocumentationModule.Scene] = [.idle, .recording(0), .recording(1), .recording(2), .saving, .idle]
        for (index, scene) in scenes.enumerated() {
            let fixture = DocumentationModule(defaults: defaults, scene: scene)
            defer { fixture.stop() }
            let focused = NSMenu()
            for item in fixture.makeMenuItems() where item.view == nil && (item.action == nil || item.identifier?.rawValue == "android.record") { focused.addItem(item) }
            let panel = MenuPreview(menu: focused, dark: false)
            let canvas = DocumentationCanvas(size: NSSize(width: 380, height: 170), dark: false)
            panel.frame.origin = NSPoint(x: 40, y: 51); canvas.addSubview(panel)
            canvas.paint = {
                text("One-click recording", at: NSPoint(x: 40, y: 20), size: 15, weight: .semibold, width: 300)
                symbol(fixture.isRecording ? "record.circle.fill" : "square.grid.2x2", rect: NSRect(x: 311, y: 18, width: 19, height: 19), color: fixture.isRecording ? .systemRed : .secondaryLabelColor)
                text("Silent MP4 · Native UI preview · Demo state", at: NSPoint(x: 40, y: 140), size: 10, color: .secondaryLabelColor, width: 320)
            }
            try write(canvas, to: frames.appendingPathComponent(String(format: "recording-%02d.png", index)))
        }
        print("Documentation previews rendered from native UI with isolated demo data")
    }
}
