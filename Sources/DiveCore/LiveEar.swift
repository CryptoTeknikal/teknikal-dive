import Foundation

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

public actor LiveEar: Ear {
    private let options: SpeechOptions
    private let socket: URLSessionWebSocketTask
    private var samples: [Int16] = []
    private var unsent: [Int16] = []
    private var isBroken = false

    public init(_ options: SpeechOptions) {
        self.options = options
        socket = URLSession.shared.webSocketTask(with: LiveEar.request(options))
        socket.resume()
    }

    static func request(_ options: SpeechOptions) -> URLRequest {
        var url = URLComponents(string: "wss://api.elevenlabs.io/v1/speech-to-text/realtime")!
        var query = [
            URLQueryItem(name: "model_id", value: "scribe_v3_live"),
            URLQueryItem(name: "audio_format", value: "pcm_16000"),
            URLQueryItem(name: "commit_strategy", value: "manual"),
        ]
        query += options.languages.prefix(1).map { URLQueryItem(name: "language_code", value: $0) }
        query += options.languages.dropFirst().map { URLQueryItem(name: "secondary_languages", value: $0) }
        query += options.words.map { URLQueryItem(name: "keyterms", value: $0) }
        url.queryItems = query
        var request = URLRequest(url: url.url!, timeoutInterval: 10)
        request.setValue(options.key, forHTTPHeaderField: "xi-api-key")
        return request
    }

    public func hear(_ more: [Int16]) async {
        samples += more
        unsent += more
        guard unsent.count >= 1600, !isBroken else { return }
        await push(commit: false)
    }

    public func finish() async throws -> String {
        if samples.count < Speech.shortest { isBroken = true }
        if !isBroken { await push(commit: true) }
        if !isBroken, let text = await committed(within: .seconds(4)) {
            socket.cancel(with: .normalClosure, reason: nil)
            return text
        }
        socket.cancel(with: .goingAway, reason: nil)
        return try await Speech.transcribe(samples, options)
    }

    public func cancel() {
        socket.cancel(with: .goingAway, reason: nil)
    }

    static func committed(in message: String) throws -> String? {
        let json = try JSONSerialization.jsonObject(with: Data(message.utf8)) as? [String: Any]
        switch json?["message_type"] as? String {
        case "committed_transcript": return (json?["text"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        case .some where json?["error"] != nil: throw DiveError(json?["error"] as? String ?? "")
        default: return nil
        }
    }

    private func push(commit: Bool) async {
        let audio = unsent
        unsent = []
        let message: [String: Any] = [
            "message_type": "input_audio_chunk", "audio_base_64": Speech.pcm(audio).base64EncodedString(),
            "commit": commit, "sample_rate": UtteranceDetector.sampleRate,
        ]
        do {
            let body = try JSONSerialization.data(withJSONObject: message)
            try await socket.send(.string(String(decoding: body, as: UTF8.self)))
        } catch { isBroken = true }
    }

    private func committed(within limit: Duration) async -> String? {
        let timer = Task { [socket] in
            try await Task.sleep(for: limit)
            socket.cancel(with: .goingAway, reason: nil)
        }
        defer { timer.cancel() }
        while true {
            do {
                guard case .string(let message) = try await socket.receive() else { continue }
                if let text = try LiveEar.committed(in: message) { return text }
            } catch { return nil }
        }
    }
}
