import XCTest

@testable import DiveCore

final class LinksTests: XCTestCase {
    func testAddresses() {
        XCTAssertEqual(Links.url("teknikalview.com")?.absoluteString, "https://teknikalview.com")
        XCTAssertEqual(Links.url("https://a.id/x?y=1")?.absoluteString, "https://a.id/x?y=1")
        XCTAssertEqual(Links.url("localhost:3000")?.absoluteString, "http://localhost:3000")
        XCTAssertEqual(Links.url("https://localhost:3000")?.absoluteString, "https://localhost:3000")
        XCTAssertEqual(Links.url("a.id:8080/x")?.absoluteString, "https://a.id:8080/x")
        for refused in ["", "file:///etc/passwd", "javascript:alert(1)", "shortcuts://run-shortcut?name=x"] {
            XCTAssertNil(Links.url(refused), refused)
        }
    }

    func testAppsAreFoundByTheNamePeopleSay() {
        let names = ["Notes", "Microsoft Edge", "Visual Studio Code", "\u{200E}WhatsApp", "Edge Tools Helper App", "Calendar"]
        XCTAssertEqual(AppNames.best("edge", among: names), 1)
        XCTAssertEqual(AppNames.best("WhatsApp", among: names), 3)
        XCTAssertEqual(AppNames.best("visual studio", among: names), 2)
        XCTAssertEqual(AppNames.best("Cal", among: names), 5)
        XCTAssertNil(AppNames.best("Photoshop", among: names))
        XCTAssertNil(AppNames.best("", among: names))
    }
}
