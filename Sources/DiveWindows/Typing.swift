import CWindows
import DiveCore
import Foundation

struct Typing {
    private static let mends = 2

    private let hands: Hands
    private var letters = Letters(read: ScreenReader.field)
    private var isShifted = false

    init(hands: Hands) { self.hands = hands }

    mutating func type(_ text: String) async throws {
        defer { if isShifted { _ = hands_key(Hands.shift, false) } }
        for (index, line) in text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n").enumerated() {
            if index > 0 { try await pressReturn() }
            for character in line {
                if letters.mayReplace || needsShift(character) != isShifted { try await settle() }
                try await strike(character, beat: 6)
                letters.send(character)
            }
        }
        if !text.hasSuffix("\n") { try await settle() }
        try await hold(false)
    }

    private mutating func pressReturn() async throws {
        try await settle()
        try await hold(false)
        try await hands.press(KeyCombo(key: .returnKey, modifiers: []))
        letters.sendReturn()
    }

    private mutating func settle() async throws {
        for _ in 0..<Typing.mends {
            guard let missing = await letters.arrive() else { return }
            try await hold(false)
            for _ in 0..<missing.erase { try await hands.press(KeyCombo(key: .backspace, modifiers: [])) }
            for character in missing.retype {
                try await strike(character, beat: 40)
                letters.send(character)
            }
        }
        if await letters.arrive() != nil { letters.stopWatching() }
    }

    private mutating func strike(_ character: Character, beat: Int) async throws {
        try await hold(needsShift(character))
        if let stroke = stroke(of: character) {
            try hands.check(hands_key(stroke.code, true) && hands_key(stroke.code, false))
            await hands.pause(beat)
        } else {
            let units = Array(character.utf16)
            try hands.check(hands_write(units, Int32(units.count)))
            await hands.pause(40)
        }
    }

    private mutating func hold(_ isDown: Bool) async throws {
        guard isDown != isShifted else { return }
        await hands.pause(12)
        try hands.check(hands_key(Hands.shift, isDown))
        isShifted = isDown
        await hands.pause(12)
    }

    private func needsShift(_ character: Character) -> Bool { stroke(of: character)?.needs_shift ?? false }

    private func stroke(of character: Character) -> Stroke? {
        var stroke = Stroke()
        let units = Array(character.utf16)
        return units.count == 1 && hands_stroke(units[0], &stroke) ? stroke : nil
    }
}
