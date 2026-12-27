import XCTest

@testable import DiveCore

final class CutInTests: XCTestCase {
    private func frames(_ seconds: Double, _ level: Int16) -> [[Int16]] {
        (0..<Int(seconds * 50)).map { _ in (0..<UtteranceDetector.frame).map { $0 % 2 == 0 ? level : -level } }
    }

    private func verdicts(_ frames: [[Int16]], isSettled: Bool = true) -> [(Int, CutIn.Verdict)] {
        var cutIn = CutIn()
        return frames.enumerated().compactMap { index, frame in
            cutIn.add(frame, isSettled: isSettled).map { (index + 1, $0) }
        }
    }

    private func framesUntilHeard(_ frames: [[Int16]], isSettled: Bool = true) -> (Int, [[Int16]])? {
        for (count, verdict) in verdicts(frames, isSettled: isSettled) {
            if case .stop(let heard) = verdict { return (count, heard) }
        }
        return nil
    }

    func testWhatIsLeftOfTheReplyDoesNotEvenPauseIt() {
        XCTAssertTrue(verdicts(frames(5, 60)).isEmpty)
        XCTAssertTrue(verdicts((0..<10).flatMap { _ in frames(0.06, 1500) + frames(0.3, 5) }).isEmpty)
        let settling = (0..<5).flatMap { _ in frames(0.22, 1500) + frames(0.3, 5) }
        XCTAssertTrue(verdicts(settling, isSettled: false).isEmpty)
    }

    func testAnEchoOnlyPausesTheReplyAndAfterThreeTimesNotEvenThat() {
        var cutIn = CutIn()
        var all: [CutIn.Verdict] = []
        var fading = 12
        for _ in 0..<500 {
            let isEcho = all.last != .pause || fading > 0
            if all.last == .pause { fading -= 1 }
            guard let verdict = cutIn.add(frames(0.02, isEcho ? 1500 : 5)[0], isSettled: true) else { continue }
            all.append(verdict)
            fading = 12
        }
        XCTAssertEqual(all, [.pause, .resume, .pause, .resume, .pause, .resume])
        XCTAssertTrue(cutIn.hasGivenUp)
    }

    func testTalkingPausesAtOnceAndStopsRightAfter() throws {
        let quiet = frames(2, 30)
        let all = verdicts(quiet + frames(0.5, 2000))
        XCTAssertEqual(all[0].1, .pause)
        XCTAssertLessThanOrEqual(all[0].0 - quiet.count, 4)
        XCTAssertLessThanOrEqual(all[1].0 - quiet.count, 23)
        let (count, heard) = try XCTUnwrap(framesUntilHeard(quiet + frames(1, 2000)))
        XCTAssertEqual(count, all[1].0)
        XCTAssertGreaterThan(heard.filter { UtteranceDetector.level($0) < -45 }.count, 10)
    }

    func testAShortWordAndABreathAreNotAnEcho() {
        let all = verdicts(frames(2, 30) + frames(0.14, 2000) + frames(0.64, 30) + frames(0.5, 2000))
        XCTAssertEqual(all.first?.1, .pause)
        XCTAssertFalse(all.contains { $0.1 == .resume }, "The reply went on between two words")
        guard case .stop = all.last?.1 else { return XCTFail("The words were not heard") }
    }

    func testTalkingWhileItSettlesIsHeardFromTheFirstWord() throws {
        let (count, heard) = try XCTUnwrap(framesUntilHeard(frames(3, 2000), isSettled: false))
        XCTAssertLessThan(count, 40)
        XCTAssertEqual(heard.count, count)
    }

    func testTheListenerTakesTheWholeSentenceFromIt() throws {
        let all = frames(2, 30) + frames(1, 2000) + frames(1, 30)
        let (count, heard) = try XCTUnwrap(framesUntilHeard(all))
        var detector = UtteranceDetector()
        var taken = 0
        var hasEnded = false
        for frame in heard + all.dropFirst(count) {
            for event in detector.add(frame) {
                switch event {
                case .began(let samples), .more(let samples): taken += samples.filter { abs($0) == 2000 }.count
                case .ended: hasEnded = true
                case .dropped: XCTFail("The sentence was dropped")
                }
            }
        }
        XCTAssertEqual(taken, UtteranceDetector.sampleRate)
        XCTAssertTrue(hasEnded)
    }
}
