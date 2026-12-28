import Combine
import DiveCore
import Foundation
import Security

@MainActor
final class Settings: ObservableObject {
    static let models = [
        ("claude-sonnet-5-6", "Sonnet 5.6, fast"), ("claude-opus-5-6", "Opus 5.6, careful"),
        ("claude-haiku-5-5", "Haiku 5.5, fastest"),
    ]
    static let languages = [
        ("id,en", "Indonesia + English"), ("id", "Indonesia"), ("en", "English"), ("ja", "日本語"), ("any", "Any language"),
    ]
    static let firstHotkey = KeyCombo("control+option+d")!

    @Published var provider: SpeechProvider { didSet { save("provider", provider.rawValue) } }
    @Published var model: String { didSet { save("model", model) } }
    @Published var language: String { didSet { save("language", language) } }
    @Published var words: String { didSet { save("words", words) } }
    @Published var hotkey: KeyCombo { didSet { save("hotkey", hotkey.text) } }
    @Published var asksFirst: Bool { didSet { store.set(asksFirst, forKey: "asksFirst") } }
    @Published var readsAloud: Bool { didSet { store.set(readsAloud, forKey: "readsAloud") } }
    @Published var voice: Voice {
        didSet {
            save("voice", voice.id)
            save("voiceName", voice.name)
        }
    }
    @Published var textSize: Double { didSet { store.set(textSize, forKey: "textSize") } }
    @Published var learns: Bool { didSet { store.set(learns, forKey: "learns") } }
    @Published var takesAsks: Bool { didSet { store.set(takesAsks, forKey: "takesAsks") } }
    @Published var brain: String { didSet { save("brain", brain) } }
    @Published private var keys: [SpeechProvider: String] = [:]

    private let store = UserDefaults.standard

    init() {
        provider = store.string(forKey: "provider").flatMap(SpeechProvider.init) ?? .groq
        model = store.string(forKey: "model") ?? Settings.models[0].0
        let saved = store.string(forKey: "language") ?? ""
        language = saved.isEmpty ? Settings.languages[0].0 : saved
        words = store.string(forKey: "words") ?? ""
        brain = store.string(forKey: "brain") ?? ""
        hotkey = store.string(forKey: "hotkey").flatMap { KeyCombo($0) } ?? Settings.firstHotkey
        asksFirst = store.object(forKey: "asksFirst") as? Bool ?? true
        learns = store.object(forKey: "learns") as? Bool ?? true
        takesAsks = store.bool(forKey: "takesAsks")
        readsAloud = store.bool(forKey: "readsAloud")
        voice = store.string(forKey: "voice").map { [store] in
            Voice(id: $0, name: store.string(forKey: "voiceName") ?? $0)
        } ?? Voice.first
        textSize = store.object(forKey: "textSize") as? Double ?? TextSize.normal
        for provider in SpeechProvider.allCases { keys[provider] = Keychain.read(provider.rawValue) }
    }

    var claudePath: String? { store.string(forKey: "claude") }

    var spoken: [String] { language == "any" ? [] : language.split(separator: ",").map(String.init) }

    var speech: SpeechOptions {
        let hints = words.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        return SpeechOptions(
            provider: provider, key: key(provider), languages: spoken, words: hints.filter { !$0.isEmpty })
    }

    func key(_ provider: SpeechProvider) -> String { keys[provider] ?? "" }

    func set(_ key: String, for provider: SpeechProvider) {
        let key = key.trimmingCharacters(in: .whitespacesAndNewlines)
        keys[provider] = key
        Keychain.write(provider.rawValue, key)
    }

    private func save(_ name: String, _ value: String) { store.set(value, forKey: name) }
}

enum Keychain {
    private static func query(_ account: String) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: "id.cryptoteknikal.dive", kSecAttrAccount: account]
    }

    static func read(_ account: String) -> String? {
        var found: CFTypeRef?
        let wanted = query(account).merging([kSecReturnData: true]) { $1 }
        guard SecItemCopyMatching(wanted as CFDictionary, &found) == errSecSuccess, let data = found as? Data
        else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    static func write(_ account: String, _ value: String) {
        SecItemDelete(query(account) as CFDictionary)
        guard !value.isEmpty else { return }
        SecItemAdd(query(account).merging([kSecValueData: Data(value.utf8)]) { $1 } as CFDictionary, nil)
    }
}
