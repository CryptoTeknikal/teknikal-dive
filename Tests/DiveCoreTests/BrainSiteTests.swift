import XCTest

@testable import DiveCore

final class BrainSiteTests: XCTestCase {
    func testTakesAnAddressTheWayPeopleWriteIt() {
        for text in ["agents.example.com", " https://agents.example.com/ ", "https://me:pw@agents.example.com/a?b=c"] {
            XCTAssertEqual(BrainSite(text)?.address.absoluteString, "https://agents.example.com", text)
        }
        XCTAssertEqual(BrainSite("http://localhost:8123")?.address.absoluteString, "http://localhost:8123")
        for text in ["", "  ", "http://agents.example.com", "ftp://agents.example.com", "file:///etc/passwd"] {
            XCTAssertNil(BrainSite(text), text)
        }
    }

    func testSignInCarriesTheChallengeAndReadsTheCode() throws {
        let site = try XCTUnwrap(BrainSite("agents.example.com"))
        XCTAssertEqual(site.login(challenge: "abc-_").absoluteString, "https://agents.example.com/auth/login?app=abc-_")
        XCTAssertEqual(BrainSite.code(in: try XCTUnwrap(URL(string: "ctagents://signed-in/?code=x-1"))), "x-1")
        XCTAssertNil(BrainSite.code(in: try XCTUnwrap(URL(string: "ctagents://signed-in/"))))
    }

    func testASiteThatIsNotThereIsUnreachable() async throws {
        let site = try XCTUnwrap(BrainSite("http://127.0.0.1:9"))
        async let asked = site.ask(token: "t")
        async let found = site.recall("budi", token: "t")
        async let topics = site.topics(about: "budi", token: "t")
        async let looked = site.look(at: "1/2", after: "", waits: false, token: "t")
        async let kept = site.keep([Turn(said: "halo")], token: "t")
        async let ordered = site.orders(token: "t")
        async let reported = site.report(Report(.done), on: "a1", token: "t")
        let (listed, look) = await (topics, looked)
        XCTAssertNil(listed)
        XCTAssertEqual(look, .unreachable)
        let (answer, pieces, sent, orders, told) = await (asked, found, kept, ordered, reported)
        XCTAssertEqual(answer, .unreachable)
        XCTAssertNil(pieces)
        XCTAssertEqual(sent, .later)
        XCTAssertNil(orders)
        XCTAssertEqual(told, .later)
    }

    func testAgainstARealSite() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard let address = environment["DIVE_BRAIN"], let token = environment["DIVE_BRAIN_TOKEN"] else {
            throw XCTSkip("Set DIVE_BRAIN and DIVE_BRAIN_TOKEN to run this one")
        }
        let site = try XCTUnwrap(BrainSite(address))
        guard case .known(let text) = await site.ask(token: token) else { return XCTFail("Expected a brain") }
        XCTAssertTrue(text.hasPrefix("## Who"))
        let forged = await site.ask(token: token + "x")
        XCTAssertEqual(forged, .signedOut)
        let found = await site.recall(environment["DIVE_BRAIN_ABOUT"] ?? "farhan", token: token)
        XCTAssertFalse(try XCTUnwrap(found).isEmpty)
        let topics = await site.topics(about: "farhan", token: token)
        let topic = try XCTUnwrap(topics?.first)
        guard case .found(let look) = await site.look(at: topic.id, after: "", waits: false, token: token) else {
            return XCTFail("Expected the topic \(topic.id)")
        }
        XCTAssertEqual(look.topic.id, topic.id)
        let nowhere = await site.look(at: "1/1", after: "", waits: true, token: token)
        XCTAssertEqual(nowhere, .gone)
        let refused = await site.keep([], token: token)
        XCTAssertEqual(refused, .kept)
        let unsigned = await site.keep([Turn(said: "halo")], token: token + "x")
        XCTAssertEqual(unsigned, .later)
        do {
            _ = try await site.token(code: "made-up", verifier: "made-up")
            XCTFail("Expected a refusal")
        } catch {}
    }

    func testTheBrainComesAfterTheHotkeys() {
        let text = About.text(hotkeys: .none, brain: "Farhan, CTO")
        XCTAssertTrue(text.contains("<brain>\nFarhan, CTO\n</brain>"))
        XCTAssertFalse(text.contains("<hotkeys>"))
    }
}
