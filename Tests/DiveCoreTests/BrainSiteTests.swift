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
        let answer = await BrainSite("http://127.0.0.1:9")?.ask(token: "t")
        XCTAssertEqual(answer, .unreachable)
        let found = await BrainSite("http://127.0.0.1:9")?.recall("budi", token: "t")
        XCTAssertNil(found)
        let kept = await BrainSite("http://127.0.0.1:9")?.keep([Turn(said: "halo")], token: "t")
        XCTAssertEqual(kept, .later)
        let orders = await BrainSite("http://127.0.0.1:9")?.orders(token: "t")
        XCTAssertNil(orders)
        let reported = await BrainSite("http://127.0.0.1:9")?.report(Report(.done), on: "a1", token: "t")
        XCTAssertEqual(reported, .later)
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
