import Foundation

enum SharedCloudKitFailure {
    static func isProductionSchemaConfigurationError(_ error: any Error) -> Bool {
        let description = error.localizedDescription
        let cannotCreateType = description.localizedCaseInsensitiveContains("cannot create new type") &&
            description.localizedCaseInsensitiveContains("production schema")
        let recordTypeMissing = description.localizedCaseInsensitiveContains("did not find record type")
        return cannotCreateType || recordTypeMissing
    }

    static func activityMessage(for error: any Error, savedLocally: Bool) -> String {
        if isProductionSchemaConfigurationError(error) {
            let prefix = savedLocally ? "Saved on this Mac. " : ""
            return prefix + "iCloud sharing needs its schema deployed to production before it can sync."
        }
        let prefix = savedLocally
            ? "Saved on this Mac. iCloud sharing will retry when available: "
            : "iCloud sharing is unavailable: "
        return prefix + error.localizedDescription
    }
}
