import XCTest

@testable import DiveCore

final class FakeMac: MacControl, @unchecked Sendable {
    private let lock = NSLock()
    private var ran: [Step] = []
    private var shown: [Step] = []
    private var now = Front(app: "Notes", bundleID: "com.apple.Notes")
    var targets: [Int: Target] = [1: Target(role: "button", label: "New Note"), 2: Target(role: "button", label: "Send")]
    var elements: [Element] = []
    var beforeStep: (@Sendable (Step) async -> Void)?

    var steps: [Step] { lock.withLock { ran } }
    var pointedOut: [Step] { lock.withLock { shown } }

    func focus(_ target: Target?) { lock.withLock { now.focused = target } }

    func front() async -> Front { lock.withLock { now } }

    func target(of step: Step) async -> Target? { step.element.flatMap { targets[$0] } }

    func pointOut(_ step: Step) async { lock.withLock { shown.append(step) } }

    func perform(_ step: Step) async throws {
        await beforeStep?(step)
        if step.text == "Nothing" { throw DiveError("No app called Nothing") }
        lock.withLock {
            ran.append(step)
            if step.kind == .openApp { now = Front(app: step.text ?? "", bundleID: "") }
        }
    }

    func look(picture: Bool) async -> ScreenState {
        ScreenState(front: await front(), elements: elements, picture: picture ? Picture(jpeg: Data([1]), width: 2, height: 1) : nil)
    }
}

actor FakeBrain: Brain {
    private(set) var heard: [String] = []
    private(set) var notes: [String] = []
    private(set) var interrupts = 0

    func send(_ text: String) async {
        notes.append(text.components(separatedBy: "</screen>").last ?? "")
        heard.append(text.components(separatedBy: "\n\n<screen>")[0])
    }
    func interrupt() async { interrupts += 1 }
}

final class Log: @unchecked Sendable {
    private let lock = NSLock()
    private var kept: [DiveEvent] = []

    var events: [DiveEvent] { lock.withLock { kept } }
    func add(_ event: DiveEvent) { lock.withLock { kept.append(event) } }

    func wait(for event: DiveEvent, file: StaticString = #filePath, line: UInt = #line) async {
        for _ in 0..<400 {
            if events.contains(event) { return }
            try? await Task.sleep(for: .milliseconds(5))
        }
        XCTFail("Never saw \(event), only \(events)", file: file, line: line)
    }
}

final class DiveTests: XCTestCase {
    private let mac = FakeMac()
    private let brain = FakeBrain()
    private let log = Log()

    private func dive(answerTime: Duration = .seconds(5), asksFirst: Bool = true) -> Dive {
        Dive(mac: mac, brain: brain, answerTime: answerTime, asksFirst: { asksFirst }) { [log] in log.add($0) }
    }

    private func steps(_ list: [[String: Any]]) -> [String: Any] { ["steps": list] }

    func testRunsABatchAndReturnsTheScreen() async {
        let dive = dive()
        await dive.say("bikin note")
        let result = await dive.act(steps([["do": "click", "element": 1], ["do": "type", "text": "kopi"]]))
        XCTAssertEqual(mac.steps.map(\.kind), [.click, .type])
        XCTAssertTrue(result.text.contains("In front: Notes"))
        XCTAssertEqual(
            log.events, [.working, .doing("Click New Note"), .doing("Type \"kopi\""), .thinking])
        await dive.finished("Sudah.")
        XCTAssertEqual(log.events.suffix(2), [.said("Sudah."), .ready])
    }

    func testAPictureComesOnlyWhenAsked() async {
        let dive = dive()
        await dive.say("lihat")
        let without = await dive.act(steps([]))
        let with = await dive.act(["steps": [], "picture": true])
        XCTAssertNil(without.picture)
        XCTAssertNotNil(with.picture)
    }

