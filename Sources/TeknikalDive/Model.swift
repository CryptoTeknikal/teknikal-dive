import AVFoundation
import AppKit
import Combine
import DiveCore
import os

@MainActor
final class Model: ObservableObject {
    private static let tap: TimeInterval = 0.35
    private static let freshFor: TimeInterval = 20 * 60
    private static let conversation: TimeInterval = 20
    private static let watchesFile = URL.applicationSupportDirectory.appending(path: "Teknikal Dive/watches.json")

    @Published private(set) var line = ""
    @Published private(set) var isProblem = false
    @Published private(set) var question: String?
    @Published private(set) var isBusy = false
    @Published private(set) var isHolding = false
    @Published private(set) var isListening = false
    @Published private(set) var isHearing = false
    @Published private(set) var isSpeaking = false
    @Published private(set) var level = 0.0
    @Published private(set) var watches: [Watch] = []
    @Published private(set) var claude = ClaudeCode.Status.checking

    let settings: Settings
    let brain: BrainLink
    let stage = Stage()
    private let microphone = Microphone()
    private let speaker = Speaker()
    private var assistant: AssistantLink!
    private var watcher: Watcher!
    private let awake = StayAwake("Watching a topic")
    private lazy var mac = Mac(stage: stage)
    private var listener: Listener!
    private var dive: Dive?
    private var session: ClaudeSession?
    private var sessionModel = ""
    private var sessionKnows = false
    private var lastUse = Date()
    private var pressedAt: Date?
    private var lastTalk = Date()
    private let speech: OSAllocatedUnfairLock<SpeechOptions>
    private var watching: AnyCancellable?

    init(settings: Settings) {
        self.settings = settings
        brain = BrainLink(settings: settings)
        let speech = OSAllocatedUnfairLock(initialState: settings.speech)
        self.speech = speech
        listener = Listener(
            makeEar: { Speech.ear(speech.withLock { $0 }) },
            onEvent: { [weak self] in await self?.heard($0) })
        assistant = AssistantLink(brain: brain, settings: settings, model: self)
        watcher = Watcher(
            source: brain, file: Model.watchesFile,
            start: { [weak self] watch, look in await self?.follow(watch, look) ?? false },
            onChange: { watches in
                DispatchQueue.main.async { [weak self] in MainActor.assumeIsolated { self?.show(watches) } }
            },
            onLost: { why in Task { @MainActor [weak self] in self?.tell(problem: why) } })
        speaker.onChange = { [weak self] in self?.isSpeaking = $0 }
        speaker.onLeak = { [weak self] in self?.hangUpCanceller() }
        watching = settings.objectWillChange.receive(on: DispatchQueue.main).sink { [speaker] _ in
            let options = settings.speech
            speech.withLock { $0 = options }
            if !settings.readsAloud { speaker.stop() }
        }
        Task { [listener, microphone, speaker] in
            var count = 0
            for await frame in microphone.frames {
                for heard in speaker.isSounding ? speaker.interrupted(by: frame) : [frame] { await listener?.hear(heard) }
                count += 1
                if count % 4 == 0 { show(level: UtteranceDetector.level(frame)) }
                if count % 50 == 0 { restWhenQuiet() }
            }
        }
    }

    func check() async {
        claude = await ClaudeCode.status(await ClaudeCode.find(settings.claudePath))
        await brain.refresh()
        await watcher.resume()
        if claude == .ready { await current()?.warmUp() }
    }

    func say(_ words: String) {
        guard !words.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        speaker.stop()
        stage.showBar()
        tell(words)
        Task {
            await stage.giveKeysBack()
            guard Permission.control.isGiven else { return tell(problem: "Allow Teknikal Dive to control your Mac first") }
            guard await current() != nil else { return tell(problem: "Claude Code was not found on this Mac") }
            await dive?.say(words)
        }
    }

    var isInUse: Bool { isBusy || isHearing || pressedAt != nil || Hands.quietFor < 3 }

    func take(_ ask: Ask) async -> String? {
        if let problem = await problem() { return problem }
        stage.showBar()
        tell("\(ask.from): \(ask.said)")
        await stage.giveKeysBack()
        return await dive?.take(ask) == true ? nil : "Teknikal Dive is busy with something else."
    }

