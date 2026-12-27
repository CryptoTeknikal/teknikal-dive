import AppKit
import AuthenticationServices
import CryptoKit
import DiveCore

@MainActor
final class SignIn: NSObject, ASWebAuthenticationPresentationContextProviding {
    private var session: ASWebAuthenticationSession?

    func run(_ site: BrainSite) async throws -> String? {
        let verifier = SignIn.base64url(Data((0..<32).map { _ in UInt8.random(in: .min ... .max) }))
        let login = site.login(challenge: SignIn.base64url(Data(SHA256.hash(data: Data(verifier.utf8)))))
        defer { session = nil }
        let callback: URL? = try await withCheckedThrowingContinuation { done in
            let session = ASWebAuthenticationSession(url: login, callbackURLScheme: BrainSite.scheme) { url, error in
                if (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin {
                    done.resume(returning: nil)
                } else if let error {
                    done.resume(throwing: error)
                } else {
                    done.resume(returning: url)
                }
            }
            session.presentationContextProvider = self
            self.session = session
            if !session.start() { done.resume(throwing: DiveError("The sign-in page could not open")) }
        }
        guard let callback else { return nil }
        guard let code = BrainSite.code(in: callback) else { throw DiveError("The sign-in came back without a code") }
        return try await site.token(code: code, verifier: verifier)
    }

    nonisolated func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        MainActor.assumeIsolated { NSApp.keyWindow ?? NSApp.windows.first ?? NSWindow() }
    }

    private static func base64url(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
}
