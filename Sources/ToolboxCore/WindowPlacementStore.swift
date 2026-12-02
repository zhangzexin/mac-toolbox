import CryptoKit
import Foundation

@MainActor public final class WindowPlacementStore {
    private let defaults: UserDefaults
    private let key = "android.windowPlacements.v1"
    private var placements: [String: WindowPlacement]

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        placements = defaults.data(forKey: key)
            .flatMap { try? JSONDecoder().decode([String: WindowPlacement].self, from: $0) } ?? [:]
    }

    public func placement(for serial: String) -> WindowPlacement? {
        guard let saved = placements[storageKey(serial)], saved.isUsable else { return nil }
        return saved
    }

    @discardableResult public func save(_ placement: WindowPlacement, for serial: String) -> Bool {
        guard !serial.isEmpty, placement.isUsable else { return false }
        let identity = storageKey(serial)
        guard placements[identity] != placement else { return false }
        placements[identity] = placement
        guard let data = try? JSONEncoder().encode(placements) else { return false }
        defaults.set(data, forKey: key)
        return true
    }

    private func storageKey(_ serial: String) -> String {
        SHA256.hash(data: Data(serial.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    @discardableResult public func saveFrontmost(_ samples: [(serial: String, placement: WindowPlacement)]) -> Int {
        var seen: Set<String> = []
        var writes = 0
        for sample in samples where !sample.serial.isEmpty && sample.placement.isUsable {
            guard seen.insert(sample.serial).inserted else { continue }
            if save(sample.placement, for: sample.serial) { writes += 1 }
        }
        return writes
    }
}
