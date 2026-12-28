import CWindows
import DiveCore
import Foundation

struct Hands {
    private static let shift: UInt16 = 0x10
    private static let refused = DiveError("Windows did not let Teknikal Dive use the mouse and keyboard there")

    static var cursor: CGPoint {
        var (x, y): (Int32, Int32) = (0, 0)
        hands_cursor(&x, &y)
        return CGPoint(x: Double(x), y: Double(y))
    }

    static func putCursor(at point: CGPoint) { hands_put_cursor(Int32(point.x), Int32(point.y)) }

    func click(_ point: CGPoint, button: HandButton = HAND_LEFT, times: Int = 1) async throws {
        try check(hands_move(Int32(point.x), Int32(point.y)))
        await pause(30)
        for _ in 1...times {
            try check(hands_button(button, true))
            await pause(20)
            try check(hands_button(button, false))
            await pause(30)
        }
    }

    func type(_ text: String) async throws {
        var letters = Letters(read: ScreenReader.field)
        var isShifted = false
        defer { if isShifted { _ = hands_key(Hands.shift, false) } }

        func shift(_ isDown: Bool) async throws {
            guard isDown != isShifted else { return }
            await letters.arrive()
            await pause(12)
            try check(hands_key(Hands.shift, isDown))
            isShifted = isDown
            await pause(12)
        }

        for (index, line) in text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n").enumerated() {
            if index > 0 {
                try await shift(false)
                await letters.arrive()
                try await press(KeyCombo(key: .returnKey, modifiers: []))
                letters.send(1, mayReplace: true)
            }
            for character in line {
                if letters.mayReplace { await letters.arrive() }
                let units = Array(String(character).utf16)
                var stroke = Stroke()
                if units.count == 1, hands_stroke(units[0], &stroke) {
                    try await shift(stroke.needs_shift)
                    try check(hands_key(stroke.code, true) && hands_key(stroke.code, false))
                    await pause(6)
                } else {
                    try await shift(false)
                    try check(hands_write(units, Int32(units.count)))
                    await pause(40)
                }
                letters.send(units.count)
            }
        }
        try await shift(false)
        if !text.hasSuffix("\n") { await letters.arrive() }
    }

    func press(_ combo: KeyCombo) async throws {
        guard let key = Hands.code(of: combo.key) else { throw DiveError("This keyboard has no \(combo.key.name) key") }
        let held = Hands.modifiers.filter { combo.modifiers.contains($0.0) }.map(\.1)
        defer { for code in held.reversed() { _ = hands_key(code, false) } }
        for code in held { try check(hands_key(code, true)) }
        try check(hands_key(key, true))
        await pause(12)
        try check(hands_key(key, false))
        await pause(12)
    }

    func scroll(at point: CGPoint, notches: Int32) async throws {
        try check(hands_move(Int32(point.x), Int32(point.y)))
        for _ in 0..<abs(notches) {
            try check(hands_wheel(notches.signum()))
            await pause(15)
        }
    }

    static func code(of key: KeyCombo.Key) -> UInt16? {
        if let known = codes[key.name] { return known }
        guard key.name.utf16.count == 1, let character = key.name.utf16.first else { return nil }
        let code = hands_code(character)
        return code == 0 ? nil : code
    }

    private func check(_ isDone: Bool) throws { if !isDone { throw Hands.refused } }

    private func pause(_ milliseconds: Int) async { try? await Task.sleep(for: .milliseconds(milliseconds)) }

    private static let modifiers: [(KeyCombo.Modifier, UInt16)] = [
        (.control, 0x11), (.option, 0x12), (.shift, shift), (.command, 0x5B),
    ]

    private static let codes: [String: UInt16] = [
        "backspace": 0x08, "tab": 0x09, "return": 0x0D, "escape": 0x1B, "space": 0x20, "pageup": 0x21, "pagedown": 0x22,
        "end": 0x23, "home": 0x24, "left": 0x25, "up": 0x26, "right": 0x27, "down": 0x28, "forwarddelete": 0x2E,
        "f1": 0x70, "f2": 0x71, "f3": 0x72, "f4": 0x73, "f5": 0x74, "f6": 0x75, "f7": 0x76, "f8": 0x77, "f9": 0x78,
        "f10": 0x79, "f11": 0x7A, "f12": 0x7B, "f13": 0x7C, "f14": 0x7D, "f15": 0x7E, "f16": 0x7F, "f17": 0x80,
        "f18": 0x81, "f19": 0x82, "f20": 0x83,
    ]
}
