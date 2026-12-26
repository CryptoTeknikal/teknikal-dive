import Foundation

public enum Links {
    private static let schemes: Set<String> = ["http", "https", "mailto", "x-apple.systempreferences"]

    public static func url(_ text: String) -> URL? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        let isLocal = text.hasPrefix("localhost")
        if !isLocal, let url = URL(string: text), let scheme = url.scheme?.lowercased(), !scheme.contains(".") {
            return schemes.contains(scheme) ? url : nil
        }
        return URL(string: (isLocal ? "http://" : "https://") + text)
    }
}

public enum AppNames {
    public static func best(_ wanted: String, among names: [String]) -> Int? {
        let wanted = plain(wanted)
        guard !wanted.isEmpty else { return nil }
        let names = names.map(plain)
        if let same = names.firstIndex(of: wanted) { return same }
        let words = wanted.split(separator: " ")
        return names.indices
            .filter { index in words.allSatisfy(names[index].split(separator: " ").contains) }
            .min { names[$0].count < names[$1].count }
            ?? names.indices.filter { names[$0].hasPrefix(wanted) }.min { names[$0].count < names[$1].count }
    }

    private static func plain(_ name: String) -> String {
        name.lowercased().filter { $0.isLetter || $0.isNumber || $0 == " " }.trimmingCharacters(in: .whitespaces)
    }
}
