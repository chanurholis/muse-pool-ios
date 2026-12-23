import Foundation
import Security

enum KeychainError: Error {
    case status(OSStatus)
}

/// Per-account cookie backup. One item per account: service `id.musepool.cookie`, account = UUID string.
/// Items are `WhenUnlockedThisDeviceOnly` and never synced to iCloud Keychain.
enum Keychain {
    static let service = "id.musepool.cookie"

    static func save(_ data: Data, account: String) throws {
        try? delete(account: account)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
            kSecAttrSynchronizable as String: false,
            kSecValueData as String: data,
        ]
        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else { throw KeychainError.status(status) }
    }

    static func read(account: String) throws -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw KeychainError.status(status) }
        return item as? Data
    }

    static func delete(account: String) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw KeychainError.status(status) }
    }

    // MARK: Cookie header helpers

    static func saveCookieHeader(_ header: String, accountId: UUID) throws {
        try save(Data(header.utf8), account: accountId.uuidString)
    }

    static func readCookieHeader(accountId: UUID) -> String? {
        guard let data = try? read(account: accountId.uuidString) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func deleteCookieHeader(accountId: UUID) {
        do { try delete(account: accountId.uuidString) } catch {
            Log.security.error("keychain delete failed: \(String(describing: error), privacy: .public)")
        }
    }
}
