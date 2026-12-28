import Foundation

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

extension URLRequest {
    func fetch() async throws -> (Data, Int) {
        #if os(Windows)
            return try await withThrowingTaskGroup(of: (Data, Int).self) { group in
                group.addTask { try await load() }
                group.addTask {
                    try await Task.sleep(for: .seconds(timeoutInterval))
                    throw DiveError("\(url?.host ?? "The site") did not answer in time")
                }
                defer { group.cancelAll() }
                return try await group.next() ?? (Data(), 0)
            }
        #else
            return try await load()
        #endif
    }

    private func load() async throws -> (Data, Int) {
        let (data, response) = try await URLSession.shared.data(for: self)
        return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
    }
}
