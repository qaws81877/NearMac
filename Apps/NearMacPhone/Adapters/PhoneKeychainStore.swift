import Foundation
import NearMacCore
import Security

actor PhoneKeychainStore {
    private let service = "app.nearmac.phone"
    private let secretAccount = "pairing-secret"

    func savePairingSecret(_ secret: SharedSecret) throws {
        try deletePairingSecret()
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: secretAccount,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            kSecValueData as String: Data(secret.bytes),
        ]
        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else {
            PhoneLog.keychain.error("Keychain save failed status=\(status, privacy: .public)")
            throw NearMacError.keychainFailure
        }
    }

    func loadPairingSecret() throws -> SharedSecret? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: secretAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = item as? Data else {
            throw NearMacError.keychainFailure
        }
        return try SharedSecret(bytes: Array(data))
    }

    func deletePairingSecret() throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: secretAccount,
        ]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw NearMacError.keychainFailure
        }
    }
}
