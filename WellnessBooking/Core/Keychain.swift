import Foundation
import Security

/// Helper minimale per il Keychain (credenziali mywellness e del gateway).
/// Dalla build 27 le voci sono `AfterFirstUnlockThisDeviceOnly`: leggibili in background dopo il primo sblocco,
/// ma escluse dai backup e dalla migrazione verso un altro iPhone.
enum Keychain {
    static let service = "Wellness Booking"
    static let accessible = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly

    static func set(_ value: String, for key: String) {
        let data = Data(value.utf8)
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: service,
                                kSecAttrAccount as String: key]
        let attrs: [String: Any] = [kSecValueData as String: data,
                                    kSecAttrAccessible as String: accessible]
        let status = SecItemUpdate(q as CFDictionary, attrs as CFDictionary)
        if status == errSecItemNotFound {
            var add = q; add.merge(attrs) { $1 }
            SecItemAdd(add as CFDictionary, nil)
        }
    }

    static func get(_ key: String) -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: service,
                                kSecAttrAccount as String: key,
                                kSecReturnData as String: true,
                                kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }

    static func delete(_ key: String) {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: service,
                                kSecAttrAccount as String: key]
        SecItemDelete(q as CFDictionary)
    }

    /// Porta a `ThisDeviceOnly` le voci salvate dalle build precedenti (erano `AfterFirstUnlock`, quindi finivano nei
    /// backup). Va chiamata all'avvio: con l'iPhone bloccato prima del primo sblocco le voci non si leggono e riprova
    /// al lancio successivo. Restituisce quante voci ha aggiornato.
    @discardableResult
    static func migrateAccessibility() -> Int {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: service,
                                kSecReturnAttributes as String: true,
                                kSecMatchLimit as String: kSecMatchLimitAll]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let items = out as? [[String: Any]] else { return 0 }
        var moved = 0
        for item in items {
            guard let account = item[kSecAttrAccount as String] as? String,
                  (item[kSecAttrAccessible as String] as? String) != (accessible as String) else { continue }
            let match: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                        kSecAttrService as String: service,
                                        kSecAttrAccount as String: account]
            let change: [String: Any] = [kSecAttrAccessible as String: accessible]
            if SecItemUpdate(match as CFDictionary, change as CFDictionary) == errSecSuccess { moved += 1 }
        }
        return moved
    }
}
