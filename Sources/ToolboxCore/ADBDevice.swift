import Foundation

public struct ADBDevice: Equatable, Sendable {
    public enum State: String, Sendable { case device, unauthorized, offline, recovery, sideload, bootloader }
    public let serial: String
    public let state: State
    public let usbPath: String?
    public let model: String?

    public init(serial: String, state: State, usbPath: String?, model: String?) {
        self.serial = serial
        self.state = state
        self.usbPath = usbPath
        self.model = model
    }

    public var isUSB: Bool { usbPath != nil && !serial.hasPrefix("emulator-") }
    public var name: String { model?.replacingOccurrences(of: "_", with: " ") ?? "Android phone" }

    public static func parseList(_ text: String) -> [ADBDevice] {
        text.split(whereSeparator: \.isNewline).compactMap { line in
            let fields = line.split(whereSeparator: \.isWhitespace).map(String.init)
            guard fields.count >= 2, let state = State(rawValue: fields[1]) else { return nil }
            func field(_ prefix: String) -> String? {
                fields.dropFirst(2).first(where: { $0.hasPrefix(prefix) }).map { String($0.dropFirst(prefix.count)) }
            }
            return ADBDevice(serial: fields[0], state: state, usbPath: field("usb:"), model: field("model:"))
        }
    }
}
