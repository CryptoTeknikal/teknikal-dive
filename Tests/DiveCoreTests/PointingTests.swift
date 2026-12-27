import XCTest

@testable import DiveCore

final class PointingTests: XCTestCase {
    private let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
    private let room = CGSize(width: 260, height: 60)
    private let home = CGPoint(x: 100, y: 100)
    private let button = CGPoint(x: 700, y: 400)

    func testGlidesLongerOverMoreGroundButNeverSlowly() {
        let near = Glide.seconds(from: home, to: CGPoint(x: 160, y: 100))
        let far = Glide.seconds(from: home, to: button)
        XCTAssertLessThan(near, far)
        XCTAssertEqual(Glide.seconds(from: home, to: home), 0.1)
        XCTAssertEqual(Glide.seconds(from: .zero, to: CGPoint(x: 5000, y: 0)), 0.28)
    }

    func testLabelStaysOnTheScreen() {
        XCTAssertEqual(LabelSide(tip: button, room: room, screen: screen), LabelSide(isLeft: false, isAbove: false))
        XCTAssertEqual(
            LabelSide(tip: CGPoint(x: 1400, y: 20), room: room, screen: screen), LabelSide(isLeft: true, isAbove: true))
    }

    func testGivesTheCursorBackAfterSeveralClicks() {
        var loan = CursorLoan()
        loan.take(now: home, to: button)
        loan.take(now: button, to: CGPoint(x: 20, y: 30))
        XCTAssertEqual(loan.giveBack(now: CGPoint(x: 21, y: 30)), home)
        XCTAssertNil(loan.giveBack(now: CGPoint(x: 20, y: 30)))
    }

    func testLeavesTheCursorWhereTheUserMovedIt() {
        var loan = CursorLoan()
        loan.take(now: home, to: button)
        XCTAssertNil(loan.giveBack(now: CGPoint(x: 900, y: 500)))
        loan.take(now: home, to: button)
        loan.take(now: CGPoint(x: 900, y: 500), to: button)
        XCTAssertEqual(loan.giveBack(now: button), CGPoint(x: 900, y: 500))
    }
}
