import Foundation

enum SystemSecurityDiagnostics {
    private static let amfiDisablingArgumentNames: Set<String> = [
        "amfi",
        "amfi_get_out_of_my_way",
        "amfi_allow_any_signature",
        "amfi_unrestrict_task_for_pid",
        "cs_enforcement_disable"
    ]

    static func amfiDisablingBootArguments(in bootArguments: String) -> [String] {
        bootArguments
            .split(whereSeparator: \.isWhitespace)
            .map(String.init)
            .filter { token in
                let name = token.split(separator: "=", maxSplits: 1)[0]
                return amfiDisablingArgumentNames.contains(String(name))
            }
    }

    static func currentBootArguments() -> String {
        var size = 0
        guard sysctlbyname("kern.bootargs", nil, &size, nil, 0) == 0, size > 0 else {
            return ""
        }
        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctlbyname("kern.bootargs", &buffer, &size, nil, 0) == 0 else {
            return ""
        }
        return String(decoding: buffer.prefix(while: { $0 != 0 }), as: UTF8.self)
    }

    static func blockedConsentPromptExplanation(
        bootArguments: String? = nil
    ) -> String? {
        let offenders = amfiDisablingBootArguments(
            in: bootArguments ?? currentBootArguments()
        )
        guard !offenders.isEmpty else { return nil }
        let list = offenders.joined(separator: ", ")
        return "macOS did not show a permission prompt. A boot argument on this "
            + "Mac disables Apple Mobile File Integrity (\(list)), and macOS "
            + "suppresses privacy consent dialogs for non-Apple apps while it is "
            + "disabled. Remove that boot argument and restart the Mac to restore "
            + "prompts, or grant Skylight Bridge access another way."
    }

    static func permissionGrantScript(
        bundleIdentifier: String = Bundle.main.bundleIdentifier ?? "",
        bundlePath: String = Bundle.main.bundleURL.path
    ) -> String {
        let appLiteral = shellSingleQuoted(bundlePath)
        let bundleIdentifierSQL = bundleIdentifier.replacingOccurrences(of: "'", with: "''")
        let bundleIdentifierLiteral = shellSingleQuoted(bundleIdentifierSQL)
        return """
        #!/bin/bash
        # Grant Skylight Bridge its Apple privacy permissions on a Mac where a
        # boot argument disables Apple Mobile File Integrity and macOS therefore
        # suppresses consent dialogs. This edits your own privacy database, so it
        # only works while System Integrity Protection is disabled. Review before
        # running.
        set -e
        APP=\(appLiteral)
        BUNDLE_ID_SQL=\(bundleIdentifierLiteral)
        DB="$HOME/Library/Application Support/com.apple.TCC/TCC.db"

        requirement() { codesign -d -r- "$1" 2>&1 | sed -n 's/^designated => //p'; }
        blob() { printf '%s' "$1" | csreq -r- -b "$2" && xxd -p "$2" | tr -d '\\n'; }

        # A private directory, not fixed /tmp names another account could
        # pre-create as symlinks for csreq to write through.
        WORK=$(mktemp -d)
        trap 'rm -rf "$WORK"' EXIT

        CHEX=$(blob "$(requirement "$APP")" "$WORK/client.csreq")
        NHEX=$(blob "$(requirement /System/Applications/Notes.app)" "$WORK/notes.csreq")

        for SVC in kTCCServiceReminders kTCCServicePhotos; do
          sqlite3 "$DB" "INSERT OR REPLACE INTO access \\
        (service,client,client_type,auth_value,auth_reason,auth_version,csreq,flags,last_modified) \\
        VALUES('$SVC','$BUNDLE_ID_SQL',0,2,2,1,X'$CHEX',0,strftime('%s','now'));"
        done

        sqlite3 "$DB" "INSERT OR REPLACE INTO access \\
        (service,client,client_type,auth_value,auth_reason,auth_version,csreq,\\
        indirect_object_identifier_type,indirect_object_identifier,indirect_object_code_identity,flags,last_modified) \\
        VALUES('kTCCServiceAppleEvents','$BUNDLE_ID_SQL',0,2,2,1,X'$CHEX',\\
        0,'com.apple.Notes',X'$NHEX',0,strftime('%s','now'));"

        killall tccd
        echo "Done. Reopen Skylight Bridge and click Refresh."
        """
    }

    private static func shellSingleQuoted(_ value: String) -> String {
        "'\(value.replacingOccurrences(of: "'", with: "'\\''"))'"
    }

    static func writePermissionGrantScript(
        to directory: URL? = nil,
        fileManager: FileManager = .default
    ) throws -> URL {
        let root = try directory ?? fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        ).appendingPathComponent("SkylightBridge", isDirectory: true)
        try fileManager.createDirectory(at: root, withIntermediateDirectories: true)

        let scriptURL = root.appendingPathComponent("grant-skylight-bridge-access.sh")
        try Data(permissionGrantScript().utf8).write(to: scriptURL, options: .atomic)
        try fileManager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: scriptURL.path)
        return scriptURL
    }

    static func permissionGrantCommand(forScriptAt scriptURL: URL) -> String {
        "bash \(shellSingleQuoted(scriptURL.path))"
    }
}
