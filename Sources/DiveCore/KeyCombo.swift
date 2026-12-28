import Foundation

public struct KeyCombo: Equatable, Sendable {
    public enum Modifier: String, CaseIterable, Sendable {
        case command, option, control, shift
    }

    public struct Key: Equatable, Sendable {
        public let name: String
        public let code: UInt16

        public static let returnKey = Key(name: "return", code: 36)
        public static let backspace = Key(name: "backspace", code: 51)
        public static let forwardDelete = Key(name: "forwarddelete", code: 117)
    }

    public let key: Key
    public let modifiers: Set<Modifier>

    public init(key: Key, modifiers: Set<Modifier>) {
        self.key = key
        self.modifiers = modifiers
    }

    public init?(_ text: String, on platform: Platform = .current) {
        var parts = text.lowercased().split(separator: "+", omittingEmptySubsequences: true)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        guard let last = parts.popLast(), let key = KeyCombo.key(named: platform.keyAliases[last] ?? last) else { return nil }
        var modifiers = Set<Modifier>()
        for part in parts {
            guard let modifier = KeyCombo.modifierNames[part] else { return nil }
            modifiers.insert(modifier)
        }
        self.init(key: key, modifiers: modifiers)
    }

    public init?(code: UInt16, modifiers: Set<Modifier>) {
        guard let name = KeyCombo.codes.first(where: { $0.value == code })?.key else { return nil }
        self.init(key: Key(name: name, code: code), modifiers: modifiers)
    }

    public func symbols(on platform: Platform = .current) -> String {
        let plain = key.name.count == 1 ? key.name.uppercased() : key.name.capitalized
        let shown = platform.keyNames[key.name] ?? plain
        let order: [Modifier] = [.control, .option, .shift, .command]
        let marks = order.filter(modifiers.contains).compactMap { platform.modifierNames[$0] }
        return (marks + [shown]).joined(separator: platform.keySeparator)
    }

    public var text: String {
        (Modifier.allCases.filter(modifiers.contains).map(\.rawValue) + [key.name]).joined(separator: "+")
    }

    private static func key(named name: String) -> Key? {
        let real = aliases[name] ?? name
        return codes[real].map { Key(name: real, code: $0) }
    }

    private static let modifierNames: [String: Modifier] = [
        "cmd": .command, "command": .command, "meta": .command, "win": .command, "windows": .command,
        "opt": .option, "option": .option, "alt": .option,
        "ctrl": .control, "control": .control, "shift": .shift,
    ]

    private static let aliases = [
        "enter": "return", "esc": "escape",
        "arrowleft": "left", "arrowright": "right", "arrowup": "up", "arrowdown": "down",
        "page_up": "pageup", "page_down": "pagedown", "spacebar": "space",
    ]

    private static let codes: [String: UInt16] = [
        "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11,
        "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17, "1": 18, "2": 19, "3": 20, "4": 21,
        "6": 22, "5": 23, "=": 24, "9": 25, "7": 26, "-": 27, "8": 28, "0": 29, "]": 30, "o": 31,
        "u": 32, "[": 33, "i": 34, "p": 35, "return": 36, "l": 37, "j": 38, "'": 39, "k": 40,
        ";": 41, "\\": 42, ",": 43, "/": 44, "n": 45, "m": 46, ".": 47, "tab": 48, "space": 49,
        "`": 50, "backspace": 51, "escape": 53, "f5": 96, "f6": 97, "f7": 98, "f3": 99, "f8": 100,
        "f9": 101, "f11": 103, "f10": 109, "f12": 111, "home": 115, "pageup": 116,
        "f13": 105, "f16": 106, "f14": 107, "f15": 113, "f17": 64, "f18": 79, "f19": 80, "f20": 90,
        "forwarddelete": 117, "f4": 118, "end": 119, "f2": 120, "pagedown": 121, "f1": 122,
        "left": 123, "right": 124, "down": 125, "up": 126,
    ]
}
