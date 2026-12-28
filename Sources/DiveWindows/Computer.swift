import CWindows
import DiveCore
import Foundation

protocol Stage: Sendable {
    func glide(to point: CGPoint, marking frame: CGRect?) async -> Bool
    func hover(over frame: CGRect) async
    func press() async
    func unmark() async
    func stepAside(_ aside: Bool) async
    func leavePicture(_ left: Bool) async
    func giveKeysBack() async
}

actor Computer: MacControl {
    private let hands = Hands()
    private let stage: Stage
    private var found: [Seen] = []
    private var shot: Camera.Shot?
    private var settle = 0
    private var loan = CursorLoan()

    init(stage: Stage) {
        self.stage = stage
        ScreenReader.begin()
    }

    func front() async -> Front { ScreenReader.front()?.front ?? Front(app: "Nothing", bundleID: "") }

    func target(of step: Step) async -> Target? {
        if let element = step.element { return item(element)?.target }
        guard let point = place(step) else { return nil }
        await stage.stepAside(true)
        let hit = ScreenReader.hit(point)
        await stage.stepAside(false)
        return hit?.target
    }

    func pointOut(_ step: Step) async {
        guard let point = place(step) else { return }
        _ = await stage.glide(to: point, marking: nil)
    }

    func perform(_ step: Step) async throws {
        switch step.kind {
        case .openApp:
            try await leaveStart()
            try await Apps.open(step.text ?? "")
            settle = 500
        case .openURL:
            guard let url = Links.url(step.text ?? "") else { throw DiveError("That address cannot be opened") }
            try await leaveStart()
            guard apps_open(url.absoluteString) else { throw DiveError("Nothing opens \(url)") }
            settle = 1200
        case .click, .doubleClick, .rightClick:
            try reach()
            try await click(step)
        case .type:
            try await takeKeys()
            try await hands.type(step.text ?? "")
            settle = 120
        case .key:
            guard let combo = KeyCombo(step.text ?? "") else { throw DiveError("Unknown key \(step.text ?? "")") }
            try await takeKeys()
            try await hands.press(combo)
            settle = 300
        case .hotkey: throw DiveError("There are no hotkeys here")
        case .scroll:
            try reach()
            let point = place(step) ?? middle()
            try await lead(to: point)
            try await hands.scroll(at: point, notches: step.text?.lowercased().hasPrefix("up") == true ? 5 : -5)
            settle = 200
        case .wait:
            let seconds = min(max(Double(step.text ?? "") ?? 1, 0.1), 5)
            try await Task.sleep(for: .milliseconds(Int(seconds * 1000)))
        }
    }

    func look(picture wanted: Bool) async -> ScreenState {
        try? await Task.sleep(for: .milliseconds(settle))
        settle = 0
        if let home = loan.giveBack(now: Hands.cursor) { Hands.putCursor(at: home) }
        var reading = ScreenReader.read(within: 800)
        for limit: Int32 in [1200, 2000] where reading.found.count < 12 || reading.isCut && reading.found.count < 40 {
            try? await Task.sleep(for: .milliseconds(250))
            reading = ScreenReader.read(within: limit)
        }
        found = reading.found
        let window = ScreenReader.front()
        shot = wanted || found.count < 12 ? await picture() : nil
        return ScreenState(
            front: window?.front ?? Front(app: "Nothing", bundleID: ""), window: window?.title ?? "",
            elements: found.enumerated().map { index, seen in
                Element(
                    id: index + 1, target: seen.target, value: seen.value, isFocused: seen.isFocused,
                    isEnabled: seen.isEnabled)
            },
            isCut: reading.isCut, picture: shot?.picture)
    }

    private func picture() async -> Camera.Shot? {
        await stage.leavePicture(true)
        let shot = Camera.take(around: middle())
        await stage.leavePicture(false)
        return shot
    }

    private func reach() throws {
        guard let window = ScreenReader.front(), window.isOutOfReach else { return }
        throw DiveError("\(window.front.app) runs as administrator: Windows lets no other app click or type there")
    }

    private func takeKeys() async throws {
        await stage.giveKeysBack()
        try reach()
        if let focused = found.first(where: \.isFocused) { await stage.hover(over: focused.frame) }
    }

    private func leaveStart() async throws {
        let start = ["searchhost.exe", "searchapp.exe", "startmenuexperiencehost.exe"]
        guard let front = ScreenReader.front()?.front, start.contains(front.bundleID), let escape = KeyCombo("escape")
        else { return }
        try await hands.press(escape)
        try await Task.sleep(for: .milliseconds(300))
    }

    private func middle() -> CGPoint { ScreenReader.front()?.frame.middle ?? .zero }

    private func item(_ number: Int) -> Seen? {
        found.indices.contains(number - 1) ? ScreenReader.item(number) : nil
    }

    private func place(_ step: Step) -> CGPoint? {
        if let element = step.element { return item(element).flatMap { $0.frame.isEmpty ? nil : $0.frame.middle } }
        guard let x = step.x, let y = step.y, let shot else { return nil }
        let point = shot.point(x: x, y: y)
        return shot.area.contains(point) ? point : nil
    }

    private func click(_ step: Step) async throws {
        if let element = step.element, let seen = item(element) {
            if !(ScreenReader.front()?.frame.contains(seen.frame.middle) ?? true) {
                screen_reveal(Int32(element - 1))
                try await Task.sleep(for: .milliseconds(150))
            }
            if seen.frame.isEmpty, step.kind == .click {
                guard screen_press(Int32(element - 1)) else { throw DiveError("It has no place on the screen") }
                settle = 300
                return
            }
        }
        guard let point = place(step) else {
            throw DiveError(step.element == nil ? "Ask for a picture before using x and y" : "It has no place on the screen")
        }
        let frame = step.element.flatMap(item)?.frame ?? CGRect(x: point.x - 14, y: point.y - 14, width: 28, height: 28)
        try await lead(to: point, marking: frame)
        await stage.stepAside(true)
        await stage.press()
        do {
            try await hands.click(
                point, button: step.kind == .rightClick ? HAND_RIGHT : HAND_LEFT, times: step.kind == .doubleClick ? 2 : 1)
        } catch {
            await stage.stepAside(false)
            throw error
        }
        await stage.stepAside(false)
        await stage.unmark()
        settle = 300
    }

    private func lead(to point: CGPoint, marking frame: CGRect? = nil) async throws {
        guard await stage.glide(to: point, marking: frame) else { throw DiveError("It was stopped") }
        loan.take(now: Hands.cursor, to: point)
    }
}
