import XCTest

@testable import DiveCore

final class FollowUpTests: XCTestCase {
    private let topics = FakeTopics()
    private let started = Started()
    private let recipe = Topic(id: "89/7", title: "Resep edit klip podcast BRI", agent: "F - Assistant", state: "working")
    private let file = FileManager.default.temporaryDirectory.appendingPathComponent("watches-\(UUID().uuidString).json")

    override func tearDown() { try? FileManager.default.removeItem(at: file) }

    private func done(_ last: String, _ answer: String) -> TopicAnswer {
        .found(TopicLook(recipe, isFinished: true, last: last, answer: answer))
    }

    func testTheFollowUpIsTheUsersOwnRequest() async throws {
        let (mac, brain, log) = (FakeMac(), FakeBrain(), Log())
        let kept = Kept()
        let dive = Dive(
            mac: mac, brain: brain, answerTime: .milliseconds(1), askerTime: .seconds(5), onTurn: { kept.add($0) }
        ) { log.add($0) }
        let watch = Watch(recipe, then: "kirim ke Budi")
        let look = TopicLook(recipe, isFinished: true, last: "2", answer: "ini")
        await dive.say("buka notes")
        let isBusy = await dive.follow(watch, look)
        XCTAssertFalse(isBusy)
        await dive.finished("Sudah.")
        let isTaken = await dive.follow(watch, look)
        XCTAssertTrue(isTaken)
        async let result = dive.act(["steps": [["do": "click", "element": 2]]])
        await log.wait(for: .asking("Click \"Send\""))
        try? await Task.sleep(for: .milliseconds(50))
        await dive.answer(true)
        _ = await result
        XCTAssertEqual(mac.steps.count, 1)
        await dive.finished("Terkirim.")
        XCTAssertEqual(log.events.suffix(2), [.said("Terkirim."), .ready])
        XCTAssertNil(kept.all[1].ask)
        XCTAssertEqual(kept.all[1].said, "Once \"Resep edit klip podcast BRI\" is done: kirim ke Budi")
    }

    private actor Link {
        var dive: Dive?
        var watcher: Watcher?
        func set(_ dive: Dive, _ watcher: Watcher) { (self.dive, self.watcher) = (dive, watcher) }
        func watch(_ call: WatchCall) async -> String {
            print("WATCH", call)
            return await watcher?.handle(call, said: dive?.current?.said ?? "") ?? ""
        }
    }

    private func realDive(_ mac: FakeMac, _ log: Log) async throws -> (Dive, ClaudeSession) {
        guard let claude = ProcessInfo.processInfo.environment["DIVE_CLAUDE"] else {
            throw XCTSkip("Set DIVE_CLAUDE to the claude binary to run this one")
        }
        let link = Link()
        let session = ClaudeSession(
            options: .init(claude: claude, model: "claude-sonnet-5-6", about: About.text(hotkeys: .none, brain: "Farhan, edits in CapCut")),
            folder: FileManager.default.temporaryDirectory,
            act: { await link.dive?.act($0) ?? ToolResult(text: "") },
            brain: BrainTools(recall: { _ in "Nothing about that in the brain." }, watch: { await link.watch($0) }),
            onEvent: { event in
                switch event {
                case .finished(let text): await link.dive?.finished(text)
                case .failed(let text): await link.dive?.failed(text)
                }
            })
        let dive = Dive(mac: mac, brain: session, asksFirst: { false }) { log.add($0) }
        let watcher = Watcher(
            source: topics, file: file, pause: .milliseconds(50),
            start: { [started] in
                guard await dive.follow($0, $1) else { return false }
                return started.add($0, $1)
            }, onChange: { [started] in started.show($0) })
        await link.set(dive, watcher)
        return (dive, session)
    }

    private func finish(_ log: Log, after count: Int) async {
        for _ in 0..<4000 {
            if case .failed(let why) = log.events.last { return XCTFail(why) }
            if log.events.count > count, log.events.last == .ready { break }
            try? await Task.sleep(for: .milliseconds(10))
        }
        print(log.events.dropFirst(count).filter { $0 != .thinking })
    }

    func testRealClaudeWaitsForATopicAndGoesOnByItself() async throws {
        let (mac, log) = (FakeMac(), Log())
        let (dive, session) = try await realDive(mac, log)
        await topics.set([recipe])
        await topics.set("89/7", .found(TopicLook(recipe, isFinished: false)))
        await dive.say("kalau topik resep edit klip podcast BRI udah done, langsung edit di CapCut ya, project 1228")
        await finish(log, after: 0)
        XCTAssertEqual(mac.steps, [])
        XCTAssertTrue(started.last.first?.then.contains("CapCut") == true)
        let before = log.events.count
        await topics.set("89/7", done("2", "Hook Timothy di detik 0 sampai 4, terus clip1 full. Teks headline kuning di atas. Rasio 9:16."))
        for _ in 0..<400 where started.all.isEmpty { try? await Task.sleep(for: .milliseconds(5)) }
        await finish(log, after: before)
        await session.end()
        XCTAssertTrue(mac.steps.contains { $0.kind == .openApp && $0.text == "CapCut" })
        XCTAssertTrue(started.last.isEmpty)
    }

    func testRealClaudeWaitsOnWhenTheTopicOnlyAsksSomething() async throws {
        let (mac, log) = (FakeMac(), Log())
        let (dive, session) = try await realDive(mac, log)
        await topics.set([recipe])
        await topics.set("89/7", done("2", "Sebelum gw bikin resepnya: klip yang mana yang mau lu pakai, Timothy atau Andrew?"))
        await dive.say("kalau resep edit klip BRI-nya udah jadi, langsung edit di CapCut")
        await finish(log, after: 0)
        await session.end()
        XCTAssertEqual(started.last.map(\.after), ["2"])
        XCTAssertFalse(mac.steps.contains { $0.kind == .click || $0.kind == .type })
    }

    private final class Kept: @unchecked Sendable {
        private let lock = NSLock()
        private var turns: [Turn] = []
        var all: [Turn] { lock.withLock { turns } }
        func add(_ turn: Turn) { lock.withLock { turns.append(turn) } }
    }
}
