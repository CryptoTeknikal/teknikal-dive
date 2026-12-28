import Foundation

public struct LineBuffer {
    private var rest = Data()

    public init() {}

    public mutating func add(_ data: Data) -> [Data] {
        rest.append(data)
        var lines: [Data] = []
        while let end = rest.firstIndex(of: 10) {
            let line = rest[rest.startIndex..<end]
            if !line.isEmpty { lines.append(Data(line)) }
            rest = Data(rest[rest.index(after: end)...])
        }
        return lines
    }
}
