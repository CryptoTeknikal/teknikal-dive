public enum TextSize {
    public static let normal = 13.0
    static let all = [11, 12, normal, 15, 17, 20, 24]

    public static func bigger(than size: Double) -> Double { all.first { $0 > size } ?? all[all.count - 1] }
    public static func smaller(than size: Double) -> Double { all.last { $0 < size } ?? all[0] }
}
