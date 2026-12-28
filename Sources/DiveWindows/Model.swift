import CWindows
import DiveCore
import Foundation

@MainActor
final class Model {
    private static let freshFor: TimeInterval = 20 * 60

    private(set) var settings = Settings.read()
    private(set) var claude = ClaudeCode.Status.checking { didSet { showSettings() } }
    private var bar = BarState()
    private var shownBar: BarState?
    private var shownSettings: SettingsState?
    private var isHotkeyTaken = false
    private var stage: BarStage!
    private var computer: Computer!
    private var dive: Dive?
    private var session: ClaudeSession?
    private var sessionModel = ""
    private var lastUse = Date()

    init() {
        stage = BarStage(place: settings.barPlace) { [weak self] place in self?.change { $0.barPlace = place } }
        computer = Computer(stage: stage)
    }

    func begin(saying words: String?) async {
        isHotkeyTaken = !use(settings.combo)
        refresh()
        await check()
        if let words { return say(words) }
        if claude != .ready || isHotkeyTaken { ui_open_settings() }
    }

    func received(_ message: Message) {
        switch message.what {
        case "loaded":
            shownBar = nil
            shownSettings = nil
            refresh()
        case "fit": stage.fit(CGSize(width: message.number("width"), height: message.number("height")))
        case "dragged": stage.dragged(right: message.number("x"), down: message.number("y"))
        case "dropped": stage.dropped()
        case "screens": stage.settle()
        case "keys": ui_take_keys()
        case "say": say(message.text("text"))
        case "answer": Task { await dive?.answer(message.isOn("yes")) }
        case "carryOn": Task { await dive?.resume() }
        case "hold": hold()
        case "stop": stop()
        case "hide": hide()
        case "bar": stage.show()
        case "session": newSession()
        case "settings": ui_open_settings()
        case "check": Task { await check() }
        case "open": if let url = Links.url(message.text("address")) { _ = apps_open(url.absoluteString) }
        case "bigger": change { $0.textSize = TextSize.bigger(than: $0.textSize) }
        case "smaller": change { $0.textSize = TextSize.smaller(than: $0.textSize) }
        case "toggle": toggle(message.text("name"))
        case "set": set(message.text("name"), message.text("value"))
        case "recording": if message.isOn("isOn") { _ = ui_use_hotkey(0, 0) } else { _ = use(settings.combo) }
        case "hotkey": record(message.text("keys"))
        case "quit": Task { await quit() }
        default: break
        }
    }

    func say(_ words: String) {
        guard !words.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        stage.show()
        tell(words)
        Task {
            await stage.giveKeysBack()
            guard await current() != nil else { return tell(problem: "Claude Code was not found on this PC") }
            await dive?.say(words)
        }
    }

    private func check() async {
        claude = .checking
        claude = await ClaudeCode.status(ClaudeCode.find(settings.claude))
        if claude == .ready { await current()?.warmUp() }
    }

    private func hold() {
        if bar.isBusy, bar.question == nil { Task { await dive?.hold() } }
    }

    private func stop() {
        if bar.isBusy { tell("Stopped") }
        Task { await dive?.stop() }
    }

    private func hide() {
        stop()
        stage.hide()
    }

    private func quit() async {
        await session?.end()
        ui_stop()
        exit(0)
    }

    private func newSession() {
        Task {
            await dive?.stop()
            await session?.end()
            session = nil
            dive = nil
            tell("")
            await current()?.warmUp()
        }
    }

    private func current() async -> ClaudeSession? {
        let isStale = Date().timeIntervalSince(lastUse) > Model.freshFor || sessionModel != settings.model
        lastUse = Date()
        if let session, !isStale || bar.isBusy { return session }
        guard let path = ClaudeCode.find(settings.claude), let own = Bundle.main.executablePath else { return nil }
        await session?.end()
        let made = ClaudeSession(
            options: .init(claude: path, model: settings.model, bridge: [own, "bridge"]),
            folder: FileManager.default.temporaryDirectory,
            act: { [weak self] arguments in
                await self?.dive?.act(arguments) ?? ToolResult(text: "Teknikal Dive is closed")
            },
            onEvent: { [weak self] event in
                switch event {
                case .finished(let text): await self?.dive?.finished(text)
                case .failed(let text): await self?.dive?.failed(text)
                }
            })
        session = made
        sessionModel = settings.model
        let (events, sink) = AsyncStream.makeStream(of: DiveEvent.self)
        Task { [weak self] in for await event in events { self?.show(event) } }
        dive = Dive(mac: computer, brain: made, asksFirst: { [weak self] in await self?.settings.asksFirst ?? true }) {
            sink.yield($0)
        }
        return made
    }

