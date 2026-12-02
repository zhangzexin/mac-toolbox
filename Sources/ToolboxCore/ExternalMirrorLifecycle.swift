import Foundation

/// External mirrors have no Foundation Process termination callback. Keep a
/// disconnected connection pending until its old external PIDs have retired.
public struct ExternalMirrorLifecycle: Sendable {
    private var previousUSB: Set<String> = []
    private var known: [Int32: String] = [:]
    private var retiring: [Int32: String] = [:]
    public init() { }
    public var processIDs: Set<Int32> { Set(known.keys) }
    public var deferredSerials: Set<String> { Set(retiring.values) }

    public mutating func update(usbSerials: Set<String>, sessions: [Int32: String]) {
        let detached = previousUSB.subtracting(usbSerials)
        let previous = known
        for (pid, serial) in previous where detached.contains(serial) && sessions[pid] == serial {
            retiring[pid] = serial
        }
        known = sessions.filter { usbSerials.contains($0.value) || previous[$0.key] == $0.value }
        retiring = retiring.filter { known[$0.key] == $0.value }
        previousUSB = usbSerials
    }

    public mutating func exited(pid: Int32) {
        known.removeValue(forKey: pid)
        retiring.removeValue(forKey: pid)
    }
}
