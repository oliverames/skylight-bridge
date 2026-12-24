import CryptoKit
import Foundation
import Testing
@testable import SkylightBridge

struct SkylightWebSignInTests {
    private static let callback = "https://ourskylight.com/welcome"

    private func makeSignIn() throws -> SkylightWebSignIn {
        SkylightWebSignIn(
            authorizeURL: SkylightOAuthAuthenticator.currentAuthorizeURL,
            state: "expected",
            pkce: try PKCEChallenge()
        )
    }

    @Test("The page opens Skylight's authorize URL with a PKCE challenge and a new state")
    func buildsAuthorizeURL() async throws {
        let authenticator = SkylightOAuthAuthenticator(deviceFingerprint: "device")
        let signIn = try authenticator.makeWebSignIn()
        let components = try #require(URLComponents(url: signIn.authorizeURL, resolvingAgainstBaseURL: false))
        let items = Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value ?? "") })

        #expect(components.host == "app.ourskylight.com")
        #expect(components.path == "/oauth/authorize")
        #expect(items["redirect_uri"] == Self.callback)
        #expect(items["code_challenge_method"] == "S256")
        let hash = Data(SHA256.hash(data: Data(signIn.pkce.verifier.utf8))).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        #expect(items["code_challenge"] == hash)
        #expect(items["state"] == signIn.state)
        #expect(try authenticator.makeWebSignIn().state != signIn.state)
    }

    @Test("The redirect back from Skylight finishes with its code")
    func capturesCode() throws {
        let url = URL(string: "\(Self.callback)?code=abc&state=expected")
        #expect(try makeSignIn().decision(for: url, isMainFrame: true) == .finish(code: "abc"))
    }

    @Test("Altered redirects never yield a code", arguments: [
        "https://ourskylight.com/welcome?code=abc",
        "https://ourskylight.com/welcome?code=abc&state=other",
        "https://ourskylight.com/welcome?code=abc&state=expected&state=other",
        "https://ourskylight.com/welcome?code=abc&code=def&state=expected",
        "https://ourskylight.com/welcome?code=&state=expected",
        "https://ourskylight.com/welcome?error=access_denied&state=expected",
        "https://ourskylight.com/welcome?error=access_denied&code=abc&state=expected",
        "https://ourskylight.com:8443/welcome?code=abc&state=expected",
        "https://person@ourskylight.com/welcome?code=abc&state=expected",
        "https://ourskylight.com/other?code=abc&state=expected",
        "http://ourskylight.com/welcome?code=abc&state=expected",
        "https://ourskylight.com.evil.example/welcome?code=abc&state=expected",
        "https://ourskylight.com@evil.example/welcome?code=abc&state=expected",
        "skylight-family://welcome?code=abc&state=expected"
    ])
    func rejectsAlteredRedirects(address: String) throws {
        let decision = try makeSignIn().decision(for: URL(string: address), isMainFrame: true)
        #expect(decision == .fail || decision == .block)
    }

    @Test("Only Skylight's sign-in host may fill the page")
    func limitsNavigation() throws {
        let signIn = try makeSignIn()
        for address in ["https://app.ourskylight.com/auth/session/new", "https://app.ourskylight.com/any/challenge"] {
            #expect(signIn.decision(for: URL(string: address), isMainFrame: true) == .allow)
        }
        for address in [
            "http://app.ourskylight.com/auth/session/new",
            "https://app.ourskylight.com:8443/auth/session/new",
            "https://person@app.ourskylight.com/auth/session/new",
            "https://app.ourskylight.com.evil.example/auth/session/new",
            "https://evil.example/",
            "file:///etc/hosts",
            "about:blank"
        ] {
            #expect(signIn.decision(for: URL(string: address), isMainFrame: true) == .block)
        }
        #expect(signIn.decision(for: nil, isMainFrame: true) == .block)
        #expect(signIn.decision(for: URL(string: "https://challenges.example/"), isMainFrame: false) == .allow)
    }
}
