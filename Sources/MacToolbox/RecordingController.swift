import AppKit
import AVFoundation
import Darwin
import ToolboxCore

private final class RecordingProgress: @unchecked Sendable {
    private let lock = NSLock()
    private var tail = ""
    private var announced = false
    func append(_ data: Data) -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard !announced else { return false }
        let text = tail + String(decoding: data, as: UTF8.self)
        announced = text.contains("Recording started")
        tail = String(text.suffix(128))
        return announced
    }
}

@MainActor final class RecordingController {
    enum Phase { case idle, preparing, recording, stopping }
    private struct Session {
        let id: UUID
        let serial: String
        let process: Process
        let file: URL
        let requestedAt: Double
        let output: Pipe
        var recordingAt: Double?
        var expectedStop = false
        var interrupted = false
    }
    var onChange: (() -> Void)?
    private(set) var phase: Phase = .idle
    private var errorMessageKey: String?
    var errorMessage: String? { errorMessageKey.map { L10n.text($0) } }
    private(set) var lastRecording: URL?
    let directory: URL
    private let bridge: URL?
    private var session: Session?
    private var timer: Timer?
    private var canStart = true
    var isActive: Bool { phase != .idle }
    var processID: Int32? { session?.process.processIdentifier }
    var serial: String? { session?.serial }
    var actionTitle: String {
        switch phase {
        case .idle: L10n.text("Start Recording")
        case .preparing: L10n.text("Stop Recording · Preparing…")
        case .recording: L10n.format("Stop Recording · %@", RecordingCommand.elapsedText(Int(ProcessInfo.processInfo.systemUptime - (session?.recordingAt ?? ProcessInfo.processInfo.systemUptime))))
        case .stopping: L10n.text("Saving recording…")
        }
    }

    init(directory: URL? = nil, bridge: URL? = Bundle.main.url(forResource: "WindowBridge", withExtension: "dylib")) {
        self.directory = directory ?? FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask).first!.appendingPathComponent("Mac 工具箱", isDirectory: true)
        self.bridge = bridge
    }

    @discardableResult func start(device: ADBDevice, scrcpy: URL, adb: URL) -> Bool {
        guard canStart, !isActive else { return false }
        errorMessageKey = nil
        let file = RecordingCommand.fileURL(directory: directory, date: Date())
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            let fd = Darwin.open(file.path, O_WRONLY | O_CREAT | O_EXCL, 0o600)
            guard fd >= 0 else { throw CocoaError(.fileWriteUnknown) }
            Darwin.close(fd)
        } catch {
            errorMessageKey = "Could not create the recording. Check the folder and free disk space."
            onChange?()
            return false
        }
        let process = Process()
        let id = UUID()
        process.executableURL = scrcpy
        process.arguments = RecordingCommand.arguments(serial: device.serial, file: file)
        process.environment = WindowBridgeEnvironment.applying(to: ToolPaths.environment(adb: adb), bridge: bridge, pin: false, recorderParent: ProcessInfo.processInfo.processIdentifier)
        let output = Pipe()
        let progress = RecordingProgress()
        output.fileHandleForReading.readabilityHandler = { [weak self] handle in
            var bytes = [UInt8](repeating: 0, count: 4096)
            let count = Darwin.read(handle.fileDescriptor, &bytes, bytes.count)
            if count <= 0 { handle.readabilityHandler = nil; return }
            guard progress.append(Data(bytes.prefix(count))) else { return }
            Task { @MainActor [weak self] in self?.started(id: id) }
        }
        process.standardOutput = output
        process.standardError = output
        process.terminationHandler = { [weak self] _ in
            Task { @MainActor [weak self] in await self?.finished(id: id) }
        }
        do {
            try process.run()
            session = Session(id: id, serial: device.serial, process: process, file: file, requestedAt: ProcessInfo.processInfo.systemUptime, output: output)
            phase = .preparing
            let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
                Task { @MainActor [weak self] in self?.tick(id: id) }
            }
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
            onChange?()
            return true
        } catch {
            process.terminationHandler = nil
            output.fileHandleForReading.readabilityHandler = nil
            try? output.fileHandleForReading.close()
            try? output.fileHandleForWriting.close()
            try? FileManager.default.removeItem(at: file)
            errorMessageKey = "Could not start recording. Check the phone connection and retry."
            onChange?()
            return false
        }
    }

    func stopRecording(unexpected: Bool = false) {
        guard let session else { return }
        if unexpected { self.session?.interrupted = true }
        guard phase == .preparing || phase == .recording else { return }
        if !unexpected { self.session?.expectedStop = true }
        phase = .stopping
        timer?.invalidate()
        timer = nil
        if session.process.isRunning { session.process.interrupt() }
        let id = session.id
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
            guard let self, self.session?.id == id, session.process.isRunning else { return }
            session.process.terminate()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                if session.process.isRunning { Darwin.kill(session.process.processIdentifier, SIGKILL) }
            }
        }
        onChange?()
    }

    func prepareToQuit() { canStart = false; stopRecording() }
    func stop() { timer?.invalidate(); timer = nil; stopRecording() }

    func showDirectory() {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            NSWorkspace.shared.open(directory)
        } catch { errorMessageKey = "Could not open the recordings folder"; onChange?() }
    }

    private func started(id: UUID) {
        guard var session, session.id == id, phase == .preparing else { return }
        session.recordingAt = ProcessInfo.processInfo.systemUptime
        self.session = session
        phase = .recording
        onChange?()
    }

    private func tick(id: UUID) {
        guard let session, session.id == id else { return }
        if phase == .preparing && ProcessInfo.processInfo.systemUptime - session.requestedAt > 15 {
            errorMessageKey = "Recording did not start. Check the phone connection and retry."
            stopRecording(unexpected: true)
        }
        onChange?()
    }

    private func finished(id: UUID) async {
        guard let session, session.id == id else { return }
        phase = .stopping
        timer?.invalidate()
        timer = nil
        session.output.fileHandleForReading.readabilityHandler = nil
        onChange?()
        let usable = await Self.isUsableRecording(at: session.file)
        guard self.session?.id == id else { return }
        if usable {
            lastRecording = session.file
            let expectedStop = self.session?.expectedStop == true
            let normalExit = (session.process.terminationReason == .exit && session.process.terminationStatus == 0)
                || (expectedStop && session.process.terminationReason == .uncaughtSignal && session.process.terminationStatus == SIGINT)
            if !expectedStop || self.session?.interrupted == true || !normalExit {
                errorMessageKey = errorMessageKey ?? "Recording ended early. The playable part was kept in the recordings folder."
            }
        }
        else {
            errorMessageKey = "Recording was not saved completely. Check the recordings folder."
            let size = (try? FileManager.default.attributesOfItem(atPath: session.file.path)[.size] as? NSNumber)?.intValue ?? 0
            if size <= 32 { try? FileManager.default.removeItem(at: session.file) }
        }
        self.session = nil
        phase = .idle
        onChange?()
    }

    // Older SDKs do not make AVAssetTrack Sendable. Keep AVFoundation objects
    // in a nonisolated async context and return only a value to the main actor.
    private nonisolated static func isUsableRecording(at file: URL) async -> Bool {
        let asset = AVURLAsset(url: file)
        do {
            let duration = try await asset.load(.duration)
            let tracks = try await asset.loadTracks(withMediaType: .video)
            return !tracks.isEmpty && duration.seconds.isFinite && duration.seconds > 0
        } catch { return false }
    }
}
