import Foundation
import SwiftData
import LoveQuestCore

/// Local-only preferences. One instance per install.
@Model
final class UserProfile {
    var hasCompletedOnboarding: Bool = false
    var goalsRaw: [String] = []
    /// "" means not chosen; otherwise a RelationshipStage raw value.
    var stageRaw: String = ""
    var nicknameA: String = ""
    var nicknameB: String = ""
    var defaultComfortRaw: String = ComfortLevel.gentle.rawValue
    var defaultDurationMinutes: Int = 10
    var soundEnabled: Bool = false   // No autoplay audio by default.
    var ambientMusicEnabled: Bool = false   // Opt-in only; plays during sessions once turned on.
    var hapticsEnabled: Bool = true
    var remindersEnabled: Bool = false
    var reminderHour: Int = 19
    var reminderMinute: Int = 30
    var createdAt: Date = Date()

    init() {}

    var goals: Set<RelationshipGoal> {
        get { Set(goalsRaw.compactMap(RelationshipGoal.init(rawValue:))) }
        set { goalsRaw = newValue.map(\.rawValue).sorted() }
    }

    var stage: RelationshipStage? {
        get { RelationshipStage(rawValue: stageRaw) }
        set { stageRaw = newValue?.rawValue ?? "" }
    }

    var defaultComfort: ComfortLevel {
        get { ComfortLevel(rawValue: defaultComfortRaw) ?? .gentle }
        set { defaultComfortRaw = newValue.rawValue }
    }
}

/// One finished session. Stores counts and card IDs only, never typed answers.
@Model
final class SessionRecord {
    var gameIDRaw: String = ""
    var completedItemIDs: [String] = []
    var skippedCount: Int = 0
    var durationSeconds: Int = 0
    var endedAt: Date = Date()

    init(summary: SessionSummary) {
        gameIDRaw = summary.gameID.rawValue
        completedItemIDs = summary.completedItemIDs
        skippedCount = summary.skippedItemIDs.count
        durationSeconds = summary.durationSeconds
        endedAt = summary.endedAt
    }

    var gameID: GameID? { GameID(rawValue: gameIDRaw) }
}

/// A reflection the couple explicitly chose to save after a session.
@Model
final class SavedReflection {
    var text: String = ""
    var gameIDRaw: String = ""
    var createdAt: Date = Date()

    init(text: String, gameID: GameID, createdAt: Date = Date()) {
        self.text = text
        self.gameIDRaw = gameID.rawValue
        self.createdAt = createdAt
    }

    var gameID: GameID? { GameID(rawValue: gameIDRaw) }
}

/// A completed day in 30 Days of Love.
@Model
final class ThirtyDayEntry {
    @Attribute(.unique) var day: Int = 0
    var completedAt: Date = Date()

    init(day: Int, completedAt: Date = Date()) {
        self.day = day
        self.completedAt = completedAt
    }
}

/// A prompt the couple hearted. Stores the content ID only.
@Model
final class FavoritePrompt {
    @Attribute(.unique) var itemID: String = ""
    var savedAt: Date = Date()

    init(itemID: String, savedAt: Date = Date()) {
        self.itemID = itemID
        self.savedAt = savedAt
    }
}

/// The interrupted session, if any. Holds an encoded `SessionSnapshot` (no private answers).
@Model
final class ActiveSessionRecord {
    var snapshotData: Data = Data()
    var updatedAt: Date = Date()

    init(snapshotData: Data, updatedAt: Date = Date()) {
        self.snapshotData = snapshotData
        self.updatedAt = updatedAt
    }
}

enum PersistenceSchema {
    static let models: [any PersistentModel.Type] = [
        UserProfile.self, SessionRecord.self, SavedReflection.self, ThirtyDayEntry.self, ActiveSessionRecord.self,
        FavoritePrompt.self,
    ]
}
