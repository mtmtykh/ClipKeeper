import Foundation
import GRDB

/// 履歴のデータベースの暗号化（SQLCipher）。
public enum DatabaseEncryption {
    public enum State: Equatable, Sendable {
        case missing
        case plaintext
        case encrypted
    }

    public enum Failure: Error, Equatable {
        case countMismatch(plain: Int, encrypted: Int)
    }

    /// SQLCipher の生の鍵の書き方（x'…'）。鍵から鍵を作る処理を飛ばせるので、開くのが速い。
    public static func rawKey(_ key: Data) -> String {
        "x'" + key.map { String(format: "%02X", $0) }.joined() + "'"
    }

    /// ファイルの頭を見て、平文の SQLite かを調べる。
    public static func state(at url: URL) -> State {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return .missing }
        defer { try? handle.close() }
        let head = (try? handle.read(upToCount: 16)) ?? Data()
        if head.isEmpty { return .missing }
        return head == Data("SQLite format 3\0".utf8) ? .plaintext : .encrypted
    }

    /// 平文のデータベースを暗号化した写しに移し替える。件数が合うのを確かめてから元を消す。
    public static func migrateIfNeeded(at url: URL, key: Data, fileManager: FileManager = .default) throws {
        guard state(at: url) == .plaintext else { return }
        let tmp = url.deletingLastPathComponent().appendingPathComponent(url.lastPathComponent + ".encrypting")
        removeDatabaseFiles(tmp, fileManager: fileManager)
        // 1. 平文を開き、WAL を書き戻してから、暗号化した写しへ書き出す
        let plainCount: Int
        do {
            let plain = try DatabaseQueue(path: url.path)
            plainCount = try plain.writeWithoutTransaction { db -> Int in
                try db.execute(sql: "PRAGMA wal_checkpoint(TRUNCATE)")
                let count = try Self.clipCount(db)
                try db.execute(sql: "ATTACH DATABASE ? AS encrypted KEY \"\(rawKey(key))\"", arguments: [tmp.path])
                try db.execute(sql: "SELECT sqlcipher_export('encrypted')")
                // 版の番号（user_version）も写す
                let version = try Int.fetchOne(db, sql: "PRAGMA user_version") ?? 0
                try db.execute(sql: "PRAGMA encrypted.user_version = \(version)")
                try db.execute(sql: "DETACH DATABASE encrypted")
                return count
            }
            try plain.close()
        }
        // 2. 写しを鍵で開き、件数を確かめる
        var config = Configuration()
        config.prepareDatabase { db in try db.usePassphrase(rawKey(key)) }
        let check = try DatabaseQueue(path: tmp.path, configuration: config)
        let encCount = try check.read { try Self.clipCount($0) }
        try check.close()
        guard encCount == plainCount else {
            removeDatabaseFiles(tmp, fileManager: fileManager)
            throw Failure.countMismatch(plain: plainCount, encrypted: encCount)
        }
        // 3. 入れ替える（平文の WAL と SHM も消す）
        removeDatabaseFiles(url, fileManager: fileManager)
        try fileManager.moveItem(at: tmp, to: url)
    }

    static func clipCount(_ db: Database) throws -> Int {
        try db.tableExists("clip") ? (Int.fetchOne(db, sql: "SELECT COUNT(*) FROM clip") ?? 0) : 0
    }

    static func removeDatabaseFiles(_ url: URL, fileManager: FileManager) {
        for suffix in ["", "-wal", "-shm"] {
            try? fileManager.removeItem(at: URL(fileURLWithPath: url.path + suffix))
        }
    }
}
