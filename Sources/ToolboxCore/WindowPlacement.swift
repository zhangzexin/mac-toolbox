import Foundation
import CoreGraphics

/// SDL coordinates describe the top-left of the content area, excluding the
/// macOS titlebar. Quartz window bounds include that titlebar.
public struct WindowPlacement: Codable, Equatable, Sendable {
    public let x: Int
    public let y: Int
    public let width: Int
    public let height: Int

    public init(x: Int, y: Int, width: Int, height: Int) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public var isUsable: Bool {
        (-32767...32767).contains(x) && (-32767...32767).contains(y)
            && (16...16384).contains(width) && (16...16384).contains(height)
    }

    public init?(frame: CGRect, titleBarHeight: Int, displayBounds: [CGRect] = []) {
        guard (0...160).contains(titleBarHeight),
              [frame.minX, frame.minY, frame.width, frame.height].allSatisfy(\.isFinite),
              (-32767.0...32767.0).contains(frame.minX),
              (-32767.0...32767.0).contains(frame.minY + CGFloat(titleBarHeight)),
              (16.0...16384.0).contains(frame.width),
              (16.0...16384.0).contains(frame.height - CGFloat(titleBarHeight)) else { return nil }
        let isFullscreen = displayBounds.contains {
            abs($0.minX - frame.minX) <= 1 && abs($0.minY - frame.minY) <= 1
                && abs($0.width - frame.width) <= 1 && abs($0.height - frame.height) <= 1
        }
        guard !isFullscreen else { return nil }
        self.init(x: Int(frame.minX.rounded()), y: Int(frame.minY.rounded()) + titleBarHeight,
                  width: Int(frame.width.rounded()), height: Int(frame.height.rounded()) - titleBarHeight)
        guard isUsable else { return nil }
    }

    public func fitted(to visibleScreens: [CGRect], titleBarHeight: Int) -> WindowPlacement? {
        guard isUsable, (0...160).contains(titleBarHeight) else { return nil }
        let screens = visibleScreens.filter {
            [$0.minX, $0.minY, $0.width, $0.height].allSatisfy(\.isFinite)
                && $0.width >= 16 && $0.height >= CGFloat(titleBarHeight + 16)
        }
        guard let first = screens.first else { return nil }
        let frame = CGRect(x: x, y: y - titleBarHeight, width: width, height: height + titleBarHeight)
        let center = CGPoint(x: frame.midX, y: frame.midY)
        // Keep intentional edge placements and negative external-display
        // coordinates exactly while their screen is still present.
        if screens.contains(where: { $0.contains(center) }) { return self }
        var target = first
        func area(_ rectangle: CGRect) -> CGFloat {
            let intersection = frame.intersection(rectangle)
            return intersection.isNull ? 0 : intersection.width * intersection.height
        }
        for screen in screens.dropFirst() where area(screen) > area(target) { target = screen }
        let factor = min(1, Double(target.width) / Double(width), Double(target.height - CGFloat(titleBarHeight)) / Double(height))
        let w = Int((Double(width) * factor).rounded(.down))
        let h = Int((Double(height) * factor).rounded(.down))
        let adjusted = WindowPlacement(
            x: Int(min(max(CGFloat(x), target.minX), target.maxX - CGFloat(w)).rounded()),
            y: Int(min(max(CGFloat(y), target.minY + CGFloat(titleBarHeight)), target.maxY - CGFloat(h)).rounded()),
            width: w, height: h
        )
        return adjusted.isUsable ? adjusted : nil
    }
}
