import Foundation

#if canImport(Glibc)
    import Glibc
    private let streamSocket = Int32(SOCK_STREAM.rawValue)
#else
    import Darwin
    private let streamSocket = SOCK_STREAM
#endif

public final class SocketServer: @unchecked Sendable {
    public let path: String
    private let folder: String
    private let listener: Int32
    private let lock = NSLock()
    private var client: Int32 = -1

    public init(onLine: @escaping @Sendable (Data) async -> Data?) throws {
        signal(SIGPIPE, SIG_IGN)
        var template = Array((NSTemporaryDirectory() + "dive.XXXXXX").utf8CString)
        let made = template.withUnsafeMutableBufferPointer { mkdtemp($0.baseAddress!).map { String(cString: $0) } }
        guard let made else { throw DiveError("Could not make a private folder") }
        folder = made
        path = folder + "/s"
        listener = socket(AF_UNIX, streamSocket, 0)
        try SocketServer.bind(listener, to: path)
        guard listen(listener, 1) == 0 else { throw DiveError("Could not listen for Claude") }
        Thread.detachNewThread { [weak self, listener] in
            let accepted = accept(listener, nil, nil)
            close(listener)
            guard accepted >= 0 else { return }
            guard let self else { close(accepted); return }
            self.lock.withLock { self.client = accepted }
            SocketServer.serve(accepted, onLine)
            self.lock.withLock { self.client = -1 }
            close(accepted)
        }
    }

    public func shut() {
        shutdown(listener, Int32(SHUT_RDWR))
        lock.withLock { if client >= 0 { shutdown(client, Int32(SHUT_RDWR)) } }
        try? FileManager.default.removeItem(atPath: folder)
    }

    private static func bind(_ descriptor: Int32, to path: String) throws {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let fits = path.utf8.count < MemoryLayout.size(ofValue: address.sun_path)
        guard descriptor >= 0, fits else { throw DiveError("Could not open a socket at \(path)") }
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: path.utf8) }
        let done = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { pointer in
                #if canImport(Glibc)
                    Glibc.bind(descriptor, pointer, socklen_t(MemoryLayout<sockaddr_un>.size))
                #else
                    Darwin.bind(descriptor, pointer, socklen_t(MemoryLayout<sockaddr_un>.size))
                #endif
            }
        }
        guard done == 0 else { throw DiveError("Could not open a socket at \(path)") }
    }

    private static func serve(_ client: Int32, _ onLine: @escaping @Sendable (Data) async -> Data?) {
        let output = FileHandle(fileDescriptor: client, closeOnDealloc: false)
        let writing = NSLock()
        var lines = LineBuffer()
        var chunk = [UInt8](repeating: 0, count: 65536)
        while true {
            let count = read(client, &chunk, chunk.count)
            guard count > 0 else { return }
            for line in lines.add(Data(chunk[0..<count])) {
                Task {
                    guard let answer = await onLine(line) else { return }
                    writing.withLock { try? output.write(contentsOf: answer + Data([10])) }
                }
            }
        }
    }
}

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

public struct DiveError: LocalizedError, Equatable {
    public let errorDescription: String?

    public init(_ text: String) { errorDescription = text }
}