    func forget(_ watch: Watch) { Task { await watcher.forget(watch.id) } }

    private func follow(_ watch: Watch, _ look: TopicLook) async -> Bool {
        var isTold = false
        while !Task.isCancelled {
            if isInUse || Presence.isLocked || Presence.isDark {
                if !isTold, !isBusy {
                    stage.showBar()
                    tell("\"\(watch.topic.title)\" is done. I go on once you leave the Mac alone for 3 seconds.")
                    isTold = true
                }
                try? await Task.sleep(for: .seconds(1))
            } else if let problem = await problem() {
                tell(problem: problem)
                try? await Task.sleep(for: .seconds(30))
            } else {
                stage.showBar()
                tell("\"\(watch.topic.title)\" is done: \(watch.then)")
                await stage.giveKeysBack()
                if !Task.isCancelled, await dive?.follow(watch, look) == true { return true }
                try? await Task.sleep(for: .seconds(1))
            }
        }
        return false
    }

    private func problem() async -> String? {
        guard Permission.control.isGiven else { return "Teknikal Dive is not allowed to control this Mac yet." }
        return await current() == nil ? "Claude Code was not found on this Mac." : nil
    }

    private func answerWatch(_ call: WatchCall) async -> String {
        let turn = await dive?.current
        guard turn?.ask == nil else { return "Only the user can have you watch a topic, not their assistant." }
        return await watcher.handle(call, said: turn?.said ?? "")
    }

    private func show(_ watches: [Watch]) {
        self.watches = watches
        awake.set(!watches.isEmpty)
    }

    func answer(_ yes: Bool) { Task { await dive?.answer(yes) } }
    func stop() {
        speaker.stop()
        if isBusy { tell("Stopped") }
        Task { await dive?.stop() }
    }
    func carryOn() { Task { await dive?.resume() } }
    func hold() { if isBusy, question == nil { Task { await dive?.hold() } } }

    func hide() {
        if isListening { toggleListening() }
        stop()
        stage.hideBar()
    }

    func pressed() {
        guard pressedAt == nil else { return }
        pressedAt = Date()
        speaker.stop()
        stage.showBar()
        Task {
            guard await openMicrophone() else { return }
            await listener.press()
            if pressedAt == nil { await listener.release(send: false) }
        }
    }

    func released() {
        guard let since = pressedAt else { return }
        pressedAt = nil
        let isTap = Date().timeIntervalSince(since) < Model.tap
        Task {
            if !isTap { try? await Task.sleep(for: .milliseconds(150)) }
            await listener.release(send: !isTap)
            if isTap { toggleListening() } else { closeMicrophoneIfIdle() }
        }
    }

    func toggleListening() {
        speaker.stop()
        isListening.toggle()
        let wanted = isListening
        if wanted { stage.showBar() }
        Task {
            if wanted, !(await openMicrophone()) {
                isListening = false
                return
            }
            await listener.open(wanted)
            if !wanted {
                isHearing = false
                closeMicrophoneIfIdle()
            }
        }
    }

    func newSession() {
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
        let knows = brain.status == .known
        let isStale =
            Date().timeIntervalSince(lastUse) > Model.freshFor || sessionModel != settings.model || sessionKnows != knows
        lastUse = Date()
        if let session, !isStale || isBusy { return session }
        guard let path = await ClaudeCode.find(settings.claudePath) else { return nil }
        brain.refreshIfOld()
        await session?.end()
        let folder = FileManager.default.temporaryDirectory
        let tools = BrainTools(
            recall: { [weak self] about in await self?.lookUp(about) ?? "" },
            watch: { [weak self] call in await self?.answerWatch(call) ?? "" })
        let made = ClaudeSession(
            options: .init(claude: path, model: settings.model, about: About.text(hotkeys: HotkeyFile.read(), brain: brain.text)),
            folder: folder,
            act: { [weak self] arguments in
                await self?.dive?.act(arguments) ?? ToolResult(text: "Teknikal Dive is closed")
            },
            brain: knows ? tools : nil,
            onEvent: { [weak self] event in
                switch event {
                case .finished(let text): await self?.dive?.finished(text)
                case .failed(let text): await self?.dive?.failed(text)
                }
            })
        session = made
        sessionModel = settings.model
        sessionKnows = knows
        dive = Dive(
            mac: mac, brain: made, asksFirst: { [settings] in await settings.asksFirst },
            onTurn: { turn in Task { @MainActor [weak self] in self?.ended(turn) } }
        ) { event in
            DispatchQueue.main.async { [weak self] in MainActor.assumeIsolated { self?.show(event) } }
        }
        return made
    }

