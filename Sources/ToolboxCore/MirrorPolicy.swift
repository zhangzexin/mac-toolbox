import Foundation

public struct MirrorPolicy: Sendable {
    private var attempted: Set<String> = []
    public init() { }

    public mutating func update(devices: [ADBDevice], enabled: Bool, occupied: Set<String>, deferred: Set<String> = [], snapshotIsCurrent: Bool = true) -> [ADBDevice] {
        guard snapshotIsCurrent else { return [] }
        attempted.formIntersection(Set(devices.filter(\.isUSB).map(\.serial)))
        guard enabled else { return [] }
        var result: [ADBDevice] = []
        for device in devices where device.isUSB && device.state == .device {
            // A process from the previous connection may still be winding down.
            // Do not spend the new connection's attempt until it has exited.
            guard !deferred.contains(device.serial) else { continue }
            // Occupied devices are also marked attempted, so closing an external
            // scrcpy window does not immediately reopen it on an unrelated event.
            guard attempted.insert(device.serial).inserted else { continue }
            if !occupied.contains(device.serial) { result.append(device) }
        }
        return result
    }

    public mutating func recordManualAttempt(serial: String) { attempted.insert(serial) }
}
