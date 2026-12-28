import XCTest

@testable import DiveCore

final class UserHotkeysTests: XCTestCase {
    static let agents = "id.cryptoteknikal.agents.mac"
    static let settings = Data(
        #"""
        {"profiles": [{"name": "Old", "complex_modifications": {"rules": []}}, {"name": "Now", "selected": true,
        "complex_modifications": {"rules": [
          {"description": "Layer", "manipulators": [
            {"type": "basic", "from": {"key_code": "caps_lock", "modifiers": {"mandatory": ["shift"]}},
             "to": [{"key_code": "caps_lock", "hold_down_milliseconds": 200}, {"key_code": "vk_none"}]},
            {"type": "basic", "from": {"key_code": "caps_lock"},
             "to": [{"set_variable": {"name": "layer", "value": 1}}],
             "to_after_key_up": [{"set_variable": {"name": "layer", "value": 0}}]}]},
          {"description": "Agents", "manipulators": [
            {"type": "basic", "description": "Caps Lock + F: Agent Support",
             "conditions": [{"type": "variable_if", "name": "layer", "value": 1},
               {"type": "frontmost_application_if", "bundle_identifiers": ["^id\\.cryptoteknikal\\.agents\\.mac$"]}],
             "from": {"key_code": "f", "modifiers": {"optional": ["any"]}},
             "to": [{"shell_command": "open -g agentsmac://press/8"}]},
            {"type": "basic", "description": "Caps Lock + F: Agent Support",
             "conditions": [{"type": "variable_if", "name": "layer", "value": 1},
               {"type": "frontmost_application_unless", "bundle_identifiers": ["^id\\.cryptoteknikal\\.agents\\.mac$"]}],
             "from": {"key_code": "f", "modifiers": {"optional": ["any"]}},
             "to": [{"shell_command": "open agentsmac://go/8"}]},
            {"type": "basic", "description": "Caps Lock + Space: voice note, again to send it",
             "conditions": [{"type": "variable_if", "name": "layer", "value": 1},
               {"type": "frontmost_application_if", "bundle_identifiers": ["^id\\.cryptoteknikal\\.agents\\.mac$"]}],
             "from": {"key_code": "spacebar"}, "to": [{"shell_command": "open -g agentsmac://voice"}]},
            {"type": "basic", "description": "Caps Lock + spacebar: Mentor HUD, talk",
             "conditions": [{"type": "variable_if", "name": "layer", "value": 1}],
             "from": {"key_code": "spacebar"},
             "to": [{"key_code": "f13", "modifiers": ["left_command", "left_control", "left_option", "left_shift"]}]},
            {"type": "basic", "description": "Command + Caps Lock + +: the next session",
             "conditions": [{"type": "variable_if", "name": "layer", "value": 1}],
             "from": {"key_code": "equal_sign", "modifiers": {"mandatory": ["command"], "optional": ["any"]}},
             "to": [{"shell_command": "open agentsmac://step/next"}]}]},
          {"description": "Hides everything at once", "manipulators": [
            {"type": "basic", "description": "Caps Lock + /: panic button",
             "conditions": [{"type": "variable_if", "name": "layer", "value": 1}],
             "from": {"key_code": "slash"}, "to": [{"shell_command": "notifyutil -p panic"}]}]},
          {"description": "Others", "manipulators": [
            {"type": "basic", "conditions": [{"type": "variable_if", "name": "other", "value": 1}],
             "from": {"key_code": "x"}, "to": [{"key_code": "y"}]},
            {"type": "basic", "from": {"key_code": "right_command"}, "to": [{"key_code": "return_or_enter"}]},
            {"type": "basic", "from": {"key_code": "h", "modifiers": {"mandatory": ["right_option"]}},
             "to": [{"key_code": "left_arrow"}]}]},
          {"description": "Off", "enabled": false, "manipulators": [
            {"type": "basic", "from": {"key_code": "k", "modifiers": {"mandatory": ["control"]}},
             "to": [{"key_code": "up_arrow"}]}]}
        ]}}]}
        """#.utf8)

    private let hotkeys = UserHotkeys(karabiner: settings)

    func testListsWhatEachOneDoes() {
        XCTAssertEqual(
            hotkeys.text,
            """
            Caps Lock + F: Agent Support
            Caps Lock + Space: voice note, again to send it (with id.cryptoteknikal.agents.mac in front)
            Caps Lock + Space: Mentor HUD, talk
            Command + Caps Lock + =: the next session
            Caps Lock + /: panic button (Hides everything at once)
            Option + H: presses left
            """)
    }

    func testFindsOneHoweverItIsWritten() {
        for text in ["Caps Lock + F", "caps+f", "CapsLock+F", "caps_lock + f"] {
            XCTAssertEqual(
                hotkeys.find(text, in: "com.apple.Notes")?.actions, [.shell("open agentsmac://go/8")], text)
        }
        XCTAssertEqual(hotkeys.find("caps + /", in: "")?.does, "panic button (Hides everything at once)")
        XCTAssertEqual(hotkeys.find("cmd + caps lock + +", in: "")?.does, "the next session")
        XCTAssertNil(hotkeys.find("caps + 9", in: ""))
        XCTAssertNil(hotkeys.find("f", in: ""))
        XCTAssertNil(hotkeys.find("", in: ""))
    }

    func testTheAppInFrontPicksTheAction() {
        XCTAssertEqual(
            hotkeys.find("caps+f", in: UserHotkeysTests.agents)?.actions, [.shell("open -g agentsmac://press/8")])
        XCTAssertEqual(hotkeys.find("caps+space", in: UserHotkeysTests.agents)?.does, "voice note, again to send it")
        let talk = KeyCombo("command+control+option+shift+f13")!
        XCTAssertEqual(hotkeys.find("caps+space", in: "com.apple.Notes")?.actions, [.press(talk)])
    }

    func testNoneWithoutKarabinerOrWithAnOddFile() {
        XCTAssertEqual(UserHotkeys(karabiner: Data("{".utf8)), .none)
        XCTAssertEqual(UserHotkeys(karabiner: Data(#"{"profiles": []}"#.utf8)), .none)
        XCTAssertEqual(About.text(hotkeys: .none), "")
        XCTAssertTrue(About.text(hotkeys: hotkeys).contains("Caps Lock + /: panic button"))
    }

    func testOneThatSendsAsksFirst() {
        let ask = AskFirst(on: .mac)
        let front = Front(app: "Agents", bundleID: UserHotkeysTests.agents)
        let step = Step(.hotkey, text: "Caps Lock + Space")
        let sends = Target(role: "hotkey", label: "voice note, again to send it")
        XCTAssertEqual(
            ask.reason(for: step, target: sends, front: front), "Press Caps Lock + Space, voice note, again to send it")
        XCTAssertNil(ask.reason(for: step, target: Target(role: "hotkey", label: "Agent Support"), front: front))
        XCTAssertNil(ask.reason(for: step, target: nil, front: front))
    }
}
