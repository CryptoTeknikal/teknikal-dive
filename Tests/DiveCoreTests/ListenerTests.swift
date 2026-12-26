import XCTest

@testable import DiveCore

private actor FakeEar: Ear {
    let words: String
    let delay: Duration
    private(set) var count = 0

    init(_ words: String, delay: Duration = .zero) {
        self.words = words
        self.delay = delay
    }

    func hear(_ samples: [Int16]) { count += samples.count }
    func cancel() {}
    func finish() async throws -> String {
        try await Task.sleep(for: delay)
        if words == "broken" { throw DiveError("no credit") }
        return words
    }
}

private final class Ears: @unchecked Sendable {
    private let lock = NSLock()
    private var left: [FakeEar]
    init(_ ears: [FakeEar]) { left = ears }
    func next() -> Ear { lock.withLock { left.removeFirst() } }
}

private actor Events {
    private(set) var all: [ListenerEvent] = []
    func add(_ event: ListenerEvent) { all.append(event) }
}

final class ListenerTests: XCTestCase {
    private let events = Events()

    private func listener(_ ears: [FakeEar]) -> Listener {
        let ears = Ears(ears)
        return Listener(makeEar: { ears.next() }, onEvent: { [events] in await events.add($0) })
    }

    private func play(_ seconds: Double, _ level: Int16, to listener: Listener) async {
        for _ in 0..<Int(seconds * 50) {
            await listener.hear((0..<UtteranceDetector.frame).map { $0 % 2 == 0 ? level : -level })
        }
    }

    func testLeftOnEverySentenceIsSentInOrder() async {
        let listener = listener([FakeEar("satu", delay: .milliseconds(80)), FakeEar("dua")])
        await listener.open(true)
        for _ in 0..<2 {
            await play(1, 30, to: listener)
            await play(1, 4000, to: listener)
            await play(1, 30, to: listener)
        }
        await listener.settled()
        let words = await events.all.filter { if case .words = $0 { return true } else { return false } }
        XCTAssertEqual(words, [.words("satu"), .words("dua")])
    }

    func testOffHearsNothing() async {
        let listener = listener([])
        await play(1, 4000, to: listener)
        let all = await events.all
        XCTAssertEqual(all, [])
    }

    func testHoldingSendsOnReleaseWithoutAPause() async {
        let ear = FakeEar("buka Notes")
        let listener = listener([ear])
        await listener.press()
        await play(0.5, 4000, to: listener)
        await listener.release(send: true)
        await listener.settled()
        let all = await events.all
        let count = await ear.count
        XCTAssertEqual(all, [.hearing, .ended, .words("buka Notes")])
        XCTAssertEqual(count, 8000)
    }

    func testAShortTapSendsNothing() async {
        let listener = listener([FakeEar("x")])
        await listener.press()
        await listener.release(send: false)
        let all = await events.all
        XCTAssertEqual(all, [.hearing, .nothing])
    }

    func testEmptyWordsAndProblems() async {
        let listener = listener([FakeEar("..."), FakeEar("broken")])
        for _ in 0..<2 {
            await listener.press()
            await listener.release(send: true)
            await listener.settled()
        }
        let all = await events.all
        XCTAssertEqual(all, [.hearing, .ended, .nothing, .hearing, .ended, .problem("no credit")])
    }
}
