import Foundation

public struct Step: Equatable, Sendable {
    public enum Kind: String, CaseIterable, Sendable {
        case openApp = "open_app"
        case openURL = "open_url"
        case click
        case doubleClick = "double_click"
        case rightClick = "right_click"
        case type
        case key
        case hotkey
        case scroll
        case wait
    }

    public var kind: Kind
    public var element: Int?
    public var x: Double?
    public var y: Double?
    public var text: String?
    public var ask: String?

    public init(
        _ kind: Kind, element: Int? = nil, x: Double? = nil, y: Double? = nil,
        text: String? = nil, ask: String? = nil
    ) {
        self.kind = kind
        self.element = element
        self.x = x
        self.y = y
        self.text = text
        self.ask = ask
    }

    public init?(json: [String: Any]) {
        guard let name = json["do"] as? String, let kind = Kind(rawValue: name) else { return nil }
        self.init(
            kind,
            element: Step.number(json["element"]).map { Int($0) },
            x: Step.number(json["x"]),
            y: Step.number(json["y"]),
            text: json["text"] as? String,
            ask: (json["ask"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        )
    }

    public var isPointed: Bool {
        kind == .click || kind == .doubleClick || kind == .rightClick
    }

    public var pressesReturn: Bool {
        switch kind {
        case .type: return text?.contains("\n") ?? false
        case .key: return KeyCombo(text ?? "")?.key == .returnKey
        default: return false
        }
    }

    public func writes(on platform: Platform = .current) -> Bool {
        guard kind == .key else { return kind == .type }
        guard let combo = KeyCombo(text ?? "", on: platform) else { return false }
        return combo.key.name.count == 1 && !combo.modifiers.contains(platform.shortcutKey)
    }

    private static func number(_ value: Any?) -> Double? {
        let parsed = (value as? NSNumber)?.doubleValue ?? (value as? String).flatMap(Double.init)
        guard let parsed, parsed.isFinite, abs(parsed) < 1_000_000 else { return nil }
        return parsed
    }
}
