import AppKit
import CoreGraphics
import Darwin
import ToolboxCore

/// Samples window geometry only, never window titles or screen images. No
/// Accessibility or Screen Recording permission is requested.
@MainActor final class WindowPlacementObserver {
    private let store: WindowPlacementStore
    private var bindings: [pid_t: String] = [:]
    private var timer: Timer?
    private let titleBarHeight: Int

    init(defaults: UserDefaults) {
        store = WindowPlacementStore(defaults: defaults)
        let style: NSWindow.StyleMask = [.titled, .closable, .miniaturizable, .resizable]
        let frame = NSRect(x: 0, y: 0, width: 400, height: 800)
        titleBarHeight = Int((frame.height - NSWindow.contentRect(forFrameRect: frame, styleMask: style).height).rounded())
    }

    func updateBindings(_ updated: [pid_t: String]) {
        if updated != bindings { sample() }
        bindings = updated
        sample()
        guard !bindings.isEmpty else { return }
        if timer == nil {
            let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
                Task { @MainActor [weak self] in self?.sample() }
            }
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        }
    }

    func restoredPlacement(for serial: String) -> WindowPlacement? {
        store.placement(for: serial)?.fitted(to: screenRects(visible: true), titleBarHeight: titleBarHeight)
    }

    func stop() {
        sample()
        timer?.invalidate()
        timer = nil
        bindings = [:]
    }

    private func sample() {
        bindings = bindings.filter { pid, _ in Darwin.kill(pid, 0) == 0 || errno != ESRCH }
        guard !bindings.isEmpty else {
            timer?.invalidate()
            timer = nil
            return
        }
        guard let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return }
        let displays = screenRects(visible: false)
        // CGWindowListOptionOnScreenOnly is ordered front-to-back. Resolve one
        // layout per phone before writing, even with multiple manual mirrors.
        var samples: [(serial: String, placement: WindowPlacement)] = []
        for window in windows {
                guard let pid = (window[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value,
                      let serial = bindings[pid],
                      let layer = (window[kCGWindowLayer as String] as? NSNumber)?.intValue,
                      [Int(CGWindowLevelForKey(.normalWindow)), Int(CGWindowLevelForKey(.floatingWindow))].contains(layer),
                      (window[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1 > 0.01,
                      let dictionary = window[kCGWindowBounds as String] as? [String: Any],
                      let frame = CGRect(dictionaryRepresentation: dictionary as CFDictionary),
                      let placement = WindowPlacement(frame: frame, titleBarHeight: titleBarHeight, displayBounds: displays) else { continue }
                samples.append((serial, placement))
        }
        store.saveFrontmost(samples)
    }

    private func screenRects(visible: Bool) -> [CGRect] {
        let screens = NSScreen.screens
        guard let primary = screens.first else { return [] }
        let top = primary.frame.maxY
        return screens.map {
            let frame = visible ? $0.visibleFrame : $0.frame
            return CGRect(x: frame.minX, y: top - frame.maxY, width: frame.width, height: frame.height)
        }
    }
}
