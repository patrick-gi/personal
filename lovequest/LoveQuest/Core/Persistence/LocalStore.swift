import Foundation
import SwiftData
import LoveQuestCore

/// Owns the SwiftData container and every read/write the features need.
/// Local only: CloudKit is explicitly disabled. The store directory is file-protected and excluded from backups,
/// because it can hold saved reflections.
@MainActor
final class LocalStore {
    let container: ModelContainer
    var context: ModelContext { container.mainContext }

    init(inMemory: Bool = false) throws {
        let schema = Schema(PersistenceSchema.models)
        let configuration: ModelConfiguration
        if inMemory {
            configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        } else {
            let directory = try Self.prepareStoreDirectory()
            configuration = ModelConfiguration(schema: schema, url: directory.appendingPathComponent("LoveQuest.store"),
                                               cloudKitDatabase: .none)
        }
        container = try ModelContainer(for: schema, configurations: [configuration])
    }

    /// Application Support/LocalData, protected until first unlock and excluded from iCloud/iTunes backups.
    static func prepareStoreDirectory() throws -> URL {
        let fm = FileManager.default
        let base = try fm.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        var directory = base.appendingPathComponent("LocalData", isDirectory: true)
        if !fm.fileExists(atPath: directory.path) {
            try fm.createDirectory(at: directory, withIntermediateDirectories: true,
                                   attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
        }
        try fm.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: directory.path)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try directory.setResourceValues(values)
        return directory
    }

    // MARK: Profile

    func profile() -> UserProfile {
        if let existing = try? context.fetch(FetchDescriptor<UserProfile>()).first { return existing }
        let profile = UserProfile()
        context.insert(profile)
        save()
        return profile
    }

    func save() {
        do { try context.save() } catch { assertionFailure("SwiftData save failed: \(error)") }
    }

    // MARK: Sessions

    func record(_ summary: SessionSummary) {
        context.insert(SessionRecord(summary: summary))
        save()
    }

    func sessionRecords() -> [SessionRecord] {
        (try? context.fetch(FetchDescriptor<SessionRecord>(sortBy: [SortDescriptor(\.endedAt, order: .reverse)]))) ?? []
    }

    // MARK: Active session (state restoration)

    func saveActiveSession(_ snapshot: SessionSnapshot?) {
        let existing = (try? context.fetch(FetchDescriptor<ActiveSessionRecord>())) ?? []
        for record in existing { context.delete(record) }
        if let snapshot, let data = try? JSONEncoder().encode(snapshot) {
            context.insert(ActiveSessionRecord(snapshotData: data, updatedAt: snapshot.savedAt))
        }
        save()
    }

    func activeSession() -> SessionSnapshot? {
        guard let record = try? context.fetch(FetchDescriptor<ActiveSessionRecord>()).first else { return nil }
        return try? JSONDecoder().decode(SessionSnapshot.self, from: record.snapshotData)
    }

    // MARK: Reflections

    func saveReflection(_ text: String, game: GameID) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        context.insert(SavedReflection(text: String(trimmed.prefix(2_000)), gameID: game))
        save()
    }

    func reflections() -> [SavedReflection] {
        (try? context.fetch(FetchDescriptor<SavedReflection>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)]))) ?? []
    }

    func delete(_ reflection: SavedReflection) {
        context.delete(reflection)
        save()
    }

    // MARK: 30 Days of Love

    func thirtyDayProgress() -> ThirtyDayProgress {
        let entries = (try? context.fetch(FetchDescriptor<ThirtyDayEntry>())) ?? []
        return ThirtyDayProgress(completedDays: Set(entries.map(\.day)))
    }

    func markDayCompleted(_ day: Int) {
        guard (1...30).contains(day) else { return }
        let predicate = #Predicate<ThirtyDayEntry> { $0.day == day }
        if (try? context.fetch(FetchDescriptor(predicate: predicate)).first) == nil {
            context.insert(ThirtyDayEntry(day: day))
            save()
        }
    }

    // MARK: Favorites

    func favoriteIDs() -> [String] {
        let all = (try? context.fetch(FetchDescriptor<FavoritePrompt>(sortBy: [SortDescriptor(\.savedAt, order: .reverse)]))) ?? []
        return all.map(\.itemID)
    }

    func isFavorite(_ itemID: String) -> Bool {
        let predicate = #Predicate<FavoritePrompt> { $0.itemID == itemID }
        return ((try? context.fetchCount(FetchDescriptor(predicate: predicate))) ?? 0) > 0
    }

    /// Adds or removes a favorite. Returns the new state.
    @discardableResult
    func toggleFavorite(_ itemID: String) -> Bool {
        let predicate = #Predicate<FavoritePrompt> { $0.itemID == itemID }
        if let existing = try? context.fetch(FetchDescriptor(predicate: predicate)).first {
            context.delete(existing)
            save()
            return false
        }
        context.insert(FavoritePrompt(itemID: itemID))
        save()
        return true
    }

    // MARK: Journey

    func journeyStats() -> JourneyStats {
        let records = sessionRecords()
        return JourneyStats(
            sessionsPlayed: records.count,
            activitiesCompleted: records.reduce(0) { $0 + $1.completedItemIDs.count },
            distinctGamesPlayed: Set(records.compactMap(\.gameID)),
            thirtyDaysCompleted: thirtyDayProgress().completedDays.count,
            reflectionsSaved: reflections().count
        )
    }

    // MARK: Erase

    /// Deletes every local record: preferences, progress, reflections, favorites and the interrupted session.
    /// Purchases are not stored here, so Restore Purchases keeps working afterwards.
    func eraseAll() throws {
        try context.delete(model: UserProfile.self)
        try context.delete(model: SessionRecord.self)
        try context.delete(model: SavedReflection.self)
        try context.delete(model: ThirtyDayEntry.self)
        try context.delete(model: ActiveSessionRecord.self)
        try context.delete(model: FavoritePrompt.self)
        try context.save()
    }
}
