import Foundation

#if canImport(CoreGraphics)
    import CoreGraphics
#endif

public struct BarPlace: Equatable, Sendable {
    private static let firstGap: CGFloat = 24

    public let bottomCenter: CGPoint

    public init(_ frame: CGRect) { bottomCenter = CGPoint(x: frame.midX, y: frame.minY) }

    public init(firstOn screen: CGRect) {
        bottomCenter = CGPoint(x: screen.midX, y: screen.minY + BarPlace.firstGap)
    }

    public init?(_ saved: [Double]) {
        guard saved.count == 2, saved.allSatisfy(\.isFinite) else { return nil }
        bottomCenter = CGPoint(x: saved[0], y: saved[1])
    }

    public var saved: [Double] { [Double(bottomCenter.x), Double(bottomCenter.y)] }

    public func moved(right: CGFloat, up: CGFloat) -> BarPlace {
        BarPlace(CGRect(x: bottomCenter.x + right, y: bottomCenter.y + up, width: 0, height: 0))
    }

    public func frame(_ size: CGSize) -> CGRect {
        CGRect(origin: CGPoint(x: bottomCenter.x - size.width / 2, y: bottomCenter.y), size: size)
    }

    public func frame(_ size: CGSize, keptOn screens: [CGRect]) -> CGRect {
        guard let screen = screens.min(by: { distance(to: $0) < distance(to: $1) }) else { return frame(size) }
        var frame = frame(size)
        frame.origin.x = max(screen.minX, min(frame.minX, screen.maxX - size.width))
        frame.origin.y = max(screen.minY, min(frame.minY, screen.maxY - size.height))
        return frame
    }

    private func distance(to screen: CGRect) -> CGFloat {
        let right = max(screen.minX - bottomCenter.x, 0, bottomCenter.x - screen.maxX)
        let up = max(screen.minY - bottomCenter.y, 0, bottomCenter.y - screen.maxY)
        return right * right + up * up
    }
}
