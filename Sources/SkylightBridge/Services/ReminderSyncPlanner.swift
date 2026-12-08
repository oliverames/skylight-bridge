import Foundation

struct ReminderAdoptionPair: Equatable, Sendable {
    let appleID: String
    let skylightID: String
}

enum ReminderSyncPlanner {
    static func adoptionPairs(
        apple: [ReminderSnapshot],
        skylight: [SkylightListItemSnapshot],
        links: [ReminderSyncLink]
    ) -> [ReminderAdoptionPair] {
        let linkedAppleIDs = Set(links.map(\.appleID))
        let linkedSkylightIDs = Set(links.map(\.skylightID))

        var candidatesByKey: [String: [SkylightListItemSnapshot]] = [:]
        for item in skylight where !linkedSkylightIDs.contains(item.id) {
            candidatesByKey[matchKey(title: item.title, isCompleted: item.isCompleted), default: []]
                .append(item)
        }
        for key in candidatesByKey.keys {
            candidatesByKey[key]?.sort { $0.id < $1.id }
        }

        var pairs: [ReminderAdoptionPair] = []
        let unlinkedApple = apple
            .filter { !linkedAppleIDs.contains($0.id) }
            .sorted { $0.id < $1.id }
        for reminder in unlinkedApple {
            let key = matchKey(title: reminder.title, isCompleted: reminder.isCompleted)
            guard var candidates = candidatesByKey[key], !candidates.isEmpty else { continue }
            pairs.append(
                ReminderAdoptionPair(appleID: reminder.id, skylightID: candidates.removeFirst().id)
            )
            candidatesByKey[key] = candidates
        }
        return pairs
    }

   private static func matchKey(title: String, isCompleted: Bool) -> String {
       "\(title.trimmed.lowercased())\u{0}\(isCompleted)"
   }

    static func titleOnlyAdoptionPairs(
        apple: [ReminderSnapshot],
        skylight: [SkylightListItemSnapshot],
        primaryPairs: [ReminderAdoptionPair],
        links: [ReminderSyncLink]
    ) -> [ReminderAdoptionPair] {
        let consumedAppleIDs = Set(primaryPairs.map(\.appleID)).union(links.map(\.appleID))
        let consumedSkylightIDs = Set(primaryPairs.map(\.skylightID)).union(links.map(\.skylightID))

        var candidatesByTitle: [String: [SkylightListItemSnapshot]] = [:]
        for item in skylight where !consumedSkylightIDs.contains(item.id) {
            candidatesByTitle[titleKey(item.title), default: []].append(item)
        }
        for key in candidatesByTitle.keys {
            candidatesByTitle[key]?.sort { $0.id < $1.id }
        }

        var pairs: [ReminderAdoptionPair] = []
        let unlinkedApple = apple
            .filter { !consumedAppleIDs.contains($0.id) }
            .sorted { $0.id < $1.id }
        for reminder in unlinkedApple {
            let key = titleKey(reminder.title)
            guard var candidates = candidatesByTitle[key], !candidates.isEmpty else { continue }
            pairs.append(
                ReminderAdoptionPair(appleID: reminder.id, skylightID: candidates.removeFirst().id)
            )
            candidatesByTitle[key] = candidates
        }
        return pairs
    }

    private static func titleKey(_ title: String) -> String {
        title.trimmed.lowercased()
    }

    static func plan(
        apple: [ReminderSnapshot],
        skylight: [SkylightListItemSnapshot],
        links: [ReminderSyncLink],
        direction: ReminderSyncDirection,
        conflictPolicy: SyncConflictPolicy
    ) -> [ReminderSyncAction] {
        let appleByID = apple.indexedByID
        let skylightByID = skylight.indexedByID
        let linkedAppleIDs = Set(links.map(\.appleID))
        let linkedSkylightIDs = Set(links.map(\.skylightID))

        var actions = linkedActions(
            links: links.filter { $0.remoteSuppressedAt == nil },
            appleByID: appleByID,
            skylightByID: skylightByID,
            direction: direction,
            conflictPolicy: conflictPolicy
        )

        if direction != .skylightToApple {
            actions += appleByID.values
                .filter { !linkedAppleIDs.contains($0.id) }
                .map { .createRemote(appleID: $0.id) }
        }

        if direction != .appleToSkylight {
            actions += skylightByID.values
                .filter { !linkedSkylightIDs.contains($0.id) }
                .map { .createApple(remoteID: $0.id) }
        }

        return actions.sorted { $0.sortKey < $1.sortKey }
    }

