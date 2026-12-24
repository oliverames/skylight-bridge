import Foundation
import Testing
@testable import SkylightBridge

struct SkylightSessionManagerTests {
    @Test("Sign-out deletes every account secret and keeps the install fingerprint")
    func signOutDeletesAllSecrets() async throws {
        let store = CredentialStoreStub()
        await store.seed(
            email: "person@example.com",
            password: "secret",
            accessToken: "access-token",
            refreshToken: "refresh-token"
        )
        let manager = SkylightSessionManager(credentials: store)

        try await manager.signOut()

        let state = await store.state
        #expect(state["email"] == nil)
        #expect(state["password"] == nil)
        #expect(state["oauth-access-token"] == nil)
        #expect(state["oauth-refresh-token"] == nil)
        #expect(await store.deletedAccounts.sorted() == [
            "email", "oauth-access-token", "oauth-refresh-token", "password", "sign-in-required"
        ])
    }

    @Test("A Keychain error during sign-out still deletes the remaining secrets")
    func signOutContinuesPastOneFailure() async throws {
        let store = CredentialStoreStub()
        await store.seed(
            email: "person@example.com",
            password: "secret",
            accessToken: "access-token",
            refreshToken: "refresh-token"
        )
        await store.failDeletion(for: "password")
        let manager = SkylightSessionManager(credentials: store)

        do {
            try await manager.signOut()
            Issue.record("Expected sign-out to surface the Keychain failure")
        } catch {
        }

        let deleted = await store.deletedAccounts
        let state = await store.state
        #expect(deleted == ["email", "oauth-access-token", "oauth-refresh-token", "sign-in-required"])
        #expect(state["password"] == "secret")
    }

    @Test("A web sign-in stores its session without the old account's email, password or tokens")
    func webSignInReplacesOldAccount() async throws {
        let store = CredentialStoreStub()
        await store.seed(
            email: "old@example.com", password: "old-password",
            accessToken: "old-access", refreshToken: "old-refresh"
        )
        let transport = SkylightRouteTransport()
        let manager = SkylightSessionManager(credentials: store, transport: transport)

        let signIn = try await manager.beginWebSignIn()
        let connection = try await manager.connect(
            configuration: SkylightAccountConfiguration(), webSignIn: signIn, code: "web-code"
        )

        #expect(connection.selectedFrameID == "frame-1")
        let state = await store.state
        #expect(state["email"] == nil)
        #expect(state["password"] == nil)
        #expect(state["oauth-access-token"] == "new-access")
        #expect(state["oauth-refresh-token"] == "new-refresh")
        let exchange = await transport.bodies(for: "/oauth/token")
        #expect(exchange.count == 1)
        #expect(exchange.first?.contains("code=web-code") == true)
        #expect(exchange.first?.contains("code_verifier=\(signIn.pkce.verifier)") == true)
        #expect(await transport.count(of: "/auth/session") == 0)
    }

    @Test("An ended web session asks for a new sign-in and never submits the password form")
    func endedWebSessionRequiresSignIn() async throws {
        let store = CredentialStoreStub()
        await store.seed(email: "", password: "", accessToken: "old-access", refreshToken: "old-refresh")
        let transport = SkylightRouteTransport()
        await transport.rejectRefresh()
        let manager = SkylightSessionManager(credentials: store, transport: transport)

        await #expect {
            _ = try await manager.client(configuration: SkylightAccountConfiguration())
        } throws: { error in
            if case .signInRequired = error as? SkylightSessionManagerError { return true }
            return false
        }
        #expect(await transport.count(of: "/auth/session") == 0)
    }

    @Test("A web session keeps its tokens through a network error and saves rotated ones")
    func webSessionSurvivesNetworkErrorAndRotation() async throws {
        let store = CredentialStoreStub()
        await store.seed(email: "", password: "", accessToken: "old-access", refreshToken: "old-refresh")
        let transport = SkylightRouteTransport()
        let manager = SkylightSessionManager(credentials: store, transport: transport)

        await transport.setOffline(true)
        await #expect(throws: URLError.self) {
            _ = try await manager.client(configuration: SkylightAccountConfiguration())
        }
        #expect(await store.state["oauth-refresh-token"] == "old-refresh")

        await transport.setOffline(false)
        _ = try await manager.client(configuration: SkylightAccountConfiguration())
        #expect(await store.state["oauth-access-token"] == "new-access")
        #expect(await store.state["oauth-refresh-token"] == "new-refresh")
    }

    @Test("A password account signs in again by itself when its session ends")
    func passwordAccountStillReconnects() async throws {
        let store = CredentialStoreStub()
        await store.seed(
            email: "person@example.com", password: "secret",
            accessToken: "old-access", refreshToken: "old-refresh"
        )
        let transport = SkylightRouteTransport()
        await transport.rejectRefresh()
        let manager = SkylightSessionManager(credentials: store, transport: transport)

        _ = try await manager.client(configuration: SkylightAccountConfiguration())

        #expect(await transport.count(of: "/auth/session") == 1)
        #expect(await store.state["oauth-refresh-token"] == "new-refresh")
    }

    @Test("Background sync submits the saved password once when Skylight wants a code")
    func challengeStopsAutomaticSignIn() async throws {
        let store = CredentialStoreStub()
        await store.seed(
            email: "person@example.com", password: "secret",
            accessToken: "old-access", refreshToken: "old-refresh"
        )
        let transport = SkylightRouteTransport()
        await transport.rejectRefresh()
        await transport.setSessionLocation("https://app.ourskylight.com/auth/mfa/new")
        let manager = SkylightSessionManager(credentials: store, transport: transport)

        for _ in 0..<3 {
            _ = try? await manager.client(configuration: SkylightAccountConfiguration())
        }
        #expect(await transport.count(of: "/auth/session") == 1)

        // A person entering the password again is a fresh attempt.
        await transport.setSessionLocation("https://app.ourskylight.com/home")
        _ = try await manager.connect(
            configuration: SkylightAccountConfiguration(), email: "person@example.com", password: "secret"
        )
        _ = try await manager.client(configuration: SkylightAccountConfiguration())
        #expect(await transport.count(of: "/auth/session") == 2)
    }

    @Test("A password attempt replaces a web session only after it succeeds")
    func failedPasswordKeepsWebSession() async throws {
        let store = CredentialStoreStub()
        await store.seed(email: "", password: "", accessToken: "new-access", refreshToken: "web-refresh")
        let transport = SkylightRouteTransport()
        await transport.setSessionLocation("https://app.ourskylight.com/auth/mfa/new")
        let manager = SkylightSessionManager(credentials: store, transport: transport)

        await #expect(throws: SkylightOAuthError.verificationRequired) {
            _ = try await manager.connect(
                configuration: SkylightAccountConfiguration(), email: "other@example.com", password: "secret"
            )
        }
        #expect(await store.state["email"] == nil)
        #expect(await store.state["password"] == nil)
        #expect(await store.state["oauth-refresh-token"] == "web-refresh")
        await #expect(throws: Never.self) {
            _ = try await manager.client(configuration: SkylightAccountConfiguration())
        }

        await transport.setSessionLocation("https://app.ourskylight.com/home")
        _ = try await manager.connect(
            configuration: SkylightAccountConfiguration(), email: "other@example.com", password: "secret"
        )
        #expect(await store.state["email"] == "other@example.com")
        #expect(await store.state["oauth-refresh-token"] == "new-refresh")
    }

    @Test("After a first sign-in hits a challenge, later syncs point to Skylight's page")
    func challengeOnFirstSignInPointsToWebPage() async throws {
        let transport = SkylightRouteTransport()
        await transport.setSessionLocation("https://app.ourskylight.com/auth/mfa/new")
        let manager = SkylightSessionManager(credentials: CredentialStoreStub(), transport: transport)
        await #expect(throws: SkylightOAuthError.verificationRequired) {
            _ = try await manager.connect(
                configuration: SkylightAccountConfiguration(), email: "person@example.com", password: "secret"
            )
        }

        await #expect {
            _ = try await manager.client(configuration: SkylightAccountConfiguration())
        } throws: { error in
            guard case .webSignInNeeded = error as? SkylightSessionManagerError else { return false }
            return SkylightSessionManager.needsUserSignIn(error)
        }
        #expect(await transport.count(of: "/auth/session") == 1)
    }

    @Test("A first sign-in interrupted by the network is retried with the saved password")
    func interruptedFirstSignInIsRetried() async throws {
        let store = CredentialStoreStub()
        let transport = SkylightRouteTransport()
        await transport.setOffline(true)
        let manager = SkylightSessionManager(credentials: store, transport: transport)
        await #expect(throws: URLError.self) {
            _ = try await manager.connect(
                configuration: SkylightAccountConfiguration(), email: "person@example.com", password: "secret"
            )
        }

        await transport.setOffline(false)
        _ = try await manager.client(configuration: SkylightAccountConfiguration())
        #expect(await store.state["oauth-refresh-token"] == "new-refresh")
    }
}

