import XCTest
import SwiftData
import GameKit
import LoveQuestCore
@testable import LoveQuest

@MainActor
final class LocalStoreTests: XCTestCase {
    var app: AppModel!

    override func setUp() async throws {
        let connectivity = ConnectivityMonitor()
        app = AppModel(library: try ContentLibrary.bundled(),
                       store: try LocalStore(inMemory: true),
                       purchases: PurchaseManager(cache: InMemoryEntitlementCache(), connectivity: connectivity),
                       connectivity: connectivity,
                       reminders: FakeReminders(),
                       feedback: FeedbackManager())
    }

    func testFreshInstallNeedsOnboardingWithoutAccount() {
        XCTAssertFalse(app.profile.hasCompletedOnboarding)
        app.completeOnboarding(goals: [.fun, .romance])
        XCTAssertTrue(app.profile.hasCompletedOnboarding)
        XCTAssertEqual(app.profile.goals, [.fun, .romance])
    }

    func testStageIsOptionalAndSaved() {
        XCTAssertNil(app.profile.stage, "nobody is put in a stage by default")
        app.completeOnboarding(goals: [], stage: .gettingCloser)
        XCTAssertEqual(app.profile.stage, .gettingCloser)
        app.updateProfile { $0.stage = nil }
        XCTAssertNil(app.profile.stage)
    }

    func testSoundIsOffByDefault() {
        XCTAssertFalse(app.profile.soundEnabled)
        XCTAssertFalse(app.feedback.soundEnabled)
    }

    func testAmbientMusicIsOffByDefault() {
        XCTAssertFalse(app.profile.ambientMusicEnabled)
        XCTAssertFalse(app.feedback.ambientEnabled)
    }

    func testFavoritesToggleAndLastPlayedNote() {
        let item = app.library.items(for: .reigniteSpark)[0]
        XCTAssertFalse(app.isFavorite(item))
        app.toggleFavorite(item)
        XCTAssertTrue(app.isFavorite(item))
        XCTAssertEqual(app.favorites.map(\.id), [item.id])
        app.toggleFavorite(item)
        XCTAssertTrue(app.favorites.isEmpty)

        XCTAssertNil(app.lastPlayedNote)
        var session = app.makeSession(config: SessionConfig(gameID: .fallInLoveAgain, seed: 2))
        session.send(.begin)
        session.send(.confirmHandoff)
        session.send(.complete)
        _ = app.finish(session)
        XCTAssertTrue(app.lastPlayedNote?.contains("Fall in Love Again") ?? false)
    }

    func testInterruptedSessionSurvivesAndExcludesPrivateAnswers() throws {
        var session = app.makeSession(config: SessionConfig(gameID: .knowYourPartner, seed: 3))
        session.send(.begin)
        session.send(.confirmHandoff)
        session.send(.submitAnswer("our secret"))
        app.persistActive(session)

        let raw = try XCTUnwrap(try app.store.context.fetch(FetchDescriptorHelper.activeSessions()).first)
        XCTAssertFalse(String(decoding: raw.snapshotData, as: UTF8.self).contains("our secret"))
        let restored = try XCTUnwrap(app.resumeActiveSession())
        XCTAssertTrue(restored.isPaused)
        XCTAssertFalse(restored.holdsPrivateText)
    }

    func testFinishingRecordsParticipationAndThirtyDayProgress() {
        let day1 = app.library.dailyActivities[0]
        var session = app.makeSession(config: SessionConfig(gameID: .thirtyDays, filter: DeckFilter(maxComfort: .bold, itemIDs: [day1.id]), seed: 1))
        session.send(.begin)
        session.send(.complete)
        let summary = app.finish(session)
        XCTAssertEqual(summary.completedItemIDs, [day1.id])
        XCTAssertEqual(app.store.thirtyDayProgress().completedDays, [1])
        XCTAssertEqual(app.store.journeyStats().sessionsPlayed, 1)
        XCTAssertNil(app.activeSnapshot)
    }

