import Foundation

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

public enum SpeechProvider: String, CaseIterable, Sendable {
    case groq, elevenlabs, openai

    public var name: String {
        switch self {
        case .groq: return "Groq (free)"
        case .elevenlabs: return "ElevenLabs"
        case .openai: return "OpenAI"
        }
    }

    public var keyPage: URL {
        switch self {
        case .groq: return URL(string: "https://console.groq.com/keys")!
        case .elevenlabs: return URL(string: "https://elevenlabs.io/app/settings/api-keys")!
        case .openai: return URL(string: "https://platform.openai.com/api-keys")!
        }
    }
}

public struct SpeechOptions: Equatable, Sendable {
    public var provider: SpeechProvider
    public var key: String
    public var language: String
    public var words: [String]

    public init(provider: SpeechProvider, key: String, language: String = "", words: [String] = []) {
        self.provider = provider
        self.key = key
        self.language = language
        self.words = words
    }
}

public protocol Ear: Sendable {
    func hear(_ samples: [Int16]) async
    func finish() async throws -> String
    func cancel() async
}

public enum Speech {
    public static func ear(_ options: SpeechOptions) -> Ear {
        options.provider == .elevenlabs ? LiveEar(options) : WholeEar(options)
    }

    public static func transcribe(_ samples: [Int16], _ options: SpeechOptions) async throws -> String {
        let (data, response) = try await URLSession.shared.data(for: request(samples, options))
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw problem(status, data, options.provider) }
        return try text(from: data)
    }

    static func request(_ samples: [Int16], _ options: SpeechOptions) -> URLRequest {
        var fields: [(String, String)] = []
        let url: String
        var header = ("Authorization", "Bearer \(options.key)")
        let hint = options.words.joined(separator: ", ")
        switch options.provider {
        case .groq:
            url = "https://api.groq.com/openai/v1/audio/transcriptions"
            fields = [("model", "whisper-large-v3-turbo"), ("response_format", "verbose_json"), ("temperature", "0")]
            if !options.language.isEmpty { fields.append(("language", options.language)) }
            if !hint.isEmpty { fields.append(("prompt", hint)) }
        case .openai:
            url = "https://api.openai.com/v1/audio/transcriptions"
            fields = [("model", "gpt-transcribe")]
            if !options.language.isEmpty { fields.append(("languages[]", options.language)) }
            if !hint.isEmpty { fields.append(("prompt", hint)) }
        case .elevenlabs:
            url = "https://api.elevenlabs.io/v1/speech-to-text"
            header = ("xi-api-key", options.key)
            fields = [("model_id", "scribe_v3"), ("tag_audio_events", "false")]
            if !options.language.isEmpty { fields.append(("language_code", options.language)) }
            fields += options.words.map { ("keyterms", $0) }
        }
        let boundary = "dive-\(UUID().uuidString)"
        var request = URLRequest(url: URL(string: url)!, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue(header.1, forHTTPHeaderField: header.0)
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.setValue("teknikal-dive", forHTTPHeaderField: "User-Agent")
        request.httpBody = form(fields, wav(samples), boundary)
        return request
    }

    static func wav(_ samples: [Int16]) -> Data {
        var data = Data("RIFF".utf8)
        func put<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        let rate = UInt32(UtteranceDetector.sampleRate)
        put(UInt32(36 + samples.count * 2))
        data.append(Data("WAVEfmt ".utf8))
        put(UInt32(16))
        put(UInt16(1))
        put(UInt16(1))
        put(rate)
        put(rate * 2)
        put(UInt16(2))
        put(UInt16(16))
        data.append(Data("data".utf8))
        put(UInt32(samples.count * 2))
        data.append(pcm(samples))
        return data
    }

    static func pcm(_ samples: [Int16]) -> Data {
        samples.map(\.littleEndian).withUnsafeBytes { Data($0) }
    }

    static func text(from data: Data) throws -> String {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
            let text = json["text"] as? String
        else { throw DiveError("The speech service gave an answer that makes no sense") }
        let segments = json["segments"] as? [[String: Any]] ?? []
        let isNoise = !segments.isEmpty && segments.allSatisfy {
            let silence = ($0["no_speech_prob"] as? NSNumber)?.doubleValue ?? 0
            let sureness = ($0["avg_logprob"] as? NSNumber)?.doubleValue ?? 0
            return silence > 0.6 && sureness < -0.7
        }
        return isNoise ? "" : text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func problem(_ status: Int, _ data: Data, _ provider: SpeechProvider) -> DiveError {
        switch status {
        case 401, 403: return DiveError("\(provider.name) does not accept this key")
        case 402: return DiveError("\(provider.name) has no credit left")
        case 429: return DiveError("\(provider.name) is at its limit: wait a little or use another service")
        default:
            let detail = String(decoding: data.prefix(160), as: UTF8.self)
            return DiveError("\(provider.name) failed (\(status)) \(detail)")
        }
    }

    private static func form(_ fields: [(String, String)], _ wav: Data, _ boundary: String) -> Data {
        var body = Data()
        for (name, value) in fields {
            body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".utf8))
        }
        let file = "Content-Disposition: form-data; name=\"file\"; filename=\"speech.wav\"\r\nContent-Type: audio/wav"
        body.append(Data("--\(boundary)\r\n\(file)\r\n\r\n".utf8))
        body.append(wav)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))
        return body
    }
}

public actor WholeEar: Ear {
    private let options: SpeechOptions
    private var samples: [Int16] = []

    public init(_ options: SpeechOptions) { self.options = options }

    public func hear(_ more: [Int16]) { samples += more }
    public func finish() async throws -> String { try await Speech.transcribe(samples, options) }
    public func cancel() { samples = [] }
}