    private static func linkedActions(
        links: [ReminderSyncLink],
        appleByID: [String: ReminderSnapshot],
        skylightByID: [String: SkylightListItemSnapshot],
        direction: ReminderSyncDirection,
        conflictPolicy: SyncConflictPolicy
    ) -> [ReminderSyncAction] {
        links.compactMap { link in
            let appleItem = appleByID[link.appleID]
            let skylightItem = skylightByID[link.skylightID]

            switch (appleItem, skylightItem) {
            case let (.some(appleItem), .some(skylightItem)):
                return updateAction(
                    apple: appleItem,
                    skylight: skylightItem,
                    link: link,
                    direction: direction,
                    conflictPolicy: conflictPolicy
                )
            case (.some, .none) where direction == .appleToSkylight:
                return .createRemote(appleID: link.appleID)
            case (.none, .some) where direction == .appleToSkylight:
                return .deleteRemote(remoteID: link.skylightID)
            case (.none, .some) where direction == .skylightToApple:
                return .createApple(remoteID: link.skylightID)
            case (.some, .none) where direction == .skylightToApple:
                return .deleteApple(appleID: link.appleID)
            case (.some, .none) where direction == .twoWay:
                return .deleteApple(appleID: link.appleID)
            case (.none, .some) where direction == .twoWay:
                return .deleteRemote(remoteID: link.skylightID)
            default:
                return nil
            }
        }
    }

    private static func updateAction(
        apple: ReminderSnapshot,
        skylight: SkylightListItemSnapshot,
        link: ReminderSyncLink,
        direction: ReminderSyncDirection,
        conflictPolicy: SyncConflictPolicy
    ) -> ReminderSyncAction? {
        let appleChanged = apple.modifiedAt.isMeaningfullyAfter(link.lastAppleModifiedAt)
        let skylightChanged = skylight.modifiedAt.isMeaningfullyAfter(link.lastSkylightModifiedAt)

        switch direction {
        case .appleToSkylight:
            return appleChanged
                ? .updateRemote(appleID: apple.id, remoteID: skylight.id)
                : nil
        case .skylightToApple:
            return skylightChanged
                ? .updateApple(appleID: apple.id, remoteID: skylight.id)
                : nil
        case .twoWay:
            return twoWayUpdateAction(
                apple: apple,
                skylight: skylight,
                link: link,
                appleChanged: appleChanged,
                skylightChanged: skylightChanged,
                conflictPolicy: conflictPolicy
            )
        }
    }

    private static func twoWayUpdateAction(
        apple: ReminderSnapshot,
        skylight: SkylightListItemSnapshot,
        link: ReminderSyncLink,
        appleChanged: Bool,
        skylightChanged: Bool,
        conflictPolicy: SyncConflictPolicy
    ) -> ReminderSyncAction? {
        switch (appleChanged, skylightChanged) {
        case (false, false):
            return nil
        case (true, false):
            return .updateRemote(appleID: apple.id, remoteID: skylight.id)
        case (false, true):
            return .updateApple(appleID: apple.id, remoteID: skylight.id)
        case (true, true):
            return bothChangedAction(
                apple: apple,
                skylight: skylight,
                link: link,
                conflictPolicy: conflictPolicy
            )
        }
    }

