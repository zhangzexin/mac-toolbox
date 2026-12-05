import Foundation
import Darwin
import ToolboxCore

/// Uses scrcpy's device power implementation without interrupting video or
/// sending UI shortcuts. A keep-active heartbeat avoids changing phone settings.
@MainActor final class PhoneScreenController {
    private enum Action {
        case power(Bool), activity
        var isPower: Bool { if case .power = self { return true }; return false }
        var argument: String {
            switch self { case .power(let off): off ? "off" : "on"; case .activity: "activity" }
        }
    }
    private struct RemoteFiles { let helper: String; let server: String }
    var onChange: (() -> Void)?
    private var errorMessageKey: String?
    var errorMessage: String? { errorMessageKey.map { L10n.text($0) } }
    var isBusy: Bool { worker != nil }
    var isApplyingPower: Bool { applying != nil || pending.values.contains(where: \.isPower) }
    private let helper: URL?
    private var adb: URL?
    private var server: URL?
    private var policy = ScreenPowerPolicy()
    private var sessions: [Int32: String] = [:]
    private var readySerials: Set<String> = []
    private var turnScreenOff = false
    private var quitting = false
    private var pending: [String: Action] = [:]
    private var worker: Task<Void, Never>?
    private var currentProcess: Process?
    private var applying: (serial: String, off: Bool)?
    private var heartbeat: Timer?
    private var remoteFiles: [String: RemoteFiles] = [:]

    init(helper: URL? = Bundle.main.url(forResource: "PhoneScreenPower", withExtension: "jar")) { self.helper = helper }

    func update(sessions: [Int32: String], readySerials: Set<String>, turnScreenOff: Bool, adb: URL?, scrcpy: URL?) {
        guard !quitting else { return }
        self.sessions = sessions
        self.readySerials = readySerials
        self.turnScreenOff = turnScreenOff
        self.adb = adb
        let override = ProcessInfo.processInfo.environment["SCRCPY_SERVER_PATH"].map { URL(fileURLWithPath: $0) }
        let relative = scrcpy?.resolvingSymlinksInPath().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("share/scrcpy/scrcpy-server")
        server = [override, relative, URL(fileURLWithPath: "/opt/homebrew/share/scrcpy/scrcpy-server"), URL(fileURLWithPath: "/usr/local/share/scrcpy/scrcpy-server")].compactMap { $0 }.first { FileManager.default.isReadableFile(atPath: $0.path) }
        enqueue(policy.update(sessions: sessions, readySerials: readySerials, turnScreenOff: turnScreenOff))
        if turnScreenOff && !sessions.isEmpty {
            if heartbeat == nil {
                let timer = Timer(timeInterval: 5, repeats: true) { [weak self] _ in
                    Task { @MainActor [weak self] in self?.keepActive() }
                }
                RunLoop.main.add(timer, forMode: .common)
                heartbeat = timer
            }
        } else { suspendActivity() }
    }

    func suspendActivity() {
        heartbeat?.invalidate()
        heartbeat = nil
        pending = pending.filter { $0.value.isPower }
    }

    func prepareToQuit() {
        quitting = true
        suspendActivity()
        pending.removeAll()
        var restore = policy.restoreAll()
        if let applying, applying.off { restore[applying.serial] = false }
        enqueue(restore)
    }

    func stop() {
        quitting = true
        suspendActivity()
        pending.removeAll()
        worker?.cancel()
        if currentProcess?.isRunning == true { currentProcess?.terminate() }
    }

    private func keepActive() {
        guard !quitting, turnScreenOff else { return }
        for serial in Set(sessions.values).intersection(readySerials) where pending[serial] == nil {
            pending[serial] = .activity
        }
        startWorker()
    }

    private func enqueue(_ changes: [String: Bool]) {
        guard !changes.isEmpty else { return }
        errorMessageKey = nil
        pending.merge(changes.mapValues { .power($0) }, uniquingKeysWith: { _, latest in latest })
        startWorker()
        onChange?()
    }

    private func startWorker() {
        guard worker == nil, !pending.isEmpty else { return }
        worker = Task { @MainActor [weak self] in
            guard let self else { return }
            await drain()
        }
    }

    private func drain() async {
        while !Task.isCancelled, let (serial, action) = pending.first(where: { $0.value.isPower }) ?? pending.first {
            pending.removeValue(forKey: serial)
            switch action {
            case .power(let off): applying = (serial, off)
            case .activity:
                guard !quitting, turnScreenOff, readySerials.contains(serial), sessions.values.contains(serial) else { continue }
            }
            let success = await apply(serial: serial, action: action)
            applying = nil
            if case .power(let off) = action { policy.completed(serial: serial, turnScreenOff: off, success: success) }
            if !success { errorMessageKey = "Phone screen setting failed. Check USB and toggle again." }
            if !quitting {
                let changes = policy.update(sessions: sessions, readySerials: readySerials, turnScreenOff: turnScreenOff)
                pending.merge(changes.mapValues { .power($0) }, uniquingKeysWith: { _, latest in latest })
            }
        }
        worker = nil
        onChange?()
    }

    private func apply(serial: String, action: Action) async -> Bool {
        guard let adb, let server, let helper, FileManager.default.isReadableFile(atPath: helper.path) else { return false }
        let target = ["-s", serial]
        let files: RemoteFiles
        if let cached = remoteFiles[serial] { files = cached }
        else {
            let prefix = "/data/local/tmp/mac-toolbox-screen-" + UUID().uuidString.lowercased()
            files = RemoteFiles(helper: prefix + ".jar", server: prefix + "-server.jar")
            guard await run(adb, target + ["push", helper.path, files.helper]),
                  await run(adb, target + ["push", server.path, files.server]) else {
                _ = await run(adb, target + ["shell", "rm", "-f", files.helper, files.server], timeout: 2)
                return false
            }
            remoteFiles[serial] = files
        }
        let success = await run(adb, target + ["shell", "CLASSPATH=\(files.helper):\(files.server)", "app_process", "/", "local.zexin.toolbox.ScreenPower", action.argument])
        if !success || action.argument == "on" {
            _ = await run(adb, target + ["shell", "rm", "-f", files.helper, files.server], timeout: 2)
            remoteFiles.removeValue(forKey: serial)
        }
        return success
    }

    private func run(_ executable: URL, _ arguments: [String], timeout: Double = 4) async -> Bool {
        guard !Task.isCancelled else { return false }
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        currentProcess = process
        let success = await withCheckedContinuation { continuation in
            process.terminationHandler = { child in
                let ok = child.terminationStatus == 0
                Task { @MainActor in continuation.resume(returning: ok) }
            }
            do {
                try process.run()
                DispatchQueue.main.asyncAfter(deadline: .now() + timeout) {
                    guard process.isRunning else { return }
                    process.terminate()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        if process.isRunning { Darwin.kill(process.processIdentifier, SIGKILL) }
                    }
                }
            } catch {
                process.terminationHandler = nil
                continuation.resume(returning: false)
            }
        }
        currentProcess = nil
        return success
    }
}
