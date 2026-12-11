import Foundation
import Sentry
import Testing
@testable import SkylightBridge

struct DiagnosticsPrivacyTests {
    @Test func scrubRemovesHouseholdText() {
        let text = DiagnosticsPrivacy.scrub(
            "Could not sync \"Smith Family\" list 'Groceries' for jane@example.com at https://app.ourskylight.com/api/frames/1234567/lists?token=abc from /Users/jane/Pictures/Beach Day.heic and ~/Library/Caches/x",
            knownIdentifiers: ["janesmac"]
        )
        for secret in ["Smith", "Groceries", "jane", "ourskylight", "1234567", "abc", "Beach", "Caches"] {
            #expect(!text.contains(secret), "\(secret) leaked: \(text)")
        }
        #expect(text.hasPrefix("Could not sync"))
    }

    @Test func scrubRemovesTokensIdentifiersAndLocalNames() {
        let text = DiagnosticsPrivacy.scrub(
            "Bearer eyJhbGciOiJIUzI1NiJ9.payload.sig refresh_token=r1 id 6F9619FF-8B86-D011-B42D-00C04FC964FF on Janes-MacBook-Pro from 192.168.1.20",
            knownIdentifiers: ["Janes-MacBook-Pro"]
        )
        for secret in ["eyJ", "r1", "6F9619FF", "Janes", "192.168"] {
            #expect(!text.contains(secret), "\(secret) leaked: \(text)")
        }
    }

    @Test func scrubRemovesFileNamesAfterPathsWithSpaces() {
        let text = DiagnosticsPrivacy.scrub(
            "Could not open /Users/jane/Pictures/Beach Day.HEIC or Smith Family Budget.xlsx or notes.md",
            knownIdentifiers: []
        )
        for secret in ["Day", "HEIC", "Budget", "xlsx", "notes"] {
            #expect(!text.contains(secret), "\(secret) leaked: \(text)")
        }
    }

    @Test func scrubRemovesBearerTokensInHeaders() {
        for text in ["Authorization: Bearer xyz123", "authorization=Bearer xyz123", "Bearer xyz123"] {
            #expect(!DiagnosticsPrivacy.scrub(text, knownIdentifiers: []).contains("xyz123"))
        }
    }

    @Test func scrubKeepsTypeNamesAndCodes() {
        #expect(DiagnosticsPrivacy.scrub("SkylightBridge.SkylightAPIError code 3") == "SkylightBridge.SkylightAPIError code 3")
        #expect(DiagnosticsPrivacy.scrub("EXC_BAD_ACCESS") == "EXC_BAD_ACCESS")
    }

