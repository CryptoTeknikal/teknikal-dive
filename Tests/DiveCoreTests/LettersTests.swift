import XCTest

@testable import DiveCore

final class LettersTests: XCTestCase {
    private final class Slow {
        var text: String
        var coming: [String] = []
        private(set) var reads = 0

        init(_ text: String) { self.text = text }

        func read() -> Letters.Field? {
            reads += 1
            if !coming.isEmpty { text = coming.removeFirst() }
            return Letters.Field(length: text.utf16.count, mark: UInt64(bitPattern: Int64(text.hashValue)))
        }
    }

    func testWaitsUntilEveryLetterIsThere() async {
        let field = Slow("a")
        var letters = Letters(read: field.read)
        letters.send(1)
        XCTAssertTrue(letters.mayReplace)
        field.coming = ["a", "a", "ab"]
        await letters.arrive()
        XCTAssertFalse(letters.mayReplace)
        letters.send(2)
        field.coming = ["ab", "abc", "abcd"]
        await letters.arrive()
        XCTAssertEqual(field.text, "abcd")
    }

    func testTheFirstLetterMayReplaceASelection() async {
        let field = Slow("everything selected")
        var letters = Letters(read: field.read)
        letters.send(1)
        field.coming = ["everything selected", "h"]
        await letters.arrive()
        letters.send(1)
        field.coming = ["h", "ha"]
        await letters.arrive()
        XCTAssertEqual(field.text, "ha")
    }

    func testReturnMayEmptyTheField() async {
        let field = Slow("")
        var letters = Letters(read: field.read)
        letters.send(1)
        field.coming = ["h"]
        await letters.arrive()
        letters.send(1, mayReplace: true)
        field.coming = ["h", ""]
        await letters.arrive()
        XCTAssertEqual(field.text, "")
        XCTAssertFalse(letters.mayReplace)
    }

    func testAFieldThatNeverChangesIsWaitedForOnce() async {
        let field = Slow("")
        var letters = Letters(patience: .milliseconds(30), read: field.read)
        letters.send(1)
        await letters.arrive()
        let reads = field.reads
        letters.send(1)
        await letters.arrive()
        XCTAssertEqual(field.reads, reads)
    }

    func testAnUnreadableFieldIsNotWaitedFor() async {
        var letters = Letters(read: { nil })
        letters.send(1)
        await letters.arrive()
        XCTAssertTrue(letters.mayReplace)
    }
}
