import Foundation
import NearMacCore
import Security

/// Login Keychain adapter. Unlock password is never logged and is deleted when auto-unlock is off or unpaired.
actor MacKeychainStore: KeychainStore {
    private let service = "app.nearmac.mac"
    private let passwordAccount = "unlock-password"
    private let secretAccount = "pairing-secret"

    func saveUnlockPassword(_ password: String) async throws {
        try save(account: passwordAccount, data: Data(password.utf8))
    }

    func loadUnlockPassword() async throws -> String? {
        guard let data = try load(account: passwordAccount) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func deleteUnlockPassword() async throws {
        try delete(account: passwordAccount)
    }

    func savePairingSecret(_ secret: SharedSecret) async throws {
        try save(account: secretAccount, data: Data(secret.bytes))
    }

    func loadPairingSecret() async throws -> SharedSecret? {
        guard let data = try load(account: secretAccount) else { return nil }
        return try SharedSecret(bytes: Array(data))
    }

    func deletePairingSecret() async throws {
        try delete(account: secretAccount)
    }

    private func save(account: String, data: Data) throws {
        try delete(account: account)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
            kSecValueData as String: data,
        ]
        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else {
            MacLog.keychain.error("Keychain save failed status=\(status, privacy: .public)")
            throw NearMacError.keychainFailure
        }
    }

    private func load(account: String) throws -> Data? {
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
        guard status == errSecSuccess, let data = item as? Data else {
            MacLog.keychain.error("Keychain load failed status=\(status, privacy: .public)")
            throw NearMacError.keychainFailure
        }
        return data
    }

    private func delete(account: String) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            MacLog.keychain.error("Keychain delete failed status=\(status, privacy: .public)")
            throw NearMacError.keychainFailure
        }
    }
}