    private func ended(_ turn: Turn) {
        if turn.ask == nil { brain.learn(turn) } else { assistant.ended(turn) }
    }

    private func lookUp(_ about: String) async -> String {
        if isBusy { tell("Looking up \(about)") }
        return await brain.recall(about)
    }

    private func show(_ event: DiveEvent) {
        assistant.saw(event)
        stage.pointer.follow(event, textSize: settings.textSize)
        if question != nil { speaker.stop() }
        question = nil
        switch event {
        case .ready:
            isBusy = false
            isHolding = false
        case .working:
            isBusy = true
            isHolding = false
            if settings.readsAloud, isListening { Task { await microphone.cancelEcho() } }
        case .holding:
            isHolding = true
            tell("You have the Mac. Say what is next, or press play to go on.")
        case .asking(let text, let detail):
            question = Narration.shown(text, detail)
            tell("")
            stage.showBar()
            if settings.readsAloud { readAloud(Narration.question(text), canCutIn: false) }
        case .doing(let text): tell(text)
        case .thinking: break
        case .said(let text):
            tell(text)
            if settings.readsAloud { readAloud(text) }
        case .reported(let text): tell(text)
        case .failed(let text): tell(problem: text)
        }
    }

    func toggleReadingAloud() {
        guard settings.readsAloud || !settings.key(.elevenlabs).isEmpty else {
            return tell(problem: "Add an ElevenLabs key in Settings to hear replies")
        }
        settings.readsAloud.toggle()
    }

    func readAloud(_ text: String, canCutIn: Bool = true) {
        Task {
            do {
                let key = settings.key(.elevenlabs)
                guard !key.isEmpty else { throw DiveError("add an ElevenLabs key in Settings") }
                let (voice, language) = (settings.voice, settings.spoken.count == 1 ? settings.spoken[0] : "")
                let echoFree = isListening ? Task { await microphone.cancelEcho() } : nil
                try await speaker.say(
                    { try await voice.sound(of: text, key: key, language: language) }, through: echoFree, canCutIn: canCutIn,
                    unless: { isHearing || pressedAt != nil })
            } catch {
                let problem = "Not read aloud: \(error.localizedDescription)"
                tell(problem: line == text ? "\(text)\n\(problem)" : problem)
            }
        }
    }

    private func restWhenQuiet() {
        if isBusy || isHearing || isSpeaking { lastTalk = Date() }
        guard microphone.isCancellingEcho, Date().timeIntervalSince(lastTalk) > Model.conversation else { return }
        hangUpCanceller()
    }

    private func hangUpCanceller() {
        Task {
            do { try await microphone.rest() } catch { tell(problem: error.localizedDescription) }
        }
    }

    private func heard(_ event: ListenerEvent) {
        switch event {
        case .hearing: isHearing = true
        case .ended:
            isHearing = false
            Task { await dive?.lookEarly() }
        case .nothing: isHearing = false
        case .words(let words): say(words)
        case .problem(let text): tell(problem: text)
        }
    }

    private func openMicrophone() async -> Bool {
        guard !settings.key(settings.provider).isEmpty else {
            tell(problem: "Add a \(settings.provider.name) key in Settings first")
            return false
        }
        guard await AVCaptureDevice.requestAccess(for: .audio) else {
            tell(problem: "Allow the microphone for Teknikal Dive in System Settings")
            return false
        }
        do { try await microphone.start() } catch {
            tell(problem: error.localizedDescription)
            return false
        }
        return true
    }

    private func closeMicrophoneIfIdle() {
        if !isListening, pressedAt == nil { microphone.stop() }
    }

    private func show(level decibels: Double) { level = min(max((decibels + 50) / 35, 0), 1) }

    private func tell(_ text: String) {
        line = text
        isProblem = false
    }

    private func tell(problem text: String) {
        stage.showBar()
        line = text
        isProblem = true
    }
}