    private func show(_ event: DiveEvent) {
        bar.question = nil
        switch event {
        case .ready:
            bar.isBusy = false
            bar.isHolding = false
        case .working:
            bar.isBusy = true
            bar.isHolding = false
        case .holding:
            bar.isHolding = true
            tell("You have the PC. Say what is next, or press play to go on.")
        case .asking(let text, let detail):
            tell("")
            bar.question = Narration.shown(text, detail)
            stage.show()
        case .doing(let text), .said(let text), .reported(let text): tell(text)
        case .thinking: break
        case .failed(let text): tell(problem: text)
        }
        showBar()
    }

    private func toggle(_ name: String) {
        switch name {
        case "asksFirst": change { $0.asksFirst.toggle() }
        case "readsAloud":
            guard settings.readsAloud || !Secrets.read(.elevenlabs).isEmpty else {
                shownSettings = nil
                showSettings()
                return tell(problem: "Add an ElevenLabs key in Settings to hear replies")
            }
            change { $0.readsAloud.toggle() }
        default: break
        }
    }

    private func set(_ name: String, _ value: String) {
        switch name {
        case "key": Secrets.write(value.trimmingCharacters(in: .whitespacesAndNewlines), for: settings.speechProvider)
        case "voiceKey": Secrets.write(value.trimmingCharacters(in: .whitespacesAndNewlines), for: .elevenlabs)
        case "model": change { $0.model = value }
        case "provider": change { $0.provider = value }
        case "language": change { $0.language = value }
        case "words": change { $0.words = value }
        case "readsAloud": change { $0.readsAloud = value == "true" }
        default: break
        }
    }

    private func record(_ keys: String) {
        if let combo = KeyCombo(keys), use(combo) {
            isHotkeyTaken = false
            change { $0.hotkey = combo.text }
        } else {
            isHotkeyTaken = true
            _ = use(settings.combo)
        }
        showSettings()
    }

    private func use(_ combo: KeyCombo) -> Bool {
        guard let code = Hands.code(of: combo.key) else { return false }
        let flags: [KeyCombo.Modifier: UInt32] = [.option: 1, .control: 2, .shift: 4, .command: 8]
        return ui_use_hotkey(combo.modifiers.reduce(0) { $0 | (flags[$1] ?? 0) }, code)
    }

    private func change(_ edit: (inout Settings) -> Void) {
        edit(&settings)
        settings.save()
        refresh()
    }

    private func tell(_ text: String) {
        bar.line = text
        bar.isProblem = false
        showBar()
    }

    private func tell(problem text: String) {
        stage.show()
        bar.line = text
        bar.isProblem = true
        showBar()
    }

    private func refresh() {
        showBar()
        showSettings()
    }

    private func showBar() {
        bar.asksFirst = settings.asksFirst
        bar.readsAloud = settings.readsAloud
        bar.textSize = settings.textSize
        guard bar != shownBar else { return }
        shownBar = bar
        Pages.post(bar, as: "state", to: UI_BAR)
    }

    private func showSettings() {
        var state = SettingsState()
        state.claude = claudeNote
        state.isClaudeReady = claude == .ready
        state.isClaudeMissing = claude == .missing
        state.model = settings.model
        state.provider = settings.provider
        state.keyPage = settings.speechProvider.keyPage.absoluteString
        state.key = Secrets.read(settings.speechProvider)
        state.voiceKey = Secrets.read(.elevenlabs)
        state.language = settings.language
        state.words = settings.words
        state.readsAloud = settings.readsAloud
        state.voices = [[settings.voice, settings.voiceName]]
        state.voice = settings.voice
        state.asksFirst = settings.asksFirst
        state.hotkey = settings.combo.symbols()
        state.isHotkeyTaken = isHotkeyTaken
        guard state != shownSettings else { return }
        shownSettings = state
        Pages.post(state, as: "settings", to: UI_SETTINGS)
    }

    private var claudeNote: String {
        switch claude {
        case .checking: return "Checking..."
        case .missing: return "Not found on this PC"
        case .signedOut: return "Not signed in: run claude in Terminal once"
        case .ready: return "Signed in, uses your own plan"
        }
    }
}