    private static func bothChangedAction(
        apple: ReminderSnapshot,
        skylight: SkylightListItemSnapshot,
        link: ReminderSyncLink,
        conflictPolicy: SyncConflictPolicy
    ) -> ReminderSyncAction? {
        guard let baselineTitle = link.baselineTitle,
              let baselineCompleted = link.baselineCompleted else {
            return wholeRecordWinner(apple: apple, skylight: skylight, conflictPolicy: conflictPolicy)
        }

        let mergedTitle = mergedField(
            baseline: baselineTitle,
            apple: apple.title,
            skylight: skylight.title,
            appleIsNewer: apple.modifiedAt >= skylight.modifiedAt,
            conflictPolicy: conflictPolicy
        )
        let mergedCompleted = mergedField(
            baseline: baselineCompleted,
            apple: apple.isCompleted,
            skylight: skylight.isCompleted,
            appleIsNewer: apple.modifiedAt >= skylight.modifiedAt,
            conflictPolicy: conflictPolicy
        )

        let matchesApple = mergedTitle == apple.title && mergedCompleted == apple.isCompleted
        let matchesSkylight = mergedTitle == skylight.title && mergedCompleted == skylight.isCompleted
        if matchesApple, matchesSkylight {
            return nil
        }
        if matchesApple {
            return .updateRemote(appleID: apple.id, remoteID: skylight.id)
        }
        if matchesSkylight {
            return .updateApple(appleID: apple.id, remoteID: skylight.id)
        }
        return .merge(
            appleID: apple.id,
            remoteID: skylight.id,
            title: mergedTitle,
            isCompleted: mergedCompleted
        )
    }

    private static func mergedField<Value: Equatable>(
        baseline: Value,
        apple: Value,
        skylight: Value,
        appleIsNewer: Bool,
        conflictPolicy: SyncConflictPolicy
    ) -> Value {
        let appleChanged = apple != baseline
        let skylightChanged = skylight != baseline
        switch (appleChanged, skylightChanged) {
        case (false, false):
            return baseline
        case (true, false):
            return apple
        case (false, true):
            return skylight
        case (true, true):
            switch conflictPolicy {
            case .appleWins:
                return apple
            case .skylightWins:
                return skylight
            case .newestWins:
                return appleIsNewer ? apple : skylight
            }
        }
    }

    private static func wholeRecordWinner(
        apple: ReminderSnapshot,
        skylight: SkylightListItemSnapshot,
        conflictPolicy: SyncConflictPolicy
    ) -> ReminderSyncAction {
        switch conflictPolicy {
        case .appleWins:
            return .updateRemote(appleID: apple.id, remoteID: skylight.id)
        case .skylightWins:
            return .updateApple(appleID: apple.id, remoteID: skylight.id)
        case .newestWins:
            if skylight.modifiedAt > apple.modifiedAt {
                return .updateApple(appleID: apple.id, remoteID: skylight.id)
            }
            return .updateRemote(appleID: apple.id, remoteID: skylight.id)
        }
    }
}

extension Date {
    // The 1970↔2001 epoch conversion loses sub-microsecond bits, so a strict `>` reports phantom edits.
    func isMeaningfullyAfter(_ other: Date) -> Bool {
        timeIntervalSince(other) > 0.001
    }
}

private extension Array where Element == ReminderSnapshot {
    var indexedByID: [String: ReminderSnapshot] {
        reduce(into: [:]) { result, reminder in
            result[reminder.id] = reminder
        }
    }
}

private extension Array where Element == SkylightListItemSnapshot {
    var indexedByID: [String: SkylightListItemSnapshot] {
        reduce(into: [:]) { result, item in
            result[item.id] = item
        }
    }
}

private extension ReminderSyncAction {
    var sortKey: String {
        switch self {
        case let .createRemote(appleID):
            "0:\(appleID)"
        case let .createApple(remoteID):
            "1:\(remoteID)"
        case let .updateRemote(appleID, remoteID):
            "2:\(appleID):\(remoteID)"
        case let .updateApple(appleID, remoteID):
            "3:\(appleID):\(remoteID)"
        case let .merge(appleID, remoteID, _, _):
            "4:\(appleID):\(remoteID)"
        case let .deleteRemote(remoteID):
            "5:\(remoteID)"
        case let .deleteApple(appleID):
            "6:\(appleID)"
        }
    }
}
