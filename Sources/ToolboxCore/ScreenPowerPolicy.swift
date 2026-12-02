public struct ScreenPowerPolicy {
    private var previousSessions: [Int32: String] = [:]
    private var previousReady: Set<String> = []
    private var previousPreference: Bool?
    private var requested: [String: Bool] = [:]
    private var dark: Set<String> = []
    public init() { }

    /// Values are true for a physically dark display, false for normal power.
    public mutating func update(sessions: [Int32: String], readySerials: Set<String>, turnScreenOff: Bool) -> [String: Bool] {
        let active = Set(sessions.values)
        let newSessions = Set(sessions.filter { previousSessions[$0.key] != $0.value }.values)
        let changed = previousPreference != nil && previousPreference != turnScreenOff
        var targets: [String: Bool] = [:]
        for serial in active {
            if turnScreenOff || changed || dark.contains(serial) {
                if changed || newSessions.contains(serial) || requested[serial] != turnScreenOff {
                    targets[serial] = turnScreenOff
                }
            }
        }
        for serial in dark.subtracting(active).intersection(readySerials) {
            if requested[serial] != false || !previousReady.contains(serial) { targets[serial] = false }
        }
        requested.merge(targets, uniquingKeysWith: { _, latest in latest })
        // A failed/timeout command may already have affected a physical panel.
        // Keep restoration intent until a normal-power command succeeds.
        dark.formUnion(targets.filter(\.value).keys)
        previousSessions = sessions
        previousReady = readySerials
        previousPreference = turnScreenOff
        return targets
    }

    public mutating func completed(serial: String, turnScreenOff: Bool, success: Bool) {
        guard success else { return }
        if turnScreenOff { dark.insert(serial) }
        else if requested[serial] != true { dark.remove(serial) }
    }

    public mutating func restoreAll() -> [String: Bool] {
        let serials = dark.union(requested.filter(\.value).keys)
        let targets = Dictionary(uniqueKeysWithValues: serials.map { ($0, false) })
        requested.merge(targets, uniquingKeysWith: { _, latest in latest })
        return targets
    }
}
