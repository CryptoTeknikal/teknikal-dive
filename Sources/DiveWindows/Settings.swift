import CWindows
import DiveCore
import Foundation

struct Settings: Codable, Equatable {
    static let models = [
        ["claude-sonnet-5-6", "Sonnet 5.6, fast"], ["claude-opus-5-6", "Opus 5.6, careful"],
        ["claude-haiku-5-5", "Haiku 5.5, fastest"],
    ]
    static let languages = [
        ["id,en", "Indonesia + English"], ["id", "Indonesia"], ["en", "English"], ["ja", "日本語"], ["any", "Any language"],
    ]

    var provider = SpeechProvider.groq.rawValue
    var model = Settings.models[0][0]
    var language = Settings.languages[0][0]
    var words = ""
    var hotkey = "control+option+d"
    var asksFirst = true
    var readsAloud = false
    var voice = Voice.first.id
    var voiceName = Voice.first.name
    var textSize = TextSize.normal
    var barPlace: [Double]?
    var claude: String?

    static var folder: URL {
        let base = ProcessInfo.processInfo.environment["APPDATA"].map { URL(fileURLWithPath: $0) }
        return (base ?? FileManager.default.temporaryDirectory).appendingPathComponent("Teknikal Dive")
    }

    private static var file: URL { folder.appendingPathComponent("settings.json") }

    static func read() -> Settings {
        var kept = (try? JSONEncoder().encode(Settings())).flatMap(json) ?? [:]
        kept.merge((try? Data(contentsOf: file)).flatMap(json) ?? [:]) { $1 }
        let merged = try? JSONSerialization.data(withJSONObject: kept)
        return merged.flatMap { try? JSONDecoder().decode(Settings.self, from: $0) } ?? Settings()
    }

    func save() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try? FileManager.default.createDirectory(at: Settings.folder, withIntermediateDirectories: true)
        try? encoder.encode(self).write(to: Settings.file, options: .atomic)
    }

    var speechProvider: SpeechProvider { SpeechProvider(rawValue: provider) ?? .groq }
    var combo: KeyCombo { KeyCombo(hotkey) ?? KeyCombo("control+option+d")! }
    var spoken: [String] { language == "any" ? [] : language.split(separator: ",").map(String.init) }

    var speech: SpeechOptions {
        let hints = words.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        return SpeechOptions(
            provider: speechProvider, key: Secrets.read(speechProvider), languages: spoken,
            words: hints.filter { !$0.isEmpty })
    }

    private static func json(_ data: Data) -> [String: Any]? {
        try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }
}

enum Secrets {
    static func read(_ provider: SpeechProvider) -> String {
        var found = ""
        withUnsafeMutablePointer(to: &found) { found in
            _ = secret_read(provider.rawValue, found) { context, _, value in
                guard let context, let value else { return }
                context.assumingMemoryBound(to: String.self).pointee = String(cString: value)
            }
        }
        return found
    }

    static func write(_ key: String, for provider: SpeechProvider) { _ = secret_write(provider.rawValue, key) }
}
