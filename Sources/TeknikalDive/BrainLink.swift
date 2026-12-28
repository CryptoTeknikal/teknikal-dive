import Combine
import DiveCore
import Foundation

@MainActor
final class BrainLink: ObservableObject, TopicSource {
    enum Status: Equatable { case off, signedOut, checking, known, nothingYet, unreachable, failed(String) }

    private static let freshFor: TimeInterval = 10 * 60
    private static let turnsFile = URL.applicationSupportDirectory.appending(path: "Teknikal Dive/turns.json")

    @Published private(set) var status = Status.off
    private(set) var text = ""
    private let settings: Settings
    private let signIn = SignIn()
    private let turns = TurnLog(file: BrainLink.turnsFile)
    private var askedAt = Date.distantPast

    init(settings: Settings) { self.settings = settings }

    private var site: BrainSite? { BrainSite(settings.brain) }
    private var token: String? { site.flatMap { Keychain.read(account($0)) }.flatMap { $0.isEmpty ? nil : $0 } }
    private func account(_ site: BrainSite) -> String { "brain \(site.address.absoluteString)" }

    func refresh() async {
        guard let site else { return forget(.off) }
        guard let token else { return forget(.signedOut) }
        if text.isEmpty { status = .checking }
        let answer = await site.ask(token: token)
        guard site == self.site else { return }
        askedAt = Date()
        switch answer {
        case .known(let found):
            text = found
            status = .known
            sendTurns()
        case .nothingYet: forget(.nothingYet)
        case .signedOut: forget(.signedOut)
        case .unreachable: status = text.isEmpty ? .unreachable : .known
        }
    }

    func refreshIfOld() {
        guard Date().timeIntervalSince(askedAt) > BrainLink.freshFor || status == .unreachable else { return }
        Task { await refresh() }
    }

    func connect() async {
        guard let site else { return }
        do {
            guard let token = try await signIn.run(site) else { return }
            Keychain.write(account(site), token)
            await refresh()
        } catch {
            forget(.failed(error.localizedDescription))
        }
    }

    func disconnect() {
        if let site { Keychain.write(account(site), "") }
        Task { await turns.clear() }
        forget(.signedOut)
    }

    func recall(_ about: String) async -> String {
        guard let site, let token, let found = await site.recall(about, token: token) else {
            return "The brain could not be reached. Go on without it."
        }
        return found.isEmpty ? "Nothing about that in the brain." : found
    }

    func orders() async -> [Order]? {
        guard let site, let token else { return nil }
        return await site.orders(token: token)
    }

    func report(_ report: Report, on ask: String) async -> BrainSite.Kept {
        guard let site, let token else { return .refused }
        return await site.report(report, on: ask, token: token)
    }

    func topics(about: String) async -> [Topic]? {
        guard let site, let token else { return nil }
        return await site.topics(about: about, token: token)
    }

    func look(at topic: String, after: String, waits: Bool) async -> TopicAnswer {
        guard let site, let token else { return .unreachable }
        return await site.look(at: topic, after: after, waits: waits, token: token)
    }

    func learn(_ turn: Turn) {
        guard settings.learns, status == .known else { return }
        Task {
            await turns.add(turn)
            sendTurns()
        }
    }

    private func sendTurns() {
        guard let site, let token else { return }
        Task { await turns.send { await site.keep($0, token: token) } }
    }

    private func forget(_ now: Status) {
        text = ""
        status = now
    }
}
