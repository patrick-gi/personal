import XCTest
import StoreKitTest
import StoreKit
import LoveQuestCore
@testable import LoveQuest

/// Runs against LoveQuest.storekit (local StoreKit testing; no App Store Connect needed).
/// Requires Xcode and an iOS 17+ simulator.
@MainActor
final class PurchaseManagerTests: XCTestCase {
    var session: SKTestSession!
    var cache: InMemoryEntitlementCache!
    var manager: PurchaseManager!

    override func setUp() async throws {
        session = try SKTestSession(configurationFileNamed: "LoveQuest")
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        cache = InMemoryEntitlementCache()
        manager = PurchaseManager(bundleIdentifier: "com.hinovaiq.lovequest", cache: cache, connectivity: ConnectivityMonitor())
    }

    func testLoadsAllFiveProductsWithLocalizedPrices() async {
        await manager.loadProducts()
        XCTAssertEqual(Set(manager.products.keys), Set(StoreProduct.allCases))
        XCTAssertEqual(manager.product(for: .lifetime)?.type, .nonConsumable)
        XCTAssertFalse(manager.product(for: .coreLibrary)?.displayPrice.isEmpty ?? true)
    }

    func testSuccessfulPurchaseUnlocksAndCaches() async {
        await manager.loadProducts()
        await manager.purchase(.romancePack)
        XCTAssertEqual(manager.lastPurchaseOutcome, .purchased(.romancePack))
        XCTAssertTrue(manager.owns(.romancePack))
        XCTAssertEqual(cache.load()?.productIDs, ["com.hinovaiq.lovequest.romance_pack"])
    }

    func testAskToBuyIsPending() async {
        session.askToBuyEnabled = true
        await manager.loadProducts()
        await manager.purchase(.thirtyDays)
        XCTAssertEqual(manager.lastPurchaseOutcome, .pending)
        XCTAssertFalse(manager.owns(.thirtyDays))
    }

    func testFailedTransactionDoesNotUnlock() async {
        session.failTransactionsEnabled = true
        await manager.loadProducts()
        await manager.purchase(.coreLibrary)
        if case .failed = manager.lastPurchaseOutcome {} else { XCTFail("expected failure, got \(String(describing: manager.lastPurchaseOutcome))") }
        XCTAssertFalse(manager.owns(.coreLibrary))
    }

    func testRefundRevokesAccess() async throws {
        await manager.loadProducts()
        await manager.purchase(.lifetime)
        XCTAssertTrue(manager.owns(.lifetime))
        let transaction = try XCTUnwrap(session.allTransactions().first)
        try session.refundTransaction(identifier: UInt(transaction.identifier))
        // Transaction.updates delivers the revocation asynchronously.
        for _ in 0..<50 where manager.owns(.lifetime) {
            try await Task.sleep(for: .milliseconds(100))
        }
        await manager.refreshEntitlements()
        XCTAssertFalse(manager.owns(.lifetime))
    }

    func testRestoreFindsExistingPurchase() async throws {
        #if targetEnvironment(macCatalyst)
        try session.buyProduct(productIdentifier: "com.hinovaiq.lovequest.reconnect_pack")  // Mac Catalyst SDK has only this form
        #else
        try await session.buyProduct(identifier: "com.hinovaiq.lovequest.reconnect_pack")
        #endif
        await manager.restorePurchases()
        XCTAssertTrue(manager.owns(.reconnectPack))
    }

    func testCachedEntitlementsWorkBeforeStoreKitAnswers() {
        let cached = InMemoryEntitlementCache(EntitlementSnapshot(productIDs: ["com.hinovaiq.lovequest.lifetime"], verifiedAt: Date()))
        let offline = PurchaseManager(bundleIdentifier: "com.hinovaiq.lovequest", cache: cached, connectivity: ConnectivityMonitor())
        XCTAssertTrue(offline.owns(.lifetime), "previously verified purchases unlock immediately at launch, offline included")
    }
}
