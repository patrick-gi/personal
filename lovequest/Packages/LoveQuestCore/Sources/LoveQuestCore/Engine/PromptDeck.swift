import Foundation

/// Filters that decide which cards may appear in a session.
public struct DeckFilter: Codable, Equatable, Sendable {
    public var maxComfort: ComfortLevel
    /// Preferred goals are shuffled to the front; other cards still follow.
    public var preferredGoals: Set<RelationshipGoal>
    /// Restrict to these categories (empty = all). Used by Date Night Roulette and Truth or Dare.
    public var categories: Set<String>
    /// Upper bound on the item's estimated duration (nil = any). Used by Date Night Roulette.
    public var maxDurationMinutes: Int?
    /// Restrict to explicit item IDs (empty = no restriction). Used by 30 Days of Love.
    public var itemIDs: [String]
    /// Where the couple is together. nil = show every card. 30 Days of Love ignores it (fixed daily set).
    public var stage: RelationshipStage?

    public init(maxComfort: ComfortLevel = .warm, preferredGoals: Set<RelationshipGoal> = [],
                categories: Set<String> = [], maxDurationMinutes: Int? = nil, itemIDs: [String] = [],
                stage: RelationshipStage? = nil) {
        self.stage = stage
        self.maxComfort = maxComfort
        self.preferredGoals = preferredGoals
        self.categories = categories
        self.maxDurationMinutes = maxDurationMinutes
        self.itemIDs = itemIDs
    }

    public func allows(_ item: ContentItem) -> Bool {
        guard item.comfortLevel <= maxComfort else { return false }
        if !categories.isEmpty && !categories.contains(item.category) { return false }
        if let max = maxDurationMinutes, item.durationMinutes > max { return false }
        if !itemIDs.isEmpty && !itemIDs.contains(item.id) { return false }
        if let stage, item.gameId != .thirtyDays, !stage.allows(item.stage) { return false }
        return true
    }
}

/// An ordered stack of card IDs drawn without replacement.
public struct PromptDeck: Codable, Equatable, Sendable {
    public private(set) var remaining: [String]

    public init(remaining: [String]) {
        self.remaining = remaining
    }

    /// Builds a deck for one game: only unlocked, allowed items; preferred goals first; each group shuffled.
    public static func build(game: GameID, library: ContentLibrary, policy: EntitlementPolicy,
                             filter: DeckFilter, rng: inout SeededGenerator) -> PromptDeck {
        let candidates = library.items(for: game).filter { policy.isUnlocked($0) && filter.allows($0) }
        if !filter.itemIDs.isEmpty {
            // Explicit order (e.g. a chosen day) is respected.
            let order = filter.itemIDs.filter { id in candidates.contains { $0.id == id } }
            return PromptDeck(remaining: order)
        }
        if GameCatalog.definition(for: game).dealsInRounds {
            // Gradually deeper: every round-1 card before round 2, and so on. Shuffled within a round.
            let rounds = Dictionary(grouping: candidates, by: \.category)
            let ids = rounds.keys.sorted().flatMap { rounds[$0, default: []].map(\.id).shuffled(using: &rng) }
            return PromptDeck(remaining: ids)
        }
        let preferred = candidates.filter { !filter.preferredGoals.isDisjoint(with: $0.goals) }
        let others = candidates.filter { filter.preferredGoals.isDisjoint(with: $0.goals) }
        let ids = preferred.map(\.id).shuffled(using: &rng) + others.map(\.id).shuffled(using: &rng)
        return PromptDeck(remaining: ids)
    }

    public var isEmpty: Bool { remaining.isEmpty }
    public var count: Int { remaining.count }

    /// Draws the next card. Returns nil when the deck is exhausted.
    public mutating func draw() -> String? {
        remaining.isEmpty ? nil : remaining.removeFirst()
    }

    /// Draws the first remaining card that satisfies `predicate`.
    public mutating func draw(where predicate: (String) -> Bool) -> String? {
        guard let index = remaining.firstIndex(where: predicate) else { return nil }
        return remaining.remove(at: index)
    }

    public func contains(where predicate: (String) -> Bool) -> Bool {
        remaining.contains(where: predicate)
    }
}
