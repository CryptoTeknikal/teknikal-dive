import Foundation

public struct Letters {
    public struct Field: Equatable {
        let length: Int
        let mark: UInt64

        public init(length: Int, mark: UInt64) {
            self.length = length
            self.mark = mark
        }
    }

    private static let longest = 20_000

    private let read: () -> Field?
    private let patience: Duration
    private var known: Field?
    private var sent = 0
    private var isReplacing = true

    public init(patience: Duration = .milliseconds(1500), read: @escaping () -> Field?) {
        self.patience = patience
        self.read = read
        known = read().flatMap { $0.length > Letters.longest ? nil : $0 }
    }

    public var mayReplace: Bool { isReplacing && sent > 0 }

    public mutating func send(_ units: Int, mayReplace: Bool = false) {
        sent += units
        if mayReplace { isReplacing = true }
    }

    public mutating func arrive() async {
        guard let before = known, sent > 0 else { return }
        let clock = ContinuousClock()
        let end = clock.now + patience
        while let now = read(), clock.now < end {
            if isReplacing ? now != before : now.length >= before.length + sent {
                (known, sent, isReplacing) = (now, 0, false)
                return
            }
            try? await Task.sleep(for: .milliseconds(5))
        }
        known = nil
    }
}
