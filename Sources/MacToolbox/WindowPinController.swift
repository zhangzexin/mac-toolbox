import AppKit

@MainActor final class WindowPinController {
    private struct Request { let pid: Int32; let continuation: CheckedContinuation<Bool?, Never> }
    var onChange: (() -> Void)?
    private(set) var unsupportedPIDs: Set<Int32> = []
    var isBusy: Bool { !tasks.isEmpty }
    var errorMessage: String? { enabled && !unsupportedPIDs.isEmpty ? L10n.text("Reopen this mirror window to enable pinning") : nil }
    private var sessions: [Int32: String] = [:]
    private var enabled = false
    private var applied: [Int32: Bool] = [:]
    private var readyVersions: [Int32: Int] = [:]
    private var tasks: [Int32: Task<Void, Never>] = [:]
    private var requests: [String: Request] = [:]
    private var observers: [NSObjectProtocol] = []

    init() {
        let center = DistributedNotificationCenter.default()
        observers.append(center.addObserver(forName: .init("local.zexin.MacToolbox.WindowBridge.Reply"), object: nil, queue: .main) { [weak self] note in
            let token = note.userInfo?["token"] as? String
            let value = (note.userInfo?["enabled"] as? NSNumber)?.boolValue
            let pid = (note.object as? String).flatMap(Int32.init)
            Task { @MainActor [weak self] in
                guard let self, let token, let pid, let request = self.requests[token], request.pid == pid else { return }
                self.requests.removeValue(forKey: token)?.continuation.resume(returning: value)
            }
        })
        observers.append(center.addObserver(forName: .init("local.zexin.MacToolbox.WindowBridge.Ready"), object: nil, queue: .main) { [weak self] note in
            let pid = (note.object as? String).flatMap(Int32.init)
            Task { @MainActor [weak self] in
                guard let self, let pid, self.sessions[pid] != nil else { return }
                self.readyVersions[pid, default: 0] += 1
                self.applied.removeValue(forKey: pid)
                self.unsupportedPIDs.remove(pid)
                self.schedule(pid: pid)
            }
        })
    }

    func update(sessions: [Int32: String], enabled: Bool) {
        let changed = self.enabled != enabled
        self.sessions = sessions
        self.enabled = enabled
        applied = applied.filter { sessions[$0.key] != nil }
        readyVersions = readyVersions.filter { sessions[$0.key] != nil }
        unsupportedPIDs.formIntersection(sessions.keys)
        for pid in sessions.keys where changed || (applied[pid] == nil && !unsupportedPIDs.contains(pid)) { schedule(pid: pid) }
    }

    private func schedule(pid: Int32) {
        guard tasks[pid] == nil, sessions[pid] != nil else { return }
        tasks[pid] = Task { @MainActor [weak self] in
            guard let self else { return }
            repeat {
                let desired = enabled
                let version = readyVersions[pid, default: 0]
                let response = await request(pid: pid, enabled: desired)
                guard sessions[pid] != nil, !Task.isCancelled else { break }
                if response == nil, readyVersions[pid, default: 0] != version { continue }
                if let response { applied[pid] = response; unsupportedPIDs.remove(pid) }
                else { unsupportedPIDs.insert(pid) }
                if sessions[pid] == nil || desired == enabled { break }
            } while !Task.isCancelled
            tasks.removeValue(forKey: pid)
            onChange?()
        }
    }

    private func request(pid: Int32, enabled: Bool) async -> Bool? {
        let token = UUID().uuidString
        return await withCheckedContinuation { continuation in
            requests[token] = Request(pid: pid, continuation: continuation)
            DistributedNotificationCenter.default().postNotificationName(.init("local.zexin.MacToolbox.WindowBridge.Command"), object: String(pid), userInfo: ["token": token, "enabled": enabled], deliverImmediately: true)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
                self?.requests.removeValue(forKey: token)?.continuation.resume(returning: nil)
            }
        }
    }

    func stop() {
        for observer in observers { DistributedNotificationCenter.default().removeObserver(observer) }
        observers.removeAll()
        for task in tasks.values { task.cancel() }
        let waiting = requests
        requests.removeAll()
        for request in waiting.values { request.continuation.resume(returning: nil) }
    }
}
