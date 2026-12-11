import Foundation
#if canImport(SystemConfiguration)
import SystemConfiguration
#endif

enum DiagnosticsArea: String, Sendable, CaseIterable {
    case app, sync, account, test
}

enum DiagnosticsPrivacy {
    static let bundleName = "Skylight Bridge.app"

    // MARK: Paths

    static let systemPrefixes = [
        "/System/Library/", "/System/iOSSupport/", "/System/Cryptexes/", "/usr/lib/", "/usr/libexec/",
    ]

    static func reducePath(_ path: String, bundlePath: String) -> String {
        let bundle = bundlePath.hasSuffix("/") ? String(bundlePath.dropLast()) : bundlePath
        if !bundle.isEmpty, let range = path.range(of: bundle + "/", options: [.anchored, .caseInsensitive]) {
            return bundleName + "/" + path[range.upperBound...]
        }
        if !path.contains("/../"), systemPrefixes.contains(where: { path.hasPrefix($0) }) {
            return path
        }
        return (path as NSString).lastPathComponent
    }

    // MARK: Contexts

    static let allowedContextKeys: [String: Set<String>] = [
        "app": ["app_version", "app_build", "build_type"],
        "os": ["name", "version", "build", "kernel_version"],
        "device": ["family", "model", "arch", "memory_size", "storage_size"],
    ]

    static func filterContexts(_ contexts: [String: [String: Any]]) -> [String: [String: Any]] {
        var kept: [String: [String: Any]] = [:]
        for (name, values) in contexts {
            guard let allowed = allowedContextKeys[name] else { continue }
            var filtered: [String: Any] = [:]
            for (key, value) in values where allowed.contains(key) {
                switch value {
                case let text as String: filtered[key] = scrub(text)
                case let number as NSNumber: filtered[key] = number
                default: break
                }
            }
            if !filtered.isEmpty { kept[name] = filtered }
        }
        return kept
    }

    // MARK: Tags and breadcrumbs

    static let allowedTagKeys: Set<String> = ["area", "error_domain", "error_code", "delivery_test"]

    static func filterTags(_ tags: [String: String]) -> [String: String] {
        tags.filter { allowedTagKeys.contains($0.key) }.mapValues { scrub($0) }
    }

    static func isAllowedBreadcrumb(category: String) -> Bool {
        DiagnosticsArea(rawValue: category) != nil
    }

    static func filterBreadcrumbData(_ data: [String: Any]) -> [String: Any] {
        data.filter { $0.value is NSNumber }
    }

    // MARK: Text

    static let maximumLength = 200

    private static let rules: [(NSRegularExpression, String)] = {
        let patterns: [(String, String)] = [
            (#"[A-Za-z][A-Za-z0-9+.-]*://[^\s"'<>]+"#, "<url>"),
            // Bearer first: the header rule below would redact only the word "Bearer" and keep the token.
            (#"(?i)\bbearer\s+\S+"#, "Bearer <redacted>"),
            (#"(?i)\b(authorization|cookie|api[_-]?key|token|access[_-]?token|refresh[_-]?token|password|secret|session(?:id)?|code)\b\s*[:=]\s*\S+"#, "$1=<redacted>"),
            (#"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"#, "<email>"),
            (#"~?(?:/private)?/(?:var|Users|private|tmp|Library|Volumes|System/Volumes)/[^\s"']*"#, "<path>"),
            (#"~/[^\s"']*"#, "<path>"),
            (#"(?i)[^\s"'/<>]*\.(?:pdf|docx?|xlsx?|pptx?|pages|numbers|key|txt|rtf|md|markdown|csv|tsv|json|jsonl|ya?ml|toml|xml|html?|eml|msg|vcf|ics|png|jpe?g|heic|heif|gif|tiff?|webp|psd|ai|eps|svg|raw|dng|m4a|mp3|wav|aac|caf|mov|mp4|m4v|zip|gz|tar|dmg|epub|log)\b"#, "<file>"),
            (#""[^"\n]*""#, "\"<text>\""),
            (#"“[^”\n]*”"#, "“<text>”"),
            (#"'[^'\n]*'"#, "'<text>'"),
            (#"\b(?:\d{1,3}\.){3}\d{1,3}(?::\d+)?\b"#, "<ip>"),
            (#"\b(?:[0-9A-Fa-f]{1,4}:){3,7}[0-9A-Fa-f]{1,4}\b"#, "<ip>"),
            (#"\b[a-z0-9](?:[a-z0-9-]*[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9-]*[a-z0-9])?)*\.[a-z]{2,12}\b(?::\d+)?"#, "<host>"),
            (#"\b[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}\b"#, "<id>"),
            (#"\b[A-Za-z0-9_-]{32,}\b"#, "<token>"),
            (#"\b[A-Fa-f0-9]{16,}\b"#, "<token>"),
            (#"\b\d{5,}\b"#, "<number>"),
        ]
        return patterns.compactMap { pattern, template in
            (try? NSRegularExpression(pattern: pattern)).map { ($0, template) }
        }
    }()

    static let localIdentifiers: [String] = {
        var names = [NSUserName(), NSFullUserName()]
        #if canImport(SystemConfiguration)
        if let computerName = SCDynamicStoreCopyComputerName(nil, nil) as String? {
            names.append(computerName)
        }
        if let localHostName = SCDynamicStoreCopyLocalHostName(nil) as String? {
            names.append(localHostName)
        }
        #endif
        return names.filter { $0.count >= 3 }
    }()

    static func scrub(_ text: String, knownIdentifiers: [String] = localIdentifiers) -> String {
        var result = text
        for (expression, template) in rules {
            let range = NSRange(result.startIndex..., in: result)
            result = expression.stringByReplacingMatches(in: result, range: range, withTemplate: template)
        }
        for identifier in knownIdentifiers.sorted(by: { $0.count > $1.count }) {
            result = result.replacingOccurrences(of: identifier, with: "<local>", options: .caseInsensitive)
        }
        if result.count > maximumLength { result = String(result.prefix(maximumLength)) + "…" }
        return result
    }

    // MARK: Errors

    static func isExpectedNetworkCondition(_ error: any Error) -> Bool {
        if error is CancellationError { return true }
        let nsError = error as NSError
        guard nsError.domain == NSURLErrorDomain else { return false }
        return [
            NSURLErrorCancelled, NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost,
            NSURLErrorTimedOut, NSURLErrorCannotFindHost, NSURLErrorCannotConnectToHost,
            NSURLErrorDNSLookupFailed, NSURLErrorDataNotAllowed, NSURLErrorInternationalRoamingOff,
        ].contains(nsError.code)
    }
}

struct DiagnosticsRateLimiter: Sendable {
    static let interval: TimeInterval = 3_600
    static let maximumPerRun = 10

    private var lastSent: [String: TimeInterval] = [:]
    private var sentThisRun = 0

    mutating func shouldSend(key: String, now: TimeInterval) -> Bool {
        guard sentThisRun < Self.maximumPerRun else { return false }
        if let last = lastSent[key], now >= last, now - last < Self.interval { return false }
        lastSent[key] = now
        sentThisRun += 1
        return true
    }
}