    func testRemoteSessionIsRecordedWithoutTouchingPausedLocalGame() {
        var local = app.makeSession(config: SessionConfig(gameID: .reigniteSpark, seed: 2))
        local.send(.begin)
        local.send(.confirmHandoff)
        app.persistActive(local)

        var remote = app.makeSession(config: SessionConfig(gameID: .theUnspoken, seed: 4))
        remote.send(.begin)
        remote.send(.confirmHandoff)
        remote.send(.complete)
        remote.send(.end)
        app.recordRemote(remote)
        XCTAssertEqual(app.store.journeyStats().sessionsPlayed, 1)
        XCTAssertNotNil(app.activeSnapshot, "the paused local game is still there")
    }

    func testRemotePlayStaysIdleUntilUsed() {
        XCTAssertEqual(app.remote.stage, .idle)
        XCTAssertFalse(app.remote.isPresented)
        XCTAssertFalse(app.remote.canRetry)
    }

    func testGameCenterSignInFailuresExplainWhatToDo() {
        let unrecognized = NSError(domain: GKErrorDomain, code: GKError.Code.gameUnrecognized.rawValue)
        XCTAssertTrue(RemotePlayController.signInMessage(for: unrecognized).contains("Apple's side"))
        let cancelled = NSError(domain: GKErrorDomain, code: GKError.Code.cancelled.rawValue)
        XCTAssertTrue(RemotePlayController.signInMessage(for: cancelled).contains("Settings"))
        let offline = NSError(domain: NSURLErrorDomain, code: NSURLErrorNotConnectedToInternet)
        XCTAssertTrue(RemotePlayController.signInMessage(for: offline).contains("internet"))
        XCTAssertTrue(RemotePlayController.signInMessage(for: nil).contains("Settings"))
        XCTAssertGreaterThan(RemotePlayController.signInTimeoutSeconds, 5)
    }

    func testEraseRemovesEverythingButKeepsPurchaseCache() throws {
        let cache = InMemoryEntitlementCache(EntitlementSnapshot(productIDs: ["com.hinovaiq.lovequest.lifetime"], verifiedAt: Date()))
        let connectivity = ConnectivityMonitor()
        let purchases = PurchaseManager(bundleIdentifier: "com.hinovaiq.lovequest", cache: cache, connectivity: connectivity)
        app = AppModel(library: app.library, store: try LocalStore(inMemory: true), purchases: purchases,
                       connectivity: connectivity, reminders: FakeReminders(), feedback: FeedbackManager())
        app.completeOnboarding(goals: [.fun])
        app.saveReflection("We laughed a lot", game: .reigniteSpark)
        app.store.markDayCompleted(2)
        app.toggleFavorite(app.library.items(for: .reigniteSpark)[0])
        var session = app.makeSession(config: SessionConfig(gameID: .reigniteSpark, seed: 1))
        session.send(.begin)
        app.persistActive(session)

        try app.eraseLocalData()

        XCTAssertFalse(app.profile.hasCompletedOnboarding)
        XCTAssertTrue(app.store.reflections().isEmpty)
        XCTAssertTrue(app.store.thirtyDayProgress().completedDays.isEmpty)
        XCTAssertTrue(app.favorites.isEmpty)
        XCTAssertNil(app.activeSnapshot)
        XCTAssertEqual(app.store.journeyStats().sessionsPlayed, 0)
        XCTAssertEqual(app.policy.ownedProducts, [.lifetime], "purchases are not local data")
        XCTAssertTrue((app.reminders as? FakeReminders)?.cancelled ?? false)
    }
}

final class FakeReminders: ReminderScheduling {
    var cancelled = false
    var scheduled: (Int, Int)?
    func requestPermission() async -> Bool { true }
    func scheduleDailyReminder(hour: Int, minute: Int) async { scheduled = (hour, minute) }
    func cancelAll() { cancelled = true }
}

enum FetchDescriptorHelper {
    static func activeSessions() -> FetchDescriptor<ActiveSessionRecord> { FetchDescriptor<ActiveSessionRecord>() }
}
