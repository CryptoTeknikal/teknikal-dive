import XCTest

@testable import DiveCore

private final class Turns: @unchecked Sendable {
    private let lock = NSLock()
    private var kept: [Turn] = []
    var all: [Turn] { lock.withLock { kept } }
    func add(_ turn: Turn) { lock.withLock { kept.append(turn) } }
}

private actor Site {
    private(set) var got: [[Turn]] = []
    private var answers: [BrainSite.Kept]
    init(_ answers: [BrainSite.Kept] = []) { self.answers = answers }
    func keep(_ turns: [Turn]) -> BrainSite.Kept {
        got.append(turns)
        return answers.isEmpty ? .kept : answers.removeFirst()
    }
}

final class TurnTests: XCTestCase {
    private let mac = FakeMac()
    private let log = Log()
    private let turns = Turns()

    private func dive() -> Dive {
        Dive(mac: mac, brain: FakeBrain(), onTurn: { [turns] in turns.add($0) }) { [log] in log.add($0) }
    }

    private func file() -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        return folder.appendingPathComponent("turns.json")
    }

    func testATurnHoldsWhatWasSaidDoneAndAnswered() async {
        let dive = dive()
        await dive.say("kirim ke Budi")
        async let result = dive.act(["steps": [["do": "click", "element": 1], ["do": "click", "element": 2]]])
        await log.wait(for: .asking("Click \"Send\""))
        await dive.say("ganti dulu jadi besok")
        _ = await result
        await dive.finished("Oke, belum dikirim.")
        XCTAssertEqual(turns.all.count, 1)
        let turn = turns.all[0]
        XCTAssertEqual(turn.app, "Notes")
        XCTAssertEqual(turn.said, "kirim ke Budi\nganti dulu jadi besok")
        XCTAssertEqual(turn.did, ["Click New Note", "Asked \"Click \"Send\"\", the user said no"])
        XCTAssertEqual(turn.answer, "Oke, belum dikirim.")
        XCTAssertEqual(turn.outcome, .done)
    }

    func testStoppedAndFailedTurnsSaySoAndOtherTalkIsNotKept() async {
        let dive = dive()
        await dive.say("buka Notes")
        await dive.stop()
        await dive.say("buka Mail")
        await dive.failed("Claude Code closed")
        await dive.say("iya ma, bentar")
        await dive.finished("-")
        XCTAssertEqual(turns.all.map(\.outcome), [.stopped, .failed])
        XCTAssertEqual(turns.all.map(\.answer), ["", "Claude Code closed"])
    }

    func testTurnsWaitOnDiskUntilTheBrainTakesThem() async throws {
        let file = file()
        let log = TurnLog(file: file)
        for number in 0..<25 { await log.add(Turn(said: "\(number)")) }
        let away = Site([.later])
        await log.send { await away.keep($0) }
        let mode = try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int
        XCTAssertEqual(mode, 0o600)
        let reopened = TurnLog(file: file)
        let site = Site([.kept, .refused])
        await reopened.send { await site.keep($0) }
        let got = await site.got
        XCTAssertEqual(got.map(\.count), [20, 5])
        XCTAssertEqual(got.flatMap { $0.map(\.said) }, (0..<25).map(String.init))
        let left = await reopened.count
        XCTAssertEqual(left, 0)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    }

    func testOnlyTheNewestAreKeptWhileTheBrainIsAway() async {
        let log = TurnLog(file: file())
        for number in 0...TurnLog.most { await log.add(Turn(said: "\(number)")) }
        let count = await log.count
        XCTAssertEqual(count, TurnLog.most)
        await log.clear()
        let none = await log.count
        XCTAssertEqual(none, 0)
    }
}
