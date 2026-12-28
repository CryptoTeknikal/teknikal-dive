import XCTest

@testable import DiveCore
@testable import TeknikalDive

@MainActor
final class MicrophoneTests: XCTestCase {
    private final class FakeInput {
        private var feed: Task<Void, Never>?

        init(givesSound: Bool, onFrame: @escaping @Sendable ([Int16]) -> Void) {
            guard givesSound else { return }
            feed = Task.detached {
                while (try? await Task.sleep(for: .milliseconds(20))) != nil {
                    onFrame([Int16](repeating: 100, count: UtteranceDetector.frame))
                }
            }
        }

        deinit { feed?.cancel() }
    }

    private final class Openings { var count = 0 }

    private func microphone(_ openings: Openings, open: @escaping (Int) throws -> Bool) -> Microphone {
        Microphone(patience: .milliseconds(400)) { onFrame in
            openings.count += 1
            return FakeInput(givesSound: try open(openings.count), onFrame: onFrame)
        }
    }

    func testAMicrophoneThatWentDeafIsOpenedAgain() async throws {
        let openings = Openings()
        let microphone = microphone(openings) { $0 > 1 }
        try await microphone.start()
        let heard = expectation(description: "sound")
        let listening = Task {
            for await _ in microphone.frames { return heard.fulfill() }
        }
        await fulfillment(of: [heard], timeout: 5)
        listening.cancel()
        microphone.stop()
        XCTAssertEqual(openings.count, 2)
    }

    func testItKeepsTryingWhileNoMicrophoneIsThere() async throws {
        let openings = Openings()
        let microphone = microphone(openings) {
            if $0 == 2 { throw DiveError("No microphone found") }
            return $0 > 2
        }
        try await microphone.start()
        let heard = expectation(description: "sound")
        let listening = Task {
            for await _ in microphone.frames { return heard.fulfill() }
        }
        await fulfillment(of: [heard], timeout: 5)
        listening.cancel()
        microphone.stop()
        XCTAssertEqual(openings.count, 3)
    }

    func testAWorkingOrClosedMicrophoneIsLeftAlone() async throws {
        let openings = Openings()
        let microphone = microphone(openings) { $0 == 1 }
        try await microphone.start()
        try await Task.sleep(for: .seconds(1))
        microphone.stop()
        try await Task.sleep(for: .seconds(1))
        XCTAssertEqual(openings.count, 1)
    }
}
