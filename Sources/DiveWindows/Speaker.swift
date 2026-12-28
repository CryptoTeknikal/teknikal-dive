import CWindows
import DiveCore
import Foundation

@MainActor
final class Speaker {
    private struct Sound: Encodable {
        let id: Int
        let samples: String
    }

    private static let echo = Duration.milliseconds(300)

    var onChange: (Bool) -> Void = { _ in }
    private(set) var isSounding = false
    private var cutIn: CutIn?
    private var turn = 0
    private var began = Date()

    func say(_ make: () async throws -> [Int16], canCutIn: Bool, unless isUnwanted: () -> Bool) async throws {
        stop()
        let mine = turn
        let sound = try await make()
        guard turn == mine, !isUnwanted() else { return }
        Pages.post(Sound(id: mine, samples: Speech.pcm(sound).base64EncodedString()), as: "play", to: UI_BAR)
        cutIn = canCutIn ? CutIn() : nil
        began = Date()
        change(true)
    }

    func interrupted(by frame: [Int16]) -> [[Int16]] {
        let isSettled = Date().timeIntervalSince(began) > CutIn.settledAfter
        guard let verdict = cutIn?.add(frame, isSettled: isSettled) else { return [] }
        switch verdict {
        case .pause: Pages.post(true, as: "pause", to: UI_BAR)
        case .resume: Pages.post(false, as: "pause", to: UI_BAR)
        case .stop(let heard):
            stop()
            return heard
        }
        return []
    }

    func stop() {
        turn += 1
        cutIn = nil
        guard isSounding else { return }
        Pages.post(true, as: "silence", to: UI_BAR)
        change(false)
    }

    func played(_ id: Int) {
        Task {
            try? await Task.sleep(for: Speaker.echo)
            if turn == id { stop() }
        }
    }

    private func change(_ next: Bool) {
        guard isSounding != next else { return }
        isSounding = next
        onChange(next)
    }
}
