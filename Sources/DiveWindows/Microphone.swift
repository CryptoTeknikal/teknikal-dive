import CWindows
import DiveCore
import Foundation

@MainActor
final class Microphone {
    let frames: AsyncStream<[Int16]>
    private let sink: AsyncStream<[Int16]>.Continuation
    private var waiting: [CheckedContinuation<String, Never>] = []

    init() { (frames, sink) = AsyncStream.makeStream(of: [Int16].self) }

    func start() async throws {
        Pages.post(true, as: "hear", to: UI_BAR)
        let problem = await withCheckedContinuation { waiting.append($0) }
        if !problem.isEmpty { throw DiveError(problem) }
    }

    func stop() { Pages.post(false, as: "hear", to: UI_BAR) }

    func started(_ problem: String) {
        let done = waiting
        waiting = []
        done.forEach { $0.resume(returning: problem) }
    }

    func heard(_ samples: String) {
        guard let data = Data(base64Encoded: samples) else { return }
        sink.yield(Speech.samples(from: data))
    }
}
