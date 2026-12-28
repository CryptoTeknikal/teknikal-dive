import Foundation

public struct Letters {
    public struct Missing: Equatable {
        public let erase: Int
        public let retype: String
    }

    private static let longest = 20_000
    private static let spacesHidden = Duration.milliseconds(300)

    private let read: () -> [UInt16]?
    private let patience: Duration
    private var known: [UInt16]?
    private var sent = ""
    private var isReplacing = true
    private var isWaiting = false
    private var isMending = false

    public init(patience: Duration = .milliseconds(1500), read: @escaping () -> [UInt16]?) {
        self.patience = patience
        self.read = read
        known = read().flatMap { $0.count > Letters.longest ? nil : $0 }
    }

    public var mayReplace: Bool { isReplacing && isWaiting }

    public mutating func send(_ character: Character) {
        sent.append(character)
        isWaiting = true
    }

    public mutating func sendReturn() {
        isReplacing = true
        isWaiting = true
    }

    public mutating func stopWatching() { known = nil }

    public mutating func arrive() async -> Missing? {
        guard let before = known, isWaiting else { return nil }
        let clock = ContinuousClock()
        let began = clock.now
        var last: [UInt16]?
        while let now = read(), clock.now < began + patience {
            last = now
            if hasArrived(now, after: before) { return settle(on: now) }
            let hidesSpaces = !isReplacing && now == before + withoutLastSpaces.utf16
            if hidesSpaces, clock.now > began + Letters.spacesHidden { return settle(on: before + sent.utf16) }
            try? await Task.sleep(for: .milliseconds(5))
        }
        guard !isReplacing, let last, let part = part(in: last, after: before) else {
            known = nil
            return nil
        }
        let missing = Missing(erase: part.count, retype: sent)
        (sent, isMending) = ("", true)
        return missing
    }

    private mutating func settle(on now: [UInt16]) -> Missing? {
        (known, sent, isReplacing, isWaiting, isMending) = (now, "", false, false, false)
        return nil
    }

    private func hasArrived(_ now: [UInt16], after before: [UInt16]) -> Bool {
        if isReplacing { return now != before }
        return now == before + sent.utf16 || (!isMending && now.count >= before.count + sent.utf16.count)
    }

    private var withoutLastSpaces: Substring {
        sent[..<(sent.lastIndex { !$0.isWhitespace }.map(sent.index(after:)) ?? sent.startIndex)]
    }

    private func part(in now: [UInt16], after before: [UInt16]) -> String? {
        guard now.starts(with: before) else { return nil }
        let part = String(decoding: now.dropFirst(before.count), as: UTF16.self)
        var rest = Substring(sent)
        for character in part {
            guard let place = rest.firstIndex(of: character) else { return nil }
            rest = rest[rest.index(after: place)...]
        }
        return part
    }
}
