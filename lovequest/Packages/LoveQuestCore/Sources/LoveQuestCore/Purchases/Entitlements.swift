import Foundation

/// Non-consumable products sold in the MVP. Product identifiers are `<bundle id>.<suffix>`.
public enum StoreProduct: String, Codable, CaseIterable, Sendable, Identifiable {
    case coreLibrary = "core_library"
    case romancePack = "romance_pack"
    case reconnectPack = "reconnect_pack"
    case thirtyDays = "thirty_days"
    case lifetime = "lifetime"

    public var id: String { rawValue }

    public static let defaultBundleIdentifier = "com.hinovaiq.lovequest"

    public func productID(bundleIdentifier: String = StoreProduct.defaultBundleIdentifier) -> String {
        "\(bundleIdentifier).\(rawValue)"
    }

    public init?(productID: String, bundleIdentifier: String = StoreProduct.defaultBundleIdentifier) {
        let prefix = bundleIdentifier + "."
        guard productID.hasPrefix(prefix) else { return nil }
        self.init(rawValue: String(productID.dropFirst(prefix.count)))
    }

    public static func allProductIDs(bundleIdentifier: String = StoreProduct.defaultBundleIdentifier) -> [String] {
        allCases.map { $0.productID(bundleIdentifier: bundleIdentifier) }
    }

    /// Content entitlements granted by owning this product.
    public var grants: Set<ContentEntitlement> {
        switch self {
        case .coreLibrary: return [.coreLibrary]
        case .romancePack: return [.romancePack]
        case .reconnectPack: return [.reconnectPack]
        case .thirtyDays: return [.thirtyDays]
        case .lifetime: return [.coreLibrary, .romancePack, .reconnectPack, .thirtyDays]
        }
    }

    public var displayName: String {
        switch self {
        case .coreLibrary: return "Full Core Game Library"
        case .romancePack: return "Romantic Expansion"
        case .reconnectPack: return "Marriage Reconnection Expansion"
        case .thirtyDays: return "Full 30 Days of Love"
        case .lifetime: return "All-Access Bundle"
        }
    }

    /// Plain-language description of exactly what the product unlocks, including overlap.
    public var entitlementDescription: String {
        switch self {
        case .coreLibrary:
            return "Unlocks the base content of all eleven games. Does not include the Romantic or Marriage Reconnection expansions, or 30 Days of Love days 11 to 30."
        case .romancePack:
            return "Adds 30 romantic cards to Reignite the Spark, Romantic Truth or Dare and Love Language Challenge."
        case .reconnectPack:
            return "Adds 40 reconnection cards to Fall in Love Again, The Unspoken, Build Our Future and Walk in My Shoes."
        case .thirtyDays:
            return "Unlocks all 30 daily activities and 20 bonus activities in 30 Days of Love."
        case .lifetime:
            return "Includes everything above: the core library, both expansions and the full 30 Days of Love. Covers launch content only."
        }
    }
}

/// Pure policy: which content a set of owned products unlocks.
public struct EntitlementPolicy: Sendable, Equatable {
    public let ownedProducts: Set<StoreProduct>

    public init(ownedProducts: Set<StoreProduct>) {
        self.ownedProducts = ownedProducts
    }

    public static let freeOnly = EntitlementPolicy(ownedProducts: [])

    public var unlockedEntitlements: Set<ContentEntitlement> {
        ownedProducts.reduce(into: [.free]) { $0.formUnion($1.grants) }
    }

    public func isUnlocked(_ item: ContentItem) -> Bool {
        unlockedEntitlements.contains(item.entitlement)
    }

    /// True when everything `product` grants is already owned, so buying it would be a duplicate purchase.
    public func isFullyCovered(_ product: StoreProduct) -> Bool {
        product.grants.isSubset(of: unlockedEntitlements.subtracting([.free]))
    }

    /// A disclosure to show before purchase when the product overlaps content the user already owns.
    public func overlapNotice(for product: StoreProduct) -> String? {
        if isFullyCovered(product) {
            return "You already own everything in \(product.displayName)."
        }
        if product == .lifetime {
            let owned = ownedProducts.subtracting([.lifetime]).sorted { $0.rawValue < $1.rawValue }
            if !owned.isEmpty {
                let names = owned.map(\.displayName).joined(separator: ", ")
                return "You already own \(names). The All-Access Bundle includes \(owned.count == 1 ? "it" : "them") at full bundle price."
            }
        }
        return nil
    }
}

/// A record of entitlements StoreKit verified, cached so purchased content keeps working offline.
/// The app stores this in the Keychain and only ever writes it from verified StoreKit transactions;
/// it is a fallback for when `Transaction.currentEntitlements` cannot be read, not the primary proof.
public struct EntitlementSnapshot: Codable, Equatable, Sendable {
    public var productIDs: Set<String>
    public var verifiedAt: Date

    public init(productIDs: Set<String>, verifiedAt: Date) {
        self.productIDs = productIDs
        self.verifiedAt = verifiedAt
    }

    public func policy(bundleIdentifier: String = StoreProduct.defaultBundleIdentifier) -> EntitlementPolicy {
        EntitlementPolicy(ownedProducts: Set(productIDs.compactMap { StoreProduct(productID: $0, bundleIdentifier: bundleIdentifier) }))
    }
}

/// Decides which entitlements to honour, given what StoreKit reported and the Keychain cache.
public enum EntitlementReconciler {
    public enum Source: Equatable, Sendable {
        /// Verified, unrevoked product IDs from `Transaction.currentEntitlements`.
        /// `isOnline` comes from the network monitor: online answers are authoritative (refunds remove access);
        /// offline answers can only add to the cache, never remove from it.
        case storeKit(Set<String>, isOnline: Bool)
        /// StoreKit could not be read at all.
        case unavailable
    }

    public static func reconcile(source: Source, cached: EntitlementSnapshot?, now: Date) -> EntitlementSnapshot {
        switch source {
        case .storeKit(let verified, true):
            return EntitlementSnapshot(productIDs: verified, verifiedAt: now)
        case .storeKit(let verified, false):
            let previous = cached ?? EntitlementSnapshot(productIDs: [], verifiedAt: .distantPast)
            if verified.isSubset(of: previous.productIDs) { return previous }
            return EntitlementSnapshot(productIDs: previous.productIDs.union(verified), verifiedAt: now)
        case .unavailable:
            return cached ?? EntitlementSnapshot(productIDs: [], verifiedAt: .distantPast)
        }
    }

    /// Applies a verified revocation (refund or Family Sharing removal) from `Transaction.updates`.
    public static func revoke(productID: String, from cached: EntitlementSnapshot?, now: Date) -> EntitlementSnapshot {
        var ids = cached?.productIDs ?? []
        ids.remove(productID)
        return EntitlementSnapshot(productIDs: ids, verifiedAt: now)
    }
}
