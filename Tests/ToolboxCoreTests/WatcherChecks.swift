import Foundation
import ToolboxCore

@MainActor enum WatcherChecks {
    // A real short-lived producer writes a final disconnect and exits. The next
    // producer immediately reports the same serial; EOF must not overtake bytes.
    static func drainsFinalDisconnectBeforeRetry() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("MacToolboxChecks-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let script = directory.appendingPathComponent("fake-adb")
        let source = """
        #!/bin/sh
        if [ ! -f "$TOOLBOX_FIXTURE_DIR/seen" ]; then
            /usr/bin/touch "$TOOLBOX_FIXTURE_DIR/seen"
            printf '0015PHONE device usb:1-1\\n0000'
            exit 0
        fi
        printf '0015PHONE device usb:1-1\\n'
        exec /bin/sleep 30
        """
        try Data(source.utf8).write(to: script)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: script.path)
        var snapshots: [[String]] = []
        let watcher = ADBWatcher()
        watcher.onSnapshot = { snapshots.append($0.map(\.serial)) }
        watcher.start(adb: script, environment: ["TOOLBOX_FIXTURE_DIR": directory.path])
        defer { watcher.stop() }
        for _ in 0..<120 {
            if snapshots.count >= 3 { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        expectEqual(snapshots, [["PHONE"], [], ["PHONE"]])
    }
}
