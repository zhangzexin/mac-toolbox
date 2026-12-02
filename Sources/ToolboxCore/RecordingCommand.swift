import Foundation

public enum RecordingCommand {
    public static func arguments(serial: String, file: URL) -> [String] {
        // Keep only the activity channel enabled: no keys, mouse, clipboard or
        // startup power change. This prevents idle sleep while recording.
        ["--serial", serial, "--no-playback", "--no-window", "--keyboard=disabled", "--mouse=disabled", "--no-clipboard-autosync", "--keep-active", "--no-power-on", "--no-audio", "--record", file.path]
    }
    public static func fileURL(directory: URL, date: Date, id: UUID = UUID()) -> URL {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        return directory.appendingPathComponent("Android_\(formatter.string(from: date))_\(id.uuidString.prefix(8)).mp4")
    }
    public static func elapsedText(_ seconds: Int) -> String {
        let total = max(0, seconds)
        if total >= 3600 { return String(format: "%02d:%02d:%02d", total / 3600, total / 60 % 60, total % 60) }
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}
