import XCTest

@testable import DiveCore

final class StepTests: XCTestCase {
    func testReadsAStepAndForgivesANumberSentAsText() {
        XCTAssertEqual(Step(json: ["do": "click", "element": "12"]), Step(.click, element: 12))
        XCTAssertEqual(Step(json: ["do": "click", "x": 10, "y": 20.5]), Step(.click, x: 10, y: 20.5))
        XCTAssertEqual(Step(json: ["do": "type", "text": "halo", "ask": ""]), Step(.type, text: "halo"))
        XCTAssertNil(Step(json: ["do": "format_disk"]))
        XCTAssertNil(Step(json: ["do": "click", "element": 1e300])?.element)
    }

    func testKeyCombos() {
        XCTAssertEqual(KeyCombo("Cmd+Shift+N")?.modifiers, [.command, .shift])
        XCTAssertEqual(KeyCombo("cmd+n")?.key.code, 45)
        XCTAssertEqual(KeyCombo("Enter")?.key, .returnKey)
        XCTAssertNil(KeyCombo("cmd+banana"))
        XCTAssertNil(KeyCombo("hyper+n"))
        XCTAssertNil(KeyCombo(""))
        XCTAssertEqual(KeyCombo("ctrl+option+d")?.symbols(on: .mac), "⌃⌥D")
        XCTAssertEqual(KeyCombo(code: 49, modifiers: [.option])?.text, "option+space")
    }

    func testScreenText() {
        let screen = ScreenState(
            front: Front(app: "Notes", bundleID: "com.apple.Notes"), window: "Notes",
            elements: [
                Element(id: 1, target: Target(role: "button", label: "New \"Note\"")),
                Element(id: 2, target: Target(role: "textarea", label: ""), value: "satu\ndua", isFocused: true),
                Element(id: 3, target: Target(role: "textfield", label: "PIN", isSecure: true), value: "1234"),
            ])
        XCTAssertEqual(
            screen.text,
            """
            <screen>
            In front: Notes, window "Notes"
            [1] button "New 'Note'"
            [2] textarea value="satu\\ndua" focused
            [3] textfield "PIN" password
            </screen>
            """)
    }
}
