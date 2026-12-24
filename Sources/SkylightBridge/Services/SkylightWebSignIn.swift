import Foundation

/// One sign-in on Skylight's own page, which can ask for a two-step code or anything else it needs.
struct SkylightWebSignIn: Identifiable, Sendable {
    enum Decision: Equatable {
        case allow
        case block
        case finish(code: String)
        case fail
    }

    static let pageHost = "app.ourskylight.com"

    let id = UUID()
    let authorizeURL: URL
    let state: String
    let pkce: PKCEChallenge

    func decision(for url: URL?, isMainFrame: Bool) -> Decision {
        guard isMainFrame else { return .allow }
        guard let url, url.scheme?.lowercased() == "https" else { return .block }
        if url.host?.lowercased() == "ourskylight.com", url.path == "/welcome" {
            guard let code = try? SkylightOAuthAuthenticator.validatedAuthorizationCode(
                from: url.absoluteString,
                expectedState: state
            ) else { return .fail }
            return .finish(code: code)
        }
        guard url.host?.lowercased() == Self.pageHost,
              url.port == nil || url.port == 443,
              url.user == nil,
              url.password == nil else { return .block }
        return .allow
    }
}
