import Foundation

/// How a game is played. The engine drives each mechanic with the same action set.
public enum GameMechanic: String, Codable, Sendable {
    /// Alternate turns reading prompt cards, with a pass-device screen between turns.
    case turnPrompts
    /// One partner answers privately, the other predicts; reveal needs both confirmations.
    case prediction
    /// Choose truth or dare each turn.
    case truthOrDare
    /// Filter and spin for a date idea. Not turn based.
    case roulette
    /// One activity at a time, no turns (30 Days of Love).
    case daily
}

public struct GameDefinition: Sendable, Identifiable, Hashable {
    public let id: GameID
    public let title: String
    public let summary: String
    public let example: String
    public let mechanic: GameMechanic
    /// SF Symbol name used by the app.
    public let symbolName: String

    /// Cards are dealt in round order (round1, round2, round3), shuffled only within a round.
    public var dealsInRounds: Bool { id == .gettingCloser }

    /// Home and setup wording adjusted to where the couple is. Falls back to `summary`.
    public func summary(for stage: RelationshipStage?) -> String {
        switch (id, stage) {
        case (.fallInLoveAgain, .gettingCloser?): return "Talk about the moments you're already treasuring together."
        case (.buildOurFuture, .gettingCloser?): return "Share hopes and plans, at whatever pace feels right."
        default: return summary
        }
    }

    public var usesTurns: Bool {
        switch mechanic {
        case .turnPrompts, .prediction, .truthOrDare: return true
        case .roulette, .daily: return false
        }
    }
}

public enum GameCatalog {
    public static let all: [GameDefinition] = [
        GameDefinition(id: .reigniteSpark, title: "Reignite the Spark",
                       summary: "Alternate romantic prompts and activities you both agree to.",
                       example: "What small gesture makes you feel loved?",
                       mechanic: .turnPrompts, symbolName: "flame"),
        GameDefinition(id: .fallInLoveAgain, title: "Fall in Love Again",
                       summary: "Recall shared memories and talk them through.",
                       example: "What do you remember about our first date?",
                       mechanic: .turnPrompts, symbolName: "heart.text.square"),
        GameDefinition(id: .knowYourPartner, title: "Know Your Partner",
                       summary: "Take turns predicting each other's answers, then reveal together.",
                       example: "What would my ideal weekend look like?",
                       mechanic: .prediction, symbolName: "person.2.wave.2"),
        GameDefinition(id: .truthOrDare, title: "Romantic Truth or Dare",
                       summary: "Pick truth or dare at your comfort level. Skip freely.",
                       example: "Share a favorite memory or plan a thoughtful surprise.",
                       mechanic: .truthOrDare, symbolName: "dice"),
        GameDefinition(id: .theUnspoken, title: "The Unspoken",
                       summary: "Guided listening, reflection and optional sharing.",
                       example: "What would help you feel more supported this week?",
                       mechanic: .turnPrompts, symbolName: "ear"),
        GameDefinition(id: .loveLanguage, title: "Love Language Challenge",
                       summary: "Explore how you each like to give and receive appreciation.",
                       example: "Choose one thoughtful action for tomorrow.",
                       mechanic: .turnPrompts, symbolName: "gift"),
        GameDefinition(id: .dateNightRoulette, title: "Date Night Roulette",
                       summary: "Filter and spin for an offline date idea.",
                       example: "A living-room picnic with a shared playlist.",
                       mechanic: .roulette, symbolName: "sparkles"),
        GameDefinition(id: .buildOurFuture, title: "Build Our Future",
                       summary: "Make cooperative choices and shared goals.",
                       example: "What experience would we like to save for together?",
                       mechanic: .turnPrompts, symbolName: "house"),
        GameDefinition(id: .walkInMyShoes, title: "Walk in My Shoes",
                       summary: "Discuss fictional scenarios from both perspectives.",
                       example: "How could we support each other after a stressful day?",
                       mechanic: .turnPrompts, symbolName: "shoeprints.fill"),
        GameDefinition(id: .thirtyDays, title: "30 Days of Love",
                       summary: "One optional daily activity. Go at your own pace.",
                       example: "Day 1: Share three things you appreciate.",
                       mechanic: .daily, symbolName: "calendar"),
        GameDefinition(id: .gettingCloser, title: "Getting Closer",
                       summary: "For two people early on who both want to know each other. Questions get gradually deeper.",
                       example: "When do you feel most like yourself?",
                       mechanic: .turnPrompts, symbolName: "bubble.left.and.bubble.right"),
    ]

    /// Games featured on Home, by stage. With no stage set, every game except 30 Days rotates.
    public static func featuredRotation(for stage: RelationshipStage?) -> [GameID] {
        switch stage {
        case .gettingCloser?:
            return [.gettingCloser, .knowYourPartner, .dateNightRoulette, .truthOrDare, .reigniteSpark, .walkInMyShoes, .loveLanguage]
        case .inLove?:
            return [.fallInLoveAgain, .theUnspoken, .loveLanguage, .reigniteSpark, .buildOurFuture, .dateNightRoulette, .knowYourPartner, .walkInMyShoes, .truthOrDare]
        case nil:
            return GameID.allCases.filter { $0 != .thirtyDays }
        }
    }

    public static func definition(for id: GameID) -> GameDefinition {
        // `all` covers every case; the test suite asserts it.
        all.first { $0.id == id }!
    }
}
