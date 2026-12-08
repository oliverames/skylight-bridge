import Foundation

struct PhotoSyncRecord: Identifiable, Codable, Sendable, Hashable {
    var id: String { "\(mappingID.uuidString):\(frameID):\(appleAssetID)" }
    let mappingID: UUID
    var frameID = ""
    var destinationAlbumID = ""
    let appleAssetID: String
    var renderedHash: String
    var skylightMessageID: String
    var skylightAlbumIDs: Set<String>
    var lastSyncedAt: Date
    var lastSyncedCaption: String?
    var sourceFingerprint: String?

    init(
        mappingID: UUID,
        frameID: String = "",
        destinationAlbumID: String = "",
        appleAssetID: String,
        renderedHash: String,
        skylightMessageID: String,
        skylightAlbumIDs: Set<String>,
        lastSyncedAt: Date,
        lastSyncedCaption: String? = nil,
        sourceFingerprint: String? = nil
    ) {
        self.mappingID = mappingID
        self.frameID = frameID
        self.destinationAlbumID = destinationAlbumID
        self.appleAssetID = appleAssetID
        self.renderedHash = renderedHash
        self.skylightMessageID = skylightMessageID
        self.skylightAlbumIDs = skylightAlbumIDs
        self.lastSyncedAt = lastSyncedAt
        self.lastSyncedCaption = lastSyncedCaption
        self.sourceFingerprint = sourceFingerprint
    }

    // Synthesized decoding throws on a missing key; decode per field so older state files stay readable.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        mappingID = try container.decode(UUID.self, forKey: .mappingID)
        frameID = try container.decodeIfPresent(String.self, forKey: .frameID) ?? ""
        destinationAlbumID = try container.decodeIfPresent(String.self, forKey: .destinationAlbumID) ?? ""
        appleAssetID = try container.decode(String.self, forKey: .appleAssetID)
        renderedHash = try container.decodeIfPresent(String.self, forKey: .renderedHash) ?? ""
        skylightMessageID = try container.decodeIfPresent(String.self, forKey: .skylightMessageID) ?? ""
        skylightAlbumIDs = try container.decodeIfPresent(Set<String>.self, forKey: .skylightAlbumIDs) ?? []
        lastSyncedAt = try container.decodeIfPresent(Date.self, forKey: .lastSyncedAt) ?? .distantPast
        lastSyncedCaption = try container.decodeIfPresent(String.self, forKey: .lastSyncedCaption)
        sourceFingerprint = try container.decodeIfPresent(String.self, forKey: .sourceFingerprint)
    }
}

struct PendingPhotoCleanup: Identifiable, Codable, Sendable, Hashable {
    var id: String {
        "\(mappingID.uuidString):\(frameID):\(appleAssetID):\(skylightMessageID)"
    }

    let mappingID: UUID
    var frameID: String
    let appleAssetID: String
    let skylightMessageID: String
    var skylightAlbumIDs: Set<String>
}

struct ReminderSyncRecord: Identifiable, Codable, Sendable, Hashable {
    var id: String { "\(mappingID.uuidString):\(frameID):\(appleReminderID)" }
    let mappingID: UUID
    var frameID = ""
    var skylightListID = ""
    var appleReminderID: String
    var selectionSourceReminderID: String?
    var appleExternalID: String?
    var skylightItemID: String
    var lastAppleModifiedAt: Date
    var lastSkylightModifiedAt: Date
    var contentFingerprint: String
    var lastSyncedTitle: String?
    var lastSyncedCompleted: Bool?
    var remoteSuppressedAt: Date?

