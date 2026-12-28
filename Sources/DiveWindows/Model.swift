import CWindows
import DiveCore
import Foundation

@MainActor
final class Model {
    private static let freshFor: TimeInterval = 20 * 60
    private static let tap: TimeInterval = 0.35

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
    private var pressedAt: Date?
    private var frameCount = 0
    private var voices: [Voice] = []
    private var voiceProblem = ""
    private var voicesFor = ""
    private let microphone = Microphone()
    private let speaker = Speaker()
    private let speech: Shared<SpeechOptions>
    private var listener: Listener!

    init() {
        speech = Shared(settings.speech)
        stage = BarStage(place: settings.barPlace) { [weak self] place in self?.change { $0.barPlace = place } }
        computer = Computer(stage: stage)
        listener = Listener(
            makeEar: { [speech] in Speech.ear(speech.value) }, onEvent: { [weak self] in await self?.heard($0) })
        speaker.onChange = { [weak self] in
            self?.bar.isSpeaking = $0
            self?.showBar()
        }
        Task { [weak self, microphone] in
            for await frame in microphone.frames { await self?.took(frame) }
        }
    }

    func begin(saying words: String?) async {
        isHotkeyTaken = !use(settings.combo)
        refresh()
        findVoices()
        await check()
        if let words { return say(words) }
        if claude != .ready || isHotkeyTaken || key(settings.speechProvider).isEmpty { ui_open_settings() }
    }

    func received(_ message: Message) {
        switch message.what {
        case "loaded":
            shownBar = nil
            shownSettings = nil
            refresh()
            if bar.isListening, message.text("page") == "bar" { restartMicrophone() }
        case "fit": stage.fit(CGSize(width: message.number("width"), height: message.number("height")))
        case "dragged": stage.dragged(right: message.number("x"), down: message.number("y"))
        case "dropped": stage.dropped()
        case "screens": stage.settle()
        case "frame": microphone.heard(message.text("samples"))
        case "microphone": microphone.started(message.text("problem"))
        case "microphoneLost": if bar.isListening { restartMicrophone() }
        case "played": speaker.played(Int(message.number("id")))
        case "pressed": pressed()
        case "released": released()
        case "listen": toggleListening()
        case "try": readAloud("Oke, sudah beres. All done.")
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
        speaker.stop()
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
        speaker.stop()
        if bar.isBusy { tell("Stopped") }
        Task { await dive?.stop() }
    }

    private func hide() {
        if bar.isListening { toggleListening() }
        stop()
        stage.hide()
    }

    private func quit() async {
        await session?.end()
        ui_stop()
        exit(0)
    }

    private func newSession() {
        speaker.stop()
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
        stage.pointer.follow(event, textSize: settings.textSize)
        if bar.question != nil { speaker.stop() }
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
            if settings.readsAloud { readAloud(Narration.question(text), canCutIn: false) }
        case .doing(let text), .reported(let text): tell(text)
        case .said(let text):
            tell(text)
            if settings.readsAloud { readAloud(text) }
        case .thinking: break
        case .failed(let text): tell(problem: text)
        }
        showBar()
    }

    private func took(_ frame: [Int16]) async {
        for heard in speaker.isSounding ? speaker.interrupted(by: frame) : [frame] { await listener.hear(heard) }
        frameCount += 1
        guard frameCount % 4 == 0, bar.isHearing else { return }
        Pages.post(min(max((UtteranceDetector.level(frame) + 50) / 35, 0), 1), as: "level", to: UI_BAR)
    }

    private func heard(_ event: ListenerEvent) {
        switch event {
        case .hearing: bar.isHearing = true
        case .ended:
            bar.isHearing = false
            Task { await dive?.lookEarly() }
        case .nothing: bar.isHearing = false
        case .words(let words): say(words)
        case .problem(let text): tell(problem: text)
        }
        showBar()
    }

    private func pressed() {
        guard pressedAt == nil else { return }
        pressedAt = Date()
        speaker.stop()
        stage.show()
        Task {
            guard await openMicrophone() else { return }
            await listener.press()
            if pressedAt == nil { await listener.release(send: false) }
        }
    }

