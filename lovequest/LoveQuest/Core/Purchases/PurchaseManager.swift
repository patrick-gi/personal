import Foundation
import Observation
import StoreKit
import LoveQuestCore

/// StoreKit 2 purchases for the five non-consumable products.
/// - Prices always come from `Product.displayPrice` (localized by the App Store).
/// - Only verified transactions unlock content; verified transactions are finished.
/// - `Transaction.updates` is observed for purchases made elsewhere, Ask to Buy approvals and refunds.
/// - Verified entitlements are cached in the Keychain so purchased content keeps working offline.
@MainActor
@Observable
final class PurchaseManager {
    enum PurchaseOutcome: Equatable {
        case purchased(StoreProduct)
        case pending
        case cancelled
        case failed(String)
    }

    enum RestoreOutcome: Equatable {
        case restored(count: Int)
        case nothingToRestore
        case failed(String)
    }

    private(set) var products: [StoreProduct: Product] = [:]
    private(set) var policy: EntitlementPolicy
    private(set) var isLoadingProducts = false
    private(set) var productLoadError: String?
    private(set) var purchaseInProgress: StoreProduct?
    private(set) var isRestoring = false
    var lastPurchaseOutcome: PurchaseOutcome?
    var lastRestoreOutcome: RestoreOutcome?

    let bundleIdentifier: String
    private let cache: EntitlementCaching
    private let connectivity: ConnectivityMonitor
    private var snapshot: EntitlementSnapshot?
    private var updatesTask: Task<Void, Never>?

    // Lowercased: the App Store record is "Com.hinovaiq.lovequest", but product IDs are lowercase.
    init(bundleIdentifier: String = (Bundle.main.bundleIdentifier ?? StoreProduct.defaultBundleIdentifier).lowercased(),
         cache: EntitlementCaching = KeychainEntitlementCache(),
         connectivity: ConnectivityMonitor) {
        self.bundleIdentifier = bundleIdentifier
        self.cache = cache
        self.connectivity = connectivity
        let cached = cache.load()
        self.snapshot = cached
        self.policy = cached?.policy(bundleIdentifier: bundleIdentifier) ?? .freeOnly
        updatesTask = observeTransactionUpdates()
        connectivity.onReconnect = { [weak self] in
            Task { await self?.refreshAfterReconnect() }
        }
    }

    // `updatesTask` is cancelled when the app terminates; the manager lives for the whole app lifetime.

    /// Call once at launch.
    func start() async {
        await finishUnfinishedTransactions()
        await refreshEntitlements()
        await loadProducts()
    }

    func product(for item: StoreProduct) -> Product? { products[item] }

    func owns(_ product: StoreProduct) -> Bool { policy.ownedProducts.contains(product) }

    // MARK: Products

    func loadProducts() async {
        guard !isLoadingProducts else { return }
        isLoadingProducts = true
        productLoadError = nil
        defer { isLoadingProducts = false }
        do {
            let loaded = try await Product.products(for: StoreProduct.allProductIDs(bundleIdentifier: bundleIdentifier))
            var map: [StoreProduct: Product] = [:]
            for product in loaded {
                if let id = StoreProduct(productID: product.id, bundleIdentifier: bundleIdentifier) { map[id] = product }
            }
            products = map
            if map.isEmpty {
                productLoadError = connectivity.isOnline
                    ? "Store items are not available right now. Please try again later."
                    : "You're offline. Connect to the internet to see prices and purchase. Your games still work."
            }
        } catch {
            productLoadError = connectivity.isOnline
                ? "Couldn't load the store. Please try again."
                : "You're offline. Connect to the internet to see prices and purchase. Your games still work."
        }
    }

    // MARK: Purchase

    func purchase(_ item: StoreProduct) async {
        guard purchaseInProgress == nil else { return }
        guard let product = products[item] else {
            lastPurchaseOutcome = .failed(connectivity.isOnline ? "This item isn't available right now." : "You're offline. Connect to the internet to purchase.")
            return
        }
        purchaseInProgress = item
        defer { purchaseInProgress = nil }
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                switch verification {
                case .verified(let transaction):
                    await transaction.finish()
                    await refreshEntitlements()
                    lastPurchaseOutcome = .purchased(item)
                case .unverified:
                    // Do not unlock or finish unverified transactions.
                    lastPurchaseOutcome = .failed("The App Store couldn't verify this purchase, so nothing was unlocked. Please try Restore Purchases later.")
                }
            case .pending:
                // Ask to Buy or Strong Customer Authentication. Transaction.updates will deliver the result.
                lastPurchaseOutcome = .pending
            case .userCancelled:
                lastPurchaseOutcome = .cancelled
            @unknown default:
                lastPurchaseOutcome = .failed("Something unexpected happened. You were not charged by LoveQuest.")
            }
        } catch {
            lastPurchaseOutcome = .failed(connectivity.isOnline ? "The purchase didn't go through. Please try again." : "You're offline. Connect to the internet to purchase.")
        }
    }

    // MARK: Restore

    /// Explicit user action only, as App Review expects. AppStore.sync may ask the user to sign in.
    func restorePurchases() async {
        guard !isRestoring else { return }
        isRestoring = true
        defer { isRestoring = false }
        do {
            try await AppStore.sync()
            await refreshEntitlements()
            let count = policy.ownedProducts.count
            lastRestoreOutcome = count > 0 ? .restored(count: count) : .nothingToRestore
        } catch {
            lastRestoreOutcome = .failed(connectivity.isOnline ? "Restore didn't complete. Please try again." : "You're offline. Connect to the internet to restore purchases.")
        }
    }

    // MARK: Entitlements

    func refreshEntitlements() async {
        var verified = Set<String>()
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result else { continue }
            guard transaction.revocationDate == nil, transaction.productType == .nonConsumable else { continue }
            verified.insert(transaction.productID)
        }
        apply(EntitlementReconciler.reconcile(source: .storeKit(verified, isOnline: connectivity.isOnline),
                                              cached: snapshot, now: Date()))
    }

    private func refreshAfterReconnect() async {
        await refreshEntitlements()
        if products.isEmpty { await loadProducts() }
    }

    private func apply(_ newSnapshot: EntitlementSnapshot) {
        snapshot = newSnapshot
        cache.save(newSnapshot)
        policy = newSnapshot.policy(bundleIdentifier: bundleIdentifier)
    }

    private func finishUnfinishedTransactions() async {
        for await result in Transaction.unfinished {
            if case .verified(let transaction) = result {
                await transaction.finish()
            }
        }
    }

    private func observeTransactionUpdates() -> Task<Void, Never> {
        Task(priority: .background) { [weak self] in
            for await result in Transaction.updates {
                await self?.handle(update: result)
            }
        }
    }

    private func handle(update result: VerificationResult<Transaction>) async {
        guard case .verified(let transaction) = result else { return }
        if transaction.revocationDate != nil {
            apply(EntitlementReconciler.revoke(productID: transaction.productID, from: snapshot, now: Date()))
        }
        await transaction.finish()
        await refreshEntitlements()
    }
}
