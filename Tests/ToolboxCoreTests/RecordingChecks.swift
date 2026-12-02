import Foundation
import ToolboxCore

@MainActor enum RecordingChecks {
    static var cases: [(String, () throws -> Void)] { [
        ("testRecorderUsesLiteralPathAndDoesNotControlExistingMirror", {
            let url = URL(fileURLWithPath: "/tmp/影片 folder/a ; $(test).mp4")
            let args = RecordingCommand.arguments(serial: "PHONE;untrusted", file: url)
            expectEqual(Array(args.prefix(2)), ["--serial", "PHONE;untrusted"])
            for flag in ["--no-playback", "--no-window", "--keyboard=disabled", "--mouse=disabled", "--no-clipboard-autosync", "--keep-active", "--no-power-on", "--no-audio"] { expect(args.contains(flag)) }
            let index = args.firstIndex(of: "--record")
            expect(index != nil)
            if let index { expectEqual(args[index + 1], url.path) }
            expect(!args.contains("--turn-screen-off"))
        }),
        ("testRecordingsNeverReuseNameAtSameTimestamp", {
            let root = URL(fileURLWithPath: "/tmp/recordings")
            let date = Date(timeIntervalSince1970: 1234567890)
            let first = RecordingCommand.fileURL(directory: root, date: date)
            let second = RecordingCommand.fileURL(directory: root, date: date)
            expect(first != second)
            expectEqual(first.deletingLastPathComponent().path, root.path)
            expectEqual(first.pathExtension, "mp4")
            expect(!first.lastPathComponent.contains(":"))
        }),
        ("testRecordingElapsedTimeCoversLongSessions", {
            expectEqual(RecordingCommand.elapsedText(-2), "00:00")
            expectEqual(RecordingCommand.elapsedText(65), "01:05")
            expectEqual(RecordingCommand.elapsedText(3601), "01:00:01")
        })
    ] }
}
