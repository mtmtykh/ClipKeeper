import Foundation
import ClipKeeperCore
import Security

/// 文字の秘密（API キーなど）をキーチェーンに置く。設定のファイルや書き出しには入れない。
enum SecretStore {
    static let geminiAccount = "gemini-api-key"
    private static let service = "dev.yumatsumoto.ClipKeeper.secrets"

    static func get(_ account: String) -> String? {
        let query: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: service,
                                      kSecAttrAccount: account, kSecReturnData: true]
        var out: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    @discardableResult
    static func set(_ value: String, for account: String) -> Bool {
        delete(account)
        guard !value.isEmpty else { return true }
        let add: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account,
                                    kSecValueData: Data(value.utf8), kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
    }

    static func delete(_ account: String) {
        let query: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account]
        SecItemDelete(query as CFDictionary)
    }
}

/// Gemini を今日何回使ったか（無料枠の目安を出すため）。
enum GeminiUsage {
    /// 無料枠は太平洋時間の 0 時に戻るので、その時間帯で日を区切る。
    private static let timeZone = TimeZone(identifier: "America/Los_Angeles")!
    static var today: Int { LocalRecords().dailyCount("geminiUsage", timeZone: timeZone) }
    static func increment() { LocalRecords().incrementDaily("geminiUsage", timeZone: timeZone) }
}
