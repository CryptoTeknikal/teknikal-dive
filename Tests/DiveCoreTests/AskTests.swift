import XCTest

@testable import DiveCore

final class AskTests: XCTestCase {
    private let mac = FakeMac()
    private let brain = FakeBrain()
    private let log = Log()
    private let ask = Ask(id: "a1", from: "F - Assistant", said: "kirim ke Budi")

    private final class Turns: @unchecked Sendable {
        private let lock = NSLock()
        private var kept: [Turn] = []
        var all: [Turn] { lock.withLock { kept } }
        func add(_ turn: Turn) { lock.withLock { kept.append(turn) } }
    }
    private let turns = Turns()

    private func dive(answerTime: Duration = .seconds(5), askerTime: Duration = .seconds(5)) -> Dive {
        Dive(
            mac: mac, brain: brain, answerTime: answerTime, askerTime: askerTime, asksFirst: { false },
            onTurn: { [turns] in turns.add($0) }
        ) { [log] in log.add($0) }
    }

    private let send: [String: Any] = ["steps": [["do": "click", "element": 2]]]

    func testItAsksBeforeSendingEvenWithAskingTurnedOff() async {
        let dive = dive(answerTime: .milliseconds(1))
        let isTaken = await dive.take(ask)
        XCTAssertTrue(isTaken)
        async let result = dive.act(send)
        await log.wait(for: .asking("Click \"Send\""))
        try? await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(mac.steps, [])
        await dive.answer(true)
        _ = await result
        XCTAssertEqual(mac.steps.count, 1)
        await dive.finished("Terkirim.")
        XCTAssertEqual(log.events.suffix(2), [.reported("Terkirim."), .ready])
        let notes = await brain.notes
        XCTAssertFalse(notes[0].contains("confirmations off"))
        let turn = turns.all[0]
        XCTAssertEqual(turn.said, "kirim ke Budi")
        XCTAssertEqual(
            Report(turn),
            Report(.done, "Terkirim.", did: ["Asked \"Click \"Send\"\", the user said yes", "Click Send"]))
    }

    func testNobodyAnsweringMeansNo() async {
        let dive = dive(askerTime: .milliseconds(20))
        _ = await dive.take(ask)
        let result = await dive.act(send)
        XCTAssertTrue(result.text.contains("The user said no"))
        XCTAssertEqual(mac.steps, [])
    }

    func testItsOwnAskingSwitchComesBackAfterTheAsk() async {
        let dive = dive()
        _ = await dive.take(ask)
        await dive.finished("-")
        XCTAssertEqual(turns.all.map(\.ask), ["a1"])
        await dive.say("kirim")
        _ = await dive.act(send)
        XCTAssertEqual(mac.steps.count, 1)
    }

    func testBusyWithTheUserItRefuses() async {
        let dive = dive()
        await dive.say("buka notes")
        let isTaken = await dive.take(ask)
        XCTAssertFalse(isTaken)
        await dive.finished("Sudah.")
        XCTAssertEqual(turns.all.map(\.ask), [nil])
    }

    func testClaudeIsToldWhoAsksAndTheUserCanStopIt() async {
        let dive = dive()
        _ = await dive.take(ask)
        let heard = await brain.heard
        XCTAssertTrue(heard[0].contains("from F - Assistant"))
        XCTAssertTrue(heard[0].contains("<ask>\nkirim ke Budi\n</ask>"))
        await dive.stop()
        XCTAssertEqual(Report(turns.all[0]), Report(.stopped, "The user stopped it on the \(Platform.current.name)."))
    }

    func testAnAnswerFitsOnlyTheQuestionItIsFor() {
        var watch = AskWatch()
        XCTAssertNil(watch.saw(.asking("Kirim?")))
        watch.begin(ask)
        XCTAssertEqual(watch.saw(.doing("Open Mail")), Report(.working, "Open Mail"))
        XCTAssertEqual(watch.saw(.asking("Kirim?", detail: "Click Send")), Report(.asking, "Kirim? (Click Send)", question: 1))
        XCTAssertTrue(watch.fits(Order(id: "a1", .answer, question: 1, yes: true)))
        XCTAssertFalse(watch.fits(Order(id: "a1", .answer, question: 2, yes: true)))
        XCTAssertFalse(watch.fits(Order(id: "b2", .answer, question: 1, yes: true)))
        XCTAssertEqual(watch.saw(.working), Report(.working))
        XCTAssertFalse(watch.fits(Order(id: "a1", .answer, question: 1, yes: true)))
        XCTAssertEqual(watch.saw(.asking("Hapus?")), Report(.asking, "Hapus?", question: 2))
        XCTAssertFalse(watch.fits(Order(id: "a1", .answer, question: 1, yes: true)))
        XCTAssertTrue(watch.fits(Order(id: "a1", .stop)))
        watch.end("b2")
        XCTAssertNotNil(watch.ask)
        watch.end("a1")
        XCTAssertFalse(watch.fits(Order(id: "a1", .stop)))
    }

    func testReadsTheOrdersOfTheSite() throws {
        let sent = Data(#"[{"id":"a1","do":"ask","from":"F","said":" buka "},{"id":"a1","do":"answer","question":1,"yes":true}]"#.utf8)
        let orders = try JSONDecoder().decode([Order].self, from: sent)
        XCTAssertEqual(Ask(orders[0]), Ask(id: "a1", from: "F", said: "buka"))
        XCTAssertNil(Ask(orders[1]))
        XCTAssertEqual(orders[1], Order(id: "a1", .answer, question: 1, yes: true))
    }

    func testTurnsKeptByAnOlderVersionAreStillRead() throws {
        let old = Data(#"[{"id":"x","at":1,"app":"","said":"halo","did":[],"answer":"","outcome":"done"}]"#.utf8)
        XCTAssertNil(try JSONDecoder().decode([Turn].self, from: old)[0].ask)
    }
}
