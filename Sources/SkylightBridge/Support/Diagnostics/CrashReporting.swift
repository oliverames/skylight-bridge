import Foundation
import os.log
import Sentry

private let log = Logger(subsystem: "com.oliverames.SkylightBridge", category: "CrashReporting")

enum CrashReporting {
    static let preferenceKey = "SkylightShareCrashReports"
    private static let dsnKey = "SkylightSentryDSN"
    static let ownEventFingerprintHead = "skylight-report"

    static let dsn: String? = {
        guard let value = Bundle.main.object(forInfoDictionaryKey: dsnKey) as? String,
              !value.isEmpty,
              let url = URLComponents(string: value), url.scheme == "https",
              url.host?.hasSuffix(".sentry.io") == true, url.user?.isEmpty == false,
              url.password == nil, url.query == nil else { return nil }
        return value
    }()

    static var isConfigured: Bool { dsn != nil }

    static var isPreferenceOn: Bool {
        UserDefaults.standard.object(forKey: preferenceKey) as? Bool ?? true
    }

    static var isRunning: Bool { SentrySDK.isEnabled }

    @MainActor private static var rateLimiter = DiagnosticsRateLimiter()
    @MainActor private static var breadcrumbLimiter = BreadcrumbLimiter()

    @MainActor
    static func start() {
        guard let dsn, isPreferenceOn, !SentrySDK.isEnabled else { return }
        #if DEBUG
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: "SkylightCrashReports") || defaults.string(forKey: "SkylightSentryTest") != nil else {
            return
        }
        #endif
        SentrySDK.start(options: options(dsn: dsn))
        log.info("Crash reporting started")
    }

    @MainActor
    static func setEnabled(_ enabled: Bool) {
        UserDefaults.standard.set(enabled, forKey: preferenceKey)
        if enabled { start() } else if SentrySDK.isEnabled { SentrySDK.close() }
    }

    // MARK: Breadcrumbs and reports

    @MainActor
    static func breadcrumb(_ area: DiagnosticsArea, _ message: StaticString, counts: [String: Int] = [:]) {
        guard SentrySDK.isEnabled else { return }
        let crumb = Breadcrumb(level: .info, category: area.rawValue)
        crumb.message = "\(message)"
        for (key, value) in counts { crumb.setData(value: value, key: key) }
        SentrySDK.addBreadcrumb(crumb)
    }

    // Mirrors DiagnosticsRateLimiter's per-key dict, but the interval is per call
    // and separate from the report budget above, so breadcrumb volume cannot
    // consume the 10-per-run report allowance (or vice versa).
    struct BreadcrumbLimiter: Sendable {
        private var lastSent: [String: TimeInterval] = [:]

        // A non-positive interval disables limiting: always send and record
        // nothing, so the call neither suppresses later sends nor grows the
        // dict. A backwards clock jump (now < last) resets the window:
        // send and rebase last to now instead of suppressing until
        // last + every on the old clock.
        mutating func shouldSend(key: String, every: TimeInterval, now: TimeInterval) -> Bool {
            guard every > 0 else { return true }
            if let last = lastSent[key] {
                if now < last {
                    lastSent[key] = now
                    return true
                }
                if now - last < every { return false }
            }
            lastSent[key] = now
            return true
        }
    }

    @MainActor
    static func breadcrumbLimited(_ area: DiagnosticsArea, _ message: StaticString, key: String, every: TimeInterval, counts: [String: Int] = [:]) {
        guard SentrySDK.isEnabled else { return }
        guard breadcrumbLimiter.shouldSend(key: key, every: every, now: Date().timeIntervalSince1970) else { return }
        breadcrumb(area, message, counts: counts)
    }

    @MainActor
    static func report(_ area: DiagnosticsArea, _ message: StaticString, error: any Error) {
        guard SentrySDK.isEnabled, !DiagnosticsPrivacy.isExpectedNetworkCondition(error) else { return }
        let nsError = error as NSError
        let text = "\(message)"
        let key = [area.rawValue, text, nsError.domain, String(nsError.code)].joined(separator: "|")
        guard rateLimiter.shouldSend(key: key, now: Date().timeIntervalSince1970) else { return }
        let event = Event(level: .error)
        event.message = SentryMessage(formatted: text)
        event.tags = [
            "area": area.rawValue,
            "error_domain": nsError.domain,
            "error_code": String(nsError.code),
        ]
        event.fingerprint = [ownEventFingerprintHead, area.rawValue, text, nsError.domain, String(nsError.code)]
        SentrySDK.capture(event: event)
    }

    // MARK: Options

    private static func options(dsn: String) -> Options {
        let info = Bundle.main.infoDictionary ?? [:]
        let version = info["CFBundleShortVersionString"] as? String ?? "0"
        let build = info["CFBundleVersion"] as? String ?? "0"
        let options = Options()
        options.dsn = dsn
        // Matches script/build_release.sh, so uploaded dSYMs attach to the release.
        options.releaseName = "com.oliverames.SkylightBridge@\(version)+\(build)"
        options.dist = build
        #if DEBUG
        options.environment = "debug"
        #else
        options.environment = "production"
        #endif
        options.debug = false
        options.sendDefaultPii = false
        options.enableCrashHandler = true
        options.enableUncaughtNSExceptionReporting = true
        options.enableAutoSessionTracking = false
        options.tracesSampleRate = 0
        options.enableAutoPerformanceTracing = false
        options.enableNetworkTracking = false
        options.enableNetworkBreadcrumbs = false
        options.enableCaptureFailedRequests = false
        options.enableFileIOTracing = false
        options.enableCoreDataTracing = false
        options.enableAutoBreadcrumbTracking = false
        options.enableSwizzling = false
        options.enableAppHangTracking = false
        options.enableMetricKit = false
        options.enableLogs = false
        options.attachStacktrace = false
        options.maxAttachmentSize = 0
        options.tracePropagationTargets = []
        options.failedRequestTargets = []
        options.sendClientReports = true
        options.beforeBreadcrumb = { crumb in
            filter(crumb)
        }
        options.beforeSend = { event in
            guard isPreferenceOn else { return nil }
            return scrub(event)
        }
        return options
    }

    static func filter(_ crumb: Breadcrumb) -> Breadcrumb? {
        guard DiagnosticsPrivacy.isAllowedBreadcrumb(category: crumb.category) else { return nil }
        crumb.message = crumb.message.map { DiagnosticsPrivacy.scrub($0) }
        let data = crumb.data ?? [:]
        let numbers = DiagnosticsPrivacy.filterBreadcrumbData(data)
        for key in data.keys where numbers[key] == nil { crumb.setData(value: nil, key: key) }
        return crumb
    }

    static let bundlePath = Bundle.main.bundlePath

    static func scrub(_ event: Event) -> Event {
        event.serverName = nil
        event.user = nil
        event.extra = nil
        event.transaction = nil
        event.modules = nil
        event.request = nil
        event.stacktrace = nil
        event.context = event.context.flatMap {
            let kept = DiagnosticsPrivacy.filterContexts($0)
            return kept.isEmpty ? nil : kept
        }
        if event.fingerprint?.first == ownEventFingerprintHead {
            event.message = event.message.map { SentryMessage(formatted: DiagnosticsPrivacy.scrub($0.formatted)) }
            event.tags = event.tags.map(DiagnosticsPrivacy.filterTags)
            event.fingerprint = event.fingerprint?.map { DiagnosticsPrivacy.scrub($0) }
        } else {
            event.message = nil
            event.tags = nil
            event.fingerprint = nil
        }
        for exception in event.exceptions ?? [] {
            exception.value = nil
            exception.type = exception.type.map { DiagnosticsPrivacy.scrub($0) }
            if let mechanism = exception.mechanism {
                mechanism.desc = nil
                mechanism.data = nil
                mechanism.helpLink = nil
                mechanism.type = DiagnosticsPrivacy.scrub(mechanism.type)
            }
            reduceFrames(exception.stacktrace)
        }
        for thread in event.threads ?? [] {
            thread.name = nil
            reduceFrames(thread.stacktrace)
        }
        for image in event.debugMeta ?? [] {
            image.codeFile = image.codeFile.map { DiagnosticsPrivacy.reducePath($0, bundlePath: bundlePath) }
        }
        event.breadcrumbs = event.breadcrumbs?.compactMap(filter)
        return event
    }

    private static func reduceFrames(_ stacktrace: SentryStacktrace?) {
        stacktrace?.registers = [:]
        for frame in stacktrace?.frames ?? [] {
            frame.package = frame.package.map { DiagnosticsPrivacy.reducePath($0, bundlePath: bundlePath) }
            frame.fileName = frame.fileName.map { DiagnosticsPrivacy.reducePath($0, bundlePath: bundlePath) }
            frame.contextLine = nil
            frame.preContext = nil
            frame.postContext = nil
            frame.vars = nil
        }
    }

    // MARK: Debug checks

    #if DEBUG
    @MainActor
    static func runDebugTestIfRequested() -> Bool {
        guard let kind = UserDefaults.standard.string(forKey: "SkylightSentryTest") else { return false }
        guard SentrySDK.isEnabled else {
            log.notice("Sentry test skipped: no DSN in this build, or reporting is off")
            return true
        }
        let crumb = Breadcrumb(level: .info, category: DiagnosticsArea.test.rawValue)
        crumb.message = "Scrub check for \"Smith Family Frame\" in /Users/jane/Pictures/Beach.heic jane@example.com https://app.ourskylight.com/frames/1234567"
        crumb.setData(value: 3, key: "count")
        crumb.setData(value: "Groceries", key: "listName")
        crumb.setData(value: "Jane Smith", key: "member")
        SentrySDK.addBreadcrumb(crumb)
        switch kind {
        case "crash":
            SentrySDK.crash()
        case "error":
            let error = NSError(domain: "SkylightBridge.DiagnosticsCheck", code: 7, userInfo: [
                NSLocalizedDescriptionKey: "Could not sync list \"Groceries\" for jane@example.com",
            ])
            report(.test, "Skylight Bridge diagnostics check (error)", error: error)
        default:
            let event = Event(level: .info)
            event.message = SentryMessage(formatted: "Skylight Bridge diagnostics check")
            event.fingerprint = [ownEventFingerprintHead, "delivery-test"]
            event.tags = ["area": DiagnosticsArea.test.rawValue, "delivery_test": "true"]
            let eventID = SentrySDK.capture(event: event)
            log.notice("Sentry test event: \(eventID.sentryIdString, privacy: .public)")
            print("Sentry test event: \(eventID.sentryIdString)")
        }
        SentrySDK.flush(timeout: 10)
        return true
    }
    #endif
}
