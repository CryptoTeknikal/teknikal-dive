import XCTest

@testable import DiveCore

final class SpeechTests: XCTestCase {
    private func noise(_ seconds: Double, _ level: Double) -> [[Int16]] {
        let frames = Int(seconds * Double(UtteranceDetector.sampleRate)) / UtteranceDetector.frame
        return (0..<frames).map { _ in
            (0..<UtteranceDetector.frame).map { _ in Int16(Double.random(in: -1...1) * level) }
        }
    }

    private func names(_ frames: [[Int16]], _ detector: inout UtteranceDetector) -> [String] {
        frames.flatMap { detector.add($0) }.compactMap {
            switch $0 {
            case .began: return "began"
            case .more: return nil
            case .ended: return "ended"
            case .dropped: return "dropped"
            }
        }
    }

    func testEachSentenceIsOneUtterance() {
        var detector = UtteranceDetector()
        let said = noise(1, 40) + noise(1.2, 4000) + noise(0.4, 40) + noise(0.8, 4000) + noise(1.5, 40)
        XCTAssertEqual(names(said + said, &detector), ["began", "ended", "began", "ended"])
    }

    func testAClickOrACoughIsDropped() {
        var detector = UtteranceDetector()
        XCTAssertEqual(names(noise(1, 40) + noise(0.12, 6000) + noise(1.5, 40), &detector), ["began", "dropped"])
        XCTAssertEqual(names(noise(0.04, 9000) + noise(1.5, 40), &detector), [])
    }

    func testAFanDoesNotCountAsTalkForever() {
        var detector = UtteranceDetector()
        let heard = names(noise(1, 20) + noise(90, 500), &detector)
        XCTAssertLessThanOrEqual(heard.filter { $0 == "ended" }.count, 1)
        XCTAssertNotEqual(heard.last, "began")
        XCTAssertEqual(names(noise(1, 7000) + noise(1.5, 500), &detector), ["began", "ended"])
    }

    func testTheStartOfAWordIsKept() {
        var detector = UtteranceDetector()
        for frame in noise(1, 40) + noise(1, 4000) {
            if case .began(let samples)? = detector.add(frame).first {
                return XCTAssertGreaterThanOrEqual(samples.count, UtteranceDetector.frame * 15)
            }
        }
        XCTFail("Never began")
    }

    func testRequestsCarryTheKeyWordsAndSound() throws {
        for provider in SpeechProvider.allCases {
            let options = SpeechOptions(provider: provider, key: "k-1", languages: ["id"], words: ["TeknikalView"])
            let request = Speech.request([1, 2, 3], options)
            let body = String(decoding: try XCTUnwrap(request.httpBody), as: UTF8.self)
            let sent = request.value(forHTTPHeaderField: "Authorization") ?? request.value(forHTTPHeaderField: "xi-api-key")
            XCTAssertTrue(sent?.hasSuffix("k-1") ?? false)
            XCTAssertTrue(body.contains("TeknikalView") && body.contains("\r\n\r\nid\r\n") && body.contains("RIFF"))
        }
        XCTAssertEqual(Speech.wav([1, 2, 3]).count, 50)
        XCTAssertEqual(Speech.samples(from: Speech.pcm([1, -2, .min])), [1, -2, .min])
    }

    func testEachServiceIsToldEveryLanguage() throws {
        func sent(_ provider: SpeechProvider, _ languages: [String]) throws -> String {
            let request = Speech.request([1], SpeechOptions(provider: provider, key: "k", languages: languages))
            return String(decoding: try XCTUnwrap(request.httpBody), as: UTF8.self)
        }
        let scribe = try sent(.elevenlabs, ["id", "en"])
        XCTAssertTrue(scribe.contains("name=\"language_code\"\r\n\r\nid\r\n"))
        XCTAssertTrue(scribe.contains("name=\"secondary_language_codes\"\r\n\r\nen\r\n"))
        let openAI = try sent(.openai, ["id", "en"])
        XCTAssertTrue(openAI.contains("name=\"languages[]\"\r\n\r\nid\r\n"))
        XCTAssertTrue(openAI.contains("name=\"languages[]\"\r\n\r\nen\r\n"))
        XCTAssertFalse(try sent(.groq, ["id", "en"]).contains("name=\"language\""))
        for provider in SpeechProvider.allCases { XCTAssertFalse(try sent(provider, []).contains("name=\"language")) }

        let live = LiveEar.request(SpeechOptions(provider: .elevenlabs, key: "k", languages: ["id", "en"])).url?.query ?? ""
        XCTAssertTrue(live.contains("language_code=id") && live.contains("secondary_languages=en"), live)
        let any = LiveEar.request(SpeechOptions(provider: .elevenlabs, key: "k")).url?.query ?? ""
        XCTAssertFalse(any.contains("language"), any)
    }

