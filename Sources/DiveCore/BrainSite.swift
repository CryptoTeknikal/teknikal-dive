import Foundation

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

public struct BrainSite: Equatable, Sendable {
    public static let scheme = "ctagents"
    static let limit = 60_000

    public enum Answer: Equatable, Sendable {
        case known(String)
        case nothingYet
        case signedOut
        case unreachable
    }

    public enum Kept: Equatable, Sendable {
        case kept
        case refused
        case later
    }

    public let address: URL

    public init?(_ text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, let given = URL(string: text.contains("://") ? text : "https://" + text),
            let host = given.host, let scheme = given.scheme?.lowercased(),
            scheme == "https" || (scheme == "http" && ["localhost", "127.0.0.1"].contains(host))
        else { return nil }
        var site = URLComponents()
        site.scheme = scheme
        site.host = host
        site.port = given.port
        guard let address = site.url else { return nil }
        self.address = address
    }

    public func login(challenge: String) -> URL {
        var login = URLComponents(url: page("auth/login"), resolvingAgainstBaseURL: false)
        login?.queryItems = [URLQueryItem(name: "app", value: challenge)]
        return login?.url ?? address
    }

    public static func code(in callback: URL) -> String? {
        URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "code" }?.value
    }

    public func token(code: String, verifier: String) async throws -> String {
        var request = URLRequest(url: page("auth/app-token"), timeoutInterval: 15)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["code": code, "verifier": verifier])
        let (data, status) = try await request.fetch()
        let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        guard status == 200, let token = json?["token"] as? String else {
            throw DiveError("The sign-in did not go through. Try again.")
        }
        return token
    }

    public func ask(token: String) async -> Answer {
        var request = URLRequest(url: page("api/brain"), timeoutInterval: 6)
        request.httpShouldHandleCookies = false
        request.setValue("aw_session=\(token)", forHTTPHeaderField: "Cookie")
        guard let (data, status) = try? await request.fetch() else { return .unreachable }
        switch status {
        case 200:
            let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? .nothingYet : .known(String(text.prefix(BrainSite.limit)))
        case 401, 403: return .signedOut
        case 404: return .nothingYet
        default: return .unreachable
        }
    }

    public func recall(_ about: String, token: String) async -> String? {
        guard let (data, status) = await post("api/brain/recall", ["question": about], token), status == 200 else { return nil }
        return String(decoding: data.prefix(BrainSite.limit), as: UTF8.self)
    }

    public func keep(_ turns: [Turn], token: String) async -> Kept {
        switch await post("api/brain/turns", ["turns": turns], token)?.1 {
        case 200: return .kept
        case 400, 404, 413: return .refused
        default: return .later
        }
    }

    public func orders(token: String) async -> [Order]? {
        struct Orders: Decodable { let orders: [Order] }
        var request = URLRequest(url: page("api/brain/asks"), timeoutInterval: 40)
        request.httpShouldHandleCookies = false
        request.setValue("aw_session=\(token)", forHTTPHeaderField: "Cookie")
        guard let (data, status) = try? await request.fetch(), status == 200 else { return nil }
        return try? JSONDecoder().decode(Orders.self, from: data).orders
    }

    public func report(_ report: Report, on ask: String, token: String) async -> Kept {
        switch await post("api/brain/asks/\(ask)", report, token)?.1 {
        case 200: return .kept
        case 400, 404: return .refused
        default: return .later
        }
    }

    public func topics(about: String, token: String) async -> [Topic]? {
        struct Topics: Decodable { let topics: [Topic] }
        guard let (data, status) = await post("api/brain/topics", ["about": about], token), status == 200 else { return nil }
        return try? JSONDecoder().decode(Topics.self, from: data).topics
    }

    public func look(at topic: String, after: String, waits: Bool, token: String) async -> TopicAnswer {
        var place = URLComponents(url: page("api/brain/topics/\(topic)"), resolvingAgainstBaseURL: false)
        place?.queryItems = [URLQueryItem(name: "after", value: after)] + (waits ? [URLQueryItem(name: "wait", value: "1")] : [])
        guard let url = place?.url else { return .gone }
        var request = URLRequest(url: url, timeoutInterval: waits ? 40 : 6)
        request.httpShouldHandleCookies = false
        request.setValue("aw_session=\(token)", forHTTPHeaderField: "Cookie")
        guard let (data, status) = try? await request.fetch() else { return .unreachable }
        if status == 404 { return .gone }
        guard status == 200, let look = try? JSONDecoder().decode(TopicLook.self, from: data) else { return .unreachable }
        return .found(look)
    }

    private func post(_ path: String, _ body: some Encodable, _ token: String) async -> (Data, Int)? {
        var request = URLRequest(url: page(path), timeoutInterval: 6)
        request.httpMethod = "POST"
        request.httpShouldHandleCookies = false
        request.setValue("aw_session=\(token)", forHTTPHeaderField: "Cookie")
        request.setValue(address.absoluteString, forHTTPHeaderField: "Origin")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONEncoder().encode(body)
        return try? await request.fetch()
    }

    private func page(_ path: String) -> URL { address.appendingPathComponent(path) }
}
