import AppKit

/// Add future tools by implementing this interface and registering an instance
/// in AppDelegate. Modules own their settings, menus and background work.
@MainActor protocol ToolModule: AnyObject {
    var title: String { get }
    var summary: String { get }
    var hasPendingAction: Bool { get }
    var isRecording: Bool { get }
    var onChange: (() -> Void)? { get set }
    func start()
    func prepareToQuit()
    func stop()
    func refresh()
    func makeMenuItems() -> [NSMenuItem]
}

extension ToolModule {
    var hasPendingAction: Bool { false }
    var isRecording: Bool { false }
    func prepareToQuit() { }
}

@MainActor final class SwitchMenuView: NSView {
    let toggle: IOSStyleSwitch

    init(title: String, isOn: Bool, identifier: String, target: AnyObject, action: Selector) {
        toggle = IOSStyleSwitch(frame: NSRect(x: 232, y: 4.5, width: 51, height: 31))
        super.init(frame: NSRect(x: 0, y: 0, width: 300, height: 40))
        let label = NSTextField(labelWithString: title)
        label.font = .menuFont(ofSize: 13)
        label.frame = NSRect(x: 17, y: 11, width: 202, height: 18)
        toggle.target = target
        toggle.action = action
        toggle.setAccessibilityLabel(title)
        toggle.setAccessibilityIdentifier(identifier)
        addSubview(label)
        addSubview(toggle)
        setState(isOn: isOn)
    }

    func setState(isOn: Bool) {
        toggle.state = isOn ? .on : .off
        needsDisplay = true
    }

    required init?(coder: NSCoder) { nil }
}
