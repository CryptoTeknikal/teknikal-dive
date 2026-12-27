import XCTest

@testable import DiveCore

final class RateTests: XCTestCase {
    func testRaisingGlidesFromSampleToSample() {
        XCTAssertEqual(Rate.raise([0, 100, -100], by: 2), [0, 50, 100, 0, -100, -100])
        XCTAssertEqual(Rate.raise([.min, .max], by: 2), [.min, -1, .max, .max])
        XCTAssertEqual(Rate.raise([], by: 2), [])
    }

    func testLoweringTakesTheMiddle() {
        XCTAssertEqual(Rate.lower([1, 2, 3, 30, 30, 30, 9], by: 3), [2, 30])
        XCTAssertEqual(Rate.lower([.min, .min, .min], by: 3), [.min])
    }
}
