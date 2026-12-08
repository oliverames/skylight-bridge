import Foundation

enum SupportPromptPolicy {
    static let milestones = [50, 500, 2_000, 10_000]
    static let promptCooldown: TimeInterval = 30 * 24 * 60 * 60
    static let supportCooldown: TimeInterval = 180 * 24 * 60 * 60

    struct Context: Sendable {
        var isConnected: Bool
        var isSyncing: Bool
        var lifetimeAppliedChanges: Int
        var promptedMilestone: Int
        var dismissedPermanently: Bool
        var lastPromptDate: Date?
        var supportOpenedDate: Date?
        var now: Date
    }

    static func milestoneToPrompt(_ context: Context) -> Int? {
        guard context.isConnected,
              !context.isSyncing,
              !context.dismissedPermanently else {
            return nil
        }
        guard let milestone = milestones.last(where: {
            $0 <= context.lifetimeAppliedChanges && $0 > context.promptedMilestone
        }) else {
            return nil
        }
        if let lastPromptDate = context.lastPromptDate,
           context.now.timeIntervalSince(lastPromptDate) < promptCooldown {
            return nil
        }
        if let supportOpenedDate = context.supportOpenedDate,
           context.now.timeIntervalSince(supportOpenedDate) < supportCooldown {
            return nil
        }
        return milestone
    }
}
