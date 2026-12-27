import Foundation

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

public struct Voice: Hashable, Identifiable, Sendable {
    public static let first = Voice(id: "cjVigY5qzO86Huf0OWal", name: "Eric - Smooth, Trustworthy")
    public static let sampleRate = 24000

    public var id: String
    public var name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }

    public func sound(of text: String, key: String, language: String = "") async throws -> [Int16] {
        Speech.samples(from: try await Voice.fetch(request(text, key, language)))
    }

    public static func all(key: String) async throws -> [Voice] {
        try voices(from: await fetch(ask("/v2/voices?page_size=100", key)))
    }

    func request(_ text: String, _ key: String, _ language: String) throws -> URLRequest {
        var body = ["text": text, "model_id": "eleven_v4_turbo"]
        if !language.isEmpty { body["language_code"] = language }
        var request = Voice.ask("/v1/text-to-speech/\(id)/stream?output_format=pcm_\(Voice.sampleRate)", key)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }

    static func voices(from data: Data) throws -> [Voice] {
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        guard let list = json?["voices"] as? [[String: Any]] else { throw DiveError("ElevenLabs sent no voices") }
        return list.compactMap { voice in
            guard let id = voice["voice_id"] as? String, let name = voice["name"] as? String else { return nil }
            return Voice(id: id, name: name)
        }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    static func problem(_ status: Int, _ data: Data) -> DiveError {
        let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        switch (json?["detail"] as? [String: Any])?["status"] as? String {
        case "missing_permissions": return DiveError("this ElevenLabs key needs access to Text to Speech and Voices")
        case "quota_exceeded": return DiveError("ElevenLabs has no credit left")
        case "voice_not_found": return DiveError("ElevenLabs does not have this voice any more, pick another in Settings")
        default: return Speech.problem(status, data, .elevenlabs)
        }
    }

    private static func ask(_ path: String, _ key: String) -> URLRequest {
        var request = URLRequest(url: URL(string: "https://api.elevenlabs.io\(path)")!, timeoutInterval: 15)
        request.setValue(key, forHTTPHeaderField: "xi-api-key")
        request.setValue("teknikal-dive", forHTTPHeaderField: "User-Agent")
        return request
    }

    private static func fetch(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw problem(status, data) }
        return data
    }
}
