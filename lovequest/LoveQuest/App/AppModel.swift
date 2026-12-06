import Foundation
import Observation
import SwiftUI
import LoveQuestCore

/// Composition root. Built once at launch and injected into the view tree with `.environment`.
/// Every dependency is passed in, so tests and previews can substitute in-memory versions.
@MainActor
@Observable
final class AppModel {
    let library: ContentLibrary
    let store: LocalStore
    let purchases: PurchaseManager
    let connectivity: ConnectivityMonitor
    let reminders: ReminderScheduling
    let feedback: FeedbackManager
    /// Real-time play from different places (Game Center). Does nothing until used.
    let remote: RemotePlayController

    private(set) var profile: UserProfile
    private(set) var activeSnapshot: SessionSnapshot?
    /// Bumped whenever local data changes so dependent views refresh.
    private(set) var dataVersion = 0

    init(library: ContentLibrary, store: LocalStore, purchases: PurchaseManager, connectivity: ConnectivityMonitor,
         reminders: ReminderScheduling, feedback: FeedbackManager) {
        self.library = library
        self.store = store
        self.purchases = purchases
        self.connectivity = connectivity
        self.reminders = reminders
        self.feedback = feedback
        self.remote = RemotePlayController(library: library)
        self.profile = store.profile()
        self.activeSnapshot = store.activeSession()
        applyFeedbackPreferences()
        remote.onFinished = { [weak self] session in self?.recordRemote(session) }
    }

    /// Builds the live app, or the isolated in-memory variant used by UI tests (`-ui-testing`).
    static func live(arguments: [String] = ProcessInfo.processInfo.arguments) throws -> AppModel {
        let uiTesting = arguments.contains("-ui-testing")
        let library = try ContentLibrary.bundled()
        #if DEBUG
        let issues = ContentValidator.validate(library)
        assert(issues.isEmpty, "Content validation failed: \(issues)")
        #endif
        let connectivity = ConnectivityMonitor()
        let store = try LocalStore(inMemory: uiTesting)
        let cache: EntitlementCaching = uiTesting ? InMemoryEntitlementCache() : KeychainEntitlementCache()
        let purchases = PurchaseManager(cache: cache, connectivity: connectivity)
        let model = AppModel(library: library, store: store, purchases: purchases, connectivity: connectivity,
                             reminders: ReminderScheduler(), feedback: FeedbackManager())
        if arguments.contains("-skip-onboarding") {
            model.completeOnboarding(goals: [])
        }
        return model
    }

    var policy: EntitlementPolicy { purchases.policy }

    // MARK: Onboarding & preferences

    func completeOnboarding(goals: Set<RelationshipGoal>, stage: RelationshipStage? = nil) {
        profile.goals = goals
        profile.stage = stage
        profile.hasCompletedOnboarding = true
        store.save()
        dataVersion += 1
    }

    func updateProfile(_ change: (UserProfile) -> Void) {
        change(profile)
        store.save()
        applyFeedbackPreferences()
        dataVersion += 1
    }

    private func applyFeedbackPreferences() {
        feedback.soundEnabled = profile.soundEnabled
        feedback.hapticsEnabled = profile.hapticsEnabled
        feedback.ambientEnabled = profile.ambientMusicEnabled
    }

    // MARK: Favorites & last played

    func isFavorite(_ item: ContentItem) -> Bool {
        _ = dataVersion
        return store.isFavorite(item.id)
    }

    func toggleFavorite(_ item: ContentItem) {
        if store.toggleFavorite(item.id) { feedback.tap() }
        dataVersion += 1
    }

    /// Favorite prompts, newest first. Items no longer in the bundle are skipped.
    var favorites: [ContentItem] {
        _ = dataVersion
        return store.favoriteIDs().compactMap(library.item(id:))
    }

    /// "Last played Reignite the Spark, yesterday", or nil before the first session.
    var lastPlayedNote: String? {
        _ = dataVersion
        guard let last = store.sessionRecords().first, let game = last.gameID else { return nil }
        let when = RelativeDateTimeFormatter().localizedString(for: last.endedAt, relativeTo: Date())
        return "Last played \(GameCatalog.definition(for: game).title), \(when)"
    }

    // MARK: Reminders

    /// Turns reminders on (asking permission first) or off. Returns false if permission was denied.
    func setReminders(enabled: Bool) async -> Bool {
        if enabled {
            let granted = await reminders.requestPermission()
            updateProfile { $0.remindersEnabled = granted }
            if granted { await reminders.scheduleDailyReminder(hour: profile.reminderHour, minute: profile.reminderMinute) }
            return granted
        } else {
            reminders.cancelAll()
            updateProfile { $0.remindersEnabled = false }
            return true
        }
    }

    func updateReminderTime(hour: Int, minute: Int) async {
        updateProfile {
            $0.reminderHour = hour
            $0.reminderMinute = minute
        }
        if profile.remindersEnabled { await reminders.scheduleDailyReminder(hour: hour, minute: minute) }
    }

    // MARK: Sessions

    func makeSession(config: SessionConfig) -> GameSession {
        GameSession(config: config, library: library, policy: policy)
    }

    func resumeActiveSession() -> GameSession? {
        guard let snapshot = activeSnapshot,
              let session = GameSession(snapshot: snapshot, library: library, policy: policy) else {
            discardActiveSession()
            return nil
        }
        return session
    }

    func persistActive(_ session: GameSession) {
        let snapshot = session.snapshot(at: Date())
        store.saveActiveSession(snapshot)
        activeSnapshot = snapshot
    }

    func discardActiveSession() {
        store.saveActiveSession(nil)
        activeSnapshot = nil
    }

    func finish(_ session: GameSession) -> SessionSummary {
        let summary = session.summary(at: Date())
        if !summary.completedItemIDs.isEmpty || !summary.skippedItemIDs.isEmpty {
            store.record(summary)
        }
        if session.config.gameID == .thirtyDays {
            for id in summary.completedItemIDs {
                if let day = library.item(id: id)?.dayNumber { store.markDayCompleted(day) }
            }
        }
        discardActiveSession()
        dataVersion += 1
        return summary
    }

    /// Records a finished remote session in Journey. Unlike `finish`, it leaves any paused local session alone.
    func recordRemote(_ session: GameSession) {
        let summary = session.summary(at: Date())
        guard !summary.completedItemIDs.isEmpty || !summary.skippedItemIDs.isEmpty else { return }
        store.record(summary)
        dataVersion += 1
    }

    func saveReflection(_ text: String, game: GameID) {
        store.saveReflection(text, game: game)
        dataVersion += 1
    }

    func deleteReflection(_ reflection: SavedReflection) {
        store.delete(reflection)
        dataVersion += 1
    }

    // MARK: Erase

    /// Erases every local record and resets to a fresh install. Purchases stay with the Apple account.
    func eraseLocalData() throws {
        reminders.cancelAll()
        try store.eraseAll()
        profile = store.profile()
        activeSnapshot = nil
        applyFeedbackPreferences()
        dataVersion += 1
    }
}
