import Foundation

public protocol TopicSource: Sendable {
    func topics(about: String) async -> [Topic]?
    func look(at topic: String, after: String, waits: Bool) async -> TopicAnswer
}

public actor Watcher {
    public static let patience: TimeInterval = 24 * 60 * 60

    private let source: TopicSource
    private let file: KeptFile<[Watch]>
    private let pause: Duration
    private let start: @Sendable (Watch, TopicLook) async -> Bool
    private let onChange: @Sendable ([Watch]) -> Void
    private let onLost: @Sendable (String) -> Void
    private var watches: [Watch] = []
    private var following: [String: Task<Void, Never>] = [:]

    public init(
        source: TopicSource, file: URL, pause: Duration = .seconds(10),
        start: @escaping @Sendable (Watch, TopicLook) async -> Bool,
        onChange: @escaping @Sendable ([Watch]) -> Void = { _ in },
        onLost: @escaping @Sendable (String) -> Void = { _ in }
    ) {
        self.source = source
        self.file = KeptFile(url: file)
        self.pause = pause
        self.start = start
        self.onChange = onChange
        self.onLost = onLost
    }

    public func resume() {
        for watch in file.read() ?? [] where following[watch.id] == nil { add(watch) }
    }

    public func forget(_ id: String) {
        following.removeValue(forKey: id)?.cancel()
        guard watches.contains(where: { $0.id == id }) else { return }
        watches.removeAll { $0.id == id }
        changed()
    }

    public func handle(_ call: WatchCall, said: String) async -> String {
        if call.topic.isEmpty { return list }
        if call.isStop { return stop(call.topic) }
        guard !call.then.isEmpty else { return "Say in then what to do once it is done." }
        var id = call.topic
        if !call.isID {
            guard let topics = await source.topics(about: call.topic) else { return Watcher.away }
            guard topics.count == 1 else {
                if topics.isEmpty { return "There is no topic yet. Nothing is being watched." }
                let lines = topics.map(\.line).joined(separator: "\n")
                return "Not one clear match. Call watch again with the id of the one the user means, or ask them:\n\(lines)"
            }
            id = topics[0].id
        }
        switch await source.look(at: id, after: "", waits: false) {
        case .unreachable: return Watcher.away
        case .gone: return "There is no topic \(id). Nothing is being watched."
        case .found(let look) where look.isFinished && !call.isNext:
            return "\(look.topic.name) is done already. Go on now with: \(call.then)\n\(look.said)"
        case .found(let look):
            let earlier = watches.first { $0.topic.id == look.topic.id }
            if let earlier { forget(earlier.id) }
            add(Watch(look.topic, then: call.then, said: said, after: call.isNext ? look.last : ""))
            let instead = earlier.map { " This took the place of what was to follow it before: \($0.then)" } ?? ""
            return """
                Watching \(look.topic.name), \(look.topic.state) now.\(instead) You are called with its answer as soon as \
                it is done, without the user. Tell them so in one short sentence and end here: do not wait or look.
                """
        }
    }

    private func add(_ watch: Watch) {
        watches.append(watch)
        changed()
        following[watch.id] = Task { await follow(watch) }
    }

    private func follow(_ watch: Watch) async {
        while !Task.isCancelled {
            guard Date().timeIntervalSince(watch.at) < Watcher.patience else {
                return lose(watch, "\"\(watch.topic.title)\" was not done within a day, so I stopped waiting for it.")
            }
            let asked = ContinuousClock.now
            switch await source.look(at: watch.topic.id, after: watch.after, waits: true) {
            case .found(let look) where look.isFinished:
                if await start(watch, look) { return forget(watch.id) }
            case .gone:
                return lose(watch, "The topic \"\(watch.topic.title)\" is gone, so I stopped waiting for it.")
            case .found, .unreachable: break
            }
            if asked.duration(to: .now) < pause { try? await Task.sleep(for: pause) }
        }
    }

    private func lose(_ watch: Watch, _ why: String) {
        guard !Task.isCancelled else { return }
        forget(watch.id)
        onLost(why)
    }

    private func stop(_ topic: String) -> String {
        let found =
            watches.first { $0.topic.id == topic }
            ?? AppNames.best(topic, among: watches.map(\.topic.title)).map { watches[$0] }
        guard let found else { return "Not watching that. \(list)" }
        forget(found.id)
        return "Stopped watching \(found.topic.name)."
    }

    private var list: String {
        guard !watches.isEmpty else { return "Nothing is being watched." }
        return "Being watched:\n" + watches.map { "\($0.topic.id): \($0.topic.name), then: \($0.then)" }.joined(separator: "\n")
    }

    private func changed() {
        file.write(watches)
        onChange(watches)
    }

    static let away = "The site with the topics could not be reached, so nothing is being watched. Tell the user."
}
