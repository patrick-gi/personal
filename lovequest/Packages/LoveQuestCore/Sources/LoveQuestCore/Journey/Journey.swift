import Foundation

/// Totals the app derives from saved session records. Counts participation only.
public struct JourneyStats: Equatable, Sendable {
    public var sessionsPlayed: Int
    public var activitiesCompleted: Int
    public var distinctGamesPlayed: Set<GameID>
    public var thirtyDaysCompleted: Int
    public var reflectionsSaved: Int

    public init(sessionsPlayed: Int = 0, activitiesCompleted: Int = 0, distinctGamesPlayed: Set<GameID> = [],
                thirtyDaysCompleted: Int = 0, reflectionsSaved: Int = 0) {
        self.sessionsPlayed = sessionsPlayed
        self.activitiesCompleted = activitiesCompleted
        self.distinctGamesPlayed = distinctGamesPlayed
        self.thirtyDaysCompleted = thirtyDaysCompleted
        self.reflectionsSaved = reflectionsSaved
    }
}

public struct Milestone: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let detail: String
    public let symbolName: String
    public let progress: Int
    public let target: Int

    public var isAchieved: Bool { progress >= target }
    public var fraction: Double { target == 0 ? 1 : min(1, Double(progress) / Double(target)) }
}

/// Celebrates time spent together. Never compares partners or rates the relationship.
public enum Milestones {
    public static func evaluate(_ s: JourneyStats) -> [Milestone] {
        [
            Milestone(id: "first_session", title: "First Date Night In", detail: "Play your first session together.",
                      symbolName: "heart", progress: s.sessionsPlayed, target: 1),
            Milestone(id: "five_sessions", title: "Making Time", detail: "Play five sessions.",
                      symbolName: "clock", progress: s.sessionsPlayed, target: 5),
            Milestone(id: "twenty_five_activities", title: "25 Moments", detail: "Complete 25 prompts or activities.",
                      symbolName: "sparkles", progress: s.activitiesCompleted, target: 25),
            Milestone(id: "hundred_activities", title: "100 Moments", detail: "Complete 100 prompts or activities.",
                      symbolName: "star", progress: s.activitiesCompleted, target: 100),
            Milestone(id: "five_games", title: "Explorers", detail: "Try five different games.",
                      symbolName: "map", progress: s.distinctGamesPlayed.count, target: 5),
            Milestone(id: "all_games", title: "The Full Library", detail: "Try all ten games.",
                      symbolName: "books.vertical", progress: s.distinctGamesPlayed.count, target: GameID.allCases.count),
            Milestone(id: "thirty_week", title: "One Week of Love", detail: "Complete 7 days of 30 Days of Love.",
                      symbolName: "calendar", progress: s.thirtyDaysCompleted, target: 7),
            Milestone(id: "thirty_complete", title: "30 Days of Love", detail: "Complete all 30 daily activities, at your own pace.",
                      symbolName: "calendar.badge.checkmark", progress: s.thirtyDaysCompleted, target: 30),
            Milestone(id: "first_reflection", title: "Keepsake", detail: "Save your first reflection.",
                      symbolName: "book.closed", progress: s.reflectionsSaved, target: 1),
        ]
    }
}

/// 30 Days of Love progress. Days can be completed in any order and there are no streak penalties.
public struct ThirtyDayProgress: Equatable, Sendable {
    public private(set) var completedDays: Set<Int>

    public init(completedDays: Set<Int> = []) {
        self.completedDays = completedDays.filter { (1...30).contains($0) }
    }

    public mutating func markCompleted(day: Int) {
        guard (1...30).contains(day) else { return }
        completedDays.insert(day)
    }

    public mutating func markIncomplete(day: Int) {
        completedDays.remove(day)
    }

    /// Lowest-numbered unfinished day the couple can open, or nil if every unlocked day is done.
    public func suggestedDay(unlockedDays: Set<Int>) -> Int? {
        (1...30).first { unlockedDays.contains($0) && !completedDays.contains($0) }
    }

    public var isComplete: Bool { completedDays.count == 30 }

    /// Days whose content the policy unlocks.
    public static func unlockedDays(library: ContentLibrary, policy: EntitlementPolicy) -> Set<Int> {
        Set(library.dailyActivities.filter(policy.isUnlocked).compactMap(\.dayNumber))
    }
}

/// Labels for Date Night Roulette filters, matching categories in content.json.
public enum DateIdeaCategory: String, CaseIterable, Sendable, Identifiable {
    case atHome = "at_home"
    case food
    case creative
    case calm
    case outdoorsNearby = "outdoors_nearby"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .atHome: return "At home"
        case .food: return "Food"
        case .creative: return "Creative"
        case .calm: return "Calm"
        case .outdoorsNearby: return "Nearby outdoors"
        }
    }
}
