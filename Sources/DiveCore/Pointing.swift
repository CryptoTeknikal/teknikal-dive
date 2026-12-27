import Foundation

#if canImport(CoreGraphics)
import CoreGraphics
#endif

public enum Glide {
    private static let shortest = 0.1
    private static let longest = 0.28
    private static let speed = 6000.0

    public static func seconds(from start: CGPoint, to end: CGPoint) -> Double {
        min(longest, shortest + Double(hypot(end.x - start.x, end.y - start.y)) / speed)
    }
}

public struct LabelSide: Equatable, Sendable {
    public let isLeft: Bool
    public let isAbove: Bool

    public init(isLeft: Bool, isAbove: Bool) {
        self.isLeft = isLeft
        self.isAbove = isAbove
    }

    public init(tip: CGPoint, room: CGSize, screen: CGRect) {
        isLeft = tip.x + room.width > screen.maxX
        isAbove = tip.y - room.height < screen.minY
    }
}

public struct CursorLoan: Sendable {
    private static let slack: CGFloat = 3

    private var home: CGPoint?
    private var left = CGPoint.zero

    public init() {}

    public mutating func take(now: CGPoint, to point: CGPoint) {
        if home == nil || !isUntouched(now) { home = now }
        left = point
    }

    public mutating func giveBack(now: CGPoint) -> CGPoint? {
        defer { home = nil }
        return isUntouched(now) ? home : nil
    }

    private func isUntouched(_ now: CGPoint) -> Bool {
        hypot(now.x - left.x, now.y - left.y) <= CursorLoan.slack
    }
}
