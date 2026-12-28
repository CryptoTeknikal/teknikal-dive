import DiveCore
import XCTest

@testable import DiveWindows

private struct Bare: Stage {
    func glide(to point: CGPoint, marking frame: CGRect?) async -> Bool { true }
    func hover(over frame: CGRect) async {}
    func press() async {}
    func unmark() async {}
    func stepAside(_ aside: Bool) async {}
    func leavePicture(_ left: Bool) async {}
    func giveKeysBack() async {}
}

final class ComputerTests: XCTestCase {
    private func onDesktop() throws -> Computer {
        guard ProcessInfo.processInfo.environment["DIVE_DESKTOP"] != nil else {
            throw XCTSkip("Set DIVE_DESKTOP to let these tests use the mouse and keyboard")
        }
        return Computer(stage: Bare())
    }

    private func number(_ screen: ScreenState, _ role: String, _ label: String = "") throws -> Int {
        let found = screen.elements.first { $0.target.role == role && (label.isEmpty || $0.target.label.contains(label)) }
        return try XCTUnwrap(found, "No \(role) \(label) in \(screen.text)").id
    }

    func testEveryNamedKeyIsOnTheKeyboard() {
        for name in ["return", "backspace", "forwarddelete", "escape", "f12", "left", "a", "5", ";", "/", "="] {
            XCTAssertNotNil(KeyCombo(name).flatMap { Hands.code(of: $0.key) }, name)
        }
    }

    func testWritesInNotepad() async throws {
        let computer = try onDesktop()
        try await computer.perform(Step(.openApp, text: "Notepad"))
        var screen = await computer.look(picture: false)
        print(screen.text)
        XCTAssertEqual(screen.front.bundleID, "notepad.exe")
        try await computer.perform(Step(.type, text: "halo dari Teknikal Dive\nbaris dua 日本"))
        screen = await computer.look(picture: true)
        print(screen.text)
        XCTAssertTrue(screen.text.contains("halo dari Teknikal Dive"))
        XCTAssertTrue(screen.text.contains("baris dua 日本"))
        XCTAssertGreaterThan(screen.picture?.jpeg.count ?? 0, 10_000)
        try await computer.perform(Step(.key, text: "ctrl+a"))
        try await computer.perform(Step(.key, text: "delete"))
        screen = await computer.look(picture: false)
        XCTAssertFalse(screen.text.contains("baris dua"))
        let quick = "The quick brown fox: 12,345.67 (50%) & \"jumps\" over a_lazy/dog? é ñ 犬!"
        try await computer.perform(Step(.type, text: quick))
        screen = await computer.look(picture: false)
        XCTAssertEqual(screen.elements.first { $0.target.role == "textarea" }?.value, quick)
        try await computer.perform(Step(.key, text: "ctrl+a"))
        try await computer.perform(Step(.key, text: "delete"))
    }

    func testStartDoesNotTakeWhatIsForAnApp() async throws {
        let computer = try onDesktop()
        try await computer.perform(Step(.openApp, text: "Notepad"))
        for turn in 1...5 {
            try await computer.perform(Step(.key, text: "ctrl+escape"))
            try await Task.sleep(for: .milliseconds(turn * 400))
            try await computer.perform(Step(.openApp, text: "Notepad"))
            let front = await computer.front()
            XCTAssertEqual(front.bundleID, "notepad.exe", "turn \(turn)")
        }
    }

    func testFillsAFormInEdge() async throws {
        let computer = try onDesktop()
        try await computer.perform(Step(.openURL, text: "localhost:8123/page.html"))
        var screen = await computer.look(picture: false)
        for _ in 0..<15 where !screen.text.contains("Nama") {
            try await Task.sleep(for: .seconds(1))
            screen = await computer.look(picture: false)
        }
        print(screen.text)
        try await computer.perform(Step(.click, element: number(screen, "textfield", "Nama")))
        try await computer.perform(Step(.type, text: "Budi"))
        screen = await computer.look(picture: true)
        XCTAssertTrue(screen.text.contains("Budi"))
        let button = try number(screen, "button", "Kirim")
        let place = Step(.click, element: button)
        let target = await computer.target(of: place)
        XCTAssertEqual(target, Target(role: "button", label: "Kirim"))
        try await computer.perform(place)
        screen = await computer.look(picture: false)
        XCTAssertTrue(screen.text.contains("TERKIRIM"), screen.text)
    }
}
