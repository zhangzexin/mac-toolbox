import Foundation
import CoreGraphics
import ToolboxCore

@MainActor enum PlacementChecks {
    static let screen = CGRect(x: 0, y: 30, width: 1920, height: 985)
    static var cases: [(String, () throws -> Void)] {
        [
            ("testTitlebarIsNotAddedToRestoredContentSize", titlebarConversion),
            ("testAttachedLeftDisplayKeepsNegativeCoordinates", attachedDisplay),
            ("testDisconnectedDisplayMovesWindowBackIntoView", disconnectedDisplay),
            ("testOversizedMissingDisplayPlacementFitsProportionally", oversizedPlacement),
            ("testInvalidAndFullscreenFramesDoNotBecomePlacements", invalidFrames),
            ("testPlacementPersistsIndependentlyForEachPhone", persistence),
            ("testRestoredCommandUsesLiteralPositionAndContentSize", restoredArguments),
            ("testOnlyDecoratedUSBMirrorsAreObservedWithoutChangingOccupancy", observedSessions),
            ("testFrontmostWindowWinsOncePerPhoneWithoutRepeatedWrites", frontmostWindow)
        ]
    }

    static func titlebarConversion() {
        let placement = WindowPlacement(frame: CGRect(x: 1494, y: 31, width: 428, height: 983), titleBarHeight: 32)
        expectEqual(placement, WindowPlacement(x: 1494, y: 63, width: 428, height: 951))
        expectEqual(placement?.fitted(to: [screen], titleBarHeight: 32), placement)
    }

    static func attachedDisplay() {
        let placement = WindowPlacement(x: -1700, y: 120, width: 320, height: 712)
        let left = CGRect(x: -1920, y: 30, width: 1920, height: 985)
        expectEqual(placement.fitted(to: [screen, left], titleBarHeight: 32), placement)
    }

    static func disconnectedDisplay() {
        let placement = WindowPlacement(x: 2500, y: 100, width: 400, height: 800)
        expectEqual(placement.fitted(to: [screen], titleBarHeight: 32), WindowPlacement(x: 1520, y: 100, width: 400, height: 800))
    }

    static func oversizedPlacement() {
        let placement = WindowPlacement(x: 3000, y: 0, width: 2000, height: 4000)
        expectEqual(placement.fitted(to: [screen], titleBarHeight: 32), WindowPlacement(x: 1444, y: 62, width: 476, height: 953))
    }

    static func invalidFrames() {
        expect(WindowPlacement(frame: CGRect(x: 0, y: 0, width: 100, height: 30), titleBarHeight: 32) == nil)
        expect(WindowPlacement(frame: CGRect(x: CGFloat.nan, y: 0, width: 400, height: 800), titleBarHeight: 32) == nil)
        expect(WindowPlacement(frame: CGRect(x: 0, y: 0, width: 1920, height: 1080), titleBarHeight: 32, displayBounds: [CGRect(x: 0, y: 0, width: 1920, height: 1080)]) == nil)
        expect(WindowPlacement(x: 0, y: 0, width: 0, height: 500).fitted(to: [screen], titleBarHeight: 32) == nil)
    }

    static func persistence() {
        let domain = "MacToolboxPlacementChecks." + UUID().uuidString
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let first = WindowPlacement(x: 100, y: 200, width: 300, height: 600)
        let second = WindowPlacement(x: 500, y: 100, width: 400, height: 800)
        let store = WindowPlacementStore(defaults: defaults)
        expect(store.save(first, for: "PHONE-A"))
        expect(!store.save(first, for: "PHONE-A"))
        expect(store.save(second, for: "PHONE-B"))
        let reloaded = WindowPlacementStore(defaults: defaults)
        expectEqual(reloaded.placement(for: "PHONE-A"), first)
        expectEqual(reloaded.placement(for: "PHONE-B"), second)
        expect(reloaded.placement(for: "UNKNOWN") == nil)
        expect(!reloaded.save(WindowPlacement(x: 0, y: 0, width: 0, height: 800), for: "PHONE-A"))
        expectEqual(reloaded.placement(for: "PHONE-A"), first)
    }

    static func restoredArguments() {
        let device = ADBDevice(serial: "PHONE", state: .device, usbPath: "1-1", model: "Test")
        let placement = WindowPlacement(x: -1700, y: 120, width: 320, height: 712)
        let arguments = ScrcpyCommand.arguments(for: device, placement: placement)
        expectEqual(Array(arguments.suffix(8)), ["--window-x", "-1700", "--window-y", "120", "--window-width", "320", "--window-height", "712"])
        expectEqual(ScrcpyCommand.arguments(for: device, placement: nil), ScrcpyCommand.arguments(for: device))
    }

    static func observedSessions() {
        let devices = ADBDevice.parseList("PHONE device usb:1-1\n192.168.1.2:5555 device\n")
        for flag in ["--no-window", "--window-borderless", "--no-video", "--no-video-playback", "--no-playback", "-N"] {
            var tracker = ExistingMirror()
            let result = tracker.inspect(commandLines: [42: "/opt/homebrew/bin/scrcpy -s PHONE \(flag)"], devices: devices)
            expectEqual(result.occupied, ["PHONE"])
            expect(result.bindings.isEmpty)
        }
        var tracker = ExistingMirror()
        let wifi = tracker.inspect(commandLines: [43: "/opt/homebrew/bin/scrcpy -s 192.168.1.2:5555"], devices: devices)
        expectEqual(wifi.occupied, ["192.168.1.2:5555"])
        expect(wifi.bindings.isEmpty)
        let normal = tracker.inspect(commandLines: [44: "/opt/homebrew/bin/scrcpy -s PHONE"], devices: devices)
        expectEqual(normal.bindings, [44: "PHONE"])
    }

    static func frontmostWindow() {
        let domain = "MacToolboxFrontmostChecks." + UUID().uuidString
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let store = WindowPlacementStore(defaults: defaults)
        let front = WindowPlacement(x: 100, y: 200, width: 300, height: 600)
        let back = WindowPlacement(x: 800, y: 100, width: 400, height: 800)
        let samples = [(serial: "PHONE", placement: front), (serial: "PHONE", placement: back)]
        expectEqual(store.saveFrontmost(samples), 1)
        expectEqual(store.placement(for: "PHONE"), front)
        expectEqual(store.saveFrontmost(samples), 0)
        expectEqual(store.saveFrontmost(Array(samples.reversed())), 1)
        expectEqual(store.placement(for: "PHONE"), back)
    }
}