    init(
        mappingID: UUID,
        frameID: String = "",
        skylightListID: String = "",
        appleReminderID: String,
        selectionSourceReminderID: String? = nil,
        appleExternalID: String? = nil,
        skylightItemID: String,
        lastAppleModifiedAt: Date,
        lastSkylightModifiedAt: Date,
        contentFingerprint: String,
        lastSyncedTitle: String? = nil,
        lastSyncedCompleted: Bool? = nil,
        remoteSuppressedAt: Date? = nil
    ) {
        self.mappingID = mappingID
        self.frameID = frameID
        self.skylightListID = skylightListID
        self.appleReminderID = appleReminderID
        self.selectionSourceReminderID = selectionSourceReminderID
        self.appleExternalID = appleExternalID
        self.skylightItemID = skylightItemID
        self.lastAppleModifiedAt = lastAppleModifiedAt
        self.lastSkylightModifiedAt = lastSkylightModifiedAt
        self.contentFingerprint = contentFingerprint
        self.lastSyncedTitle = lastSyncedTitle
        self.lastSyncedCompleted = lastSyncedCompleted
        self.remoteSuppressedAt = remoteSuppressedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        mappingID = try container.decode(UUID.self, forKey: .mappingID)
        frameID = try container.decodeIfPresent(String.self, forKey: .frameID) ?? ""
        skylightListID = try container.decodeIfPresent(String.self, forKey: .skylightListID) ?? ""
        appleReminderID = try container.decode(String.self, forKey: .appleReminderID)
        selectionSourceReminderID = try container.decodeIfPresent(
            String.self,
            forKey: .selectionSourceReminderID
        )
        appleExternalID = try container.decodeIfPresent(String.self, forKey: .appleExternalID)
        skylightItemID = try container.decodeIfPresent(String.self, forKey: .skylightItemID) ?? ""
        lastAppleModifiedAt = try container.decodeIfPresent(Date.self, forKey: .lastAppleModifiedAt) ?? .distantPast
        lastSkylightModifiedAt = try container.decodeIfPresent(Date.self, forKey: .lastSkylightModifiedAt) ?? .distantPast
        contentFingerprint = try container.decodeIfPresent(String.self, forKey: .contentFingerprint) ?? ""
        lastSyncedTitle = try container.decodeIfPresent(String.self, forKey: .lastSyncedTitle)
        lastSyncedCompleted = try container.decodeIfPresent(Bool.self, forKey: .lastSyncedCompleted)
        remoteSuppressedAt = try container.decodeIfPresent(Date.self, forKey: .remoteSuppressedAt)
    }
}

struct ReminderListSyncRecord: Identifiable, Codable, Sendable, Hashable {
    var id: String { "\(mappingID.uuidString):\(appleListID):\(skylightListID)" }
    let mappingID: UUID
    var frameID: String
    var appleListID: String
    var skylightListID: String
    var lastSyncedAppleTitle: String
    var lastSyncedSkylightTitle: String
    var lastSyncedAppleColor: String?
    var lastSyncedSkylightColor: String?
    var destinationIntentID: UUID?

    init(
        mappingID: UUID,
        frameID: String,
        appleListID: String,
        skylightListID: String,
        lastSyncedAppleTitle: String,
        lastSyncedSkylightTitle: String,
        lastSyncedAppleColor: String? = nil,
        lastSyncedSkylightColor: String? = nil,
        destinationIntentID: UUID? = nil
    ) {
        self.mappingID = mappingID
        self.frameID = frameID
        self.appleListID = appleListID
        self.skylightListID = skylightListID
        self.lastSyncedAppleTitle = lastSyncedAppleTitle
        self.lastSyncedSkylightTitle = lastSyncedSkylightTitle
        self.lastSyncedAppleColor = lastSyncedAppleColor
        self.lastSyncedSkylightColor = lastSyncedSkylightColor
        self.destinationIntentID = destinationIntentID
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        mappingID = try container.decode(UUID.self, forKey: .mappingID)
        frameID = try container.decodeIfPresent(String.self, forKey: .frameID) ?? ""
        appleListID = try container.decodeIfPresent(String.self, forKey: .appleListID) ?? ""
        skylightListID = try container.decodeIfPresent(String.self, forKey: .skylightListID) ?? ""
        lastSyncedAppleTitle = try container.decodeIfPresent(
            String.self, forKey: .lastSyncedAppleTitle
        ) ?? ""
        lastSyncedSkylightTitle = try container.decodeIfPresent(
            String.self, forKey: .lastSyncedSkylightTitle
        ) ?? ""
        lastSyncedAppleColor = try container.decodeIfPresent(
            String.self, forKey: .lastSyncedAppleColor
        )
        lastSyncedSkylightColor = try container.decodeIfPresent(
            String.self, forKey: .lastSyncedSkylightColor
        )
        destinationIntentID = try container.decodeIfPresent(
            UUID.self, forKey: .destinationIntentID
        )
    }
}

struct ChoreSyncRecord: Identifiable, Codable, Sendable, Hashable {
    var id: String { "\(mappingID.uuidString):\(appleReminderID)" }
    let mappingID: UUID
    var frameID: String
    var appleReminderID: String
    var skylightSeriesID: String
    var memberKey: String
    var lastAppleModifiedAt: Date
    var lastSkylightModifiedAt: Date
    var contentFingerprint: String
    var lastSyncedTitle: String?
    var lastSyncedNotes: String?
    var lastSyncedRecurrence: String?
    var baselineDueDate: Date?
    var baselineCompletedInstanceDate: String?
    var acknowledgedAdvanceDueDate: Date?
    var recurrenceDegraded: Bool

