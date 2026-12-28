import Foundation

struct KeptFile<Content: Codable & Collection>: Sendable {
    let url: URL

    func read() -> Content? { try? JSONDecoder().decode(Content.self, from: Data(contentsOf: url)) }

    func write(_ content: Content) {
        guard !content.isEmpty else {
            try? FileManager.default.removeItem(at: url)
            return
        }
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try? JSONEncoder().encode(content).write(to: url, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}
