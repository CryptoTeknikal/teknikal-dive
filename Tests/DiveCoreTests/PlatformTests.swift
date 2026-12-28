import XCTest

@testable import DiveCore

final class PlatformTests: XCTestCase {
    private let ask = AskFirst(on: .windows)

    private func front(_ exe: String, _ role: String? = nil, _ label: String = "") -> Front {
        Front(app: exe, bundleID: exe, focused: role.map { Target(role: $0, label: label) })
    }

    private func reason(_ keys: String, _ front: Front) -> String? {
        ask.reason(for: Step(.key, text: keys), target: nil, front: front)
    }

    func testEnterSendsInAMessengerOnWindows() {
        for exe in ["whatsapp.exe", "whatsapp.root.exe", "telegram.exe", "slack.exe", "ms-teams.exe", "olk.exe"] {
            XCTAssertNotNil(reason("enter", front(exe, "textarea", "Type a message")), exe)
        }
        XCTAssertNil(reason("shift+enter", front("whatsapp.exe", "textarea")))
        XCTAssertNil(reason("enter", front("whatsapp.exe", "textfield", "Search")))
        XCTAssertNil(reason("enter", front("notepad.exe", "textarea")))
        XCTAssertNotNil(ask.reason(for: Step(.type, text: "halo\n"), target: nil, front: front("telegram.exe", "textarea")))
    }

    func testEnterInAWindowsBrowserIsHeldOutsideTheAddressBar() {
        XCTAssertNil(reason("enter", front("msedge.exe", "textfield", "Address and search bar")))
        XCTAssertNotNil(reason("enter", front("chrome.exe", "textarea", "Write a comment")))
        XCTAssertNotNil(reason("enter", front("msedge.exe")))
    }

    func testWindowsShortcutsThatSend() {
        XCTAssertNotNil(reason("ctrl+enter", front("notepad.exe", "textarea")))
        XCTAssertNotNil(reason("alt+s", front("olk.exe", "textarea")))
        XCTAssertNil(reason("alt+s", front("notepad.exe", "textarea")))
        XCTAssertNil(reason("ctrl+n", front("olk.exe")))
    }

    func testWindowsShortcutsThatDelete() {
        for keys in ["delete", "del", "shift+delete", "ctrl+d"] {
            XCTAssertNotNil(reason(keys, front("explorer.exe", "row", "invoice.pdf")), keys)
            XCTAssertNotNil(reason(keys, front("explorer.exe")), keys)
            XCTAssertNil(reason(keys, front("explorer.exe", "textfield", "Name")), keys)
        }
        XCTAssertNotNil(reason("delete", front("outlook.exe", "row", "Invoice")))
        XCTAssertNotNil(reason("shift+delete", front("photos.exe")))
        XCTAssertNil(reason("delete", front("notepad.exe", "textarea")))
        XCTAssertNil(reason("backspace", front("explorer.exe")))
    }

    func testEmptyingTheRecycleBinIsHeld() {
        let button = Target(role: "menuitem", label: "Empty Recycle Bin")
        XCTAssertNotNil(ask.reason(for: Step(.click), target: button, front: front("explorer.exe")))
    }

    func testDeleteIsAnotherKeyOnEachSystem() {
        XCTAssertEqual(KeyCombo("delete", on: .mac)?.key, .backspace)
        XCTAssertEqual(KeyCombo("delete", on: .windows)?.key, .forwardDelete)
        XCTAssertEqual(KeyCombo("backspace", on: .windows)?.key, .backspace)
        for platform in [Platform.mac, .windows] {
            for keys in ["backspace", "forwarddelete", "ctrl+alt+d"] {
                let combo = KeyCombo(keys, on: platform)
                XCTAssertEqual(combo.flatMap { KeyCombo($0.text, on: platform) }, combo)
            }
        }
    }

    func testKeysAreShownTheWayTheirSystemDoes() {
        XCTAssertEqual(KeyCombo("ctrl+alt+d", on: .windows)?.symbols(on: .windows), "Ctrl + Alt + D")
        XCTAssertEqual(KeyCombo("win+shift+delete", on: .windows)?.symbols(on: .windows), "Shift + Win + Delete")
        XCTAssertEqual(KeyCombo("cmd+delete", on: .mac)?.symbols(on: .mac), "⌘Delete")
    }

    func testOnlyLettersGoingIntoAFieldCountAsWriting() {
        XCTAssertTrue(Step(.key, text: "a").writes(on: .windows))
        XCTAssertFalse(Step(.key, text: "ctrl+a").writes(on: .windows))
        XCTAssertTrue(Step(.key, text: "ctrl+a").writes(on: .mac))
        XCTAssertFalse(Step(.key, text: "cmd+a").writes(on: .mac))
    }

    func testClaudeIsToldWhichSystemItIs() {
        XCTAssertTrue(Tool.prompt(on: .mac).contains("the user's Mac live"))
        XCTAssertFalse(Tool.prompt(on: .windows).contains("Mac"))
        XCTAssertTrue(Tool.prompt(on: .windows).contains("shortcuts use ctrl"))
        let schema = "\(Tool.schema(on: .windows))"
        XCTAssertFalse(schema.contains("hotkey"))
        XCTAssertFalse(schema.contains("cmd"))
        XCTAssertTrue("\(Tool.schema(on: .mac))".contains("hotkey"))
    }

    func testSettingsPagesOpenByTheirOwnAddress() {
        XCTAssertNotNil(Links.url("ms-settings:sound", on: .windows))
        XCTAssertNil(Links.url("ms-settings:sound", on: .mac))
        XCTAssertNil(Links.url("search-ms:query=x", on: .windows))
    }
}
