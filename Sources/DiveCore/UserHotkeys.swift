import Foundation

public struct UserHotkey: Equatable, Sendable {
    public enum Action: Equatable, Sendable {
        case shell(String)
        case press(KeyCombo)
    }

    public let held: [String]
    public let key: String
    public let does: String
    public let onlyIn: [String]
    public let notIn: [String]
    public let actions: [Action]

    public var keys: String { (held + [key]).joined(separator: " + ") }

    var trigger: Set<String> { Set((held + [key]).map(UserHotkeys.plain)) }

    func works(in bundleID: String) -> Bool {
        let matches = { (pattern: String) in bundleID.range(of: pattern, options: .regularExpression) != nil }
        return (onlyIn.isEmpty || onlyIn.contains(where: matches)) && !notIn.contains(where: matches)
    }
}

public struct UserHotkeys: Equatable, Sendable {
    public let all: [UserHotkey]

    public static let none = UserHotkeys(all: [])
    public static let karabiner = ".config/karabiner/karabiner.json"

    init(all: [UserHotkey]) { self.all = all }

    public init(karabiner data: Data) {
        let settings = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        let profiles = settings?["profiles"] as? [[String: Any]] ?? []
        let profile = profiles.first { $0["selected"] as? Bool == true } ?? profiles.first
        let rules = (profile?["complex_modifications"] as? [String: Any])?["rules"] as? [[String: Any]] ?? []
        let manipulators = rules.filter { $0["enabled"] as? Bool != false }.flatMap(UserHotkeys.manipulators)
        let layers = manipulators.reduce(into: [Layer: String]()) { layers, manipulator in
            guard let key = UserHotkeys.key(of: manipulator) else { return }
            for layer in UserHotkeys.layers(setBy: manipulator) { layers[layer] = key }
        }
        all = manipulators.compactMap { UserHotkeys.hotkey($0, layers) }
    }

    public func find(_ text: String, in bundleID: String) -> UserHotkey? {
        let wanted = UserHotkeys.trigger(text)
        return all.first { $0.trigger == wanted && $0.works(in: bundleID) }
    }

    public var text: String {
        var lines: [String] = []
        for hotkey in all {
            var line = "\(hotkey.keys): \(hotkey.does)"
            let isSame = all.filter { $0.trigger == hotkey.trigger }.allSatisfy { $0.does == hotkey.does }
            if !isSame, !hotkey.onlyIn.isEmpty { line += " (with \(UserHotkeys.names(hotkey.onlyIn)) in front)" }
            if !isSame, !hotkey.notIn.isEmpty { line += " (without \(UserHotkeys.names(hotkey.notIn)) in front)" }
            if !lines.contains(line) { lines.append(line) }
        }
        return lines.joined(separator: "\n")
    }

    static func plain(_ key: String) -> String {
        let name = key.lowercased().filter { $0 != " " && $0 != "_" }
        return plainNames[name] ?? name
    }

    private static func trigger(_ text: String) -> Set<String> {
        var parts = text.split(separator: "+").map(String.init).map(plain).filter { !$0.isEmpty }
        if text.trimmingCharacters(in: .whitespaces).hasSuffix("+") { parts.append("=") }
        return Set(parts)
    }

    private static func manipulators(of rule: [String: Any]) -> [[String: Any]] {
        let all = rule["manipulators"] as? [[String: Any]] ?? []
        guard all.count == 1, let about = rule["description"] as? String, !about.isEmpty else { return all }
        let own = all[0]["description"] as? String
        return [all[0].merging(["description": own.map { "\($0) (\(about))" } ?? about]) { $1 }]
    }

    private struct Layer: Hashable {
        let name: String
        let value: Int
    }

    private static func key(of manipulator: [String: Any]) -> String? {
        ((manipulator["from"] as? [String: Any])?["key_code"] as? String).map(shown)
    }

    private static func layers(setBy manipulator: [String: Any]) -> [Layer] {
        steps(manipulator).compactMap { layer($0["set_variable"] as? [String: Any]) }
    }

