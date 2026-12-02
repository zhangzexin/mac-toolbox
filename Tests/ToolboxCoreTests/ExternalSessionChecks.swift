import Foundation
import ToolboxCore

@MainActor enum ExternalSessionChecks {
    static var cases: [(String, () throws -> Void)] {
        [
            ("testAdoptedExternalMirrorDefersReconnectUntilOldPIDExits", reconnect),
            ("testClosingAdoptedWindowWithoutDisconnectDoesNotReopen", manualClose),
            ("testExternalLifecycleIgnoresWirelessAndDropsRetiredPIDs", cleanup)
        ]
    }
    static let phone = ADBDevice(serial: "PHONE", state: .device, usbPath: "1-1", model: nil)

    static func reconnect() {
        var lifecycle = ExternalMirrorLifecycle()
        var policy = MirrorPolicy()
        lifecycle.update(usbSerials: ["PHONE"], sessions: [42: "PHONE"])
        expect(policy.update(devices: [phone], enabled: true, occupied: ["PHONE"], deferred: lifecycle.deferredSerials).isEmpty)
        lifecycle.update(usbSerials: [], sessions: [42: "PHONE"])
        _ = policy.update(devices: [], enabled: true, occupied: ["PHONE"], deferred: lifecycle.deferredSerials)
        lifecycle.update(usbSerials: ["PHONE"], sessions: [42: "PHONE"])
        expectEqual(lifecycle.deferredSerials, ["PHONE"])
        expect(policy.update(devices: [phone], enabled: true, occupied: ["PHONE"], deferred: lifecycle.deferredSerials).isEmpty)
        lifecycle.exited(pid: 42)
        lifecycle.update(usbSerials: ["PHONE"], sessions: [:])
        expectEqual(policy.update(devices: [phone], enabled: true, occupied: [], deferred: lifecycle.deferredSerials).map(\.serial), ["PHONE"])
        expect(policy.update(devices: [phone], enabled: true, occupied: [], deferred: lifecycle.deferredSerials).isEmpty)
    }

    static func manualClose() {
        var lifecycle = ExternalMirrorLifecycle()
        var policy = MirrorPolicy()
        lifecycle.update(usbSerials: ["PHONE"], sessions: [42: "PHONE"])
        _ = policy.update(devices: [phone], enabled: true, occupied: ["PHONE"])
        lifecycle.exited(pid: 42)
        lifecycle.update(usbSerials: ["PHONE"], sessions: [:])
        expect(policy.update(devices: [phone], enabled: true, occupied: [], deferred: lifecycle.deferredSerials).isEmpty)
    }

    static func cleanup() {
        var lifecycle = ExternalMirrorLifecycle()
        lifecycle.update(usbSerials: ["PHONE"], sessions: [42: "PHONE", 99: "192.168.1.2:5555"])
        expectEqual(lifecycle.processIDs, [42])
        lifecycle.update(usbSerials: [], sessions: [42: "PHONE", 99: "192.168.1.2:5555"])
        expectEqual(lifecycle.deferredSerials, ["PHONE"])
        lifecycle.update(usbSerials: ["PHONE"], sessions: [:])
        expect(lifecycle.deferredSerials.isEmpty)
        expect(lifecycle.processIDs.isEmpty)
    }
}
