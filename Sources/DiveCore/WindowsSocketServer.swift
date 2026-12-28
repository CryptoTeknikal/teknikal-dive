import CWindows
import Foundation

public final class SocketServer: @unchecked Sendable {
    public let path: String
    private let listener: Int64
    private let lock = NSLock()
    private var client: Int64 = -1

    public init(onLine: @escaping @Sendable (Data) async -> Data?) throws {
        path = FileManager.default.temporaryDirectory.appendingPathComponent("dive-\(UUID().uuidString).s")
            .withUnsafeFileSystemRepresentation { $0.map { String(cString: $0) } ?? "" }
        listener = link_listen(path)
        guard listener >= 0 else { throw DiveError("Could not open a socket at \(path)") }
        Thread.detachNewThread { [weak self, listener] in
            let accepted = link_accept(listener)
            guard accepted >= 0 else { return }
            guard let self else { return link_close(accepted) }
            self.lock.withLock { self.client = accepted }
            SocketServer.serve(accepted, onLine)
            self.lock.withLock { self.client = -1 }
            link_close(accepted)
        }
    }

    public func shut() {
        link_close(listener)
        lock.withLock { if client >= 0 { link_shut(client) } }
        try? FileManager.default.removeItem(atPath: path)
    }

    private static func serve(_ client: Int64, _ onLine: @escaping @Sendable (Data) async -> Data?) {
        let writing = NSLock()
        var lines = LineBuffer()
        var chunk = [UInt8](repeating: 0, count: 65536)
        while case let count = link_read(client, &chunk, Int32(chunk.count)), count > 0 {
            for line in lines.add(Data(chunk[0..<Int(count)])) {
                Task {
                    guard let answer = await onLine(line) else { return }
                    writing.withLock { _ = Link.write(answer + Data([10]), to: client) }
                }
            }
        }
    }
}
