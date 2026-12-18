import Foundation
import Security

/// 履歴のデータベースを暗号化する鍵をキーチェーンに置く（SQLCipher を入れたら使う）。
enum DatabaseKey {
    private static let service = "dev.yumatsumoto.ClipKeeper.database"
    private static let account = "history"

    /// 鍵を読む。なければ作ってキーチェーンに入れる。
    static func loadOrCreate() throws -> Data {
        if let existing = try load() { return existing }
        var bytes = Data(count: 32)
        let status = bytes.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, 32, $0.baseAddress!) }
        guard status == errSecSuccess else { throw KeyError.random(status) }
        let add: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
            kSecValueData: bytes,
            kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        let addStatus = SecItemAdd(add as CFDictionary, nil)
        guard addStatus == errSecSuccess else { throw KeyError.keychain(addStatus) }
        return bytes
    }

    static func load() throws -> Data? {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
            kSecReturnData: true,
        ]
        var out: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &out)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw KeyError.keychain(status) }
        return out as? Data
    }

    /// SQLCipher に渡す形（x'…' の16進）。
    static func sqlcipherKey(_ key: Data) -> String {
        "x'" + key.map { String(format: "%02X", $0) }.joined() + "'"
    }

    enum KeyError: Error { case random(OSStatus), keychain(OSStatus) }
}