    init(
        mappingID: UUID,
        frameID: String,
        appleReminderID: String,
        skylightSeriesID: String,
        memberKey: String,
        lastAppleModifiedAt: Date,
        lastSkylightModifiedAt: Date,
        contentFingerprint: String,
        lastSyncedTitle: String? = nil,
        lastSyncedNotes: String? = nil,
        lastSyncedRecurrence: String? = nil,
        baselineDueDate: Date? = nil,
        baselineCompletedInstanceDate: String? = nil,
        recurrenceDegraded: Bool = false,
        acknowledgedAdvanceDueDate: Date? = nil
    ) {
        self.mappingID = mappingID
        self.frameID = frameID
        self.appleReminderID = appleReminderID
        self.skylightSeriesID = skylightSeriesID
        self.memberKey = memberKey
        self.lastAppleModifiedAt = lastAppleModifiedAt
        self.lastSkylightModifiedAt = lastSkylightModifiedAt
        self.contentFingerprint = contentFingerprint
        self.lastSyncedTitle = lastSyncedTitle
        self.lastSyncedNotes = lastSyncedNotes
        self.lastSyncedRecurrence = lastSyncedRecurrence
        self.baselineDueDate = baselineDueDate
        self.baselineCompletedInstanceDate = baselineCompletedInstanceDate
        self.recurrenceDegraded = recurrenceDegraded
        self.acknowledgedAdvanceDueDate = acknowledgedAdvanceDueDate
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        mappingID = try container.decode(UUID.self, forKey: .mappingID)
        frameID = try container.decodeIfPresent(String.self, forKey: .frameID) ?? ""
        appleReminderID = try container.decode(String.self, forKey: .appleReminderID)
        skylightSeriesID = try container.decodeIfPresent(String.self, forKey: .skylightSeriesID) ?? ""
        memberKey = try container.decodeIfPresent(String.self, forKey: .memberKey) ?? ""
        lastAppleModifiedAt = try container.decodeIfPresent(Date.self, forKey: .lastAppleModifiedAt) ?? .distantPast
        lastSkylightModifiedAt = try container.decodeIfPresent(Date.self, forKey: .lastSkylightModifiedAt) ?? .distantPast
        contentFingerprint = try container.decodeIfPresent(String.self, forKey: .contentFingerprint) ?? ""
        lastSyncedTitle = try container.decodeIfPresent(String.self, forKey: .lastSyncedTitle)
        lastSyncedNotes = try container.decodeIfPresent(String.self, forKey: .lastSyncedNotes)
        lastSyncedRecurrence = try container.decodeIfPresent(String.self, forKey: .lastSyncedRecurrence)
        baselineDueDate = try container.decodeIfPresent(Date.self, forKey: .baselineDueDate)
        baselineCompletedInstanceDate = try container.decodeIfPresent(String.self, forKey: .baselineCompletedInstanceDate)
        acknowledgedAdvanceDueDate = try container.decodeIfPresent(Date.self, forKey: .acknowledgedAdvanceDueDate)
        recurrenceDegraded = try container.decodeIfPresent(Bool.self, forKey: .recurrenceDegraded) ?? false
    }
}

struct NoteSyncRecord: Identifiable, Codable, Sendable, Hashable {
    var id: String { "\(kind.rawValue):\(frameID):\(appleNoteID)" }
    let kind: NotesContentKind
    var frameID = ""
    let appleNoteID: String
    var contentHash: String
    var skylightID: String
    var lastSyncedAt: Date
    var lastAppleModifiedAt: Date?
    var lastSkylightUpdatedAt: String?
    var autoCategoryID: String?
    var autoEmoji: String?

