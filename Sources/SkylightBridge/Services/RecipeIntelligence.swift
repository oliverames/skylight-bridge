import Foundation
import FoundationModels

struct RecipeClassification: Equatable, Sendable {
    let categoryLabel: String
    let emoji: String
}

protocol RecipeClassifying: Sendable {
    var isAvailable: Bool { get async }

    func classify(
        title: String,
        ingredients: [String],
        categoryLabels: [String]
    ) async -> RecipeClassification?
}

@Generable(description: "A meal category and one representative emoji for a recipe")
private struct GeneratedRecipeClassification {
    @Guide(description: "The meal category, exactly one of the offered options")
    var category: String

    @Guide(description: "A single emoji character that best represents the dish")
    var emoji: String
}

actor RecipeIntelligence: RecipeClassifying {
    var isAvailable: Bool {
        SystemLanguageModel.default.availability == .available
    }

    static var unavailabilityReason: String? {
        switch SystemLanguageModel.default.availability {
        case .available:
            nil
        case .unavailable(.deviceNotEligible):
            "this Mac does not support Apple Intelligence"
        case .unavailable(.appleIntelligenceNotEnabled):
            "Apple Intelligence is turned off in System Settings"
        case .unavailable(.modelNotReady):
            "the on-device model is still downloading"
        case .unavailable:
            "the on-device model is unavailable"
        }
    }

    func classify(
        title: String,
        ingredients: [String],
        categoryLabels: [String]
    ) async -> RecipeClassification? {
        guard isAvailable, !categoryLabels.isEmpty else { return nil }

        let instructions = """
            You classify recipes for a family meal planner.
            Pick the single meal category that best fits the dish, choosing \
            exactly one of the offered category names, spelled exactly as offered.
            Also pick one emoji that best represents the dish.
            """
        let ingredientList = ingredients.prefix(12).joined(separator: ", ")
        let prompt = """
            Recipe: \(title.prefix(120))
            \(ingredientList.isEmpty ? "" : "Ingredients: \(ingredientList.prefix(300))")
            Offered categories: \(categoryLabels.joined(separator: ", "))
            """

        do {
            let session = LanguageModelSession(instructions: instructions)
            let response = try await session.respond(
                to: String(prompt),
                generating: GeneratedRecipeClassification.self
            )
            let category = response.content.category.trimmed
            let emoji = firstEmoji(in: response.content.emoji)
            guard let matched = categoryLabels.first(where: {
                $0.compare(category, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
            }) else { return nil }
            guard let emoji else { return nil }
            return RecipeClassification(categoryLabel: matched, emoji: emoji)
        } catch {
            return nil
        }
    }

    private func firstEmoji(in value: String) -> String? {
        for character in value where character.isRecipeEmoji {
            return String(character)
        }
        return nil
    }
}

extension Character {
    var isRecipeEmoji: Bool {
        unicodeScalars.contains { scalar in
            scalar.properties.isEmojiPresentation
                || (scalar.properties.isEmoji && scalar.value >= 0x1F000)
        }
    }
}

extension String {
    var hasLeadingEmoji: Bool {
        guard let first = trimmed.first else { return false }
        return first.isRecipeEmoji
    }
}
