import Foundation
import ToolboxCore

struct ToolPaths {
    let adb: URL?
    let scrcpy: URL?

    static func discover() -> ToolPaths {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let path = (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":").map(String.init)
        func find(_ name: String, preferred: [String]) -> URL? {
            (preferred + path.map { $0 + "/" + name })
                .first(where: { FileManager.default.isExecutableFile(atPath: $0) })
                .map { URL(fileURLWithPath: $0) }
        }
        return ToolPaths(
            adb: find("adb", preferred: [home + "/Library/Android/sdk/platform-tools/adb", "/opt/homebrew/bin/adb", "/usr/local/bin/adb"]),
            scrcpy: find("scrcpy", preferred: ["/opt/homebrew/bin/scrcpy", "/usr/local/bin/scrcpy"])
        )
    }

    static func environment(adb: URL) -> [String: String] {
        var environment = ProcessInfo.processInfo.environment
        environment["ADB"] = adb.path
        environment["PATH"] = [adb.deletingLastPathComponent().path, "/opt/homebrew/bin", "/usr/local/bin", environment["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"].joined(separator: ":")
        return environment
    }
}

enum ProcessSupport {
    /// Read only the named process commands, rather than enumerating unrelated
    /// applications or copying their command arguments into logs.
    static func mirrorCommands() -> [Int32: String] {
        let pids = output("/usr/bin/pgrep", ["-x", "scrcpy"])
            .split(whereSeparator: \.isWhitespace).filter { Int32($0) != nil }.joined(separator: ",")
        guard !pids.isEmpty else { return [:] }
        let commands = output("/bin/ps", ["-p", pids, "-o", "pid=,command="])
        return commands.split(whereSeparator: \.isNewline).reduce(into: [:]) { result, line in
            let fields = line.split(maxSplits: 1, whereSeparator: \.isWhitespace)
            if fields.count == 2, let pid = Int32(fields[0]) { result[pid] = String(fields[1]) }
        }
    }

    private static func output(_ executable: String, _ arguments: [String]) -> String {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return String(decoding: data, as: UTF8.self)
        } catch { return "" }
    }
}
