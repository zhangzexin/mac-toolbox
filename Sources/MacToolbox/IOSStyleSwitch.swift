import AppKit
import QuartzCore

/// iOS switch appearance with AppKit target/action, keyboard and accessibility.
/// Its track remains green when on, including inside an inactive menu window.
@MainActor final class IOSStyleSwitch: NSControl {
    private var isOn = false
    @objc dynamic var visualProgress: CGFloat = 0 { didSet { needsDisplay = true } }

    var state: NSControl.StateValue {
        get { isOn ? .on : .off }
        set { setOn(newValue != .off) }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        focusRingType = .exterior
        setAccessibilityElement(true)
        setAccessibilityRole(.checkBox)
        setAccessibilitySubrole(.`switch`)
    }

    required init?(coder: NSCoder) { nil }
    override var acceptsFirstResponder: Bool { isEnabled }
    override var focusRingMaskBounds: NSRect { bounds }

    override func drawFocusRingMask() {
        NSBezierPath(roundedRect: bounds, xRadius: bounds.height / 2, yRadius: bounds.height / 2).fill()
    }

    override class func defaultAnimation(forKey key: NSAnimatablePropertyKey) -> Any? {
        if key == "visualProgress" { return CABasicAnimation(keyPath: key) }
        return super.defaultAnimation(forKey: key)
    }

    private func setOn(_ value: Bool) {
        let changed = isOn != value
        isOn = value
        settleVisuals()
        if changed { NSAccessibility.post(element: self, notification: .valueChanged) }
    }

    private func settleVisuals() {
        let destination: CGFloat = isOn ? 1 : 0
        // Cancel a queued animation too: a rejected setting can be restored
        // before the first frame, while the sampled value is still unchanged.
        let sampled = visualProgress
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0
            animator().visualProgress = sampled
        }
        guard visualProgress != destination else { return }
        if window?.isVisible == true && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.18
                context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                animator().visualProgress = destination
            }
        } else { visualProgress = destination }
    }

    override func draw(_ dirtyRect: NSRect) {
        let progress = min(1, max(0, visualProgress))
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let off = dark ? NSColor(srgbRed: 0.23, green: 0.23, blue: 0.25, alpha: 1)
                       : NSColor(srgbRed: 0.91, green: 0.91, blue: 0.92, alpha: 1)
        let on = NSColor(srgbRed: 52 / 255, green: 199 / 255, blue: 89 / 255, alpha: 1)
        let opacity: CGFloat = isEnabled ? 1 : 0.4
        (off.blended(withFraction: progress, of: on) ?? off).withAlphaComponent(opacity).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: bounds.height / 2, yRadius: bounds.height / 2).fill()
        let diameter = bounds.height - 4
        let thumb = NSRect(x: 2 + (bounds.width - diameter - 4) * progress, y: 2, width: diameter, height: diameter)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.18 * opacity)
        shadow.shadowBlurRadius = 2
        shadow.shadowOffset = NSSize(width: 0, height: -1)
        shadow.set()
        NSColor.white.withAlphaComponent(opacity).setFill()
        NSBezierPath(ovalIn: thumb).fill()
        NSGraphicsContext.restoreGraphicsState()
        NSColor.black.withAlphaComponent(0.04 * opacity).setStroke()
        let rim = NSBezierPath(ovalIn: thumb.insetBy(dx: 0.25, dy: 0.25))
        rim.lineWidth = 0.5
        rim.stroke()
    }

    override func performClick(_ sender: Any?) {
        guard isEnabled else { return }
        state = isOn ? .off : .on
        sendAction(action, to: target)
    }

    override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        window?.makeFirstResponder(self)
        let initial = isOn
        let origin = convert(event.locationInWindow, from: nil)
        var dragged = false
        while let next = NSApp.nextEvent(matching: [.leftMouseDragged, .leftMouseUp], until: .distantFuture, inMode: .eventTracking, dequeue: true) {
            let point = convert(next.locationInWindow, from: nil)
            if next.type == .leftMouseDragged {
                if abs(point.x - origin.x) > 2 { dragged = true }
                if dragged {
                    let travel = bounds.width - bounds.height
                    NSAnimationContext.runAnimationGroup { context in
                        context.duration = 0
                        animator().visualProgress = min(1, max(0, (point.x - bounds.height / 2) / travel))
                    }
                }
            } else {
                let releasePosition = (point.x - bounds.height / 2) / (bounds.width - bounds.height)
                let desired = dragged ? releasePosition >= 0.5 : (bounds.contains(point) ? !initial : initial)
                setOn(desired)
                if desired != initial { sendAction(action, to: target) }
                return
            }
        }
        setOn(initial)
    }

    override func keyDown(with event: NSEvent) {
        if [49, 36, 76].contains(event.keyCode) {
            if !event.isARepeat { performClick(nil) }
        } else { super.keyDown(with: event) }
    }

    override func accessibilityValue() -> Any? { NSNumber(value: isOn) }
    override func accessibilityPerformPress() -> Bool {
        guard isEnabled else { return false }
        performClick(nil)
        return true
    }
}
