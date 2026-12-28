import CWindows
import DiveCore
import Foundation

struct BarState: Encodable, Equatable {
    var line = ""
    var isProblem = false
    var question: String?
    var isBusy = false
    var isHolding = false
    var isListening = false
    var isHearing = false
    var isSpeaking = false
    var asksFirst = true
    var readsAloud = false
    var textSize = TextSize.normal
}

struct SettingsState: Encodable, Equatable {
    var claude = ""
    var isClaudeReady = false
    var isClaudeMissing = false
    var models = Settings.models
    var model = ""
    var providers = SpeechProvider.allCases.map { [$0.rawValue, $0.name] }
    var provider = ""
    var keyPage = ""
    var key = ""
    var voiceKey = ""
    var languages = Settings.languages
    var language = ""
    var words = ""
    var readsAloud = false
    var voices: [[String]] = []
    var voice = ""
    var voiceProblem = ""
    var asksFirst = true
    var hotkey = ""
    var isHotkeyTaken = false
}

enum Pages {
    static func post(_ state: some Encodable, as name: String, to page: UiPage) {
        guard let data = try? JSONEncoder().encode([name: state]) else { return }
        ui_post(page, String(decoding: data, as: UTF8.self))
    }
}

struct Message {
    private let fields: [String: Any]
    let what: String

    init?(_ json: String) {
        guard let fields = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any],
            let what = fields["do"] as? String
        else { return nil }
        self.fields = fields
        self.what = what
    }

    func text(_ name: String) -> String { fields[name] as? String ?? "" }
    func number(_ name: String) -> Double { (fields[name] as? NSNumber)?.doubleValue ?? 0 }
    func isOn(_ name: String) -> Bool { fields[name] as? Bool ?? false }
}
