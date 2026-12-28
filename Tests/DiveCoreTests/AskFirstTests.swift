import XCTest

@testable import DiveCore

final class AskFirstTests: XCTestCase {
    private let ask = AskFirst(on: .mac)
    private let notes = Front(app: "Notes", bundleID: "com.apple.Notes")
    private let finder = Front(app: "Finder", bundleID: "com.apple.finder")

    private func whatsApp(_ role: String = "textarea", _ label: String = "Type a message") -> Front {
        Front(app: "WhatsApp", bundleID: "net.whatsapp.WhatsApp", focused: Target(role: role, label: label))
    }

    private func edge(_ role: String, _ label: String) -> Front {
        Front(app: "Edge", bundleID: "com.microsoft.edgemac", focused: Target(role: role, label: label))
    }

    func testButtonsThatSendDeleteOrPayAreHeld() {
        for label in ["Send", "Kirim", "Delete Note", "Hapus", "Bayar sekarang", "Place order", "Submit"] {
            XCTAssertNotNil(ask.reason(for: Step(.click), target: Target(role: "button", label: label), front: notes), label)
        }
    }

    func testOrdinaryClicksGoThrough() {
        for (role, label) in [
            ("button", "New Note"), ("row", "beli kopi, kirim invoice"), ("textfield", "Send to"),
            ("link", "How to delete a file you no longer need"), ("button", "Sent"),
        ] {
            XCTAssertNil(ask.reason(for: Step(.click), target: Target(role: role, label: label), front: notes), label)
        }
        XCTAssertNil(ask.reason(for: Step(.click), target: nil, front: notes))
    }

    func testReturnSendsInAMessengerButNotInItsSearch() {
        XCTAssertNotNil(ask.reason(for: Step(.key, text: "return"), target: nil, front: whatsApp()))
        XCTAssertNotNil(ask.reason(for: Step(.type, text: "halo\n"), target: nil, front: whatsApp()))
        XCTAssertNil(ask.reason(for: Step(.type, text: "halo"), target: nil, front: whatsApp()))
        XCTAssertNil(ask.reason(for: Step(.key, text: "shift+return"), target: nil, front: whatsApp()))
        XCTAssertNil(ask.reason(for: Step(.key, text: "return"), target: nil, front: whatsApp("textfield", "Search")))
    }

    func testReturnInABrowserIsHeldOutsideSearchAndAddress() {
        XCTAssertNil(ask.reason(for: Step(.key, text: "enter"), target: nil, front: edge("textfield", "Address and search bar")))
        XCTAssertNil(ask.reason(for: Step(.type, text: "kopi\n"), target: nil, front: edge("combobox", "Telusuri")))
        XCTAssertNotNil(ask.reason(for: Step(.key, text: "enter"), target: nil, front: edge("textarea", "Write a comment")))
    }

    func testReturnElsewhereIsJustANewLine() {
        XCTAssertNil(ask.reason(for: Step(.type, text: "satu\ndua"), target: nil, front: notes))
    }

    func testShortcutsThatDeleteOrSend() {
        XCTAssertNotNil(ask.reason(for: Step(.key, text: "cmd+delete"), target: nil, front: finder))
        XCTAssertNil(ask.reason(for: Step(.key, text: "cmd+delete"), target: nil, front: notes))
        XCTAssertNotNil(ask.reason(for: Step(.key, text: "cmd+return"), target: nil, front: notes))
        XCTAssertNil(ask.reason(for: Step(.key, text: "cmd+n"), target: nil, front: notes))
    }

    func testClaudeCanAskByItself() {
        let step = Step(.click, x: 10, y: 20, ask: "Kirim pesan ke Budi")
        XCTAssertEqual(ask.reason(for: step, target: nil, front: notes), "Kirim pesan ke Budi")
    }
}