    func testGroqIsAskedAgainOnlyForALanguageNotSpoken() {
        func isForeign(_ heard: String) -> Bool { Speech.isForeign(Data(heard.utf8), to: ["id", "en"]) }
        XCTAssertTrue(isForeign(#"{"language":"Japanese"}"#))
        XCTAssertFalse(isForeign(#"{"language":"Indonesian"}"#))
        XCTAssertFalse(isForeign(#"{"language":"english"}"#))
        XCTAssertFalse(isForeign("{}"))
        let sure = Data(#"{"segments":[{"avg_logprob":-0.2}]}"#.utf8)
        let unsure = Data(#"{"segments":[{"avg_logprob":-0.8}]}"#.utf8)
        XCTAssertGreaterThan(Speech.sureness(of: sure), Speech.sureness(of: unsure))
        XCTAssertGreaterThan(Speech.sureness(of: unsure), Speech.sureness(of: Data("{}".utf8)))
    }

    func testSilenceHeardAsWordsIsNothing() throws {
        let ghost = #"{"text":" Terima kasih.","segments":[{"no_speech_prob":0.9,"avg_logprob":-1.1}]}"#
        let real = #"{"text":" Buka Notes ","segments":[{"no_speech_prob":0.1,"avg_logprob":-0.2}]}"#
        XCTAssertEqual(try Speech.text(from: Data(ghost.utf8)), "")
        XCTAssertEqual(try Speech.text(from: Data(real.utf8)), "Buka Notes")
        XCTAssertThrowsError(try Speech.text(from: Data("{}".utf8)))
    }

    func testARecordingWithoutSoundIsNeverSent() async throws {
        for provider in SpeechProvider.allCases {
            let options = SpeechOptions(provider: provider, key: "k")
            do {
                _ = try await Speech.ear(options).finish()
                XCTFail("Nothing was recorded, yet \(provider) heard something")
            } catch { XCTAssertEqual(error.localizedDescription, "The microphone gave no sound: say it again") }
            let blip = Speech.ear(options)
            await blip.hear([Int16](repeating: 0, count: 320))
            let words = try await blip.finish()
            XCTAssertEqual(words, "")
        }
    }

    func testLiveMessages() throws {
        XCTAssertNil(try LiveEar.committed(in: #"{"message_type":"partial_transcript","text":"bu"}"#))
        XCTAssertEqual(try LiveEar.committed(in: #"{"message_type":"committed_transcript","text":" buka Notes"}"#), "buka Notes")
        XCTAssertThrowsError(try LiveEar.committed(in: #"{"message_type":"auth_error","error":"bad key"}"#))
    }

    func testRealServicesHearAClip() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard let path = environment["DIVE_CLIP"] else { throw XCTSkip("Set DIVE_CLIP to a 16 kHz mono WAV") }
        let sound = try Data(contentsOf: URL(fileURLWithPath: path)).dropFirst(44)
        let samples = stride(from: 0, to: sound.count - 1, by: 2).map { offset in
            Int16(bitPattern: UInt16(sound[sound.startIndex + offset]) | UInt16(sound[sound.startIndex + offset + 1]) << 8)
        }
        let keys: [SpeechProvider: String] = [
            .groq: "GROQ_API_KEY", .elevenlabs: "ELEVENLABS_API_KEY", .openai: "OPENAI_API_KEY",
        ]
        var detector = UtteranceDetector()
        let frames = stride(from: 0, to: samples.count - 320, by: 320).map { Array(samples[$0..<$0 + 320]) }
        print("utterances", names(frames + noise(1.5, 30), &detector))
        for (provider, name) in keys {
            guard let key = environment[name], !key.isEmpty else { continue }
            let options = SpeechOptions(provider: provider, key: key, languages: ["id", "en"])
            let ear = Speech.ear(options)
            let pace = ContinuousClock().now
            for (index, frame) in frames.enumerated() {
                await ear.hear(frame)
                if provider == .elevenlabs {
                    try await Task.sleep(until: pace + .milliseconds(20 * index), clock: .continuous)
                }
            }
            let start = Date()
            let text = try await ear.finish()
            print(provider, String(format: "%.2f s after the end:", Date().timeIntervalSince(start)), text)
            XCTAssertFalse(text.isEmpty)
            do {
                _ = try await Speech.transcribe(samples, SpeechOptions(provider: provider, key: "wrong"))
                XCTFail("A wrong key was accepted")
            } catch { print(provider, "wrong key:", error.localizedDescription) }
        }
    }
}
