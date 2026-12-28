import AppKit
import DiveCore

actor Mac: MacControl {
    private let hands = Hands()
    private let stage: Stage
    private var found: [ScreenReader.Found] = []
    private var shot: Camera.Shot?
    private var awake: Set<pid_t> = []
    private var settle = 0
    private var loan = CursorLoan()

    init(stage: Stage) { self.stage = stage }

    func front() async -> Front {
        guard let app = NSWorkspace.shared.frontmostApplication else { return Front(app: "Nothing", bundleID: "") }
        return Front(
            app: app.localizedName ?? "Unknown", bundleID: app.bundleIdentifier ?? "",
            focused: ScreenReader.focused(AXUIElementCreateApplication(app.processIdentifier)))
    }

    func target(of step: Step) async -> Target? {
        if step.kind == .hotkey {
            return hotkey(step).map { Target(role: "hotkey", label: $0.does) }
        }
        if let element = step.element { return node(element).map(ScreenReader.target) }
        guard let point = place(step), let hit = hit(point) else { return nil }
        return hit
    }

    func pointOut(_ step: Step) async {
        guard let point = place(step) else { return }
        await stage.pointer.glide(to: point)
    }

    func perform(_ step: Step) async throws {
        switch step.kind {
        case .openApp: try await openApp(step.text ?? "")
        case .openURL: try openURL(step.text ?? "")
        case .click, .doubleClick, .rightClick: try await click(step)
        case .type:
            await stage.giveKeysBack()
            await hoverOverFocus()
            await hands.type(step.text ?? "")
            settle = 120
        case .key:
            guard let combo = KeyCombo(step.text ?? "") else { throw DiveError("Unknown key \(step.text ?? "")") }
            await stage.giveKeysBack()
            await hoverOverFocus()
            await hands.press(combo)
            settle = 300
        case .hotkey:
            guard let hotkey = hotkey(step) else { throw DiveError("There is no hotkey \(step.text ?? "")") }
            await stage.giveKeysBack()
            for action in hotkey.actions { try await run(action) }
            settle = 900
        case .scroll:
            let up = step.text?.lowercased().hasPrefix("up") ?? false
            let point = place(step) ?? middle()
            try await lead(to: point)
            await hands.scroll(at: point, lines: up ? 16 : -16)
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
        let front = await front()
        var reader = await read(within: 0.8)
        for seconds in [1.2, 2.0] where reader.isThin {
            try? await Task.sleep(for: .milliseconds(250))
            reader = await read(within: seconds)
        }
        found = reader.found
        shot = wanted || reader.isThin ? await Camera.take(around: middle()) : nil
        return ScreenState(
            front: front, window: windowTitle(),
            elements: found.enumerated().map { index, item in
                Element(
                    id: index + 1, target: item.target, value: item.node.isSecure ? "" : item.node.value,
                    isFocused: item.node.isFocused, isEnabled: item.node.isEnabled)
            },
            isCut: reader.isCut, picture: shot?.picture)
    }

    private func read(within seconds: TimeInterval) async -> ScreenReader {
        var reader = ScreenReader(within: seconds)
        guard let app = NSWorkspace.shared.frontmostApplication else { return reader }
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, 1)
        if awake.insert(app.processIdentifier).inserted { await wake(element, app.bundleIdentifier ?? "") }
        reader.read(app: element, window: window(of: element))
        return reader
    }

    private func wake(_ app: AXUIElement, _ bundleID: String) async {
        let electron = AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        let isBrowser = Platform.mac.browsers.contains(bundleID)
        if isBrowser { AXUIElementSetAttributeValue(app, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue) }
        if isBrowser || electron == .success { try? await Task.sleep(for: .milliseconds(500)) }
    }

    private func window(of app: AXUIElement) -> AXUIElement? {
        AXNode.child(app, kAXFocusedWindowAttribute) ?? AXNode.child(app, kAXMainWindowAttribute)
    }

    private func frontWindow() -> AXNode? {
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        return window(of: AXUIElementCreateApplication(app.processIdentifier)).flatMap(AXNode.init)
    }

    private func windowTitle() -> String { frontWindow()?.title ?? "" }

    private func middle() -> CGPoint {
        if let frame = frontWindow()?.frame, !frame.isEmpty { return CGPoint(x: frame.midX, y: frame.midY) }
        let main = CGDisplayBounds(CGMainDisplayID())
        return CGPoint(x: main.midX, y: main.midY)
    }

    private func node(_ number: Int) -> AXNode? {
        found.indices.contains(number - 1) ? AXNode(found[number - 1].node.element) : nil
    }

    private func place(_ step: Step) -> CGPoint? {
        if let element = step.element {
            return node(element).flatMap { $0.frame.isEmpty ? nil : CGPoint(x: $0.frame.midX, y: $0.frame.midY) }
        }
        guard let x = step.x, let y = step.y, let shot else { return nil }
        let point = shot.point(x: x, y: y)
        return shot.area.contains(point) ? point : nil
    }

    private func elementUnderOurs(_ point: CGPoint) -> AXUIElement? {
        guard let top = AXNode.element(at: point, in: AXUIElementCreateSystemWide()) else { return nil }
        var owner: pid_t = 0
        AXUIElementGetPid(top, &owner)
        guard owner == ProcessInfo.processInfo.processIdentifier else { return top }
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        return AXNode.element(at: point, in: AXUIElementCreateApplication(app.processIdentifier))
    }

    private func hit(_ point: CGPoint) -> Target? {
        var node = elementUnderOurs(point).flatMap(AXNode.init)
        let first = node.map(ScreenReader.target)
        for _ in 0..<4 {
            guard let current = node else { break }
            let target = ScreenReader.target(current)
            if ["button", "link", "menuitem", "checkbox"].contains(target.role) { return target }
            node = AXNode.child(current.element, kAXParentAttribute).flatMap(AXNode.init)
        }
        return first
    }

    private func click(_ step: Step) async throws {
        if let element = step.element, let node = node(element) {
            let window = frontWindow()?.frame ?? .infinite
            if !window.contains(CGPoint(x: node.frame.midX, y: node.frame.midY)) {
                AXUIElementPerformAction(node.element, "AXScrollToVisible" as CFString)
                try await Task.sleep(for: .milliseconds(150))
            }
            if node.frame.isEmpty, step.kind == .click {
                guard AXUIElementPerformAction(node.element, kAXPressAction as CFString) == .success else {
                    throw DiveError("It has no place on the screen")
                }
                settle = 300
                return
            }
        }
        guard let point = place(step) else {
            throw DiveError(step.element == nil ? "Ask for a picture before using x and y" : "It has no place on the screen")
        }
        let frame = step.element.flatMap(node)?.frame ?? CGRect(x: point.x - 14, y: point.y - 14, width: 28, height: 28)
        try await lead(to: point, marking: frame)
        await stage.stepAside(true)
        await stage.pointer.press()
        await hands.click(point, button: step.kind == .rightClick ? .right : .left, times: step.kind == .doubleClick ? 2 : 1)
        await stage.stepAside(false)
        await stage.pointer.unmark()
        settle = 300
    }

    private func hotkey(_ step: Step) -> UserHotkey? {
        let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? ""
        return HotkeyFile.read().find(step.text ?? "", in: front)
    }

    private func run(_ action: UserHotkey.Action) async throws {
        switch action {
        case .press(let combo): await hands.press(combo)
        case .shell(let command):
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/sh")
            process.arguments = ["-c", command]
            process.currentDirectoryURL = URL(fileURLWithPath: NSHomeDirectory())
            try process.run()
        }
    }

    private func lead(to point: CGPoint, marking frame: CGRect? = nil) async throws {
        await stage.pointer.glide(to: point, marking: frame)
        guard await stage.pointer.isWorking else { throw DiveError("It was stopped") }
        loan.take(now: Hands.cursor, to: point)
    }

    private func hoverOverFocus() async {
        guard let app = NSWorkspace.shared.frontmostApplication else { return }
        let focused = AXNode.child(AXUIElementCreateApplication(app.processIdentifier), kAXFocusedUIElementAttribute)
        if let frame = focused.flatMap(AXNode.init)?.frame { await stage.pointer.hover(over: frame) }
    }

    private func openApp(_ name: String) async throws {
        guard let url = await Apps.find(name) else { throw DiveError("There is no app called \(name)") }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        let app = try await NSWorkspace.shared.openApplication(at: url, configuration: configuration)
        for _ in 0..<40 {
            if NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier { break }
            try await Task.sleep(for: .milliseconds(75))
        }
        settle = 350
    }

    private func openURL(_ text: String) throws {
        guard let url = Links.url(text) else { throw DiveError("That address cannot be opened: \(text)") }
        guard NSWorkspace.shared.open(url) else { throw DiveError("Nothing opens \(text)") }
        settle = 1200
    }
}
