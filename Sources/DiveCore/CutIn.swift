public struct CutIn: Sendable {
    public enum Verdict: Equatable, Sendable {
        case pause
        case resume
        case stop([[Int16]])
    }

    private struct Proof {
        let loud: Int
        let of: Int
    }

    public static let settledAfter = 4.0
    private static let settled = Proof(loud: 4, of: 8)
    private static let settling = Proof(loud: 18, of: 30)
    private static let fading = 14
    private static let certain = 5
    private static let patience = 50
    private static let mistakes = 3
    private static let kept = 90
    private static let quietest = -45.0

    private var heard: [[Int16]] = []
    private var isLoud: [Bool] = []
    private var isPaused = false
    private var falseAlarms = 0

    public init() {}

    public var hasGivenUp: Bool { falseAlarms == CutIn.mistakes }

    public mutating func add(_ frame: [Int16], isSettled: Bool) -> Verdict? {
        guard !hasGivenUp else { return nil }
        heard.append(frame)
        if heard.count > CutIn.kept { heard.removeFirst() }
        isLoud.append(UtteranceDetector.level(frame) > CutIn.quietest)
        return isPaused ? check() : suspect(isSettled && falseAlarms == 0 ? CutIn.settled : CutIn.settling)
    }

    private mutating func suspect(_ needed: Proof) -> Verdict? {
        if isLoud.count > needed.of { isLoud.removeFirst(isLoud.count - needed.of) }
        guard isLoud.filter({ $0 }).count >= needed.loud else { return nil }
        isLoud = []
        isPaused = true
        return .pause
    }

    private mutating func check() -> Verdict? {
        if isLoud.dropFirst(CutIn.fading).filter({ $0 }).count >= CutIn.certain { return .stop(heard) }
        guard isLoud.count >= CutIn.patience else { return nil }
        isLoud = []
        heard = []
        isPaused = false
        falseAlarms += 1
        return .resume
    }
}
