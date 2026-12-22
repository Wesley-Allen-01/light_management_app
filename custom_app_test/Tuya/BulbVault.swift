import Foundation
import Security

/// Keeps the bulbs and their keys in the Keychain, on this device only.
struct BulbVault {
    struct SaveError: LocalizedError {
        let status: OSStatus
        var errorDescription: String? { String(localized: "Couldn't save your lights (error \(status)).") }
    }

    var service = "com.wesleyallen.MyApp123.bulbs"

    private var query: [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: "bulbs"]
    }

    func load() -> [TuyaBulb] {
        var result: CFTypeRef?
        let request = query.merging([kSecReturnData: true]) { $1 }
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess, let data = result as? Data else {
            return []
        }
        return (try? JSONDecoder().decode([TuyaBulb].self, from: data)) ?? []
    }

    func save(_ bulbs: [TuyaBulb]) throws {
        let values: [CFString: Any] = [
            kSecValueData: try JSONEncoder().encode(bulbs),
            kSecAttrAccessible: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
        ]
        var status = SecItemUpdate(query as CFDictionary, values as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(query.merging(values) { $1 } as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw SaveError(status: status) }
    }
}
