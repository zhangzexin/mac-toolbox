import Foundation

/// The adb CLI exposes host:track-devices-l as 4-hex-byte-count framed UTF-8.
public struct ADBFrameDecoder: Sendable {
    public enum DecodeError: Error { case invalidLength, invalidUTF8 }
    private var buffer: [UInt8] = []
    public init() { }

    public mutating func append(_ data: Data) throws -> [String] {
        buffer.append(contentsOf: data)
        var frames: [String] = []
        while buffer.count >= 4 {
            let prefix = buffer.prefix(4)
            guard prefix.allSatisfy({ (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0) }),
                  let length = Int(String(decoding: prefix, as: UTF8.self), radix: 16) else {
                throw DecodeError.invalidLength
            }
            guard buffer.count >= 4 + length else { break }
            guard let payload = String(bytes: buffer[4..<(4 + length)], encoding: .utf8) else {
                throw DecodeError.invalidUTF8
            }
            frames.append(payload)
            buffer.removeFirst(4 + length)
        }
        return frames
    }
}
