import AppKit
import DiveCore

struct Hands {
    static let mark: Int64 = 0x4449_5645

    private let source: CGEventSource? = {
        let source = CGEventSource(stateID: .combinedSessionState)
        source?.userData = Hands.mark
        return source
    }()

    static func isOurs(_ event: NSEvent) -> Bool {
        event.cgEvent?.getIntegerValueField(.eventSourceUserData) == mark
    }

    static var quietFor: TimeInterval {
        guard let any = CGEventType(rawValue: ~0) else { return .infinity }
        return CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: any)
    }

    static var cursor: CGPoint { CGEvent(source: nil)?.location ?? .zero }

    static func putCursor(at point: CGPoint) {
        CGWarpMouseCursorPosition(point)
        CGAssociateMouseAndMouseCursorPosition(1)
    }

    func click(_ point: CGPoint, button: CGMouseButton = .left, times: Int = 1) async {
        let down: CGEventType = button == .left ? .leftMouseDown : .rightMouseDown
        let up: CGEventType = button == .left ? .leftMouseUp : .rightMouseUp
        mouse(.mouseMoved, point, button, 0)
        await pause(30)
        for time in 1...times {
            mouse(down, point, button, time)
            await pause(20)
            mouse(up, point, button, time)
            await pause(30)
        }
    }

    func type(_ text: String) async {
        for (index, line) in text.components(separatedBy: "\n").enumerated() {
            if index > 0 { await press(KeyCombo(key: .returnKey, modifiers: [])) }
            for part in Hands.parts(line) {
                write(part, isDown: true)
                write(part, isDown: false)
                await pause(8)
            }
        }
    }

    func press(_ combo: KeyCombo) async {
        for isDown in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: combo.key.code, keyDown: isDown)
            event?.flags = Hands.flags(combo.modifiers)
            event?.post(tap: .cghidEventTap)
            await pause(12)
        }
    }

    func scroll(at point: CGPoint, lines: Int32) async {
        mouse(.mouseMoved, point, .left, 0)
        for _ in 0..<4 {
            let event = CGEvent(
                scrollWheelEvent2Source: source, units: .line, wheelCount: 1, wheel1: lines / 4, wheel2: 0, wheel3: 0)
            event?.post(tap: .cghidEventTap)
            await pause(15)
        }
    }

    static func parts(_ line: String) -> [[UniChar]] {
        var parts: [[UniChar]] = []
        var current: [UniChar] = []
        for character in line {
            let units = Array(String(character).utf16)
            if current.count + units.count > 16, !current.isEmpty {
                parts.append(current)
                current = []
            }
            current += units
        }
        return current.isEmpty ? parts : parts + [current]
    }

    private func write(_ units: [UniChar], isDown: Bool) {
        let event = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: isDown)
        event?.flags = []
        event?.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
        event?.post(tap: .cghidEventTap)
    }

    private func mouse(_ type: CGEventType, _ point: CGPoint, _ button: CGMouseButton, _ clicks: Int) {
        let event = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: button)
        event?.setIntegerValueField(.mouseEventClickState, value: Int64(clicks))
        event?.post(tap: .cghidEventTap)
    }

    private func pause(_ milliseconds: Int) async {
        try? await Task.sleep(for: .milliseconds(milliseconds))
    }

    private static func flags(_ modifiers: Set<KeyCombo.Modifier>) -> CGEventFlags {
        var flags: CGEventFlags = []
        if modifiers.contains(.command) { flags.insert(.maskCommand) }
        if modifiers.contains(.option) { flags.insert(.maskAlternate) }
        if modifiers.contains(.control) { flags.insert(.maskControl) }
        if modifiers.contains(.shift) { flags.insert(.maskShift) }
        return flags
    }
}