/// Answers by path like Skylight: old tokens get 401, a refresh or code exchange returns new ones.
private actor SkylightRouteTransport: SkylightTransport {
    private var requests: [URLRequest] = []
    private var refreshRejected = false
    private var offline = false
    private var sessionLocation = "https://app.ourskylight.com/home"

    func rejectRefresh() { refreshRejected = true }
    func setOffline(_ value: Bool) { offline = value }
    func setSessionLocation(_ value: String) { sessionLocation = value }

    func count(of path: String) -> Int {
        requests.filter { $0.url?.path == path }.count
    }

    func bodies(for path: String) -> [String] {
        requests.filter { $0.url?.path == path }
            .map { String(decoding: $0.httpBody ?? Data(), as: UTF8.self) }
    }

    func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        if offline { throw URLError(.notConnectedToInternet) }
        requests.append(request)
        let body = String(decoding: request.httpBody ?? Data(), as: UTF8.self)
        switch request.url?.path {
        case "/auth/session/new":
            return response(request, 200, #"<input name="authenticity_token" value="csrf">"#)
        case "/auth/session":
            return response(request, 302, location: sessionLocation)
        case "/oauth/authorize":
            let signedIn = sessionLocation.hasSuffix("/home")
            return response(request, 302, location: signedIn
                ? "https://ourskylight.com/welcome?code=password-code"
                : "https://app.ourskylight.com/auth/session/new")
        case "/oauth/token":
            if refreshRejected, body.contains("grant_type=refresh_token") {
                return response(request, 400, #"{"error":"invalid_grant"}"#)
            }
            return response(
                request, 200,
                #"{"access_token":"new-access","refresh_token":"new-refresh","expires_in":3600,"token_type":"Bearer"}"#
            )
        case "/api/frames":
            guard request.value(forHTTPHeaderField: "Authorization") == "Bearer new-access" else {
                return response(request, 401)
            }
            return response(
                request, 200,
                #"{"data":[{"id":"frame-1","type":"frame","attributes":{"name":"Kitchen"}}]}"#
            )
        default:
            return response(request, 200, #"{"data":[]}"#)
        }
    }

    private func response(
        _ request: URLRequest, _ status: Int, _ body: String = "", location: String? = nil
    ) -> (Data, HTTPURLResponse) {
        (Data(body.utf8), HTTPURLResponse(
            url: request.url!, statusCode: status, httpVersion: nil,
            headerFields: location.map { ["Location": $0] }
        )!)
    }
}

private actor CredentialStoreStub: CredentialStoring {
    private(set) var state: [String: String] = [:]
    private(set) var deletedAccounts: [String] = []
    private var failingAccounts: Set<String> = []

    func seed(
        email: String,
        password: String,
        accessToken: String?,
        refreshToken: String?,
        deviceFingerprint: String = ""
    ) {
        if !email.isEmpty { state["email"] = email }
        if !password.isEmpty { state["password"] = password }
        if let accessToken { state["oauth-access-token"] = accessToken }
        if let refreshToken { state["oauth-refresh-token"] = refreshToken }
        if !deviceFingerprint.isEmpty { state["oauth-device-fingerprint"] = deviceFingerprint }
    }

    func failDeletion(for account: String) {
        failingAccounts.insert(account)
    }

    func save(_ value: String, for account: String) {
        state[account] = value
    }

    func string(for account: String) -> String? {
        state[account]
    }

    func delete(for account: String) throws {
        if failingAccounts.contains(account) {
            throw KeychainCredentialStoreError.operationFailed(
                status: errSecInteractionNotAllowed,
                message: "stubbed locked keychain"
            )
        }
        state.removeValue(forKey: account)
        deletedAccounts.append(account)
    }
}
