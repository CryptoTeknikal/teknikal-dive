import CWindows
import DiveCore
import Foundation

struct Seen {
    let target: Target
    let value: String
    let frame: CGRect
    let isFocused: Bool
    let isEnabled: Bool

    init(_ item: ScreenItem) {
        target = Target(role: String(cString: item.role), label: String(cString: item.label), isSecure: item.is_secure)
        value = String(cString: item.value)
        frame = CGRect(item.area)
        isFocused = item.is_focused
        isEnabled = item.is_enabled
    }
}

extension CGRect {
    init(_ area: Area) {
        self.init(
            x: Double(area.left), y: Double(area.top), width: Double(area.right - area.left),
            height: Double(area.bottom - area.top))
    }

    var middle: CGPoint { CGPoint(x: midX, y: midY) }
}

extension Area {
    init(_ frame: CGRect) {
        self.init(left: Int32(frame.minX), top: Int32(frame.minY), right: Int32(frame.maxX), bottom: Int32(frame.maxY))
    }
}

struct Window {
    let front: Front
    let title: String
    let frame: CGRect
    let isOutOfReach: Bool
}

enum ScreenReader {
    private static let mostElements: Int32 = 260

    static func begin() { screen_begin() }

    static func front() -> Window? {
        var found = FrontWindow()
        guard screen_front(&found) else { return nil }
        let text = { (field: UnsafeRawBufferPointer) in String(decoding: field.prefix { $0 != 0 }, as: UTF8.self) }
        let focused = one { screen_focused($0, $1) }
        return Window(
            front: Front(
                app: withUnsafeBytes(of: found.app, text), bundleID: withUnsafeBytes(of: found.exe, text),
                focused: focused?.target),
            title: withUnsafeBytes(of: found.title, text), frame: CGRect(found.area), isOutOfReach: found.is_out_of_reach)
    }

    static func field() -> [UInt16]? {
        var found: [UInt16]?
        withUnsafeMutablePointer(to: &found) { found in
            _ = screen_field(found) { context, units, count in
                guard let context else { return }
                context.assumingMemoryBound(to: [UInt16]?.self).pointee = Array(
                    UnsafeBufferPointer(start: units, count: units == nil ? 0 : Int(count)))
            }
        }
        return found
    }

    static func read(within milliseconds: Int32) -> (found: [Seen], isCut: Bool) {
        var isCut = false
        let found = all { isCut = screen_read(milliseconds, mostElements, $0, $1) }
        return (found, isCut)
    }

    static func item(_ number: Int) -> Seen? { one { screen_item(Int32(number - 1), $0, $1) } }

    static func hit(_ point: CGPoint) -> Seen? { one { screen_at(Int32(point.x), Int32(point.y), $0, $1) } }

    private static func one(_ ask: (UnsafeMutableRawPointer, OnItem) -> Bool) -> Seen? { all { _ = ask($0, $1) }.first }

    private static func all(_ ask: (UnsafeMutableRawPointer, OnItem) -> Void) -> [Seen] {
        var found: [Seen] = []
        withUnsafeMutablePointer(to: &found) { found in
            ask(found) { context, item in
                guard let context, let item else { return }
                context.assumingMemoryBound(to: [Seen].self).pointee.append(Seen(item.pointee))
            }
        }
        return found
    }
}