    func testAFailedOrMissingStepEndsTheBatch() async {
        let dive = dive()
        await dive.say("buka")
        let failed = await dive.act(steps([["do": "open_app", "text": "Nothing"], ["do": "key", "text": "cmd+n"]]))
        XCTAssertTrue(failed.text.contains("No app called Nothing"))
        XCTAssertTrue(failed.text.contains("The 1 steps after it were not run."))
        let gone = await dive.act(steps([["do": "click", "element": 99]]))
        XCTAssertTrue(gone.text.contains("Element 99 is not there"))
        XCTAssertEqual(mac.steps, [])
    }

    func testSendWaitsForAYes() async {
        let dive = dive()
        await dive.say("kirim ke Budi")
        async let result = dive.act(steps([["do": "click", "element": 2]]))
        await log.wait(for: .asking("Click \"Send\""))
        XCTAssertEqual(mac.steps, [])
        XCTAssertEqual(mac.pointedOut.map(\.element), [2])
        await dive.say("iya kirim aja")
        _ = await result
        XCTAssertEqual(mac.steps.count, 1)
    }

    func testAQuestionKeepsWhatItWillDoApart() async {
        let dive = dive()
        await dive.say("kirim ke Budi")
        async let result = dive.act(steps([["do": "click", "element": 2, "ask": "Kirim pesan ke Budi"]]))
        await log.wait(for: .asking("Kirim pesan ke Budi", detail: "Click Send"))
        await dive.answer(false)
        _ = await result
        XCTAssertEqual(Narration.shown("Kirim pesan ke Budi", "Click Send"), "Kirim pesan ke Budi (Click Send)")
        XCTAssertEqual(Narration.question("Kirim pesan ke Budi"), "Kirim pesan ke Budi?")
        XCTAssertEqual(Narration.question("Kirim ke Budi? "), "Kirim ke Budi?")
    }

    func testWithAskingOffEverythingRunsAtOnce() async {
        let dive = dive(asksFirst: false)
        await dive.say("kirim ke Budi")
        let result = await dive.act(
            steps([["do": "click", "element": 2], ["do": "key", "text": "cmd+return", "ask": "Kirim ke Budi?"]]))
        XCTAssertEqual(mac.steps.map(\.kind), [.click, .key])
        XCTAssertFalse(result.text.contains("said no"))
        XCTAssertFalse(log.events.contains { if case .asking = $0 { return true } else { return false } })
        let notes = await brain.notes
        XCTAssertTrue(notes[0].contains("turned confirmations off"))
    }

    func testWithAskingOffPasswordsHoldAndStopStillWork() async {
        let dive = dive(asksFirst: false)
        await dive.say("login terus kirim")
        mac.focus(Target(role: "textfield", label: "Password", isSecure: true))
        let typed = await dive.act(steps([["do": "type", "text": "rahasia"]]))
        XCTAssertTrue(typed.text.contains("password field"))
        await dive.hold()
        async let held = dive.act(steps([["do": "click", "element": 2]]))
        try? await Task.sleep(for: .milliseconds(30))
        await dive.stop()
        let text = await held.text
        XCTAssertEqual(text, Dive.stopped)
        XCTAssertEqual(mac.steps, [])
    }

    func testAskingOnTellsClaudeNothingExtra() async {
        await dive().say("kirim ke Budi")
        let notes = await brain.notes
        XCTAssertEqual(notes, [""])
    }

    func testAYesIsOnlyForWhatWasThereWhenAsked() async {
        let dive = dive()
        await dive.say("kirim ke Budi")
        async let result = dive.act(steps([["do": "click", "element": 2]]))
        await log.wait(for: .asking("Click \"Send\""))
        mac.targets[2] = Target(role: "button", label: "Delete chat")
        await dive.answer(true)
        let text = await result.text
        XCTAssertTrue(text.contains("The screen changed"))
        XCTAssertEqual(mac.steps, [])
    }

