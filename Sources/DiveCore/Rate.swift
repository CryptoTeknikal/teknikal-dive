public enum Rate {
    public static func raise(_ samples: [Int16], by times: Int) -> [Int16] {
        guard var here = samples.first.map(Int.init) else { return [] }
        var raised: [Int16] = []
        raised.reserveCapacity(samples.count * times)
        for next in samples.dropFirst().map(Int.init) + [Int(samples[samples.count - 1])] {
            for step in 0..<times { raised.append(Int16(here + (next - here) * step / times)) }
            here = next
        }
        return raised
    }

    public static func lower(_ samples: [Int16], by times: Int) -> [Int16] {
        stride(from: 0, through: samples.count - times, by: times).map { start in
            Int16(samples[start..<start + times].reduce(0) { $0 + Int($1) } / times)
        }
    }
}
