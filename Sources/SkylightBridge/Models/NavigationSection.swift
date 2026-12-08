enum NavigationSection: String, CaseIterable, Identifiable, Sendable {
    case overview
    case photos
    case reminders
    case chores
    case recipes
    case meals
    case activity
    case account
    case sync
    case diagnostics

    var id: Self { self }

    static let sources: [NavigationSection] = [
        .overview, .photos, .reminders, .chores, .recipes
    ]

    static let configuration: [NavigationSection] = [
        .account, .sync, .activity, .diagnostics
    ]

    var title: String {
        switch self {
        case .overview: "Overview"
        case .photos: "Photos"
        case .reminders: "Reminders"
        case .chores: "Chores"
        case .recipes: "Recipes"
        case .meals: "Meals"
        case .activity: "Activity"
        case .account: "Account"
        case .sync: "Sync"
        case .diagnostics: "Diagnostics"
        }
    }

    var systemImage: String {
        switch self {
        case .overview: "square.grid.2x2"
        case .photos: "photo.on.rectangle.angled"
        case .reminders: "checklist"
        case .chores: "person.2.badge.gearshape"
        case .recipes: "book.closed"
        case .meals: "fork.knife"
        case .activity: "clock.arrow.circlepath"
        case .account: "person.crop.circle"
        case .sync: "arrow.triangle.2.circlepath"
        case .diagnostics: "stethoscope"
        }
    }
}
