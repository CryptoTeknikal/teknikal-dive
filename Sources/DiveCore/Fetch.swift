import Foundation

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif
#if os(Windows)
    import CWindows
#endif

extension URLRequest {
    #if os(Windows)
        func fetch() async throws -> (Data, Int) {
            try await withThrowingTaskGroup(of: (Data, Int).self) { group in
                group.addTask { try await load() }
                group.addTask {
                    try await Task.sleep(for: .seconds(timeoutInterval))
                    throw DiveError("\(url?.host ?? "The site") did not answer in time")
                }
                defer { group.cancelAll() }
                return try await group.next() ?? (Data(), 0)
            }
        }

        private func load() async throws -> (Data, Int) {
            let once = Once()
            return try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { done in
                    once.wait(for: done)
                    Thread.detachNewThread { once.settle(answer()) }
                }
            } onCancel: {
                once.settle(.failure(CancellationError()))
            }
        }

        private func answer() -> Result<(Data, Int), Error> {
            var given: Result<(Data, Int), Error> = .failure(DiveError("No answer"))
            let headers = (allHTTPHeaderFields ?? [:]).map { "\($0): \($1)" }.joined(separator: "\r\n")
            let body = httpBody ?? Data()
            withUnsafeMutablePointer(to: &given) { given in
                body.withUnsafeBytes { bytes in
                    web_fetch(
                        httpMethod ?? "GET", url?.absoluteString ?? "", headers, bytes.baseAddress, Int32(body.count),
                        Int32(timeoutInterval * 1000), given
                    ) { context, status, data, size, problem in
                        guard let given = context?.assumingMemoryBound(to: Result<(Data, Int), Error>.self) else { return }
                        if let problem {
                            given.pointee = .failure(DiveError(String(cString: problem)))
                        } else {
                            given.pointee = .success((data.map { Data(bytes: $0, count: Int(size)) } ?? Data(), Int(status)))
                        }
                    }
                }
            }
            return given
        }
    #else
        func fetch() async throws -> (Data, Int) {
            let (data, response) = try await URLSession.shared.data(for: self)
            return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
        }
    #endif
}

#if os(Windows)
    private final class Once: @unchecked Sendable {
        private let lock = NSLock()
        private var done: CheckedContinuation<(Data, Int), Error>?
        private var early: Result<(Data, Int), Error>?
        private var isSettled = false

        func wait(for done: CheckedContinuation<(Data, Int), Error>) {
            let early = lock.withLock {
                if self.early == nil { self.done = done }
                return self.early
            }
            if let early { done.resume(with: early) }
        }

        func settle(_ result: Result<(Data, Int), Error>) {
            let waiting = lock.withLock {
                guard !isSettled else { return nil as CheckedContinuation<(Data, Int), Error>? }
                isSettled = true
                early = result
                defer { done = nil }
                return done
            }
            waiting?.resume(with: result)
        }
    }
#endif
