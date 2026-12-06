import Foundation

/// Checks the content rules from the product spec. Used by unit tests and by DEBUG builds at launch.
public enum ContentValidator {
    public static let minimumTotalItems = 500
    public static let minimumItemsPerGame = 50
    public static let requiredDailyActivities = 30
    public static let minimumFreeItemsPerGame = 15

    /// Words that would make content coercive, shaming or diagnostic. Matched case-insensitively on word boundaries.
    public static let disallowedTerms = [
        "you must", "you have to", "prove you love", "if you really loved", "toxic", "narcissist",
        "diagnose", "disorder", "loser", "pathetic", "punish", "penalty", "score", "loyalty test",
        "make them fall", "make someone fall", "seduce", "manipulate", "trick them", "win them over",
    ]

    public struct Issue: Equatable, CustomStringConvertible {
        public let itemID: String?
        public let message: String
        public var description: String { itemID.map { "\($0): \(message)" } ?? message }
    }

    public static func validate(_ library: ContentLibrary) -> [Issue] {
        var issues: [Issue] = []
        let items = library.items

        if items.count < minimumTotalItems {
            issues.append(Issue(itemID: nil, message: "expected at least \(minimumTotalItems) items, found \(items.count)"))
        }

        var seenIDs = Set<String>()
        var seenTexts = Set<String>()
        for item in items {
            if !seenIDs.insert(item.id).inserted {
                issues.append(Issue(itemID: item.id, message: "duplicate id"))
            }
            let normalized = item.text.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            if !seenTexts.insert(normalized).inserted {
                issues.append(Issue(itemID: item.id, message: "duplicate text"))
            }
            if item.text.trimmingCharacters(in: .whitespaces).count < 10 {
                issues.append(Issue(itemID: item.id, message: "text too short"))
            }
            if item.instructions.trimmingCharacters(in: .whitespaces).isEmpty {
                issues.append(Issue(itemID: item.id, message: "missing instructions"))
            }
            if item.category.isEmpty {
                issues.append(Issue(itemID: item.id, message: "missing category"))
            }
            if item.goals.isEmpty {
                issues.append(Issue(itemID: item.id, message: "missing relationship goals"))
            }
            if !(1...180).contains(item.durationMinutes) {
                issues.append(Issue(itemID: item.id, message: "duration out of range"))
            }
            if item.dayNumber != nil && item.gameId != .thirtyDays {
                issues.append(Issue(itemID: item.id, message: "dayNumber outside 30 Days of Love"))
            }
            if item.gameId == .thirtyDays && item.entitlement != .free && item.entitlement != .thirtyDays {
                issues.append(Issue(itemID: item.id, message: "30 Days item must be free or thirty_days"))
            }
            for term in disallowedTerms where containsWord(term, in: item.text) {
                issues.append(Issue(itemID: item.id, message: "contains disallowed term '\(term)'"))
            }
        }

        for game in GameID.allCases {
            let gameItems = library.items(for: game)
            if gameItems.count < minimumItemsPerGame {
                issues.append(Issue(itemID: nil, message: "\(game.rawValue) has \(gameItems.count) items, expected \(minimumItemsPerGame)"))
            }
            let free = gameItems.filter { $0.entitlement == .free }.count
            if free < minimumFreeItemsPerGame {
                issues.append(Issue(itemID: nil, message: "\(game.rawValue) has only \(free) free items"))
            }
            if game != .thirtyDays && !gameItems.contains(where: { $0.entitlement == .free && $0.comfortLevel == .gentle }) {
                issues.append(Issue(itemID: nil, message: "\(game.rawValue) has no free gentle items"))
            }
        }

        for game in GameID.allCases where game != .thirtyDays {
            let forNewCouples = library.items(for: game).filter { RelationshipStage.gettingCloser.allows($0.stage) }
            if forNewCouples.count < 30 {
                issues.append(Issue(itemID: nil, message: "\(game.rawValue) has only \(forNewCouples.count) cards for couples getting closer"))
            }
            if forNewCouples.filter({ $0.entitlement == .free }).count < 15 {
                issues.append(Issue(itemID: nil, message: "\(game.rawValue) has too few free cards for couples getting closer"))
            }
        }
        let rounds = Set(library.items(for: .gettingCloser).map(\.category))
        if rounds != ["round1", "round2", "round3"] {
            issues.append(Issue(itemID: nil, message: "Getting Closer must use categories round1, round2 and round3"))
        }
        if library.items(for: .gettingCloser).contains(where: { $0.stage == .established }) {
            issues.append(Issue(itemID: nil, message: "Getting Closer cannot hold cards that assume shared history"))
        }

        let days = library.dailyActivities.compactMap(\.dayNumber)
        if days != Array(1...requiredDailyActivities) {
            issues.append(Issue(itemID: nil, message: "30 Days of Love must have exactly days 1...30, found \(days)"))
        }
        let truthCount = library.items(for: .truthOrDare).filter { $0.category == "truth" }.count
        let dareCount = library.items(for: .truthOrDare).filter { $0.category == "dare" }.count
        if truthCount < 15 || dareCount < 15 {
            issues.append(Issue(itemID: nil, message: "Truth or Dare needs at least 15 truths and 15 dares"))
        }
        return issues
    }

    /// Whole-word, case-insensitive match, so "closer" does not match "loser".
    static func containsWord(_ term: String, in text: String) -> Bool {
        let escaped = NSRegularExpression.escapedPattern(for: term)
        return text.range(of: "\\b\(escaped)\\b", options: [.regularExpression, .caseInsensitive]) != nil
    }
}
