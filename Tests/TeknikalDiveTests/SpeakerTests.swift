import AVFoundation
import XCTest

@testable import DiveCore
@testable import TeknikalDive

@MainActor
final class SpeakerTests: XCTestCase {
    private func tone(_ seconds: Double) -> Data {
        let count = Int(seconds * Double(UtteranceDetector.sampleRate))
        return Speech.wav((0..<count).map { Int16(sin(Double($0) * 0.17) * 3000) })
    }

    private func speaker() throws -> (Speaker, () -> [Bool]) {
        guard let player = try? AVAudioPlayer(data: tone(0.1)), player.play() else { throw XCTSkip("No sound output here") }
        let speaker = Speaker()
        let seen = Seen()
        speaker.onChange = { seen.all.append($0) }
        return (speaker, { seen.all })
    }

    private final class Seen { var all: [Bool] = [] }

    func testItIsSoundingUntilAfterTheEnd() async throws {
        let (speaker, seen) = try speaker()
        let sound = tone(0.4)
        try await speaker.say { sound }
        XCTAssertTrue(speaker.isSounding)
        for _ in 0..<60 where speaker.isSounding { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertEqual(seen(), [true, false])
    }

    func testStopSilencesItAtOnce() async throws {
        let (speaker, seen) = try speaker()
        let sound = tone(5)
        try await speaker.say { sound }
        speaker.stop()
        XCTAssertFalse(speaker.isSounding)
        XCTAssertEqual(seen(), [true, false])
    }

    func testNothingPlaysWhenStoppedOrUnwantedMeanwhile() async throws {
        let speaker = Speaker()
        let sound = tone(1)
        try await speaker.say {
            speaker.stop()
            return sound
        }
        XCTAssertFalse(speaker.isSounding)
        try await speaker.say({ sound }, unless: { true })
        XCTAssertFalse(speaker.isSounding)
    }
}
