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
        .allow
    }
}
