import AVFoundation
import DiveCore

@MainActor
final class Speaker: NSObject, AVAudioPlayerDelegate {
    private static let echo = Duration.milliseconds(300)

    var onChange: (Bool) -> Void = { _ in }
    var onLeak: () -> Void = {}
    private(set) var isSounding = false
    var isQuiet: Bool { !isSounding || duplex?.isPaused == true }
    private var player: AVAudioPlayer?
    private var duplex: Duplex?
    private var cutIn: CutIn?
    private var turn = 0

    func say(
        _ make: () async throws -> [Int16], through echoFree: Task<Duplex?, Never>? = nil, canCutIn: Bool = true,
        unless isUnwanted: () -> Bool = { false }
    ) async throws {
        stop()
        let mine = turn
        let sound = try await make()
        let duplex = await echoFree?.value
        guard turn == mine, !isUnwanted() else { return }
        if let duplex = duplex ?? nil {
            play(sound, on: duplex, mine)
            cutIn = canCutIn ? CutIn() : nil
        } else {
            try play(sound)
        }
        change(true)
    }

    func interrupted(by frame: [Int16]) -> [[Int16]] {
        guard let duplex, let verdict = cutIn?.add(frame, isSettled: duplex.isSettled) else { return [] }
        switch verdict {
        case .pause: duplex.pause()
        case .resume: duplex.resume()
        case .stop(let heard):
            stop()
            return heard
        }
        return []
    }

    func stop() {
        turn += 1
        player?.stop()
        player = nil
        duplex?.silence()
        duplex = nil
        let hasLeaked = cutIn?.hasGivenUp == true
        cutIn = nil
        change(false)
        if hasLeaked { onLeak() }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let ended = ObjectIdentifier(player)
        Task { @MainActor in
            if let current = self.player, ObjectIdentifier(current) == ended { await end(turn) }
        }
    }

    private func play(_ sound: [Int16], on duplex: Duplex, _ mine: Int) {
        self.duplex = duplex
        duplex.play(sound) { [weak self] in
            Task { @MainActor [weak self] in await self?.end(mine) }
        }
    }

    private func play(_ sound: [Int16]) throws {
        let player = try AVAudioPlayer(data: Speech.wav(sound, rate: Voice.sampleRate))
        player.delegate = self
        guard player.play() else { throw DiveError("the sound did not start") }
        self.player = player
    }

    private func end(_ mine: Int) async {
        try? await Task.sleep(for: Speaker.echo)
        if turn == mine { stop() }
    }

    private func change(_ next: Bool) {
        guard isSounding != next else { return }
        isSounding = next
        onChange(next)
    }
}
