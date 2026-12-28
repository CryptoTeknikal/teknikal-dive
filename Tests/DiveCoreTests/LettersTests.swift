import XCTest

@testable import DiveCore

final class LettersTests: XCTestCase {
    private final class Field {
        var text: String
        var coming: [String] = []
        private(set) var reads = 0

        init(_ text: String) { self.text = text }

        func read() -> [UInt16]? {
            reads += 1
            if !coming.isEmpty { text = coming.removeFirst() }
            return Array(text.utf16)
        }
    }

    private func letters(in field: Field, after first: Character = "h", patience: Int = 1500) async -> Letters {
        var letters = Letters(patience: .milliseconds(patience), read: field.read)
        letters.send(first)
        field.coming = [field.text, field.text + String(first)]
        let missing = await letters.arrive()
        XCTAssertNil(missing)
        return letters
    }

    func testWaitsUntilEveryLetterIsThere() async {
        let field = Field("a")
        var letters = await letters(in: field)
        XCTAssertFalse(letters.mayReplace)
        "al".forEach { letters.send($0) }
        field.coming = ["ah", "aha", "ahal"]
        let missing = await letters.arrive()
        XCTAssertNil(missing)
        XCTAssertEqual(field.text, "ahal")
    }

    func testTheFirstLetterMayReplaceASelection() async {
        let field = Field("everything selected")
        var letters = Letters(read: field.read)
        letters.send("h")
        XCTAssertTrue(letters.mayReplace)
        field.coming = ["everything selected", "h"]
        _ = await letters.arrive()
        letters.send("a")
        field.coming = ["h", "ha"]
        let missing = await letters.arrive()
        XCTAssertNil(missing)
        XCTAssertEqual(field.text, "ha")
    }

    func testReturnMayEmptyTheField() async {
        let field = Field("")
        var letters = await letters(in: field)
        letters.sendReturn()
        XCTAssertTrue(letters.mayReplace)
        field.coming = ["h", ""]
        let missing = await letters.arrive()
        XCTAssertNil(missing)
        XCTAssertFalse(letters.mayReplace)
    }

    func testADroppedLetterIsAskedForAgain() async {
        let field = Field("note: ")
        var letters = await letters(in: field, patience: 400)
        "alo dari".forEach { letters.send($0) }
        field.coming = ["note: halo dri"]
        let missing = await letters.arrive()
        XCTAssertEqual(missing, Letters.Missing(erase: 7, retype: "alo dari"))
        "alo dari".forEach { letters.send($0) }
        field.coming = ["note: h", "note: halo dari"]
        let again = await letters.arrive()
        XCTAssertNil(again)
        XCTAssertEqual(field.text, "note: halo dari")
    }

    func testNothingIsErasedThatItDidNotType() async {
        let field = Field("note: ")
        var letters = await letters(in: field, patience: 400)
        "alo".forEach { letters.send($0) }
        field.coming = ["note: hxy"]
        let missing = await letters.arrive()
        XCTAssertNil(missing)
        let reads = field.reads
        letters.send("!")
        _ = await letters.arrive()
        XCTAssertEqual(field.reads, reads)
    }

    func testAFieldThatHidesItsLastSpaceIsNotMended() async {
        let field = Field("")
        var letters = await letters(in: field)
        "alo ".forEach { letters.send($0) }
        field.coming = ["halo"]
        let hidden = await letters.arrive()
        XCTAssertNil(hidden)
        letters.send("D")
        field.coming = ["halo", "halo D"]
        let missing = await letters.arrive()
        XCTAssertNil(missing)
        XCTAssertEqual(field.text, "halo D")
    }

    func testAFieldThatNeverChangesIsWaitedForOnce() async {
        let field = Field("")
        var letters = Letters(patience: .milliseconds(200), read: field.read)
        letters.send("h")
        let missing = await letters.arrive()
        XCTAssertNil(missing)
        let reads = field.reads
        letters.send("a")
        _ = await letters.arrive()
        XCTAssertEqual(field.reads, reads)
    }

    func testAnUnreadableFieldIsNotWaitedFor() async {
        var letters = Letters(read: { nil })
        letters.send("h")
        let missing = await letters.arrive()
        XCTAssertNil(missing)
        XCTAssertTrue(letters.mayReplace)
    }
}