    private func released() {
        guard let since = pressedAt else { return }
        pressedAt = nil
        let isTap = Date().timeIntervalSince(since) < Model.tap
        Task {
            if !isTap { try? await Task.sleep(for: .milliseconds(150)) }
            await listener.release(send: !isTap)
            if isTap { toggleListening() } else { closeMicrophoneIfIdle() }
        }
    }

    private func toggleListening() {
        speaker.stop()
        bar.isListening.toggle()
        let wanted = bar.isListening
        if wanted { stage.show() }
        showListening()
        Task {
            if wanted, !(await openMicrophone()) {
                bar.isListening = false
                return showListening()
            }
            await listener.open(wanted)
            if !wanted {
                bar.isHearing = false
                showBar()
                closeMicrophoneIfIdle()
            }
        }
    }

    private func showListening() {
        ui_set_tray(bar.isListening)
        showBar()
    }

    private func openMicrophone() async -> Bool {
        guard !key(settings.speechProvider).isEmpty else {
            tell(problem: "Add a \(settings.speechProvider.name) key in Settings first")
            return false
        }
        do { try await microphone.start() } catch {
            tell(problem: error.localizedDescription)
            return false
        }
        return true
    }

    private func restartMicrophone() {
        Task { if !(await openMicrophone()) { toggleListening() } }
    }

    private func closeMicrophoneIfIdle() {
        if !bar.isListening, pressedAt == nil { microphone.stop() }
    }

    private func readAloud(_ text: String, canCutIn: Bool = true) {
        Task {
            do {
                let key = key(.elevenlabs)
                guard !key.isEmpty else { throw DiveError("add an ElevenLabs key in Settings") }
                let voice = Voice(id: settings.voice, name: settings.voiceName)
                let language = settings.spoken.count == 1 ? settings.spoken[0] : ""
                try await speaker.say(
                    { try await voice.sound(of: text, key: key, language: language) }, canCutIn: canCutIn,
                    unless: { bar.isHearing || pressedAt != nil })
            } catch {
                let problem = "Not read aloud: \(error.localizedDescription)"
                tell(problem: bar.line == text ? "\(text)\n\(problem)" : problem)
            }
        }
    }

    private func key(_ provider: SpeechProvider) -> String { Secrets.read(provider) }

    private func keep(_ key: String, for provider: SpeechProvider) {
        Secrets.write(key.trimmingCharacters(in: .whitespacesAndNewlines), for: provider)
        refresh()
        findVoices()
    }

    private func findVoices() {
        let key = settings.readsAloud ? key(.elevenlabs) : ""
        guard key != voicesFor else { return }
        voicesFor = key
        voiceProblem = ""
        guard !key.isEmpty else { return showSettings() }
        Task {
            try? await Task.sleep(for: .milliseconds(400))
            guard voicesFor == key else { return }
            do { voices = try await Voice.all(key: key) } catch {
                if voicesFor == key { voiceProblem = "No list of voices: \(error.localizedDescription)" }
            }
            showSettings()
        }
    }

    private func toggle(_ name: String) {
        switch name {
        case "asksFirst": change { $0.asksFirst.toggle() }
        case "readsAloud":
            guard settings.readsAloud || !key(.elevenlabs).isEmpty else {
                shownSettings = nil
                showSettings()
                return tell(problem: "Add an ElevenLabs key in Settings to hear replies")
            }
            change { $0.readsAloud.toggle() }
            if !settings.readsAloud { speaker.stop() }
        default: break
        }
    }

    private func set(_ name: String, _ value: String) {
        switch name {
        case "key": keep(value, for: settings.speechProvider)
        case "voiceKey": keep(value, for: .elevenlabs)
        case "voice":
            guard let chosen = voices.first(where: { $0.id == value }) else { return }
            change { ($0.voice, $0.voiceName) = (chosen.id, chosen.name) }
        case "model": change { $0.model = value }
        case "provider": change { $0.provider = value }
        case "language": change { $0.language = value }
        case "words": change { $0.words = value }
        case "readsAloud":
            change { $0.readsAloud = value == "true" }
            if !settings.readsAloud { speaker.stop() }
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
        findVoices()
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
        speech.value = settings.speech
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
        let known = voices.contains { $0.id == settings.voice }
        state.voices = (known ? [] : [[settings.voice, settings.voiceName]]) + voices.map { [$0.id, $0.name] }
        state.voiceProblem = voiceProblem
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
