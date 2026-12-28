import CWindows
import DiveCore
import Foundation

final class Pointer: Sendable {
    private let working = Shared(false)
    private let turn = Shared(0)

    init() { pointer_start() }

    var isWorking: Bool { working.value }

    func follow(_ event: DiveEvent, textSize: Double) {
        let scale = textSize / TextSize.normal
        switch event {
        case .doing(let text):
            work()
            pointer_say(text, scale)
        case .working, .thinking:
            work()
            pointer_say("Thinking", scale)
        case .holding: pointer_say("Paused, you have the PC", scale)
        case .asking: pointer_say("Waiting for your OK", scale)
        case .ready: leave()
        case .said, .reported, .failed: break
        }
    }

    func glide(to point: CGPoint, marking frame: CGRect?) async -> Bool {
        guard isWorking else { return false }
        if let frame { pointer_mark(Area(frame)) }
        try? await Task.sleep(for: .seconds(aim(at: point)))
        return isWorking
    }

    func hover(over frame: CGRect) {
        guard isWorking, !frame.isEmpty, !frame.contains(place) else { return }
        _ = aim(at: frame.middle)
    }

    private var place: CGPoint {
        var (x, y): (Int32, Int32) = (0, 0)
        pointer_where(&x, &y)
        return CGPoint(x: Double(x), y: Double(y))
    }

    private func aim(at point: CGPoint) -> Double {
        let seconds = Glide.seconds(from: place, to: point)
        pointer_glide(Int32(point.x), Int32(point.y), seconds)
        return seconds
    }

    private func work() {
        working.value = true
        turn.value += 1
    }

    private func leave() {
        working.value = false
        pointer_unmark()
        let mine = turn.value
        Task {
            try? await Task.sleep(for: .milliseconds(400))
            if turn.value == mine { pointer_leave() }
        }
    }
}
