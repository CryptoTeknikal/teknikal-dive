import AVFoundation
import DiveCore

@MainActor
final class Speaker: NSObject, AVAudioPlayerDelegate {
    private static let echo = Duration.milliseconds(300)

    var onChange: (Bool) -> Void = { _ in }
    private(set) var isSounding = false
    private var player: AVAudioPlayer?
    private var turn = 0

    func say(_ make: () async throws -> Data, unless isUnwanted: () -> Bool = { false }) async throws {
        stop()
        let mine = turn
        let sound = try await make()
        guard turn == mine, !isUnwanted() else { return }
        let player = try AVAudioPlayer(data: sound)
        player.delegate = self
        guard player.play() else { throw DiveError("the sound did not start") }
        self.player = player
        change(true)
    }

    func stop() {
        turn += 1
        player?.stop()
        player = nil
        change(false)
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let ended = ObjectIdentifier(player)
        Task { @MainActor in
            try? await Task.sleep(for: Speaker.echo)
            if let current = self.player, ObjectIdentifier(current) == ended { stop() }
        }
    }

    private func change(_ next: Bool) {
        guard isSounding != next else { return }
        isSounding = next
        onChange(next)
    }
}
