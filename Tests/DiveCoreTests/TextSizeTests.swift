import XCTest

@testable import DiveCore

final class TextSizeTests: XCTestCase {
    func testStepsUpAndDownAndStopsAtTheEnds() {
        XCTAssertEqual(TextSize.bigger(than: TextSize.normal), 15)
        XCTAssertEqual(TextSize.smaller(than: 15), TextSize.normal)
        XCTAssertEqual(TextSize.bigger(than: 24), 24)
        XCTAssertEqual(TextSize.smaller(than: 11), 11)
    }

    func testASizeBetweenStepsMovesToTheNextOne() {
        XCTAssertEqual(TextSize.bigger(than: 16), 17)
        XCTAssertEqual(TextSize.smaller(than: 16), 15)
        XCTAssertEqual(TextSize.smaller(than: 90), 24)
    }
}
