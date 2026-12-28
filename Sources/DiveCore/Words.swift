import Foundation

public enum Answer {
    public static func read(_ words: String) -> Bool? {
        let said = AskFirst.words(words)
        guard !said.isEmpty, said.count <= 4 else { return nil }
        if said.contains(where: no.contains) { return false }
        return said.allSatisfy(yes.union(fillers).contains) && said.contains(where: yes.contains) ? true : nil
    }

    private static let yes: Set<String> = [
        "yes", "yeah", "yep", "ok", "oke", "okay", "allow", "go", "sure", "ya", "iya", "yoi", "gas",
        "boleh", "lanjut", "setuju", "izinkan", "kirim", "send",
    ]
    private static let no: Set<String> = [
        "no", "nope", "don't", "dont", "don", "stop", "cancel", "jangan", "nggak", "enggak", "gak", "ga",
        "tidak", "batal", "nanti",
    ]
    private static let fillers: Set<String> = ["aja", "saja", "ahead", "it", "dong", "deh", "please", "udah"]
}

public enum Narration {
    public static func of(_ step: Step, _ target: Target?) -> String {
        let text = short(step.text ?? "")
        let place = target.map { $0.label.isEmpty ? $0.role : short($0.label) } ?? "that spot"
        switch step.kind {
        case .openApp: return "Open \(text)"
        case .openURL: return "Open \(text)"
        case .click: return "Click \(place)"
        case .doubleClick: return "Double click \(place)"
        case .rightClick: return "Right click \(place)"
        case .type: return "Type \"\(text)\""
        case .key: return "Press \(KeyCombo(step.text ?? "")?.symbols() ?? text)"
        case .hotkey: return "Press \(text)" + (target.map { ", \(short($0.label))" } ?? "")
        case .scroll: return "Scroll \(text.isEmpty ? "down" : text)"
        case .wait: return "Wait"
        }
    }

    public static func shown(_ question: String, _ detail: String?) -> String {
        detail.map { "\(question) (\($0))" } ?? question
    }

    public static func question(_ text: String) -> String {
        text.trimmingCharacters(in: CharacterSet(charactersIn: " .?!\n")) + "?"
    }

    private static func short(_ text: String) -> String {
        let flat = text.replacingOccurrences(of: "\n", with: " ")
        return flat.count > 48 ? flat.prefix(48) + "..." : flat
    }
}
