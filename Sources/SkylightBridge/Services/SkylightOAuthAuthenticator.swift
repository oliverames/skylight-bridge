import CryptoKit
import Foundation
import Security

protocol SkylightOAuthTokenProvider: Sendable {
    func refresh(refreshToken: String) async throws -> SkylightOAuthToken
}

actor SkylightOAuthAuthenticator: SkylightOAuthTokenProvider {
    static let currentAuthSessionURL = URL(string: "https://app.ourskylight.com/auth/session")!
    static let currentAuthorizeURL = URL(string: "https://app.ourskylight.com/oauth/authorize")!
    static let currentTokenURL = URL(string: "https://app.ourskylight.com/oauth/token")!
    static let currentRevokeURL = URL(string: "https://app.ourskylight.com/oauth/revoke")!

    private let authSessionURL: URL
    private let authorizeURL: URL
    private let tokenURL: URL
    private let revokeURL: URL
    private let deviceFingerprint: String
    private let transport: any SkylightTransport
    private let sendsManualCookies: Bool
    private var cookies: [String: String] = [:]

    init(
        deviceFingerprint: String,
        authSessionURL: URL = SkylightOAuthAuthenticator.currentAuthSessionURL,
        authorizeURL: URL = SkylightOAuthAuthenticator.currentAuthorizeURL,
        tokenURL: URL = SkylightOAuthAuthenticator.currentTokenURL,
        revokeURL: URL = SkylightOAuthAuthenticator.currentRevokeURL,
        transport: (any SkylightTransport)? = nil
    ) {
        self.deviceFingerprint = deviceFingerprint
        self.authSessionURL = authSessionURL
        self.authorizeURL = authorizeURL
        self.tokenURL = tokenURL
        self.revokeURL = revokeURL
        if let transport {
            self.transport = transport
            sendsManualCookies = true
        } else {
            self.transport = SkylightOAuthAuthenticator.defaultTransport()
            sendsManualCookies = false
        }
    }

    func login(email: String, password: String) async throws -> SkylightOAuthToken {
        let csrfToken = try await fetchCSRFToken()
        try await createSession(email: email, password: password, csrfToken: csrfToken)
        let pkce = try PKCEChallenge()
        let code = try await fetchAuthorizationCode(pkce: pkce)
        return try await exchangeAuthorizationCode(code, pkce: pkce)
    }

    func refresh(refreshToken: String) async throws -> SkylightOAuthToken {
        try await postTokenForm([
            "grant_type": "refresh_token",
            "refresh_token": refreshToken,
            "client_id": "skylight-mobile",
            "skylight_api_client_device_fingerprint": deviceFingerprint
        ])
    }

    nonisolated func makeWebSignIn() throws -> SkylightWebSignIn {
        let pkce = try PKCEChallenge()
        let state = try PKCEChallenge.randomValue()
        guard let url = authorizationRequestURL(pkce: pkce, state: state) else {
            throw SkylightOAuthError.missingAuthorizationCode
        }
        return SkylightWebSignIn(authorizeURL: url, state: state, pkce: pkce)
    }

    func completeWebSignIn(_ signIn: SkylightWebSignIn, code: String) async throws -> SkylightOAuthToken {
        try await exchangeAuthorizationCode(code, pkce: signIn.pkce)
    }

    func revoke(token: String) async throws {
        var request = browserRequest(url: revokeURL, method: "POST")
        request.httpBody = formData([
            "token": token,
            "client_id": "skylight-mobile"
        ])
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let (data, response) = try await transport.data(for: request)
        try validate(response: response, data: data)
    }

    private func fetchCSRFToken() async throws -> String {
        let url = authSessionURL.appendingPathComponent("new")
        let (data, response) = try await transport.data(for: browserRequest(url: url, method: "GET"))
        try validate(response: response, data: data)
        recordCookies(from: response)

        let html = String(data: data, encoding: .utf8) ?? ""
        guard let token = firstCapture(
            in: html,
            patterns: [
                #"name=["']authenticity_token["'][^>]*value=["']([^"']+)["']"#,
                #"value=["']([^"']+)["'][^>]*name=["']authenticity_token["']"#
            ]
        ) else {
            throw SkylightOAuthError.missingCSRFToken
        }
        return token
    }

    private func createSession(
        email: String,
        password: String,
        csrfToken: String
    ) async throws {
        var request = browserRequest(url: authSessionURL, method: "POST")
        request.httpBody = formData([
            "authenticity_token": csrfToken,
            "email": email,
            "password": password
        ])
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue(authSessionURL.appendingPathComponent("new").absoluteString, forHTTPHeaderField: "Referer")
        request.setValue("\(authSessionURL.scheme ?? "https")://\(authSessionURL.host ?? "")", forHTTPHeaderField: "Origin")

        let (data, response) = try await transport.data(for: request)
        if Self.isVerificationChallenge(response: response, data: data) {
            throw SkylightOAuthError.verificationRequired
        }
        // These do not say whether the password or something else was refused.
        if [401, 403, 422].contains(response.statusCode) {
            throw SkylightOAuthError.signInIncomplete
        }
        // After any other redirect, the authorize step shows whether the session is signed in.
        guard response.statusCode == 200 || (300..<400).contains(response.statusCode) else {
            throw SkylightOAuthError.invalidFormResponse(
                statusCode: response.statusCode,
                body: String(data: data, encoding: .utf8) ?? ""
            )
        }
        recordCookies(from: response)

        if let location = response.value(forHTTPHeaderField: "Location"),
           location.contains("/auth/session/new") {
            throw SkylightOAuthError.loginRejected
        }
    }

    private nonisolated func authorizationRequestURL(pkce: PKCEChallenge, state: String? = nil) -> URL? {
        var components = URLComponents(url: authorizeURL, resolvingAgainstBaseURL: false)
        components?.queryItems = [
            URLQueryItem(name: "client_id", value: "skylight-mobile"),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: "https://ourskylight.com/welcome"),
            URLQueryItem(name: "scope", value: "everything"),
            URLQueryItem(name: "code_challenge", value: pkce.challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(
                name: "skylight_api_client_device_fingerprint",
                value: deviceFingerprint
            )
        ]
        if let state {
            components?.queryItems?.append(URLQueryItem(name: "state", value: state))
        }
        return components?.url
    }

    private func fetchAuthorizationCode(pkce: PKCEChallenge) async throws -> String {
        guard let url = authorizationRequestURL(pkce: pkce) else {
            throw SkylightOAuthError.missingAuthorizationCode
        }

        let (data, response) = try await transport.data(for: browserRequest(url: url, method: "GET"))
        if Self.isVerificationChallenge(response: response, data: data) {
            throw SkylightOAuthError.verificationRequired
        }
        guard (300..<400).contains(response.statusCode) else {
            throw SkylightOAuthError.authorizationFailed(
                statusCode: response.statusCode,
                reason: .expectedRedirect
            )
        }
        guard let location = response.value(forHTTPHeaderField: "Location") else {
            throw SkylightOAuthError.authorizationFailed(
                statusCode: response.statusCode,
                reason: .missingLocation
            )
        }
        do {
            return try Self.validatedAuthorizationCode(from: location)
        } catch {
            // The password form was accepted, but the session is still not signed in.
            if location.contains("/auth/session/new") {
                throw SkylightOAuthError.signInIncomplete
            }
            throw SkylightOAuthError.authorizationFailed(
                statusCode: response.statusCode,
                reason: .invalidCallback
            )
        }
    }

    /// Skylight's challenge page is not documented. This matches the names its app and help pages use
    /// for the feature; anything else falls through to `signInIncomplete`.
    nonisolated static func isVerificationChallenge(response: HTTPURLResponse, data: Data) -> Bool {
        if let location = response.value(forHTTPHeaderField: "Location"),
           let path = URLComponents(string: location)?.path.lowercased(),
           path.range(
               of: #"(^|[/_-])(mfa|otp|two[-_]?(step|factor)|verify|verification)([/_-]|$)"#,
               options: .regularExpression
           ) != nil {
            return true
        }
        let body = String(data: data, encoding: .utf8)?.lowercased() ?? ""
        return body.contains("one-time-code") || body.contains("verification code")
    }

    nonisolated static func validatedAuthorizationCode(
        from location: String,
        expectedState: String? = nil
    ) throws -> String {
        guard let redirect = URL(string: location),
              redirect.scheme?.lowercased() == "https",
              redirect.host?.lowercased() == "ourskylight.com",
              redirect.port == nil || redirect.port == 443,
              redirect.path == "/welcome",
              redirect.user == nil,
              redirect.password == nil,
              let items = URLComponents(url: redirect, resolvingAgainstBaseURL: false)?.queryItems,
              !items.contains(where: { $0.name == "error" }) else {
            throw SkylightOAuthError.missingAuthorizationCode
        }
        let codes = items.filter { $0.name == "code" }.compactMap(\.value)
        guard codes.count == 1, !codes[0].isEmpty else {
            throw SkylightOAuthError.missingAuthorizationCode
        }
        if let expectedState,
           items.filter({ $0.name == "state" }).map(\.value) != [expectedState] {
            throw SkylightOAuthError.missingAuthorizationCode
        }
        return codes[0]
    }

    private func exchangeAuthorizationCode(_ code: String, pkce: PKCEChallenge) async throws -> SkylightOAuthToken {
        try await postTokenForm([
            "grant_type": "authorization_code",
            "code": code,
            "code_verifier": pkce.verifier,
            "client_id": "skylight-mobile",
            "redirect_uri": "https://ourskylight.com/welcome",
            "scope": "everything",
            "skylight_api_client_device_fingerprint": deviceFingerprint
        ])
    }

    private func postTokenForm(_ values: [String: String]) async throws -> SkylightOAuthToken {
        var request = browserRequest(url: tokenURL, method: "POST")
        request.httpBody = formData(values)
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await transport.data(for: request)
        try validate(response: response, data: data)
        return try JSONDecoder().decode(SkylightOAuthToken.self, from: data)
    }

    private func browserRequest(url: URL, method: String) -> URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue(
            "Mozilla/5.0 (Macintosh; Intel Mac OS X) AppleWebKit/537.36 Safari/537.36",
            forHTTPHeaderField: "User-Agent"
        )
        request.setValue(
            "text/html,application/xhtml+xml,application/json;q=0.9,*/*;q=0.8",
            forHTTPHeaderField: "Accept"
        )
        if sendsManualCookies, !cookies.isEmpty {
            let value = cookies
                .sorted { $0.key < $1.key }
                .map { "\($0.key)=\($0.value)" }
                .joined(separator: "; ")
            request.setValue(value, forHTTPHeaderField: "Cookie")
        }
        return request
    }

    private func formData(_ values: [String: String]) -> Data {
        FormURLEncoder.encode(values)
    }

    private func recordCookies(from response: HTTPURLResponse) {
        let fields = response.allHeaderFields.reduce(into: [String: String]()) { result, entry in
            result[String(describing: entry.key)] = String(describing: entry.value)
        }
        guard let url = response.url else { return }
        for cookie in HTTPCookie.cookies(withResponseHeaderFields: fields, for: url) {
            cookies[cookie.name] = cookie.value
        }
    }

    private func firstCapture(in text: String, patterns: [String]) -> String? {
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        for pattern in patterns {
            guard let expression = try? NSRegularExpression(pattern: pattern),
                  let match = expression.firstMatch(in: text, range: range),
                  match.numberOfRanges > 1,
                  let captureRange = Range(match.range(at: 1), in: text) else {
                continue
            }
            return String(text[captureRange])
        }
        return nil
    }

    private func validate(response: HTTPURLResponse, data: Data) throws {
        guard (200..<300).contains(response.statusCode) else {
            throw SkylightOAuthError.invalidFormResponse(
                statusCode: response.statusCode,
                body: String(data: data, encoding: .utf8) ?? ""
            )
        }
    }

    private nonisolated static func defaultTransport() -> any SkylightTransport {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = true
        let session = URLSession(
            configuration: configuration,
            delegate: SkylightNoRedirectDelegate(),
            delegateQueue: nil
        )
        return SkylightURLSessionTransport(session: session)
    }
}

struct PKCEChallenge: Sendable {
    let verifier: String
    let challenge: String

    init() throws {
        verifier = try Self.randomValue()
        challenge = Self.base64URLEncoded(Data(SHA256.hash(data: Data(verifier.utf8))))
    }

    static func randomValue() throws -> String {
        var bytes = Data(count: 32)
        let status = bytes.withUnsafeMutableBytes { buffer in
            SecRandomCopyBytes(kSecRandomDefault, buffer.count, buffer.baseAddress!)
        }
        guard status == errSecSuccess else {
            throw SkylightOAuthError.pkceGenerationFailed(status)
        }
        return base64URLEncoded(bytes)
    }

    private static func base64URLEncoded(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

private final class SkylightNoRedirectDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}
