import Foundation

struct SkylightResource<Attributes>: Codable, Equatable, Identifiable, Sendable
where Attributes: Codable & Equatable & Sendable {
    let id: String
    let type: String?
    let attributes: Attributes
    let relationships: [String: SkylightRelationship]?

    init(
        id: String,
        type: String? = nil,
        attributes: Attributes,
        relationships: [String: SkylightRelationship]? = nil
    ) {
        self.id = id
        self.type = type
        self.attributes = attributes
        self.relationships = relationships
    }
}

struct SkylightSingleResponse<Attributes>: Codable, Equatable, Sendable
where Attributes: Codable & Equatable & Sendable {
    let data: SkylightResource<Attributes>
}

struct SkylightCollectionResponse<Attributes>: Codable, Equatable, Sendable
where Attributes: Codable & Equatable & Sendable {
    let data: [SkylightResource<Attributes>]
}

struct SkylightIdentifier: Codable, Equatable, Sendable {
    let id: String
    let type: String?
}

struct SkylightRelationship: Codable, Equatable, Sendable {
    let data: SkylightRelationshipData?
}

enum SkylightRelationshipData: Codable, Equatable, Sendable {
    case one(SkylightIdentifier)
    case many([SkylightIdentifier])

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let item = try? container.decode(SkylightIdentifier.self) {
            self = .one(item)
        } else {
            self = .many(try container.decode([SkylightIdentifier].self))
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case let .one(item):
            try container.encode(item)
        case let .many(items):
            try container.encode(items)
        }
    }
}

struct SkylightOAuthToken: Codable, Equatable, Sendable {
    let accessToken: String
    let refreshToken: String
    let expiresIn: Int
    let tokenType: String?

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case refreshToken = "refresh_token"
        case expiresIn = "expires_in"
        case tokenType = "token_type"
    }
}

enum SkylightAPIError: Error, Equatable, Sendable {
    case invalidResponse
    case invalidUploadDestination
    case httpStatus(code: Int, endpoint: String, body: String, method: String? = nil)
    case missingResponseBody
    case decodingFailed(endpoint: String, detail: String)
}

enum SkylightOAuthError: Error, Equatable, Sendable {
    case missingCSRFToken
    case loginRejected
    case missingAuthorizationCode
    case authorizationFailed(statusCode: Int, reason: AuthorizationFailureReason)
    case invalidFormResponse(statusCode: Int, body: String)
    case pkceGenerationFailed(OSStatus)
    case verificationRequired
    case signInIncomplete
    case webSignInFailed

    /// Repeating the saved password cannot fix these, and each try may email another code.
    var needsUserSignIn: Bool {
        switch self {
        case .loginRejected, .verificationRequired, .signInIncomplete:
            true
        case let .authorizationFailed(statusCode, _):
            // Sign-in answered with a page this app does not know, which may be a code request.
            (200..<400).contains(statusCode) || statusCode == 401 || statusCode == 403
        default:
            false
        }
    }

    enum AuthorizationFailureReason: String, Sendable {
        case expectedRedirect = "expected a redirect"
        case missingLocation = "redirect destination missing"
        case invalidCallback = "redirect contained no accepted authorization code"
    }
}

extension SkylightAPIError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            "Skylight returned an invalid response."
        case .invalidUploadDestination:
            "Skylight returned an untrusted photo upload destination."
        case let .httpStatus(code, endpoint, body, method):
            SkylightAPIError.describeHTTPStatus(code: code, endpoint: endpoint, body: body, method: method)
        case .missingResponseBody:
            "Skylight returned an empty response where data was expected."
        case let .decodingFailed(endpoint, detail):
            "Skylight response for \(endpoint) could not be decoded: \(detail)"
        }
    }

    static func describeHTTPStatus(
        code: Int,
        endpoint: String,
        body: String,
        method: String? = nil,
        limit: Int = 300
    ) -> String {
        let destination = method.map { "\($0) \(endpoint)" } ?? endpoint
        let prefix = "Skylight request to \(destination) returned HTTP \(code)"
        guard let detail = validationDetail(from: body) else {
            return "\(prefix)."
        }
        let trimmed = detail.count > limit ? "\(detail.prefix(limit))…" : detail
        return "\(prefix): \(trimmed)"
    }

    private static func validationDetail(from body: String) -> String? {
        guard let data = body.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let errors = root["errors"] else {
            return nil
        }
        if let byField = errors as? [String: Any] {
            let parts = byField.keys.sorted().compactMap { key -> String? in
                let messages: [String]
                if let list = byField[key] as? [String] {
                    messages = list
                } else if let single = byField[key] as? String {
                    messages = [single]
                } else {
                    return nil
                }
                return messages.isEmpty ? nil : "\(key): \(messages.joined(separator: ", "))"
            }
            return parts.isEmpty ? nil : parts.joined(separator: "; ")
        }
        if let list = errors as? [[String: Any]] {
            let parts = list.compactMap { ($0["detail"] ?? $0["title"]) as? String }
            return parts.isEmpty ? nil : parts.joined(separator: "; ")
        }
        return nil
    }
}

extension DecodingError {
    var fieldLevelDescription: String {
        func path(_ context: Context) -> String {
            let joined = context.codingPath.map(\.stringValue).joined(separator: ".")
            return joined.isEmpty ? "(root)" : joined
        }
        switch self {
        case let .keyNotFound(key, context):
            return "missing key '\(key.stringValue)' at \(path(context))"
        case let .valueNotFound(type, context):
            return "null instead of \(type) at \(path(context))"
        case let .typeMismatch(type, context):
            return "expected \(type) at \(path(context)): \(context.debugDescription)"
        case let .dataCorrupted(context):
            return "corrupted data at \(path(context)): \(context.debugDescription)"
        @unknown default:
            return String(describing: self)
        }
    }
}

extension SkylightOAuthError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .missingCSRFToken:
            "Could not start the Skylight sign-in session."
        case .loginRejected:
            "Skylight did not accept this email and password. If they work on Skylight’s website, choose Sign In on Skylight’s Page."
        case .missingAuthorizationCode:
            "Skylight sign-in did not return an authorization code."
        case let .authorizationFailed(statusCode, reason):
            "Skylight sign-in did not return an authorization code (HTTP \(statusCode), \(reason.rawValue)). Try Sign In on Skylight’s Page."
        case let .invalidFormResponse(statusCode, _):
            "Skylight sign-in returned HTTP \(statusCode)."
        case let .pkceGenerationFailed(status):
            "Could not generate the secure values Skylight sign-in requires (status \(status))."
        case .verificationRequired:
            "Skylight wants a verification code for this account. Choose Sign In on Skylight’s Page and enter the code Skylight emails you."
        case .signInIncomplete:
            "Skylight did not finish the sign-in and did not say why. The password may be wrong, or the account may use two-step verification. Choose Sign In on Skylight’s Page to continue."
        case .webSignInFailed:
            "Skylight’s page did not complete the sign-in. Try again."
        }
    }
}