    private static func layer(_ json: [String: Any]?) -> Layer? {
        guard let name = json?["name"] as? String, let value = json?["value"] as? Int else { return nil }
        return Layer(name: name, value: value)
    }

    private static func steps(_ manipulator: [String: Any]) -> [[String: Any]] {
        manipulator["to"] as? [[String: Any]] ?? (manipulator["to"] as? [String: Any]).map { [$0] } ?? []
    }

    private static func hotkey(_ manipulator: [String: Any], _ layers: [Layer: String]) -> UserHotkey? {
        guard let key = key(of: manipulator) else { return nil }
        let actions = steps(manipulator).map(action)
        guard !actions.isEmpty, !actions.contains(nil) else { return nil }

        var held: [String] = []
        var onlyIn: [String] = []
        var notIn: [String] = []
        let modifiers = (manipulator["from"] as? [String: Any])?["modifiers"] as? [String: Any]
        for name in modifiers?["mandatory"] as? [String] ?? [] { held.append(shown(name)) }
        for condition in manipulator["conditions"] as? [[String: Any]] ?? [] {
            let apps = condition["bundle_identifiers"] as? [String] ?? []
            switch condition["type"] as? String {
            case "variable_if":
                guard let layer = layer(condition) else { return nil }
                if let holding = layers[layer] { held.append(holding) } else if layer.value != 0 { return nil }
            case "frontmost_application_if": onlyIn += apps
            case "frontmost_application_unless": notIn += apps
            default: break
            }
        }
        guard !held.isEmpty else { return nil }
        let keys = (held + [key]).joined(separator: " + ")
        let does = does(manipulator["description"] as? String, keys, actions.compactMap { $0 })
        return UserHotkey(
            held: held, key: key, does: does, onlyIn: onlyIn, notIn: notIn, actions: actions.compactMap { $0 })
    }

    private static func action(_ step: [String: Any]) -> UserHotkey.Action? {
        if let command = step["shell_command"] as? String { return .shell(command) }
        guard let code = step["key_code"] as? String else { return nil }
        let modifiers = step["modifiers"] as? [String] ?? []
        return KeyCombo((modifiers + [code]).map(plain).joined(separator: "+")).map { .press($0) }
    }

    private static func does(_ description: String?, _ keys: String, _ actions: [UserHotkey.Action]) -> String {
        guard var text = description, !text.isEmpty else {
            return actions.map { action in
                switch action {
                case .shell(let command): return "runs \(command)"
                case .press(let combo): return "presses \(combo.text)"
                }
            }.joined(separator: ", ")
        }
        if let colon = text.range(of: ": "), trigger(String(text[..<colon.lowerBound])) == trigger(keys) {
            text = String(text[colon.upperBound...])
        }
        return text
    }

    private static func names(_ patterns: [String]) -> String {
        patterns.map { $0.filter { !"^$\\".contains($0) } }.joined(separator: " or ")
    }

    private static func shown(_ name: String) -> String {
        let name = plain(name)
        return name == "capslock" ? "Caps Lock" : name.count == 1 ? name.uppercased() : name.capitalized
    }

    private static let plainNames: [String: String] = [
        "caps": "capslock", "cmd": "command", "leftcommand": "command", "rightcommand": "command",
        "opt": "option", "alt": "option", "leftoption": "option", "rightoption": "option",
        "ctrl": "control", "leftcontrol": "control", "rightcontrol": "control",
        "leftshift": "shift", "rightshift": "shift",
        "returnorenter": "return", "enter": "return", "deleteorbackspace": "delete", "backspace": "delete",
        "deleteforward": "forwarddelete", "esc": "escape", "spacebar": "space", "hyphen": "-", "minus": "-",
        "equalsign": "=", "equal": "=", "equals": "=", "plus": "=", "openbracket": "[", "closebracket": "]",
        "backslash": "\\", "semicolon": ";", "quote": "'", "graveaccentandtilde": "`", "comma": ",",
        "period": ".", "slash": "/", "uparrow": "up", "downarrow": "down", "leftarrow": "left",
        "rightarrow": "right",
    ]
}
