import Foundation
import Security
import LoveQuestCore

protocol EntitlementCaching {
    func load() -> EntitlementSnapshot?
    func save(_ snapshot: EntitlementSnapshot)
}

/// Stores the last StoreKit-verified entitlements in the Keychain (this device only, after first unlock).
/// It is written only from verified transactions and is overridden by StoreKit whenever the device is online,
/// so it is an offline fallback rather than the source of truth. It is intentionally not removed by
/// "Erase local data", because purchases belong to the Apple account, not to local app data.
struct KeychainEntitlementCache: EntitlementCaching {
    var service = "com.hinovaiq.lovequest.entitlements"
    var account = "verified-entitlements"

    private var baseQuery: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    func load() -> EntitlementSnapshot? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return try? JSONDecoder().decode(EntitlementSnapshot.self, from: data)
    }

    func save(_ snapshot: EntitlementSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        let attributes: [String: Any] = [kSecValueData as String: data,
                                         kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        let status = SecItemUpdate(baseQuery as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            var add = baseQuery
            add.merge(attributes) { $1 }
            SecItemAdd(add as CFDictionary, nil)
        }
    }
}

/// In-memory cache for previews, UI tests and unit tests.
final class InMemoryEntitlementCache: EntitlementCaching {
    private var snapshot: EntitlementSnapshot?
    init(_ snapshot: EntitlementSnapshot? = nil) { self.snapshot = snapshot }
    func load() -> EntitlementSnapshot? { snapshot }
    func save(_ snapshot: EntitlementSnapshot) { self.snapshot = snapshot }
}
