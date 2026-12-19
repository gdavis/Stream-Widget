import Foundation
import Security
import StreamServer

struct KeychainGrantStore: GrantStore {
    private let item: [CFString: Any] = [
        kSecClass: kSecClassGenericPassword,
        kSecAttrService: "local.streamwidget.StreamWidget",
        kSecAttrAccount: "authorized-clients",
        kSecUseDataProtectionKeychain: true
    ]

    func load() throws -> [ClientGrant] {
        var result: CFTypeRef?
        let query = item.merging([kSecReturnData: true]) { $1 }
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return [] }
        guard status == errSecSuccess, let data = result as? Data else { throw KeychainError(status: status) }
        return try JSONDecoder().decode([ClientGrant].self, from: data)
    }

    func save(_ grants: [ClientGrant]) throws {
        let value: [CFString: Any] = [
            kSecValueData: try JSONEncoder().encode(grants),
            kSecAttrAccessible: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        var status = SecItemUpdate(item as CFDictionary, value as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(item.merging(value) { $1 } as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw KeychainError(status: status) }
    }
}

struct KeychainError: LocalizedError {
    let status: OSStatus

    var errorDescription: String? {
        SecCopyErrorMessageString(status, nil) as String? ?? "Keychain error \(status)"
    }
}
