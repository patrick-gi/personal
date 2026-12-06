import XCTest
@testable import LoveQuestCore

final class EntitlementTests: XCTestCase {
    func testProductIDsUseBundlePrefix() {
        XCTAssertEqual(StoreProduct.coreLibrary.productID(bundleIdentifier: "com.example.app"), "com.example.app.core_library")
        XCTAssertEqual(StoreProduct(productID: "com.example.app.lifetime", bundleIdentifier: "com.example.app"), .lifetime)
        XCTAssertNil(StoreProduct(productID: "com.other.lifetime", bundleIdentifier: "com.example.app"))
        XCTAssertEqual(StoreProduct.allProductIDs().count, 5)
    }

    func testLifetimeUnlocksEverything() throws {
        let library = try ContentLibrary.bundled()
        let policy = EntitlementPolicy(ownedProducts: [.lifetime])
        XCTAssertTrue(library.items.allSatisfy(policy.isUnlocked))
    }

    func testCoreLibraryExcludesExpansions() throws {
        let library = try ContentLibrary.bundled()
        let policy = EntitlementPolicy(ownedProducts: [.coreLibrary])
        let locked = library.items.filter { !policy.isUnlocked($0) }
        XCTAssertFalse(locked.isEmpty)
        XCTAssertTrue(locked.allSatisfy { [.romancePack, .reconnectPack, .thirtyDays].contains($0.entitlement) })
    }

    func testFreePlanUnlocksOnlyFree() throws {
        let library = try ContentLibrary.bundled()
        let unlocked = library.items.filter(EntitlementPolicy.freeOnly.isUnlocked)
        XCTAssertTrue(unlocked.allSatisfy { $0.entitlement == .free })
        XCTAssertGreaterThanOrEqual(unlocked.count, 100)
    }

    func testEntitlementDescriptionsMatchContentCounts() throws {
        let library = try ContentLibrary.bundled()
        XCTAssertEqual(library.items.filter { $0.entitlement == .romancePack }.count, 30)
        XCTAssertEqual(library.items.filter { $0.entitlement == .reconnectPack }.count, 40)
        XCTAssertTrue(StoreProduct.romancePack.entitlementDescription.contains("30"))
        XCTAssertTrue(StoreProduct.reconnectPack.entitlementDescription.contains("40"))
    }

    func testOverlapDisclosure() {
        let ownsLifetime = EntitlementPolicy(ownedProducts: [.lifetime])
        for product in StoreProduct.allCases {
            XCTAssertTrue(ownsLifetime.isFullyCovered(product))
            XCTAssertNotNil(ownsLifetime.overlapNotice(for: product))
        }
        let ownsRomance = EntitlementPolicy(ownedProducts: [.romancePack])
        XCTAssertFalse(ownsRomance.isFullyCovered(.lifetime))
        XCTAssertTrue(ownsRomance.overlapNotice(for: .lifetime)?.contains("Romantic Expansion") ?? false)
        XCTAssertNil(EntitlementPolicy.freeOnly.overlapNotice(for: .lifetime))
        let ownsAllPacks = EntitlementPolicy(ownedProducts: [.coreLibrary, .romancePack, .reconnectPack, .thirtyDays])
        XCTAssertTrue(ownsAllPacks.isFullyCovered(.lifetime))
    }

    func testReconcilerPrefersStoreKitAndFallsBackToCacheOffline() {
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        let lifetime = "com.hinovaiq.lovequest.lifetime"
        let romance = "com.hinovaiq.lovequest.romance_pack"
        let cached = EntitlementSnapshot(productIDs: [lifetime], verifiedAt: .distantPast)
        // StoreKit unreadable: keep previously verified purchases.
        XCTAssertEqual(EntitlementReconciler.reconcile(source: .unavailable, cached: cached, now: now), cached)
        XCTAssertEqual(EntitlementReconciler.reconcile(source: .unavailable, cached: cached, now: now).policy().ownedProducts, [.lifetime])
        // Offline with an empty StoreKit answer must not wipe the cache.
        XCTAssertEqual(EntitlementReconciler.reconcile(source: .storeKit([], isOnline: false), cached: cached, now: now), cached)
        // Offline can add newly verified purchases.
        let added = EntitlementReconciler.reconcile(source: .storeKit([romance], isOnline: false), cached: cached, now: now)
        XCTAssertEqual(added.productIDs, [lifetime, romance])
        // Online refund: StoreKit's answer replaces the cache.
        let refunded = EntitlementReconciler.reconcile(source: .storeKit([], isOnline: true), cached: cached, now: now)
        XCTAssertTrue(refunded.productIDs.isEmpty)
        XCTAssertEqual(refunded.verifiedAt, now)
        // Fresh install, offline: nothing unlocked.
        XCTAssertTrue(EntitlementReconciler.reconcile(source: .unavailable, cached: nil, now: now).productIDs.isEmpty)
        // Explicit revocation from Transaction.updates applies even offline.
        XCTAssertTrue(EntitlementReconciler.revoke(productID: lifetime, from: cached, now: now).productIDs.isEmpty)
    }

    func testSnapshotIgnoresForeignProductIDs() {
        let snap = EntitlementSnapshot(productIDs: ["com.evil.lifetime", "com.hinovaiq.lovequest.romance_pack"], verifiedAt: Date())
        XCTAssertEqual(snap.policy().ownedProducts, [.romancePack])
    }
}

final class JourneyTests: XCTestCase {
    func testMilestonesTrackParticipationOnly() {
        let none = Milestones.evaluate(JourneyStats())
        XCTAssertTrue(none.allSatisfy { !$0.isAchieved })
        let some = Milestones.evaluate(JourneyStats(sessionsPlayed: 5, activitiesCompleted: 30,
                                                    distinctGamesPlayed: [.reigniteSpark], thirtyDaysCompleted: 7, reflectionsSaved: 0))
        let achieved = Set(some.filter(\.isAchieved).map(\.id))
        XCTAssertEqual(achieved, ["first_session", "five_sessions", "twenty_five_activities", "thirty_week"])
        for m in some {
            XCTAssertFalse(m.title.lowercased().contains("score"))
            XCTAssertLessThanOrEqual(m.fraction, 1)
        }
    }

    func testThirtyDayProgressIsFlexible() throws {
        var p = ThirtyDayProgress()
        p.markCompleted(day: 3)
        p.markCompleted(day: 1)
        p.markCompleted(day: 31)
        XCTAssertEqual(p.completedDays, [1, 3])
        XCTAssertEqual(p.suggestedDay(unlockedDays: Set(1...30)), 2)
        let library = try ContentLibrary.bundled()
        let freeDays = ThirtyDayProgress.unlockedDays(library: library, policy: .freeOnly)
        XCTAssertEqual(freeDays, Set(1...7))
        XCTAssertEqual(ThirtyDayProgress.unlockedDays(library: library, policy: EntitlementPolicy(ownedProducts: [.thirtyDays])), Set(1...30))
        for d in 1...7 { p.markCompleted(day: d) }
        XCTAssertNil(p.suggestedDay(unlockedDays: freeDays))
        XCTAssertFalse(p.isComplete)
    }
}