    init(
        kind: NotesContentKind,
        frameID: String = "",
        appleNoteID: String,
        contentHash: String,
        skylightID: String,
        lastSyncedAt: Date,
        lastAppleModifiedAt: Date? = nil,
        lastSkylightUpdatedAt: String? = nil,
        autoCategoryID: String? = nil,
        autoEmoji: String? = nil
    ) {
        self.kind = kind
        self.frameID = frameID
        self.appleNoteID = appleNoteID
        self.contentHash = contentHash
        self.skylightID = skylightID
        self.lastSyncedAt = lastSyncedAt
        self.lastAppleModifiedAt = lastAppleModifiedAt
        self.lastSkylightUpdatedAt = lastSkylightUpdatedAt
        self.autoCategoryID = autoCategoryID
        self.autoEmoji = autoEmoji
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        kind = try container.decode(NotesContentKind.self, forKey: .kind)
        frameID = try container.decodeIfPresent(String.self, forKey: .frameID) ?? ""
        appleNoteID = try container.decode(String.self, forKey: .appleNoteID)
        contentHash = try container.decodeIfPresent(String.self, forKey: .contentHash) ?? ""
        skylightID = try container.decodeIfPresent(String.self, forKey: .skylightID) ?? ""
        lastSyncedAt = try container.decodeIfPresent(Date.self, forKey: .lastSyncedAt) ?? .distantPast
        lastAppleModifiedAt = try container.decodeIfPresent(Date.self, forKey: .lastAppleModifiedAt)
        lastSkylightUpdatedAt = try container.decodeIfPresent(String.self, forKey: .lastSkylightUpdatedAt)
        autoCategoryID = try container.decodeIfPresent(String.self, forKey: .autoCategoryID)
        autoEmoji = try container.decodeIfPresent(String.self, forKey: .autoEmoji)
    }
}

struct PhotoAlbumRecord: Identifiable, Codable, Sendable, Hashable {
    var id: String { "\(mappingID.uuidString):\(frameID):\(albumID)" }
    let mappingID: UUID
    var frameID = ""
    let albumID: String

    init(mappingID: UUID, frameID: String = "", albumID: String) {
        self.mappingID = mappingID
        self.frameID = frameID
        self.albumID = albumID
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        mappingID = try container.decode(UUID.self, forKey: .mappingID)
        frameID = try container.decodeIfPresent(String.self, forKey: .frameID) ?? ""
        albumID = try container.decode(String.self, forKey: .albumID)
    }
}

struct PhotoDestinationSyncRecord: Identifiable, Codable, Sendable, Hashable {
    var id: String { "\(mappingID.uuidString):\(frameID)" }
    let mappingID: UUID
    var frameID: String
    var albumID: String
    var destinationIntentID: UUID?

    init(
        mappingID: UUID,
        frameID: String,
        albumID: String,
        destinationIntentID: UUID? = nil
    ) {
        self.mappingID = mappingID
        self.frameID = frameID
        self.albumID = albumID
        self.destinationIntentID = destinationIntentID
    }
}

struct PendingMealCleanup: Codable, Hashable, Sendable {
    let frameID: String
    let mealID: String
    let instanceISO: String
}

struct SyncState: Codable, Sendable {
    var photos: [PhotoSyncRecord] = []
    var pendingPhotoCleanups: [PendingPhotoCleanup] = []
    var pendingMealCleanups: [PendingMealCleanup] = []
    var reminders: [ReminderSyncRecord] = []
    var reminderLists: [ReminderListSyncRecord] = []
    var chores: [ChoreSyncRecord] = []
    var notes: [NoteSyncRecord] = []
    var photoAlbums: [PhotoAlbumRecord] = []
    var photoDestinations: [PhotoDestinationSyncRecord] = []
    var recipeFallbackCacheClearedFrameIDs: Set<String> = []

    init() {}

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        photos = try container.decodeIfPresent([PhotoSyncRecord].self, forKey: .photos) ?? []
        pendingPhotoCleanups = try container.decodeIfPresent(
            [PendingPhotoCleanup].self,
            forKey: .pendingPhotoCleanups
        ) ?? []
        pendingMealCleanups = try container.decodeIfPresent(
            [PendingMealCleanup].self, forKey: .pendingMealCleanups
        ) ?? []
        reminders = try container.decodeIfPresent([ReminderSyncRecord].self, forKey: .reminders) ?? []
        reminderLists = try container.decodeIfPresent([ReminderListSyncRecord].self, forKey: .reminderLists) ?? []
        chores = try container.decodeIfPresent([ChoreSyncRecord].self, forKey: .chores) ?? []
        notes = try container.decodeIfPresent([NoteSyncRecord].self, forKey: .notes) ?? []
        photoAlbums = try container.decodeIfPresent([PhotoAlbumRecord].self, forKey: .photoAlbums) ?? []
        photoDestinations = try container.decodeIfPresent(
            [PhotoDestinationSyncRecord].self,
            forKey: .photoDestinations
        ) ?? []
        recipeFallbackCacheClearedFrameIDs = try container.decodeIfPresent(
            Set<String>.self,
            forKey: .recipeFallbackCacheClearedFrameIDs
        ) ?? []
    }
}
