import AppKit
import Combine
import DiveCore
import SwiftUI

@main
@MainActor
final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let settings = Settings()
    private lazy var model = Model(settings: settings)
    private var hotkey: Hotkey?
    private var takeover: Takeover?
    private var status: NSStatusItem?
    private var setup: NSWindow?
    private var watching: Set<AnyCancellable> = []

    static func main() {
        let application = NSApplication.shared
        let delegate = App()
        application.delegate = delegate
        application.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { application.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = mainMenu()
        model.stage.fill(BarView(model: model, settings: settings))
        let hotkey = Hotkey(onPress: { [model] in model.pressed() }, onRelease: { [model] in model.released() })
        self.hotkey = hotkey
        let isHotkeyFree = hotkey.use(settings.hotkey)
        takeover = Takeover(onStop: { [model] in model.stop() }, onHold: { [model] in model.hold() })
        makeStatusItem()
        Task {
            await model.check()
            let isReady = model.claude == .ready && Permission.allCases.allSatisfy(\.isGiven)
            let hasKey = !settings.key(settings.provider).isEmpty
            let words = App.argument("--say")
            if words == nil, !isReady || !hasKey || !isHotkeyFree { openSetup() }
            if let words { model.say(words) }
        }
    }

    func applicationShouldHandleReopen(_ application: NSApplication, hasVisibleWindows: Bool) -> Bool {
        model.stage.showBar()
        return false
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        add(menu, model.isListening ? "Stop Listening" : "Listen", #selector(listen))
        add(menu, "Show Bar", #selector(showBar))
        add(menu, "New Session", #selector(newSession))
        menu.addItem(.separator())
        add(menu, "Settings...", #selector(openSetup))
        menu.addItem(withTitle: "Version \(App.version)", action: nil, keyEquivalent: "")
        add(menu, "Quit Teknikal Dive", #selector(quit))
    }

    private static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    private static func argument(_ name: String) -> String? {
        let all = CommandLine.arguments
        return all.firstIndex(of: name).flatMap { all.indices.contains($0 + 1) ? all[$0 + 1] : nil }
    }

    private func mainMenu() -> NSMenu {
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        edit.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        let view = NSMenu(title: "View")
        for (title, action, keys) in [
            ("Bigger Text", #selector(biggerText), "+"), ("Bigger Text", #selector(biggerText), "="),
            ("Smaller Text", #selector(smallerText), "-"),
        ] {
            view.addItem(withTitle: title, action: action, keyEquivalent: keys).target = self
        }
        let main = NSMenu()
        main.addItem(withTitle: "", action: nil, keyEquivalent: "")
        for menu in [edit, view] {
            main.addItem(withTitle: menu.title, action: nil, keyEquivalent: "").submenu = menu
        }
        return main
    }

    private func makeStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        status = item
        model.$isListening.sink { isOn in
            let name = isOn ? "waveform.circle.fill" : "waveform.circle"
            item.button?.image = NSImage(systemSymbolName: name, accessibilityDescription: "Teknikal Dive")
        }.store(in: &watching)
    }

    private func add(_ menu: NSMenu, _ title: String, _ action: Selector) {
        menu.addItem(withTitle: title, action: action, keyEquivalent: "").target = self
    }

    @objc private func listen() { model.toggleListening() }
    @objc private func showBar() { model.stage.showBar() }
    @objc private func newSession() { model.newSession() }
    @objc private func biggerText() { settings.textSize = TextSize.bigger(than: settings.textSize) }
    @objc private func smallerText() { settings.textSize = TextSize.smaller(than: settings.textSize) }
    @objc private func quit() { NSApp.terminate(nil) }

    @objc private func openSetup() {
        if setup == nil {
            let view = SetupView(model: model, settings: settings, brain: model.brain) { [weak self] combo in
                guard let self, let hotkey = self.hotkey else { return false }
                if hotkey.use(combo) { return true }
                _ = hotkey.use(self.settings.hotkey)
                return false
            }
            let window = NSWindow(contentViewController: NSHostingController(rootView: view))
            window.title = "Teknikal Dive"
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.isReleasedWhenClosed = false
            window.setContentSize(SetupView.size)
            window.center()
            setup = window
        }
        NSApp.activate(ignoringOtherApps: true)
        setup?.makeKeyAndOrderFront(nil)
    }
}
