import Foundation
import CryptoKit

enum WindowBridgeEnvironment {
    static func applying(to environment: [String: String], bridge: URL?, pin: Bool, recorderParent: Int32? = nil) -> [String: String] {
        guard let source = bridge, let bridge = immutableCopy(of: source) else { return environment }
        var result = environment
        var libraries = (result["DYLD_INSERT_LIBRARIES"] ?? "").split(separator: ":").map(String.init)
        if !libraries.contains(bridge.path) { libraries.append(bridge.path) }
        result["DYLD_INSERT_LIBRARIES"] = libraries.joined(separator: ":")
        result["MAC_TOOLBOX_BRIDGE_PATH"] = bridge.path
        result["MAC_TOOLBOX_PIN_ON_TOP"] = pin ? "1" : "0"
        if let recorderParent { result["MAC_TOOLBOX_RECORDER_PARENT"] = String(recorderParent) }
        return result
    }

    /// Loaded Mach-O images must never be overwritten during an app update.
    /// Content-addressed copies also protect windows started from dist/ while
    /// a developer rebuilds that app bundle.
    private static func immutableCopy(of source: URL) -> URL? {
        guard let data = try? Data(contentsOf: source) else { return nil }
        let identity = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        let roots = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask) + [FileManager.default.temporaryDirectory]
        for root in roots {
            let directory = root.appendingPathComponent("local.zexin.MacToolbox/WindowBridge", isDirectory: true)
            let destination = directory.appendingPathComponent(identity + ".dylib")
            do {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
                if !FileManager.default.fileExists(atPath: destination.path) {
                    let temporary = directory.appendingPathComponent(UUID().uuidString + ".dylib")
                    defer { try? FileManager.default.removeItem(at: temporary) }
                    try data.write(to: temporary)
                    try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: temporary.path)
                    do { try FileManager.default.moveItem(at: temporary, to: destination) }
                    catch { if !FileManager.default.fileExists(atPath: destination.path) { throw error } }
                }
                if try Data(contentsOf: destination) == data { return destination }
            } catch { continue }
        }
        return nil
    }
}
