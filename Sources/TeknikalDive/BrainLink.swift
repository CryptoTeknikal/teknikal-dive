import Combine
import DiveCore
import Foundation

@MainActor
final class BrainLink: ObservableObject {
    enum Status: Equatable { case off, signedOut, checking, known, nothingYet, unreachable, failed(String) }

    private static let freshFor: TimeInterval = 6 * 60 * 60

    @Published private(set) var status = Status.off
    private(set) var text = ""
    private let settings: Settings
    private let signIn = SignIn()
    private var askedAt = Date.distantPast

    init(settings: Settings) { self.settings = settings }

    private var site: BrainSite? { BrainSite(settings.brain) }
    private func account(_ site: BrainSite) -> String { "brain \(site.address.absoluteString)" }

    func refresh() async {
        guard let site else { return forget(.off) }
        guard let token = Keychain.read(account(site)), !token.isEmpty else { return forget(.signedOut) }
        if text.isEmpty { status = .checking }
        let answer = await site.ask(token: token)
        guard site == self.site else { return }
        askedAt = Date()
        switch answer {
        case .known(let found):
            text = found
            status = .known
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
        forget(.signedOut)
    }

    private func forget(_ now: Status) {
        text = ""
        status = now
    }
}
