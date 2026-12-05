import Foundation
import Darwin

/// Event-driven ADB adapter. A single reader drains every byte through EOF;
/// process termination cannot overtake a buffered disconnect frame.
@MainActor public final class ADBWatcher {
    public var onSnapshot: (([ADBDevice]) -> Void)?
    public var onError: ((String) -> Void)?
    private let ioQueue = DispatchQueue(label: "local.zexin.MacToolbox.adb", qos: .utility)
    private var process: Process?
    private var reader: FileHandle?
    private var decoder = ADBFrameDecoder()
    private var connectionID: UUID?
    private var executable: URL?
    private var environment: [String: String]?
    private var retry: Task<Void, Never>?
    private var shouldRun = false

    public init() { }

    public func start(adb: URL, environment: [String: String]? = nil) {
        stop()
        executable = adb
        self.environment = environment
        shouldRun = true
        connect()
    }

    public func stop() {
        shouldRun = false
        retry?.cancel()
        retry = nil
        closeConnection()
    }

    private func closeConnection() {
        connectionID = nil
        if process?.isRunning == true { process?.terminate() }
        try? reader?.close()
        reader = nil
        process = nil
    }

    private func connect() {
        guard shouldRun, let executable else { return }
        decoder = ADBFrameDecoder()
        let id = UUID()
        connectionID = id
        let child = Process()
        let pipe = Pipe()
        child.executableURL = executable
        child.arguments = ["track-devices", "-l"]
        child.environment = environment
        child.standardOutput = pipe
        child.standardError = FileHandle.nullDevice
        process = child
        let handle = pipe.fileHandleForReading
        reader = handle
        do {
            try child.run()
            // FileHandle.read(upToCount:) may wait to fill a pipe buffer on this
            // Foundation version. POSIX read returns each available event batch.
            // A duplicate descriptor cannot be reused by a new connection while
            // this reader is draining the old one after stop/reconnect.
            let descriptor = dup(handle.fileDescriptor)
            guard descriptor >= 0 else {
                connectionEnded(id: id, message: "Could not read the phone connection. Retrying…")
                return
            }
            ioQueue.async { [weak self] in
                defer { Darwin.close(descriptor) }
                var buffer = [UInt8](repeating: 0, count: 65_536)
                while true {
                    let count = buffer.withUnsafeMutableBytes { Darwin.read(descriptor, $0.baseAddress, $0.count) }
                    if count > 0 {
                        let data = Data(buffer.prefix(count))
                        // Recapture at each hop so Swift 6.1 does not transfer
                        // the reader closure's mutable weak-reference storage.
                        DispatchQueue.main.async { [weak self] in self?.receive(data, id: id) }
                    } else if count < 0 && errno == EINTR { continue }
                    else { break }
                }
                DispatchQueue.main.async { [weak self] in
                    self?.connectionEnded(id: id, message: "Phone connection service ended. Retrying…")
                }
            }
        } catch { connectionEnded(id: id, message: "Could not connect to the phone. Retrying…") }
    }

    private func receive(_ data: Data, id: UUID) {
        guard connectionID == id, shouldRun else { return }
        do {
            for snapshot in try decoder.append(data) {
                guard connectionID == id else { return }
                onSnapshot?(ADBDevice.parseList(snapshot))
            }
        } catch { connectionEnded(id: id, message: "Invalid phone connection data. Detecting again…") }
    }

    private func connectionEnded(id: UUID, message: String) {
        guard connectionID == id, shouldRun else { return }
        closeConnection()
        onError?(message)
        retry?.cancel()
        retry = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .seconds(3)) } catch { return }
            guard !Task.isCancelled else { return }
            self?.connect()
        }
    }
}
