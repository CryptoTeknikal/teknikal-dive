import Foundation

public struct Turn: Codable, Equatable, Sendable {
    public enum Outcome: String, Codable, Sendable { case done, stopped, failed }

    public var id = UUID().uuidString
    public var at = Date().timeIntervalSince1970
    public var app = ""
    public var said: String
    public var did: [String] = []
    public var answer = ""
    public var outcome = Outcome.done
    public var ask: String?

    public init(said: String, ask: String? = nil) {
        self.said = said
        self.ask = ask
    }
}

public actor TurnLog {
    static let most = 500
    static let batch = 20

    private let file: URL
    private var waiting: [Turn]
    private var isSending = false

    public init(file: URL) {
        self.file = file
        waiting = (try? JSONDecoder().decode([Turn].self, from: Data(contentsOf: file))) ?? []
    }

    public var count: Int { waiting.count }

    public func add(_ turn: Turn) {
        waiting = (waiting + [turn]).suffix(TurnLog.most)
        save()
    }

    public func send(_ keep: @Sendable ([Turn]) async -> BrainSite.Kept) async {
        guard !isSending else { return }
        isSending = true
        defer { isSending = false }
        while !waiting.isEmpty {
            let batch = Array(waiting.prefix(TurnLog.batch))
            guard await keep(batch) != .later else { return }
            let sent = Set(batch.map(\.id))
            waiting.removeAll { sent.contains($0.id) }
            save()
        }
    }

    public func clear() {
        waiting = []
        save()
    }

    private func save() {
        guard !waiting.isEmpty else {
            try? FileManager.default.removeItem(at: file)
            return
        }
        let folder = file.deletingLastPathComponent()
        try? FileManager.default.createDirectory(
            at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try? JSONEncoder().encode(waiting).write(to: file, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    }
}
