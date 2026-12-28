import Foundation

public protocol MacControl: Sendable {
    func front() async -> Front
    func target(of step: Step) async -> Target?
    func pointOut(_ step: Step) async
    func perform(_ step: Step) async throws
    func look(picture: Bool) async -> ScreenState
}

public protocol Brain: Sendable {
    func send(_ text: String) async
    func interrupt() async
}

public struct ToolResult: Sendable {
    public var text: String
    public var picture: Picture?

    public init(text: String, picture: Picture? = nil) {
        self.text = text
        self.picture = picture
    }
}

public enum DiveEvent: Equatable, Sendable {
    case ready
    case working
    case holding
    case asking(String, detail: String? = nil)
    case doing(String)
    case thinking
    case said(String)
    case reported(String)
    case failed(String)
}

public actor Dive {
    private enum Phase: Equatable { case ready, working, holding, asking }

    private let mac: MacControl
    private let brain: Brain
    private let askFirst = AskFirst()
    private let onEvent: @Sendable (DiveEvent) -> Void
    private let onTurn: @Sendable (Turn) -> Void
    private let answerTime: Duration
    private let askerTime: Duration
    private let asksFirst: @Sendable () async -> Bool

    private var phase = Phase.ready
    private var turn = 0
    private var unheard: [String] = []
    private var holders: [CheckedContinuation<Void, Never>] = []
    private var answering: CheckedContinuation<Bool, Never>?
    private var early: Task<ScreenState, Never>?
    private var lastAct: Task<ToolResult, Never>?
    private var record: Turn?
    private var isAlone = false

    public init(
        mac: MacControl, brain: Brain, answerTime: Duration = .seconds(120), askerTime: Duration = .seconds(600),
        asksFirst: @escaping @Sendable () async -> Bool = { true },
        onTurn: @escaping @Sendable (Turn) -> Void = { _ in },
        onEvent: @escaping @Sendable (DiveEvent) -> Void
    ) {
        self.mac = mac
        self.brain = brain
        self.answerTime = answerTime
        self.askerTime = askerTime
        self.asksFirst = asksFirst
        self.onTurn = onTurn
        self.onEvent = onEvent
    }

    public func lookEarly() {
        guard phase == .ready else { return }
        early = Task { [mac] in await mac.look(picture: false) }
    }

    public func say(_ words: String) async {
        let words = words.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty else { return }
        switch phase {
        case .ready:
            await begin(words)
        case .asking:
            if let yes = Answer.read(words) { return answer(yes) }
            unheard.append(words)
            answer(false)
        case .working, .holding:
            unheard.append(words)
            resume()
        }
    }

    public func take(_ ask: Ask) async -> Bool {
        guard phase == .ready else { return false }
        await begin(ask.words, as: Turn(said: ask.said, ask: ask.id), alone: true)
        return true
    }

    public func follow(_ watch: Watch, _ look: TopicLook) async -> Bool {
        guard phase == .ready else { return false }
        await begin(watch.words(look), as: watch.turn, alone: true)
        return true
    }

    public var current: Turn? { record }

    public func answer(_ yes: Bool) {
        guard phase == .asking, let waiting = answering else { return }
        answering = nil
        enter(.working)
        waiting.resume(returning: yes)
    }

    public func hold() {
        guard phase == .working else { return }
        enter(.holding)
    }

    public func resume() {
        guard phase == .holding else { return }
        enter(.working)
        releaseHolders()
    }

    public func stop() async {
        guard phase != .ready else { return }
        turn += 1
        unheard = []
        close(.stopped)
        enter(.ready)
        answering?.resume(returning: false)
        answering = nil
        releaseHolders()
        await brain.interrupt()
    }

    public func finished(_ text: String) async {
        guard phase != .ready else { return }
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let isReport = record?.ask != nil
        if text == "-", !isReport { record = nil } else { close(.done, text) }
        if !text.isEmpty, text != "-" { onEvent(isReport ? .reported(text) : .said(text)) }
        guard unheard.isEmpty else {
            let words = unheard.joined(separator: "\n")
            unheard = []
            return await begin(words)
        }
        enter(.ready)
    }

    public func failed(_ text: String) {
        turn += 1
        unheard = []
        close(.failed, text)
        enter(.ready)
        answering?.resume(returning: false)
        answering = nil
        releaseHolders()
        onEvent(.failed(text))
    }

    public func act(_ arguments: [String: Any]) async -> ToolResult {
        let earlier = lastAct
        let task = Task {
            _ = await earlier?.value
            return await carryOut(arguments)
        }
        lastAct = task
        return await task.value
    }

    private func carryOut(_ arguments: [String: Any]) async -> ToolResult {
        let mine = turn
        guard phase != .ready else { return ToolResult(text: Dive.stopped) }
        let given = arguments["steps"] as? [[String: Any]] ?? []
        let steps = given.compactMap(Step.init(json:))
        var notes: [String] = steps.count == given.count ? [] : ["Some steps were not understood and were skipped."]
        for (index, step) in steps.enumerated() {
            let note = await run(step, mine)
            if turn != mine { return ToolResult(text: Dive.stopped) }
            guard let note else { continue }
            notes.append(note)
            let left = steps.count - index - 1
            if left > 0 { notes.append("The \(left) steps after it were not run.") }
            break
        }
        let screen = await mac.look(picture: arguments["picture"] as? Bool ?? false)
        if turn != mine { return ToolResult(text: Dive.stopped) }
        if !unheard.isEmpty {
            notes.append("The user just said: \"\(unheard.joined(separator: " "))\". Follow that from here.")
            record?.said += "\n" + unheard.joined(separator: "\n")
            unheard = []
        }
        if phase == .working { onEvent(.thinking) }
        return ToolResult(text: (notes + [screen.text]).joined(separator: "\n"), picture: screen.picture)
    }

    private func run(_ step: Step, _ mine: Int) async -> String? {
        if phase == .holding { await withCheckedContinuation { holders.append($0) } }
        if turn != mine { return Dive.stopped }
        if !unheard.isEmpty { return "Paused before \(Narration.of(step, nil)): the user spoke." }
        let hasTarget = step.isPointed || step.kind == .scroll || step.kind == .hotkey
        let target = hasTarget ? await mac.target(of: step) : nil
        if step.element != nil, target == nil { return "Element \(step.element ?? 0) is not there any more." }
        let front = await mac.front()
        if step.writes(), front.focused?.isSecure == true {
            return "That is a password field: the user has to type it."
        }
        let reason = await mustAsk() ? askFirst.reason(for: step, target: target, front: front) : nil
        if turn != mine { return Dive.stopped }
        if let reason {
            let detail = step.ask == nil ? nil : Narration.of(step, target)
            if step.isPointed { await mac.pointOut(step) }
            if turn != mine { return Dive.stopped }
            let isAllowed = await askUser(reason, detail)
            let shown = Narration.shown(reason, detail)
            record?.did.append("Asked \"\(shown)\", the user said \(isAllowed ? "yes" : "no")")
            guard isAllowed else {
                return "The user said no to: \(reason). Do not try it another way."
            }
            if turn != mine { return Dive.stopped }
            if step.isPointed, await mac.target(of: step) != target {
                return "The screen changed while the user was answering: look again and ask again."
            }
        }
        onEvent(.doing(Narration.of(step, target)))
        record?.did.append(Narration.of(step, target))
        do {
            try await mac.perform(step)
            return nil
        } catch {
            return "Failed at \(Narration.of(step, target)): \(error.localizedDescription)"
        }
    }

    private func askUser(_ reason: String, _ detail: String?) async -> Bool {
        phase = .asking
        onEvent(.asking(reason, detail: detail))
        let mine = turn
        let time = isAlone ? askerTime : answerTime
        let timer = Task {
            try await Task.sleep(for: time)
            expire(mine)
        }
        defer { timer.cancel() }
        return await withCheckedContinuation { answering = $0 }
    }

    private func expire(_ asked: Int) {
        if turn == asked { answer(false) }
    }

    private func mustAsk() async -> Bool {
        if record?.ask != nil { return true }
        return await asksFirst()
    }

    private func begin(_ words: String, as given: Turn? = nil, alone: Bool = false) async {
        record = given ?? Turn(said: words)
        isAlone = alone
        enter(.working)
        let mine = turn
        let screen = if let early { await early.value } else { await mac.look(picture: false) }
        early = nil
        let note = await mustAsk() ? "" : "\n\n\(Dive.unasked)"
        guard turn == mine else { return }
        record?.app = screen.front.app
        await brain.send("\(words)\n\n\(screen.text)\(note)")
    }

    private func close(_ outcome: Turn.Outcome, _ answer: String = "") {
        guard var ended = record else { return }
        record = nil
        ended.outcome = outcome
        ended.answer = answer
        onTurn(ended)
    }

    private func enter(_ next: Phase) {
        guard phase != next else { return }
        phase = next
        switch next {
        case .ready: onEvent(.ready)
        case .working: onEvent(.working)
        case .holding: onEvent(.holding)
        case .asking: break
        }
    }

    private func releaseHolders() {
        let waiting = holders
        holders = []
        waiting.forEach { $0.resume() }
    }

    static let unasked = """
        The user turned confirmations off: a step with ask runs at once, nobody is asked. Send, post, delete, pay \
        or submit only what they asked for.
        """
    static let stopped = "The user stopped this. Do nothing more."
}
