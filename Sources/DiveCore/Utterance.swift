import Foundation

public struct UtteranceDetector: Sendable {
    public enum Event: Equatable, Sendable {
        case began([Int16])
        case more([Int16])
        case ended
        case dropped
    }

    public static let sampleRate = 16000
    public static let frame = 320

    private static let frameSeconds = Double(frame) / Double(sampleRate)
    private let pauseFrames: Int
    private let maxFrames: Int
    private var floor = -50.0
    private var before: [[Int16]] = []
    private var recent: [Bool] = []
    private var talking = false
    private var quiet = 0
    private var loud = 0
    private var length = 0

    public init(pause: Double = 0.7, longest: Double = 45) {
        pauseFrames = Int(pause / UtteranceDetector.frameSeconds)
        maxFrames = Int(longest / UtteranceDetector.frameSeconds)
    }

    public mutating func add(_ frame: [Int16]) -> [Event] {
        let level = UtteranceDetector.level(frame)
        let isLoud = level > max(floor + (talking ? 7 : 11), -52)
        follow(level)
        return talking ? during(frame, isLoud) : waiting(frame, isLoud)
    }

    public static func level(_ frame: [Int16]) -> Double {
        guard !frame.isEmpty else { return -96 }
        let sum = frame.reduce(0.0) { $0 + Double($1) * Double($1) }
        return max(-96, 10 * log10(sum / Double(frame.count) / (32768 * 32768) + 1e-12))
    }

    private mutating func follow(_ level: Double) {
        if level < floor {
            floor += (level - floor) * 0.2
        } else {
            floor += min(level - floor, talking ? 0.03 : 0.1)
        }
        floor = min(max(floor, -75), -20)
    }

    private mutating func waiting(_ frame: [Int16], _ isLoud: Bool) -> [Event] {
        before.append(frame)
        if before.count > 20 { before.removeFirst() }
        recent.append(isLoud)
        if recent.count > 8 { recent.removeFirst() }
        guard recent.filter({ $0 }).count >= 5 else { return [] }
        let start = before.flatMap { $0 }
        loud = recent.filter { $0 }.count
        length = before.count
        before = []
        recent = []
        talking = true
        quiet = 0
        return [.began(start)]
    }

    private mutating func during(_ frame: [Int16], _ isLoud: Bool) -> [Event] {
        length += 1
        loud += isLoud ? 1 : 0
        quiet = isLoud ? 0 : quiet + 1
        guard quiet >= pauseFrames || length >= maxFrames else { return [.more(frame)] }
        talking = false
        return [.more(frame), loud >= 12 ? .ended : .dropped]
    }
}
