import XCTest

#if canImport(CoreGraphics)
    import CoreGraphics
#endif

@testable import DiveCore

final class BarPlaceTests: XCTestCase {
    private let laptop = CGRect(x: 0, y: 80, width: 1440, height: 790)
    private let monitor = CGRect(x: 1440, y: 0, width: 1920, height: 1055)
    private let folded = CGSize(width: 460, height: 58)
    private let talking = CGSize(width: 460, height: 140)

    func testStartsAtTheBottomInTheMiddle() {
        let frame = BarPlace(firstOn: laptop).frame(folded, keptOn: [laptop])
        XCTAssertEqual(frame, CGRect(x: 490, y: 104, width: 460, height: 58))
    }

    func testGrowsUpFromWhereItWasPut() {
        let place = BarPlace(CGRect(x: 200, y: 300, width: 460, height: 58))
        XCTAssertEqual(place.frame(talking, keptOn: [laptop]), CGRect(x: 200, y: 300, width: 460, height: 140))
    }

    func testAtTheTopItGrowsDownAndComesBack() {
        let place = BarPlace(CGRect(x: 200, y: laptop.maxY - 58, width: 460, height: 58))
        XCTAssertEqual(place.frame(talking, keptOn: [laptop]).maxY, laptop.maxY)
        XCTAssertEqual(place.frame(folded, keptOn: [laptop]).minY, laptop.maxY - 58)
    }

    func testDroppedOverAnEdgeItComesBackWhole() {
        let left = BarPlace(CGRect(x: -300, y: 20, width: 460, height: 58)).frame(folded, keptOn: [laptop])
        XCTAssertEqual(left.origin, CGPoint(x: 0, y: 80))
        let right = BarPlace(CGRect(x: 1300, y: 860, width: 460, height: 58)).frame(folded, keptOn: [laptop])
        XCTAssertEqual(right.origin, CGPoint(x: 980, y: 812))
    }

    func testGoesToTheScreenItIsOnOrTheNearestLeft() {
        let place = BarPlace(CGRect(x: 2000, y: 500, width: 460, height: 58))
        XCTAssertEqual(place.frame(folded, keptOn: [laptop, monitor]).minX, 2000)
        XCTAssertEqual(place.frame(folded, keptOn: [laptop]).maxX, laptop.maxX)
    }

    func testMovesByWhatTheMouseMoved() {
        let place = BarPlace(CGRect(x: 200, y: 300, width: 460, height: 58)).moved(right: -50, up: 120)
        XCTAssertEqual(place.frame(folded), CGRect(x: 150, y: 420, width: 460, height: 58))
    }

    func testIsSavedAndReadBack() {
        let place = BarPlace(CGRect(x: 200, y: 300, width: 460, height: 58))
        XCTAssertEqual(BarPlace(place.saved), place)
        XCTAssertNil(BarPlace([1]))
        XCTAssertNil(BarPlace([.nan, 3]))
    }
}