    @Test func pathsReduceToBundleSystemOrFileName() {
        let bundle = "/Applications/Skylight Bridge.app"
        #expect(DiagnosticsPrivacy.reducePath(bundle + "/Contents/MacOS/SkylightBridge", bundlePath: bundle)
            == "Skylight Bridge.app/Contents/MacOS/SkylightBridge")
        #expect(DiagnosticsPrivacy.reducePath("/System/Library/Frameworks/AppKit.framework/AppKit", bundlePath: bundle)
            == "/System/Library/Frameworks/AppKit.framework/AppKit")
        #expect(DiagnosticsPrivacy.reducePath("/Users/jane/Developer/skylight-bridge/Sources/App.swift", bundlePath: bundle)
            == "App.swift")
        #expect(DiagnosticsPrivacy.reducePath("/System/Library/../../Users/jane/x.dylib", bundlePath: bundle) == "x.dylib")
    }

    @Test func contextsKeepOnlyVersionsAndModel() {
        let kept = DiagnosticsPrivacy.filterContexts([
            "device": ["model": "Mac15,3", "name": "Jane's MacBook", "locale": "en_US", "arch": "arm64"],
            "culture": ["timezone": "America/New_York"],
            "app": ["app_version": "1.7.3", "device_app_hash": "abc", "app_start_time": "x"],
        ])
        let device = kept["device"].map { Array($0.keys).sorted() }
        let app = kept["app"].map { Array($0.keys).sorted() }
        #expect(device == ["arch", "model"])
        #expect(kept["culture"] == nil)
        #expect(app == ["app_version"])
    }

    @Test func contextsDropUserInfoAndFreeFormDictionaries() {
        let kept = DiagnosticsPrivacy.filterContexts([
            "user info": ["NSFilePath": "/Users/jane/Pictures/Beach.heic"],
            "SkylightCustom": ["list": "Groceries"],
            "os": ["name": "macOS", "version": "26.2", "rooted": false, "extra": "x"],
            "device": ["model": "Mac15,3", "memory_size": 34_359_738_368, "nested": ["name": "Jane"]],
        ])
        #expect(kept.keys.sorted() == ["device", "os"])
        let os = kept["os"].map { Array($0.keys).sorted() }
        let device = kept["device"].map { Array($0.keys).sorted() }
        #expect(os == ["name", "version"])
        #expect(device == ["memory_size", "model"])
    }

    @Test func rateLimiterAllowsOnePerHourAndTenPerRun() {
        var limiter = DiagnosticsRateLimiter()
        var results: [Bool] = []
        results.append(limiter.shouldSend(key: "a", now: 0))
        results.append(limiter.shouldSend(key: "a", now: 60))
        results.append(limiter.shouldSend(key: "a", now: 3_601))
        for index in 0..<8 { results.append(limiter.shouldSend(key: "k\(index)", now: 0)) }
        results.append(limiter.shouldSend(key: "another", now: 0))
        #expect(results == [true, false, true] + Array(repeating: true, count: 8) + [false])
    }

    @Test func rateLimiterBackwardsClockJumpResetsWindow() {
        var limiter = DiagnosticsRateLimiter()
        var results: [Bool] = []
        results.append(limiter.shouldSend(key: "a", now: 10_000))
        results.append(limiter.shouldSend(key: "a", now: 10_060))
        // Wall clock jumped backwards: send and rebase the window to 5_000
        // instead of suppressing until 13_600 on the old clock.
        results.append(limiter.shouldSend(key: "a", now: 5_000))
        results.append(limiter.shouldSend(key: "a", now: 8_599))
        results.append(limiter.shouldSend(key: "a", now: 8_600))
        #expect(results == [true, false, true, false, true])
    }

    @Test func breadcrumbLimiterFirstFirePerKeySucceeds() {
        var limiter = CrashReporting.BreadcrumbLimiter()
        var results: [Bool] = []
        results.append(limiter.shouldSend(key: "a", every: 60, now: 0))
        results.append(limiter.shouldSend(key: "b", every: 60, now: 0))
        #expect(results == [true, true])
    }

    @Test func breadcrumbLimiterSuppressesWithinIntervalAndFiresAtBoundary() {
        var limiter = CrashReporting.BreadcrumbLimiter()
        var results: [Bool] = []
        results.append(limiter.shouldSend(key: "a", every: 60, now: 0))
        results.append(limiter.shouldSend(key: "a", every: 60, now: 59))
        // now - last == every is not < every, so the boundary fires (and the
        // suppressed attempt at 59 did not move the window).
        results.append(limiter.shouldSend(key: "a", every: 60, now: 60))
        #expect(results == [true, false, true])
    }

    @Test func breadcrumbLimiterSuccessfulFireResetsWindow() {
        var limiter = CrashReporting.BreadcrumbLimiter()
        var results: [Bool] = []
        results.append(limiter.shouldSend(key: "a", every: 60, now: 0))
        results.append(limiter.shouldSend(key: "a", every: 60, now: 60))
        results.append(limiter.shouldSend(key: "a", every: 60, now: 119))
        results.append(limiter.shouldSend(key: "a", every: 60, now: 120))
        #expect(results == [true, true, false, true])
    }

    @Test func breadcrumbLimiterIntervalsArePerKey() {
        var limiter = CrashReporting.BreadcrumbLimiter()
        var results: [Bool] = []
        results.append(limiter.shouldSend(key: "a", every: 3_600, now: 0))
        results.append(limiter.shouldSend(key: "b", every: 60, now: 0))
        results.append(limiter.shouldSend(key: "b", every: 60, now: 60))
        results.append(limiter.shouldSend(key: "a", every: 3_600, now: 60))
        results.append(limiter.shouldSend(key: "a", every: 3_600, now: 3_599))
        results.append(limiter.shouldSend(key: "a", every: 3_600, now: 3_600))
        #expect(results == [true, true, true, false, false, true])
    }

    @Test func breadcrumbLimiterNonPositiveIntervalAlwaysSendsAndRecordsNothing() {
        var limiter = CrashReporting.BreadcrumbLimiter()
        var results: [Bool] = []
        results.append(limiter.shouldSend(key: "a", every: 0, now: 0))
        results.append(limiter.shouldSend(key: "a", every: 0, now: 0))
        results.append(limiter.shouldSend(key: "a", every: -60, now: 0))
        // The non-positive calls recorded nothing, so the first positive
        // call still fires as a first fire and starts its window here.
        results.append(limiter.shouldSend(key: "a", every: 60, now: 0))
        results.append(limiter.shouldSend(key: "a", every: 60, now: 59))
        results.append(limiter.shouldSend(key: "a", every: 0, now: 59))
        results.append(limiter.shouldSend(key: "a", every: 60, now: 60))
        #expect(results == [true, true, true, true, false, true, true])
    }

    @Test func breadcrumbLimiterBackwardsClockJumpResetsWindow() {
        var limiter = CrashReporting.BreadcrumbLimiter()
        var results: [Bool] = []
        results.append(limiter.shouldSend(key: "a", every: 60, now: 100))
        results.append(limiter.shouldSend(key: "a", every: 60, now: 110))
        // Wall clock jumped backwards: emit and rebase the window to 50
        // instead of suppressing until 160 on the old clock.
        results.append(limiter.shouldSend(key: "a", every: 60, now: 50))
        results.append(limiter.shouldSend(key: "a", every: 60, now: 109))
        results.append(limiter.shouldSend(key: "a", every: 60, now: 110))
        #expect(results == [true, false, true, false, true])
    }

    @Test func offlineAndCancelledRequestsAreNotReported() {
        #expect(DiagnosticsPrivacy.isExpectedNetworkCondition(URLError(.notConnectedToInternet)))
        #expect(DiagnosticsPrivacy.isExpectedNetworkCondition(CancellationError()))
        #expect(!DiagnosticsPrivacy.isExpectedNetworkCondition(URLError(.badServerResponse)))
    }

    @Test func eventScrubRemovesFreeTextFromCrashReports() {
        let event = Event(level: .fatal)
        event.message = SentryMessage(formatted: "Photo Beach.heic failed")
        event.tags = ["list": "Groceries"]
        event.extra = ["email": "jane@example.com"]
        event.user = User(userId: "jane")
        event.serverName = "Janes-MacBook-Pro"
        event.context = ["device": ["name": "Jane's MacBook", "model": "Mac15,3"], "culture": ["locale": "en_US"]]
        let exception = Exception(value: "Could not open /Users/jane/Pictures/Beach.heic", type: "NSInvalidArgumentException")
        let frame = Frame()
        frame.fileName = "/Users/jane/Developer/skylight-bridge/Sources/AppStore.swift"
        frame.vars = ["title": "Groceries"]
        let stack = SentryStacktrace(frames: [frame], registers: ["x0": "0x6a616e65"])
        exception.stacktrace = stack
        event.exceptions = [exception]
        let thread = SentryThread(threadId: 1)
        thread.name = "Sync Groceries"
        event.threads = [thread]
        let crumb = Breadcrumb(level: .info, category: "ui.click")
        crumb.message = "Groceries"
        let own = Breadcrumb(level: .info, category: "sync")
        own.message = "Sync finished"
        own.setData(value: 2, key: "applied")
        own.setData(value: "Groceries", key: "list")
        event.breadcrumbs = [crumb, own]

        let scrubbed = CrashReporting.scrub(event)
        #expect(scrubbed.message == nil)
        #expect(scrubbed.tags == nil)
        #expect(scrubbed.extra == nil)
        #expect(scrubbed.user == nil)
        #expect(scrubbed.serverName == nil)
        let context = scrubbed.context ?? [:]
        #expect(context["culture"] == nil)
        #expect(context["device"]?["name"] == nil)
        #expect(context["device"]?["model"] as? String == "Mac15,3")
        #expect(scrubbed.exceptions?.first?.value == nil)
        #expect(scrubbed.exceptions?.first?.type == "NSInvalidArgumentException")
        #expect(scrubbed.exceptions?.first?.stacktrace?.frames.first?.fileName == "AppStore.swift")
        #expect(scrubbed.exceptions?.first?.stacktrace?.frames.first?.vars == nil)
        let registers = scrubbed.exceptions?.first?.stacktrace?.registers ?? ["x": "y"]
        #expect(registers.isEmpty)
        #expect(scrubbed.threads?.first?.name == nil)
        #expect(scrubbed.breadcrumbs?.count == 1)
        let crumbKeys = scrubbed.breadcrumbs?.first?.data.map { Array($0.keys).sorted() }
        #expect(crumbKeys == ["applied"])
    }

    @Test func ownReportsKeepTheirFixedMessageAndAllowedTags() {
        let event = Event(level: .error)
        event.message = SentryMessage(formatted: "Sync failed")
        event.fingerprint = [CrashReporting.ownEventFingerprintHead, "sync", "jane@example.com"]
        event.tags = ["area": "sync", "error_code": "3", "list": "Groceries"]
        let scrubbed = CrashReporting.scrub(event)
        #expect(scrubbed.message?.formatted == "Sync failed")
        #expect(scrubbed.tags == ["area": "sync", "error_code": "3"])
        let fingerprint = scrubbed.fingerprint ?? []
        #expect(!fingerprint.joined().contains("jane@example.com"))
    }

    // Regression pin for AppStore.syncFailureBreadcrumbMessage: no
    // SyncCoordinatorError payload (titles, IDs, sizes) may reach the Sentry
    // breadcrumb. New enum cases fail loudly two ways: the production switch
    // has no default, so the build breaks until the case is mapped to a fixed
    // template; and the count assertion below fails until this enumeration
    // gains the new case with its expected template.
    @Test
    @MainActor
    func syncFailureBreadcrumbMessagesNeverLeakPayloads() {
        let sentinelUUID = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!
        let cases: [(name: String, error: SyncCoordinatorError, expected: String, payloads: [String])] = [
            ("missingFrameID", .missingFrameID, "Sync failed: missing frame", []),
            ("missingPhotoCollection", .missingPhotoCollection(sentinelUUID), "Sync failed: photos", [sentinelUUID.uuidString]),
            ("missingPhotoDestination", .missingPhotoDestination(sentinelUUID), "Sync failed: photos", [sentinelUUID.uuidString]),
            ("invalidPhotoDestination", .invalidPhotoDestination(sentinelUUID), "Sync failed: photos", [sentinelUUID.uuidString]),
            ("ambiguousPhotoDestination", .ambiguousPhotoDestination("SENTINEL-TITLE-XYZ"), "Sync failed: photos", ["SENTINEL-TITLE-XYZ"]),
            ("missingNotesFolder", .missingNotesFolder(.meals), "Sync failed: recipes/meals", []),
            ("invalidUploadURL", .invalidUploadURL, "Sync failed: photos", []),
            ("missingUploadMessageID", .missingUploadMessageID, "Sync failed: photos", []),
            ("convertedImageTooLarge", .convertedImageTooLarge(assetID: "SENTINEL-ASSET-XYZ", bytes: 987_654_321), "Sync failed: photos", ["SENTINEL-ASSET-XYZ", "987654321"]),
            ("photoCollectionTooLarge", .photoCollectionTooLarge(count: 987_654_321, maximum: 123_456_789), "Sync failed: photos", ["987654321", "123456789"]),
            ("photoProcessingTimedOut", .photoProcessingTimedOut("SENTINEL-MESSAGE-XYZ"), "Sync failed: photos", ["SENTINEL-MESSAGE-XYZ"]),
            ("photoProcessingFailed", .photoProcessingFailed(messageID: "SENTINEL-MESSAGE-XYZ", status: "SENTINEL-STATUS-XYZ"), "Sync failed: photos", ["SENTINEL-MESSAGE-XYZ", "SENTINEL-STATUS-XYZ"]),
            ("missingRenderedPhoto", .missingRenderedPhoto("SENTINEL-ASSET-XYZ"), "Sync failed: photos", ["SENTINEL-ASSET-XYZ"]),
            ("unsupportedMealDay", .unsupportedMealDay("SENTINEL-DAY-XYZ"), "Sync failed: recipes/meals", ["SENTINEL-DAY-XYZ"]),
            ("invalidMealReference", .invalidMealReference("SENTINEL-REFERENCE-XYZ"), "Sync failed: recipes/meals", ["SENTINEL-REFERENCE-XYZ"]),
            ("missingReminderDestination", .missingReminderDestination(sentinelUUID), "Sync failed: reminders", [sentinelUUID.uuidString]),
            ("invalidReminderDestination", .invalidReminderDestination(sentinelUUID), "Sync failed: reminders", [sentinelUUID.uuidString]),
            ("ambiguousReminderDestination", .ambiguousReminderDestination("SENTINEL-TITLE-XYZ"), "Sync failed: reminders", ["SENTINEL-TITLE-XYZ"]),
            ("missingMealCategory", .missingMealCategory(.recipes), "Sync failed: recipes/meals", []),
            ("invalidMealCategory", .invalidMealCategory(.meals), "Sync failed: recipes/meals", []),
            ("missingChoreReminderSource", .missingChoreReminderSource, "Sync failed: chores", []),
            ("missingChoreList", .missingChoreList("SENTINEL-TITLE-XYZ"), "Sync failed: chores", ["SENTINEL-TITLE-XYZ"]),
            ("sharedChoreList", .sharedChoreList("SENTINEL-TITLE-XYZ"), "Sync failed: chores", ["SENTINEL-TITLE-XYZ"]),
        ]
        #expect(cases.count == 23, "SyncCoordinatorError case count changed: \(cases.count); add the new case above with its fixed template")
        for entry in cases {
            let message = "\(AppStore.syncFailureBreadcrumbMessage(for: entry.error))"
            #expect(message == entry.expected, "\(entry.name): got \(message)")
            for payload in entry.payloads {
                #expect(!message.contains(payload), "\(entry.name) leaked payload \(payload): \(message)")
            }
        }
    }

    @Test
    @MainActor
    func syncFailureBreadcrumbMessageFallsBackForOtherErrors() {
        let error = NSError(domain: "test", code: 1, userInfo: [NSLocalizedDescriptionKey: "SENTINEL-OTHER-ERROR-XYZ"])
        let message = "\(AppStore.syncFailureBreadcrumbMessage(for: error))"
        #expect(message == "Sync failed")
        #expect(!message.contains("SENTINEL-OTHER-ERROR-XYZ"))
    }

    // Post-apply refresh/persist failures must not be labeled "Sync failed":
    // the coordinator already landed its changes. The after-apply and
    // after-preview messages are fixed literals, so no error payload (title,
    // localized text) may appear in the breadcrumb, report, or status text.
    // Before-apply delegates to the pinned templates above; its status text
    // keeps the pre-existing local-only localized description.
    @Test
    @MainActor
    func syncFailurePhaseMessagesLabelPostApplyFailuresDistinctly() {
        let coordinatorError = SyncCoordinatorError.ambiguousPhotoDestination("SENTINEL-TITLE-XYZ")
        let otherError = NSError(domain: "test", code: 1, userInfo: [NSLocalizedDescriptionKey: "SENTINEL-OTHER-ERROR-XYZ"])
        for error in [coordinatorError, otherError] as [any Error] {
            let appliedBreadcrumb = "\(AppStore.syncFailureBreadcrumbMessage(for: error, phase: .afterApply))"
            #expect(appliedBreadcrumb == "Sync applied, refresh failed")
            #expect("\(AppStore.syncFailureReportMessage(phase: .afterApply))" == "Sync applied, refresh failed")
            let appliedStatus = AppStore.syncFailureStatusMessage(for: error, phase: .afterApply)
            #expect(appliedStatus == "Sync applied, refresh failed.")

            let previewBreadcrumb = "\(AppStore.syncFailureBreadcrumbMessage(for: error, phase: .afterPreview))"
            #expect(previewBreadcrumb == "Sync preview finished, refresh failed")
            #expect("\(AppStore.syncFailureReportMessage(phase: .afterPreview))" == "Sync preview finished, refresh failed")
            let previewStatus = AppStore.syncFailureStatusMessage(for: error, phase: .afterPreview)
            #expect(previewStatus == "Sync preview finished, refresh failed.")

            for message in [appliedBreadcrumb, previewBreadcrumb, appliedStatus, previewStatus] {
                #expect(!message.contains("SENTINEL-TITLE-XYZ"), "\(message) leaked payload")
                #expect(!message.contains("SENTINEL-OTHER-ERROR-XYZ"), "\(message) leaked payload")
            }
        }

        #expect("\(AppStore.syncFailureBreadcrumbMessage(for: coordinatorError, phase: .beforeApply))" == "Sync failed: photos")
        #expect("\(AppStore.syncFailureBreadcrumbMessage(for: otherError, phase: .beforeApply))" == "Sync failed")
        #expect("\(AppStore.syncFailureReportMessage(phase: .beforeApply))" == "Sync failed")
        #expect(AppStore.syncFailureStatusMessage(for: SyncCoordinatorError.missingFrameID, phase: .beforeApply).hasPrefix("Sync failed: "))
    }

    @Test
    @MainActor
    func processLockErrorSkipsReportingOnlyForAnotherSyncRunning() {
        #expect(!AppStore.shouldReportProcessLockError(ProcessSyncLockError.anotherSyncIsRunning))
        #expect(AppStore.shouldReportProcessLockError(ProcessSyncLockError.couldNotCreateLock))
        #expect(AppStore.shouldReportProcessLockError(NSError(domain: "test", code: 1)))
    }
}
