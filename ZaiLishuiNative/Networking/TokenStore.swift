import Foundation
import Security

/// 登录令牌存 Keychain（access + refresh + userId），不进 UserDefaults 明文。
enum TokenStore {
    private static let service = "org.dpdns.zailishui.app"

    static func save(access: String, refresh: String?, userId: String?) {
        set(access, account: "access-token")
        if let refresh { set(refresh, account: "refresh-token") }
        if let userId { set(userId, account: "user-id") }
    }
    static func accessToken() -> String? { get("access-token") }
    static func refreshToken() -> String? { get("refresh-token") }
    static func userId() -> String? { get("user-id") }
    static func load() -> String? { accessToken() }
    static func clear() {
        for a in ["access-token", "refresh-token", "user-id", "auth-token"] {
            SecItemDelete([kSecClass as String: kSecClassGenericPassword,
                           kSecAttrService as String: service,
                           kSecAttrAccount as String: a] as CFDictionary)
        }
    }
    private static func set(_ v: String, account: String) {
        SecItemDelete([kSecClass as String: kSecClassGenericPassword,
                       kSecAttrService as String: service,
                       kSecAttrAccount as String: account] as CFDictionary)
        SecItemAdd([kSecClass as String: kSecClassGenericPassword,
                    kSecAttrService as String: service,
                    kSecAttrAccount as String: account,
                    kSecValueData as String: Data(v.utf8),
                    kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock] as CFDictionary, nil)
    }
    private static func get(_ account: String) -> String? {
        var item: CFTypeRef?
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: service,
                                kSecAttrAccount as String: account,
                                kSecReturnData as String: true,
                                kSecMatchLimit as String: kSecMatchLimitOne]
        guard SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess,
              let d = item as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
}
