import Foundation

public enum ScrcpyCommand {
    public static func arguments(for device: ADBDevice, placement: WindowPlacement? = nil, windowTitle: String? = nil) -> [String] {
        var arguments = ["--serial", device.serial, "--window-title", windowTitle ?? "Android Mirror · \(device.name)"]
        if let placement, placement.isUsable {
            arguments += ["--window-x", String(placement.x), "--window-y", String(placement.y),
                          "--window-width", String(placement.width), "--window-height", String(placement.height)]
        }
        return arguments
    }
}

public struct ExistingMirror {
    public struct Occupancy: Sendable {
        public var occupied: Set<String> = []
        public var ambiguousUSB = false
        public var bindings: [Int32: String] = [:]
        public var sessions: [Int32: String] = [:]

    }
    private var bindings: [Int32: String] = [:]
    public init() { }

    /// Input is limited to command lines of processes named scrcpy by the host
    /// adapter. The first-token check also prevents matching incidental mentions.
    public static func parse(commandLines: [String], devices: [ADBDevice]) -> Set<String> {
        var tracker = ExistingMirror()
        let processes = Dictionary(uniqueKeysWithValues: commandLines.enumerated().map { (Int32($0.offset + 1), $0.element) })
        return tracker.inspect(commandLines: processes, devices: devices).occupied
    }

    public mutating func inspect(commandLines: [Int32: String], devices: [ADBDevice]) -> Occupancy {
        bindings = bindings.filter { commandLines[$0.key] != nil }
        let eligible = devices.filter { $0.isUSB && $0.state == .device }
        let usbSerials = Set(devices.filter(\.isUSB).map(\.serial))
        let nonWindowFlags: Set<String> = ["--no-window", "--window-borderless", "--no-video", "--no-video-playback", "--no-playback", "-N"]
        var result = Occupancy()
        for (pid, line) in commandLines {
            let args = line.split(whereSeparator: \.isWhitespace).map(String.init)
            guard let executable = args.first,
                  URL(fileURLWithPath: executable).lastPathComponent == "scrcpy" else { continue }
            let observesGeometry = !args.contains(where: { nonWindowFlags.contains($0) })
            var serial: String?
            for (index, arg) in args.enumerated().dropFirst() {
                if arg.hasPrefix("--serial=") { serial = String(arg.dropFirst(9)); break }
                if (arg == "--serial" || arg == "-s"), index + 1 < args.count { serial = args[index + 1]; break }
                if arg.hasPrefix("-s"), !arg.hasPrefix("--"), arg.count > 2 { serial = String(arg.dropFirst(2)); break }
            }
            if let serial {
                bindings[pid] = serial
                result.sessions[pid] = serial
                if observesGeometry && usbSerials.contains(serial) { result.bindings[pid] = serial }
                result.occupied.insert(serial)
            }
            else if !args.contains("--select-tcpip") && !args.contains("-e") && !args.contains("--otg") {
                if let bound = bindings[pid] {
                    result.sessions[pid] = bound
                    result.occupied.insert(bound)
                    if observesGeometry && usbSerials.contains(bound) { result.bindings[pid] = bound }
                }
                else if eligible.count == 1 {
                    bindings[pid] = eligible[0].serial
                    result.sessions[pid] = eligible[0].serial
                    if observesGeometry { result.bindings[pid] = eligible[0].serial }
                    result.occupied.insert(eligible[0].serial)
                } else if eligible.count > 1 {
                    // Suppress uncertain automatic duplicates separately; never
                    // report every phone occupied or disable their manual actions.
                    result.ambiguousUSB = true
                }
            }
        }
        return result
    }
}
