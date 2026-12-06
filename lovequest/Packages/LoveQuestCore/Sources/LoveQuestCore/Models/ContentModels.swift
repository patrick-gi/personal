import Foundation

/// Stable identifiers for the ten launch games. Raw values match `gameId` in content.json.
public enum GameID: String, Codable, CaseIterable, Sendable, Identifiable {
    case reigniteSpark = "reignite_spark"
    case fallInLoveAgain = "fall_in_love_again"
    case knowYourPartner = "know_your_partner"
    case truthOrDare = "truth_or_dare"
    case theUnspoken = "the_unspoken"
    case loveLanguage = "love_language"
    case dateNightRoulette = "date_night_roulette"
    case buildOurFuture = "build_our_future"
    case walkInMyShoes = "walk_in_my_shoes"
    case thirtyDays = "thirty_days"
    case gettingCloser = "getting_closer"

    public var id: String { rawValue }
}

/// Who a card suits. `new` cards are for two people early on; `established` cards assume shared history.
public enum ContentStage: String, Codable, CaseIterable, Sendable {
    case any, new, established
}

/// Where a couple says they are together, chosen in onboarding (optional, editable in Settings).
/// It only changes which cards are offered and the wording on Home. It is never a judgement.
public enum RelationshipStage: String, Codable, CaseIterable, Sendable, Identifiable {
    /// Two people early on (a mutual crush, first dates) who both chose to get to know each other.
    case gettingCloser
    /// Together for a while: dating long-term, engaged or married.
    case inLove

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .gettingCloser: return "Getting closer"
        case .inLove: return "In love for a while"
        }
    }

    public var explanation: String {
        switch self {
        case .gettingCloser: return "You're early on and both want to know each other better."
        case .inLove: return "You've built a life or a history together and want to reconnect."
        }
    }

    public func allows(_ stage: ContentStage) -> Bool {
        switch (self, stage) {
        case (_, .any): return true
        case (.gettingCloser, .new), (.inLove, .established): return true
        default: return false
        }
    }
}

/// How far a card goes emotionally or romantically. Users pick a maximum; content above it is never shown.
public enum ComfortLevel: String, Codable, CaseIterable, Sendable, Comparable, Identifiable {
    case gentle, warm, bold

    public var id: String { rawValue }

    private var rank: Int {
        switch self {
        case .gentle: return 0
        case .warm: return 1
        case .bold: return 2
        }
    }

    public static func < (lhs: ComfortLevel, rhs: ComfortLevel) -> Bool { lhs.rank < rhs.rank }

    public var displayName: String {
        switch self {
        case .gentle: return "Gentle"
        case .warm: return "Warm"
        case .bold: return "Bold"
        }
    }

    public var explanation: String {
        switch self {
        case .gentle: return "Light, friendly prompts. Great for warming up."
        case .warm: return "More personal and affectionate."
        case .bold: return "More romantic. Still always optional and skippable."
        }
    }
}

/// Optional relationship goals chosen during onboarding. Used to order content, never to score anyone.
public enum RelationshipGoal: String, Codable, CaseIterable, Sendable, Identifiable {
    case reconnect, romance, communication, qualityTime, intimacy, fun

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .reconnect: return "Reconnect"
        case .romance: return "Romance"
        case .communication: return "Communication"
        case .qualityTime: return "Quality time"
        case .intimacy: return "Intimacy"
        case .fun: return "Fun"
        }
    }
}

/// Which purchase (if any) a content item requires.
public enum ContentEntitlement: String, Codable, CaseIterable, Sendable {
    case free
    case coreLibrary = "core_library"
    case romancePack = "romance_pack"
    case reconnectPack = "reconnect_pack"
    case thirtyDays = "thirty_days"
}

/// One curated prompt, activity, scenario or date idea, loaded from bundled JSON.
public struct ContentItem: Codable, Hashable, Sendable, Identifiable {
    public let id: String
    public let gameId: GameID
    public let category: String
    public let comfortLevel: ComfortLevel
    public let goals: [RelationshipGoal]
    public let durationMinutes: Int
    public let text: String
    public let instructions: String
    public let entitlement: ContentEntitlement
    /// Only set for the 30 daily activities in 30 Days of Love (1...30).
    public let dayNumber: Int?
    public let stage: ContentStage

    public init(id: String, gameId: GameID, category: String, comfortLevel: ComfortLevel,
                goals: [RelationshipGoal], durationMinutes: Int, text: String, instructions: String,
                entitlement: ContentEntitlement, dayNumber: Int? = nil, stage: ContentStage = .any) {
        self.stage = stage
        self.id = id
        self.gameId = gameId
        self.category = category
        self.comfortLevel = comfortLevel
        self.goals = goals
        self.durationMinutes = durationMinutes
        self.text = text
        self.instructions = instructions
        self.entitlement = entitlement
        self.dayNumber = dayNumber
    }
}

extension ContentItem {
    private enum CodingKeys: String, CodingKey {
        case id, gameId, category, comfortLevel, goals, durationMinutes, text, instructions, entitlement, dayNumber, stage
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: try c.decode(String.self, forKey: .id),
                  gameId: try c.decode(GameID.self, forKey: .gameId),
                  category: try c.decode(String.self, forKey: .category),
                  comfortLevel: try c.decode(ComfortLevel.self, forKey: .comfortLevel),
                  goals: try c.decode([RelationshipGoal].self, forKey: .goals),
                  durationMinutes: try c.decode(Int.self, forKey: .durationMinutes),
                  text: try c.decode(String.self, forKey: .text),
                  instructions: try c.decode(String.self, forKey: .instructions),
                  entitlement: try c.decode(ContentEntitlement.self, forKey: .entitlement),
                  dayNumber: try c.decodeIfPresent(Int.self, forKey: .dayNumber),
                  stage: try c.decodeIfPresent(ContentStage.self, forKey: .stage) ?? .any)
    }
}

/// Root of content.json.
public struct ContentFile: Codable, Sendable {
    public let schemaVersion: Int
    public let items: [ContentItem]
}