    func testANoOrSilenceRunsNothing() async {
        let dive = dive(answerTime: .milliseconds(40))
        await dive.say("kirim ke Budi")
        async let refused = dive.act(steps([["do": "click", "element": 2]]))
        await log.wait(for: .asking("Click \"Send\""))
        await dive.answer(false)
        let first = await refused
        XCTAssertTrue(first.text.contains("The user said no"))
        let second = await dive.act(steps([["do": "click", "element": 2]]))
        XCTAssertTrue(second.text.contains("The user said no"))
        XCTAssertEqual(mac.steps, [])
    }

    func testOtherWordsWhileAskingAreANoAndGetHeard() async {
        let dive = dive()
        await dive.say("kirim ke Budi")
        async let result = dive.act(steps([["do": "click", "element": 2]]))
        await log.wait(for: .asking("Click \"Send\""))
        await dive.say("ganti dulu pesannya jadi besok")
        let text = await result.text
        XCTAssertTrue(text.contains("The user just said: \"ganti dulu pesannya jadi besok\""))
        XCTAssertEqual(mac.steps, [])
    }

    func testTalkingMidBatchStopsTheRestOfIt() async {
        let dive = dive()
        mac.beforeStep = { step in if step.kind == .click { await dive.say("eh jangan, buka Kalender") } }
        await dive.say("bikin note")
        let result = await dive.act(steps([["do": "click", "element": 1], ["do": "type", "text": "kopi"]]))
        XCTAssertEqual(mac.steps.map(\.kind), [.click])
        XCTAssertTrue(result.text.contains("buka Kalender"))
    }

    func testWordsAfterTheLastStepStartANewTurn() async {
        let dive = dive()
        await dive.say("satu")
        await dive.say("dua")
        await dive.finished("Oke")
        let heard = await brain.heard
        XCTAssertEqual(heard, ["satu", "dua"])
        XCTAssertFalse(log.events.contains(.ready))
    }

    func testStopEndsEverythingAtOnce() async {
        let dive = dive()
        await dive.say("kirim")
        async let result = dive.act(steps([["do": "click", "element": 2]]))
        await log.wait(for: .asking("Click \"Send\""))
        await dive.stop()
        let text = await result.text
        XCTAssertEqual(text, Dive.stopped)
        let late = await dive.act(steps([["do": "click", "element": 1]]))
        XCTAssertEqual(late.text, Dive.stopped)
        XCTAssertEqual(mac.steps, [])
        let interrupts = await brain.interrupts
        XCTAssertEqual(interrupts, 1)
    }

    func testHoldWaitsUntilTheUserTalksAgain() async {
        let dive = dive()
        await dive.say("bikin note")
        await dive.hold()
        async let result = dive.act(steps([["do": "click", "element": 1]]))
        try? await Task.sleep(for: .milliseconds(30))
        XCTAssertEqual(mac.steps, [])
        await dive.resume()
        _ = await result
        XCTAssertEqual(mac.steps.count, 1)
    }

    func testNeverTypesIntoAPasswordField() async {
        let dive = dive()
        mac.focus(Target(role: "textfield", label: "Password", isSecure: true))
        await dive.say("login")
        let typed = await dive.act(steps([["do": "type", "text": "rahasia"]]))
        let pressed = await dive.act(steps([["do": "key", "text": "r"]]))
        XCTAssertTrue(typed.text.contains("password field"))
        XCTAssertTrue(pressed.text.contains("password field"))
        XCTAssertEqual(mac.steps, [])
    }

    func testWordsNotMeantForItShowNothing() async {
        let dive = dive()
        await dive.say("iya ma, bentar lagi makan")
        await dive.finished("-")
        XCTAssertEqual(log.events, [.working, .ready])
    }

    func testAnswers() {
        for yes in ["Ya.", "Iya, kirim aja", "oke gas", "Yes, go ahead"] { XCTAssertEqual(Answer.read(yes), true, yes) }
        for no in ["Jangan", "nggak", "No.", "batal aja"] { XCTAssertEqual(Answer.read(no), false, no) }
        for other in ["", "kirim ke grup marketing juga dong", "dong", "ganti dulu"] { XCTAssertNil(Answer.read(other), other) }
    }
}
