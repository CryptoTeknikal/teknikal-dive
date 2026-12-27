import XCTest

@testable import DiveCore

final class VoiceTests: XCTestCase {
    func testTheRequestCarriesTheVoiceKeyAndWords() throws {
        let request = try Voice(id: "v-1", name: "Eric").request("Sudah \"beres\".", "k-1", "id")
        let body = try JSONSerialization.jsonObject(with: XCTUnwrap(request.httpBody)) as? [String: String]
        XCTAssertEqual(request.url?.path, "/v1/text-to-speech/v-1/stream")
        XCTAssertEqual(request.url?.query, "output_format=pcm_24000")
        XCTAssertEqual(request.value(forHTTPHeaderField: "xi-api-key"), "k-1")
        XCTAssertEqual(body, ["text": "Sudah \"beres\".", "model_id": "eleven_v4_turbo", "language_code": "id"])
    }

    func testAnyLanguageSendsNone() throws {
        let body = try XCTUnwrap(Voice.first.request("Done.", "k", "").httpBody)
        XCTAssertFalse(String(decoding: body, as: UTF8.self).contains("language_code"))
    }

    func testVoicesAreSortedByName() throws {
        let list = #"{"voices":[{"voice_id":"2","name":"sarah"},{"voice_id":"1","name":"Eric"},{"name":"broken"}]}"#
        XCTAssertEqual(
            try Voice.voices(from: Data(list.utf8)), [Voice(id: "1", name: "Eric"), Voice(id: "2", name: "sarah")])
        XCTAssertThrowsError(try Voice.voices(from: Data("{}".utf8)))
    }

    func testProblemsSayWhatToDo() {
        let told = { (status: Int, name: String) in
            Voice.problem(status, Data(#"{"detail":{"status":"\#(name)"}}"#.utf8)).localizedDescription
        }
        XCTAssertTrue(told(401, "missing_permissions").contains("needs access to Text to Speech"))
        XCTAssertTrue(told(401, "quota_exceeded").contains("no credit"))
        XCTAssertTrue(told(404, "voice_not_found").contains("pick another"))
        XCTAssertTrue(told(401, "invalid_api_key").contains("does not accept this key"))
    }

    func testTheRealServiceSpeaks() async throws {
        guard let key = ProcessInfo.processInfo.environment["DIVE_VOICE_KEY"] else { throw XCTSkip("Set DIVE_VOICE_KEY") }
        let voices = try await Voice.all(key: key)
        XCTAssertTrue(voices.contains(Voice.first), "\(voices)")
        let start = Date()
        let sound = try await Voice.first.sound(of: "Oke, sudah beres.", key: key, language: "id")
        print("sound", sound.count, "samples in", Date().timeIntervalSince(start))
        XCTAssertGreaterThan(sound.count, Voice.sampleRate / 2)
        do {
            _ = try await Voice.first.sound(of: "x", key: "wrong")
            XCTFail("A wrong key was accepted")
        } catch { XCTAssertTrue(error.localizedDescription.contains("does not accept this key"), "\(error)") }
    }
}
